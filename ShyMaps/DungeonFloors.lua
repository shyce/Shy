-- The journal's dungeon map: floors, boss marks, the entrance and the route. The wheel zooms, a drag pans, and a
-- right-click zooms out. Your position isn't shown. Only the name of the room you're in is used.
--
-- Terms:
--   floor   one level of a dungeon. x and y on a floor are yards east and south of its northwest corner
--   tile    one room texture, from the game or Media\Floors
--   sheet   the area the map is drawn in
--   set     floors that are drawn together: the open one bright, the rest dim around it
--   under   a floor beneath an outdoor area, like a crypt. Never in the same set as the outdoor floor
--   alone   a floor far from all others, in a set by itself
--   wing    one dungeon of an instance that holds several, like Scarlet Monastery. Each has separate sets
--   way     a passage to another floor, drawn as a mark with an arrow
--   strip   a row of boss marks along the bottom, for bosses with no known position or a dungeon with no floors
--   rough   an approximate position, marked `rough` in Data\DungeonGuide.lua
--
--   Floors.Of(map)               the floors, or nil. Each has w, h, tiles, bosses, door, bare, ox, oy, ways, alone,
--                                name, under and more. ox, oy: its corner within its set
--   Floors.Spots(map)            { [floor] = { { index, x, y, met, rough } } }, { [boss] = true if placed }.
--                                met: "looted" for the exact place, or the name of the area where you met it
--   Floors.FloorOf(map, boss)    the floor a boss is on, or nil
--   Floors.Points(map)           { [floor] = { { point, x, y } } }, for J.Points
--   Floors.PointFloor(map, name) the floor the first place of that name is on, or nil
--   Floors.RoomFloor(map, name)  the first floor with a room or area of that name, or nil
--   Floors.Door(map)             floor, x, y where you entered. nil if the data has an exact entrance or you never did
--   Floors.Label(map, floor, short)   "Cathedral 2", "Ground", "Below 2" or "Floor 2". short: just the number
--   Floors.Named(map)            whether its floors have more than numbers for names
--   Floors.Wings(map)            { { index, name, short, low, high, floors, bosses } }, or nil without wings
--   Floors.WingOf(map, boss)     a wing's index, or nil
--   Floors.Painted(floor, x, y)  whether anything is drawn there
--   Floors.Pane(parent) -> pane
--
-- Shared with the 3D view (DungeonView.lua):
--   Floors.Sheet(parent) -> pane   a framed pane with pane.sheet, its clipped inside. pane.Fit() fits the sheet inside the
--                                theme's border and returns the border's width
--   Floors.Mark(pane) -> mark    a boss, an entrance, a way, a rare or a place. The pane needs marks, shownMarks, Paint and Seek
--   Floors.Paint(pane)           sizes and colors the marks
--   Floors.Face(map, boss)       the boss's portrait as a sign for Shy.Maps.Mark, or nil if its looks aren't known
--   Floors.Number(text, mark, faced)   puts a boss's number in the middle of its mark, or at the edge of its portrait
--   Floors.Says(point)           the same for a place from J.Points
--   Floors.START                 the name of the entrance's mark. mark.start = true draws it under the mark too
--   Floors.Entry(what)           the name of any other entrance's mark
--   Floors.Under(pane, boss, floor)    the lines under a boss's name in a tooltip. floor: to name it, or nil
--
--   pane:Open(map, floor, opts)  opts, all optional:
--       picked            the boss whose page is open
--       next, done        the next boss of the run, and { [boss] = true } for dead ones
--       tones             { [boss] = color } for the marks
--       room, others      the room you're in, and { [room] = { name, ... } } for your group
--       door              the name of the zone the entrance leads to
--       clear             height to keep free at the bottom, for the window's buttons
--       onBoss(boss)  onFloor(floor)  onHover(boss, on)
--       onDoor()          the entrance was clicked
--       onOut()           right-click with nothing left to zoom out of
--   pane:Hover(boss)             highlights a mark, or none with nil
--   pane:Lay(width, height)      resizes and redraws
--   pane:Zoom(factor, x, y)      keeps x, y of the sheet in place. Defaults to the middle
--   pane:Whole()                 zooms all the way out
--   pane:Focus(boss, asked)      centers on a boss, if zoomed in and it didn't go there last. asked: also if it did
--   pane:Seek(name)              goes to the places of that name (J.Points) and highlights them. nil: none
--   pane:PadZoom(factor, mark), pane:CanZoom(by), pane:Pan(right, up)   for a gamepad, details below
--   pane.floor, pane.count       the open floor, and how many there are
--   pane.strip                   true if the dungeon has no floors, so only its picture and the strip are shown

local ADDON, ns = ...
local J = ns.Dungeons
local UI = Shy.UI
local C = UI.colors

ns.Journal = ns.Journal or {}
local Floors = {}
ns.Journal.Floors = Floors

local L = {
	frame = 3,                 -- space between the theme's border and the sheet
	pad = 8,                   -- space around the floor, inside the sheet
	mark = 30, picked = 40,    -- a boss mark, and the one whose page is open
	many = 14, less = 24,      -- with more bosses than this, their marks have the second size
	point = 24, near = 32,     -- the mark of a place that isn't a boss, and when it's highlighted
	seek = 2,                  -- going to a place zooms in at least this much
	door = 20, start = 9,      -- entrance mark, and the font size of the words under it
	number = 11,               -- font size on a mark
	apart = 28,                -- marks closer than this are pushed apart
	sunk = 26, shadow = 0.55,  -- size and alpha of the shadow along the sheet's edges
	away = 20,                 -- a boss mark on a dim floor
	way = 16, arrow = 8,       -- a way's mark, and its arrow
	faint = 0.6,               -- alpha of marks and bare rooms on dim floors
	dim = 0.42,                -- brightness of dim floors
	hover = 0.82,              -- brightness of a dim floor under the mouse
	cell = 8,                  -- yards per cell of `hit`, the grid that says where a floor has tiles
	ground = 0.8,              -- alpha of the sheet's background over the theme's
	bare = 6,                  -- text margin in a room without a texture
	past = 24,                 -- zoomed in, the map can be dragged this many units past its edges
	most = 2,                  -- most units per yard when zoomed out. The textures have 2 pixels per yard
	deep = 4,                  -- most zoom, times the whole floor
	small = 1.5,               -- an under floor opens zoomed in if that makes it at least this much larger
	wheel = 1.3,               -- zoom per wheel step
	click = 16,                -- squared distance in units. A press that moves less is a click, not a drag
	band = 86,                 -- height of the dark band behind the strip
	caption = 10,              -- font size of the strip's caption
	stride = 46,               -- most space between marks in the strip
	least = 30,                -- least space before it wraps to another line
	line = 34,                 -- height of a line of the strip
	order = 54,                -- height kept free for the strip below a floor
	part = 9, under = 15,      -- font size of area names, and how far below their position they go
	clear = { 70, 16 },        -- an area name this close to a mark (across, down) moves below it
	route = 2.6, side = 1.8,   -- line width of the main route, and of side trips
	quiet = 0.7, gone = 0.35,  -- alpha of side trips, and of the route to a dead boss
	far = 0.3,                 -- alpha of the route on dim floors
	pale = 0.75,               -- how gray the route is by the last boss
	lead = 1.2,                -- the route to the next boss is this much wider during a run
	piece = 5,                 -- shortest route segment. Shorter ones can't be joined at the corners
	tick = 10, down = 0.5,     -- a dead boss: tick size, and the mark's alpha
	rare = 16,                 -- a rare's mark
	glow = 0.45, lit = 0.2,    -- alpha of the color on the room you're in, and on an outdoor area
	theirs = 0.7,              -- multiplies that for your group's rooms
	you = 10,                  -- font size of "YOU ARE IN"
}
local NONE = {}
local OURS = "Interface\\AddOns\\ShyMaps\\Media\\Floors\\"   -- textures for rooms the game has none for
local floors = {}            -- map -> its floors, or false for none

