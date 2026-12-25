-- The drawn look: the game's map art.
--
-- A map is a set of base tiles, which look like blank paper, with overlays that paint each area on top. The game only
-- gives us the overlays you've explored. The rest come from Data/Fog.lua.
--
-- Zones are drawn as part of the world, not alone. The zones around the one shown are drawn too, with the
-- continent's art underneath, and soft edges blend them together. Build lists the order of these layers.
--
-- In this file:
--   painter   draws one map's art. The view has several.
--   sheet     a frame laid over the part of the view where another map goes (View.LaySheet)
--   bare      the terrain look draws this map, so nothing is drawn here
--
--   Art.New(canvas, level, over) -> painter
--   Art.Paint(painter, map, fog, bare, feather)   fog is "faded", "clear" or "hidden". feather gives it soft edges.
--   Art.Detail(painter, zoom)            picks the detail level. zoom is 1 when the whole map fits.
--   Art.Loaded()                         true once all of the map's textures have loaded

local ADDON, ns = ...
local T, View = ns.T, ns.View

local Art = {}
ns.Art = Art

-- Color of unexplored areas. `wash` is how much of the art's color to remove. Plain grey looked like a hole in the map.
local FADED = { 0.74, 0.68, 0.60, wash = 0.6 }
local SMALLEST = 16                  -- smallest texture size the game uses for overlays
local UNDER = 0.8                    -- brightness of the continent under a zone
local ROUND = 0.92                   -- brightness of the zones around it
local VIEW = 0.25                    -- how far past the view to draw neighbors, as a fraction of the view
-- Under a zone, the continent's art is enlarged until it's a blur with giant letters. Between these enlargements it
-- fades to its "wash", a blurred copy without text. Past the continent's edge there's only PAPER.
local UNDER_FADE = { from = 2.5, to = 4 }
local PAPER = { 0.675, 0.549, 0.329 }
local WASH = "Interface\\AddOns\\ShyMaps\\Media\\Terrain\\wash_"
-- "Fills" are paintings for land that no zone map covers (Data/GapFills.lua).
local GAP = "Interface\\AddOns\\ShyMaps\\Media\\GapFill\\"
local TILE = 256
local MOST_ROUND = 40                -- most neighbors drawn. That's a whole continent.
local EACH = 4                       -- new neighbors per frame
local CROSS = 0.2                    -- seconds to fade between two maps
local FEATHER = "Interface\\AddOns\\ShyMaps\\Media\\Feather"

local function Texture(list, index, frame, layer, sub)
	local t = list[index]
	if not t then
		t = frame:CreateTexture(nil, layer, nil, sub)
		list[index] = t
	end
	t:SetDrawLayer(layer, sub)
	t:ClearAllPoints()
	t:Show()
	return t
end

-- `over` is the frame level of the overlays (default level + 1).
--
-- The painter's fields:
--   root           holds everything
--   frames, tiles  a frame per detail layer, and its base tiles
--   fog, bits      the overlays' frame and textures. `used` is how many are in use.
--   ground         the background around the art
--   key            what was last painted, to skip painting the same thing again
function Art.New(canvas, level, over)
	local p = { canvas = canvas, frames = {}, tiles = {}, bits = {}, levels = {}, masks = {} }
	p.root = CreateFrame("Frame", nil, canvas)
	p.root:SetAllPoints()
	p.root:SetFrameLevel(level)
	p.ground = p.root:CreateTexture(nil, "BACKGROUND", nil, -8)
	p.fog = CreateFrame("Frame", nil, p.root)
	p.fog:SetAllPoints()
	p.fog:SetFrameLevel(over or level + 1)
	p.level, p.over = level, over
	return p
end

