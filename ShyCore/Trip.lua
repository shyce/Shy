-- Shy.Maps.Trip: a journey on the maps, for any addon: a flight, a boat, anything with a line it follows.
--
-- While a trip has a line, the minimap and the world map show it from the player to where it lands, in
-- the trip's color (a flight's, a boat's, a zeppelin's: each kind its own) in a crisp dark case, melting
-- away at the minimap's rim, with a mark there (on the minimap, waiting at the rim while that is out of
-- range, as a pin does) and the time left under the mark. The mark's hover says where the trip goes and how long it
-- has to go, and keeps saying it while the mouse stays. Flights are one (Shy.Way.Flight); ShyQuest's crossings
-- and escorts are others.
--
--   local trip = Shy.Maps.Trip(spec)
--   spec.color = { r, g, b }        the line, the mark, the time under it, the hover's light
--   spec.sign = "flight"            the mark's sign (any Shy.Maps.Mark takes: Shy.Maps.SIGNS, or an addon's own)
--   spec.strip = "Flight"           the hover's strip
--   spec.Line(continent, north, west) -> line, first, last
--        the line ({ continent, north = {}, west = {}, n }), the first of its points still ahead of the
--        player at (north, west), and the last (where it lands); nil while there is nothing to show
--   spec.Left() -> label, left, share, said
--        the countdown: seconds left (or so far), the share left (0: unknown or past) and the time in words
--        ("about 1:23", "1:23", "landing", "1:05 so far"); nil with none
--   spec.To() -> name                where it lands: the hover's title
--   spec.unknown = { title, sub }    the hover while there is no countdown (optional)
--   spec.Rows() -> rows              the hover's rows under it (optional; Shy.Hover's): a boat's stops
--   spec.aboard = true              the player rides the thing (a flight, a boat): the line is drawn from
--                                   where they stand, and where that is off the line (on a deck beside the
--                                   ship's own path) it carries their offset, shed over the first TAPER
--                                   yards, so it leads from them and joins the line ahead
--   spec.look                       the line's look (default Shy.Maps.JOURNEY: even and still, in its case:
--                                   never mistaken for the way walked, which tapers)
--   trip:Update()                   after it starts, changes or ends: both maps are laid again now
--   trip:Look(sign, color, strip)   another sign, color or strip (a crossing's kind)
--
-- The work is done while the trip shows and you move (or the minimap zooms, turns or changes size). On
-- the minimap the path ahead, and a landing that is in range, are drawn on a plate of the trip's own, laid
-- out as the minimap saw the world then, and a step only slides the plate. They are drawn again once you
-- are a few points of the path further on, strayed off it, or the minimap sees the world otherwise. A
-- landing out of range waits at the rim. The time under a mark is told once a second. An error in the work
-- is told once (the error bag) and the trip is put away until its next Update, rather than told every frame.

local UI = Shy.UI
local Maps = Shy.Maps

local MINI_SIZE, MAP_SIZE = 20, 27   -- the mark's size on each, at the widest zoom (ShyQuest's pins)
local MINI_GROW = 0.3        -- extra size at the minimap's closest zoom
local MINI_LINE = 0.65       -- scale of lines on the minimap
local MINI_YOU = 10          -- the line starts this far from the minimap's middle, clear of the player arrow
local MAP_YOU = 0.45         -- ... and this far from the player on the world map, in mark sizes
local RIM = 0.56             -- a line ends this far from a mark's middle, in mark sizes
-- The time left, under a mark: a dark capsule in a fine rim of the trip's color, its top tucked under the
-- mark so the two read as one badge. `text` its words' size, `tall` its height (units), `pad` room either
-- side of the words and `rim` its colored edge (screen pixels), `tuck` the share of its height over the
-- mark's foot, `fill` its dark.
local TAG = { text = UI.TYPE.small, tall = 14, pad = 4, tuck = 0.3, rim = 1, fill = { 0.04, 0.04, 0.05, 0.92 } }
-- The capsules it is laid from: one for each height `least` to `most` screen pixels, a texel to a pixel, down
-- a sheet `wide` by `high` (h's row `(h - least) * (h + least - 1) / 2` texels down; h + 1 wide: its left end
-- h / 2, a texel of its middle, its right end). The tag takes the one as tall as it is on screen, so its edge
-- is as crisp as the rest of the screen at any scale.
local CAPSULE = { file = Shy.MEDIA .. "Capsule", least = 8, most = 40, wide = 64, high = 1024 }

-- A capsule in three textures (its ends and its stretched middle), laid `h` screen pixels tall, `inset`
-- pixels in from each side of `tag`; `unit` the units in a pixel.
local function Capsule(tag, layer, sub)
	local parts = {}
	for i = 1, 3 do
		parts[i] = tag:CreateTexture(nil, layer, nil, sub)
		parts[i]:SetTexture(CAPSULE.file)
	end
	return parts
