-- Shy.Maps.Trip: shows a journey on the minimap and the world map: a flight, a boat, an escort.
--
-- It draws the line from you to the end, a mark there (at the minimap's edge while it's out of range), the time left
-- on the mark, and the mark's tooltip.
--
--   local trip = Shy.Maps.Trip(spec)
--   spec.color = { r, g, b }
--   spec.sign = "flight"            the mark's icon: one of Shy.Maps.SIGNS, or a sign of your own (see Shy.Maps.Mark)
--   spec.strip = "Flight"           the small heading of the tooltip
--   spec.Line(continent, north, west) -> line, first, last
--        line: { continent, north = {}, west = {}, n }. first: the next point ahead of that position. last: the end.
--        nil if there's nothing to show.
--   spec.Left() -> label, left, share, said
--        the countdown: seconds left (or so far), the share of the trip left (0 if unknown or past) and the time in
--        words ("about 1:23", "landing", "1:05 so far"). nil if there isn't one.
--   spec.To() -> name                the tooltip's title
--   spec.unknown = { title, sub }    the tooltip while Left returns nil (optional)
--   spec.Rows() -> rows              more tooltip rows, as Shy.Hover takes them (optional)
--   spec.aboard = true              you ride it. If you're beside the line, like on a ship's deck, it's drawn from you
--                                   and joins the real line over the first TAPER yards.
--   spec.look                       the line's look (default Shy.Maps.JOURNEY)
--   trip:Update()                   call it when the trip starts, changes or ends. Redraws both maps.
--   trip:Look(sign, color, strip)   changes these. nil keeps the old one.
--
-- Redrawing the line is expensive, so the minimap's is drawn once on a frame (the "plate") that slides as you move.
-- It holds only the next stretch (a "window"). The following window is drawn while hidden, one stroke a frame.
-- It's redrawn when you leave the line, or the minimap's zoom, size, shape or rotation changes.
--
-- An error is reported once and hides the trip until the next Update.

local UI = Shy.UI
local Maps = Shy.Maps

local MINI_SIZE, MAP_SIZE = 20, 27   -- the mark's size at the widest zoom
local MINI_GROW = 0.3        -- extra size at the minimap's closest zoom
local MINI_LINE = 0.65       -- scale of lines on the minimap
local MINI_YOU = 10          -- gap between the player arrow and the line, on the minimap
local MAP_YOU = 0.45         -- the same on the world map, in mark sizes
local RIM = 0.56             -- the line ends this far from the mark's middle, in mark sizes
-- The time left, on a dark capsule that overlaps the bottom of the mark, or its top near the minimap's bottom edge (Seat).
--   text, tall   font size and height, in units
--   pad, rim     space beside the text and the colored edge's thickness, in screen pixels
--   tuck         the share of its height that overlaps the mark
--   room         the share of the minimap's radius it must stay within, clear of the border's art
--   flip         units of sideways shift the other side of the mark must save before the capsule changes sides
local TAG = { text = UI.TYPE.small, tall = 14, pad = 4, tuck = 0.3, rim = 1, room = 0.94, flip = 2,
	fill = { 0.04, 0.04, 0.05, 0.92 } }
-- The capsule's art: one drawing for every height from `least` to `most` screen pixels, so it's sharp at any scale. The
-- texture is `wide` by `high`. Height h starts (h - least) * (h + least - 1) / 2 texels down and is h + 1 wide: the
-- left end (h / 2), one texel of the middle, the right end.
local CAPSULE = { file = Shy.MEDIA .. "Capsule", least = 8, most = 40, wide = 64, high = 1024 }

-- Returns the capsule's textures: left end, middle, right end.
local function Capsule(tag, layer, sub)
	local parts = {}
	for i = 1, 3 do
		parts[i] = tag:CreateTexture(nil, layer, nil, sub)
		parts[i]:SetTexture(CAPSULE.file)
	end
	return parts
end
-- h: height in screen pixels. inset: pixels in from each side of `tag`. unit: units per pixel.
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
	middle:SetTexCoord((cap + 0.5) / C.wide, (cap + 0.5) / C.wide, v0, v1)
	middle:ClearAllPoints()
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
	middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
