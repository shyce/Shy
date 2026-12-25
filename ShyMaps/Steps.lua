-- Switches the map as you zoom and pan: out from a city to its zone, then the continent, then the world, and back in.
-- Panning off a zone switches to the zone in the middle of the view. It's done with View.Rebase, so nothing moves on
-- screen. Only the drawn look's world map isn't part of this: the wheel opens it with View.Show.
--
-- "Up" is the map around another. The game says a city's parent is the continent (Orgrimmar's is Kalimdor), so Steps.Up
-- finds its zone from the ground around it.
--
-- Zooms are compared as "k", screen units per yard, because maps differ in size.

local ADDON, ns = ...
local T, View = ns.T, ns.View

local Steps = {}
ns.Steps = Steps

-- Both are shares of the zoom that shows a whole map.
local CLIMB = 0.6           -- zoomed out below this, step up to the map around
local DIVE = 1.0            -- zoomed in to this on a map inside, step into it
-- On the drawn look a continent is only 1002 pixels wide and soon blurs. So a zone takes over once the continent is
-- stretched to DIVE times its size, and gives way below CLIMB. The gap between them stops flickering back and forth.
local DRAWN = { DIVE = 1.5, CLIMB = 1.1 }
local CROSS = 0.15          -- seconds between checks of what's in the middle
-- Steps.Up samples 8 points around a map to find the zone it's in.
local RING = 0.85           -- their distance from its middle, as a share of its width and height
local BIGGER = 4            -- the zone must be this many times larger
local AROUND = 5            -- and have this many of the points. Neighboring zones get fewer
-- Easier rules for maps known to be cities (ns.cities). Elwynn is only 4 times as large as Stormwind with its harbor,
-- and half the points around that are in the sea.
local CITY = { BIGGER = 1, AROUND = 2 }

local ZONE, CONTINENT = Enum.UIMapType.Zone, Enum.UIMapType.Continent

local yards = {}            -- map -> { width, height } in yards, or false if it has no world position
local ups = {}              -- map -> the map around it, or false
local fits = {}             -- map -> k with the whole map shown
local fitsW, fitsH          -- the view's size when `fits` was filled

local function Yards(id)
	local known = yards[id]
	if known == nil then
		local world, n0, w0, n1, w1 = View.World(id)
		known = world and { w0 - w1, n0 - n1 } or false
		yards[id] = known
	end
	return known or nil
end

local function Info(id)
	return id and Shy.MapInfo(id) or nil
end

local function Continent(id)
	local info = Info(id)
	while info and info.mapType > CONTINENT do
		info = info.parentMapID and info.parentMapID > 0 and Info(info.parentMapID) or nil
	end
	return info and info.mapType == CONTINENT and info.mapID or nil
end
Steps.Continent = Continent

-- The zone at a world position, or nil at sea. Caches the last answer, because GetMapInfoAtPosition makes a new table
-- each time and the middle of the view is often the same.
local last = { continent = nil, x = nil, y = nil, zone = nil }
local function At(continent, north, west)
	local _, n0, w0, n1, w1 = View.World(continent)
	if not n0 then return nil end
	local x, y = (west - w0) / (w1 - w0), (north - n0) / (n1 - n0)
	if x < 0 or x > 1 or y < 0 or y > 1 then return nil end
	if last.continent == continent and last.x == x and last.y == y then return last.zone end
	local info = C_Map.GetMapInfoAtPosition(continent, x, y)
	while info and info.mapType > ZONE do
		info = info.parentMapID and info.parentMapID > 0 and Info(info.parentMapID) or nil
	end
	local zone = info and info.mapType == ZONE and info.mapID or nil
	last.continent, last.x, last.y, last.zone = continent, x, y, zone
	return zone
end