-- Returns the soft-edge mask for one of the painter's frames.
local function Mask(p, frame)
	local mask = p.masks[frame]
	if not mask then
		mask = frame:CreateMaskTexture()
		mask:SetTexture(FEATHER, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(p.canvas)
		p.masks[frame] = mask
	end
	return mask
end

local function Feather(p, t, frame, on)
	if on == (t.shyFeathered == frame) then return end
	if t.shyFeathered then
		t:RemoveMaskTexture(Mask(p, t.shyFeathered))
		t.shyFeathered = nil
	end
	if on then
		t:AddMaskTexture(Mask(p, frame))
		t.shyFeathered = frame
	end
end

-- Builds the same list of zoom levels Blizzard's map uses. Each level names the art layer it shows.
local function Levels(p, art)
	wipe(p.levels)
	local last = 0
	for index, layer in ipairs(art) do
		local span = (layer.maxScale or 1) - (layer.minScale or 1)
		local steps = span > 0 and 2 + (layer.additionalZoomSteps or 0) or 1
		local step = span > 0 and span / (steps - 1) or 1
		for i = 0, steps - 1 do
			last = math.max((layer.minScale or 1) + step * i, last + 0.01)
			p.levels[#p.levels + 1] = { zoom = last, layer = index }
		end
	end
end

-- Draws one overlay, tiled the way Blizzard does it. The last column and row are partial, and their texture is the
-- smallest power of two that fits. `files` holds the textures from index `first`. `used` is how many of p.bits are
-- taken, and it returns the new count.
local function Overlay(p, used, width, height, x, y, files, first, columns, tw, th, sub, faded)
	local wide, tall = columns or math.ceil(width / tw), math.ceil(height / th)
	for j = 1, tall do
		local ph, fh = th, th
		if j == tall then
			ph = height % th
			if ph == 0 then ph = th end
			fh = SMALLEST
			while fh < ph do fh = fh * 2 end
		end
		for k = 1, wide do
			local pw, fw = tw, tw
			if k == wide then
				pw = width % tw
				if pw == 0 then pw = tw end
				fw = SMALLEST
				while fw < pw do fw = fw * 2 end
			end
			local file = files[first + (j - 1) * wide + (k - 1)]
			if file then
				used = used + 1
				local t = Texture(p.bits, used, p.fog, "ARTWORK", sub)
				t:SetSize(pw, ph)
				t:SetTexCoord(0, pw / fw, 0, ph / fh)
				t.shyX, t.shyY = x + tw * (k - 1), y + th * (j - 1)
				t:SetPoint("TOPLEFT", p.canvas, "TOPLEFT", t.shyX, -t.shyY)
				Shy.UI.Mipped(t, file)
				t.shyFaded = faded or nil
				t:SetDesaturation(faded and FADED.wash or 0)
				if faded then t:SetVertexColor(FADED[1], FADED[2], FADED[3], 1) else t:SetVertexColor(1, 1, 1, 1) end
			end
		end
	end
	return used
end

local NONE = {}
local exploredScratch = {}
-- Returns the size of the map's art, or nil if it has none.
function Art.Paint(p, id, fog, bare, feather)
	local art = C_Map.GetMapArtLayers(id)
	if not (art and art[1]) then return nil end
	local first = art[1]
	local width, height = first.layerWidth, first.layerHeight
	local key = id .. ":" .. tostring(C_Map.GetMapArtID(id)) .. ":" .. tostring(fog) .. ":" .. tostring(bare) .. ":" .. tostring(feather)
	if p.key == key then return width, height end
	p.key = key
	p.map, p.fogMode, p.bare, p.feather = id, fog, bare, feather
	Levels(p, art)
	if bare then
		p.ground:Hide()
		for _, frame in ipairs(p.frames) do frame:Hide() end
		for _, t in ipairs(p.bits) do t:Hide() end
		return width, height
	end

	-- Blizzard's background around the art. Maps with soft edges have their neighbors there instead.
	local atlas = not feather and C_Map.GetMapArtBackgroundAtlas(id)
	if atlas then
		p.ground:SetAtlas(atlas, false)
		p.ground:SetSize(width * 2, height * 2)
		p.ground:ClearAllPoints()
		p.ground:SetPoint("CENTER", p.canvas, "CENTER")
		p.ground:Show()
	else
		p.ground:Hide()
	end

	-- Base tiles. Each detail layer has a frame so it can fade.
	for index, layer in ipairs(art) do
		local frame = p.frames[index]
		if not frame then
			frame = CreateFrame("Frame", nil, p.root)
			frame:SetAllPoints()
			frame:SetFrameLevel(p.level)
			p.frames[index] = frame
			p.tiles[index] = {}
		end
		frame:Show()
		local list = p.tiles[index]
		local across = math.ceil(layer.layerWidth / layer.tileWidth)
		local down = math.ceil(layer.layerHeight / layer.tileHeight)
		local files = C_Map.GetMapArtLayerTextures(id, index) or NONE
		local used = 0
		for row = 1, down do
			for col = 1, across do
				used = used + 1
				local t = Texture(list, used, frame, "BACKGROUND", math.min(7, -8 + index))
				-- More detailed layers have bigger art, so scale it down to the first layer's size.
				local kx, ky = width / layer.layerWidth, height / layer.layerHeight
				t:SetSize(layer.tileWidth * kx, layer.tileHeight * ky)
				t:SetPoint("TOPLEFT", frame, "TOPLEFT", (col - 1) * layer.tileWidth * kx, -(row - 1) * layer.tileHeight * ky)
				Shy.UI.Mipped(t, files[used])
				t:SetVertexColor(1, 1, 1, 1)
				Feather(p, t, frame, feather)
			end
		end
		for i = used + 1, #list do list[i]:Hide() end
	end
	for index = #art + 1, #p.frames do p.frames[index]:Hide() end

	-- Explored overlays from the game, then the rest from ns.fog. An overlay is identified by its first texture.
	local tw, th = first.tileWidth, first.tileHeight
	local used, explored = 0, wipe(exploredScratch)
	for _, piece in ipairs(C_MapExplorationInfo.GetExploredMapTextures(id) or NONE) do
		local files = piece.fileDataIDs or NONE
		if files[1] then explored[files[1]] = true end
		used = Overlay(p, used, piece.textureWidth, piece.textureHeight, piece.offsetX, piece.offsetY, files, 1, nil, tw, th,
			piece.isDrawOnTopLayer and 1 or 0, false)
	end
	local list = fog ~= "hidden" and ns.fog and ns.fog[C_Map.GetMapArtID(id)]
	if list then
		for _, o in ipairs(list) do
			if not explored[o[6]] then
				used = Overlay(p, used, o[1], o[2], o[3], o[4], o, 6, o[5], tw, th, -1, fog == "faded")
			end
		end
	end
	for i = 1, used do Feather(p, p.bits[i], p.fog, feather) end
	for i = used + 1, #p.bits do p.bits[i]:Hide() end
	p.used = used
	return width, height
end

-- Shows the detail layer for this zoom, and fades in the next one as you zoom toward it.
function Art.Detail(p, zoom)
	local levels = p.levels
	if #levels == 0 then return end
	local at = 1
	for i, level in ipairs(levels) do
		if zoom + 1e-6 >= level.zoom then at = i else break end
	end
	local here, next = levels[at], levels[at + 1]
	local shown = here.layer
	local rising, rise = next and next.layer ~= shown and next.layer, 0
	if rising then rise = math.max(0, math.min(1, (zoom - here.zoom) / (next.zoom - here.zoom))) end
	for index, frame in ipairs(p.frames) do
		local a = index == shown and 1 or index == rising and rise or 0
		-- The first layer always stays, so there's no gap while another fades in.
		if index == 1 then a = 1 end
		frame:SetAlpha(a)
	end
end

-- Sets the art's brightness to `k`, and the overlays' too if `overlays` is true.
local function Dim(p, k, overlays)
	for _, list in ipairs(p.tiles) do
		for _, t in ipairs(list) do t:SetVertexColor(k, k, k, 1) end
	end
	if not overlays then return end
	for i = 1, p.used or 0 do
		local t = p.bits[i]
		if t.shyFaded then t:SetVertexColor(FADED[1] * k, FADED[2] * k, FADED[3] * k, 1) else t:SetVertexColor(k, k, k, 1) end
	end
end

-- True once all of the painter's textures have loaded.
local function Ready(p)
	if not p or p.bare then return true end
	for index, list in ipairs(p.tiles) do
		if p.frames[index]:IsShown() then
			for _, t in ipairs(list) do
				if t:IsShown() and not t:IsObjectLoaded() then return false end
			end
		end
	end
	for i = 1, p.used or 0 do
		if not p.bits[i]:IsObjectLoaded() then return false end
	end
	return true
end

-- Moves a painter and its art to another parent and frame level.
local function Seat(p, parent, level, over)
	p.canvas = parent
	p.root:SetParent(parent)
	p.root:ClearAllPoints()
	p.root:SetAllPoints(parent)
	p.level = level
	p.root:SetFrameLevel(level)
	for _, frame in ipairs(p.frames) do frame:SetFrameLevel(level) end
	p.fog:SetFrameLevel(over or level + 1)
	p.over = over
	for _, mask in pairs(p.masks) do
		mask:ClearAllPoints()
		mask:SetAllPoints(parent)
	end
	for i = 1, p.used or 0 do
		local t = p.bits[i]
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", parent, "TOPLEFT", t.shyX, -t.shyY)
	end
	p.ground:ClearAllPoints()
	p.ground:SetPoint("CENTER", parent, "CENTER")
end

-- The view's painters
--
--   painter   the map shown
--   under     its continent, if it's a zone
--   round     the zones around it
--   ghost     the map you just left, while it fades out
--
-- When the map changes while you zoom or pan, `painter` and `ghost` swap, so the old art stays loaded. The new art
-- fades in once all of it has loaded.

local painter, under, ghost
local underSheet, ghostSheet
local LayFills
local wash                             -- the continent's wash: { sheet, texture, map }
local fills = { of = {} }              -- `of` holds each continent's fills. `map` is the continent they're shown for.
local base                             -- frame level of the lowest art layer
local fadeIn, fadeOut = 1, 0           -- alpha of `painter` and `ghost`
local waiting = false                  -- the new art is still loading
local dropUnder = false                -- hide `under` once the new art is in

function Art.Painter() return painter end
function Art.Sheets() return under, underSheet, ghost, ghostSheet end
function Art.Wash() return wash end
function Art.Fills() return fills end

function Art.Loaded() return Ready(painter) end

local function Info(id) return id and Shy.MapInfo(id) end

-- Returns the continent a zone or city is on. nil for any other map, or if they aren't in the same world.
local function Continent(id)
	local info = Info(id)
	if not (info and info.mapType == Enum.UIMapType.Zone) then return nil end
	while info and info.mapType > Enum.UIMapType.Continent do
		info = info.parentMapID and info.parentMapID > 0 and Info(info.parentMapID) or nil
	end
	local continent = info and info.mapType == Enum.UIMapType.Continent and info.mapID
	if continent and View.World(continent) == View.World(id) then return continent end
	return nil
end

-- The surrounding zones: { sheet, painter }. The first `roundUsed` are in use.
local round, roundUsed = {}, 0

local function Round(i)
	local r = round[i]
	if r then return r end
	local sheet = CreateFrame("Frame", nil, View.Port())
	sheet:SetFrameLevel(base + 2)
	sheet:Hide()
	-- The overlays go above the shown map's base tiles, so neighbors cover its blank paper.
	r = { sheet = sheet, painter = Art.New(sheet, base + 2, base + 5) }
	round[i] = r
	return r
end

-- Returns the map IDs of a continent's zones that have art.
local zonesOf = {}
local function Zones(continent)
	local list = zonesOf[continent]
	if list then return list end
	list = {}
	for _, child in ipairs(C_Map.GetMapChildrenInfo(continent, Enum.UIMapType.Zone) or NONE) do
		if child.mapType == Enum.UIMapType.Zone and C_Map.GetMapArtLayers(child.mapID) then list[#list + 1] = child.mapID end
	end
	zonesOf[continent] = list
	return list
end

-- Near returns the other zones in or near the view, closest to its middle first, as { id, d }. It runs on every frame
-- of a pan, so all its tables are reused.
--
-- `laid` is what LayRound last did: the map, the fog setting and the zones in order. n = -1 forces it to run again.
local NEAR = { found = {}, pool = {}, laid = { n = -1 }, want = {}, free = {}, held = {}, used = {}, order = {} }
function NEAR.Nearer(a, b) return a.d < b.d end
local function Near(map, continent)
	local found, pool, count = NEAR.found, NEAR.pool, 0
	for i = #found, 1, -1 do found[i] = nil end
	local world, n0, w0, n1, w1 = View.World(map)
	if not (world and continent) then return found end
	local left, right, top, bottom = View.Shown()
	local vw1, vw2 = w0 + left * (w1 - w0), w0 + right * (w1 - w0)
	local vn1, vn2 = n0 + top * (n1 - n0), n0 + bottom * (n1 - n0)
	local nlo, nhi, wlo, whi = math.min(vn1, vn2), math.max(vn1, vn2), math.min(vw1, vw2), math.max(vw1, vw2)
	local mn, mw = (nhi - nlo) * VIEW, (whi - wlo) * VIEW
	local midN, midW = (nlo + nhi) / 2, (wlo + whi) / 2
	nlo, nhi, wlo, whi = nlo - mn, nhi + mn, wlo - mw, whi + mw
	for _, id in ipairs(Zones(continent)) do
		if id ~= map then
			local cw, cn0, cw0, cn1, cw1 = View.World(id)
			if cw == world then
				local over = math.max(0, math.min(nhi, math.max(cn0, cn1)) - math.max(nlo, math.min(cn0, cn1)))
					* math.max(0, math.min(whi, math.max(cw0, cw1)) - math.max(wlo, math.min(cw0, cw1)))
				if over > 0 then
					count = count + 1
					local entry = pool[count]
					if not entry then
						entry = {}
						pool[count] = entry
					end
					entry.id, entry.d = id, ((cn0 + cn1) / 2 - midN) ^ 2 + ((cw0 + cw1) / 2 - midW) ^ 2
					found[count] = entry
				end
			end
		end
	end
	table.sort(found, NEAR.Nearer)
	for i = MOST_ROUND + 1, #found do found[i] = nil end
	return found
end

-- Draws the zones around the map. Zones already drawn keep their painter. At most EACH new ones are painted per call,
-- and roundMore is true while some are left.
local roundMore
local function LayRound(map, continent)
	local list = Near(map, continent)
	local laid, count = NEAR.laid, #list
	local same = laid.n == count and laid.map == map and laid.fog == T.db.fog
	for i = 1, same and count or 0 do
		if laid[i] ~= list[i].id then
			same = false
			break
		end
	end
	if same then return end
	laid.n, laid.map, laid.fog = count, map, T.db.fog
	for i = 1, count do laid[i] = list[i].id end
	local want, free = wipe(NEAR.want), wipe(NEAR.free)
	for i = 1, count do want[list[i].id] = true end
	for i = 1, #round do
		local r = round[i]
		if not (r.painter.map and want[r.painter.map] and r.painter.fogMode == T.db.fog) then free[#free + 1] = r end
	end
	local held = wipe(NEAR.held)
	for i = 1, #round do
		local r = round[i]
		if r.painter.map and want[r.painter.map] and r.painter.fogMode == T.db.fog then held[r.painter.map] = r end
	end
	roundUsed, roundMore = 0, false
	local used, painted = wipe(NEAR.used), 0
	for i = 1, count do
		local near = list[i]
		local r = held[near.id]
		if not r and painted < EACH then
			painted = painted + 1
			r = table.remove(free, 1) or Round(#round + 1)
			Art.Paint(r.painter, near.id, T.db.fog, false, true)
			Art.Detail(r.painter, 1)
			Dim(r.painter, ROUND, true)
		end
		if r then
			used[r] = true
			r.sheet:Show()
			roundUsed = roundUsed + 1
		else
			roundMore = true
		end
	end
	if roundMore then laid.n = -1 end
	-- Sort `round` so the ones in use come first.
	local order = wipe(NEAR.order)
	for i = 1, #round do
		local r = round[i]
		if used[r] then order[#order + 1] = r end
	end
	for i = 1, #round do
		local r = round[i]
		if not used[r] then
			order[#order + 1] = r
			r.sheet:Hide()
		end
	end
	for i = 1, #order do round[i] = order[i] end
end

-- Returns the map IDs of the surrounding zones drawn now, and their painters by map ID.
function Art.Round()
	local list, by = {}, {}
	for i = 1, roundUsed do
		local p = round[i].painter
		if round[i].sheet:IsShown() then
			list[#list + 1] = p.map
			by[p.map] = p
		end
	end
	return list, by
end

-- Returns how much the continent's art is enlarged under the zone shown, in screen units per art pixel.
local function Blown()
	local map = View.Map()
	local _, n0, w0, n1, w1 = View.World(map)
	local _, cn0, cw0, cn1, cw1 = View.World(under and under.map)
	if not (n0 and cn0) or w0 == w1 then return 0 end
	return View.Scale() * math.abs(cw1 - cw0) / math.abs(w1 - w0)
end

-- Returns the color for the view's background, or nil if this map doesn't need one.
function Art.Paper()
	return painter and painter.feather and not painter.bare and PAPER or nil
end

-- Returns a continent's fills: { prefix, box, w, h, cols, tiles }. `box` is left, top, right, bottom as fractions of
-- the continent map. The data has them as fractions of the world map.
local function FillsOf(continent)
	local list = fills.of[continent]
	if list then return list end
	list = {}
	fills.of[continent] = list
	local data = ns.data and ns.data.gapFills
	local l, r, t, b = C_Map.GetMapRectOnMap(continent, C_Map.GetFallbackWorldMapID())
	if not (data and l and r and t and b and r > l and b > t) then return list end
	for _, x in ipairs(data) do
		local box = x[2]
		local u0, v0 = (box[1] - l) / (r - l), (box[2] - t) / (b - t)
		local u1, v1 = (box[3] - l) / (r - l), (box[4] - t) / (b - t)
		local mu, mv = (u0 + u1) / 2, (v0 + v1) / 2
		if mu > 0 and mu < 1 and mv > 0 and mv < 1 then
			list[#list + 1] = { prefix = x[1], box = { u0, v0, u1, v1 }, w = x[3], h = x[4], cols = x[5], tiles = x[6] }
		end
	end
	return list
end

-- Creates a fill's textures. `aw` and `ah` are the size of the continent's art. The last column and row are partial.
local function Tiles(fill, aw, ah)
	local u0, v0, u1, v1 = unpack(fill.box)
	local sx, sy = (u1 - u0) * aw / fill.w, (v1 - v0) * ah / fill.h
	fill.textures = {}
	for _, i in ipairs(fill.tiles) do
		local col, row = (i - 1) % fill.cols, math.floor((i - 1) / fill.cols)
		local pw, ph = math.min(TILE, fill.w - col * TILE), math.min(TILE, fill.h - row * TILE)
		local t = fills.sheet:CreateTexture(nil, "ARTWORK")
		t:SetTexture(GAP .. fill.prefix .. "_" .. i)
		t:SetTexCoord(0, pw / TILE, 0, ph / TILE)
		t:SetPoint("TOPLEFT", fills.sheet, "TOPLEFT", u0 * aw + col * TILE * sx, -(v0 * ah + row * TILE * sy))
		t:SetSize(pw * sx, ph * sy)
		fill.textures[#fill.textures + 1] = t
	end
end

-- Shows the continent's fills that are in or near the view. Pass nil to hide them all.
LayFills = function(continent)
	local list = continent and ns.data and ns.data.gapFills and FillsOf(continent)
	if not (list and #list > 0 and View.LaySheet(fills.sheet, continent)) then
		fills.sheet:Hide()
		return
	end
	local map = View.Map()
	local zx1, zx2, zy1, zy2
	if fills.rectMap == map and fills.rectCont == continent then
		zx1, zx2, zy1, zy2 = fills.zx1, fills.zx2, fills.zy1, fills.zy2
	else
		zx1, zx2, zy1, zy2 = C_Map.GetMapRectOnMap(map, continent)
		fills.rectMap, fills.rectCont = map, continent
		fills.zx1, fills.zx2, fills.zy1, fills.zy2 = zx1, zx2, zy1, zy2
	end
	if not (zx1 and zx2 and zy1 and zy2) then
		fills.sheet:Hide()
		return
	end
	-- The view as fractions of the continent map, extended by VIEW.
	local left, right, top, bottom = View.Shown()
	local x1, x2 = zx1 + left * (zx2 - zx1), zx1 + right * (zx2 - zx1)
	local y1, y2 = zy1 + top * (zy2 - zy1), zy1 + bottom * (zy2 - zy1)
	local mx, my = (x2 - x1) * VIEW, (y2 - y1) * VIEW
	x1, x2, y1, y2 = x1 - mx, x2 + mx, y1 - my, y2 + my
	local aw, ah = fills.sheet:GetWidth(), fills.sheet:GetHeight()
	for i = 1, #list do
		local fill = list[i]
		local box = fill.box
		local u0, v0, u1, v1 = box[1], box[2], box[3], box[4]
		local seen = u1 > x1 and u0 < x2 and v1 > y1 and v0 < y2
		if seen and not fill.textures then Tiles(fill, aw, ah) end
		if fill.textures and fill.shown ~= seen then
			fill.shown = seen
			local textures = fill.textures
			for j = 1, #textures do textures[j]:SetShown(seen) end
		end
	end
	-- Hide the previous continent's fills.
	if fills.map ~= continent then
		for id, other in pairs(fills.of) do
			if id ~= continent then
				for _, fill in ipairs(other) do
					if fill.textures and fill.shown then
						fill.shown = false
						for _, t in ipairs(fill.textures) do t:Hide() end
					end
				end
			end
		end
		fills.map = continent
	end
	fills.sheet:Show()
end

-- Places every sheet for the current pan and zoom. Runs on each step of either.
local function Sheets()
	if under and under.map and underSheet:IsShown() then
		local blown = Blown()
		underSheet:SetAlpha(math.max(0, math.min(1, (UNDER_FADE.to - blown) / (UNDER_FADE.to - UNDER_FADE.from))))
	end
	if painter and painter.feather and View.Map() then LayRound(View.Map(), under and under.map) end
	if under and under.map and underSheet:IsShown() then
		if not View.LaySheet(underSheet, under.map) then underSheet:Hide() end
	end
	LayFills(under and under.map and underSheet:IsShown() and under.map or nil)
	-- The wash only shows through once the continent's art is fading.
	local washed = wash.map ~= nil and underSheet:IsShown() and underSheet:GetAlpha() < 1
	if washed and not View.LaySheet(wash.sheet, wash.map) then washed = false end
	wash.sheet:SetShown(washed)
	for i = 1, roundUsed do
		local r = round[i]
		if not View.LaySheet(r.sheet, r.painter.map) then r.sheet:Hide() end
	end
	if ghost and ghostSheet:IsShown() then
		if not (ghost.map and View.LaySheet(ghostSheet, ghost.map)) then ghostSheet:Hide() end
	end
end

-- Draws the map shown and everything around it. `keep` leaves the old continent there until the new art is in.
local function Repaint(keep)
	local map = View.Map()
	if not (painter and map) then return end
	local bare = ns.Terrain and ns.Terrain.Draws(map) or false
	local below = not bare and Continent(map)
	-- A city's map has no overlays, only base tiles. They have to go above the overlays of the zone around it.
	local level = base + (not bare and ns.cities and ns.cities[map] and 6 or 3)
	if painter.level ~= level then Seat(painter, View.Land(), level, base + 6) end
	Art.Paint(painter, map, T.db.fog, bare, below and true or false)
	if not bare then Art.Detail(painter, View.Scale() / View.Fit()) end
	if below then
		if under.map ~= below or under.fogMode ~= T.db.fog then
			Art.Paint(under, below, T.db.fog, false, false)
			Art.Detail(under, 1)
			Dim(under, UNDER)
		end
		if wash.map ~= below then
			wash.map = ns.wash and ns.wash[below] and below or nil
			if wash.map then wash.texture:SetTexture(WASH .. below) end
		end
		underSheet:Show()
		dropUnder = false
	elseif keep and underSheet:IsShown() then
		dropUnder = true
	else
		underSheet:Hide()
		wash.sheet:Hide()
	end
	NEAR.laid.n = -1
	LayRound(map, below)
	Sheets()
end

local function Build()
	-- Frame levels, from the bottom:
	--   base - 1        the continent's wash
	--   base, base + 1  the continent's tiles and overlays
	--   base + 2        base tiles of the zones around the map
	--   base + 3        base tiles of the map
	--   base + 4        fills
	--   base + 5        overlays of the zones around the map
	--   base + 6        overlays of the map, or all of a city's art (Repaint)
	--   base + 7, + 8   the map you left, fading out
	base = View.Level("PIN_FRAME_LEVEL_MAP_EXPLORATION") - 6
	painter = Art.New(View.Land(), base + 3, base + 6)
	local port = View.Port()
	underSheet = CreateFrame("Frame", nil, port)
	underSheet:SetFrameLevel(base)
	underSheet:Hide()
	under = Art.New(underSheet, base)
	wash = { sheet = CreateFrame("Frame", nil, port) }
	wash.sheet:SetFrameLevel(base - 1)
	wash.sheet:Hide()
	wash.texture = wash.sheet:CreateTexture(nil, "BACKGROUND")
	wash.texture:SetAllPoints()
	ghostSheet = CreateFrame("Frame", nil, port)
	ghostSheet:SetFrameLevel(base + 7)
	ghostSheet:Hide()
	ghost = Art.New(ghostSheet, base + 7)
	fills.sheet = CreateFrame("Frame", nil, port)
	fills.sheet:SetFrameLevel(base + 4)
	fills.sheet:Hide()
end

-- The map changed while zooming or panning. Swaps `painter` and `ghost` and starts the fade. The terrain look doesn't
-- need this.
local function Step(was, map)
	local drawn = not (ns.Terrain and (ns.Terrain.Draws(was) or ns.Terrain.Draws(map)))
	if not (drawn and was and View.World(was) and painter.map == was) then
		Repaint(false)
		return
	end
	local shown = painter.root:GetAlpha()
	painter, ghost = ghost, painter
	Seat(ghost, ghostSheet, base + 7)
	Seat(painter, View.Land(), base + 3, base + 6)
	ghost.root:SetAlpha(shown)
	ghostSheet:SetAlpha(1)
	ghostSheet:Show()
	-- Tick fades it in once it has loaded.
	painter.root:SetAlpha(0)
	Repaint(true)
	waiting, fadeIn, fadeOut = true, 0, 1
end

ns.Layer({
	id = "art",
	Use = function(on)
		if on and not painter then Build() end
		if not on and ghostSheet then
			ghostSheet:Hide()
			underSheet:Hide()
			wash.sheet:Hide()
			fills.sheet:Hide()
			roundUsed, roundMore = 0, false
			for _, r in ipairs(round) do r.sheet:Hide() end
		end
	end,
	Map = function()
		if View.rebased then
			Step(View.was, View.Map())
		else
			Repaint(false)
			ghostSheet:Hide()
			waiting, dropUnder = false, false
			fadeIn, fadeOut = 1, 0
			painter.root:SetAlpha(1)
		end
	end,
	Scale = function(s)
		if painter and View.Map() and not painter.bare then Art.Detail(painter, s / View.Fit()) end
		Sheets()
	end,
	Pan = Sheets,
	Close = function()
		roundMore = false
		if ghostSheet then ghostSheet:Hide() end
		waiting, dropUnder = false, false
		fadeIn, fadeOut = 1, 0
		if painter then painter.root:SetAlpha(1) end
	end,
	Tick = function(dt)
		if roundMore then
			if painter and painter.feather and View.IsOpen() and View.Map() then Sheets() else roundMore = false end
		end
		if waiting then
			if not (Ready(painter) and (not underSheet:IsShown() or Ready(under))) then return true end
			waiting = false
		end
		if fadeIn < 1 then
			fadeIn = math.min(1, fadeIn + dt / CROSS)
			painter.root:SetAlpha(fadeIn)
			return true
		end
		if dropUnder then
			dropUnder = false
			underSheet:Hide()
			wash.sheet:Hide()
		end
		if fadeOut > 0 then
			fadeOut = math.max(0, fadeOut - dt / CROSS)
			ghostSheet:SetAlpha(fadeOut)
			if fadeOut == 0 then ghostSheet:Hide() end
		end
		return roundMore or fadeOut > 0
	end,
})

ns.OnApply(function()
	if not (painter and View.IsOpen()) then return end
	local map = View.Map()
	local bare = ns.Terrain and ns.Terrain.Draws(map) or false
	if painter.fogMode ~= T.db.fog or painter.bare ~= bare then Repaint(false) end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("MAP_EXPLORATION_UPDATED")
events:SetScript("OnEvent", function()
	-- You explored something. Clear the keys so every painter paints again.
	if painter then painter.key, under.key, ghost.key = nil, nil, nil end
	for _, r in ipairs(round) do r.painter.key, r.painter.map = nil, nil end
	if View.IsOpen() then
		Repaint(false)
		View.Wake()
	end
end)