end
local MAP_EVERY = 0.2        -- seconds between updates of the world map's line
local MAP_SETTLE = 0.5       -- seconds after the last zoom step before the line is redrawn
local MINI_BEND = 0.85       -- how far Simplify may move the minimap's line, in scaled pen units
local MAP_BEND = 1.4         -- the same for the world map, in screen pixels
local MAP_STEP_MIN = 2       -- world map points closer together than this many screen pixels are skipped
local MAP_SYNC = 24          -- a new world map line with more pieces than this is drawn over several frames
local MAP_SLICE = 24         -- strokes drawn each frame then (8 pieces)
local TAPER = 150            -- yards for a line that starts beside its path to join it (spec.aboard)
local TURN = 0.5             -- redraw once turning has moved a point at the minimap's edge this many units
local STEP = 1               -- minimap units you move before the line's start is moved up to you
local TOLD = 1               -- seconds between updates of the time and an open tooltip
-- How often the minimap runs: `step` is the screen pixels the line may move between runs. The rest are seconds:
-- `least` and `most` are the limits, `retry` is used right after you've left the line.
local PACE = { step = 0.45, least = 0.029, retry = 0.001, most = 0.1 }
local EMPTY = {}
local SIMP = { keep = {}, stack = {} }   -- reused by Simplify

local trips = setmetatable({}, { __mode = "k" })

-- Drops points that are within `eps` of the line without them (Douglas-Peucker), in place. Returns the new count and
-- whether the line bends at all.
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

-- For spec.aboard: the nearest place on the line (between points first - 1 and first), and how far north and west of
-- it you are. nil if you don't ride it.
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

-- Whether this mark's tooltip is open.
local function Owns(holder)
	return Shy.Hover ~= nil and Shy.Hover.Owner() == holder
end

