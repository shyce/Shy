-- The edges of the HUD the fox can stand on ("ledges"), and ways to get from one to another. Positions are in UIParent
-- units.
--
-- A ledge is a table:
--   x0, x1   its ends, where the fox's middle can still stand
--   y        its height
--   left, right   for an end that is the open side of a frame: { x, foot }, the wall's x and its lower end. nil otherwise
--   boxes    the HUD boxes it is made of        floor   true for the bottom of the screen
--   tight    true if another piece hangs so low over it that the fox overlaps that piece. The fox doesn't go there by
--            itself. The parts with enough room are listed as ledges without it too
--   above    a tight ledge's: the boxes that hang over it, as keys
--   from, to   the ends of the whole edge it is part of, where other pieces cover the rest of it (Toys.lua)

local _, ns = ...
local HUD, UI = Shy.HUD, Shy.UI
local issecretvalue = issecretvalue
local max, min, abs, random = math.max, math.min, math.abs, math.random

local Ground = { JOIN = 14 }   -- JOIN is described below
ns.Ground = Ground

-- In fox heights, except LEVEL, JOIN, SOLID and MOST:
--   SIDE    how far from an end the fox's middle stays        CLEAR   free space above a ledge that isn't tight
--   LEVEL   edges this close in height count as one ledge, if the gap between them is at most JOIN units
--   SOLID   least opacity of what it can stand on
--   MOST    a piece drawn across at least this share of its width holds the fox on its whole width
--   UP      the highest hop. Higher ledges have to be climbed   FAR, NEAR   the longest and shortest hop across
--   WALL    the highest climb      LEAP    the longest jump across to a place that hops and climbs don't get it to
--   SNOW    how much of a border's art above the panel's edge (UI.LookOut) it stands on. The rest covers its feet. A share
local G = { SIDE = 0.30, CLEAR = 0.8, LEVEL = 3, JOIN = 14, SOLID = 0.35, MOST = 0.95, UP = 1.3, FAR = 3.2, NEAR = 1.1, WALL = 9,
	LEAP = 9, SNOW = 0.75 }
Ground.LEVEL = G.LEVEL

-- What is drawn
--
-- Many pieces are shown all the time with nothing in them: party frames without a party, a target frame without a target,
-- a grid with room for more buffs than there are. So a piece's rectangle is measured from the textures and text it draws.
-- Pieces that share a panel (Shy.Housings), like the action bars, all have the panel's rectangle instead.

-- The measurement in progress. l, b, r, t: around what was found so far, nil at first. L, B, R, T: the piece's frame, which
-- it's cut to, since glows and shadows reach past it. full: it fills the frame, so the rest needn't be looked at.
-- secret: something was left out because its values are secret. [1] to [4]: the regions that reach furthest to the left, down,
-- to the right and up.
local seen = {}

local function Begin(l, b, r, t)
	seen.L, seen.B, seen.R, seen.T = l, b, r, t
	seen.l, seen.b, seen.r, seen.t = nil, nil, nil, nil
	seen.full, seen.secret = false, false
end

-- Whether a value is true. Secret counts as false, and is noted.
local function Is(value)
	if issecretvalue(value) then
		seen.secret = true
		return false
	end
	return value and true or false
end

-- A value, or nil if it's secret. Every getter of a region can return a secret value, even the draw layer: the icons in the
-- damage meter's rows do.
local function Known(value)
	if issecretvalue(value) then return nil end
	return value
end

-- The rectangle of the words in a font string, which can be a lot smaller than the font string. Given the font string's.
-- Unchanged where the words or their size are secret.
local function Words(text, l, b, r, t)
	local wide, high, scale = Known(text:GetStringWidth()), Known(text:GetStringHeight()), Known(text:GetEffectiveScale())
	if not (wide and high and scale) then return l, b, r, t end
	local k = scale / UIParent:GetEffectiveScale()
	local spareX, spareY = max(0, r - l - wide * k), max(0, t - b - high * k)
	local across, up = Known(text:GetJustifyH()), Known(text:GetJustifyV())
	if across == "LEFT" then r = r - spareX elseif across == "RIGHT" then l = l + spareX else l, r = l + spareX / 2, r - spareX / 2 end
	if up == "TOP" then b = b + spareY elseif up == "BOTTOM" then t = t - spareY else b, t = b + spareY / 2, t - spareY / 2 end
	return l, b, r, t
