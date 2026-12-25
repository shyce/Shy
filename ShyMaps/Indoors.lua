-- Draws building and cave interiors on the terrain map, from the minimap's room textures (Data/Indoors.lua).
--
-- When you're indoors, only the rooms on your floor that connect to yours are shown for that building. Otherwise:
--   city      its underground rooms, always (Ironforge, the Undercity)
--   cave      its underground rooms, only when zoomed in close (CAVE)
--   building  nothing
--
--   Rooms.Lay(p, id, world, kx, ky, n0, w0, westL, westR, northT, northB, near, from, share) -> short
--       p: the terrain painter. id: its map. A yard is kx by ky canvas units, and n0, w0 is the canvas's top left in
--       world yards. westL to northB: the visible edges in yards. near: port units per yard, for the zoom.
--       from, share: a debugprofilestop time and a budget in ms. short: the budget ran out, so call it again
--   Rooms.Clear(p)
--   Rooms.Look() -> changed          checks which building and floor you're on
--   Rooms.Here() -> building, rooms  the building you're in and its visible rooms ({ [room] = true }), or nil

local ADDON, ns = ...
local View, Terrain = ns.View, ns.Terrain

local Rooms = {}
ns.Rooms = Rooms

local STEP = 128            -- yards per side of one room texture's block
local PIXELS = 2            -- texture pixels per yard
local NEAR = 3              -- yards above or below a room that still count as its floor
local TOUCH = 2             -- rooms this many yards apart still connect
-- The game's room textures have no mipmaps, so zoomed out they'd shimmer. Media/Rooms has copies a quarter the size,
-- with mipmaps, for that. near: port units per yard from which a size is used.
local SIZES = { { near = 1, ours = false }, { near = 0.25, ours = true } }
local SHOW = 1 / 32         -- port units per yard below which no rooms are shown
local SMALLER = "Interface\\AddOns\\ShyMaps\\Media\\Rooms\\"
local LOOK = 0.5            -- seconds between Rooms.Look checks
local FADE = 0.3            -- seconds
local MARGIN = 0.5          -- how far past the visible edges buildings are still drawn, as a share of the view
local LAYER = "BORDER"      -- above the terrain, which uses BACKGROUND
local KIND = { building = 0, city = 1, cave = 2 }   -- a building's 7th field
-- Caves would cover the hill above them, so they need both: at least `near` port units per yard, and the last
-- `notches` steps of zoom. slack allows for rounding.
local CAVE = { near = 0.2, notches = 2, slack = 0.999 }

local function Deep()
	if not (View.Scale and View.Deep) then return true end
	return View.Scale() >= View.Deep() / (View.WHEEL or 1.5) ^ (CAVE.notches - 1) * CAVE.slack
end