local function Numbers(text, sep)
	local out = {}
	for field in (text .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do out[#out + 1] = tonumber(field) end
	return out
end

function Floors.Of(map)
	local found = floors[map]
	if found ~= nil then return found or nil end
	local data = ns.data and ns.data.dungeonFloors and ns.data.dungeonFloors[map]
	if not data then
		floors[map] = false
		return nil
	end
	found = {}
	for i, raw in ipairs(data) do
		local floor = { w = raw.w, h = raw.h, tiles = {}, bosses = {}, rough = {}, bare = {},
			alone = raw.alone == 1, name = raw.name, under = raw.under == 1, wing = raw.wing }
		for part in (raw.bare or ""):gmatch("[^;]+") do
			local n = Numbers(part, ":")
			if #n == 4 then floor.bare[#floor.bare + 1] = n end
		end
		for part in (raw.tiles or ""):gmatch("[^;]+") do
			local n = Numbers(part, ":")
			-- { file, then x and y of the upper left, lower left and upper right corners }
			if #n == 7 then floor.tiles[#floor.tiles + 1] = n end
		end
		for part in (raw.ours or ""):gmatch("[^;]+") do
			local name, rest = part:match("^([^:]+):(.+)$")
			local n = name and Numbers(rest, ":") or NONE
			-- white_ files cover a blank part of a game texture, so they're drawn on top of it (the 8th field).
			if #n == 6 then
				floor.tiles[#floor.tiles + 1] = { OURS .. name, n[1], n[2], n[3], n[4], n[5], n[6], name:find("^white_") ~= nil }
			end
		end
		for part in (raw.bosses or ""):gmatch("[^;]+") do
			local n = Numbers(part, ":")
			local rough = J.Guide(map, n[1]).rough
			local into = rough and floor.rough or floor.bosses
			if #n == 3 then into[#into + 1] = { index = n[1], x = n[2], y = n[3], rough = rough } end
		end
		if raw.door then
			local n = Numbers(raw.door, ":")
			local guide = ns.data.dungeonGuide and ns.data.dungeonGuide[map]
			floor.door = { x = n[1], y = n[2], rough = guide and guide.roughDoor }
		end
		-- World position of the northwest corner, to place what you've found yourself.
		local from = raw.from and Numbers(raw.from, ":") or NONE
		floor.north, floor.west, floor.up = from[1], from[2], from[3] or 0
		floor.names = {}
		for part in (raw.names or ""):gmatch("[^;]+") do
			local name, x, y = part:match("^(.-)|([%d.-]+)|([%d.-]+)$")
			if name then floor.names[#floor.names + 1] = { name = name, x = tonumber(x), y = tonumber(y) } end
		end
		-- For now, its corner in the box around all floors. Made relative to its set below.
		local at = raw.at and Numbers(raw.at, ":") or NONE
		floor.ox, floor.oy = at[1] or 0, at[2] or 0
		floor.ways = {}
		for part in (raw.ways or ""):gmatch("[^;]+") do
			local n = Numbers(part, ":")
			if #n == 4 then floor.ways[#floor.ways + 1] = { to = n[1], up = n[2] == 1, x = n[3], y = n[4] } end
		end
		-- doors: side entrances.
		floor.doors, floor.rares = {}, {}
		for part in (raw.doors or ""):gmatch("[^;]+") do
			local x, y, what = part:match("^([%d.-]+):([%d.-]+):(.*)$")
			if x then floor.doors[#floor.doors + 1] = { x = tonumber(x), y = tonumber(y), what = what ~= "" and what or nil } end
		end
		for part in (raw.rares or ""):gmatch("[^;]+") do
			local name, x, y = part:match("^(.-)|([%d.-]+)|([%d.-]+)$")
			if name then floor.rares[#floor.rares + 1] = { name = name, x = tonumber(x), y = tonumber(y) } end
		end
		-- rooms: name -> indexes in `tiles`. parts: an outdoor area's name -> boxes { x, y, width, depth }.
		floor.rooms, floor.parts = {}, {}
		for part in (raw.rooms or ""):gmatch("[^;]+") do
			local name, held = part:match("^(.-)=([%d,]+)$")
			if name then floor.rooms[name] = Numbers(held, ",") end
		end
		for part in (raw.parts or ""):gmatch("[^;]+") do
			local name, held = part:match("^(.-)=(.+)$")
			if name then
				floor.parts[name] = {}
				for box in held:gmatch("[^,]+") do
					local n = Numbers(box, ":")
					if #n == 4 then floor.parts[name][#floor.parts[name] + 1] = n end
				end
			end
		end
		-- [row] = { { first cell, count }, ... } where there are tiles, to find the floor under the mouse.
		floor.hit = {}
		for row, runs in (raw.hit or ""):gmatch("(%d+)=([^;]+)") do
			local held = {}
			for first, count in runs:gmatch("(%d+):(%d+)") do held[#held + 1] = { tonumber(first), tonumber(count) } end
			floor.hit[tonumber(row)] = held
		end
		-- The route's sections on this floor. to: the boss it leads to. points: x, y, x, y, ...
		floor.paths = {}
		for _, kind in ipairs({ "main", "side" }) do
			for path in (raw[kind] or ""):gmatch("[^;]+") do
				local to, rest = path:match("^(%d+)|(.*)$")
				local points = {}
				for x, y in (rest or path):gmatch("([%d.-]+):([%d.-]+)") do
					points[#points + 1] = tonumber(x)
					points[#points + 1] = tonumber(y)
				end
				to = to and tonumber(to) or 0
				floor.paths[#floor.paths + 1] = { main = kind == "main", to = to > 0 and to or nil, points = points }
			end
		end
		found[i] = floor
	end
	-- Group the floors into sets, and measure each set's bounding box (spans).
	found.spans = {}
	for i, floor in ipairs(found) do
		floor.set = floor.alone and ("alone" .. i) or ((floor.wing or 0) .. (floor.under and "u" or ""))
		local span = found.spans[floor.set] or { x = floor.ox, y = floor.oy, w = 1, h = 1 }
		found.spans[floor.set] = span
		span.x, span.y = math.min(span.x, floor.ox), math.min(span.y, floor.oy)
	end
	for _, floor in ipairs(found) do
		local span = found.spans[floor.set]
		floor.ox, floor.oy = floor.ox - span.x, floor.oy - span.y
		span.w, span.h = math.max(span.w, floor.ox + floor.w), math.max(span.h, floor.oy + floor.h)
	end
	local first = found[1] and found.spans[found[1].set]
	found.w, found.h = first and first.w or 1, first and first.h or 1
	floors[map] = found
	return found
end

function Floors.Painted(floor, x, y)
	if x < 0 or y < 0 or x > floor.w or y > floor.h then return false end
	local col = math.floor(x / L.cell)
	for _, run in ipairs(floor.hit[math.floor(y / L.cell)] or NONE) do
		if col >= run[1] and col < run[1] + run[2] then return true end
	end
	return false
end

-- Whether two floors are drawn together.
local function Beside(all, a, b)
	return all[a].set == all[b].set
end

function Floors.Wings(map)
	local raw = ns.data and ns.data.dungeonWings and ns.data.dungeonWings[map]
	local all = raw and Floors.Of(map)
	if not all then return nil end
	local wings = {}
	for part in raw:gmatch("[^;]+") do
		local name, short, low, high = part:match("^(.-)%^(.-)%^(%d+)%^(%d+)$")
		if name then
			wings[#wings + 1] = { index = #wings + 1, name = name, short = short, low = tonumber(low), high = tonumber(high),
				floors = {}, bosses = {} }
		end
	end
	local spots = Floors.Spots(map)
	for i, floor in ipairs(all) do
		local wing = floor.wing and wings[floor.wing]
		if wing then
			wing.floors[#wing.floors + 1] = i
			for _, spot in ipairs(spots[i]) do wing.bosses[#wing.bosses + 1] = spot.index end
		end
	end
	for _, wing in ipairs(wings) do table.sort(wing.bosses) end
	return wings
end

function Floors.WingOf(map, boss)
	local all, floor = Floors.Of(map), Floors.FloorOf(map, boss)
	return all and floor and all[floor].wing or nil
end

function Floors.Named(map)
	for _, floor in ipairs(Floors.Of(map) or NONE) do
		if floor.name or floor.under then return true end
	end
	return false
end

function Floors.Label(map, index, short)
	local all = Floors.Of(map)
	local floor = all and all[index]
	if not floor or short then return tostring(index) end
	if floor.name and floor.wing then
		local count, place = 0, 0
		for i, other in ipairs(all) do
			if other.wing == floor.wing then
				count = count + 1
				if i == index then place = count end
			end
		end
		return count > 1 and ("%s %d"):format(floor.name, place) or floor.name
	end
	if floor.name then return floor.name end
	local under, place = 0, 0
	for i, other in ipairs(all) do
		if other.under then
			under = under + 1
			if i == index then place = under end
		end
	end
	if floor.under then return under > 1 and ("Below %d"):format(place) or "Below" end
	if under > 0 then return "Ground" end
	return ("Floor %d"):format(index)
end

-- The floor a place in the world is on, and where on it. Floors overlap from above, so take the one closest in height.
-- drawn: prefer a floor with something drawn there.
local function At(all, north, west, up, drawn)
	local best, x, y, far
	for i, floor in ipairs(all) do
		local fx, fy = floor.west and floor.west - west, floor.north and floor.north - north
		if fx and fy and fx >= 0 and fy >= 0 and fx <= floor.w and fy <= floor.h then
			local off = math.abs((floor.up or 0) - (up or 0)) + (drawn and not Floors.Painted(floor, fx, fy) and 1000 or 0)
			if not far or off < far then best, x, y, far = i, fx, fy, off end
		end
	end
	return best, x, y
end

function Floors.Points(map)
	local all = Floors.Of(map)
	if not all then return NONE end
	if not all.points then
		all.points = {}
		for i in ipairs(all) do all.points[i] = {} end
		for _, point in ipairs(J.Points(map)) do
			local floor, x, y = At(all, point.north, point.west, point.up, true)
			if floor then
				local held = all.points[floor]
				held[#held + 1] = { point = point, x = x, y = y }
			end
		end
	end
	return all.points
end

function Floors.PointFloor(map, name)
	for i, held in ipairs(Floors.Points(map)) do
		for _, spot in ipairs(held) do
			if spot.point.name == name then return i end
		end
	end
end

-- For each boss, the first of these that's known: the data's position, where you looted it, the middle of the area or
-- room you met it in, the rough position.
function Floors.Spots(map)
	local all = Floors.Of(map)
	if not all then return nil end
	local spots, placed = {}, {}
	for i, floor in ipairs(all) do
		spots[i] = {}
		for _, spot in ipairs(floor.bosses) do
			spots[i][#spots[i] + 1] = spot
			placed[spot.index] = true
		end
	end
	local book = J.Book(map)
	for index = 1, book and #book.bosses or 0 do
		if not placed[index] then
			local at, part = J.Met(map, index)
			local best, x, y
			if at then best, x, y = At(all, at[1], at[2], at[3]) end
			local met = best and "looted" or nil
			if not best and part then
				for i, floor in ipairs(all) do
					for _, named in ipairs(floor.names) do
						if named.name == part then best, x, y, met = i, named.x, named.y, part end
					end
					-- An indoor room: the middle of its first tile, between two opposite corners.
					local tile = not best and floor.rooms[part] and floor.tiles[floor.rooms[part][1]]
					if tile then
						best, met = i, part
						x = math.max(0, math.min(floor.w, (tile[4] + tile[6]) / 2))
						y = math.max(0, math.min(floor.h, (tile[5] + tile[7]) / 2))
					end
					if best then break end
				end
			end
			if best then
				spots[best][#spots[best] + 1] = { index = index, x = x, y = y, met = met }
				placed[index] = true
			end
		end
	end
	for i, floor in ipairs(all) do
		for _, spot in ipairs(floor.rough) do
			if not placed[spot.index] then
				spots[i][#spots[i] + 1] = spot
				placed[spot.index] = true
			end
		end
	end
	return spots, placed
end

function Floors.Door(map)
	local all = Floors.Of(map)
	local at = all and J.Door(map)
	if not at then return nil end
	for _, floor in ipairs(all) do
		if floor.door and not floor.door.rough then return nil end
	end
	local best, x, y = At(all, at[1], at[2], at[3])
	if best then return best, x, y end
end

function Floors.RoomFloor(map, name)
	for i, floor in ipairs(name and Floors.Of(map) or NONE) do
		if floor.rooms[name] or floor.parts[name] then return i end
	end
end

function Floors.FloorOf(map, boss)
	for i, floor in ipairs(Floors.Spots(map) or NONE) do
		for _, spot in ipairs(floor) do
			if spot.index == boss then return i end
		end
	end
end

local STEEL, GRAPHITE = Shy.Theme.MARK.steel, Shy.Theme.MARK.graphite
-- SetFont drops the player's text effect, so it's applied again.
local function NumberSize(text, size)
	if text.size == size then return end
	text.size = size
	text:SetFont(Shy.FONT_ROUNDED, size, "")
	Shy.Theme.Wear(text)
end
local SILVER = { 0.62, 0.76, 0.92 }   -- rares, and your group's rooms
Floors.STEEL, Floors.GRAPHITE = STEEL, GRAPHITE   -- a plain mark, and the number on a highlighted one

local faces = {}   -- display ID -> sign
function Floors.Face(map, index)
	local book = J.Book(map)
	local display = book and book.bosses[index] and book.bosses[index].display or 0
	if display == 0 then return nil end
	faces[display] = faces[display] or { display = display }
	return faces[display]
end

function Floors.Number(text, mark, faced)
	if text.faced == faced then return end
	text.faced = faced
	if faced then Shy.Theme.Centre(text, mark, -4, 5, "BOTTOMRIGHT") else Shy.Theme.Centre(text, mark) end
end

function Floors.Under(pane, index, floor)
	local map, book, guide = pane.map, J.Book(pane.map), J.Guide(pane.map, index)
	local words = { ("Boss %d of %d"):format(J.Step(map, index), book and #book.bosses or index) }
	if J.KIND[guide.kind] then words[#words + 1] = J.KIND[guide.kind] end
	if floor then words[#words + 1] = Floors.Named(map) and Floors.Label(map, floor) or ("floor %d"):format(floor) end
	local lines = { table.concat(words, "  \194\183  ") }
	if pane.done and pane.done[index] then
		lines[#lines + 1] = "Down this run"
	elseif pane.next == index then
		lines[#lines + 1] = "Next"
	end
	return table.concat(lines, "\n")
end

function Floors.Says(point)
	return (point.each and (point.each .. "\n") or "") .. (point.says or "") .. (point.rough and "\nRoughly here, from guides" or "")
end

Floors.START = "You start here"

function Floors.Entry(what)
	return what and ("A way in: the " .. what) or "Another way in"
end

-- Shows or hides the words at the entrance's mark. above: over the mark, because the route starts under it. Otherwise under it.
local function Caption(mark, shown, above)
	if shown and not mark.caption then
		mark.caption = UI.Words(mark, UI.NameFont(L.start), C.good, { world = true })
		if above then mark.caption:SetPoint("BOTTOM", mark, "TOP", 0, 3) else mark.caption:SetPoint("TOP", mark, "BOTTOM", 0, -1) end
		mark.caption:SetText(Floors.START:upper())
		mark.ground = mark:CreateTexture(nil, "BACKGROUND", nil, -1)
		mark.ground:SetTexture(Shy.MEDIA .. "Area")
		mark.ground:SetVertexColor(0, 0, 0, 0.6)
		mark.ground:SetPoint("TOPLEFT", mark.caption, "TOPLEFT", -16, 8)
		mark.ground:SetPoint("BOTTOMRIGHT", mark.caption, "BOTTOMRIGHT", 16, -8)
	end
	if mark.caption then
		mark.caption:SetShown(shown)
		mark.ground:SetShown(shown)
	end
end

-- Creates any mark on the map: a boss, an entrance, a way, a rare or a place. The caller fills in its fields.
local function Mark(pane)
	local mark = CreateFrame("Button", nil, pane.sheet)
	mark:SetFrameLevel(pane.sheet:GetFrameLevel() + 5)
	mark.badge = Shy.Maps.Mark(mark, L.mark)
	mark.badge:SetAllPoints()
	mark.text = UI.Words(mark.badge, L.number)
	mark.text.size = L.number
	Floors.Number(mark.text, mark.badge, false)
	-- The caret texture points down. Paint rotates it for up.
	mark.arrow = mark.badge:CreateTexture(nil, "OVERLAY")
	mark.arrow:SetSize(L.arrow, L.arrow)
	mark.arrow:SetPoint("CENTER")
	UI.Mipped(mark.arrow, Shy.Skin.GLYPH.caret)
	mark.arrow:Hide()
	mark.tick = mark.badge:CreateTexture(nil, "OVERLAY")
	mark.tick:SetSize(L.tick, L.tick)
	mark.tick:SetPoint("CENTER")
	UI.Mipped(mark.tick, Shy.Skin.GLYPH.tick)
	mark.tick:Hide()
	mark:SetScript("OnEnter", function(self)
		self.hover = true
		if self.index then
			pane.hot = self.index
			if pane.onHover then pane.onHover(self.index, true) end
		end
		pane:Paint()
		UI.Tip(self, self.name, self.under, { side = "TOP" })
	end)
	mark:SetScript("OnLeave", function(self)
		self.hover = false
		if self.index then
			if pane.hot == self.index then pane.hot = nil end
			if pane.onHover then pane.onHover(self.index, false) end
		end
		pane:Paint()
		UI.TipHide(self)
	end)
	mark:SetScript("OnClick", function(self)
		if self.way then
			if pane.onFloor then pane.onFloor(self.way) end
		elseif self.index then
			if pane.onBoss then pane.onBoss(self.index) end
		elseif self.point then
			-- The mark of what brings a boss out opens that boss.
			if self.point.boss and pane.onBoss and pane.picked ~= self.point.boss then
				pane.onBoss(self.point.boss)
			else
				pane:Seek(self.point.name)
			end
		elseif pane.onDoor and not self.rare then
			pane.onDoor()
		end
	end)
	return mark
end
Floors.Mark = Mark

function Floors.Sheet(parent)
	local pane = CreateFrame("Frame", nil, parent)
	UI.Panel(pane, { looks = true, brackets = false, line = false })
	local sheet = CreateFrame("Frame", nil, pane)
	sheet:SetFrameLevel(pane:GetFrameLevel() + 1)
	-- A gamepad stops on the marks, not on the sheet, where A would act at the mouse's position.
	UI.PadSkip(sheet, true)
	-- Darkens the theme's texture but lets it show through.
	sheet.ground = sheet:CreateTexture(nil, "BACKGROUND", nil, -8)
	sheet.ground:SetAllPoints()
	UI.Paint(sheet.ground, C.bg, L.ground)
	for _, side in ipairs({ { "TOP", "VERTICAL", false }, { "BOTTOM", "VERTICAL", true }, { "LEFT", "HORIZONTAL", true }, { "RIGHT", "HORIZONTAL", false } }) do
		local shadow = sheet:CreateTexture(nil, "BACKGROUND", nil, 2)
		shadow:SetColorTexture(1, 1, 1, 1)
		local across = side[2] == "VERTICAL"
		shadow:SetPoint(across and (side[1] .. "LEFT") or ("TOP" .. side[1]))
		shadow:SetPoint(across and (side[1] .. "RIGHT") or ("BOTTOM" .. side[1]))
		if across then shadow:SetHeight(L.sunk) else shadow:SetWidth(L.sunk) end
		-- A gradient starts at the bottom or the left. The dark end goes at the sheet's edge.
		local a0, a1 = side[3] and L.shadow or 0, side[3] and 0 or L.shadow
		Shy.Gradient(shadow, side[2], 0, 0, 0, a0, 0, 0, 0, a1)
	end
	sheet:SetClipsChildren(true)
	sheet:EnableMouse(true)
	pane.sheet = sheet
	function pane.Fit()
		local rim = math.max(UI.LookBorder(pane.shyLook)) + L.frame
		if rim == pane.rim then return rim end
		pane.rim = rim
		sheet:ClearAllPoints()
		sheet:SetPoint("TOPLEFT", rim, -rim)
		sheet:SetPoint("BOTTOMRIGHT", -rim, rim)
		UI.LookContent(pane.shyLook, { rim, rim, rim, rim })
		return rim
	end
	return pane
end

-- Sizes and colors the marks. Cheap enough to run on every hover. self.grow: how much larger they are. nil: 1.
function Floors.Paint(self)
	local book = J.Book(self.map)
	local plain = book and #book.bosses > L.many and L.less or L.mark
	local grow = self.grow or 1
	for i = 1, self.shownMarks or 0 do
		local mark = self.marks[i]
		local index, point = mark.index, mark.point
		local lit = index ~= nil and (index == self.picked or index == self.hot) or (index == nil and mark.hover == true)
		local face = index and Floors.Face(self.map, index) or nil
		if point then lit = mark.hover == true or self.sought == point.name or (point.boss ~= nil and point.boss == (self.hot or self.picked)) end
		local away = mark.floor ~= self.floor and not lit
		local size = (mark.way and L.way) or (mark.rare and L.rare) or (index and index == self.picked and L.picked)
			or (point and (lit and L.near or L.point)) or (away and L.away) or (index and plain) or L.door
		mark:SetSize(size * grow, size * grow)
		mark:SetAlpha(away and L.faint or 1)
		mark.arrow:SetShown(mark.way ~= nil)
		Caption(mark, mark.start == true, self.grow ~= nil)
		mark.tick:Hide()
		Floors.Number(mark.text, mark.badge, face ~= nil)
		if point then
			mark.badge:Set(point.kind, Shy.Theme.Accent, lit)
			mark.text:SetText("")
		elseif mark.way then
			mark.badge:Set(nil, Shy.Theme.Accent, lit)
			mark.text:SetText("")
			mark.arrow:SetRotation(mark.up and math.pi or 0)
			if lit then UI.Tint(mark.arrow, GRAPHITE) else UI.Tint(mark.arrow, Shy.Theme.Accent) end
		elseif mark.rare then
			mark.badge:Set(nil, SILVER, mark.hover == true)
			NumberSize(mark.text, L.number - 2)
			mark.text:SetText("R")
			UI.Ink(mark.text, mark.hover and GRAPHITE or SILVER)
		elseif index then
			local down = self.done ~= nil and self.done[index] == true
			local color = (self.next == index and Shy.Theme.Accent) or (self.tones and self.tones[index]) or STEEL
			mark.badge:Set(face, color, lit)
			NumberSize(mark.text, away and L.number - 2 or L.number * grow)
			-- The number is the order you meet the bosses in, not the index.
			mark.text:SetText(down and "" or J.Step(self.map, index))
			UI.Ink(mark.text, face and C.head or lit and GRAPHITE or color)
			mark.tick:SetShown(down)
			if down then
				UI.Tint(mark.tick, face and C.head or lit and GRAPHITE or color)
				if not lit then mark:SetAlpha(L.down) end
			end
		else
			mark.badge:Set("go", C.good, lit)
			mark.text:SetText("")
		end
	end
end

function Floors.Pane(parent)
	local pane = Floors.Sheet(parent)
	local sheet, Frame = pane.sheet, pane.Fit
	-- The tiles are on a separate frame, so a pan only moves that frame.
	local land = CreateFrame("Frame", nil, sheet)
	land:SetSize(1, 1)
	-- Outdoor tiles are whole world map blocks and reach past the dungeon, so they're clipped to the set's box.
	land:SetClipsChildren(true)
	pane.land = land
	pane.tiles, pane.marks, pane.bare, pane.links, pane.parts, pane.glows = {}, {}, {}, {}, {}, {}
	-- Area names and the route, above the tiles and below the marks.
	local written = CreateFrame("Frame", nil, sheet)
	written:SetAllPoints()
	written:SetFrameLevel(sheet:GetFrameLevel() + 2)
	pane.width, pane.height = 300, 300
	pane.zoom, pane.clear = 1, 0
	local pen = Shy.Maps.Pen(written, "TOPLEFT", sheet, true)
	pane.pen = pen

	-- The dungeon's picture, for a dungeon with no floors.
	local art = sheet:CreateTexture(nil, "BACKGROUND")
	art:SetPoint("TOPLEFT", 1, -1)
	art:SetPoint("BOTTOMRIGHT", -1, 1)
	-- The strip's band, caption and lines go above the tiles, since the strip can also be on top of a floor.
	local over = CreateFrame("Frame", nil, sheet)
	over:SetAllPoints()
	over:SetFrameLevel(sheet:GetFrameLevel() + 3)
	local shade = over:CreateTexture(nil, "BORDER")
	shade:SetPoint("BOTTOMLEFT", 1, 1)
	shade:SetPoint("BOTTOMRIGHT", -1, 1)
	shade:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(shade, "VERTICAL", 0, 0, 0, UI.UNDER_WORDS, 0, 0, 0, 0)
	local caption = UI.Words(over, UI.NameFont(L.caption), C.text)
	caption:SetText("IN THE ORDER YOU MEET THEM")
	pane.art, pane.shade, pane.caption = art, shade, caption
	local you = UI.Words(over, UI.NameFont(L.you))
	you:SetPoint("TOP", sheet, "TOP", 0, -8)
	you:Hide()
	pane.you = you
	-- Your group's rooms.
	local them = UI.Words(over, UI.NameFont(L.you - 1))
	them:Hide()
	pane.them = them

	-- The width and height left for the floor.
	local function Room()
		local rim = Frame()
		return math.max(1, pane.width - 2 * rim - 2 * L.pad),
			math.max(1, pane.height - 2 * rim - 2 * L.pad - pane.clear - (pane.unplaced and L.order or 0))
	end

	-- The size of the open floor's set, in yards.
	local function Span()
		local span = pane.all.spans[pane.shown.set]
		return span.w, span.h
	end

	pane.Paint = Floors.Paint

	function pane:Hover(index)
		if self.hot == index then return end
		self.hot = index
		self:Paint()
	end

	local function Take(used)
		local mark = pane.marks[used]
		if not mark then
			mark = Mark(pane)
			pane.marks[used] = mark
		end
		mark.hover, mark.rare, mark.point, mark.start = false, nil, nil, nil
		mark.px, mark.py = nil, nil
		mark:Show()
		return mark
	end

	-- Places a texture on a tile's three corners, which can be at any angle. The texture covers the corners' bounding
	-- box, and vertex offsets move its corners from there. k: units per yard.
	local function Corners(t, floor, tile, k)
		local ulx, uly = (floor.ox + tile[2]) * k, (floor.oy + tile[3]) * k
		local llx, lly = (floor.ox + tile[4]) * k, (floor.oy + tile[5]) * k
		local urx, ury = (floor.ox + tile[6]) * k, (floor.oy + tile[7]) * k
		local lrx, lry = urx + llx - ulx, ury + lly - uly
		local x1, x2 = math.min(ulx, llx, urx, lrx), math.max(ulx, llx, urx, lrx)
		local y1, y2 = math.min(uly, lly, ury, lry), math.max(uly, lly, ury, lry)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", land, "TOPLEFT", x1, -y1)
		t:SetSize(math.max(x2 - x1, 0.01), math.max(y2 - y1, 0.01))
		t:SetVertexOffset(UPPER_LEFT_VERTEX, ulx - x1, -(uly - y1))
		t:SetVertexOffset(LOWER_LEFT_VERTEX, llx - x1, y2 - lly)
		t:SetVertexOffset(UPPER_RIGHT_VERTEX, urx - x2, -(ury - y1))
		t:SetVertexOffset(LOWER_RIGHT_VERTEX, lrx - x2, y2 - lry)
		t:Show()
	end

	-- Draws the tiles of floor `at` and its set. Skipped if nothing has changed, so a pan is cheap.
	local function Tiles(all, at, k)
		if pane.laid == all and pane.laidAt == at and pane.laidK == k and pane.laidRoom == pane.room
			and pane.laidOthers == pane.othersKey and pane.laidOver == pane.over then return end
		pane.laid, pane.laidAt, pane.laidK, pane.laidRoom, pane.laidOthers = all, at, k, pane.room, pane.othersKey
		pane.laidOver = pane.over
		local spanW, spanH = Span()
		land:SetSize(math.max(spanW * k, 1), math.max(spanH * k, 1))
		local used = 0
		for index, floor in ipairs(all) do
			local here = index == at
			for _, tile in ipairs(Beside(all, index, at) and floor.tiles or NONE) do
				used = used + 1
				local t = pane.tiles[used]
				if not t then
					t = land:CreateTexture(nil, "ARTWORK")
					pane.tiles[used] = t
				end
				t:SetTexture(tile[1])
				t:SetDrawLayer("ARTWORK", (here and 1 or 0) + (tile[8] and here and 1 or 0))
				local hot = index == pane.over
				t:SetDesaturated(not here and not hot)
				local light = here and 1 or (hot and L.hover or L.dim)
				t:SetVertexColor(light, light, light, 1)
				Corners(t, floor, tile, k)
			end
		end
		for i = used + 1, #pane.tiles do pane.tiles[i]:Hide() end
		-- A room glows by drawing its tiles again, tinted and added on top, so the glow has the room's shape. An
		-- outdoor area only has boxes.
		local glows = 0
		local floor = all[at]
		local accent = { Shy.Theme.Accent() }
		local function Glow()
			glows = glows + 1
			local g = pane.glows[glows]
			if not g then
				g = land:CreateTexture(nil, "ARTWORK", nil, 3)
				g:SetBlendMode("ADD")
				pane.glows[glows] = g
			end
			return g
		end
		local function Light(room, color, share)
			for _, index in ipairs(room and floor.rooms[room] or NONE) do
				local tile = floor.tiles[index]
				if tile then
					local g = Glow()
					g:SetTexture(tile[1])
					g:SetDesaturated(true)
					g:SetVertexColor(color[1], color[2], color[3], L.glow * share)
					Corners(g, floor, tile, k)
				end
			end
			for _, box in ipairs(room and floor.parts[room] or NONE) do
				local g = Glow()
				g:SetColorTexture(1, 1, 1, 1)
				g:SetVertexColor(color[1], color[2], color[3], L.lit * share)
				Corners(g, floor, { nil, box[1], box[2], box[1], box[2] + box[4], box[1] + box[3], box[2] }, k)
			end
		end
		for room in pairs(pane.others or NONE) do
			if room ~= pane.room then Light(room, SILVER, L.theirs) end
		end
		Light(pane.room, accent, 1)
		for i = glows + 1, #pane.glows do pane.glows[i]:Hide() end
	end

	-- Draws the open floor and everything on it, for the current zoom and center (pane.cx, pane.cy, in yards of the
	-- set). pane.k is units per yard, and pane.ox, pane.oy is where the set's corner is on the sheet.
	local function Stand()
		local all = pane.all
		local here = all[pane.floor]
		local roomW, roomH = Room()
		local spanW, spanH = Span()
		local fit = math.min(roomW / math.max(spanW, 1), roomH / math.max(spanH, 1), L.most)
		if pane.frame then
			-- The floor has just changed. A small under floor, like a crypt, opens zoomed in on itself. Leaving it
			-- resets the zoom, unless you've zoomed all the way out since.
			pane.frame = nil
			local own = math.min(roomW / math.max(here.w, 1), roomH / math.max(here.h, 1), L.most)
			if here.under and own / fit >= L.small then
				pane.zoom, pane.framed = math.min(L.deep, own / fit), true
				pane.cx, pane.cy = here.ox + here.w / 2, here.oy + here.h / 2
			elseif pane.framed then
				pane.zoom, pane.cx, pane.cy, pane.framed = 1, nil, nil, nil
			end
		end
		local k = fit * pane.zoom
		-- Keeps the map from being dragged out of view.
		local function Hold(c, span, room)
			if span * k <= room then return span / 2 end
			local half = (room / 2 - L.past) / k
			return math.max(half, math.min(span - half, c or span / 2))
		end
		pane.cx, pane.cy = Hold(pane.cx, spanW, roomW), Hold(pane.cy, spanH, roomH)
		local ox, oy = L.pad + roomW / 2 - pane.cx * k, L.pad + roomH / 2 - pane.cy * k
		pane.k, pane.ox, pane.oy = k, ox, oy
		Tiles(all, pane.floor, k)
		local inRoom = pane.room ~= nil and (here.rooms[pane.room] ~= nil or here.parts[pane.room] ~= nil)
		you:SetShown(inRoom)
		if inRoom then
			you:SetText("YOU ARE IN  " .. pane.room:upper())
			UI.Ink(you, Shy.Theme.Accent)
		end
		-- "Bob, Ann in The Grim Guzzler"
		local said = {}
		for room, names in pairs(pane.others or NONE) do
			said[#said + 1] = ("%s in %s"):format(table.concat(names, ", "), room)
		end
		table.sort(said)
		them:SetShown(#said > 0)
		if #said > 0 then
			them:SetText(table.concat(said, "   \194\183   "))
			UI.Ink(them, SILVER)
			them:ClearAllPoints()
			them:SetPoint("TOP", sheet, "TOP", 0, inRoom and -(8 + L.you + 4) or -8)
		end
		land:ClearAllPoints()
		land:SetPoint("TOPLEFT", sheet, "TOPLEFT", ox, -oy)
		-- Rooms without a texture get a plain box.
		local plates = 0
		for index, floor in ipairs(all) do
			for _, room in ipairs(Beside(all, index, pane.floor) and floor.bare or NONE) do
				plates = plates + 1
				local plate = pane.bare[plates]
				if not plate then
					plate = CreateFrame("Frame", nil, sheet)
					plate.fill = plate:CreateTexture(nil, "BACKGROUND", nil, 3)
					plate.fill:SetAllPoints()
					UI.Paint(plate.fill, C.row, 0.55)
					plate.text = UI.Text(plate, "Not pictured", UI.TYPE.small, false, C.dim)
					plate.text:SetPoint("BOTTOMLEFT", L.bare, L.bare - 1)
					pane.bare[plates] = plate
				end
				local wide, deep = math.max(room[3] * k, 1), math.max(room[4] * k, 1)
				plate:ClearAllPoints()
				plate:SetPoint("TOPLEFT", sheet, "TOPLEFT", ox + (floor.ox + room[1]) * k, -(oy + (floor.oy + room[2]) * k))
				plate:SetSize(wide, deep)
				plate:SetAlpha(index == pane.floor and 1 or L.faint)
				plate.text:SetShown(wide >= plate.text:GetStringWidth() + 2 * L.bare and deep >= 2 * L.mark)
				plate:Show()
			end
		end
		for i = plates + 1, #pane.bare do pane.bare[i]:Hide() end
		local used = 0
		local stood = {}         -- { x, y } of the marks placed so far, in sheet units
		local function Put(x, y)
			used = used + 1
			local mark = Take(used)
			-- Push it off the marks that are already placed. One push can cause another overlap, so try a few times.
			local px, py = ox + x * k, oy + y * k
			for _ = 1, 6 do
				local moved = false
				for _, other in ipairs(stood) do
					local dx, dy = px - other[1], py - other[2]
					local far = math.sqrt(dx * dx + dy * dy)
					if far < L.apart then
						-- Exactly on top of each other: pick a direction, different for each mark.
						if far < 0.01 then dx, dy, far = math.cos(used * 2.4), math.sin(used * 2.4), 1 end
						px, py = other[1] + dx / far * L.apart, other[2] + dy / far * L.apart
						moved = true
					end
				end
				if not moved then break end
			end
			stood[#stood + 1] = { px, py }
			mark:ClearAllPoints()
			mark:SetPoint("CENTER", sheet, "TOPLEFT", px, -py)
			-- The sheet clips a mark outside it, but a gamepad would still stop there.
			mark.px, mark.py = px, py
			local half = L.picked / 2
			mark:SetShown(px > -half and py > -half and px < pane.width + half and py < pane.height + half)
			return mark
		end
		local book = J.Book(pane.map)
		local cameFloor, cameX, cameY = Floors.Door(pane.map)
		local function Marks(index, floor)
			-- Where you entered replaces a rough entrance, even one on another floor.
			local wayIn
			if cameFloor then
				wayIn = cameFloor == index and { x = cameX, y = cameY, came = true } or nil
			else
				wayIn = floor.door
			end
			if wayIn then
				local mark = Put(floor.ox + wayIn.x, floor.oy + wayIn.y)
				mark.index, mark.way, mark.floor, mark.name, mark.start = nil, nil, index, Floors.START, true
				mark.under = pane.door and ("From " .. pane.door) or nil
				if wayIn.came then
					mark.under = (mark.under and (mark.under .. "\n") or "") .. "Where you came in"
				elseif wayIn.rough then
					mark.under = (mark.under and (mark.under .. "\n") or "") .. "Roughly here"
				end
			end
			for _, door in ipairs(floor.doors) do
				local mark = Put(floor.ox + door.x, floor.oy + door.y)
				mark.index, mark.way, mark.floor = nil, nil, index
				mark.name = Floors.Entry(door.what)
				mark.under = pane.door and ("From " .. pane.door) or nil
			end
			for _, rare in ipairs(index == pane.floor and floor.rares or NONE) do
				local mark = Put(floor.ox + rare.x, floor.oy + rare.y)
				mark.index, mark.way, mark.floor, mark.rare = nil, nil, index, true
				mark.name, mark.under = rare.name, "Rare: not always there"
			end
			for _, spot in ipairs(pane.spots[index]) do
				local mark = Put(floor.ox + spot.x, floor.oy + spot.y)
				local boss = book and book.bosses[spot.index]
				mark.index, mark.way, mark.floor, mark.name = spot.index, nil, index, boss and boss.name or ""
				mark.under = Floors.Under(pane, spot.index, #all > 1 and index or nil)
				if spot.rough then
					mark.under = mark.under .. "\nRoughly here, from guides"
				elseif spot.met == "looted" then
					mark.under = mark.under .. "\nWhere you looted it"
				elseif spot.met then
					mark.under = mark.under .. "\nYou met it in " .. spot.met
				end
			end
			for _, spot in ipairs(index == pane.floor and Floors.Points(pane.map)[index] or NONE) do
				local mark = Put(floor.ox + spot.x, floor.oy + spot.y)
				mark.index, mark.way, mark.floor, mark.point = nil, nil, index, spot.point
				mark.name, mark.under = spot.point.name, Floors.Says(spot.point)
			end
		end
		local Maps = Shy.Maps
		local legs = 0
		-- Route colors. Outside a run it fades from your color to gray, boss by boss. During a run only the part to
		-- the next boss has your color.
		local order = J.Order(pane.map)
		local accent = { Shy.Theme.Accent() }
		local tones = {}
		local function Tone(to)
			local step = to and J.Step(pane.map, to) or 1
			if pane.next then return to == pane.next and Shy.Theme.Accent or STEEL end
			if not tones[step] then
				local share = L.pale * (step - 1) / math.max(1, #order - 1)
				tones[step] = { accent[1] + (STEEL[1] - accent[1]) * share, accent[2] + (STEEL[2] - accent[2]) * share,
					accent[3] + (STEEL[3] - accent[3]) * share }
			end
			return tones[step]
		end
		Maps.Begin(pen, 1)
		-- Later segments are drawn on top: dim floors first, then side trips, then the main route.
		for _, own in ipairs({ false, true }) do
			for _, main in ipairs({ false, true }) do
				for index, floor in ipairs(all) do
					if (index == pane.floor) == own and Beside(all, index, pane.floor) then
						for _, path in ipairs(floor.paths) do
							if path.main == main then
								local points = path.points
								local gone = path.to ~= nil and pane.done ~= nil and pane.done[path.to] == true
								local wide = (main and own) and L.route or L.side
								if own and pane.next ~= nil and path.to == pane.next then wide = wide * L.lead end
								local alpha = (not own and L.far) or (gone and L.gone) or (main and 1 or L.quiet)
								local color = Tone(path.to)
								-- Skip points too close to the last one (L.piece).
								local ax, ay
								for j = 1, #points - 1, 2 do
									local bx, by = ox + (floor.ox + points[j]) * k, oy + (floor.oy + points[j + 1]) * k
									if not ax then
										ax, ay = bx, by
									elseif j == #points - 1 or (bx - ax) ^ 2 + (by - ay) ^ 2 >= L.piece ^ 2 then
										if own then legs = legs + 1 end
										Maps.Segment(pen, ax, ay, bx, by, wide, alpha, color, nil, Maps.JOURNEY)
										ax, ay = bx, by
									end
								end
							end
						end
					end
				end
			end
		end
		Maps.Finish(pen)
		pane.legs = legs
		-- The open floor goes first, because later marks are the ones pushed aside.
		Marks(pane.floor, here)
		for _, way in ipairs(here.ways) do
			local mark = Put(here.ox + way.x, here.oy + way.y)
			mark.index, mark.way, mark.up, mark.floor = nil, way.to, way.up, pane.floor
			mark.name = Floors.Named(pane.map) and ((way.up and "Up to %s" or "Down to %s"):format(Floors.Label(pane.map, way.to)))
				or (way.up and "Up to floor %d" or "Down to floor %d"):format(way.to)
			mark.under = nil
		end
		for index, floor in ipairs(all) do
			if index ~= pane.floor and Beside(all, index, pane.floor) then Marks(index, floor) end
		end
		if pane.unplaced then used = pane.Order(used, pane.unplaced) end
		-- Area names, after the marks they have to avoid.
		local parts = 0
		for _, named in ipairs(here.names) do
			parts = parts + 1
			local text = pane.parts[parts]
			if not text then
				text = UI.Words(written, UI.NameFont(L.part), C.text)
				pane.parts[parts] = text
			end
			text:SetText(named.name:upper())
			text:ClearAllPoints()
			local px, py = ox + (here.ox + named.x) * k, oy + (here.oy + named.y) * k + L.under
			for _, mark in ipairs(stood) do
				if math.abs(px - mark[1]) < L.clear[1] and math.abs(py + L.part / 2 - mark[2]) < L.clear[2] then py = mark[2] + L.under end
			end
			text:SetPoint("TOP", sheet, "TOPLEFT", px, -py)
			text:Show()
		end
		for i = parts + 1, #pane.parts do pane.parts[i]:Hide() end
		for i = used + 1, #pane.marks do pane.marks[i]:Hide() end
		pane.shownMarks = used
		pane:Paint()
	end

	-- A dungeon with no floors: its picture, and all bosses in the strip. one.cut is a 2:1 part of the picture, and is
	-- cropped again to the sheet's shape. Too tall is cropped a little above the middle.
	local function Strip()
		local book = J.Book(pane.map)
		local one = book and book.one
		local rim = Frame()
		local wide, tall = math.max(1, pane.width - 2 * rim), math.max(1, pane.height - 2 * rim)
		if one and one.file > 0 and one.cut then
			local l, t, r, b = one.cut[1], one.cut[2], one.cut[3], one.cut[4]
			local shape = wide / tall
			if shape >= 2 then
				local down = 2 / shape
				local top = t + (b - t) * (1 - down) * 0.4
				t, b = top, top + (b - t) * down
			else
				local across = shape / 2
				local left = l + (r - l) * (1 - across) / 2
				l, r = left, left + (r - l) * across
			end
			art:SetTexture(one.file)
			art:SetTexCoord(l, r, t, b)
			art:SetVertexColor(0.78, 0.78, 0.78, 1)
			art:Show()
		else
			art:Hide()
		end
		shade:SetShown(art:IsShown())
		local used = pane.Order(0)
		for i = used + 1, #pane.marks do pane.marks[i]:Hide() end
		pane.shownMarks = used
		pane:Paint()
	end

	-- Draws the strip. which: the bosses to show, or nil for all. used: how many marks are in use already. Returns the
	-- new count.
	function pane.Order(used, which)
		local book = J.Book(pane.map)
		local rim = Frame()
		local wide, tall = math.max(1, pane.width - 2 * rim), math.max(1, pane.height - 2 * rim)
		local every = book and #book.bosses or 0
		local count = which and #which or every
		caption:SetText(count == every and "IN THE ORDER YOU MEET THEM" or "NOT ON THE MAP YET")
		local room = wide - 2 * L.pad - L.picked
		local per = math.max(1, math.min(count, math.floor(room / L.least) + 1))
		local lines = math.max(1, math.ceil(count / per))
		per = math.ceil(count / lines)
		local stride = per > 1 and math.min(L.stride, room / (per - 1)) or 0
		local foot = 18 + pane.clear + (lines - 1) * L.line     -- from the sheet's bottom to the middle of the first line
		shade:SetHeight(math.min(tall - 2, L.band + pane.clear + (lines - 1) * L.line))
		caption:ClearAllPoints()
		caption:SetPoint("BOTTOM", sheet, "BOTTOM", 0, foot + L.picked / 2 + 10)
		local order = J.Order(pane.map)
		for place = 1, count do
			local index = which and which[place] or order[place]
			used = used + 1
			local mark = Take(used)
			local line = math.floor((place - 1) / per)
			local inLine = math.min(per, count - line * per)
			local at = (place - 1) % per
			mark:ClearAllPoints()
			mark:SetPoint("CENTER", sheet, "BOTTOM", (at - (inLine - 1) / 2) * stride, foot - line * L.line)
			mark.index, mark.way, mark.floor, mark.name = index, nil, pane.floor, book.bosses[index].name
			mark.under = Floors.Under(pane, index)
			-- A thin line back to the mark before it.
			local link = pane.links[place]
			if not link then
				link = over:CreateTexture(nil, "ARTWORK")
				UI.Paint(link, C.border, 0.9)
				link:SetHeight(1)
				pane.links[place] = link
			end
			link:SetShown(at > 0)
			if at > 0 then
				link:ClearAllPoints()
				link:SetPoint("RIGHT", mark, "CENTER", -L.picked / 2 - 2, 0)
				link:SetWidth(math.max(1, stride - L.picked - 4))
			end
		end
		for i = count + 1, #pane.links do pane.links[i]:Hide() end
		return used
	end

	function pane:Lay(width, height)
		self.width, self.height = width or self.width, height or self.height
		self:SetSize(self.width, self.height)
		Frame()
		if self.shown then
			Stand()
		elseif self.strip then
			Strip()
		end
	end

	-- x, y: units right and down from the sheet's top left.
	function pane:Zoom(factor, x, y)
		if not (self.shown and self.k) then return end
		local zoom = math.max(1, math.min(L.deep, self.zoom * factor))
		if zoom == self.zoom then return end
		local roomW, roomH = Room()
		x, y = x or (L.pad + roomW / 2), y or (L.pad + roomH / 2)
		local yardX, yardY = (x - self.ox) / self.k, (y - self.oy) / self.k
		local k = self.k / self.zoom * zoom
		self.zoom = zoom
		self.cx = yardX - (x - L.pad - roomW / 2) / k
		self.cy = yardY - (y - L.pad - roomH / 2) / k
		Stand()
	end

	-- For a gamepad. mark: the one it's on, or nil. Zooming in puts it in the middle.
	function pane:PadZoom(factor, mark)
		if not (self.shown and self.k) then return end
		if factor > 1 and mark and mark.px then
			local x, y = (mark.px - self.ox) / self.k, (mark.py - self.oy) / self.k
			self.zoom, self.cx, self.cy = math.min(L.deep, self.zoom * factor), x, y
			Stand()
		else
			self:Zoom(factor)
		end
	end
	-- Whether it can zoom in (by > 0) or out.
	function pane:CanZoom(by)
		if not (self.shown and self.k) then return false end
		if by > 0 then return self.zoom < L.deep end
		return self.zoom > 1
	end
	-- Moves the view by units right and up.
	function pane:Pan(right, up)
		if not (self.shown and self.k) or self.zoom <= 1 then return end
		self.cx, self.cy = self.cx + right / self.k, self.cy - up / self.k
		Stand()
	end

	function pane:Whole()
		if self.zoom == 1 then return end
		self.zoom, self.cx, self.cy, self.framed = 1, nil, nil, nil
		if self.shown then Stand() end
	end

	function pane:Focus(boss, asked)
		-- The window opens and focuses again for every update, and the map may have been dragged since.
		if not self.shown or self.at == boss and not asked then return end
		self.at = boss
		if self.zoom <= 1 then return end
		for index, floor in ipairs(self.all) do
			for _, spot in ipairs(self.spots[index]) do
				if spot.index == boss then
					self.cx, self.cy = floor.ox + spot.x, floor.oy + spot.y
					Stand()
					return
				end
			end
		end
	end

	function pane:Seek(name)
		self.sought = name
		if not (self.shown and name) then
			self:Paint()
			return
		end
		local x, y, count = 0, 0, 0
		for _, spot in ipairs(Floors.Points(self.map)[self.floor] or NONE) do
			if spot.point.name == name then x, y, count = x + spot.x, y + spot.y, count + 1 end
		end
		-- Zoom in on a single place. Several at once are easier to see from further out.
		if count > 0 then
			if count == 1 then self.zoom = math.max(self.zoom, L.seek) end
			self.cx, self.cy = self.shown.ox + x / count, self.shown.oy + y / count
		end
		Stand()
	end

	function pane:Open(map, floor, opts)
		opts = opts or NONE
		if map ~= self.map or opts.picked ~= self.picked then self.sought = nil end
		local all = Floors.Of(map)
		local was, wasFloor = self.all, self.floor
		self.map, self.count, self.all = map, all and #all or 0, all
		self.floor = all and math.max(1, math.min(floor or 1, #all)) or nil
		self.shown = all and all[self.floor] or nil
		self.strip = self.shown == nil and J.Book(map) ~= nil
		self.picked, self.onBoss, self.onDoor, self.onOut, self.door = opts.picked, opts.onBoss, opts.onDoor, opts.onOut, opts.door
		self.clear = opts.clear or 0
		self.tones, self.onHover, self.hot = opts.tones, opts.onHover, nil
		self.done, self.next, self.room = opts.done, opts.next, opts.room
		-- The key is so Tiles can tell when someone in your group moves.
		self.others = opts.others
		local key = {}
		for room, names in pairs(opts.others or NONE) do key[#key + 1] = room .. "=" .. table.concat(names, ",") end
		table.sort(key)
		self.othersKey = table.concat(key, ";")
		if not self.shown then
			you:Hide()
			them:Hide()
		end
		self.onFloor = opts.onFloor
		-- Another floor of the same dungeon keeps the zoom.
		if all ~= was then self.zoom, self.cx, self.cy, self.framed = 1, nil, nil, nil end
		if all ~= was or not opts.picked then self.at = nil end
		-- frame: Stand checks whether to zoom in on the new floor. framed: it did.
		self.frame = self.shown ~= nil and (all ~= was or self.floor ~= wasFloor)
		local placed
		self.spots, placed = Floors.Spots(map)
		self.unplaced = nil
		local book = J.Book(map)
		if self.shown and book then
			local without = {}
			for _, index in ipairs(J.Order(map)) do
				if not placed[index] then without[#without + 1] = index end
			end
			if #without > 0 then self.unplaced = without end
		end
		self:SetShown(self.shown ~= nil or self.strip)
		land:SetShown(self.shown ~= nil)
		art:SetShown(self.strip)
		shade:SetShown(self.strip or self.unplaced ~= nil)
		caption:SetShown(self.strip or self.unplaced ~= nil)
		written:SetShown(self.shown ~= nil)
		sheet:EnableMouseWheel(self.shown ~= nil)
		if not self.shown then
			for _, plate in ipairs(self.bare) do plate:Hide() end
		end
		if not (self.strip or self.unplaced) then
			for _, link in ipairs(self.links) do link:Hide() end
		end
		if self.shown or self.strip then self:Lay() end
	end

	-- The mouse's position, in units right and down from the sheet's top left.
	local function Cursor()
		local x, y = GetCursorPosition()
		local s = sheet:GetEffectiveScale()
		return x / s - (sheet:GetLeft() or 0), (sheet:GetTop() or 0) - y / s
	end

	-- The dim floor at a point of the sheet, or nil. The open floor covers any below it.
	function pane.Under(x, y)
		local all = pane.all
		if not (pane.shown and pane.k and all) then return nil end
		local lx, ly = (x - pane.ox) / pane.k, (y - pane.oy) / pane.k
		local here = all[pane.floor]
		if Floors.Painted(here, lx - here.ox, ly - here.oy) then return nil end
		for index, floor in ipairs(all) do
			if index ~= pane.floor and Beside(all, index, pane.floor) and Floors.Painted(floor, lx - floor.ox, ly - floor.oy) then
				return index
			end
		end
		return nil
	end

	-- Highlights the dim floor under the mouse. nil: none.
	function pane:Point(x, y)
		local over = x and pane.Under(x, y) or nil
		if over == self.over then return end
		self.over = over
		if self.shown then Stand() end
		if over then
			UI.Tip(sheet, Floors.Label(self.map, over), nil, { side = "TOP" })
		else
			UI.TipHide(sheet)
		end
	end

	-- Opens the dim floor at a point, and returns whether there was one.
	function pane:Pick(x, y)
		local over = pane.Under(x, y)
		if not (over and self.onFloor) then return false end
		self:Point(nil)
		self.onFloor(over)
		return true
	end

	local drag   -- while the left button is held: where the press and the map's center were
	-- Runs every frame while the mouse is over the sheet or dragging it.
	local function Dragged()
		if not drag then
			pane:Point(Cursor())
			return
		end
		local x, y = Cursor()
		local dx, dy = x - drag.x, y - drag.y
		if not drag.moved and dx * dx + dy * dy < L.click then return end
		drag.moved = true
		pane.cx, pane.cy = drag.cx - dx / pane.k, drag.cy - dy / pane.k
		Stand()
	end
	local function Let()
		drag = nil
		local over = sheet:IsMouseOver()
		sheet:SetScript("OnUpdate", over and Dragged or nil)
		-- OnLeave did nothing if the mouse left while dragging.
		if not over then pane:Point(nil) end
	end
	sheet:SetScript("OnEnter", function() sheet:SetScript("OnUpdate", Dragged) end)
	sheet:SetScript("OnLeave", function()
		if not drag then
			sheet:SetScript("OnUpdate", nil)
			pane:Point(nil)
		end
	end)
	sheet:SetScript("OnMouseWheel", function(_, delta)
		local x, y = Cursor()
		pane:Zoom(L.wheel ^ delta, x, y)
		-- During a drag, continue from here, or the map jumps by the distance dragged at the old zoom.
		if drag then drag.x, drag.y, drag.cx, drag.cy = x, y, pane.cx, pane.cy end
	end)
	sheet:SetScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" or not (pane.shown and pane.k) then return end
		local x, y = Cursor()
		drag = { x = x, y = y, cx = pane.cx, cy = pane.cy, moved = false }
		sheet:SetScript("OnUpdate", Dragged)
	end)
	sheet:SetScript("OnMouseUp", function(_, button)
		if button == "LeftButton" then
			local clicked = drag ~= nil and not drag.moved
			Let()
			if clicked then pane:Pick(Cursor()) end
		elseif button == "RightButton" then
			if pane.shown and pane.zoom > 1 then
				pane:Whole()
			elseif pane.onOut then
				pane.onOut()
			end
		end
	end)
	sheet:SetScript("OnHide", function()
		drag = nil
		sheet:SetScript("OnUpdate", nil)
		pane.over = nil
	end)

	Shy:On("SHY_THEME", function()
		-- laid: the glow of your room has the accent color, so Tiles has to run again.
		pane.rim, pane.laid = nil, nil
		if pane:IsShown() then pane:Lay() end
	end)
	return pane
end