end

-- Whether a texture is only light or shadow around something. Our files of that kind are named for it. mipped has the files
-- by texture, because the client can return a number for them.
local soft = setmetatable({}, { __index = function(t, file)
	local yes = false
	for _, word in ipairs({ "Glow", "Halo", "Shade", "Shadow", "Sheen" }) do
		yes = yes or file:find("AddOns.*" .. word .. "%f[%L]") ~= nil
	end
	t[file] = yes
	return yes
end })
local function Soft(texture)
	if Known(texture:GetBlendMode()) == "ADD" then return true end
	local mip = Shy.Theme.mipped[texture]
	local file = Known(mip and mip[1])
	return type(file) == "string" and soft[file]
end

-- alpha: the opacity of the frame it belongs to.
local function AddRegion(region, alpha)
	if not Is(region:IsShown()) or Known(region:GetDrawLayer()) == "HIGHLIGHT" then return end
	local opacity = region:GetAlpha()
	if issecretvalue(opacity) then
		seen.secret = true
		return
	end
	if opacity * alpha < G.SOLID then return end
	local words = Is(region:IsObjectType("FontString"))
	if words then
		local text = region:GetText()
		if not issecretvalue(text) and (text == nil or text == "") then return end
	elseif Is(region:IsObjectType("MaskTexture")) then
		return
	elseif Is(region:IsObjectType("Texture")) then
		local file, atlas = region:GetTexture(), region:GetAtlas()
		if not issecretvalue(file) and not issecretvalue(atlas) and file == nil and atlas == nil then return end
		if Soft(region) then return end
		local _, _, _, a = region:GetVertexColor()
		a = Known(a)
		if a and a * alpha < G.SOLID then return end
	end
	local l, b, r, t = UI.ScreenRect(region)
	if not l then
		if l == false then seen.secret = true end
		return
	end
	if words then l, b, r, t = Words(region, l, b, r, t) end
	l, b, r, t = max(l, seen.L), max(b, seen.B), min(r, seen.R), min(t, seen.T)
	if r - l < 1 or t - b < 1 then return end
	if not seen.l or l < seen.l then seen.l, seen[1] = l, region end
	if not seen.b or b < seen.b then seen.b, seen[2] = b, region end
	if not seen.r or r > seen.r then seen.r, seen[3] = r, region end
	if not seen.t or t > seen.t then seen.t, seen[4] = t, region end
	seen.full = seen.l < seen.L + 1 and seen.b < seen.B + 1 and seen.r > seen.R - 1 and seen.t > seen.T - 1
end

local function AddRegions(alpha, ...)
	for i = 1, select("#", ...) do
		if seen.full then return end
		AddRegion((select(i, ...)), alpha)
	end
end

local AddFrames

local function AddFrame(frame)
	if not Shy.CanReach(frame) then
		seen.secret = true
		return
	end
	if not Is(frame:IsShown()) then return end
	local alpha = Shy.Alpha(frame)
	if not alpha then
		seen.secret = true
		return
	end
	if alpha < G.SOLID then return end
	AddRegions(alpha, frame:GetRegions())
	AddFrames(frame:GetChildren())
end

function AddFrames(...)
	for i = 1, select("#", ...) do
		if seen.full then return end
		AddFrame((select(i, ...)))
	end
end

-- The last measurement of each box, because looking at everything a piece draws takes long:
--   L, B, R, T   its window then          alpha   the opacity of its frame
--   l, b, r, t   what was drawn in it, nil for nothing          [1] to [4]   the regions at those four edges
--   parts        how many of box.parts were visible             edge   how far its border is drawn above t
local marks = setmetatable({}, { __mode = "k" })

local function Near(a, b) return abs(a - b) < 0.5 end

-- The pieces the fox ignores: grids of icons with gaps in them, where he would stand on or hit empty space.
local GAPS = { ["shybuffs-shelf"] = true, ["shybuffs-debuffs"] = true, ["shydock-buffs"] = true, ["shydock-debuffs"] = true }

-- Chat windows out of the dock have no HUD box, so each gets a table here that stands for one: { id, foreign, chat = true }.
local chats = {}