end
local function LayCapsule(parts, tag, h, inset, unit)
	local C = CAPSULE
	local top, cap = (h - C.least) * (h + C.least - 1) / 2, h / 2
	local v0, v1 = top / C.high, (top + h) / C.high
	local left, middle, right = parts[1], parts[2], parts[3]
	left:SetTexCoord(0, cap / C.wide, v0, v1)
	left:SetSize(cap * unit, h * unit)
	left:ClearAllPoints()
	left:SetPoint("LEFT", tag, "LEFT", inset * unit, 0)
	right:SetTexCoord((cap + 1) / C.wide, (h + 1) / C.wide, v0, v1)
	right:SetSize(cap * unit, h * unit)
	right:ClearAllPoints()
	right:SetPoint("RIGHT", tag, "RIGHT", -inset * unit, 0)
	-- (The middle: its one texel's column, stretched between the ends.)
	middle:SetTexCoord((cap + 0.5) / C.wide, (cap + 0.5) / C.wide, v0, v1)
	middle:ClearAllPoints()
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
	middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
end
local MAP_EVERY = 0.2        -- seconds between re-lays of the world map's line
local MAP_SETTLE = 0.5       -- seconds a zoom is still before the line is laid again for it
local MINI_BEND = 0.85       -- minimap simplification tolerance (in scaled pen units)
local MAP_BEND = 1.4         -- world map simplification tolerance (in screen pixels)
local MAP_STEP_MIN = 2       -- skip consecutive world-map flight points closer than this many screen pixels
local MAP_SYNC = 24          -- cold world-map ribbons above this many segments are built across frames
local MAP_SLICE = 24         -- strokes laid per frame while a cold world-map ribbon builds (8 segments)
local TAPER = 150            -- yards over which the player's offset from the line is shed (spec.aboard)
local TURN = 0.5             -- minimap units a point at its rim may stand off as it turns, before the path is laid again
local STEP = 1               -- minimap units the rider moves before the path is cut to them again (Start keeps a few pixels' lag itself)
local TOLD = 1               -- seconds between tellings of the time left, and of a hover kept up
-- Pace the minimap driver to move at most PACE.step screen pixels per run, capped at ~34 Hz (PACE.least) so it
-- stays smooth across all zooms and display scales while remaining within the 35 calls/s flight budget.
local PACE = { step = 0.45, least = 0.029, retry = 0.001, most = 0.1 }
local EMPTY = {}
local SIMP = { keep = {}, stack = {} }

local trips = setmetatable({}, { __mode = "k" })   -- every trip made, for what wakes them all

-- Iterative Douglas-Peucker simplification in place, reusing scratch tables (zero allocations).
local function Simplify(px, py, count, eps)
	if count < 3 or eps <= 0 then return count end
	local keep, stack = SIMP.keep, SIMP.stack
	local e2 = eps * eps
	keep[1], keep[count] = true, true
	for i = 2, count - 1 do keep[i] = false end
	local top, split = 2, false
	stack[1], stack[2] = 1, count
	while top > 0 do
		local a, b = stack[top - 1], stack[top]
		top = top - 2
		local ax, ay = px[a], py[a]
		local dx, dy = px[b] - ax, py[b] - ay
		local span = dx * dx + dy * dy
		local far, at = -1, nil
		for i = a + 1, b - 1 do
			local ux, uy = px[i] - ax, py[i] - ay
			local t = span > 0 and (ux * dx + uy * dy) / span or 0
			local off
			if t <= 0 then
				off = ux * ux + uy * uy
			elseif t >= 1 then
				off = (ux - dx) ^ 2 + (uy - dy) ^ 2
			else
				local cross = ux * dy - uy * dx
				off = cross * cross / span
			end
			if off > far then far, at = off, i end
		end
		if far > e2 then
			split = true
			keep[at] = true
			if at - a > 1 then
				top = top + 2
				stack[top - 1], stack[top] = a, at
			end
			if b - at > 1 then
				top = top + 2
				stack[top - 1], stack[top] = at, b
			end
		end
	end
	if not split then return count, false end
	local n = 0
	for i = 1, count do
		if keep[i] then
			n = n + 1
			px[n], py[n] = px[i], py[i]
		end
	end
	return n, true
end

local function Clock(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

-- Aboard: where the player stands on the line (its nearest point, between first - 1 and first) and how far
-- off it they are, north and west; nothing when the trip isn't ridden.
local function Offset(self, line, first, north, west)
	if not self.spec.aboard then return nil end
	local an, aw = line.north[first], line.west[first]
	local bn, bw = an, aw
	if first > 1 then bn, bw = line.north[first - 1], line.west[first - 1] end
	local dn, dw = an - bn, aw - bw
	local len = dn * dn + dw * dw
	local t = 0
	if len > 0 then t = math.max(0, math.min(1, ((north - bn) * dn + (west - bw) * dw) / len)) end
	local on, ow = bn + dn * t, bw + dw * t
	return on, ow, north - on, west - ow
end

-- Whether a mark's hover is the one up. (Shy.Hover is missing only where ShyCore is loaded in part.)
local function Owns(holder)
	return Shy.Hover ~= nil and Shy.Hover.Owner() == holder
end

local Trip = {}
Trip.ROOM = 1.5               -- the minimap's reaches a path cut short must still run past the rider, or it is laid again
Trip.SPAN = 2.5               -- the minimap's reaches of the path laid at once
Trip.STRAY = 4              -- minimap units the rider may be off the path laid before it is laid again
Trip.__index = Trip

-- The hover: where to, and how long.
function Trip:Hover(holder)
	local spec = self.spec
	local label, _, share, said = spec.Left()
	local content = { strip = self.strip, light = self.color }
	if not label then
		local unknown = spec.unknown or EMPTY
		content.title, content.sub = spec.To() or unknown[1], unknown[2]
	else
		content.title = spec.To()
		if share > 0 then
			-- "about 1:23" -> "About 1:23 left"
			content.sub = (said:gsub("^%l", string.upper)) .. " left"
			content.bar = { have = share, color = self.color }
		else
			-- "landing", "1:05 so far"
			content.sub = (said:gsub("^%l", string.upper))
		end
	end
	local rows = spec.Rows and spec.Rows()
	if rows then content.sections = { { rows = rows } } end
	Shy.Hover.Show(holder, content, { side = holder.side, keep = false })
end

-- The time left under a mark, on its tag; no tag while it is unknown or past. The tag is laid in whole
-- screen pixels (its capsule the one as tall as it is on screen), and again only where that changes.
-- In `Trip:Clocked`, skip measuring text width again when the displayed text and pixel scale are unchanged.
function Trip:Clocked(holder)
	local _, left, share = self.spec.Left()
	local tag = holder.tag
	local sec = share and share > 0 and math.floor(left) or -1
	local textChanged = false
	if holder.sec ~= sec then
		holder.sec = sec
		local text = sec >= 0 and Clock(sec) or ""
		if holder.said ~= text then
			holder.said = text
			holder.clock:SetText(text)
			textChanged = true
		end
	end
	if sec < 0 then
		if tag.up ~= false then
			tag.up = false
			tag:Hide()
		end
		return
	end
	local per = UI.Per(tag)
	if not per then return end
	local unit = 1 / per
	-- (An even height, so its round ends are whole pixels: the capsule sheet's rows run least to most.)
	local h = math.max(CAPSULE.least + 2 * TAG.rim, math.min(CAPSULE.most, 2 * math.floor(TAG.tall * per / 2 + 0.5)))
	local resized = tag.h ~= h or tag.per ~= per
	if resized then
		tag.h, tag.per = h, per
		tag:SetHeight(h * unit)
		LayCapsule(tag.edge, tag, h, 0, unit)
		LayCapsule(tag.fill, tag, h - 2 * TAG.rim, TAG.rim, unit)
		tag:ClearAllPoints()
		tag:SetPoint("TOP", holder, "BOTTOM", 0, math.floor(h * TAG.tuck + 0.5) * unit)
	end
	-- As wide as its words, its round ends and room either side, in whole pixels.
	if textChanged or resized or tag.wideAt ~= per then
		local wide = math.ceil(holder.clock:GetStringWidth() * per) + h + 2 * TAG.pad
		if tag.wide ~= wide or tag.wideAt ~= per then
			tag.wide, tag.wideAt = wide, per
			tag:SetWidth(wide * unit)
		end
	end
	if not tag.up then
		tag.up = true
		tag:Show()
	end
end

-- The tag's rim in the trip's color.
function Trip:TagColor(holder)
	local c = self.color
	local edge = holder.tag.edge
	for i = 1, 3 do edge[i]:SetVertexColor(c[1], c[2], c[3], 1) end
end

function Trip:Rehover(holder)
	if holder.over and Owns(holder) then self:Hover(holder) end
end

local function MarkEnter(this)
	local trip = this.trip
	this.over = true
	this.mark:Set(trip.sign, trip.color, true)
	trip:Hover(this)
end

local function MarkLeave(this)
	local trip = this.trip
	this.over = false
	this.mark:Set(trip.sign, trip.color, false)
	if Shy.Hover then Shy.Hover.Hide(this) end
end

-- side: where its hover opens.
function Trip:NewMark(parent, size, side)
	local holder = CreateFrame("Frame", nil, parent)
	holder.trip = self
	holder.side = side
	holder:SetSize(size, size)
	holder:SetFrameLevel(parent:GetFrameLevel() + 6)
	local mark = Maps.Mark(holder, size)
	mark:SetAllPoints()
	holder.mark = mark
	-- Its time, on a tag tucked under its foot (Clocked lays it), over the mark so the two are one badge.
	local tag = CreateFrame("Frame", nil, holder)
	tag:SetFrameLevel(mark:GetFrameLevel() + 2)
	tag.edge, tag.fill = Capsule(tag, "BACKGROUND", 0), Capsule(tag, "BACKGROUND", 1)
	local fill = TAG.fill
	for i = 1, 3 do tag.fill[i]:SetVertexColor(fill[1], fill[2], fill[3], fill[4]) end
	tag:Hide()
	holder.tag = tag
	holder.clock = UI.Text(tag, "", TAG.text, true)
	holder.clock:SetPoint("CENTER", tag, "CENTER", 0, 0)
	self:TagColor(holder)
	holder:SetMouseMotionEnabled(true)
	holder:SetScript("OnEnter", MarkEnter)
	holder:SetScript("OnLeave", MarkLeave)
	return holder
end

-- One point of a journey, shifted toward where the rider stands. The shift is shed over TAPER yards.
local function Ridden(line, i, pn, pw, offN, offW, along)
	local n, w = line.north[i], line.west[i]
	if not offN then return n, w, n, w, along end
	along = along + math.sqrt((n - pn) ^ 2 + (w - pw) ^ 2)
	local keep = 1 - along / TAPER
	if keep > 0 then return n + offN * keep, w + offW * keep, n, w, along end
	return n, w, n, w, along
end

-- Where the trip leads, said for a map that looks ahead along it (Shy.Maps.Lead): its line from the point
-- ahead of the player to where it lands; nowhere with no line.
function Trip:Lead(line, first, last)
	if line and last and line.north[last] then
		Maps.Lead(self, line.continent, line.north[last], line.west[last], line, first, last)
	else
		Maps.Lead(self)
	end
end

-- Whether the minimap now (`v`) sees the world as it did when the path was laid (`ref`): the same zoom, size,
-- shape and land, and turned (its facing, with "Rotate minimap" on) no more than TURN at its rim.
local function SeenAlike(ref, v)
	if ref.reach ~= v.reach or ref.radius ~= v.radius or ref.continent ~= v.continent or ref.square ~= v.square then return false end
	return ref.cos * v.cos + ref.sin * v.sin > 0 and math.abs(ref.sin * v.cos - ref.cos * v.sin) * v.radius <= TURN
end

-- The minimap shows the trip, or doesn't.
local function Up(mini, on)
	if mini.up == on then return end
	mini.up = on
	mini.frame:SetShown(on)
end

-- A window of the minimap's path: a piece of the way laid on a plate of its own, on a frame that clips it at the rim
-- (the path runs on past it) and melts it away there (Maps.RimMask, shaped as it is laid).
local function Window(parent, shown)
	local clip = CreateFrame("Frame", nil, parent)
	clip:SetAllPoints()
	clip:SetClipsChildren(true)
	clip:SetShown(shown)
	local win = { clip = clip, ref = {}, xs = { depth = {} }, ys = {}, grow = 1, count = 0 }
	win.pen = Maps.Pen(clip, "CENTER", Minimap, false, true)
	win.mask = clip:CreateMaskTexture()
	win.mask:SetPoint("CENTER", Minimap, "CENTER", 0, 0)
	win.pen.mask = win.mask
	win.plate = CreateFrame("Frame", nil, clip)
	win.plate:SetSize(1, 1)
	win.plate:SetPoint("CENTER", Minimap, "CENTER", 0, 0)
	win.pen.anchor = win.plate
	return win
end

-- The window shown.
local function Use(mini, win)
	mini.win, mini.pen, mini.plate, mini.mask, mini.ref = win, win.pen, win.plate, win.mask, win.ref
	mini.line, mini.first, mini.last, mini.room, mini.soon, mini.grow = win.line, win.first, win.last, win.room, win.soon, win.grow
end

-- The minimap: the line from its middle to the mark, which waits at the rim where the line leaves it.
local AHEAD = 500            -- yards of a journey drawn ahead of where it was laid
local SOON = 0.5             -- minimap reaches short of room where the next window starts preparing

-- A window's points: the way on from the rider, laid out as the minimap sees the world now (`v`). The path is the
-- world's, from the rider (its next point may be yards ahead). Drawn to its end, a window is kept however far they
-- go; cut short, until they near where it was cut.
local function Gather(self, win, v, line, first, last)
	local ref = win.ref
	ref.reach, ref.radius, ref.continent, ref.north, ref.west = v.reach, v.radius, v.continent, v.north, v.west
	ref.sin, ref.cos, ref.square = v.sin, v.cos, v.square
	local levels = Minimap:GetZoomLevels() or 0
	win.grow = 1 + MINI_GROW * (levels > 1 and Minimap:GetZoom() / (levels - 1) or 0)
	local px, py = win.xs, win.ys
	local count, lx, ly = 1, 0, 0
	px[1], py[1] = 0, 0
	local pn, pw, offN, offW = Offset(self, line, first, v.north, v.west)
	local along, span = 0, math.max(AHEAD, ref.reach * Trip.SPAN)
	local room, soon = math.huge, math.huge
	for i = first, last do
		local n, w
		n, w, pn, pw, along = Ridden(line, i, pn, pw, offN, offW, along)
		local x, y = Maps.OnMini(ref, n, w)
		if x ~= lx or y ~= ly then
			count = count + 1
			px[count], py[count] = x * ref.radius, y * ref.radius
			lx, ly = x, y
			if (n - ref.north) ^ 2 + (w - ref.west) ^ 2 > span * span then
				local left = math.max(0, span - Trip.ROOM * ref.reach)
				room, soon = left ^ 2, math.max(0, left - SOON * ref.reach) ^ 2
				break
			end
		end
	end
	win.line, win.first, win.last, win.room, win.soon, win.count = line, first, last, room, soon, count
end

-- A window laid on its pen. In turns while made ready: Maps.Ribbon yields after each piece (pen.yield).
local function Draw(self, win)
	local scale = MINI_LINE * win.grow
	Maps.Begin(win.pen, scale)
	local count = Maps.Trim(win.xs, win.ys, win.count, 0, MINI_SIZE * win.grow * RIM)
	if count > 2 then count = Simplify(win.xs, win.ys, count, MINI_BEND * scale) end
	if count > 1 then Maps.Ribbon(win.pen, win.xs, win.ys, count, self.color, self.look) end
	Maps.Finish(win.pen)
end

-- The next window, made ready a piece a frame out of sight (mini.job), so no frame in the air lays a whole one. One
-- coroutine a trip lays each in turn.
local function Laying(self)
	while true do
		local mini = self.mini
		local win = mini.job
		win.pen.yield = coroutine.yield
		Draw(self, win)
		win.pen.yield = nil
		mini.done = true
		coroutine.yield()
	end
end
local function Prepare(self, v, line, first, last)
	local mini = self.mini
	local win = mini.spare
	Gather(self, win, v, line, first, last)
	Maps.RimMask(win.mask, v.radius, v.square)
	mini.job, mini.done, win.begun = win, false, false
	mini.co = mini.co or coroutine.create(Laying)
end
-- One piece more of it.
local function Turn(self)
	local mini = self.mini
	local ok, err = coroutine.resume(mini.co, self)
	if not ok then
		mini.job.pen.yield = nil
		mini.co, mini.job, mini.done = nil, nil, false
		geterrorhandler()(err)
	end
end
-- Let go, the minimap's view or the line changed under it. (Stopped part way, its coroutine goes with it.)
local function Drop(mini)
	local job = mini.job
	if not job then return end
	job.pen.yield = nil
	if not mini.done then mini.co = nil end
	mini.job, mini.done = nil, false
end
-- Ready: shown in the place of the one before, which becomes the next to make ready.
local function Swap(mini)
	local was, now = mini.win, mini.job
	mini.spare, mini.job, mini.done = was, nil, false
	Use(mini, now)
	now.clip:Show()
	was.clip:Hide()
	mini.plateX, mini.inside, mini.mark.hold, mini.remark = nil, nil, nil, true
	-- (Cut to the rider the frame before, out of sight: Begun.)
	if now.begun then mini.startX, mini.startY = now.startX, now.startY else mini.startX = math.huge end
end
-- Laid: cut to the rider while still out of sight, shown the next frame.
local function Begun(win, v)
	local x, y = Maps.OnMini(win.ref, v.north, v.west)
	win.startX, win.startY, win.begun = x * win.ref.radius, y * win.ref.radius, true
	Maps.Start(win.pen, win.startX, win.startY, MINI_YOU)
end

-- Whether a point of the minimap (in its radii) is inside its rim.
local function Inside(x, y, square)
	local edge = Maps.EDGE
	if square then return math.abs(x) < edge and math.abs(y) < edge end
	return x * x + y * y < edge * edge
end

function Trip:LayMini()
	local mini = self.mini
	local v = Maps.Mini(self.view)
	local line, first, last
	if v then line, first, last = self.spec.Line(v.continent, v.north, v.west) end
	mini.hasLine = line ~= nil or v == nil
	-- (Asked here at every run while the trip shows, so the point ahead is the one ahead now.)
	self:Lead(line, first, last)
	if not line then
		Drop(mini)
		if mini.startX ~= 0 or mini.startY ~= 0 then mini.line = nil end
		Up(mini, false)
		return
	end
	-- The next window, while the minimap sees the world as it did when it was begun: a piece more of it each frame,
	-- shown once laid. Where the one shown runs out first, it is finished at once.
	local job = mini.job
	if job then
		if job.line == line and first >= job.first and job.last == last and SeenAlike(job.ref, v) then
			-- (A piece a frame; laid, cut to the rider the next; shown the one after. All at once where the one shown has
			-- run out.)
			local ref = mini.ref
			local urgent = (v.north - ref.north) ^ 2 + (v.west - ref.west) ^ 2 > mini.room
			if not mini.done then
				local rx, ry = Maps.OnMini(ref, v.north, v.west)
				local moving = (rx * ref.radius - mini.startX) ^ 2 + (ry * ref.radius - mini.startY) ^ 2 >= STEP * STEP
				if urgent then
					while mini.job and not mini.done do Turn(self) end
				elseif not moving then
					Turn(self)
					if mini.job and not mini.done then Turn(self) end
				else
					Turn(self)
				end
			elseif not job.begun then
				Begun(job, v)
				if urgent then Swap(mini) end
				mini.held = true
			else
				Swap(mini)
				mini.held = true
			end
			if urgent and mini.job == job and mini.done then
				if not job.begun then Begun(job, v) end
				Swap(mini)
			end
		else
			Drop(mini)
		end
	end
	Maps.RimMask(mini.mask, v.radius, v.square)
	local ref, plate, holder = mini.ref, mini.plate, mini.mark
	-- (The path laid is kept while what was laid still runs on past the minimap's rim: a flight passes a point of
	-- it every few yards, and laying it again at each was most of a flight's cost. What the rider has passed
	-- since is put out of sight as they pass it: Shy.Maps.Start, below.)
	local kept = mini.line == line and first >= mini.first and mini.last == last and SeenAlike(ref, v)
		and (v.north - ref.north) ^ 2 + (v.west - ref.west) ^ 2 <= mini.room
	-- The path rides a plate of the window's own, laid out as the minimap saw the world when it was laid, and slid
	-- with the rider: a region slides with the frame it is anchored to only within its own frame's tree.
	local riderX, riderY = 0, 0
	if kept then
		riderX, riderY = Maps.OnMini(ref, v.north, v.west)
		riderX, riderY = riderX * ref.radius, riderY * ref.radius
		-- (Nearing where this one was cut short: the next made ready, from here.)
		if not mini.job and (v.north - ref.north) ^ 2 + (v.west - ref.west) ^ 2 > mini.soon then Prepare(self, v, line, first, last) end
	else
		Drop(mini)
		Gather(self, mini.win, v, line, first, last)
		Use(mini, mini.win)
		Draw(self, mini.win)
	end
	-- The plate slides with every run's step.
	if riderX ~= mini.plateX or riderY ~= mini.plateY then
		mini.plateX, mini.plateY = riderX, riderY
		plate:SetPoint("CENTER", Minimap, "CENTER", -riderX, -riderY)
	end
	-- It begins where they are now (Shy.Maps.Start), clear of their arrow, so it keeps up with them however fast
	-- they go, never trailing back to where it was laid. Strayed off it, it is laid again next frame.
	-- (Not in the frame a window was cut out of sight or shown: the step waits a frame.)
	local moved = not kept or (not mini.held and (riderX - mini.startX) ^ 2 + (riderY - mini.startY) ^ 2 >= STEP * STEP)
	mini.held = false
	if moved then
		mini.startX, mini.startY = riderX, riderY
		local stray = Maps.Start(mini.pen, riderX, riderY, MINI_YOU)
		if stray and stray > Trip.STRAY then mini.line = nil end
	end
	-- Where the mark sits. In range it rides the plate, and a step moves it with the path. Out of range
	-- it waits at the rim: only that direction is worked out, as the rider moves.
	local size = MINI_SIZE * mini.grow
	if holder.size ~= size then
		holder.size = size
		holder:SetSize(size, size)
		holder.mark:SetSize(size, size)
	end
	-- (A window just shown: the mark is put on its plate, or at the rim, again.)
	if (moved or mini.remark) and not (kept and mini.inside) then
		mini.remark = false
		local lx, ly, bx, by, waiting = 0, 0, nil, nil, false
		local pn, pw, offN, offW = Offset(self, line, first, v.north, v.west)
		local along, from = 0, first
		-- (Flown on, where the line leaves the rim moves on along it: the walk starts a point short of where it left
		-- last, while that point is still in. Aboard, the line is shifted toward the rider: walked from them.)
		local exit = mini.exitAt
		if (not offN or (math.abs(offN) < 1 and math.abs(offW) < 1)) and exit and exit - 1 >= first and exit <= last then
			local x, y = Maps.OnMini(v, line.north[exit - 1], line.west[exit - 1])
			if Inside(x, y, v.square) then lx, ly, from = x, y, exit end
		end
		mini.exitAt = nil
		for i = from, last do
			local n, w
			n, w, pn, pw, along = Ridden(line, i, pn, pw, offN, offW, along)
			local x, y = Maps.OnMini(v, n, w)
			if x ~= lx or y ~= ly then
				local _, _, cx, cy, cut = Maps.Within(lx, ly, x, y, v.square)
				if not cx then break end
				bx, by = cx, cy
				if cut then
					waiting, mini.exitAt = true, i
					break
				end
				lx, ly = x, y
			end
		end
		mini.inside = not waiting
		local parent, px, py
		if mini.inside then
			local sx, sy = Maps.OnMini(ref, line.north[last], line.west[last])
			parent, px, py = plate, sx * ref.radius, sy * ref.radius
		else
			parent, px, py = Minimap, (bx or 0) * v.radius, (by or 0) * v.radius
		end
		if holder.hold ~= parent or not holder.hx or math.abs(holder.hx - px) > 0.5 or math.abs(holder.hy - py) > 0.5 then
			if holder.hold ~= parent then holder:ClearAllPoints() end
			holder:SetPoint("CENTER", parent, "CENTER", px, py)
			holder.hold, holder.hx, holder.hy = parent, px, py
		end
	end
	Up(mini, true)
end

-- Budgeted coroutine builder for large cold world-map ribbons so opening ShyMaps mid-flight never stalls a frame.
local function DropMap(map)
	if not map.job then return end
	map.pen.yield = nil
	if not map.done then map.co = nil end
	map.job, map.done = false, false
end

local function LayMapJob(self)
	while true do
		local map = self.map
		map.pen.yield = coroutine.yield
		Maps.Begin(map.pen, map.jobUnit)
		if map.jobCount > 1 then Maps.Ribbon(map.pen, map.xs, map.ys, map.jobCount, self.color, self.look) end
		Maps.Finish(map.pen)
		map.pen.yield = nil
		map.done = true
		coroutine.yield()
	end
end

local function StepMap(self, strokes)
	local map = self.map
	for _ = 1, strokes do
		if not map.job or map.done then break end
		local ok, err = coroutine.resume(map.co, self)
		if not ok then
			map.pen.yield = nil
			map.co, map.job, map.done = nil, false, false
			geterrorhandler()(err)
			return
		end
	end
	if map.done then map.job = false end
end

-- The world map: the line from the player to the mark where it lands, as far as the map shows it.
function Trip:LayMap(visible)
	local map = self.map
	if not map or (not visible and not map.frame:IsVisible()) then return end
	-- (The map shown by whatever draws it: the game, or ShyMaps' view.)
	local shown = Maps.ShownMap()
	-- (Where you are on it, past its edges too: the map shown may be the zone next to yours, with you still in sight.)
	local x, y = Maps.You(shown, true)
	local continent, north, west
	if x then continent, north, west = Shy.Here() end
	local line, first, last
	if north then line, first, last = self.spec.Line(continent, north, west) end
	if not line then
		DropMap(map)
		Maps.Begin(map.pen, 1)
		Maps.Finish(map.pen)
		map.road.line = nil
		if map.lined then
			map.lined = false
			map.mark:Hide()
		end
		return
	end
	local unit = Maps.MapScale()
	local width, height = map.frame:GetWidth(), map.frame:GetHeight()
	if not unit or width <= 0 then
		DropMap(map)
		if map.lined then
			Maps.Begin(map.pen, unit or 1)
			Maps.Finish(map.pen)
			map.road.line, map.lined = nil, false
			map.mark:Hide()
		end
		return
	end
	map.lined = true
	self:Count()
	-- The line's points on this map, kept for as long as the line and the map are the same. Where the map lies on
	-- the world as one rectangle, only that is kept (on.north...), and each point is worked out as it is laid.
	local on = map.on
	if on.line ~= line or on.map ~= shown or on.n ~= line.n then
		on.line, on.map, on.n = line, shown, line.n
		on.north, on.west, on.tall, on.wide = Maps.LineToMap(shown, line.continent, line.north, line.west, line.n, on.fx, on.fy, true)
	end
	local n0, w0, tall, wide = on.north, on.west, on.tall, on.wide
	local size = MAP_SIZE * unit
	-- The path ahead is of the world, so it is laid once, from where you were then, for as long as the map shows it
	-- as it did. Flying on only puts what you have passed out of sight (Shy.Maps.Start), clear of the game's dot.
	-- Strayed off it (a boat's deck), or the map changed: laid again from where you are.
	local past = 0.02 + Maps.Beyond()
	local road = map.road
	local kept = road.line == line and road.first ~= nil and first >= road.first and road.last == last and road.map == shown
		and road.w == width and road.h == height and road.unit == unit and road.past == past
	local head = MAP_SIZE * MAP_YOU * unit
	if kept then
		if map.job then return end
		local off = Maps.Start(map.pen, x * width, y * height, head)
		if off and off > head + MAP_SIZE * unit then road.line = nil end
		return
	end
	DropMap(map)
	local mxs, mys = map.xs, map.ys
	-- (It begins where you are: Start keeps it clear of you.)
	local count, lands = 1, true
	local px, py = x * width, y * height
	mxs[1], mys[1] = px, py
	-- (Aboard: the line from where the player stands, their offset from it shed over TAPER yards; the
	-- offset on this map is from where they stand on the line to where the map has them.)
	local pn, pw, offN = Offset(self, line, first, north, west)
	local ox, oy, along = 0, 0, 0
	if offN then
		local sx, sy = Maps.ToMap(shown, line.continent, pn, pw)
		if sx then ox, oy = x - sx, y - sy else offN = nil end
	end
	local minStep2 = (MAP_STEP_MIN * unit) ^ 2
	for i = first, last do
		local fx, fy
		if n0 then
			fx, fy = (line.west[i] - w0) / wide, (line.north[i] - n0) / tall
		else
			fx, fy = on.fx[i], on.fy[i]
		end
		if not fx then
			lands = false
			break
		end
		if offN then
			local n, w = line.north[i], line.west[i]
			along = along + math.sqrt((n - pn) ^ 2 + (w - pw) ^ 2)
			pn, pw = n, w
			local keep = 1 - along / TAPER
			if keep > 0 then fx, fy = fx + ox * keep, fy + oy * keep end
		end
		local out = fx < -past or fx > 1 + past or fy < -past or fy > 1 + past
		local cx, cy = fx * width, fy * height
		if i == first or i == last or out or (cx - px) ^ 2 + (cy - py) ^ 2 >= minStep2 then
			count = count + 1
			mxs[count], mys[count] = cx, cy
			px, py = cx, cy
		end
		-- (Where it leaves what the map's window may show it ends: the map's own edge, or as far past it as
		-- the ground goes on, Maps.Beyond.)
		if out then
			lands = false
			break
		end
	end
	local jx, jy = mxs[1], mys[1]
	local ex, ey = mxs[count], mys[count]
	local holder = map.mark
	holder:SetShown(lands and count > 0)
	if lands and count > 0 then
		if holder.scaled ~= unit then
			holder.scaled = unit
			holder:SetScale(unit)
		end
		if holder.sign ~= self.sign or holder.color ~= self.color then
			holder.sign, holder.color = self.sign, self.color
			holder.mark:Set(self.sign, self.color, holder.over)
		end
		local hx, hy = ex / unit, -ey / unit
		if holder.hx ~= hx or holder.hy ~= hy then
			holder.hx, holder.hy = hx, hy
			holder:SetPoint("CENTER", map.frame, "TOPLEFT", hx, hy)
		end
	end
	local bent = true
	if count > 1 then
		count = Maps.Trim(mxs, mys, count, head, lands and size * RIM or 0)
		if count > 2 then count, bent = Simplify(mxs, mys, count, MAP_BEND * unit) end
	end
	road.line, road.first, road.last, road.map, road.w, road.h, road.unit = line, first, last, shown, width, height, unit
	road.jx, road.jy, road.past = jx, jy, past
	if bent and count - 1 > MAP_SYNC and #map.pen.lines < count - 1 then
		map.job, map.done, map.jobCount, map.jobUnit = true, false, count, unit
		map.co = map.co or coroutine.create(LayMapJob)
		StepMap(self, MAP_SLICE)
		if map.job then map.driver:Wake() end
	else
		Maps.Begin(map.pen, unit)
		if count > 1 then Maps.Ribbon(map.pen, mxs, mys, count, self.color, self.look) end
		Maps.Finish(map.pen)
	end
end

-- Runs fn(self) unless the trip is put away; an error puts it away and is told once.
function Trip:Safe(fn)
	if self.broken then return end
	local ok, err = pcall(fn, self)
	if not ok then
		self.broken = true
		Maps.Lead(self)
		Drop(self.mini)
		self.mini.line = nil
		Up(self.mini, false)
		if self.map then
			DropMap(self.map)
			Maps.Begin(self.map.pen, 1)
			Maps.Finish(self.map.pen)
			self.map.mark:Hide()
			self.map.road.line, self.map.lined = nil, false
		end
		geterrorhandler()(err)
	end
end

-- Once a second while a mark shows: the time under it, and a hover kept up. Nothing ticks once none shows.
function Trip:Tell()
	local mini, map = self.mini, self.map
	local any = false
	if mini.up then
		any = true
		self:Clocked(mini.mark)
		self:Rehover(mini.mark)
	end
	if map and map.lined and map.frame:IsVisible() then
		any = true
		self:Clocked(map.mark)
		self:Rehover(map.mark)
	end
	if any then self:Count() end
end

function Trip:Count()
	if self.counting then return end
	self.counting = true
	C_Timer.After(TOLD, self.told)
end

-- The world map's part is made the first time the map is in sight once the trip has begun (Wanted, below): until
-- then nothing of it is made or laid. One listener hears the map for every trip.
local MapTold   -- (below)
local hearing = false

-- Whether the map is in sight now: the game's, or ShyMaps' view while it draws it.
local function MapUp()
	local canvas = Maps.Canvas()
	local frame = canvas and canvas.GetCanvas and canvas:GetCanvas()
	return frame ~= nil and frame:IsVisible() == true
end

local function MapShown(frame) frame.shyTrip:Safe(Trip.LayMap) end
local function MiniShown(frame) frame.shyTrip:Count() end

function Trip:SetupMap()
	if self.map or not WorldMapFrame then return end
	-- (Its line under every marker on the map, its own mark over them.)
	local map = { frame = Maps.LineLayer(1), over = Maps.MapLayer(1), on = { fx = {}, fy = {} }, road = {},
		xs = { depth = {} }, ys = {}, lined = false, job = false, done = false }
	self.map = map
	map.frame.shyTrip = self   -- (the trip a layer draws, for whoever holds the layer)
	map.pen = Maps.Pen(map.frame, "TOPLEFT", map.frame, true, true)
	map.mark = self:NewMark(map.over, MAP_SIZE)
	map.mark:Hide()
	-- (Kept out of sight while ShyMaps' view opens: laid as it comes into sight.)
	map.frame:SetScript("OnShow", MapShown)
	-- Laid again every MAP_EVERY seconds while the line can move on it (you move, a trip on it), and once a zoom
	-- has settled; at rest otherwise.
	local since = 0
	map.driver = Shy.Driver(map.frame, "trip: " .. tostring(self.strip) .. " on the world map", function(elapsed)
		since = since + elapsed
		-- (A zoom still moving: nothing laid. Still a moment: laid at once.)
		local zooming = map.settle ~= nil and GetTime() < map.settle
		if map.settle and not zooming then map.settle, since = nil, MAP_EVERY end
		if map.job and not zooming then
			StepMap(self, MAP_SLICE)
		elseif since >= MAP_EVERY and not zooming then
			since = 0
			self:Safe(self.LayMap)
		end
		return map.job or zooming or (map.lined and Shy.Moving())
	end)
end

-- Seconds until the minimap's next run: as long as the path takes to slide PACE.step pixels at the pace it slid
-- since the last run. Counted are the rider's move and the minimap's turn, at its rim.
local function Beat(mini, v, elapsed)
	local north, west, facing = v.north, v.west, v.facing or 0
	if not north then return PACE.least end
	local dn, dw, turn = north - (mini.atN or north), west - (mini.atW or west), math.abs(facing - (mini.atF or facing))
	mini.atN, mini.atW, mini.atF = north, west, facing
	if not (elapsed > 0 and v.reach and v.reach > 0) then return PACE.least end
	if turn > math.pi then turn = 2 * math.pi - turn end
	local per = mini.per
	if not per then
		per = Shy.Per(Minimap) or 1
		mini.per = per
	end
	local px = (math.sqrt(dn * dn + dw * dw) / v.reach + turn) * v.radius * per
	if px <= 0 then return PACE.most end
	return math.max(PACE.least, math.min(PACE.most, PACE.step * elapsed / px))
end

function Trip:SetupMini()
	local mini = { frame = CreateFrame("Frame", nil, Minimap), up = false, startX = 0, startY = 0, done = false }
	self.mini = mini
	mini.frame.shyTrip = self
	mini.frame:SetAllPoints()
	mini.frame:Hide()
	-- Two windows of the path: the one shown, and the next, made ready out of sight a piece a frame. The mark stays
	-- on the frame: its time sits just outside the rim and must not be cut off.
	mini.spare = Window(mini.frame, false)
	Use(mini, Window(mini.frame, true))
	mini.mark = self:NewMark(mini.frame, MINI_SIZE, "LEFT")
	mini.mark.mark:Set(self.sign, self.color, false)
	mini.markSign, mini.markColor = self.sign, self.color
	mini.driver = Shy.Driver(mini.frame, "trip: " .. tostring(self.strip) .. " on the minimap", function(elapsed)
		self:Safe(self.LayMini)
		local strayed = mini.up and mini.line == nil and not self.broken
		local busy = (strayed or mini.job ~= nil) and not self.broken
		local beat = Beat(mini, self.view, elapsed)
		mini.driver:Pace(strayed and PACE.retry or (busy and PACE.least or beat))
		return busy
	end, true, PACE.least)
	mini.frame:HookScript("OnShow", MiniShown)
end

-- The world map's part laid again whole.
function Trip:AgainMap()
	local map = self.map
	map.road.line = nil
	if map.frame:IsVisible() then
		self:LayMap(true)
		if map.lined or map.mark.tag.up then self:Clocked(map.mark) end
	end
	if not map.mark:IsShown() and Owns(map.mark) then Shy.Hover.Hide(map.mark) end
end

-- Laid again as it starts, changes (another sign, color or line) or ends.
function Trip:Again()
	local mini = self.mini
	Drop(mini)
	local lookChanged = mini.markSign ~= self.sign or mini.markColor ~= self.color
	if mini.up or lookChanged then mini.line = nil end
	if lookChanged then
		mini.markSign, mini.markColor = self.sign, self.color
		mini.mark.mark:Set(self.sign, self.color, mini.mark.over)
	end
	self:LayMini()
	if mini.up or mini.mark.tag.up then self:Clocked(mini.mark) end
	if not mini.up and Owns(mini.mark) then Shy.Hover.Hide(mini.mark) end
	if self.map then self:AgainMap() end
end

-- The world map's part, made now if the map is in sight, else the first time it is (MapTold).
function Trip:Wanted()
	self.wanted = true
	if self.map or not WorldMapFrame then return end
	if not hearing then
		hearing = true
		Maps.OnMap(MapTold)
	end
	if MapUp() then self:SetupMap() end
end

function Trip:Update()
	self.broken = false
	local hadMap = self.map ~= nil
	self:Safe(self.Again)
	if self.mini.hasLine then
		if not hadMap then
			self:Wanted()
			if self.map then self:Safe(self.AgainMap) end
		end
		self.mini.driver:Wake()
	end
	if self.map and self.map.lined then self.map.driver:Wake() end
end

function Trip:Look(sign, color, strip)
	self.strip = strip or self.strip
	if sign == self.sign and color == self.color then return end
	self.sign, self.color = sign or self.sign, color or self.color
	self:TagColor(self.mini.mark)
	if self.map then self:TagColor(self.map.mark) end
	self:Update()
end

function Maps.Trip(spec)
	local trip = setmetatable({ spec = spec, sign = spec.sign, color = spec.color, strip = spec.strip, look = spec.look or Maps.JOURNEY,
		view = {} }, Trip)
	trip.told = Shy.Clocked("trip: the time left", function()
		trip.counting = false
		trip:Safe(trip.Tell)
	end)
	trip:SetupMini()
	trips[trip] = true
	-- (The world map's layer is made at an Update with the map in sight, or as the map first shows after one.)
	return trip
end

-- The map told something: each trip's line laid again on it. A zoom's steps: the line stands on the map, which
-- carries it, a little too broad or fine meanwhile; it is laid as it should be once the zoom has been still a moment,
-- and nothing is laid while it moves. A trip whose world map part waits is made it once the map is in sight.
function MapTold(why)
	local up
	for trip in pairs(trips) do
		local map = trip.map
		if map then
			if why == "scale" then
				map.settle = GetTime() + MAP_SETTLE
				map.driver:Wake()
			else
				trip:Safe(trip.LayMap)
			end
		elseif trip.wanted then
			if up == nil then up = why == "open" or MapUp() end
			if up then
				trip:SetupMap()
				trip:Safe(trip.AgainMap)
				trip.map.driver:Wake()
			end
		end
	end
end

-- What else changes what a trip's maps show while you stand: the minimap's zoom, size, shape or turning, the
-- screen's pixels; and you setting off, for the world map's line (the minimap's follows you of itself).
-- (Laid at once: the driver's next beat may be a few frames off.)
local Wake = Shy.Clocked("trip: the minimap's view changed", function()
	for trip in pairs(trips) do
		trip.mini.per = nil
		if trip.mini.up then
			trip:Safe(trip.LayMini)
			trip.mini.driver:Wake()
		end
	end
end)
local events = CreateFrame("Frame")
for _, event in ipairs({ "MINIMAP_UPDATE_ZOOM", "CVAR_UPDATE", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", Wake)
Minimap:HookScript("OnSizeChanged", Wake)
hooksecurefunc(Shy, "SetMinimapShape", Wake)
Shy:On("SHY_MOVING", function(moving)
	if not moving then return end
	for trip in pairs(trips) do
		local map = trip.map
		if map and map.lined then map.driver:Wake() end
	end
end)
