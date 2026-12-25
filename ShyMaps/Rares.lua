-- Rare creatures on zone maps. The data comes from ShyQuest, or from ShyScanner without it.
--
-- A rare with several places is one mark with a number (`spread`), unless a hunt (Hunt.lua) is leading you to it. Then
-- there is one mark per place, numbered in the order you go.
--
-- Clicking a mark looks at that rare alone (Look, `held`): the rest of the map fades out (View.Focus), and the view
-- moves to show you and every place the rare turns up. Copies of the mark fly out to those places, and a panel with
-- the turning model and buttons appears (`plate`). Let ends it.
--
-- Points from ShyQuest are map shares times 9999. `spots` are plain map shares.

local ADDON, ns = ...
local T, View = ns.T, ns.View
local UI = Shy.UI

local Rares = {}
ns.Rares = Rares

local K = {
	ART = "rare",
	MARK = ns.MarkSide("glyph"),
	-- sign: the icon's size. lift: how much white to mix into its color. pile: the fainter icons behind a mark with
	-- several places. back: the shade behind the number.
	LOOK = {
		sign = ns.MarkSide("glyph"), lift = 0.25,
		pile = { step = 3.5, size = 0.9, alpha = 0.55, fade = 0.18 },
		back = { alpha = 0.6, wide = 16, tall = 13 },
	},
	NEAR = 0.012,           -- places closer together than this count as one (map share)
	SPREAD = 3,             -- from this many places, a rare gets a single mark with a number
	FLY = 0.25,             -- seconds for the copies to fly out or back
	SHOW = 0.2,             -- seconds for the panel to fade in or out
	SLIDE = 28,             -- how far the panel slides while it fades
	PULSE = 1.8,            -- seconds between pulses of a copy's ring
	-- How the view is framed (Aim).
	LEAST = 0.2,            -- show at least this share of the map
	MOST = 4,               -- the closest zoom (1 shows the whole map)
	EDGE = 0.1,             -- empty border, as a share of the free area
	MARGIN = 12,            -- from the panel to the map's edges
	GAP = 16,               -- from the panel to the area left for the map
	CORNER = 96,            -- kept free at the bottom right for the panel in Controls.lua
	SIDE = { share = 0.3, least = 190, most = 280, tall = 1.55 },   -- the panel at the left or right. Sets its width
	LOW = { share = 0.34, least = 140, most = 200, wide = 2.6 },    -- at the top or bottom. Sets its height
	SIDES = { "right", "left", "bottom", "top" },                    -- in order of preference
	GLOW = Shy.MEDIA .. "Glow",
	RING = Shy.MEDIA .. "TalkRing",
	DASH = Shy.MEDIA .. "Dash",
	PERIOD = 14,            -- length of a dash and its gap, in screen units
	FLOW = 1.4,             -- how fast the path's dashes move, in dashes per second
	TRAIL = 0.8,            -- the same for the line from you
	TRAIL_EVERY = 0.1,      -- seconds between updates of the line from you
	BACK = 0.45,            -- the longest wait, in seconds, before the rest of the map fades back in
	AFAR = { from = 0.65, to = 0.5 },   -- marks fade out between these zooms (1 shows the whole map)
	STEP = 150,             -- yards between the places to check along a rare's path
	LED = 0.55,             -- glow behind the place you're led to. Under the mouse it's 1
	CHECKED = 0.45,         -- alpha of a place you've already checked
	EACH = 4,               -- how many rares to add per step while the map opens
	BUTTON = 24,            -- height of the panel's buttons
}

local marks, copies, lines = {}, {}, {}
local Stand
local usedMarks, usedCopies, usedLines = 0, 0, 0
-- View.Lift is a layer that stays visible while the rest of the map fades.
local sheet                 -- the lines, on the lift
local beacon                -- the light around you, on the lift
local plate                 -- the panel
local catch                 -- covers the map while a rare is looked at, to end it on a click or the wheel
local held                  -- the mark looked at
local was                   -- the view before it: { map, x, y, zoom, following }
local fly = { t = 0, want = 0 }    -- the copies: 0 is at their mark (`from`), 1 is at their places
local show = { t = 0, want = 0 }   -- the panel: 0 is hidden, 1 is fully shown
local flow, pulse = 0, 0
local trail = { t = 0, on = false, pair = nil, next = 0 }   -- the line from you. next: when to update it
local you                   -- { x, y }: where you were when the line was drawn
local glide                 -- from Aim: where to move the view once the rest has faded out
local leaving               -- when the rest fades back in, at the latest. Set while the view goes back
local stale = false         -- the zoom changed while the marks were hidden, so they need placing again
local relay = false         -- the hunt changed while a rare was looked at. Lay all marks again afterwards