-- Calls fn(box) for every piece the fox can touch, visible or not.
local function Each(fn)
	HUD.Each(function(box)
		if not GAPS[box.id] then fn(box) end
	end)
	ChatFrameUtil.ForEachChatFrame(function(frame)
		if frame == DEFAULT_CHAT_FRAME or frame.isDocked or HUD.Adopted(frame) then return end
		local box = chats[frame]
		if not box then
			box = { id = "chat." .. frame:GetName(), foreign = frame, chat = true }
			chats[frame] = box
		end
		fn(box)
	end)
end

-- The region of a piece's whole window, a header included. Can be a texture.
local function WindowOf(box)
	if not box.chat then return (HUD.Extent(box)) end
	local frame = box.foreign
	return frame:IsShown() and HUD.HousingOf(frame) or frame.Background or frame
end

-- How far the border of a panel in the current look is drawn above the panel's edge. frame: the panel, nil for no panel.
local function Edge(frame) return frame and frame.shyLook and G.SNOW * UI.LookOut(frame.shyLook) or 0 end

-- How many of a piece's frames outside its box can be seen (box.parts, see HUD.lua), and the rectangle l, b, r, t enlarged
-- to hold them.
local function Parts(box, l, b, r, t)
	local n = 0
	if type(box.parts) == "function" then
		for _, part in ipairs(box.parts()) do
			if Is(part:IsVisible()) then
				n = n + 1
				local pl, pb, pr, pt = UI.ScreenRect(part)
				if pl then l, b, r, t = min(l, pl), min(b, pb), max(r, pr), max(t, pt) end
			end
		end
	end
	return n, l, b, r, t
end

-- The frame of the panel a piece shares with others. nil without one, and while it can't be seen. While it slides into a
-- drawer or grows, the frame has the size that is drawn.
local function PanelFrame(box)
	if box.chat then return nil end
	local H = Shy.Housings
	local h = H and (H.Groups.Of(box) or H.Around(box))
	if not h or not h.frame:IsShown() then return nil end
	local alpha = Shy.Alpha(h.frame)
	if not alpha or alpha < G.SOLID then return nil end
	return h.frame
end

-- That panel's rectangle, its border's art included.
local function PanelOf(box)
	local frame = PanelFrame(box)
	if not frame then return nil end
	local l, b, r, t = UI.ScreenRect(frame)
	if not l then return nil end
	return l, b, r, t + Edge(frame)
end

-- The region whose rectangle moves when the piece does: its panel, or its window. Can be a texture.
function Ground.Region(box) return PanelFrame(box) or WindowOf(box) end

-- Whether the regions at the four edges of a measurement are still drawn there.
local function Holds(mark)
	Begin(mark.L, mark.B, mark.R, mark.T)
	for i = 1, 4 do
		local region = mark[i]
		if region ~= mark[i - 1] then
			-- A region of an aura button, if it was measured before auras became secret.
			if not Shy.CanReach(region) then return false end
			local parent = region:GetParent()
			if not Shy.CanReach(parent) then return false end
			local alpha = Shy.Alpha(parent)
			-- A region stays shown while a frame above it is hidden.
			if not alpha or alpha < G.SOLID or not Is(region:IsVisible()) then return false end
			AddRegion(region, alpha)
		end
	end
	return seen.l ~= nil and Near(seen.l, mark.l) and Near(seen.b, mark.b) and Near(seen.r, mark.r) and Near(seen.t, mark.t)
end

-- A drawn rectangle l, b, r, t of a window from L to R.
local function Whole(L, R, l, b, r, t)
	if r - l >= G.MOST * (R - L) then return L, b, R, t end
	return l, b, r, t
end