-- Adds the derived fields to a building from the data, once: rooms, pictures, and its box in the world (nlo to whi).
--
-- A building is { north, west, xNorth, xWest, yNorth, yWest, kind, room, room, ... }. Rooms use the building's local x
-- and y in yards. The four middle numbers are how far north and west one yard of each goes.
-- A room is { x low, y low, x high, y high, floor low, floor high, underground, then for each texture: block x,
-- block y, width, height, file }.
local function Ready(b)
	if b.rooms then return b end
	local rooms, pictures = {}, {}
	local nlo, nhi, wlo, whi = math.huge, -math.huge, math.huge, -math.huge
	for i = 8, #b do
		local r = b[i]
		rooms[#rooms + 1] = r
		for j = 8, #r, 5 do pictures[#pictures + 1] = { b = b, r = r, at = j } end
		for k = 1, 4 do
			local x, y = k <= 2 and r[1] or r[3], (k % 2 == 1) and r[2] or r[4]
			local north, west = b[1] + x * b[3] + y * b[5], b[2] + x * b[4] + y * b[6]
			nlo, nhi, wlo, whi = math.min(nlo, north), math.max(nhi, north), math.min(wlo, west), math.max(whi, west)
		end
	end
	-- Higher floors draw over lower ones. There are only 16 sublevels, -8 to 7, so they're shared out.
	local order = {}
	for i, r in ipairs(rooms) do order[i] = r end
	table.sort(order, function(a, c) return a[5] < c[5] end)
	for i, r in ipairs(order) do r.sub = math.min(7, -8 + math.floor((i - 1) * 16 / #order)) end
	b.det = b[3] * b[6] - b[5] * b[4]
	b.nlo, b.nhi, b.wlo, b.whi = nlo, nhi, wlo, whi
	b.pictures = pictures
	b.rooms = rooms
	return b
end

-- Converts a world position to a building's x and y.
local function Own(b, north, west)
	local dn, dw = north - b[1], west - b[2]
	return (b[6] * dn - b[5] * dw) / b.det, (b[3] * dw - b[4] * dn) / b.det
end

local function Holds(r, x, y)
	return x >= r[1] - TOUCH and x <= r[3] + TOUCH and y >= r[2] - TOUCH and y <= r[4] + TOUCH
end

local function OnFloor(r, up)
	return up == nil or (up >= r[5] - NEAR and up <= r[6] + NEAR)
end

-- Returns { [room] = the rooms it connects to }.
local function Next(b)
	if b.next then return b.next end
	local rooms, out = b.rooms, {}
	for i = 1, #rooms do out[rooms[i]] = {} end
	for i = 1, #rooms do
		local a = rooms[i]
		for j = i + 1, #rooms do
			local c = rooms[j]
			if a[1] - TOUCH <= c[3] and c[1] - TOUCH <= a[3] and a[2] - TOUCH <= c[4] and c[2] - TOUCH <= a[4] then
				local an, cn = out[a], out[c]
				an[#an + 1], cn[#cn + 1] = c, a
			end
		end
	end
	b.next = out
	return out
end

-- Where you are -----------------------------------------------------------------------------------------

local here = { stamp = 0 }      -- b: the building you're in. shown: its visible rooms. stamp: goes up on every change
local spare, queue = {}, {}     -- reused tables
local lookedAt

-- Fills `into` with the rooms to show when you're at x, y in building b. up: your height, or nil if unknown.
-- Returns false if you're not in any of its rooms, or in a city at an unknown height, which would show every floor.
local function Floor(b, x, y, up, into)
	local n = 0
	for _, r in ipairs(b.rooms) do
		if Holds(r, x, y) and OnFloor(r, up) then
			n = n + 1
			queue[n] = r
			into[r] = true
		end
	end
	if n == 0 or (up == nil and b[7] == KIND.city) then
		for i = 1, n do queue[i] = nil end
		wipe(into)
		return false
	end
	local near = Next(b)
	local i = 1
	while i <= n do
		for _, c in ipairs(near[queue[i]]) do
			if not into[c] and OnFloor(c, up) then
				n = n + 1
				queue[n] = c
				into[c] = true
			end
		end
		i = i + 1
	end
	for k = 1, n do queue[k] = nil end
	return true
end

local function Same(a, c)
	if a == c then return true end
	if not (a and c) then return false end
	for r in pairs(a) do if not c[r] then return false end end
	for r in pairs(c) do if not a[r] then return false end end
	return true
end

function Rooms.Look()
	lookedAt = GetTime()
	local found, shown
	local list
	if IsIndoors() then
		local world, north, west = Shy.Here(true)
		list = world and ns.indoors and ns.indoors[world]
		if list then
			local up = Shy.Way.Up(world)
			wipe(spare)
			for _, b in ipairs(list) do
				Ready(b)
				if north >= b.nlo - TOUCH and north <= b.nhi + TOUCH and west >= b.wlo - TOUCH and west <= b.whi + TOUCH then
					local x, y = Own(b, north, west)
					if Floor(b, x, y, up, spare) then
						found, shown = b, spare
						break
					end
				end
			end
		end
	end
	if found == here.b and Same(shown, here.shown) then return false end
	-- Swap the two tables, so the old one is refilled next time.
	local old = here.shown
	here.b, here.shown = found, shown
	spare = old or {}
	if not shown then wipe(spare) end
	here.stamp = here.stamp + 1
	return true
end

function Rooms.Here()
	return here.b, here.shown
end

-- Whether to show a room. near: zoomed in close enough for caves.
local function Wanted(b, r, near)
	if here.b == b then return here.shown[r] == true end
	if b[7] == KIND.city or (b[7] == KIND.cave and near) then return r[7] == true end
	return false
end

-- Drawing ------------------------------------------------------------------------------------------------

local fading = {}           -- texture -> its painter, while it fades in or out
local fader = CreateFrame("Frame")

local function Free(p, t)
	t:Hide()
	fading[t] = nil
	p.roomSpare[#p.roomSpare + 1] = t
end

local function Fade(dt)
	local step = dt / FADE
	for t, p in pairs(fading) do
		local a = t.want > t.alpha and math.min(t.want, t.alpha + step) or math.max(t.want, t.alpha - step)
		t.alpha = a
		t:SetAlpha(a)
		if a == t.want then
			fading[t] = nil
			if a == 0 then
				p.roomsLaid[t.picture] = nil
				Free(p, t)
			end
		end
	end
	if next(fading) == nil then fader:SetScript("OnUpdate", nil) end
end

local OnFade = Shy.Clocked("indoors: room fade", function(_, dt) Fade(dt) end)

local function Ease(p, t, want)
	t.want = want
	if t.alpha == want then
		fading[t] = nil
		return
	end
	local wasEmpty = next(fading) == nil
	fading[t] = p
	if wasEmpty then fader:SetScript("OnUpdate", OnFade) end
end

-- Places a room texture, rotated with its building, by moving its corners. The texture's rect has to surround all
-- four corners, because the game hides a region by its rect. Canvas units, y up.
local function Stand(p, t, kx, ky, n0, w0)
	local pic = t.picture
	local b, r, at = pic.b, pic.r, pic.at
	local left, bottom = r[1] + r[at] * STEP, r[2] + r[at + 1] * STEP
	local right, top = left + r[at + 2] / PIXELS, bottom + r[at + 3] / PIXELS
	local on, ow, xn, xw, yn, yw = b[1], b[2], b[3], b[4], b[5], b[6]
	-- The texture's top edge is at the room's high y, and its left edge at the low x.
	local ulx, uly = (w0 - (ow + left * xw + top * yw)) * kx, (on + left * xn + top * yn - n0) * ky
	local llx, lly = (w0 - (ow + left * xw + bottom * yw)) * kx, (on + left * xn + bottom * yn - n0) * ky
	local urx, ury = (w0 - (ow + right * xw + top * yw)) * kx, (on + right * xn + top * yn - n0) * ky
	local lrx, lry = urx + llx - ulx, ury + lly - uly
	local x1, x2 = math.min(ulx, llx, urx, lrx), math.max(ulx, llx, urx, lrx)
	local y1, y2 = math.min(uly, lly, ury, lry), math.max(uly, lly, ury, lry)
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", p.canvas, "TOPLEFT", x1, y2)
	t:SetSize(math.max(x2 - x1, 0.01), math.max(y2 - y1, 0.01))
	t:SetVertexOffset(UPPER_LEFT_VERTEX, ulx - x1, uly - y2)
	t:SetVertexOffset(LOWER_LEFT_VERTEX, llx - x1, lly - y1)
	t:SetVertexOffset(UPPER_RIGHT_VERTEX, urx - x2, ury - y2)
	t:SetVertexOffset(LOWER_RIGHT_VERTEX, lrx - x2, lry - y1)
end

-- Returns an index in SIZES, or nil when zoomed out too far for rooms.
local function SizeFor(near)
	for i, size in ipairs(SIZES) do
		if near >= size.near then return i end
	end
	return near >= SHOW and #SIZES or nil
end

local function Paint(t, size)
	local file = t.picture.r[t.picture.at + 4]
	Shy.UI.Mipped(t, SIZES[size].ours and (SMALLER .. file) or file)
end

local function Take(p, pic, size)
	local t = table.remove(p.roomSpare)
	if not t then
		t = p.frame:CreateTexture(nil, LAYER)
		t:SetSnapToPixelGrid(false)
		t:SetTexelSnappingBias(0)
	end
	t:SetDrawLayer(LAYER, pic.r.sub)
	t.picture = pic
	Paint(t, size)
	t:Show()
	return t
end

function Rooms.Clear(p)
	local laid = p.roomsLaid
	if not laid then return end
	for pic, t in pairs(laid) do
		laid[pic] = nil
		Free(p, t)
	end
	wipe(p.roomsSeen)
	p.roomsMap, p.roomsStamp, p.roomsSlack, p.roomsShort = nil, nil, nil, nil
end

function Rooms.Lay(p, id, world, kx, ky, n0, w0, westL, westR, northT, northB, nearBy, from, share)
	local size = SizeFor(nearBy)
	local list = size and ns.indoors and ns.indoors[world]
	if not p.roomsLaid then
		p.roomsLaid, p.roomsSeen, p.roomSpare = {}, {}, {}
	end
	if not list then
		if next(p.roomsLaid) then Rooms.Clear(p) end
		return false
	end
	if not lookedAt or GetTime() - lookedAt >= LOOK then Rooms.Look() end
	-- moved: another map, so every texture needs new coordinates. swapped: you went into another room, so other rooms
	-- show. Without either, only buildings that enter or leave the view need work.
	local moved = p.roomsMap ~= id or p.roomsWorld ~= world
	local swapped = p.roomsStamp ~= here.stamp
	local soft = swapped and not moved and p.roomsStamp ~= nil
	local laid, seen = p.roomsLaid, p.roomsSeen
	if p.roomsSize ~= size then
		p.roomsSize = size
		for _, t in pairs(laid) do Paint(t, size) end
	end
	local wide, tall = (westL - westR) * MARGIN, (northT - northB) * MARGIN
	local near = nearBy >= CAVE.near and Deep()
	-- slack is the shortest distance any edge has to move before a building enters or leaves the view. While every edge
	-- has moved less than that since the last full pass, the whole loop can be skipped.
	local nT, nB, wL, wR = northT + tall, northB - tall, westL + wide, westR - wide
	local slack = p.roomsSlack
	if slack and not p.roomsShort and not (moved or swapped) and near == p.roomsNear
		and math.abs(nT - p.roomsNT) < slack and math.abs(nB - p.roomsNB) < slack
		and math.abs(wL - p.roomsWL) < slack and math.abs(wR - p.roomsWR) < slack then
		return false
	end
	slack = math.huge
	local short, created = false, 0
	for i = 1, #list do
		local b = list[i]
		if not b.rooms then Ready(b) end
		local a, c, d, e = b.nlo - nT, b.nhi - nB, b.wlo - wL, b.whi - wR
		local inView = a <= 0 and c >= 0 and d <= 0 and e >= 0
		local least
		if inView then
			least = math.min(-a, c, -d, e)
		else
			least = math.max(a, -c, d, -e)
		end
		if least < slack then slack = least end
		-- state: false out of view, 1 in view, 2 a cave that's also close enough.
		local close = inView and b[7] == KIND.cave and near
		local state = inView and (close and 2 or 1) or false
		local was = seen[b] or false
		if moved or swapped or state ~= was or (p.roomsShort and inView) then
			local eased = soft or (not moved and inView and was ~= false and b[7] == KIND.cave)
			local pics = b.pictures
			local complete = true
			for j = 1, #pics do
				local pic = pics[j]
				local t = laid[pic]
				if inView and Wanted(b, pic.r, close) then
					if not t then
						if from and created > 0 and debugprofilestop() - from >= share then
							short, complete = true, false
							break
						end
						t = Take(p, pic, size)
						created = created + 1
						laid[pic] = t
						Stand(p, t, kx, ky, n0, w0)
						t.alpha = eased and 0 or 1
						t:SetAlpha(t.alpha)
					elseif moved then
						Stand(p, t, kx, ky, n0, w0)
					end
					Ease(p, t, 1)
				elseif t then
					if eased and inView then
						if moved then Stand(p, t, kx, ky, n0, w0) end
						Ease(p, t, 0)
					else
						laid[pic] = nil
						Free(p, t)
					end
				end
			end
			if complete then seen[b] = state end
		end
	end
	p.roomsShort = short
	if not short then
		p.roomsMap, p.roomsWorld, p.roomsStamp = id, world, here.stamp
		p.roomsSlack, p.roomsNear, p.roomsNT, p.roomsNB, p.roomsWL, p.roomsWR = slack, near, nT, nB, wL, wR
	end
	return short
end

-- Prepares your world's buildings a few at a time before the map is first opened.
if ns.Ahead then
	local EACH = 8
	local list, at
	ns.Ahead(function()
		if not list then
			local world = Shy.Here()
			list, at = world and ns.indoors and ns.indoors[world], 0
			if not list then return false end
		end
		for _ = 1, EACH do
			at = at + 1
			if not list[at] then return false end
			Ready(list[at])
		end
		return true
	end)
end

-- While the map is open. Compares stamps instead of using Look's return value, because Lay may have called Look first.
local since, told = 0, 0
ns.Layer({
	id = "rooms",
	Tick = function(dt)
		since = since + dt
		if since < LOOK then return end
		since = 0
		Rooms.Look()
		if told ~= here.stamp then
			told = here.stamp
			if Terrain.Refresh then Terrain.Refresh() end
		end
	end,
})