-- Turns ShyQuest's points into spots, leaving out ones too close to another.
local function Spots(points)
	local out = {}
	for i = 1, #points - 1, 2 do
		local x, y = points[i] / 9999, points[i + 1] / 9999
		local near = false
		for j = 1, #out - 1, 2 do
			if (out[j] - x) ^ 2 + (out[j + 1] - y) ^ 2 < K.NEAR ^ 2 then
				near = true
				break
			end
		end
		if not near then out[#out + 1], out[#out + 2] = x, y end
	end
	return out
end

-- The spot closest to the average of them all.
local function Middle(spots)
	local mx, my, n = 0, 0, #spots / 2
	for i = 1, #spots - 1, 2 do mx, my = mx + spots[i], my + spots[i + 1] end
	mx, my = mx / n, my / n
	local best, bx, by = math.huge, spots[1], spots[2]
	for i = 1, #spots - 1, 2 do
		local d = (spots[i] - mx) ^ 2 + (spots[i + 1] - my) ^ 2
		if d < best then best, bx, by = d, spots[i], spots[i + 1] end
	end
	return bx, by
end

local function Ease(t) return t * t * (3 - 2 * t) end

local function Color(rare)
	local c = ns.LevelColor(rare.low or 0, rare.high or 0)
	return { c.r, c.g, c.b }
end

local function Paint(icon, color)
	local lift = K.LOOK.lift
	icon:SetDesaturated(true)
	icon:SetVertexColor(color[1] + (1 - color[1]) * lift, color[2] + (1 - color[2]) * lift, color[3] + (1 - color[3]) * lift)
end

-- Calls fn(x, y) for each spot of a mark, or each point of its path.
local function Each(mark, fn)
	if mark.path then
		for _, stretch in ipairs(mark.path) do
			for j = 1, #stretch - 1, 2 do fn(stretch[j] / 9999, stretch[j + 1] / 9999) end
		end
	else
		for i = 1, #mark.spots - 1, 2 do fn(mark.spots[i], mark.spots[i + 1]) end
	end
end

local function Nearest(mark, x, y)
	local best, bx, by = math.huge, nil, nil
	Each(mark, function(px, py)
		local d = (px - x) ^ 2 + (py - y) ^ 2
		if d < best then best, bx, by = d, px, py end
	end)
	return bx, by
end

local function Yards(map, ax, ay, bx, by)
	local wide, tall = C_Map.GetMapWorldSize(map)
	if not (wide and wide > 0 and tall and tall > 0) then return nil end
	return math.sqrt(((bx - ax) * wide) ^ 2 + ((by - ay) * tall) ^ 2)
end

-- Hunting one (Hunt.lua)

-- The places to look for a rare: its spots, or a point every STEP yards along its path. The second value is true for a
-- path.
local function Checks(mark)
	if not mark.path then return mark.spots, false end
	local wide, tall = C_Map.GetMapWorldSize(View.Map())
	if not (wide and wide > 0 and tall and tall > 0) then wide, tall = 1, 1 end
	local out, gone, lx, ly = {}, math.huge, nil, nil
	for _, stretch in ipairs(mark.path) do
		for j = 1, #stretch - 1, 2 do
			local x, y = stretch[j] / 9999, stretch[j + 1] / 9999
			if lx then gone = gone + math.sqrt(((x - lx) * wide) ^ 2 + ((y - ly) * tall) ^ 2) end
			lx, ly = x, y
			if gone >= K.STEP then
				out[#out + 1], out[#out + 2] = x, y
				gone = 0
			end
		end
	end
	if lx and gone > K.STEP / 2 then out[#out + 1], out[#out + 2] = lx, ly end
	return out, true
end

-- The hunt, if it's for this mark's rare and on the map shown.
local function Chased(mark)
	local now = ns.Hunt and ns.Hunt.Now()
	return now and mark and mark.rare and now.rare.id == mark.rare.id and now.map == View.Map() and now or nil
end

-- The label of the button that starts a hunt.
local function Offer(mark)
	if mark.path then return "Take me along its path" end
	return #mark.spots > 2 and "Take me to each place" or "Take me there"
end

local function Begin(mark)
	if not (ns.Hunt and mark and mark.rare) then return end
	local places, walks = Checks(mark)
	if not ns.Hunt.Start(mark.rare, View.Map(), places, walks) then T:Print("Nothing can take you there right now.") end
end

-- Where the view goes

-- For one axis: moves the view's middle `c` so the map covers the free area from a to b, or centers the map there if
-- it's smaller. size is the size of the view and span of the map, both in screen units. View.lua limits a focused view
-- the same way, so without this the view would end up somewhere else than Aim worked out.
local function Held(c, span, a, b, size)
	local lo = 0.5 - ((a + b) / 2 - size / 2) / span
	local hi = lo
	if span > b - a then lo, hi = (size / 2 - a) / span, 1 - (b - size / 2) / span end
	return math.max(lo, math.min(hi, c))
end

-- The panel's place on one side of the view, from its top left. pw, ph: the size of the view. It stays clear of the
-- bottom right corner (K.CORNER).
local function PlateRect(side, pw, ph)
	if side == "left" then
		local w = math.max(K.SIDE.least, math.min(K.SIDE.most, pw * K.SIDE.share))
		local h = math.min(ph - 2 * K.MARGIN, w * K.SIDE.tall)
		return { x = K.MARGIN, y = (ph - h) / 2, w = w, h = h }
	elseif side == "right" then
		local w = math.max(K.SIDE.least, math.min(K.SIDE.most, pw * K.SIDE.share))
		local h = math.min(ph - K.MARGIN - K.CORNER, w * K.SIDE.tall)
		return { x = pw - w - K.MARGIN, y = K.MARGIN, w = w, h = h }
	end
	local h = math.max(K.LOW.least, math.min(K.LOW.most, ph * K.LOW.share))
	local w = math.min(pw - 2 * K.MARGIN, h * K.LOW.wide)
	if side == "top" then return { x = (pw - w) / 2, y = K.MARGIN, w = w, h = h } end
	return { x = K.MARGIN, y = ph - h - K.MARGIN, w = math.min(w, pw - K.MARGIN - K.CORNER * 2), h = h }
end

-- Works out how to show a rare: which side the panel goes on, and the view that fits you and all its places beside it.
-- It tries every side and takes the one that hides the fewest places, then the closest zoom.
-- Returns { side, rect, room, k, x, y }: room is the area left for the map, k the scale, x and y the view's middle.
local function Aim(mark)
	local map = View.Map()
	local w, h = View.Size()
	local fit, deep = View.Fit(), View.Deep()
	local port = View.Port()
	local pw, ph = port:GetWidth(), port:GetHeight()
	if not (map and w and fit and pw > 0 and ph > 0) then return nil end
	local points = { mark.sx, mark.sy }
	Each(mark, function(x, y) points[#points + 1], points[#points + 2] = x, y end)
	local mx, my = View.PlayerAt(map)
	if mx then points[#points + 1], points[#points + 2] = mx, my end
	local x1, x2, y1, y2 = math.huge, -math.huge, math.huge, -math.huge
	for i = 1, #points - 1, 2 do
		x1, x2 = math.min(x1, points[i]), math.max(x2, points[i])
		y1, y2 = math.min(y1, points[i + 1]), math.max(y2, points[i + 1])
	end
	if x2 - x1 < K.LEAST then x1, x2 = (x1 + x2 - K.LEAST) / 2, (x1 + x2 + K.LEAST) / 2 end
	if y2 - y1 < K.LEAST then y1, y2 = (y1 + y2 - K.LEAST) / 2, (y1 + y2 + K.LEAST) / 2 end
	local best
	for _, side in ipairs(K.SIDES) do
		local rect = PlateRect(side, pw, ph)
		local left, top, right, bottom = 0, 0, pw, ph
		if side == "right" then right = rect.x - K.GAP
		elseif side == "left" then left = rect.x + rect.w + K.GAP
		elseif side == "bottom" then bottom = rect.y - K.GAP
		else top = rect.y + rect.h + K.GAP end
		local k = math.min((right - left) * (1 - 2 * K.EDGE) / ((x2 - x1) * w), (bottom - top) * (1 - 2 * K.EDGE) / ((y2 - y1) * h))
		local whole = math.min(fit, (right - left) / w, (bottom - top) / h)
		k = math.max(whole, math.min(fit * K.MOST, deep or fit * K.MOST, k))
		local cx = Held((x1 + x2) / 2 - ((left + right) / 2 - pw / 2) / (w * k), w * k, left, right, pw)
		local cy = Held((y1 + y2) / 2 - ((top + bottom) / 2 - ph / 2) / (h * k), h * k, top, bottom, ph)
		local astray = 0
		for i = 1, #points - 1, 2 do
			local px, py = pw / 2 + (points[i] - cx) * w * k, ph / 2 + (points[i + 1] - cy) * h * k
			local under = px > rect.x - K.GAP and px < rect.x + rect.w + K.GAP and py > rect.y - K.GAP and py < rect.y + rect.h + K.GAP
			if under or px < 0 or px > pw or py < 0 or py > ph then astray = astray + 1 end
		end
		if not best or astray < best.astray or (astray == best.astray and k > best.k * 1.02) then
			best = { side = side, rect = rect, room = { left = left, top = top, right = right, bottom = bottom }, k = k,
				x = cx, y = cy, astray = astray }
		end
	end
	return best
end

-- The lines: the rare's path, and one from you to the nearest place

-- A dark line with a colored one on top.
local function Pair()
	local pair = { sheet:CreateLine(nil, "ARTWORK", nil, 1), sheet:CreateLine(nil, "ARTWORK", nil, 2) }
	for _, line in ipairs(pair) do line:SetTexture(K.DASH, "REPEAT", "CLAMP") end
	return pair
end

local function Line(i)
	local pair = lines[i]
	if pair then return pair end
	pair = Pair()
	lines[i] = pair
	return pair
end

-- Moves the dashes along the lines.
local function Flow()
	for i = 1, usedLines do
		local pair = lines[i]
		for _, line in ipairs(pair) do line:SetTexCoord(-flow, pair.tiles - flow, 0, 1) end
	end
	local pair = trail.pair
	if pair and trail.on then
		for _, line in ipairs(pair) do line:SetTexCoord(-trail.t, pair.tiles - trail.t, 0, 1) end
	end
end

-- Places a pair of lines. ax to by are map shares.
local function Segment(pair, ax, ay, bx, by, color, thick, faint)
	local w, h = View.Size()
	local s = View.Scale()
	ax, ay, bx, by = ax * w, ay * h, bx * w, by * h
	for _, line in ipairs(pair) do
		line:SetStartPoint("TOPLEFT", sheet, ax, -ay)
		line:SetEndPoint("TOPLEFT", sheet, bx, -by)
		line:Show()
	end
	pair.tiles = math.max(1, math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) * s / K.PERIOD)
	pair[1]:SetVertexColor(0, 0, 0, faint and 0.5 or 0.65)
	pair[1]:SetThickness(thick * 2 / s)
	UI.Tint(pair[2], color, faint and 0.9 or 1)
	pair[2]:SetThickness(thick / s)
end

-- yards: to the nearest place, or nil if you aren't on this map.
local function Away(mark, yards)
	if not yards then return nil end
	if yards < 30 then return "You're there now" end
	local said = ("%d yd"):format(math.floor(yards / 10 + 0.5) * 10)
	if mark.path then return "Its path is " .. said .. " from you" end
	if #mark.spots > 2 then return "The nearest is " .. said .. " from you" end
	return said .. " from you"
end

local function Words(row, glyph, text)
	row.text:SetText(text or "")
	row:SetShown(text ~= nil)
	if glyph then Shy.Hover.Glyph(row.glyph, glyph, 13) end
end

-- Draws the line from you and writes the distance on the panel.
local function LayTrail()
	local map = View.Map()
	local x, y = View.PlayerAt(map)
	you = x and { x, y } or nil
	local nx, ny
	if held and x then nx, ny = Nearest(held, x, y) end
	local yards = nx and Yards(map, x, y, nx, ny)
	trail.on = yards ~= nil and yards >= 30 and View.Size() ~= nil
	if trail.on then
		trail.pair = trail.pair or Pair()
		Segment(trail.pair, x, y, nx, ny, Shy.Theme.light, 2, true)
	elseif trail.pair then
		trail.pair[1]:Hide()
		trail.pair[2]:Hide()
	end
	if held and plate then Words(plate.rows[2], "clock", Away(held, yards)) end
	Flow()
end

-- Draws all lines for the current zoom.
local function LayLines()
	usedLines = 0
	local w = View.Size()
	local s = View.Scale()
	if held and w and s and s > 0 then
		local kinds = rawget(Shy, "Kinds")
		local kill = kinds and kinds.kill and kinds.kill.color or UI.colors.bad
		for _, stretch in ipairs(held.path or {}) do
			for j = 3, #stretch - 1, 2 do
				usedLines = usedLines + 1
				Segment(Line(usedLines), stretch[j - 2] / 9999, stretch[j - 1] / 9999, stretch[j] / 9999, stretch[j + 1] / 9999, kill, 3.5)
			end
		end
	end
	for i = usedLines + 1, #lines do
		lines[i][1]:Hide()
		lines[i][2]:Hide()
	end
	LayTrail()
end

-- The panel

local function Plate()
	if plate then return plate end
	plate = CreateFrame("Frame", nil, View.Chrome())
	plate:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_TOPMOST") + 30)
	plate:EnableMouse(false)
	plate.shade = plate:CreateTexture(nil, "BACKGROUND", nil, -8)
	plate.shade:SetTexture(K.GLOW)
	plate.shade:SetVertexColor(0, 0, 0, 0.78)
	plate.light = plate:CreateTexture(nil, "BACKGROUND", nil, -6)
	plate.light:SetTexture(K.GLOW)
	plate.light:SetBlendMode("ADD")
	plate.floor = plate:CreateTexture(nil, "BACKGROUND", nil, -4)
	plate.floor:SetTexture(K.GLOW)
	plate.floor:SetVertexColor(0, 0, 0, 0.85)
	plate.stage = CreateFrame("Frame", nil, plate)
	plate.model = Shy.Model.New(plate.stage)
	plate.model:SetAllPoints()
	plate.model.turn = 0.35
	plate.words = CreateFrame("Frame", nil, plate)
	plate.name = UI.Words(plate.words, UI.NameFont(UI.TYPE.heading, "OUTLINE"), nil, { world = true })
	plate.name:SetWordWrap(true)
	plate.level = UI.Words(plate.words, UI.TextFont(UI.TYPE.note, "OUTLINE"), nil, { world = true, justify = "CENTER" })
	plate.level:SetJustifyH("LEFT")
	plate.rows = {}
	for i = 1, 3 do
		local row = CreateFrame("Frame", nil, plate.words)
		row:SetHeight(16)
		row.glyph = row:CreateTexture(nil, "OVERLAY")
		row.glyph:SetSize(13, 13)
		row.glyph:SetPoint("LEFT")
		row.text = UI.Words(row, UI.TextFont(UI.TYPE.note, "OUTLINE"), nil, { world = true, justify = "CENTER" })
		row.text:SetJustifyH("LEFT")
		row.text:SetWordWrap(false)
		row.text:SetPoint("LEFT", row.glyph, "RIGHT", 5, 0)
		row.text:SetPoint("RIGHT")
		plate.rows[i] = row
	end
	plate.hint = UI.Words(plate.words, UI.TextFont(UI.TYPE.small, "OUTLINE"), nil, { world = true, justify = "CENTER" })
	plate.hint:SetJustifyH("LEFT")
	plate.hint:SetText("Click to go back")
	plate.go = UI.Button(plate.words, "", 120, function()
		if Chased(held) then ns.Hunt.Next() else Begin(held) end
	end)
	plate.stop = UI.Button(plate.words, "Stop", 60, function() ns.Hunt.Stop() end)
	plate.go:Hide()
	plate.stop:Hide()
	plate:SetAlpha(0)
	plate:Hide()
	return plate
end

-- Lays out the panel's text and buttons from top to bottom. Returns the height.
local function LayWords(wide)
	local text, dim = UI.colors.text, UI.colors.dim
	local y = 0
	local function Put(region, tall, gap)
		region:ClearAllPoints()
		region:SetPoint("TOPLEFT", plate.words, "TOPLEFT", 0, -y)
		region:SetWidth(wide)
		y = y + tall + (gap or 0)
	end
	plate.name:SetWidth(wide)
	Put(plate.name, plate.name:GetStringHeight(), 1)
	Put(plate.level, 13, 7)
	plate.level:SetTextColor(dim[1], dim[2], dim[3])
	for _, row in ipairs(plate.rows) do
		if row:IsShown() then
			Put(row, 16, 1)
			row.text:SetTextColor(text[1], text[2], text[3])
			row.glyph:SetVertexColor(text[1], text[2], text[3])
		end
	end
	y = y + 7
	-- Two buttons share the width. One alone fills it.
	local go, stop = plate.go, plate.stop
	if go:IsShown() or stop:IsShown() then
		local both = go:IsShown() and stop:IsShown()
		local each = both and (wide - 6) / 2 or wide
		go:ClearAllPoints()
		go:SetPoint("TOPLEFT", plate.words, "TOPLEFT", 0, -y)
		go:SetSize(each, K.BUTTON)
		stop:ClearAllPoints()
		stop:SetPoint("TOPLEFT", plate.words, "TOPLEFT", both and each + 6 or 0, -y)
		stop:SetSize(each, K.BUTTON)
		-- SetLabel cuts the text to the button's current width, so set the size first.
		go:SetLabel(go.says)
		stop:SetLabel("Stop")
		y = y + K.BUTTON + 7
	end
	Put(plate.hint, 12)
	plate.hint:SetTextColor(dim[1], dim[2], dim[3])
	return y
end

local function Scanner()
	local s = Shy.addons.Scanner
	return s and not s.asleep and s.Rares and s or nil
end

-- What ShyScanner knows about a rare. Returns a glyph and a text, or nil.
local function SeenWords(rare)
	local scanner = rare and rare.id and Scanner()
	if not scanner then return nil, nil end
	if scanner.Muted and scanner:Muted(rare.id) then
		return "muted", "Alerts muted"
	end
	local seen = scanner.Seen and scanner:Seen(rare.id)
	local wall = seen and seen.wall
	if not wall then return nil, nil end
	local now = time and time() or 0
	local ago = math.max(0, now - wall)
	if ago < 60 then return "signal", "Spotted just now" end
	if ago < 3600 then return "signal", ("Spotted %dm ago"):format(math.floor(ago / 60)) end
	if ago < 86400 then return "signal", ("Spotted %dh ago"):format(math.floor(ago / 3600)) end
	return nil, nil
end

-- Fills and lays out the panel. aim: { side, rect } from Aim. again: only the text changed, so leave the model alone.
local function LayPlate(mark, aim, again)
	local rare = mark.rare
	local color = Color(rare)
	Plate()
	plate.side, plate.rect = aim.side, aim.rect
	local rect = aim.rect
	plate:SetSize(rect.w, rect.h)
	plate.name:SetText(rare.name)
	plate.name:SetTextColor(color[1], color[2], color[3])
	plate.level:SetText(rare.level and (rare.level:gsub("^level", "Level")) or "Rare")
	local places = #mark.spots / 2
	local now = Chased(mark)
	local leading
	if now then
		leading = now.walks and "Taking you along its path" or #now.places > 1
			and ("Taking you to place %d of %d"):format(now.at, #now.places) or "Taking you there"
	end
	Words(plate.rows[1], "go", leading or mark.path and "Walks the path lit on the map"
		or places > 1 and ("Turns up in %d places"):format(places) or nil)
	Words(plate.rows[2], "clock", nil)
	local seenGlyph, seenText = SeenWords(rare)
	Words(plate.rows[3], seenGlyph or "signal", seenText)
	-- During a hunt the first button is "Next place", and there's none after the last.
	local can = ns.Hunt ~= nil and ns.Hunt.Can()
	plate.go:SetShown(can and (not now or now.at < #now.places))
	plate.go.says = now and "Next place" or Offer(mark)
	plate.stop:SetShown(can and now ~= nil)
	LayLines()
	local stage = plate.stage
	stage:ClearAllPoints()
	plate.words:ClearAllPoints()
	local tall
	if aim.side == "left" or aim.side == "right" then
		-- The model above the text.
		local wide = rect.w - 24
		tall = LayWords(wide)
		plate.words:SetPoint("BOTTOMLEFT", plate, "BOTTOMLEFT", 12, 10)
		plate.words:SetSize(wide, tall)
		stage:SetPoint("TOPLEFT", plate, "TOPLEFT", 0, 0)
		stage:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", 0, tall + 16)
	else
		-- The model to the left of the text.
		local wide = rect.w - rect.h - 16
		tall = LayWords(wide)
		stage:SetPoint("TOPLEFT")
		stage:SetSize(rect.h, rect.h)
		plate.words:SetPoint("LEFT", plate, "LEFT", rect.h + 8, 0)
		plate.words:SetSize(wide, tall)
	end
	plate.shade:ClearAllPoints()
	plate.shade:SetPoint("CENTER")
	plate.shade:SetSize(rect.w * 1.45, rect.h * 1.3)
	local sw, sh = stage:GetWidth(), stage:GetHeight()
	if not (sw and sw > 0) then sw, sh = rect.w, rect.h - tall - 16 end
	plate.light:ClearAllPoints()
	plate.light:SetPoint("CENTER", stage, "CENTER", 0, -sh * 0.08)
	plate.light:SetSize(sw * 1.05, sh * 0.95)
	UI.Tint(plate.light, color, 0.3)
	plate.floor:ClearAllPoints()
	plate.floor:SetPoint("CENTER", stage, "BOTTOM", 0, 10)
	plate.floor:SetSize(sw * 0.7, 22)
	if not again then plate.model:Set({ display = rare.display, creature = rare.id }) end
end

-- Fades and slides the panel to match show.t.
local function Present()
	if not plate then return end
	local e = Ease(show.t)
	plate:SetShown(show.t > 0)
	plate:SetAlpha(e)
	if beacon then
		beacon:SetAlpha(e)
		if show.t <= 0 then beacon:Hide() end
	end
	local rect = plate.rect
	if rect then
		local off = K.SLIDE * (1 - e)
		local dx = plate.side == "right" and off or plate.side == "left" and -off or 0
		local dy = plate.side == "bottom" and off or plate.side == "top" and -off or 0
		plate:ClearAllPoints()
		plate:SetPoint("TOPLEFT", View.Chrome(), "TOPLEFT", rect.x + dx, -(rect.y + dy))
	end
	if show.t <= 0 then plate.model:Set(nil) end
end

-- The copies

local function Copy(i)
	local copy = copies[i]
	if copy then return copy end
	copy = View.Pin("PIN_FRAME_LEVEL_AREA_POI", K.MARK)
	copy:SetParent(View.Lift())
	copy:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_AREA_POI"))
	local look = K.LOOK
	Shy.Art.Set(copy.icon, K.ART)
	copy.icon:SetDrawLayer("ARTWORK", 2)
	copy.icon:ClearAllPoints()
	copy.icon:SetPoint("CENTER")
	copy.icon:SetSize(look.sign, look.sign)
	copy.breath = copy:CreateTexture(nil, "BORDER")
	UI.Mipped(copy.breath, K.RING)
	copy.breath:SetBlendMode("ADD")
	copy.breath:SetPoint("CENTER")
	copies[i] = copy
	return copy
end

-- Places the copies to match fly.t.
local function Spread()
	local from = fly.from
	local e = Ease(fly.t)
	for i = 1, usedCopies do
		local copy = copies[i]
		copy:SetShown(from ~= nil and fly.t > 0)
		if from and fly.t > 0 then
			View.Place(copy, from.sx + (copy.tx - from.sx) * e, from.sy + (copy.ty - from.sy) * e, 1)
		end
	end
	for i = usedCopies + 1, #copies do copies[i]:Hide() end
end

-- Pulses the copies' rings, one after another.
local function Breathe()
	local e = Ease(fly.t)
	for i = 1, usedCopies do
		local copy = copies[i]
		local f = ((pulse / K.PULSE) + i * 0.17) % 1
		copy.breath:SetSize(K.MARK * (1.4 + 1.6 * f), K.MARK * (1.4 + 1.6 * f))
		copy.breath:SetAlpha(0.75 * (1 - f) * e)
	end
end

-- Looking at one rare

-- Shows the rest of the map again.
local function Unfocus()
	leaving = nil
	View.Focus(false)
	if stale then
		stale = false
		Stand()
	end
end

-- Stops looking at the rare. back: also return to the view from before, and only then show the rest of the map again.
-- Zooming with everything visible is slow, because every addon's pins are placed again on each step.
local function Let(back)
	local mark = held
	if not mark then return end
	held, glide = nil, nil
	fly.want, show.want = 0, 0
	if catch then catch:Hide() end
	if sheet then LayLines() end
	if back and was and View.Map() == was.map then
		View.Focus(true, nil)
		leaving = GetTime() + K.BACK
		if was.following then View.Seek(was.zoom) else View.Glide(was.x, was.y, was.zoom) end
	else
		Unfocus()
	end
	was = nil
end

local function Look(mark)
	if held == mark or not mark.rare then return end
	Let(false)
	local aim = Aim(mark)
	if not aim then return end
	local fit = View.Fit()
	local x, y = View.Center()
	was = { map = View.Map(), x = x, y = y, zoom = View.Scale() / fit, following = View.Following() }
	held, leaving = mark, nil
	mark.charge:SetAlpha(0)
	-- Tick moves the view once the rest has faded out.
	View.Focus(true, aim.room)
	glide = aim
	usedCopies = 0
	local color = Color(mark.rare)
	local function Add(tx, ty)
		usedCopies = usedCopies + 1
		local copy = Copy(usedCopies)
		copy.tx, copy.ty = tx, ty
		Paint(copy.icon, color)
		UI.Tint(copy.breath, color, 1)
	end
	if mark.path then
		Add(mark.x, mark.y)
	else
		for i = 1, #mark.spots - 1, 2 do Add(mark.spots[i], mark.spots[i + 1]) end
	end
	fly.from, fly.want = mark, 1
	Spread()
	LayPlate(mark, aim)
	show.want = 1
	beacon:Show()
	flow, trail.t = 0, 0
	catch:Show()
end

-- The marks

-- The glow behind a mark, from 0 to 1.
local function Charge(mark, f)
	local e = Ease(math.max(0, math.min(1, f)))
	mark.charge:SetSize(K.MARK * (1.3 + 1.7 * e), K.MARK * (1.3 + 1.7 * e))
	mark.charge:SetAlpha(0.9 * e)
end

-- The glow without the mouse on it.
local function Calm(mark)
	Charge(mark, mark.led and K.LED or 0)
end

-- The mouse is on a mark.
local function Name(mark)
	local rare = mark.rare
	if held or not rare then return end
	Charge(mark, 1)
	UI.Tip(mark, rare.name, rare.level and (rare.level:gsub("^level", "Level")) or "Rare", { side = "TOP" })
end

-- The right-click menu. With nothing to put in it, a right click works like a left click.
local function Menu(mark)
	local lines = Shy.PlaceLines and Shy.PlaceLines.Any() and Shy.PlaceLines or nil
	local hunt = ns.Hunt and ns.Hunt.Can()
	local scanner = Scanner()
	if not (mark.rare and (hunt or scanner or lines)) then return Look(mark) end
	UI.TipHide(mark, true)
	UI.DropMenu(mark, function(root)
		root:CreateTitle(mark.rare.name)
		local now = hunt and Chased(mark)
		if hunt and not now then
			root:CreateButton(Offer(mark), function() Begin(mark) end):SetPrimary()
		elseif now then
			if now.at < #now.places then root:CreateButton("Next place", function() ns.Hunt.Next() end):SetPrimary() end
			root:CreateButton("Stop looking", function() ns.Hunt.Stop() end)
		end
		if scanner and scanner.Muted and scanner.SetMuted and mark.rare.id then
			local id = mark.rare.id
			local muted = scanner:Muted(id)
			root:CreateButton(muted and "Unmute alerts" or "Mute alerts", function()
				scanner:SetMuted(id, not muted)
			end)
		end
		if lines then lines.Write(root, { map = View.Map(), x = mark.x, y = mark.y, title = mark.rare.name, npc = mark.rare.id }) end
	end)
end

local function Mark(i)
	local mark = marks[i]
	if mark then return mark end
	mark = View.Pin("PIN_FRAME_LEVEL_AREA_POI", K.MARK, function(self) Name(self) end, function(self, button)
		UI.TipHide(self, true)
		if button == "RightButton" then Menu(self) else Look(self) end
	end)
	mark:SetScript("OnLeave", function(self)
		UI.TipHide(self)
		if self ~= held then Calm(self) end
	end)
	local look = K.LOOK
	Shy.Art.Set(mark.icon, K.ART)
	mark.icon:SetDrawLayer("ARTWORK", 2)
	mark.icon:ClearAllPoints()
	mark.icon:SetPoint("CENTER")
	mark.icon:SetSize(look.sign, look.sign)
	mark.charge = mark:CreateTexture(nil, "BACKGROUND", nil, -7)
	mark.charge:SetTexture(K.GLOW)
	mark.charge:SetBlendMode("ADD")
	mark.charge:SetPoint("CENTER")
	mark.charge:SetAlpha(0)
	mark.pile = {}
	for k = 1, 2 do
		local t = mark:CreateTexture(nil, "BORDER", nil, -k)
		Shy.Art.Set(t, K.ART)
		t:SetSize(look.sign * look.pile.size, look.sign * look.pile.size)
		t:SetPoint("CENTER", mark, "CENTER", look.pile.step * k, look.pile.step * k)
		t:SetAlpha(look.pile.alpha - look.pile.fade * (k - 1))
		mark.pile[k] = t
	end
	mark.countBack = mark:CreateTexture(nil, "OVERLAY", nil, 1)
	mark.countBack:SetTexture(K.GLOW)
	mark.countBack:SetVertexColor(0, 0, 0, look.back.alpha)
	mark.countBack:SetSize(look.back.wide, look.back.tall)
	mark.countBack:SetPoint("CENTER", mark, "TOPRIGHT", 1, 0)
	mark.count = UI.Words(mark, UI.NameFont(UI.TYPE.tiny, "OUTLINE"), nil, { world = true, justify = "CENTER" })
	mark.count:SetDrawLayer("OVERLAY", 2)
	Shy.Theme.Centre(mark.count, mark.countBack)
	marks[i] = mark
	return mark
end

-- Adds a mark. spread: it stands for several places. The rest is for a hunt: turn is its number in the order (nil if
-- there's only one), checked means you've been there, led means it's where you're going now.
local function Put(rare, x, y, spots, spread, turn, checked, led)
	usedMarks = usedMarks + 1
	local mark = Mark(usedMarks)
	mark.rare, mark.name, mark.x, mark.y, mark.sx, mark.sy = rare, rare.name, x, y, x, y
	mark.spots, mark.spread, mark.path = spots, spread, nil
	mark.turn, mark.checked, mark.led = turn, checked or nil, led or nil
	local color = Color(rare)
	UI.Tint(mark.charge, color, 1)
	Calm(mark)
	for _, t in ipairs(mark.pile) do
		t:SetShown(spread)
		Paint(t, color)
	end
	local number = spread and #spots / 2 or turn
	mark.count:SetText(number and ("%d"):format(number) or "")
	mark.count:SetShown(number ~= nil)
	mark.countBack:SetShown(number ~= nil)
	if checked then
		mark.icon:SetDesaturated(true)
		mark.icon:SetVertexColor(1, 1, 1)
	else
		Paint(mark.icon, color)
	end
	return mark
end

-- The marks' alpha at the current zoom.
local function Plain()
	local fit = View.Fit()
	if not (fit and fit > 0) then return 1 end
	return math.max(0, math.min(1, (View.Scale() / fit - K.AFAR.to) / (K.AFAR.from - K.AFAR.to)))
end

-- Places the marks, moving overlapping ones apart. sx, sy: where a mark is drawn. x, y: its real place.
local places = {}
function Stand()
	local w, h = View.Size()
	wipe(places)
	for i = 1, usedMarks do places[2 * i - 1], places[2 * i] = marks[i].x, marks[i].y end
	if w and ns.Travel and ns.Travel.Apart then ns.Travel.Apart(places, w, h, K.MARK * 1.25 * View.Grow() / View.Scale()) end
	local plain = Plain()
	for i = 1, usedMarks do
		local mark = marks[i]
		mark.sx, mark.sy = places[2 * i - 1], places[2 * i]
		if plain > 0 then
			View.Stand(mark, mark.sx, mark.sy)
			mark:SetAlpha(plain * (mark.checked and K.CHECKED or 1))
		else
			mark:Hide()
		end
	end
	Spread()
end

-- When either has changed, the marks have to be laid again.
local laidAt                -- your level at the time, for the colors
local laidWith              -- where the rares came from: "quest", "scanner" or false

local RANKS = { [1] = "elite", [2] = "rare elite", [3] = "boss", [4] = "rare" }

-- Returns the source's name and its addon.
local function RaresProvider()
	local quest = Shy.addons.Quest
	if quest and not quest.asleep and quest.Rares then return "quest", quest end
	local scanner = Scanner()
	if scanner then return "scanner", scanner end
	return false, nil
end

-- Whether there's an addon to get rares from.
function Rares.Can() return RaresProvider() ~= false end

-- c.side holds the factions a creature is friendly to: "A", "H" or both.
local function HostileRare(c)
	if not c or not c.side then return true end
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	if issecretvalue(faction) or type(faction) ~= "string" then return true end
	local letter = faction == "Alliance" and "A" or faction == "Horde" and "H" or nil
	return not letter or not c.side:find(letter, 1, true)
end

local function ScaleCoords(src)
	if not src or #src < 2 then return nil end
	local out = {}
	for i = 1, #src - 1, 2 do
		out[i] = math.floor(src[i] * 9999 + 0.5)
		out[i + 1] = math.floor(src[i + 1] * 9999 + 0.5)
	end
	return out
end

-- ShyScanner's rares in the same form as ShyQuest's.
local function AdaptScannerRares(scanner, map)
	local raw = scanner:Rares(map)
	if not raw or #raw == 0 then return {} end
	local out = {}
	for _, c in ipairs(raw) do
		if HostileRare(c) then
			local pts = ScaleCoords(c.places and c.places[map])
			local walk = ScaleCoords(c.paths and c.paths[map])
			local path = walk and #walk >= 4 and { walk } or nil
			if (pts and #pts >= 2) or path then
				local hi = c.maxLevel or 0
				local lo = (c.minLevel and c.minLevel > 0) and c.minLevel or hi
				local lvl
				if hi > 0 then
					local span = lo == hi and tostring(hi) or (lo .. "-" .. hi)
					local rank = RANKS[c.rank] or "rare"
					lvl = "Level " .. span .. " " .. rank
				end
				out[#out + 1] = {
					id = c.id,
					name = c.name,
					level = lvl,
					low = lo,
					high = hi,
					rank = c.rank,
					points = pts or {},
					path = path,
					display = c.display,
				}
			end
		end
	end
	return out
end

local laying = 0            -- raised by each LaySome, so steps left from an earlier one stop

-- Adds the marks of one rare. now: the current hunt.
local function PutRare(rare, map, now)
	local led = now and now.map == map and now.rare.id == rare.id and now or nil
	if rare.path then
		local first = rare.path[1]
		local at = 2 * math.floor(#first / 4) + 1
		local mark = Put(rare, first[at] / 9999, first[at + 1] / 9999, {}, false, nil, false, led ~= nil)
		mark.path = rare.path
	elseif led and not led.walks then
		local spots = Spots(rare.points)
		for i, place in ipairs(led.places) do
			Put(rare, place.x, place.y, spots, false, #led.places > 1 and i or nil, place.done, i == led.at)
		end
	else
		local spots = Spots(rare.points)
		if #spots / 2 >= K.SPREAD then
			local x, y = Middle(spots)
			Put(rare, x, y, spots, true)
		else
			for i = 1, #spots - 1, 2 do Put(rare, spots[i], spots[i + 1], spots, false) end
		end
	end
end

-- Lays all marks in steps, so opening the map doesn't stutter. Each step returns the next one, or nil when done. The
-- view runs one at a time. Marks only show after the last step.
local function LaySome()
	Let(false)
	if leaving then Unfocus() end
	fly.t, fly.want, fly.from, show.t, show.want = 0, 0, nil, 0, 0
	Present()
	usedMarks, usedCopies = 0, 0
	laying = laying + 1
	local mine, at = laying, 0
	local map = View.Map()
	local source, provider = RaresProvider()
	local info = map and Shy.MapInfo(map)
	local list, now
	local function Done()
		if mine ~= laying then return nil end
		for i = usedMarks + 1, #marks do
			marks[i].rare = nil
			marks[i]:Hide()
		end
		Stand()
		if sheet then LayLines() end
		laidAt, laidWith = UnitLevel("player"), source
		return nil
	end
	if not (View.IsOpen() and T.db.rares and provider and info and info.mapType == Enum.UIMapType.Zone) then
		return Done()
	end
	local function Next()
		if mine ~= laying then return nil end
		for _ = 1, K.EACH do
			at = at + 1
			local rare = list[at]
			if not rare then return Done end
			PutRare(rare, map, now)
		end
		return Next
	end
	return function()
		if mine ~= laying then return nil end
		list = source == "quest" and provider:Rares(map) or AdaptScannerRares(provider, map)
		now = ns.Hunt and ns.Hunt.Now()
		if not list then return Done end
		return Next
	end
end

-- All steps at once.
local function Lay()
	local more = LaySome()
	while more do more = more() end
end

-- Runs the animations. Returns true to run again next frame.
local function Tick(dt)
	if relay and not held and not leaving then
		relay = false
		Lay()
	end
	if glide and View.Clear() then
		View.Glide(glide.x, glide.y, glide.k / View.Fit())
		glide = nil
	end
	if leaving and (GetTime() >= leaving or not View.Busy()) then Unfocus() end
	if fly.t ~= fly.want then
		fly.t = fly.want > fly.t and math.min(1, fly.t + dt / K.FLY) or math.max(0, fly.t - dt / K.FLY)
		if fly.t == 0 then fly.from = nil end
		Spread()
	end
	if show.t ~= show.want then
		show.t = show.want > show.t and math.min(1, show.t + dt / K.SHOW) or math.max(0, show.t - dt / K.SHOW)
		Present()
	end
	if usedCopies > 0 and fly.t > 0 then
		pulse = (pulse + dt) % K.PULSE
		Breathe()
	end
	if held then
		flow = (flow + dt * K.FLOW) % 1
		trail.t = (trail.t + dt * K.TRAIL) % 1
		Flow()
		local now = GetTime()
		local x, y = View.PlayerAt(View.Map())
		if now >= trail.next then
			trail.next = now + K.TRAIL_EVERY
			if (x == nil) ~= (you == nil) or (x and (math.abs(x - you[1]) + math.abs(y - you[2]) > 1e-4)) then LayTrail() end
		end
		View.Stand(beacon, x, y)
		local f = (GetTime() % 1.6) / 1.6
		beacon.ring:SetSize(30 * (1 + 1.6 * f), 30 * (1 + 1.6 * f))
		beacon.ring:SetAlpha(0.8 * (1 - f))
	end
	return held ~= nil or relay or glide ~= nil or leaving ~= nil or fly.t ~= fly.want or show.t ~= show.want
		or (usedCopies > 0 and fly.t > 0)
end

-- Returns { { mark, copies }, ... } for the marks shown, and the one looked at. Only that one has copies.
function Rares.Shown()
	local out = {}
	for i = 1, usedMarks do
		local mark = marks[i]
		local list = {}
		if mark == fly.from then
			for j = 1, usedCopies do list[#list + 1] = copies[j] end
		end
		out[#out + 1] = { mark = mark, copies = list }
	end
	return out, held
end

function Rares.Lines() return usedLines + (trail.on and held and 1 or 0) end

function Rares.Plate() return plate end
function Rares.Catch() return catch end
function Rares.Menu(mark) Menu(mark) end

local function Build()
	local lift = View.Lift()
	sheet = CreateFrame("Frame", nil, lift)
	sheet:SetAllPoints()
	sheet:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_FLIGHT_ROUTES"))
	beacon = View.Pin("PIN_FRAME_LEVEL_GROUP_MEMBER", 26)
	beacon:SetParent(lift)
	beacon:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_GROUP_MEMBER") + 4)
	local light = Shy.Theme.light
	beacon.glow = beacon:CreateTexture(nil, "BACKGROUND")
	beacon.glow:SetTexture(K.GLOW)
	beacon.glow:SetBlendMode("ADD")
	beacon.glow:SetPoint("CENTER")
	beacon.glow:SetSize(64, 64)
	UI.Tint(beacon.glow, light, 0.55)
	beacon.ring = beacon:CreateTexture(nil, "BORDER")
	UI.Mipped(beacon.ring, K.RING)
	beacon.ring:SetBlendMode("ADD")
	beacon.ring:SetPoint("CENTER")
	UI.Tint(beacon.ring, light, 1)
	catch = CreateFrame("Frame", nil, View.Chrome())
	catch:SetAllPoints()
	catch:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_TOPMOST") + 20)
	catch:EnableMouse(true)
	catch:EnableMouseWheel(true)
	catch:SetScript("OnMouseDown", function() Let(true) end)
	-- `catch` covers the map, so pass the wheel on to it.
	catch:SetScript("OnMouseWheel", function(_, delta)
		Let(false)
		local port = View.Port()
		local wheel = port:GetScript("OnMouseWheel")
		if wheel then wheel(port, delta) end
	end)
	catch:Hide()
end

-- keep, Kept: reopening the same map doesn't lay the marks again while Kept returns true.
local layer = ns.Layer({
	id = "rares",
	later = true,
	keep = true,
	Kept = function() return laidAt == UnitLevel("player") and laidWith == (RaresProvider()) end,
	Use = function(on)
		if on and not sheet then Build() end
		if not on then Lay() end
	end,
	Map = LaySome,
	Scale = function()
		if View.Focused() then
			stale = true
			Spread()
		else
			Stand()
		end
		if held then LayLines() end
		if beacon and beacon:IsShown() and beacon.x then View.Stand(beacon, beacon.x, beacon.y) end
	end,
	Tick = Tick,
	Close = function()
		Let(false)
		if leaving then Unfocus() end
		fly.t, fly.want, fly.from, show.t, show.want = 0, 0, nil, 0, 0
		Spread()
		Present()
	end,
})

ns.OnApply(function()
	if View.Again(layer) then Lay() end
end)

-- ShyQuest or ShyScanner may have been switched on or off.
local function Joined()
	if laidWith ~= (RaresProvider()) and View.Again(layer) then Lay() end
end
Shy:On("SHY_SLEPT", Joined)
Shy:On("SHY_JOINED", Joined)
Shy:On("SHY_SCANNER_STATE", Joined)

-- Updates the panel if it shows this creature.
local function RefreshHeld(id)
	if held and held.rare and held.rare.id == id and plate and plate.rect and View.Again(layer) then
		LayPlate(held, { side = plate.side, rect = plate.rect }, true)
	end
end
Shy:On("SHY_SCANNER_SEEN", function(sighting) if sighting then RefreshHeld(sighting.id) end end)
Shy:On("SHY_SCANNER_MUTED", function(id) RefreshHeld(id) end)

-- The hunt changed. While a rare is looked at, only the panel changes now and the marks later (relay).
if ns.Hunt then
	ns.Hunt.Watch(function()
		if not (sheet and View.Again(layer)) then return end
		if held and plate and plate.rect then
			LayPlate(held, { side = plate.side, rect = plate.rect }, true)
			relay = true
			View.Wake()
		else
			Lay()
		end
	end)
end