-- The rectangle a box is drawn in, with its header and panel. nil if nothing of it can be seen, false if that can't be told
-- from secret values.
-- The last measurement counts for as long as the window is in its place and what is at its edges is drawn. What appears
-- later inside it is found by Ground.Refresh. again: measures it in any case.
local function RectOf(box, again)
	local frame, window = box.foreign or box, WindowOf(box)
	local l, b, r, t = UI.ScreenRect(window)
	if not l then return l end
	if r - l < 1 or t - b < 1 then return nil end
	-- A background keeps its place while its chat window is hidden.
	if box.chat and not Is(frame:IsVisible()) then return nil end
	local pl, pb, pr, pt = PanelOf(box)
	if pl then return pl, pb, pr, pt end
	local alpha, mark, parts = Shy.Alpha(frame), marks[box], nil
	parts, l, b, r, t = Parts(box, l, b, r, t)
	if mark and not again and alpha and Near(mark.L, l) and Near(mark.B, b) and Near(mark.R, r) and Near(mark.T, t)
		and abs(mark.alpha - alpha) < 0.05 and mark.parts == parts then
		if not mark.l then return nil end
		if Holds(mark) then return Whole(l, r, mark.l, mark.b, mark.r, mark.t + mark.edge) end
	end
	marks[box] = nil
	Begin(l, b, r, t)
	local outline = not window.GetChildren
	if window ~= frame then
		-- A game window's panel has an empty texture for its outline. The frame that belongs to draws the panel.
		if outline then window = window:GetParent() end
		if window ~= UIParent then AddFrame(window) end
	end
	if not seen.full then AddFrame(frame) end
	if parts > 0 then AddFrames(unpack(box.parts())) end
	-- The border's art, if the panel's edge is the highest of what was found.
	local edge, top = 0, seen.l and seen[4]:GetParent()
	if top and seen.t > t - G.LEVEL then
		edge = outline and G.SNOW * UI.LookOut(Shy.Theme.Look()) or Edge(top.shyLook and top or window.shyLook and window or top:GetParent())
	end
	if alpha and (seen.l or not seen.secret) then
		mark = mark or {}
		mark.L, mark.B, mark.R, mark.T, mark.alpha, mark.parts, mark.edge = l, b, r, t, alpha, parts, edge
		mark.l, mark.b, mark.r, mark.t = seen.l, seen.b, seen.r, seen.t
		for i = 1, 4 do mark[i] = seen.l and seen[i] or nil end
		marks[box] = mark
	end
	if not seen.l then
		if seen.secret then return false end
		return nil
	end
	return Whole(l, r, seen.l, seen.b, seen.r, seen.t + edge)
end

-- Measures one visible piece again, the next one with each call. turn: the last one's number in Each.
local turn, number, pick = 0, 0, nil
local function Next(box)
	number = number + 1
	if number > turn and not pick and Is(WindowOf(box):IsVisible()) then pick, turn = box, number end
end
function Ground.Refresh()
	number, pick = 0, nil
	Each(Next)
	if pick then RectOf(pick, true) else turn = 0 end
end

-- Ledges

local rects = {}

-- Fills `rects` with every visible piece: { l, b, r, t, box }. Tables are reused.
local function Collect()
	local n = 0
	Each(function(box)
		local l, b, r, t = RectOf(box)
		if not l then return end
		n = n + 1
		local e = rects[n] or {}
		rects[n] = e
		e[1], e[2], e[3], e[4], e[5] = l, b, r, t, box
	end)
	for i = n + 1, #rects do rects[i] = nil end
end