-- The map around another: a city's zone, or a zone's continent. nil for a continent and for maps without a world
-- position.
function Steps.Up(id)
	local known = ups[id]
	if known ~= nil then return known or nil end
	known = false
	local info = Info(id)
	local size = Yards(id)
	local continent = Continent(id)
	if info and size and info.mapType >= ZONE and continent then
		local _, n0, w0, n1, w1 = View.World(id)
		local votes, best, most = {}, nil, 0
		local mine = size[1] * size[2]
		local city = ns.cities ~= nil and ns.cities[id] == true
		local bigger, least = city and CITY.BIGGER or BIGGER, city and CITY.AROUND or AROUND
		local north, west = (n0 + n1) / 2, (w0 + w1) / 2
		for i = 0, 7 do
			local a = i * math.pi / 4
			local x, y = 0.5 + RING * math.cos(a), 0.5 + RING * math.sin(a)
			local found = At(continent, n0 + y * (n1 - n0), w0 + x * (w1 - w0))
			local around = found and found ~= id and Yards(found)
			if around and around[1] * around[2] >= mine * bigger then
				votes[found] = (votes[found] or 0) + 1
				if votes[found] > most then best, most = found, votes[found] end
			end
		end
		-- The zone must also contain the city's middle.
		if best and most >= least then
			local _, b0, v0, b1, v1 = View.World(best)
			local x, y = (west - v0) / (v1 - v0), (north - b0) / (b1 - b0)
			if x < 0 or x > 1 or y < 0 or y > 1 then best = nil end
		else
			best = nil
		end
		known = best or continent
		if known == id then known = false end
	end
	ups[id] = known
	return known or nil
end

-- The size in pixels of a map's art, cached because GetMapArtLayers makes new tables.
local artW, artH = {}, {}
local function ArtSize(id)
	local aw = artW[id]
	if aw ~= nil then
		if aw == false then return nil end
		return aw, artH[id]
	end
	local art = C_Map.GetMapArtLayers(id)
	local first = art and art[1]
	if not first then
		artW[id] = false
		return nil
	end
	aw = first.layerWidth
	artW[id], artH[id] = aw, first.layerHeight
	return aw, artH[id]
end

-- k with the whole map shown.
local function FitK(id)
	local port = View.Port()
	local pw, ph = port:GetWidth(), port:GetHeight()
	if fitsW ~= pw or fitsH ~= ph then
		wipe(fits)
		fitsW, fitsH = pw, ph
	end
	local known = fits[id]
	if known == nil then
		local aw, ah = ArtSize(id)
		local size = Yards(id)
		known = false
		if aw and size then
			known = math.min(pw / aw, ph / ah) * aw / size[1]
		end
		fits[id] = known
	end
	return known or nil
end

-- k with the map's art at one screen unit per pixel.
local artKs = {}
local function ArtK(id)
	local known = artKs[id]
	if known == nil then
		local aw = ArtSize(id)
		local size = Yards(id)
		known = aw and size and aw / size[1] or false
		artKs[id] = known
	end
	return known or nil
end

-- The continent's ArtK if the DRAWN rule applies between this zone and continent, else nil.
local function Coarse(zone, continent)
	if not (zone and continent) or (ns.Terrain and (ns.Terrain.Draws(continent) or ns.Terrain.Draws(zone))) then return nil end
	local a, b = Info(zone), Info(continent)
	if not (a and b and a.mapType == ZONE and b.mapType == CONTINENT) then return nil end
	return ArtK(continent)
end

-- The k below which map `id` steps up to `up`. fit: FitK(id).
local function ClimbAt(id, up, fit)
	local coarse = Coarse(id, up)
	return coarse and math.min(CLIMB * fit, DRAWN.CLIMB * coarse) or CLIMB * fit
end

-- The k from which map `over` steps into `id`.
local function DiveAt(id, over, fit)
	local coarse = Coarse(id, over)
	return coarse and math.min(DIVE * fit, DRAWN.DIVE * coarse) or DIVE * fit
end

-- The current k.
local function Now()
	local map = View.Map()
	local size = map and Yards(map)
	if not size then return nil end
	local w = View.Size()
	return View.Scale() * w / size[1]
end

-- Whether this is the terrain look's world map, which shows the ground of every continent side by side.
local function Joined(id)
	return ns.Terrain ~= nil and ns.Terrain.Joined(id) ~= nil
end

-- That world map, if `id` is a continent on it.
local function Beside(id)
	local info = Info(id)
	if not (info and info.mapType == CONTINENT and ns.Terrain and ns.Terrain.Covers(id)) then return nil end
	local parent = info.parentMapID
	if parent and parent > 0 and Joined(parent) then return parent end
	return nil
end

-- The current k for one continent on the world map, where their scales differ. world: its instance ID.
local function NowIn(world)
	local n0, w0, n1, w1 = View.Corners(View.Map(), world)
	if not n0 then return nil end
	local w = View.Size()
	return View.Scale() * w / (w0 - w1)
end

local continentZones = {}
local NONE = {}
local function ContinentZones(continent)
	if not continent then return NONE end
	local list = continentZones[continent]
	if not list then
		list = C_Map.GetMapChildrenInfo(continent, ZONE) or NONE
		continentZones[continent] = list
	end
	return list