local Trip = {}
-- Both in minimap ranges (its middle to its edge).
Trip.ROOM = 1.5             -- a window that ends before the line does must reach this far ahead of you
Trip.SPAN = 2.5             -- how much line a window holds (or AHEAD yards, if that's more)
Trip.STRAY = 4              -- minimap units you may be off the line before it's redrawn
Trip.__index = Trip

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
			-- "About 1:23 left"
			content.sub = (said:gsub("^%l", string.upper)) .. " left"
			content.bar = { have = share, color = self.color }
		else
			-- "Landing", "1:05 so far"
			content.sub = (said:gsub("^%l", string.upper))
		end
	end
	local rows = spec.Rows and spec.Rows()
	if rows then content.sections = { { rows = rows } } end
	Shy.Hover.Show(holder, content, { side = holder.side, keep = false })
end

-- Returns how far a tag centered at x, y must move sideways to stay on the minimap, or math.huge if it can't at that
-- height. x and y are units from the minimap's center. half: from the tag's center to the center of its round ends.
-- room: how far from the minimap's center those may be.
local function Shift(x, y, half, room, square)
	local most = room
	if square then
		if math.abs(y) > room then return math.huge end
	else
		local rest = room * room - y * y
		if rest <= 0 then return math.huge end
		most = math.sqrt(rest)
	end
	most = math.max(0, most - half)
	return math.max(-most, math.min(most, x)) - x
end

-- Anchors the tag to its mark: under it, or on the minimap above it or shifted sideways where the border would cover it.
-- LayMini sets holder.x, y (units from the minimap's center), radius and square; the world map's mark has none of them.
local function Seat(holder)
	local tag = holder.tag
	local h, per = tag.h, tag.per
	if not (h and tag.wide) then return end
	local above, shift = false, 0
	if holder.x then
		local x, y, square = holder.x, holder.y, holder.square
		local tall = h / per
		local half, room = (tag.wide - h) / per / 2, holder.radius * TAG.room - tall / 2
		local off = holder.size / 2 + tall * (0.5 - TAG.tuck)
		shift = Shift(x, y - off, half, room, square)
		if shift ~= 0 then
			local other = Shift(x, y + off, half, room, square)
			if math.abs(other) + (tag.above and 0 or TAG.flip) < math.abs(shift) then above, shift = true, other end
			if math.abs(shift) == math.huge then above, shift = false, 0 end
		end
		-- Whole pixels, rounded toward the minimap's center.
		shift = shift > 0 and math.ceil(shift * per - 0.01) or math.floor(shift * per + 0.01)
	end
	if tag.above == above and tag.shift == shift and tag.seatH == h and tag.seatPer == per then return end
	tag.above, tag.shift, tag.seatH, tag.seatPer = above, shift, h, per
	local tuck = math.floor(h * TAG.tuck + 0.5) / per
	tag:ClearAllPoints()
	if above then
		tag:SetPoint("BOTTOM", holder, "TOP", shift / per, -tuck)
	else
		tag:SetPoint("TOP", holder, "BOTTOM", shift / per, tuck)
	end
end

-- Updates the time on a mark, and hides it when it's unknown or past. The tag's size is whole screen pixels, set only
-- when the text or the scale changes.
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
	-- An even height, so the round ends (h / 2 wide) are whole pixels.
	local h = math.max(CAPSULE.least + 2 * TAG.rim, math.min(CAPSULE.most, 2 * math.floor(TAG.tall * per / 2 + 0.5)))
	local resized = tag.h ~= h or tag.per ~= per
	if resized then
		tag.h, tag.per = h, per
		tag:SetHeight(h * unit)
		LayCapsule(tag.edge, tag, h, 0, unit)
		LayCapsule(tag.fill, tag, h - 2 * TAG.rim, TAG.rim, unit)
	end
	if textChanged or resized or tag.wideAt ~= per then
		local wide = math.ceil(holder.clock:GetStringWidth() * per) + h + 2 * TAG.pad
		if tag.wide ~= wide or tag.wideAt ~= per then
			tag.wide, tag.wideAt = wide, per
			tag:SetWidth(wide * unit)
		end
	end
	Seat(holder)
	if not tag.up then
		tag.up = true
		tag:Show()
	end
end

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

-- side: which side its tooltip opens on.
function Trip:NewMark(parent, size, side)
	local holder = CreateFrame("Frame", nil, parent)
	holder.trip = self
	holder.side = side
	holder:SetSize(size, size)
	holder:SetFrameLevel(parent:GetFrameLevel() + 6)
	local mark = Maps.Mark(holder, size)
	mark:SetAllPoints()
	holder.mark = mark
	-- Clocked sizes and places it.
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

-- Point i of the line, shifted by your offset from it (offN, offW, from Offset). The shift shrinks to nothing over TAPER
-- yards. Returns the shifted point, the real one (pass it as pn, pw for the next i), and the yards walked so far.
local function Ridden(line, i, pn, pw, offN, offW, along)
	local n, w = line.north[i], line.west[i]
	if not offN then return n, w, n, w, along end
	along = along + math.sqrt((n - pn) ^ 2 + (w - pw) ^ 2)
	local keep = 1 - along / TAPER
	if keep > 0 then return n + offN * keep, w + offW * keep, n, w, along end
	return n, w, n, w, along
end

-- Tells Shy.Maps.Lead where the trip goes, or that it's over (no line).
function Trip:Lead(line, first, last)
	if line and last and line.north[last] then
		Maps.Lead(self, line.continent, line.north[last], line.west[last], line, first, last)
	else
		Maps.Lead(self)
	end
end

-- Whether a line drawn for one minimap view (`ref`) still fits another (`v`): the same zoom, size, shape and continent,
-- and turned by no more than TURN ("Rotate minimap" turns it).
local function SeenAlike(ref, v)
	if ref.reach ~= v.reach or ref.radius ~= v.radius or ref.continent ~= v.continent or ref.square ~= v.square then return false end
	return ref.cos * v.cos + ref.sin * v.sin > 0 and math.abs(ref.sin * v.cos - ref.cos * v.sin) * v.radius <= TURN
end

local function Up(mini, on)
	if mini.up == on then return end
	mini.up = on
	mini.frame:SetShown(on)
end

-- A window: a stretch of the minimap's line on a plate that slides. The line runs past the minimap's edge, so `clip` cuts
-- it off there and `mask` fades it (Maps.RimMask shapes it).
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

-- Makes `win` the current window.
local function Use(mini, win)
	mini.win, mini.pen, mini.plate, mini.mask, mini.ref = win, win.pen, win.plate, win.mask, win.ref
	mini.line, mini.first, mini.last, mini.room, mini.soon, mini.grow = win.line, win.first, win.last, win.room, win.soon, win.grow
end

local AHEAD = 500            -- a window holds at least this many yards
local SOON = 0.5             -- the next window is started this many minimap ranges before this one runs out

-- Fills a window with the points ahead of you, for the minimap view `v`. Sets win.room and win.soon: the yards you can
-- go, squared, before it runs out and before the next is started. Both are math.huge if it reaches the line's end.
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

-- Draws a window's points. With pen.yield set, Maps.Ribbon calls it after each stroke.
local function Draw(self, win)
	local scale = MINI_LINE * win.grow
	Maps.Begin(win.pen, scale)
	local count = Maps.Trim(win.xs, win.ys, win.count, 0, MINI_SIZE * win.grow * RIM)
	if count > 2 then count = Simplify(win.xs, win.ys, count, MINI_BEND * scale) end
	if count > 1 then Maps.Ribbon(win.pen, win.xs, win.ys, count, self.color, self.look) end
	Maps.Finish(win.pen)
end

-- The next window (mini.job) is drawn by a coroutine, one stroke a frame. Prepare starts it, Turn draws a stroke, Begun
-- moves its start up to you, and Swap shows it. A trip reuses one coroutine for all its windows.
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
local function Turn(self)
	local mini = self.mini
	local ok, err = coroutine.resume(mini.co, self)
	if not ok then
		mini.job.pen.yield = nil
		mini.co, mini.job, mini.done = nil, nil, false
		geterrorhandler()(err)
	end
end
-- Gives up on the next window. A coroutine stopped halfway can't be reused.
local function Drop(mini)
	local job = mini.job
	if not job then return end
	job.pen.yield = nil
	if not mini.done then mini.co = nil end
	mini.job, mini.done = nil, false
end
local function Swap(mini)
	local was, now = mini.win, mini.job
	mini.spare, mini.job, mini.done = was, nil, false
	Use(mini, now)
	now.clip:Show()
	was.clip:Hide()
	mini.plateX, mini.inside, mini.mark.hold, mini.remark = nil, nil, nil, true
	-- math.huge: LayMini moves its start this frame.
	if now.begun then mini.startX, mini.startY = now.startX, now.startY else mini.startX = math.huge end
end
local function Begun(win, v)
	local x, y = Maps.OnMini(win.ref, v.north, v.west)
	win.startX, win.startY, win.begun = x * win.ref.radius, y * win.ref.radius, true
	Maps.Start(win.pen, win.startX, win.startY, MINI_YOU)
end

-- Whether a point is on the minimap. x and y are shares of its radius.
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
	self:Lead(line, first, last)
	if not line then
		Drop(mini)
		if mini.startX ~= 0 or mini.startY ~= 0 then mini.line = nil end
		Up(mini, false)
		return
	end
	-- The next window: one stroke a frame (two while you stand still), then its start, then it's shown. If the current one
	-- has run out (urgent), all of that happens now.
	local job = mini.job
	if job then
		if job.line == line and first >= job.first and job.last == last and SeenAlike(job.ref, v) then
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
	-- kept: the current window still fits, so it only slides.
	local kept = mini.line == line and first >= mini.first and mini.last == last and SeenAlike(ref, v)
		and (v.north - ref.north) ^ 2 + (v.west - ref.west) ^ 2 <= mini.room
	-- How far you've moved since it was drawn, in minimap units.
	local riderX, riderY = 0, 0
	if kept then
		riderX, riderY = Maps.OnMini(ref, v.north, v.west)
		riderX, riderY = riderX * ref.radius, riderY * ref.radius
		if not mini.job and (v.north - ref.north) ^ 2 + (v.west - ref.west) ^ 2 > mini.soon then Prepare(self, v, line, first, last) end
	else
		Drop(mini)
		Gather(self, mini.win, v, line, first, last)
		Use(mini, mini.win)
		Draw(self, mini.win)
	end
	if riderX ~= mini.plateX or riderY ~= mini.plateY then
		mini.plateX, mini.plateY = riderX, riderY
		plate:SetPoint("CENTER", Minimap, "CENTER", -riderX, -riderY)
	end
	-- Hide what's behind you. Not in a frame that already did this for the next window (mini.held). If you've left the
	-- line, it's redrawn next frame.
	local moved = not kept or (not mini.held and (riderX - mini.startX) ^ 2 + (riderY - mini.startY) ^ 2 >= STEP * STEP)
	mini.held = false
	if moved then
		mini.startX, mini.startY = riderX, riderY
		local stray = Maps.Start(mini.pen, riderX, riderY, MINI_YOU)
		if stray and stray > Trip.STRAY then mini.line = nil end
	end
	-- The mark. In range it's anchored to the plate and slides with the line. Out of range it's placed where the line
	-- crosses the minimap's edge.
	local size = MINI_SIZE * mini.grow
	if holder.size ~= size then
		holder.size = size
		holder:SetSize(size, size)
		holder.mark:SetSize(size, size)
	end
	-- remark: a new window was just shown, so the mark needs its plate.
	if (moved or mini.remark) and not (kept and mini.inside) then
		mini.remark = false
		local lx, ly, bx, by, waiting = 0, 0, nil, nil, false
		local pn, pw, offN, offW = Offset(self, line, first, v.north, v.west)
		local along, from = 0, first
		-- Start the search at the point before the last crossing, if it's still on the minimap. Not while the line is
		-- shifted toward you.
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
	-- Where the mark is now, for its time's place (Seat). On the plate it has moved with it.
	if holder.hx then
		holder.radius, holder.square = v.radius, v.square
		if holder.hold == plate then
			holder.x, holder.y = holder.hx - riderX, holder.hy - riderY
		else
			holder.x, holder.y = holder.hx, holder.hy
		end
		if holder.tag.up then Seat(holder) end
	end
	Up(mini, true)
end

-- A long line on the world map is drawn by a coroutine too, MAP_SLICE strokes a frame, so opening the map during a flight
-- doesn't freeze the game for a moment.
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

-- Draws the line on the world map. visible: the caller has checked that the map is open.
function Trip:LayMap(visible)
	local map = self.map
	if not map or (not visible and not map.frame:IsVisible()) then return end
	local shown = Maps.ShownMap()
	-- x and y can be outside 0 to 1: the open map may be the zone next to yours, with you still in view.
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
	-- The line in this map's coordinates, cached. Usually that's just the map's rectangle in the world (on.north, west,
	-- tall, wide). If it doesn't have one, every point is stored in on.fx and on.fy.
	local on = map.on
	if on.line ~= line or on.map ~= shown or on.n ~= line.n then
		on.line, on.map, on.n = line, shown, line.n
		on.north, on.west, on.tall, on.wide = Maps.LineToMap(shown, line.continent, line.north, line.west, line.n, on.fx, on.fy, true)
	end
	local n0, w0, tall, wide = on.north, on.west, on.tall, on.wide
	local size = MAP_SIZE * unit
	-- If the line and the map haven't changed, only hide what's behind you (Maps.Start). If you've left the line, the next
	-- call redraws it.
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
	local count, lands = 1, true
	local px, py = x * width, y * height
	mxs[1], mys[1] = px, py
	-- ox, oy: your offset from the line (spec.aboard), in map shares. It shrinks to nothing over TAPER yards.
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
		-- Off the map (Maps.Beyond: how far past its edge the view shows ground), so the line ends here with no mark.
		if out then
			lands = false
			break
		end
	end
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
	road.past = past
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

-- Runs fn(self). An error is reported and hides the trip until the next Update.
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

-- Updates the times and an open tooltip. Runs every TOLD seconds until no mark is shown.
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

-- The world map's frames are created the first time the map is open during a trip (Trip:Wanted).
local MapTold            -- defined below. One listener for all trips.
local hearing = false    -- it's registered

local function MapUp()
	local canvas = Maps.Canvas()
	local frame = canvas and canvas.GetCanvas and canvas:GetCanvas()
	return frame ~= nil and frame:IsVisible() == true
end

local function MapShown(frame) frame.shyTrip:Safe(Trip.LayMap) end
local function MiniShown(frame) frame.shyTrip:Count() end

function Trip:SetupMap()
	if self.map or not WorldMapFrame then return end
	-- The line is under every pin on the map, the mark over them.
	local map = { frame = Maps.LineLayer(1), over = Maps.MapLayer(1), on = { fx = {}, fy = {} }, road = {},
		xs = { depth = {} }, ys = {}, lined = false, job = false, done = false }
	self.map = map
	map.frame.shyTrip = self
	map.pen = Maps.Pen(map.frame, "TOPLEFT", map.frame, true, true)
	map.mark = self:NewMark(map.over, MAP_SIZE)
	map.mark:Hide()
	map.frame:SetScript("OnShow", MapShown)
	-- Runs while you move, while a long line is being drawn, and until a zoom has settled.
	local since = 0
	map.driver = Shy.Driver(map.frame, "trip: " .. tostring(self.strip) .. " on the world map", function(elapsed)
		since = since + elapsed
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

-- Seconds until the minimap's next run: how long the line takes to move PACE.step pixels at your current speed, counting
-- the minimap's rotation.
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
	-- The mark isn't inside a window's clip frame, which would cut it at the minimap's edge.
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

function Trip:AgainMap()
	local map = self.map
	map.road.line = nil
	if map.frame:IsVisible() then
		self:LayMap(true)
		if map.lined or map.mark.tag.up then self:Clocked(map.mark) end
	end
	if not map.mark:IsShown() and Owns(map.mark) then Shy.Hover.Hide(map.mark) end
end

-- Redraws both maps, and hides a tooltip whose mark is gone.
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

-- Creates the world map's frames now if the map is open, or else when it opens (MapTold).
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
	return trip
end

-- The Maps.OnMap callback. While you zoom ("scale") the line just scales with the map. MAP_SETTLE seconds after the last
-- step it's redrawn at the right thickness.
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

-- The minimap's driver only runs while you move, so changes to its zoom, size, shape or scale are drawn here.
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