-- What the fox can stand on now, as text: every visible piece's rectangle, and the ledges for a fox `tall` units high.
function Ground.Describe(tall)
	local out = {}
	local function N(v) return ("%.0f"):format(v) end
	for _, o in ipairs(Ground.Ledges(tall)) do
		local on = {}
		for i, box in ipairs(o.boxes) do on[i] = tostring(box.id or box.title) end
		out[#out + 1] = ("ledge %s to %s at %s%s: %s"):format(N(o.x0), N(o.x1), N(o.y), o.tight and " tight" or "",
			table.concat(on, ", "))
	end
	for _, e in ipairs(rects) do
		out[#out + 1] = ("piece %s: %s,%s to %s,%s"):format(tostring(e[5].id or e[5].title), N(e[1]), N(e[2]), N(e[3]), N(e[4]))
	end
	return table.concat(out, "\n")
end

-- Removes from1 to to1 from a list of { x0, x1, left, right } spans.
local function Cut(spans, from, to)
	for i = #spans, 1, -1 do
		local s = spans[i]
		if from < s[2] and to > s[1] then
			table.remove(spans, i)
			if to < s[2] then table.insert(spans, i, { to, s[2], nil, s[4] }) end
			if from > s[1] then table.insert(spans, i, { s[1], from, s[3], nil }) end
		end
	end
end

-- Every ledge there is now, for a fox `tall` units high.
function Ground.Ledges(tall)
	Collect()
	local wide, high = UIParent:GetWidth(), UIParent:GetHeight()
	local side, clear = G.SIDE * tall, G.CLEAR * tall
	local parts = {}
	local function Put(spans, y, box, tight, above, l, r)
		for _, s in ipairs(spans) do
			parts[#parts + 1] = { x0 = s[1], x1 = s[2], y = y, left = s[3], right = s[4], boxes = { box }, floor = not box, tight = tight,
				above = above, from = max(l, 0), to = min(r, wide) }
		end
	end
	local function Add(l, r, y, foot, box)
		if y + tall > high then return end
		local spans = { { l, r, foot and { l, foot }, foot and { r, foot } } }
		-- Where the edge runs through another piece, there is nothing to stand on.
		if box then
			for _, e in ipairs(rects) do
				if e[5] ~= box and e[4] > y + G.LEVEL and e[2] < y - G.LEVEL then Cut(spans, e[1], e[3]) end
			end
		end
		local whole, above
		for _, e in ipairs(rects) do
			if e[5] ~= box and e[4] > y + G.LEVEL and e[2] >= y - G.LEVEL and e[2] < y + clear and e[1] < r and e[3] > l then
				if box and not whole then
					whole, above = {}, {}
					for i, s in ipairs(spans) do whole[i] = { s[1], s[2], s[3], s[4] } end
				end
				if above then above[e[5]] = true end
				Cut(spans, e[1], e[3])
			end
		end
		Put(spans, y, box, nil, nil, l, r)
		if whole then Put(whole, y, box, true, above, l, r) end
	end
	for _, e in ipairs(rects) do Add(e[1], e[3], e[4], e[2], e[5]) end
	Add(0, wide, 0, nil, nil)
	table.sort(parts, function(a, b)
		if a.x0 ~= b.x0 then return a.x0 < b.x0 end
		return a.y < b.y
	end)
	-- Neighbors at the same height become one ledge.
	local out = {}
	for _, p in ipairs(parts) do
		local joined
		for _, o in ipairs(out) do
			if o.tight == p.tight and abs(o.y - p.y) <= G.LEVEL and p.x0 <= o.x1 + G.JOIN then
				if p.x1 > o.x1 then o.x1, o.right = p.x1, p.right end
				o.y, o.from, o.to = max(o.y, p.y), min(o.from, p.from), max(o.to, p.to)
				o.boxes[#o.boxes + 1], o.floor = p.boxes[1], o.floor or p.floor
				for box in pairs(p.above or {}) do o.above[box] = true end
				joined = true
				break
			end
		end
		if not joined then out[#out + 1] = p end
	end
	for i = #out, 1, -1 do
		local o = out[i]
		o.x0, o.x1 = max(o.x0, 0) + side, min(o.x1, wide) - side
		if o.x1 < o.x0 then table.remove(out, i) end
	end
	return out
end

-- Whether x, y is on one of a ledge's pieces.
local function On(ledge, x, y)
	for _, box in ipairs(ledge.boxes) do
		local l, b, r, t = RectOf(box)
		if l and x >= l and x <= r and y >= b and y <= t then return true end
	end
	return false
end

-- Where the fox goes when it's put on `ledge` at x: the ledge and the x on it. On a tight ledge that is the top of the
-- stack: the highest ledge of the pieces over it. If they have none (no room below the top of the screen), it stays.
function Ground.Rest(ledges, ledge, x)
	while ledge.above do
		local best
		for _, o in ipairs(ledges) do
			local on = max(o.x0, min(o.x1, x))
			if o.y > ledge.y + G.LEVEL and (not best or o.y > best.y) and on >= ledge.x0 and on <= ledge.x1 then
				for _, box in ipairs(o.boxes) do
					if ledge.above[box] then best = o end
				end
			end
		end
		if not best then break end
		ledge = best
	end
	return ledge, max(ledge.x0, min(ledge.x1, x))
end

-- The highest ledge under x, y (or the closest to it sideways, if there is none), and the x on it.
-- lift: a piece x, y is on counts too if its upper edge is at most this much higher.
function Ground.Under(ledges, x, y, lift)
	local best, at, score
	for _, o in ipairs(ledges) do
		if o.y <= y + 1 or (lift and o.y <= y + lift and On(o, x, y)) then
			local on = max(o.x0, min(o.x1, x))
			local s = abs(y - o.y) + 4 * abs(on - x) + (o.tight and 0.5 or 0)
			if o.y > y + 1 then s = s - lift end   -- before anything below it
			if not score or s < score then best, at, score = o, on, s end
		end
	end
	return best, at
end

-- Where the fox's feet, moving from x0, y0 to x1, y1, bring his body against a piece. e: its entry in `rects`.
-- half, head: his body's half width and its height. Returns nil, or the share of the move until then (0 to 1) and what he
-- hits: "side", "under" or "top".
local function Meet(e, x0, y0, x1, y1, half, head)
	local l, b, r, t = e[1] - half, e[2] - head, e[3] + half, e[4]
	if (x0 <= l and x1 <= l) or (x0 >= r and x1 >= r) or (y0 <= b and y1 <= b) or (y0 >= t and y1 >= t) then return nil end
	local dx, dy = x1 - x0, y1 - y0
	local inX, outX, inY, outY = -math.huge, math.huge, -math.huge, math.huge
	if dx > 0 then inX, outX = (l - x0) / dx, (r - x0) / dx elseif dx < 0 then inX, outX = (r - x0) / dx, (l - x0) / dx end
	if dy > 0 then inY, outY = (b - y0) / dy, (t - y0) / dy elseif dy < 0 then inY, outY = (t - y0) / dy, (b - y0) / dy end
	local share = max(inX, inY)
	if share > 1 or share >= min(outX, outY) then return nil end
	if share >= 0 then return share, inX > inY and "side" or dy > 0 and "under" or "top" end
	-- He touches it already, for example let go beside it. That only counts if he moves further into it.
	if (dx > 0 and x0 < e[1]) or (dx < 0 and x0 > e[3]) then return 0, "side" end
	if dy > 0 and y0 + head / 2 < e[2] then return 0, "under" end
end

-- The first piece he hits on such a move: the share, what he hits, and the piece's entry in `rects`. nil if his middle is
-- inside a piece: let go there, he first has to get out, and pieces in a stack touch each other.
local function FirstMet(x0, y0, x1, y1, half, head)
	local share, what, met
	local middle = y0 + head / 2
	for _, e in ipairs(rects) do
		if x0 > e[1] and x0 < e[3] and middle > e[2] and middle < e[4] then return nil end
		local s, w = Meet(e, x0, y0, x1, y1, half, head)
		if s and (not share or s < share) then share, what, met = s, w, e end
	end
	return share, what, met
end

-- The ledge on top of a piece for something that comes down on its corner at x, and the x on it. nil if there is none that
-- close, or it's on its way out over the end. vx: its speed. away: the speed that counts as on its way out.
local function Corner(ledges, e, x, vx, reach, away)
	local best, at
	for _, o in ipairs(ledges) do
		local on = max(o.x0, min(o.x1, x))
		if abs(o.y - e[4]) <= G.LEVEL and abs(on - x) <= reach and (x - on) * vx <= abs(x - on) * away
			and (not best or (best.tight and not o.tight)) then
			for _, box in ipairs(o.boxes) do
				if box == e[5] then best, at = o, on end
			end
		end
	end
	return best, at
end

-- Where the fox lands, thrown from x, y: the ledge and the x on it. If he hits the side or the underside of a piece
-- before that: nil, the x, the seconds until then, the y, and "side" or "under". If he meets nothing: nil, and the x where
-- he leaves the screen at the bottom. Uses the pieces found by the last Ground.Ledges.
-- vx, vy: his speed, in units per second    pull: gravity    edge: how far from the screen's sides he stays
-- tall: his height
-- sides: the screen's sides count as "side" too. Without it, he falls down along them.
function Ground.Thrown(ledges, x, y, vx, vy, pull, edge, tall, sides)
	local wide, t = UIParent:GetWidth(), 0
	local half, head = G.SIDE * tall, G.CLEAR * tall
	local before, was = y, x
	while before > 0 do
		t = t + 0.01
		local now = y + vy * t - pull * t * t / 2
		local at = x + vx * t
		local side = vx < 0 and at < edge or vx > 0 and at > wide - edge
		at = max(edge, min(wide - edge, at))
		local best
		if now < before then
			for _, o in ipairs(ledges) do
				-- At the same height the open part of an edge comes before a tight ledge, which would send him up the stack.
				if o.y <= before and o.y >= now and at >= o.x0 and at <= o.x1
					and (not best or o.y > best.y + (o.tight and 0 or -G.LEVEL) and (o.y > best.y or best.tight)) then
					best = o
				end
			end
		end
		local share, what, met = FirstMet(was, before, at, now, half, head)
		if best and (not share or what == "top" or (before - best.y) / (before - now) <= share) then return best, at end
		if what == "top" then
			local o, on = Corner(ledges, met, at, vx, 2 * half + 1, 2 * tall)
			if o then return o, on end
		elseif what then
			local after = t - 0.01 + 0.01 * share
			local high = what == "under" and share > 0 and met[2] - head or y + vy * after - pull * after * after / 2
			return nil, was + (at - was) * share, after, max(0, high), what
		end
		if sides and side then return nil, at, t, max(0, now), "side" end
		before, was = now, at
	end
	return nil, max(edge, min(wide - edge, x + vx * t))
end

-- The ledge the fox stands on at x, y, or nil if it's gone.
function Ground.At(ledges, x, y)
	local tight
	for _, o in ipairs(ledges) do
		if abs(o.y - y) <= G.LEVEL and x >= o.x0 - 1 and x <= o.x1 + 1 then
			if not o.tight then return o end
			tight = o
		end
	end
	return tight
end

-- The box under x on a ledge. nil on the bottom of the screen. A box with a secret position counts as under it.
function Ground.BoxAt(ledge, x)
	for _, box in ipairs(ledge.boxes) do
		local l, _, r = RectOf(box)
		if l == false or (l and x >= l - G.JOIN and x <= r + G.JOIN) then return box end
	end
end

-- Whether a piece covers x, y that isn't in `known` (boxes as keys, can be nil) and isn't `under`, the one he stands on.
function Ground.Covered(x, y, under, known)
	Collect()
	local region = under and Ground.Region(under)
	for _, e in ipairs(rects) do
		if x > e[1] and x < e[3] and y > e[2] and y < e[4] and e[5] ~= under and not (known and known[e[5]])
			and Ground.Region(e[5]) ~= region then
			return true
		end
	end
	return false
end

-- The height of a box's upper edge and its two ends. nil when it isn't there to stand on, false when that is secret.
function Ground.Top(box)
	local l, _, r, t = RectOf(box)
	if not l then return l end
	return t, l, r
end

-- Whether no piece covers the strip beside a wall the fox climbs in.
local function Open(wall, dir, tall, low, high)
	local l, r = dir == 1 and wall - 0.6 * tall or wall + 1, dir == 1 and wall - 1 or wall + 0.6 * tall
	for _, e in ipairs(rects) do
		if e[1] < r and e[3] > l and e[2] < high and e[4] > low + G.LEVEL then return false end
	end
	return true
end

-- The ways from x on the ledge `from` to other ones, as a list of:
--   kind    "hop" or "climb"
--   ledge   the ledge it leads to
--   start   where on `from` it starts      dir   1 to the right, -1 to the left
--   land    hop: the x it lands on         wall  climb: the wall's x
--   leap    true for a hop that is higher or longer than usual. Only with `leaps`, to ledges without another way
-- body, in units:
--   tall    the fox's height                   reach   how far from a wall it jumps at it
--   least   the lowest wall it can climb       grab    the highest a wall's lower end can be above `from`
--   past    how far behind a wall it stands after climbing it
local function Ways(ledges, from, x, body, leaps)
	local tall, ways = body.tall, {}
	for _, to in ipairs(ledges) do
		local rise, before = to.y - from.y, #ways
		-- A tight ledge has its open parts at the same height: walking gets it there.
		if to ~= from and not to.tight and not (from.tight and abs(rise) <= G.LEVEL and to.x0 < from.x1 and to.x1 > from.x0) then
			if rise <= G.UP * tall then
				-- From the closest point, but at least NEAR across, so that it never hops straight up or down.
				for dir = -1, 1, 2 do
					local start = max(from.x0, min(from.x1, max(to.x0, min(to.x1, x)) - dir * G.NEAR * tall))
					local land = max(to.x0, min(to.x1, start + dir * G.NEAR * tall))
					local far = (land - start) * dir
					if far >= G.NEAR * tall * 0.8 and far <= G.FAR * tall then
						ways[#ways + 1] = { kind = "hop", ledge = to, start = start, land = land, dir = dir }
					end
				end
			end
			if rise >= body.least and rise <= G.WALL * tall then
				for dir = -1, 1, 2 do
					local wall = dir == 1 and to.left or dir == -1 and to.right
					local start = wall and wall[1] - dir * body.reach
					-- The wall has to come down to where the fox grabs it.
					if start and start >= from.x0 and start <= from.x1 and wall[2] <= from.y + body.grab
						and Open(wall[1], dir, tall, from.y, to.y) then
						ways[#ways + 1] = { kind = "climb", ledge = to, start = start, wall = wall[1], dir = dir }
					end
				end
			end
			if leaps and #ways == before then
				-- Up past the nearer end and onto it. If `from` lies all below it, up in front of it.
				local best
				for dir = -1, 1, 2 do
					local land = dir == 1 and to.x0 or to.x1
					local start = max(from.x0, min(from.x1, land - dir * G.NEAR * tall))
					local far = (land - start) * dir
					if far >= G.NEAR * tall * 0.8 and far <= G.LEAP * tall and (not best or abs(start - x) < abs(best.start - x)) then
						best = { kind = "hop", ledge = to, start = start, land = land, dir = dir, leap = true }
					end
				end
				if not best and from.x0 >= to.x0 and from.x1 <= to.x1 then
					local dir = x < (to.x0 + to.x1) / 2 and 1 or -1
					local start = max(from.x0, min(from.x1, x))
					best = { kind = "hop", ledge = to, start = start, land = max(to.x0, min(to.x1, start + dir * G.NEAR * tall)), dir = dir,
						leap = true }
				end
				ways[#ways + 1] = best
			end
		end
	end
	return ways
end

-- A random one of them, or nil. Climbs are twice as likely as hops, since few layouts have many walls.
function Ground.Way(ledges, from, x, body)
	local ways = Ways(ledges, from, x, body)
	for i = 1, #ways do
		if ways[i].kind == "climb" then ways[#ways + 1] = ways[i] end
	end
	return #ways > 0 and ways[random(#ways)] or nil
end

-- Looks for the ledge with the least Far(ledge) that takes at most `most` ways from x on the ledge `from`, and stops at the
-- first where it is 0. Returns the shortest list of ways to it, the ledge, and its Far. leaps: see Ways.
local function Search(ledges, from, x, body, most, Far, leaps)
	local best, least = from, Far(from)
	-- Breadth first. came[ledge]: the way that led to it, with way.from the ledge before.
	local came, edge = { [from] = true }, { { from, x } }
	for _ = 1, most do
		if least == 0 then break end
		local following = {}
		for _, at in ipairs(edge) do
			for _, way in ipairs(least > 0 and Ways(ledges, at[1], at[2], body, leaps) or {}) do
				if not came[way.ledge] then
					came[way.ledge], way.from = way, at[1]
					local far = Far(way.ledge)
					if far < least then best, least = way.ledge, far end
					if far == 0 then break end
					following[#following + 1] = { way.ledge, way.land or way.wall + way.dir * body.past }
				end
			end
		end
		edge = following
	end
	local path, way = {}, came[best]
	while way ~= true do
		table.insert(path, 1, way)
		way = came[way.from]
	end
	return path, best, least
end

-- The shortest list of ways from x on the ledge `from` to the open ledge on top of `box`. Empty if it's there already, nil
-- if it takes more than `most` ways or can't be reached.
function Ground.Path(ledges, from, x, body, box, most)
	local path, _, far = Search(ledges, from, x, body, most, function(ledge)
		for _, b in ipairs(ledge.boxes) do if b == box then return 0 end end
		return 1
	end)
	return far == 0 and path or nil
end

-- The ways to the place closest to tx, ty that takes at most `most` of them. Returns the list (empty: on `from`), the ledge,
-- the x on it, and how far that is from tx, ty in units. 0: it gets there. room: how far past a ledge's end still counts.
-- leaps: from the closest place that hops and climbs get it to, at most this many ways more, leaps included. nil: none
function Ground.Toward(ledges, from, x, body, tx, ty, most, room, leaps)
	local function Far(ledge)
		local up, across = abs(ledge.y - ty), max(ledge.x0 - tx, tx - ledge.x1, 0)
		if up <= G.LEVEL and across <= room then return 0 end
		return across + 2 * up
	end
	local path, ledge, far = Search(ledges, from, x, body, most, Far)
	if far > 0 and leaps then
		local last = path[#path]
		if last then x = last.land or last.wall + last.dir * body.past end
		local more
		more, ledge, far = Search(ledges, ledge, x, body, leaps, Far, true)
		for _, way in ipairs(more) do path[#path + 1] = way end
	end
	return path, ledge, max(ledge.x0, min(ledge.x1, tx)), far
end