end

-- The cities in a zone. The game counts cities as zones of the continent. The checks on size and position are only
-- there to call Steps.Up less, because it's slow.
local cities = {}
local function Cities(zone)
	local known = cities[zone]
	if known then return known end
	known = {}
	local continent = Continent(zone)
	local zWorld, zn0, zw0, zn1, zw1 = View.World(zone)
	local zSize = Yards(zone)
	local zArea = zSize and (zSize[1] * zSize[2]) or nil
	if continent and zWorld and zArea then
		local nMin, nMax = math.min(zn0, zn1), math.max(zn0, zn1)
		local wMin, wMax = math.min(zw0, zw1), math.max(zw0, zw1)
		local kids = ContinentZones(continent)
		for i = 1, #kids do
			local child = kids[i]
			local cid = child.mapID
			if cid ~= zone and child.mapType == ZONE then
				local cw, cn0, cw0, cn1, cw1 = View.World(cid)
				local cSize = cw == zWorld and Yards(cid)
				if cSize and cSize[1] * cSize[2] < zArea then
					local midN, midW = (cn0 + cn1) / 2, (cw0 + cw1) / 2
					if midN >= nMin and midN <= nMax and midW >= wMin and midW <= wMax and Steps.Up(cid) == zone then
						known[#known + 1] = cid
					end
				end
			end
		end
	end
	cities[zone] = known
	return known
end
Steps.Cities = Cities

-- The maps at a world position, smallest first: city, zone, continent. The same table is reused by the next call.
local CHAIN = {}
local function Chain(continent, north, west)
	local chain, id, guard = CHAIN, At(continent, north, west), 0
	wipe(chain)
	if id then
		for _, city in ipairs(Cities(id)) do
			local _, n0, w0, n1, w1 = View.World(city)
			local x, y = (west - w0) / (w1 - w0), (north - n0) / (n1 - n0)
			if x >= 0 and x <= 1 and y >= 0 and y <= 1 then
				id = city
				break
			end
		end
	end
	while id and guard < 6 do
		chain[#chain + 1] = id
		id = Steps.Up(id)
		guard = guard + 1
	end
	return chain
end

-- The smallest map at x, y on map `id`. x and y are map shares and can be outside 0 to 1. Returns the map, its
-- continent, the position in the continent's shares, and true if it's a zone and not a city. nil at sea.
function Steps.At(id, x, y)
	local continent = Continent(id)
	if not continent then return nil end
	local world, n0, w0, n1, w1 = View.World(id)
	local there, c0, v0, c1, v1 = View.World(continent)
	if not (world and there == world) then return nil end
	local north, west = n0 + y * (n1 - n0), w0 + x * (w1 - w0)
	local base = At(continent, north, west)
	local found = Chain(continent, north, west)[1]
	if not found then return nil end
	return found, continent, (west - v0) / (v1 - v0), (north - c0) / (c1 - c0), found == base
end

-- The world position that decides which map to show: the middle of the view. While the view looks ahead of you
-- (View.Leaning) it's your own position, because the middle may be over a zone you haven't reached.
local function Middle()
	local map = View.Map()
	local continent = Continent(map)
	local world, n0, w0, n1, w1 = View.World(map)
	if not (world and continent) then return nil end
	if View.Leaning() then
		local here, north, west = Shy.Here()
		if here == world and north then return continent, north, west end
	end
	local cx, cy = View.Center()
	return continent, n0 + cy * (n1 - n0), w0 + cx * (w1 - w0)
end

-- The map to switch to, or nil to stay. crossing: the view moved, so also check for a different zone in the middle.
local function Wanted(crossing)
	local map = View.Map()
	local k, fitHere = Now(), map and FitK(map)
	if not (k and fitHere) then return nil end
	-- From a continent to the world map.
	if k < CLIMB * fitHere then
		local up = Beside(map)
		if up then return up end
	end
	-- Just a zoom: leave early if no step up or down is possible, before the slower lookups.
	if not crossing then
		local up = Steps.Up(map)
		local canClimb = up ~= nil and k < ClimbAt(map, up, fitHere)
		if not canClimb then
			if View.Outward() then return nil end
			local info = Info(map)
			if info and info.mapType == ZONE and #Cities(map) == 0 then return nil end
		end
	end
	local continent, north, west = Middle()
	if not continent then return nil end
	local chain = Chain(continent, north, west)
	if #chain == 0 then return nil end   -- at sea
	local here
	for i, id in ipairs(chain) do if id == map then here = i end end
	if not here then
		-- The middle is off this map. Take the smallest map there that the zoom allows.
		if not crossing then return nil end
		for _, id in ipairs(chain) do
			local fit = FitK(id)
			if fit and k >= ClimbAt(id, Steps.Up(id), fit) then return id ~= map and id or nil end
		end
		return chain[#chain] ~= map and chain[#chain] or nil
	end
	local up = Steps.Up(map)
	if up and k < ClimbAt(map, up, fitHere) then return up end
	-- Never step in while zooming out. Right after stepping out of a city, the zoom would still allow it.
	if View.Outward() then return nil end
	for i = 1, here - 1 do
		local fit = FitK(chain[i])
		if fit and k >= DiveAt(chain[i], chain[i + 1], fit) then return chain[i] end
	end
	return nil
end

local crossIn = 0
local zoomed = false        -- check on the next frame. Rebase can't be called from inside the view's events
local moved = true          -- the view moved since the last crossing check

local function Step(crossing)
	local want = Wanted(crossing)
	if want and want ~= View.Map() then View.Rebase(want) end
end

-- Whether you can pan past a map's edges.
local function Free(id)
	if Joined(id) then return true end
	local info = Info(id)
	if not (info and Yards(id)) then return false end
	if info.mapType == ZONE then return true end
	return info.mapType == CONTINENT and ns.Terrain ~= nil and ns.Terrain.Covers(id)
end
-- Cached, as it's called twice a frame. The answer only changes with the look.
local freeOf, freeLook = {}, nil
View.SetFree(function(id)
	local look = ns.T.db.style
	if freeLook ~= look then
		wipe(freeOf)
		freeLook = look
	end
	local known = freeOf[id]
	if known == nil then
		known = Free(id) and true or false
		freeOf[id] = known
	end
	return known
end)
View.SetFloor(function(id)
	-- We step up to the map around long before this.
	if Steps.Up(id) or Beside(id) then return 0.05 end
	return nil
end)
View.SetBare(Joined)        -- no pins on that world map

-- How far you can zoom in: far enough to step into the smallest map inside, and as close as the minimap goes.
local NEAR = 1.25           -- the least that closest k can be
local inner = {}            -- map -> the zoom needed for the smallest map inside (1 shows the whole map), or false
local function Inner(id)
	local known = inner[id]
	if known ~= nil then return known or nil end
	known = false
	local info, size = Info(id), Yards(id)
	if info and size and (info.mapType == CONTINENT or info.mapType == ZONE) then
		local most = 0
		if info.mapType == ZONE then
			local list = Cities(id)
			for i = 1, #list do
				local each = Yards(list[i])
				if each then most = math.max(most, size[1] / each[1]) end
			end
		else
			local kids = ContinentZones(id)
			for i = 1, #kids do
				local cid = kids[i].mapID
				local each = cid ~= id and Yards(cid)
				if each then most = math.max(most, size[1] / each[1]) end
			end
		end
		if most > 0 then known = most * 1.15 end
	end
	inner[id] = known
	return known or nil
end
-- The k of the minimap at its closest zoom outdoors. The game only gives the radius of the current zoom level, so we
-- start from DEEPEST and save the real one (T.db.miniDeepest) when you zoom the minimap all the way in.
local DEEPEST = 25          -- yards
local function MiniNear()
	local reach = T.db.miniDeepest or DEEPEST
	local port = View.Port()
	if not (reach and port) then return NEAR end
	local each = Minimap:GetWidth() * Minimap:GetEffectiveScale() / (2 * reach * port:GetEffectiveScale())
	return math.max(NEAR, each)
end
local function NoteMiniDeepest()
	if IsIndoors() or Minimap:GetZoom() ~= Minimap:GetZoomLevels() - 1 then return end
	local reach = C_Minimap.GetViewRadius()
	if reach and reach > 0 and reach ~= T.db.miniDeepest then
		T.db.miniDeepest = reach
		if View.IsOpen() then View.Relimit() end
	end
end
local miniWatch = CreateFrame("Frame")
miniWatch:RegisterEvent("MINIMAP_UPDATE_ZOOM")
miniWatch:RegisterEvent("PLAYER_ENTERING_WORLD")
miniWatch:SetScript("OnEvent", NoteMiniDeepest)

View.SetCeiling(function(id)
	local most = Inner(id)
	-- View.Fit and not FitK: panels can leave the map less room than the whole view.
	local k = ArtK(id)
	if k and View.Fit() then most = math.max(most or 0, MiniNear() / (View.Fit() * k)) end
	return most
end)

-- The wheel turned out with the zoom at its limit.
View.SetBeyond(function()
	local map = View.Map()
	local info = Info(map)
	local parent = info and info.parentMapID
	if parent and parent > 0 and C_Map.MapHasArt(parent) and View.Show(parent, "out") then View.Fly(parent) end
end)

-- Steps from the world map into the continent in the middle once it fills the window. Panning (crossing) only does this
-- on the terrain look.
local function IntoContinent(crossing)
	local map = View.Map()
	local info = Info(map)
	if not (info and info.mapType < CONTINENT) or View.Outward() then return end
	local x, y = View.Center()
	local joined = ns.Terrain and ns.Terrain.Joined(map)
	if joined then
		-- Only look up the continent again if the middle moved, and reuse the vector.
		local under = last.under
		if not (under and under.map == map and under.x == x and under.y == y) then
			under = under or {}
			last.under = under
			local v = last.vec
			if not v then
				v = CreateVector2D(x, y)
				last.vec = v
			elseif v.SetXY then
				v:SetXY(x, y)
			else
				v.x, v.y = x, y
			end
			under.map, under.x, under.y, under.world = map, x, y, C_Map.GetWorldPosFromMapPos(map, v)
		end
		local world = under.world
		for _, entry in ipairs(joined) do
			if world and entry.world == world then
				local k, fit = NowIn(world), FitK(entry.continent)
				if k and fit and k >= DIVE * fit then View.Rebase(entry.continent) end
			end
		end
		return
	end
	if crossing then return end
	local under = C_Map.GetMapInfoAtPosition(map, x, y)
	if not (under and under.mapType == CONTINENT) then return end
	local x1, x2 = C_Map.GetMapRectOnMap(under.mapID, map)
	local aw, ah = ArtSize(under.mapID)
	if not (x1 and aw) then return end
	local w = View.Size()
	local port = View.Port()
	local shown = (x2 - x1) * w * View.Scale()
	local whole = math.min(port:GetWidth() / aw, port:GetHeight() / ah) * aw
	if shown >= whole * DIVE then View.Show(under.mapID, "into") end
end

-- During View.Fly: steps through the maps between here and `target` as the zoom reaches each. Zones passed over on the
-- way are ignored.
local function Fly(target)
	local map, k = View.Map(), Now()
	if map ~= target and Joined(map) then
		k = NowIn(View.World(target))
	end
	if not k or map == target then return end
	local id, guard = target, 0
	while id and guard < 6 do
		local up = Steps.Up(id) or Beside(id)
		if up == map then
			local fit = FitK(id)
			if fit and k >= DIVE * fit * 0.98 then View.Rebase(id) end
			return
		end
		id, guard = up, guard + 1
	end
	local fit, up = FitK(map), Steps.Up(map)
	if fit and up and k < CLIMB * fit then View.Rebase(up) end
end

ns.Layer({
	id = "steps",
	Map = function() zoomed, moved = true, true end,
	Scale = function() zoomed, moved = true, true end,
	Pan = function() moved = true end,
	Tick = function(dt)
		-- A focus (a dock's trip in Loop.lua) sets the map itself.
		if View.Focused() then
			zoomed = false
			return
		end
		local flying = View.Flying()
		if flying then
			zoomed = false
			Fly(flying)
			return
		end
		-- The view is moving by itself, so what's in the middle isn't your choice. No crossing check.
		if View.Moving() then
			if zoomed then
				zoomed = false
				Step(false)
				IntoContinent()
			end
			return
		end
		if zoomed then
			zoomed = false
			Step(false)
			IntoContinent()
		end
		crossIn = crossIn - dt
		-- Returns the seconds until we need another Tick, or nil for none.
		if crossIn > 0 then return moved and crossIn or nil end
		crossIn = CROSS
		-- While the view leans, your own position counts, so moving is enough.
		if not (moved or (View.Leaning() and Shy.Moving and Shy.Moving())) then return end
		moved = false
		Step(true)
		IntoContinent(true)
	end,
	Use = function()
		wipe(yards)
		wipe(ups)
		wipe(fits)
		wipe(artKs)
		wipe(artW)
		wipe(artH)
		wipe(inner)
		wipe(cities)
		wipe(continentZones)
	end,
})

ns.OnApply(function()
	-- The look also decides how far you can zoom in and out.
	fitsW, fitsH = nil, nil
	if View.IsOpen() then View.Relimit() end
end)
