-- Part of Shy.UI: the measurements of a housing (a panel's art in a look, see Looks.lua): its border, corners, header and the
-- frame its content goes in. Also a header's accent line, highlighted rows, and dressing a housing in a look
-- (UI.LookDress). UI.lua lists all the parts.

local _, ns = ...
local P = ns.ui
local UI, Theme, B, C, max, min = Shy.UI, Shy.Theme, Shy.Brand, Shy.UI.colors, math.max, math.min
local BRACKETS, Color, FLARE_H, Flare, Follow, KINDS = P.BRACKETS, P.Color, P.FLARE_H, P.Flare, P.Follow, P.KINDS
local Kin, LOOK, Over, WHITE, flares = P.Kin, P.LOOK, P.Over, P.WHITE, P.flares

-- UI.OnHead(region, point, house, side, x): anchors something in a header, at the height of the title.
--   house   what the header belongs to: a UI.Panel with a title, or a plate of a Shy.Skin kit with one
--   side    "LEFT", "RIGHT" or "CENTER" of the header
--   UI.OnHead(count, "RIGHT", house, "RIGHT", -PAD)
-- UI.HeadPoint returns that anchor as a table { point, to, relativePoint, x, y }, for kit:Place. Kin.HeadAt returns the five
-- values without making a table.
Kin.EDGE_OF = { LEFT = "TOPLEFT", RIGHT = "TOPRIGHT", CENTER = "TOP" }
function Kin.HeadAt(point, house, side, x)
	local to, y = house, house.shyHeadMid
	if not y then to, y = house.headTo, house.headY end
	if not y then y = UI.HeadMid(house) end
	side = side or "LEFT"
	return point, to, Kin.EDGE_OF[side] or ("TOP" .. side), x or 0, -y
end
function UI.HeadPoint(point, house, side, x)
	return { Kin.HeadAt(point, house, side, x) }
end

function UI.OnHead(region, point, house, side, x)
	region:SetPoint(Kin.HeadAt(point, house, side, x))
end

-- How far a title's middle is below the header's top: halfway between the lip (UI.HEAD) and the line. rim: where the strip
-- starts. strip: its height.
function UI.HeadMiddle(rim, strip, lip)
	return (lip + rim + strip) / 2
end

-- How far a look reaches into a housing, for keeping content off its frame. Each returns left, top, right, bottom in units
-- from the housing's edge, unless noted. x: a housing, or a look's name.
--   UI.LookBorder   the border's thickness (the look's `border`). Use this for text and buttons
--   UI.LookInside   where a background can start (`inside`), if the art reaches further in than the border
--   UI.LookReach    where the visible art ends (`reach`), if the border includes some empty space
--   UI.LookEmpty    where the frame starts (`empty`), if there is empty space around it
--   UI.LookFlush    the border or inside, on whole pixels, plus a gap
--   UI.LookHug      where the content of a thin bar goes, a cast bar for example (`hug`)
--   UI.LookBed      where a bar's fill or a row of cells goes
--   UI.LookHold     where a map or a picture goes
-- A look can set each of those values to a number for all sides, a table { left, top, right, bottom }, or a function(housing)
-- that returns one of them. The functions for headers are further down.

-- Returns left, top, right, bottom from such a value.
local function Sides(b)
	if type(b) == "table" then return b[1] or b.left or 0, b[2] or b.top or 0, b[3] or b.right or 0, b[4] or b.bottom or 0 end
	b = tonumber(b) or 0
	return b, b, b, b
end

-- Returns the look's name and the housing (nil for a name). Without a look the name is nil or false, and the measurements are
-- those of the forged look.
local function LookOf(x)
	local h = type(x) == "table" and x or nil
	-- A theme change while it was hidden hasn't been applied yet.
	if h and h.owed then P.Due(h) end
	local name = h and (type(h.look) == "string" and h.look or h.building) or x
	if type(name) == "table" then name = name.look end
	return name, h
end

-- How many pixels a unit is on a housing, or nil for a look's name.
function UI.LookPer(h)
	if type(h) ~= "table" then return nil end
	return h.per or (h.owner and h.owner.GetEffectiveScale and UI.Per(h.owner)) or nil
end
-- Looks with `crisp` draw their edge texture at a whole number of pixels per texel, and give their sizes in texels. This
-- converts them to units (UI.Texels). For a look's name it uses the screen's scale.
local function Fitted(name, h, l, t, r, b)
	if not UI.LookSays("crisp", name or Theme.LOOK_DEFAULT) then return l, t, r, b end
	local per, Texels = UI.LookPer(h), UI.Texels
	return Texels(l, per), Texels(t, per), Texels(r, per), Texels(b, per)
end
Kin.Fitted = Fitted

function UI.LookBorder(x)
	local name, h = LookOf(x)
	local m = name and UI.LookMeta(name)
	local b = m and (m.border or m.headOut) or LOOK.FILL_IN
	if type(b) == "function" then b = b(h) end
	return Fitted(name, h, Sides(b))
end

-- Pass the housing if you have it, since a small one can have other values. Nil uses the current look.
function UI.LookInside(x)
	x = x or Theme.Look()
	local name, h = LookOf(x)
	local n = name and UI.LookSays("inside", name)
	if type(n) == "function" then n = n(h) end
	if n ~= nil then return Fitted(name, h, Sides(n)) end
	return UI.LookBorder(x)
end

-- For content that adds a margin on both sides, like the column of tabs in the bags. Nil uses the current look.
function UI.LookReach(x)
	x = x or Theme.Look()
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local n = kind and kind.reach
	if type(n) == "function" then n = n(h) end
	if n ~= nil then return Fitted(name, h, Sides(n)) end
	return UI.LookInside(x)
end

-- Pass the housing. Move it out by this for a frame that starts exactly at an edge.
function UI.LookEmpty(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local n = kind and kind.empty
	if type(n) == "function" then n = n(h) end
	return Fitted(name, h, Sides(n))
end

--   per    pixels per unit. Nil uses the housing's. Without either, nothing is rounded
--   gap      extra units on every side, at least one pixel if it's over 0
--   inside   use UI.LookInside instead of UI.LookBorder
--   most     the most any side may be, so content covers part of a thick frame
function UI.LookFlush(x, per, gap, inside, most)
	local l, t, r, b = (inside and UI.LookInside or UI.LookBorder)(x)
	if most then
		local min = math.min
		l, t, r, b = min(l, most), min(t, most), min(r, most), min(b, most)
	end
	per = per or (type(x) == "table" and x.per) or nil
	if not per then
		gap = gap or 0
		return l + gap, t + gap, r + gap, b + gap
	end
	local g = gap and gap > 0 and UI.Pixels(gap, per, 1) or 0
	local Pixels = UI.Pixels
	return (Pixels(l, per) + g) / per, (Pixels(t, per) + g) / per, (Pixels(r, per) + g) / per, (Pixels(b, per) + g) / per
end

-- For a bar too low for the look's full border: the frame goes right round its content. Without a `hug` in the look that is
-- at most HUG_EDGE units of the border and a gap of HUG_GAP, the same as round a unit frame's bars.
local HUG_EDGE, HUG_GAP = 2, 1
function UI.LookHug(x, per)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local n = kind and kind.hug
	if type(n) == "function" then n = n(h) end
	if n == nil then return UI.LookFlush(x, per, HUG_GAP, true, HUG_EDGE) end
	local l, t, r, b = Sides(n)
	per = per or UI.LookPer(h)
	if not per then return l, t, r, b end
	local Pixels = UI.Pixels
	return Pixels(l, per) / per, Pixels(t, per) / per, Pixels(r, per) / per, Pixels(b, per) / per
end

-- UI.LookInside on whole pixels, less the look's `under`: how far a fill may reach under a frame that's drawn on top of the
-- content (shyLineOver). per: pixels per unit. Nil uses the housing's, else the screen's.
function UI.LookBed(x, per)
	x = x or Theme.Look()
	local l, t, r, b = UI.LookInside(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local under = kind and kind.under
	if type(under) == "function" then under = under(h) end
	if under then
		local ul, ut, ur, ub = Sides(under)
		l, t, r, b = l - ul, t - ut, r - ur, b - ub
	end
	per = per or UI.LookPer(h) or UI.Per(UIParent)
	if not per then return max(0, l), max(0, t), max(0, r), max(0, b) end
	local Pixels = UI.Pixels
	return max(0, Pixels(l, per)) / per, max(0, Pixels(t, per)) / per, max(0, Pixels(r, per)) / per,
		max(0, Pixels(b, per)) / per
end

-- UI.LookInside plus a gap (the look's `holds`), enough to clear cut corners (UI.LookCut), on whole pixels. If the frame is
-- drawn on top of the content (shyLineOver), it's the look's `flush` instead, and the frame hides the content's edge. per:
-- as in UI.LookBed.
function UI.LookHold(x, per)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local flush = kind and kind.flush
	if type(flush) == "function" then flush = flush(h) end
	if flush and h and h.owner and h.owner.shyLineOver then
		per = per or UI.LookPer(h) or UI.Per(UIParent)
		local l, t, r, b = Sides(flush)
		if not per then return l, t, r, b end
		local Pixels = UI.Pixels
		return Pixels(l, per) / per, Pixels(t, per) / per, Pixels(r, per) / per, Pixels(b, per) / per
	end
	local gap = kind and kind.holds
	if type(gap) == "function" then gap = gap(h) end
	gap = max(tonumber(gap) or LOOK.HOLD, math.ceil(UI.LookCut(x) / 2))
	return UI.LookFlush(x, per or UI.LookPer(h) or UI.Per(UIParent), gap, true)
end

-- The inner shadow over the edges of a map or a picture, in two layers: returns the soft one's depth and alpha, then the
-- tight one's. Nil if the look has none.
function UI.LookSunk(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local sunk = kind and kind.sunk
	if type(sunk) == "function" then sunk = sunk(h) end
	if sunk == false then return nil end
	sunk = type(sunk) == "table" and sunk or LOOK.SUNK
	return sunk[1], sunk[2], sunk[3], sunk[4]
end

-- How much of each corner the frame cuts off at 45 degrees, in units along each side (the look's `cut`). 0 for square
-- corners. What fills a corner has to be cut as well (UI.LevelTabCut).
function UI.LookCut(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local cut = kind and kind.cut
	if type(cut) == "function" then cut = cut(h) end
	return type(cut) == "number" and cut or 0
end

-- The frame's thickness around a header: left, top, right. It's the border, unless the look has a smaller one for headers
-- (`headIn`), as Grove does. All the header functions below use this.
function UI.LookHeadSides(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local n = kind and kind.headIn
	if type(n) == "function" then n = n(h) end
	if type(n) == "number" then return n, n, n end
	local l, t, r = UI.LookBorder(x)
	return l, t, r
end
function UI.LookHeadTop(x)
	local _, top = UI.LookHeadSides(x)
	return top
end

-- Extra space a look needs between its frame and a window's content (`content`), besides our normal margins. The top is
-- counted from the header. 0 for the built-in looks. Windows don't need this: UI.Body already includes it.
function UI.LookContentIn(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local c = kind and kind.content
	if type(c) == "function" then c = c(h) end
	return Sides(c or 0)
end

-- A window's body: the frame to anchor its content to, including the footer. It's the window minus the space its look needs
-- (UI.LookContentIn), and it follows the look, so windows don't have to deal with that. UI.Head makes one for every window.
--   local body = UI.Body(box)
--   list:SetPoint("TOPLEFT", body, "TOPLEFT", 8, -40)
--   UI.BodyIn(f)      its distance from the window's edges: left, top, right, bottom
--   UI.BodySize(f)    its width and height
--   UI.BodyFit(f, width, height)   sets the size of a window that sizes itself. Give the body's size. The look's space is
--                                  added, now and whenever it changes
-- A window with grip.flow works with the body's size everywhere (Grip.lua). SHY_BODY(window) fires when the body moved.
-- A window with secure buttons is protected, so in combat these changes wait until it ends.
UI.BodyWaiting = setmetatable({}, { __mode = "k" })   -- windows to update after combat
do
	local wait = CreateFrame("Frame")
	wait:RegisterEvent("PLAYER_REGEN_ENABLED")
	wait:SetScript("OnEvent", function()
		for f in pairs(UI.BodyWaiting) do
			UI.BodyWaiting[f] = nil
			UI.PlaceBody(f)
			local fit = f.shyBodyFit
			if fit then UI.BodyFit(f, fit[1], fit[2]) end
		end
	end)
end

function UI.PlaceBody(f)
	local body = f.shyBody
	if not body then return end
	if InCombatLockdown() and f:IsProtected() then
		UI.BodyWaiting[f] = true
		return
	end
	local l, t, r, b
	if f.shyBodyIn then
		l, t, r, b = f.shyBodyIn()   -- set by UI.WindowFold, for a window that opens upward
	else
		l, t, r, b = UI.LookContentIn(f.shyLook)
		t = t + (f.shyLook and f.shyLook.headGrow or 0)
	end
	local was = body.shyIn
	if was[1] == l and was[2] == t and was[3] == r and was[4] == b and body.shyPlaced then return end
	was[1], was[2], was[3], was[4], body.shyPlaced = l, t, r, b, true
	body:ClearAllPoints()
	body:SetPoint("TOPLEFT", f, "TOPLEFT", l, -t)
	body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -r, b)
	local fit = f.shyBodyFit
	if fit then UI.BodyFit(f, fit[1], fit[2]) end
	Shy:Fire("SHY_BODY", f)
end

function UI.Body(f)
	local body = f.shyBody
	if not body then
		body = CreateFrame("Frame", nil, f)
		body.shyIn = { 0, 0, 0, 0 }
		f.shyBody = body
		if f.shyLook then UI.LookFit(f.shyLook, true) end   -- some looks draw more on a window with a body
	end
	UI.PlaceBody(f)
	return body
end

-- All 0 for a window without a body.
function UI.BodyIn(f)
	local body = f and f.shyBody
	if not body then return 0, 0, 0, 0 end
	local i = body.shyIn
	return i[1], i[2], i[3], i[4]
end

-- How far from the body's edges a strip across the window has to start to stay off the frame (UI.LookInside): left, right,
-- bottom. 0 where the body is already inside it.
function UI.BodyFlush(f)
	local h = f and f.shyLook
	local l, _, r, b = (h and UI.LookInside or UI.LookBorder)(h)
	local il, _, ir, ib = UI.BodyIn(f)
	return max(0, l - il), max(0, r - ir), max(0, b - ib)
end

-- The same with UI.LookReach, for content that adds a margin.
function UI.BodyReach(f)
	local h = f and f.shyLook
	local l, _, r, b = (h and UI.LookReach or UI.LookBorder)(h)
	local il, _, ir, ib = UI.BodyIn(f)
	return max(0, l - il), max(0, r - ir), max(0, b - ib)
end

function UI.BodySize(f)
	local l, t, r, b = UI.BodyIn(f)
	return f:GetWidth() - l - r, f:GetHeight() - t - b
end

-- The width of the window's strips (UI.PlaceBand, UI.PlaceFoot), for content that should line up with them.
function UI.BodyAcross(f)
	local l, r = UI.BodyFlush(f)
	return UI.BodySize(f) - l - r
end

function UI.BodyFit(f, width, height)
	local fit = f.shyBodyFit
	if not fit then
		fit = {}
		f.shyBodyFit = fit
	end
	fit[1], fit[2] = width, height
	if InCombatLockdown() and f:IsProtected() then
		UI.BodyWaiting[f] = true
		return
	end
	local l, t, r, b = UI.BodyIn(f)
	width, height = width + l + r, height + t + b
	if f.id and Shy.HUD.Resize then Shy.HUD.Resize(f, width, height) else f:SetSize(width, height) end
end

-- How far the frame is drawn outside the housing's edge, in units (the look's `out`). Leave this much space between a
-- housing and what's next to it.
function UI.LookOut(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local out = kind and kind.out
	if type(out) == "function" then out = out(h) end
	return tonumber(out) or 0
end

-- The tail at the bottom of a chat bubble, in a look. Its art matches the look's edge. UI.LookTail returns:
--   tail      its name. The textures are Media/Tail<name>...: one per layer, "Inside" as a mask for the inside, and "Notch" as
--             a mask that cuts a gap in the bubble's edge (UI.LookEdges)
--   sizes     its measurements from Shy.Tails
--   layers    its edge: { { layer = , color = , alpha = , blend = }, ... }. color can be a function
--   inside    what fills it, bottom first: { fill = true } for the bubble's fill, or { color = , alpha = , file = ,
--             tile = units per repeat, blend = }
-- A look in Looks/*.lua has tail(h), which returns name, layers, inside.
local TAIL = { dark = { 0, 0, 0 }, fill = { { fill = true } } }
function TAIL.Bordered(h)
	return function()
		local metal = h and h.owner and h.owner.shyMetal or Theme.skin.metal
		return Color(metal)
	end
end
TAIL.core = {
	forged = function(h) return "Forged", { { layer = "Edge", color = TAIL.Bordered(h) } } end,
	steel = function(h) return "Steel", { { layer = "Edge", color = TAIL.Bordered(h) } } end,
	clear = function() return "Clear", { { layer = "Edge", color = WHITE } } end,
	eclipse = function() return "Eclipse", { { layer = "Edge", color = TAIL.dark } } end,
	riveted = function()
		return "Riveted", { { layer = "Edge", color = WHITE } }, { { fill = true }, { file = LOOK.BRUSHED, tile = 128, color = WHITE } }
	end,
}
-- The built-in looks' parts that draw the edge.
TAIL.edges = { "edge", "pane", "metalEdge", "well", "footWell", "rimTop", "rimBottom", "rimLeft", "rimRight" }
function UI.LookTail(x)
	local name, h = LookOf(x)
	local tails = Shy.Tails or {}
	local kind = name and KINDS[name]
	if kind and kind.tail then
		local tail, layers, inside = kind.tail(h)
		if tails[tail] then return tail, tails[tail], layers, inside or TAIL.fill end
	end
	local tail, layers, inside = (TAIL.core[name] or TAIL.core.forged)(h)
	return tail, tails[tail], layers, inside or TAIL.fill
end

-- Returns the textures that draw a housing's edge, without what's behind it, like its shadow. out: a table to add them to.
function UI.LookEdges(h, out)
	out = out or {}
	if not h then return out end
	local function Add(t)
		if t and t.AddMaskTexture then out[#out + 1] = t end
	end
	if h.owner and h.owner.shyEdge then Add(h.owner.shyEdge) end
	for _, key in ipairs(TAIL.edges) do Add(h[key]) end
	for _, t in ipairs(h.rivets or {}) do Add(t) end
	local kind = KINDS[h.look]
	for _, key in ipairs(kind and kind.edge or {}) do
		if not Kin.Listed(kind.behind, key) then
			Add(h[key])
			local pool = h.pools and h.pools[key]
			if pool then
				for _, t in ipairs(pool.list) do Add(t) end
			end
		end
	end
	return out
end

-- Returns the decorations on a housing's corners: { TL = { ... }, TR = , BL = , BR = }, or nil if the look has none. Each is
-- a region, or the key of one on the housing.
Kin.CORNER = { TOPLEFT = "TL", TOPRIGHT = "TR", BOTTOMLEFT = "BL", BOTTOMRIGHT = "BR" }
function UI.LookCorners(h)
	local kind = KINDS[h.look]
	if kind then return kind.corners end
	local brackets = h.brackets
	if not UI.LookSays("forged", h.look) or not (brackets and brackets[1]) then return nil end
	local corners = h.bracketCorners
	if not corners then
		corners = {}
		for i, def in ipairs(BRACKETS) do corners[Kin.CORNER[def[1]]] = { brackets[i] } end
		h.bracketCorners = corners
	end
	return corners
end

-- The same for the sides: { T = { ... }, B = , L = , R = }, with keys on the housing. Nil if the frame is one texture.
function UI.LookSides(h)
	local kind = KINDS[h.look]
	return kind and kind.sides or nil
end

-- Whether the look's fit draws a corner differently where pieces join, so it has to run again when that changes.
function UI.LookJoins(h)
	local kind = KINDS[h.look]
	return kind ~= nil and (kind.sides ~= nil or kind.joins == true)
end

-- For looks with `sides`, whose border is a run of tiled art along each side. A run normally ends at the piece's corner,
-- under the corner art. At an open corner without art (UI.Meet dropped it, or the piece is too small for any), both runs
-- continue partway across each other's art instead, which closes the border.
-- `sides` in these is { Top = { names }, Foot = , Left = , Right = }, with keys on the housing. Lengths are in units.
--   UI.LookEnds(h, grown, past, margin, close) -> ends    how far the runs go past each corner: { TL = , TR = , BL = ,
--                     BR = }. grown: the piece has corner art. past: the usual length. close: the length at an open
--                     corner. nil: Kin.RUN_CLOSE of `margin`, which is how far the art goes outside the edge. One table
--                     per housing. ends.code is a number that differs whenever the lengths do
--   UI.LookBands(h, g, sides, out, into, ends)    anchors the runs, from `out` outside the edge to `into` inside it. Both
--                     ends are anchored to the plate, so a resize needs no new anchors
--   UI.LookRun(h, sides, side, ends, at, long, length, past)    sets which part of the tile a side shows. at, long: for a
--                     run that goes `past` both its corners, in tiles. length: that run's length
Kin.RUN = { Top = { "TL", "TR" }, Foot = { "BL", "BR" }, Left = { "TL", "BL" }, Right = { "TR", "BR" } }
Kin.RUN_BIT = { TL = 1, TR = 2, BL = 4, BR = 8 }
Kin.RUN_CLOSE = 0.5
function UI.LookEnds(h, grown, past, margin, close)
	close = close or margin * Kin.RUN_CLOSE
	local ends = h.runEnds
	if not ends then
		ends = {}
		h.runEnds = ends
	end
	local off = UI.Meet and UI.Meet.Of(h) or 0
	local joined = UI.Meet and UI.Meet.Joined(h) or 0
	local open = 0
	for c, bit in pairs(Kin.RUN_BIT) do
		local closes = not (grown and off % (2 * bit) < bit) and joined % (2 * bit) < bit
		ends[c] = closes and max(past, close) or past
		if closes then open = open + bit end
	end
	ends.code = open + 16 * (past + 1000 * close)
	return ends
end

function UI.LookBands(h, g, sides, out, into, ends)
	local to, i, per = g.to, g.inset, g.per
	local l, t, r, b = i[1], i[2], i[3], i[4]
	local Px = UI.Px
	local function Lay(names, at1, x1, y1, at2, x2, y2)
		for _, name in ipairs(names) do
			local region = h[name]
			region:ClearAllPoints()
			region:SetPoint("TOPLEFT", to, at1, Px(x1, per), Px(y1, per))
			region:SetPoint("BOTTOMRIGHT", to, at2, Px(x2, per), Px(y2, per))
		end
	end
	Lay(sides.Top, "TOPLEFT", l - ends.TL, out - t, "TOPRIGHT", ends.TR - r, -t - into)
	Lay(sides.Foot, "BOTTOMLEFT", l - ends.BL, b + into, "BOTTOMRIGHT", ends.BR - r, b - out)
	Lay(sides.Left, "TOPLEFT", l - out, ends.TL - t, "BOTTOMLEFT", l + into, b - ends.BL)
	Lay(sides.Right, "TOPRIGHT", -r - into, ends.TR - t, "BOTTOMRIGHT", out - r, b - ends.BR)
end

function UI.LookRun(h, sides, side, ends, at, long, length, past)
	local corners = Kin.RUN[side]
	local lo, hi = ends[corners[1]] - past, ends[corners[2]] - past
	if length > 0 and (lo ~= 0 or hi ~= 0) then
		local scale = long / length
		at, long = at - lo * scale, long + (lo + hi) * scale
	end
	local across = side == "Top" or side == "Foot"
	for _, name in ipairs(sides[side]) do
		if across then h[name]:SetTexCoord(at, at + long, 0, 1) else h[name]:SetTexCoord(0, 1, at, at + long) end
	end
end

-- Returns the frame for art that a look draws on top of a housing's content, made on the first call. In a window it's `levels`
-- above the window. In a HUD piece it's above owner.shyLineOver, like the map of the minimap. Nil if the owner has neither:
-- then the art has to stay below the content.
function UI.LookOver(h, levels)
	local owner = h.owner
	local lined = owner.shyLineOver
	if not (lined or owner.shyWindow == true) then return nil end
	local over = h.over
	if not over then
		over = CreateFrame("Frame", nil, owner)
		over:SetAllPoints(owner)
		over:EnableMouse(false)
		h.over = over
	end
	if lined then
		-- Two levels up, to be above its line as well, which is on a child frame.
		over:SetFrameStrata(lined:GetFrameStrata())
		over:SetFrameLevel(lined:GetFrameLevel() + 2)
	else
		over:SetFrameLevel(owner:GetFrameLevel() + (levels or 1))
	end
	-- Remember which looks use it, for UI.LookRaised.
	if type(h.look) == "string" then
		h.raised = h.raised or {}
		h.raised[h.look] = true
	end
	return over
end

-- Returns the UI.LookOver frame if the current look draws on it, else nil. A bar under such art shows through it with UI.Wash.
function UI.LookRaised(h)
	local name, x = LookOf(h)
	if type(x) ~= "table" or not x.over or not x.raised or not x.raised[name] then return nil end
	return x.over
end

-- A wash is a texture that colors everything below it, with the MOD blend mode. It puts the color of a bar's fill on the art
-- that covers the bar, like snow or moss. MOD ignores alpha, so it would keep coloring the world while the HUD fades out. All
-- washes are hidden during that.
--   UI.Wash(parent, told) -> texture   place and size it yourself. told(on) runs when it's shown or hidden
--   UI.WashOver(wash, over) -> shown   puts it just above `over` (from UI.LookRaised). Nil hides it
do
	local washes = setmetatable({}, { __mode = "k" })
	local faded = false

	local function Stand(wash)
		local over = wash.over
		local on = over ~= nil and not faded
		if on then
			wash.holder:SetFrameStrata(over:GetFrameStrata())
			wash.holder:SetFrameLevel(over:GetFrameLevel() + 1)
		end
		wash.holder:SetShown(on)
		if on ~= wash.on then
			wash.on = on
			if wash.told then wash.told(on) end
		end
		return on
	end

	function UI.Wash(parent, told)
		local holder = CreateFrame("Frame", nil, parent)
		holder:SetAllPoints()
		holder:Hide()
		local wash = holder:CreateTexture(nil, "OVERLAY", nil, 7)
		wash:SetColorTexture(1, 1, 1, 1)
		wash:SetBlendMode("MOD")
		wash.holder, wash.told, wash.on = holder, told, false
		washes[wash] = true
		return wash
	end

	function UI.WashOver(wash, over)
		wash.over = over
		return Stand(wash)
	end

	Shy:On("SHY_IMMERSION_FADE", function(now)
		faded = now == true
		for wash in pairs(washes) do Stand(wash) end
	end)
end

-- The right side of UI.LookHeadSides.
function UI.LookHeadIn(look)
	local _, _, right = UI.LookHeadSides(look)
	return right
end

-- The widest side of the border, for a look in Looks/*.lua. 0 for the built-in ones, whose edge is a thin line.
function UI.LookFrameOut(look)
	local name = LookOf(look)
	if not (name and KINDS[name]) then return 0 end
	local l, t, r, b = UI.LookBorder(look)
	return max(l, t, r, b)
end

-- The functions below take a `house`, as UI.OnHead does. This returns its housing: a panel's shyLook, a kit plate's look, or
-- the housing itself.
local function HeadLook(house)
	if not house then return nil end
	if house.shyLook and house.shyLook.look then return house.shyLook end
	local look = house.look
	if type(look) == "table" and look.look then
		if not look.owner then look.owner = house.owner end
		return look
	end
	return house
end

-- A kit plate can be inset from its frame: left, top, right, bottom.
local function HeadInset(house)
	if not house then return 0, 0, 0, 0 end
	local inset = house.bounds and house.bounds.inset or house.inset or { 0, 0, 0, 0 }
	return inset[1] or 0, inset[2] or 0, inset[3] or 0, inset[4] or 0
end

-- How far the look's frame reaches into a header from the right, and from the left below.
function UI.HeadInnerRight(house)
	local _, _, right = UI.LookHeadSides(HeadLook(house))
	local _, _, inset = HeadInset(house)
	return inset + right
end

function UI.HeadInnerLeft(house)
	local left = UI.LookHeadSides(HeadLook(house))
	local inset = HeadInset(house)
	return inset + left
end

-- How far to inset the content of a HUD piece, the same on all sides.
function UI.LookFillIn(look)
	return UI.LookArt.FILL_IN + UI.LookFrameOut(look)
end

-- How far to inset a bar's fill inside a plaque's frame (the look's `fillIn`), so its corners don't stick out of cut ones. Nil
-- uses the current look.
function UI.LookFillInset(look)
	local kind = KINDS[LookOf(look) or Theme.Look()]
	return kind and kind.fillIn or LOOK.FILL_IN
end

-- A dress is how a look draws one kind of HUD piece on the inside, for looks that copy one of the game's styles: its
-- header, fonts, colors and bars. Each kind is separate, and a piece without a dress looks as it normally does.
--   UI.PieceDress(look, part, def)   sets the dress of `part` ("tracker", "xp", "cast", ...) in a look. Sets def.look. def:
--       head    the header, for UI.PieceHead: { tall = its height, x = where the title starts, right = space to keep free on
--               the right, title = the name of a global string to use as the title, words = (as in UI.DressWords),
--               fold = the fold button (as in UI.DressKey) }
--       type    fonts by role: { all = words, [role] = words }. A role can also have `inks`
--       inks    colors that replace the theme's: { text = { r, g, b }, ... }, with keys of UI.colors, or "accent"
--   UI.Dressed(part) -> def          in the current look, or nil
-- Its art. `name` is an atlas name, and `dress` a def:
--   UI.DressArt(texture, dress, name, sized, tint) -> width, height   sized: also sets the texture's size to that. tint: how
--                                    strongly it's tinted while the look tints its art (UI.GameTint's k), 1 if nil. False
--                                    for art that's never tinted, like a fill or an icon
--   UI.DressCut(texture, dress, name, x0, x1, tint) -> width, height   only the part from x0 to x1, in units of its width.
--                                    The result is the whole art's size. Nil without the art
--   UI.DressThree(owner, layer, sublevel) -> three   art in three parts, where only the middle stretches (see Three below)
--   UI.DressKey(owner, dress, key, state) -> art      a button's textures. key = { w = , h = , light = name,
--                                    [state] = { up = name, down = name } }. art:Press(on) and art:Light(on) switch them. A
--                                    nil key hides them
-- Its text and colors. These update when the look changes:
--   UI.DressPiece(frame, part)       everything under the frame uses the dress's colors
--   UI.DressLetter(fs, part, role)   a font string uses that role's font, or `all`
--   UI.DressSweep(frame, part)       the same for every font string under the frame that wasn't set up yet, as `all`
--   UI.DressKeep(fs)                 UI.DressSweep skips this one
--   UI.DressWords(fs, words)         sets a font string's font once. words = { font = a font object's name, color = { r, g,
--                                    b }, own = true to keep the string's size }. Nil restores its old font, but not its
--                                    color
do
	local DRESS = {}
	function UI.PieceDress(look, part, def)
		DRESS[look] = DRESS[look] or {}
		DRESS[look][part] = def
		def.look = look
		return def
	end
	function UI.Dressed(part)
		local by = DRESS[Theme.Look()]
		return by and by[part] or nil
	end
	function UI.DressArt(t, dress, name, sized, tint)
		local own = Shy.Slot.GameWear(t, name, dress.look)
		local w, tall
		if own then
			w, tall = own.width, own.height
		else
			local info = C_Texture.GetAtlasInfo(name)
			if info then w, tall = info.width, info.height end
		end
		if sized and w then t:SetSize(w, tall) end
		UI.GameTint(t, tint == nil and 1 or tint, dress.look)
		return w, tall
	end
	function UI.DressCut(t, dress, name, x0, x1, tint)
		local own = Shy.Slot.GameWear(t, name, dress.look)
		local info = own or C_Texture.GetAtlasInfo(name)
		if not info then return nil end
		local w = info.width
		-- The look's art is set as a file, so its coordinates are the file's. After SetAtlas, SetTexCoord counts from the
		-- atlas's rect: 0 to 1 is all of it.
		local u0, u1, v0, v1 = 0, 1, 0, 1
		if own then u0, u1, v0, v1 = own.leftTexCoord, own.rightTexCoord, own.topTexCoord, own.bottomTexCoord end
		t:SetTexCoord(u0 + (u1 - u0) * x0 / w, u0 + (u1 - u0) * x1 / w, v0, v1)
		UI.GameTint(t, tint == nil and 1 or tint, dress.look)
		return w, info.height
	end
	-- The object from UI.DressThree. Set three.squeeze = true to shrink both ends when it's narrower than they are.
	-- three.tint: as in UI.DressArt.
	local Three = {}
	Three.__index = Three
	function UI.DressThree(owner, layer, sublevel)
		local self = setmetatable({ k = 1, capL = 0, capR = 0 }, Three)
		self.left = owner:CreateTexture(nil, layer, nil, sublevel)
		self.run = owner:CreateTexture(nil, layer, nil, sublevel)
		self.right = owner:CreateTexture(nil, layer, nil, sublevel)
		self.run:SetPoint("TOPLEFT", self.left, "TOPRIGHT")
		self.run:SetPoint("BOTTOMLEFT", self.left, "BOTTOMRIGHT")
		self.right:SetPoint("TOPLEFT", self.run, "TOPRIGHT")
		self.right:SetPoint("BOTTOMLEFT", self.run, "BOTTOMRIGHT")
		return self
	end
	-- Sets the art. capL, capR: the widths of the ends. from, to: which part is stretched (nil: all between the ends). last:
	-- another art for the right end.
	function Three:Wear(dress, name, capL, capR, from, to, last)
		local tint = self.tint
		if self.colored then tint = false end
		local w = UI.DressCut(self.left, dress, name, 0, capL, tint)
		if not w then return end
		UI.DressCut(self.run, dress, name, from or capL, to or (w - capR), tint)
		UI.DressCut(self.right, dress, last or name, w - capR, w, tint)
		self.look = dress.look
		if self.capL == capL and self.capR == capR then return end
		-- If Stand ran first, the ends got a width of 0, and the game draws those at the texture's full width.
		self.capL, self.capR = capL, capR
		self.w, self.tight = nil, nil
		self.left:SetWidth(capL * self.k)
		self.right:SetWidth(capR * self.k)
	end
	-- Places it x and y in from the top left of `to`. k: scales the ends' width. Call SetWidth after this.
	function Three:Stand(to, x, y, tall, k)
		self.k, self.w, self.tight = k, nil, nil
		self.left:ClearAllPoints()
		self.left:SetPoint("TOPLEFT", to, "TOPLEFT", x, -y)
		self.left:SetSize(self.capL * k, tall)
		self.right:SetWidth(self.capR * k)
	end
	-- c: { r, g, b, a }, for a color that isn't the theme's. nil: the look's tint.
	function Three:Color(c)
		self.colored = c ~= nil
		for _, t in ipairs({ self.left, self.run, self.right }) do
			UI.GameTint(t, false)
			t:SetVertexColor(c and c[1] or 1, c and c[2] or 1, c and c[3] or 1, c and c[4] or 1)
			if not c and self.look and self.tint ~= false then UI.GameTint(t, self.tint or 1, self.look) end
		end
	end
	-- Sets the total width. If the ends don't fit in it, it hides everything and returns false, unless three.squeeze is set.
	local SLIVER = 0.01   -- the middle's width then, since a width of 0 means the file's width
	function Three:SetWidth(w)
		if w == self.w then return self.fits end
		self.w = w
		local ends = self.capL + self.capR
		local run = w - ends * self.k
		local fits = run > 0 or (self.squeeze == true and w > 0)
		if run > 0 then
			self.run:SetWidth(run)
			if self.tight then
				self.tight = nil
				self.left:SetWidth(self.capL * self.k)
				self.right:SetWidth(self.capR * self.k)
			end
		elseif fits then
			self.tight = true
			self.run:SetWidth(SLIVER)
			self.left:SetWidth(w * self.capL / ends)
			self.right:SetWidth(w * self.capR / ends)
		end
		if fits ~= self.fits then
			self.fits = fits
			self:SetShown(self.shown ~= false)
		end
		return fits
	end
	function Three:SetShown(on)
		self.shown = on and true or false
		on = self.shown and self.fits ~= false
		self.left:SetShown(on)
		self.run:SetShown(on)
		self.right:SetShown(on)
	end
	-- Each string's font from before: title = its size and flags if it had the theme's title font, else file, size, flags.
	local had = setmetatable({}, { __mode = "k" })
	function UI.DressWords(fs, words)
		local was = had[fs]
		if not words then
			if not was then return end
			had[fs] = nil
			if was.title then
				Theme.Face(fs, was.title.size, was.title.flags)
			elseif was.file then
				fs:SetFont(was.file, was.size, was.flags)
			end
			return
		end
		local object = _G[words.font]
		if not object then return end
		if not was then
			local file, size, flags = fs:GetFont()
			was = { title = UI.TitleFontMade(fs:GetFontObject()), file = file, size = size, flags = flags }
			had[fs] = was
		end
		if words.own then
			local file = object:GetFont()
			local size = was.title and was.title.size or was.size
			-- The theme may have changed the font since, so compare that too.
			if file and size and (was.put ~= file or was.putSize ~= size or fs:GetFont() ~= was.putSaid) then
				was.put, was.putSize = file, size
				fs:SetFont(file, size, "")
				was.putSaid = fs:GetFont()
			end
		elseif fs:GetFontObject() ~= object then
			was.put = nil
			local across = fs:GetJustifyH()
			fs:SetFontObject(object)
			if type(across) == "string" then fs:SetJustifyH(across) end
		end
		if words.color then UI.Ink(fs, words.color) end
	end
	local lettered = setmetatable({}, { __mode = "k" })   -- font string -> { part, role }, or false (UI.DressKeep)
	local pieces = setmetatable({}, { __mode = "k" })     -- frame -> part
	local maps = setmetatable({}, { __mode = "k" })       -- a dress or a role's words -> its colors for Theme.Inks
	-- Theme.Inks takes a map from the theme's color table to the replacement. This adds `inks` to one.
	local function Named(map, inks)
		for name, ink in pairs(inks) do
			local of = name == "accent" and Theme.Accent or C[name]
			if of then map[of] = { ink[1], ink[2], ink[3], type(of) == "table" and of[4] or nil } end
		end
		return map
	end
	local function Inks(dress)
		if not (dress and dress.inks) then return nil end
		local map = maps[dress]
		if not map then
			map = Named({}, dress.inks)
			maps[dress] = map
		end
		return map
	end
	-- A role's colors on top of the piece's.
	local function RoleInks(dress, words)
		if not (words and words.inks) then return nil end
		local map = maps[words]
		if not map then
			map = Named(dress.inks and Named({}, dress.inks) or {}, words.inks)
			maps[words] = map
		end
		return map
	end
	local function Letter(fs, l)
		local dress = UI.Dressed(l.part)
		local type_ = dress and dress.type
		local words = type_ and (type_[l.role] or type_.all) or nil
		UI.DressWords(fs, words)
		Theme.Inks(fs, RoleInks(dress, words), true)
	end
	function UI.DressKeep(fs) lettered[fs] = false end
	function UI.DressLetter(fs, part, role)
		local l = lettered[fs]
		if not l then
			l = {}
			lettered[fs] = l
		end
		l.part, l.role = part, role or "all"
		Letter(fs, l)
		return fs
	end
	function UI.DressPiece(frame, part)
		pieces[frame] = part
		Theme.Inks(frame, Inks(UI.Dressed(part)))
	end
	local function Strings(part, ...)
		for i = 1, select("#", ...) do
			local region = select(i, ...)
			if lettered[region] == nil and region.IsObjectType and region:IsObjectType("FontString") then
				UI.DressLetter(region, part)
			end
		end
	end
	local function Sweep(part, ...)
		for i = 1, select("#", ...) do
			local frame = select(i, ...)
			if not (frame.IsForbidden and frame:IsForbidden()) then
				Strings(part, frame:GetRegions())
				Sweep(part, frame:GetChildren())
			end
		end
	end
	function UI.DressSweep(frame, part) Sweep(part, frame) end
	local function InkPieces()
		for frame, part in pairs(pieces) do Theme.Inks(frame, Inks(UI.Dressed(part))) end
	end
	Shy:On("SHY_THEME", function()
		Theme.InksOnce(InkPieces)
		for fs, l in pairs(lettered) do
			if l then Letter(fs, l) end
		end
	end)
	-- The theme may just have set its new font on these.
	Shy:On("SHY_FONT", function()
		for fs, l in pairs(lettered) do
			local was = l and had[fs]
			if was then was.put = nil end
			if l then Letter(fs, l) end
		end
	end)
	local Key = {}
	Key.__index = Key
	function Key:Press(on)
		self.down:SetShown(on and true or false)
		self.up:SetShown(not on)
	end
	function Key:Light(on) self.light:SetShown(on and true or false) end
	function Key:SetShown(on)
		self.shown = on
		self.up:SetShown(on)
		if not on then
			self.down:Hide()
			self.light:Hide()
		end
	end
	function UI.DressKey(owner, dress, key, state)
		local art = owner.shyDressKey
		if not key then
			if art then art:SetShown(false) end
			return nil
		end
		if not art then
			art = setmetatable({}, Key)
			owner.shyDressKey = art
			art.up = owner:CreateTexture(nil, "ARTWORK", nil, 2)
			art.down = owner:CreateTexture(nil, "ARTWORK", nil, 2)
			art.light = owner:CreateTexture(nil, "OVERLAY", nil, 2)
			art.light:SetBlendMode("ADD")
			art.down:SetAllPoints(art.up)
			art.light:SetAllPoints(art.up)
			art.down:Hide()
			art.light:Hide()
		end
		local pictures = key[state]
		art.up:SetSize(key.w, key.h)
		UI.DressArt(art.up, dress, pictures.up)
		UI.DressArt(art.down, dress, pictures.down)
		UI.DressArt(art.light, dress, key.light)
		if not art.shown then
			art.shown = true
			art.up:Show()
		end
		return art
	end
	-- Returns a dress's header in the form of UI.HeadBand, or nil. Only for a panel with a header. Cached, once with room for the
	-- fold button and once without.
	function Kin.DressBand(h)
		local dress = h.is and h.headStripH0 and UI.Dressed(h.is)
		local head = dress and dress.head
		if not head then return nil end
		local keyed = UI.PieceKeyed ~= nil and UI.PieceKeyed(h)
		local key = keyed and "band" or "bare"
		local band = head[key]
		if not band then
			band = { height = head.tall, mid = head.tall / 2, left = head.x, right = keyed and head.right or head.x }
			head[key] = band
		end
		return band
	end
end
function Kin.HeadHouse(house)
	return house.shyLook or (type(house.look) == "table" and house.look) or house
end

-- Returns the title bar that a look draws itself, like the native one, or that a piece's dress sets. Nil if the header is our
-- normal one.
--   .height, .mid   its height, and the title's middle from the top
--   .left           where the title starts, past a portrait
--   .right          space to keep free on the right
--   .after          where to put what follows the title, such as tabs
--   .control        the height of a button on it
--   .text, .font    the size of the tabs' text, and the title's font object
--   .seam           from the window's top to the line in the bar's art that the open tab lights up. Nil: the accent line
function UI.HeadBand(house)
	if type(house) ~= "table" then return nil end
	local h = Kin.HeadHouse(house)
	if h.owed then P.Due(h) end
	local dressed = Kin.DressBand(h)
	if dressed then return dressed end
	local kind = type(h.look) == "string" and KINDS[h.look]
	if not (kind and kind.band) then return nil end
	return kind.band(h)
end

-- Returns the font string that shows a window's title: the look's (`titleText`), or box.head.title. Can be nil.
function UI.TitleWords(box)
	local h = box and box.shyLook
	if h and h.owed then P.Due(h) end
	local kind = h and type(h.look) == "string" and KINDS[h.look]
	local own = kind and kind.titleText and kind.titleText(h)
	if own then return own end
	return box and box.head and box.head.title or nil
end

-- How far the × is from the right edge. It has the same space to its right as above it, and at least the row's padding. On a
-- look's title bar, the × is already part of band.right. So this returns the place of a × one step further right, and what's
-- placed after it ends up where it should.
function UI.HeadCloseRight(house, size)
	size = size or UI.HEAD.window
	local band = UI.HeadBand(house)
	if band then return band.right - size.control - (size.apart or 2) end
	local over = UI.HeadMid(house, size) - size.control / 2 - UI.HeadInnerTop(house)
	return UI.HeadInnerRight(house) + max(over, (size.rowPad or 1) + (size.clear or 0))
end

-- Where a header's icon or title starts from the left: the padding, plus the frame if it's thicker than the forged look's
-- line.
function UI.HeadLeft(house, size)
	size = size or UI.HEAD.window
	local band = UI.HeadBand(house)
	if band then return band.left end
	-- size.pad already includes the forged look's line.
	return UI.HeadInnerLeft(house) + size.pad - UI.Texels(LOOK.FILL_IN, UI.LookPer(HeadLook(house)))
end

-- Returns the table that has the title strip's sizes (headStripTop, headY, headLine): the house or its shyLook.
local function HeadStrip(house)
	if not house then return nil end
	if house.headStripTop then return house end
	if house.shyLook and house.shyLook.headStripTop then return house.shyLook end
	return house
end

-- How far the title's middle is below the top. Titles, buttons and the × are all at this height: halfway between the lip and
-- the line, or between the frame and the line if the frame is thicker than the lip.
function UI.HeadMid(house, size)
	size = size or UI.HEAD.window
	local band = UI.HeadBand(house)
	if band then return band.mid end
	local strip = HeadStrip(house)
	local mid = (strip and (strip.headY or strip.shyHeadMid)) or UI.HeadMiddle(2, size.line - 2, size.lip)
	local line = strip and strip.headLine or size.line
	local top = UI.LookHeadTop(HeadLook(house))
	local _, inset = HeadInset(house)
	local face = (top or 0) + (inset or 0)
	local lip = 2 * mid - line   -- since mid is halfway between them
	if face > lip then mid = (face + line) / 2 end
	return mid
end

-- How far below the top a header's free space starts: at the strip, or below a thick frame.
function UI.HeadInnerTop(house)
	local top = UI.LookHeadTop(HeadLook(house))
	local _, inset = HeadInset(house)
	local strip = HeadStrip(house)
	return max(inset + top, strip and strip.headStripTop or 0)
end

-- How much taller a window's header has to be so its buttons fit under a thick frame. 0 if they fit already, on a look's
-- title bar (UI.HeadBand), and for HUD pieces, which use UI.HeadDrop. house: the housing. For a piece with a dress, it's
-- the difference to the dress's height.
function UI.HeadGrow(house)
	local dressed = house and Kin.DressBand(house)
	if dressed then return dressed.height - (house.zoneHead0 or house.zoneHead or 0) end
	if not (house and house.headGrows and house.headStripH0 and house.headSize) then return 0 end
	if UI.HeadBand(house) then return 0 end
	local top = UI.LookHeadTop(HeadLook(house))
	local _, inset = HeadInset(house)
	local face = (top or 0) + (inset or 0)
	if issecretvalue(face) then return 0 end
	return UI.HeadRoomGrow(house.headSize, house.headStripTop + house.headStripH0 - face)
end
-- How much a header has to grow so its buttons fit in `room`, with the smallest gap (size.clear, or 2) above and below. size:
-- an entry of UI.HEAD.
function UI.HeadRoomGrow(size, room)
	return max(0, math.ceil(size.control + 2 * (size.clear or 2) - room))
end
-- The same for a header on one of the game's windows. look: nil for the current one.
function UI.HeadGrowFor(size, look)
	local top = UI.LookHeadTop(look or Theme.Look())
	if type(top) ~= "number" or issecretvalue(top) then return 0 end
	return UI.HeadRoomGrow(size, size.line - top)
end

-- UI.HeadParts(h, parts): places a header's strip and accent line inside the frame's edge, on whole pixels. The edge's size
-- in units depends on the scale, so UI.HeadLay places them again when the scale or the header's height changes.
--   strip, line   the textures. Either can be nil
--   to, inset     the frame they're anchored to, and { left, top, right } to inset them
--   rim           the edge's thickness in texels
--   height        the strip's height. The line is rim + height below the top
--   under         true if the line is already anchored to the strip (UI.HeadLine)
function UI.HeadParts(h, parts)
	if not h then return end
	h.headParts = parts
	UI.HeadLay(h)
end
function UI.HeadLay(h)
	local parts = h and h.headParts
	if not parts then return end
	local per, rim = h.per, parts.rim
	local to, inset = parts.to, parts.inset or Kin.NONE
	local e = UI.Px((Kin.Fitted(h.look, h, rim, rim, rim, rim)), per, per and 1 or 0)   -- the edge's thickness
	local foot = UI.Px(parts.rim + parts.height, per)          -- from the top to the line
	local l, t, r = inset[1] + e, inset[2] + e, inset[3] + e
	local strip, line = parts.strip, parts.line
	if strip then
		strip:ClearAllPoints()
		strip:SetPoint("TOPLEFT", to, "TOPLEFT", l, -t)
		strip:SetPoint("TOPRIGHT", to, "TOPRIGHT", -r, -t)
		strip:SetHeight(max(1 / (per or 1), inset[2] + foot - t))
	end
	if line and not parts.under then
		line:ClearAllPoints()
		line:SetPoint("TOPLEFT", to, "TOPLEFT", l, -(inset[2] + foot))
		line:SetPoint("TOPRIGHT", to, "TOPRIGHT", -r, -(inset[2] + foot))
	end
end

-- Applies UI.HeadGrow after a look change: the strip and the line, the header with its buttons, and the body below it.
function UI.HeadFit(house)
	local f = house and house.owner
	if not (f and house.headStripH0) then return end
	local grow = UI.HeadGrow(house)
	local dressed = Kin.DressBand(house) or nil
	if house.headGrow == grow and house.headDressed == dressed then return end
	local redressed = house.headDressed ~= dressed
	house.headGrow, house.headDressed = grow, dressed
	local top, strip = house.headStripTop, house.headStripH0 + grow
	house.headStripH, house.headLine = strip, top + strip
	house.headY = dressed and dressed.mid or UI.HeadMiddle(top, strip, house.headLip)
	local parts = house.headParts
	if parts then
		parts.height = strip
		UI.HeadLay(house)
	end
	if house.zoneHead0 == nil then house.zoneHead0 = house.zoneHead or 0 end
	house.zoneHead = house.zoneHead0 + grow
	-- A kit plate's owner is one of the game's frames, which we don't write to. Its values are on the set instead.
	local set = house.plateSet
	if set then
		set.headStripH, set.headLine = strip, top + strip
		if set.headY0 == nil then set.headY0 = set.headY end
		-- A set's headY is counted from its frame, so it includes the inset.
		set.headY = dressed and ((parts and parts.inset and parts.inset[2] or 0) + house.headY) or set.headY0
	else
		f.shyHeadMid = house.headY
		if f.head and f.head.Place then f.head:Place() end
	end
	-- The header of a HUD piece (UI.PieceHead).
	local head = UI.PieceHeadOn and UI.PieceHeadOn(set or f)
	if head then head:Place() end
	if not set and f.shyBody then UI.PlaceBody(f) end
	-- The look's art along the header depends on its height.
	if redressed then UI.LookFit(house) end
end

-- How far to move a HUD piece's title and buttons down in a look with a thick frame, so they look centered: half of what the
-- frame takes up beyond the lip, 3 at most. house: nil for the current look. If the housing still has the previous look, the
-- current one counts, at its normal thickness. The final value is only known once the housing is drawn (UI.HeadAgain).
function UI.HeadDrop(house)
	local x = house and HeadLook(house)
	if type(x) == "table" and Kin.DressBand(x) then return 0 end
	local worn = Theme.Look()
	if not (type(x) == "table" and x.look == worn) then x = worn end
	local top = UI.LookHeadTop(x)
	if type(top) ~= "number" or issecretvalue(top) or top <= UI.HEAD.piece.lip then return 0 end
	return min(3, (top - UI.HEAD.piece.lip) / 2)
end

-- Runs after a housing is drawn. A header can be placed before its housing has the new look, with a different
-- UI.HeadDrop, so it's placed again here if that changed. h.onHead(drop) is for headers without a UI.PieceHead.
function UI.HeadAgain(h)
	local drop = UI.HeadDrop(h)
	local head = UI.PieceHeadOn and UI.PieceHeadOn(h.plateSet or h.owner)
	if head and head.dropAt ~= drop then head:Place() end
	if h.onHead then h.onHead(drop) end
end

-- UI.OnPiece(region, point, house, side, x): UI.OnHead for the header of a HUD piece. It also includes the look's frame, the
-- padding and UI.HeadDrop, so x is counted inward from where the header's content starts on that side (UI.PieceLeft,
-- UI.PieceRight). Negative is outward. UI.PiecePoint returns the anchor as a table for kit:Place, and Kin.PieceAt as five
-- values.
-- A header that is all of its box (UI.PieceFlat) has no accent line, and the look's frame takes as much at the bottom as at the
-- top. So its content is in the middle of the box, UI.FOLDED tall, without UI.HeadDrop. A look's title bar (UI.HeadBand) has its
-- content in the middle already.
function Kin.PieceAt(point, house, side, x)
	side = side or "LEFT"
	x = x or 0
	if side == "LEFT" then
		x = UI.PieceLeft(house) + x
	elseif side == "RIGHT" then
		x = -(UI.PieceRight(house) + x)
	end
	local p, to, rel, ax, y = Kin.HeadAt(point, house, side, x)
	if UI.PieceFlat and UI.PieceFlat(house) and not UI.HeadBand(house) then return p, to, rel, ax, y + UI.HEAD_MID - UI.FOLDED / 2 end
	return p, to, rel, ax, y - UI.HeadDrop(house)
end
function UI.PiecePoint(point, house, side, x)
	return { Kin.PieceAt(point, house, side, x) }
end
function UI.OnPiece(region, point, house, side, x)
	region:ClearAllPoints()
	region:SetPoint(Kin.PieceAt(point, house, side, x))
end
-- How far the title's middle is below the header's top, with UI.HeadDrop.
function UI.PieceMid(house)
	local _, _, _, _, y = Kin.PieceAt("LEFT", house, "CENTER")
	return -y
end
function UI.PieceLeft(house)
	return UI.HeadLeft(house, UI.HEAD.piece)
end
function UI.PieceRight(house)
	local band = UI.HeadBand(house)
	if band then return band.right end
	return UI.HeadInnerRight(house) + UI.HEAD.piece.pad - UI.Texels(LOOK.FILL_IN, UI.LookPer(HeadLook(house)))
end

-- UI.HeadMid as a y offset for a TOP anchor, so it's negative.
function UI.HeadStripMid(house, size, _)
	return -UI.HeadMid(house, size)
end

-- How much space a header has to keep free on the right for the ×. closeW: its width.
function UI.HeadCloseReserve(house, size, closeW)
	size = size or UI.HEAD.window
	closeW = closeW or size.control
	return UI.HeadCloseRight(house, size) + closeW + (size.gap or 8)
end

-- Places the × and other buttons in the header of a skinned game window (kit:Head).
--   UI.HeadRail.Pack(house, pack, kit)   kit: if given, it does the placing and can put everything back
--       pack.close       the game's close button
--       pack.moveClose   false leaves that where it is
--       pack.leading     the buttons to its left, nearest first: regions, or { region, y = offset, gap = }
--       pack.gap, pack.closeGap   the space between buttons, and between the × and the first one
--       pack.size        a key of UI.HEAD ("window")
UI.HeadRail = {}

-- Returns region, y offset, gap.
local function HeadRailEntry(entry)
	if type(entry) == "table" and (entry[1] or entry.region) then
		return entry[1] or entry.region, entry.y or 0, entry.gap
	end
	return entry, 0, nil
end

-- The total width of the `leading` buttons, with a gap before each.
function UI.HeadRail.LeadingReserve(leading, size, packGap)
	size = size or UI.HEAD.window
	local gap, w = packGap or size.apart or 2, 0
	for _, entry in ipairs(leading or {}) do
		local region, _, g = HeadRailEntry(entry)
		if region then
			local rw = region:GetWidth()
			if not rw or issecretvalue(rw) or rw <= 0 then rw = size.control end
			w = w + (g or gap) + rw
		end
	end
	return w
end

-- How far from the right edge the title has to end, to leave room for the × and the `leading` buttons.
function UI.HeadRail.TitleRight(house, pack, size)
	size = size or UI.HEAD.window
	return UI.HeadCloseRight(house, size) + size.control + UI.HeadRail.LeadingReserve(pack and pack.leading, size, pack and pack.gap) + (size.gap or 8)
end

-- Its width and height, or the fallbacks if they're 0 or secret.
function UI.HeadRail.RegionSize(region, fallbackW, fallbackH)
	local w, h = region:GetWidth(), region:GetHeight()
	if not w or issecretvalue(w) or w <= 0 then w = fallbackW end
	if not h or issecretvalue(h) or h <= 0 then h = fallbackH or fallbackW end
	return w, h
end

function UI.HeadRail.Pack(house, pack, kit)
	if not (house and house.headTo) then return end
	pack = pack or {}
	local size = UI.HEAD[pack.size or "window"] or UI.HEAD.window
	local to = house.headTo
	local gap = pack.gap or size.apart or 2
	local closeGap = pack.closeGap or gap
	local slot = size.control
	local mid = UI.HeadStripMid(house, size, slot)
	local moveClose = pack.moveClose ~= false
	local function put(region, point, w, h)
		if not region then return end
		if kit then
			kit:Place(region, w, h, point)
		else
			region:ClearAllPoints()
			region:SetPoint(unpack(point))
			if w then region:SetSize(w, h or w) end
		end
	end
	local function stand(region, right, rw, yOff)
		local _, bh = UI.HeadRail.RegionSize(region, rw, slot)
		local y = UI.HeadStripMid(house, size, bh) - (yOff or 0)
		put(region, { "CENTER", to, "TOPRIGHT", -(right + rw / 2), y })
	end
	local right = UI.HeadCloseRight(house, size)
	local close = pack.close
	if close and moveClose then
		put(close, { "CENTER", to, "TOPRIGHT", -(right + slot / 2), mid }, slot, slot)
		right = right + slot + closeGap
	end
	for _, entry in ipairs(pack.leading or {}) do
		local region, yOff, g = HeadRailEntry(entry)
		if region then
			local rw = UI.HeadRail.RegionSize(region, slot, slot)
			stand(region, right, rw, yOff)
			right = right + rw + (g or gap)
		end
	end
	if house.titleText and kit and house.titleLeft and pack.leading and #pack.leading > 0 then
		local right = UI.HeadRail.TitleRight(house, pack, size)
		kit:Place(house.titleText, nil, size.text + 2,
			{ "LEFT", to, "TOPLEFT", house.titleLeft, mid },
			{ "RIGHT", to, "TOPRIGHT", -right, mid })
	end
end

-- Shows or hides a panel's whole header art, for a piece docked under another one's header. It stays that way when the look
-- changes.
function UI.PanelHead(f, shown)
	f.shyHeadless = not shown or nil
	if f.shyStrip then f.shyStrip:SetShown(shown) end
	if f.shyHeadBack then f.shyHeadBack:SetShown(shown) end
	if f.shyGloss then
		local look = f.shyLook and f.shyLook.look or Theme.Look()
		f.shyGloss:SetShown(shown and (select(5, UI.LookStrip(look, 0, 0, 0, 1))) or false)
	end
	if f.shyLine then UI.LineWanted(f.shyLine, shown) end
	if f.shyLook and UI.LookChrome and (UI.ChromeOf(f) or f.shyLook.chromeApplied) then UI.LookChrome(f.shyLook) end
end

-- Two things decide whether a header's accent line is shown: its owner (is the header shown, is it open) and the look (the
-- native one has no such lines). Each sets a separate flag, so they can't undo each other. The line of a foldable header
-- (shyFold) ignores the look, because it shows that the piece is open.
--   UI.LineWanted(line, on)   for the owner
--   UI.LineAway(line, away)   for the look
function UI.LineWanted(line, on)
	line.shyWanted = on and true or false
	line:SetShown(line.shyWanted and not line.shyAway)
end
function UI.LineAway(line, away)
	line.shyAway = (away and not line.shyFold) or nil
	line:SetShown(line.shyWanted ~= false and not line.shyAway)
end

-- UI.HeadLine(owner, under): the accent line below a header, a texture on the owner. under: the region to put it below. Nil
-- if you place it yourself. UI.LookLine draws a look's version of it, and UI.LineMark lights up a part of it. always: show it
-- in looks without accent lines too, as under the open tab of a page.
local ramped = setmetatable({}, { __mode = "k" })
local LINE_RAMP = { white = { 1, 1, 1, 1 } }   -- also caches the gradient's two colors, which the game copies
-- Paints a line with the accent, from dark to light, or with the theme's gradient. A texture's color and alpha are the same
-- value in the game, so the alpha from UI.LineAlpha has to be in the colors, or a hidden line would show again. own: keep that
-- alpha even in a look without accent lines, where it would be 0.
local function Ramp(line, own)
	local a = (line.shyLineAlpha or 1) * UI.ChromeScale(line.shyChromeOwner or line:GetParent(), "headBorder")
	own = own or line.shyAlways
	if line.shyAccent then
		-- A sample with a separate accent, in one color. SetVertexColor clears an earlier gradient.
		line:SetVertexColor(1, 1, 1, a)
		Theme.Paint(line, line.shyAccent)
	else
		if not own and UI.LookSays("accentLines") == false then a = 0 end
		if Theme.Gradient() then
			Theme.Paint(line, Theme.Accent, a)
		else
			Theme.Paint(line, LINE_RAMP.white)
			local from, to = LINE_RAMP.from, LINE_RAMP.to
			if not from then
				from, to = CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0)
				LINE_RAMP.from, LINE_RAMP.to = from, to
			end
			from.r, from.g, from.b = B.Ramp(0)
			to.r, to.g, to.b = B.Ramp(1)
			from.a, to.a = a, a
			line:SetGradient("HORIZONTAL", from, to)
		end
	end
	-- Theme.Paint may have made new textures for the gradient. They copy the line's alpha when it's set.
	line:SetAlpha(a)
end
do
	local function Reramp(line)
		if ramped[line] then Ramp(line) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(ramped, Reramp) end)
end

function UI.HeadLine(owner, under, always)
	local line = owner:CreateTexture(nil, "BORDER", nil, 2)   -- over the edge (0) and the brackets (1)
	if under then
		line:SetPoint("TOPLEFT", under, "BOTTOMLEFT")
		line:SetPoint("TOPRIGHT", under, "BOTTOMRIGHT")
	end
	line:SetColorTexture(1, 1, 1, 1)
	UI.LineFit(line)
	line.shyAccent = owner.shyAccent
	line.shyChromeOwner = owner
	line.shyAlways = always
	ramped[line] = true
	Ramp(line)
	return line
end

-- Sets a header line's alpha so it lasts through theme changes. Don't use line:SetAlpha. Nil means 1.
function UI.LineAlpha(line, a)
	if a == 1 then a = nil end
	if line.shyLineAlpha ~= a then
		line.shyLineAlpha = a
		if ramped[line] then return Ramp(line, true) end
	end
	line:SetAlpha(a or 1)
end

-- UI.LineMark(owner, line, color) -> texture: a bright part of a header's line, for the open tab. color: a table or function,
-- Theme.light by default.
--   mark:Recolor(color)                    another color
--   mark:SetAway(on)                       hides it whatever the look. SetAlpha doesn't last, since the tint includes the alpha
--   mark:Span(from, to, inLeft, inRight)   from the left edge of `from` to the right edge of `to` (nil: of `from`)
--   mark:Seat(frame, down)                 its top is `down` below the top of `frame`, for a line in a look's art. It then shows
--                                          in looks without accent lines too. frame nil: on the header's line again
-- Marks are on a separate frame. They show even if the look hides the line, but not if the owner does.
local marks = setmetatable({}, { __mode = "k" })
local function DressMark(mark)
	local zone = UI.LOOK_ZONES[Theme.Look()]
	if zone and zone.trim then
		mark:SetTexture(zone.trim, "REPEAT", "CLAMP")
		mark:SetHorizTile(true)
	else
		mark:SetColorTexture(1, 1, 1, 1)
	end
	-- A look without accent lines has a mark only on a line in its art (Seat).
	local on = not mark.shyAway and (mark.shySeat ~= nil or UI.LookSays("accentLines") ~= false)
	Theme.Tint(mark, mark.shyColor, on and 1 or 0)
end
do
	local function Remark(mark)
		if marks[mark] then DressMark(mark) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(marks, Remark) end)
end

local function Span(mark, from, to, inLeft, inRight)
	mark:ClearAllPoints()
	mark:SetPoint("TOP", mark.shySeat or mark.shyLine, "TOP", 0, -(mark.shySeat and mark.shyDown or 0))
	mark:SetPoint("LEFT", from, "LEFT", inLeft or 0, 0)
	mark:SetPoint("RIGHT", to or from, "RIGHT", -(inRight or inLeft or 0), 0)
end

local function Seat(mark, frame, down)
	if mark.shySeat == frame and mark.shyDown == down then return end
	mark.shySeat, mark.shyDown = frame, down
	mark:SetPoint("TOP", frame or mark.shyLine, "TOP", 0, -(frame and down or 0))
	DressMark(mark)
end

-- color: nil for Theme.light.
local function Recolor(mark, color)
	mark.shyColor = color or Theme.light
	DressMark(mark)
end

local function SetAway(mark, away)
	away = away or nil
	if mark.shyAway == away then return end
	mark.shyAway = away
	DressMark(mark)
end

function UI.LineMark(owner, line, color)
	local holder = line.shyMarks
	if not holder then
		holder = CreateFrame("Frame", nil, owner)
		holder:SetAllPoints(owner)
		holder:EnableMouse(false)
		holder:SetFrameLevel((line:IsObjectType("Frame") and line or owner):GetFrameLevel() + 1)
		line.shyMarks = holder
		if owner.shyHousing then owner.shyHousing[#owner.shyHousing + 1] = holder end
		Follow(line)
		Over(line)
	end
	local mark = holder:CreateTexture(nil, "ARTWORK")
	mark.shyLine, mark.shyColor = line, color or Theme.light
	mark.Span, mark.Seat, mark.Recolor, mark.SetAway = Span, Seat, Recolor, SetAway
	UI.LineFit(mark)
	marks[mark] = true
	DressMark(mark)
	return mark
end

-- UI.RowLight(frame, out, host) -> light: the highlight of a list row, a tinted background with a bar on its left.
--   out         { left = , top = , right = , bottom = }: how far it reaches past the frame. out.bare: without the bar
--   host        the frame to draw it on, if the row is on top of text that belongs to its parent
--   light:Set(over, held)   over: under the mouse. held: it's the selected row
--   light:Press(on)         while its menu is open. UI.ContextMenu calls this (opts.row)
-- Start a row's content at UI.ROW_INSET, to leave room for the bar.
local ROW_LIGHT = { over = 0.18, held = 0.10, bar = 2, barOver = 0.7, barHeld = 1, pad = 5 }
UI.ROW_INSET = ROW_LIGHT.bar + ROW_LIGHT.pad
UI.rowLights = setmetatable({}, { __mode = "k" })   -- frame -> its light
function UI.RowLight(frame, out, host)
	out = out or {}
	local back = (host or frame):CreateTexture(nil, "BACKGROUND", nil, 2)
	back:SetColorTexture(1, 1, 1, 1)
	back:SetPoint("TOPLEFT", frame, "TOPLEFT", -(out.left or 0), out.top or 0)
	back:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", out.right or 0, -(out.bottom or 0))
	local bar = (host or frame):CreateTexture(nil, "BORDER", nil, 2)
	bar:SetColorTexture(1, 1, 1, 1)
	bar:SetWidth(ROW_LIGHT.bar)
	bar:SetPoint("TOPLEFT", back, "TOPLEFT")
	bar:SetPoint("BOTTOMLEFT", back, "BOTTOMLEFT")
	back:Hide()
	bar:Hide()
	local light = { back = back, bar = bar, bare = out.bare }
	-- On a host they don't hide along with the frame.
	if host and host ~= frame and not (Shy.IsScriptless and Shy.IsScriptless(frame)) then
		frame:HookScript("OnHide", function() light:Set(false, false) end)
	end
	function light:Set(over, held)
		self.over, self.held = over and true or false, held and true or false
		local on = self.over or self.held or self.pressed or false
		-- A theme change calls this for every row, and nearly all are off already.
		if not (on or self.lit) then return end
		self.lit = on
		back:SetShown(on)
		bar:SetShown(on and not self.bare)
		if not on then return end
		if self.pressed then
			UI.Tint(back, C.pressed, 1)
		else
			UI.Tint(back, Theme.Accent, self.over and ROW_LIGHT.over or ROW_LIGHT.held)
		end
		UI.Tint(bar, Theme.Accent, (self.held or self.pressed) and ROW_LIGHT.barHeld or ROW_LIGHT.barOver)
	end
	function light:Press(on)
		self.pressed = on and true or nil
		self:Set(self.over, self.held)
	end
	UI.rowLights[frame] = light
	return light
end

-- Moves a header line and its art onto the frame `over`, for a game window whose child frames would cover it.
function UI.LineOver(line, over)
	line.shyOver = over
	line:SetParent(over)
	if line.shyTrim then line.shyTrim:SetParent(over) end
	if line.shyFlare then
		for _, t in ipairs(line.shyFlare) do t:SetParent(over) end
	end
	if line.shyKinds then
		for _, regions in pairs(line.shyKinds) do
			for _, t in ipairs(regions) do if t.SetParent and not t.shyUnder then t:SetParent(over) end end
		end
	end
end

-- Returns a shadow below a header, for looks whose header looks raised. tall: its length. shade: its alpha at the top, fading
-- to 0. Return it with the regions of the look's `line`, so it shows and hides with the header. shyUnder keeps it below the
-- text.
function UI.HeadCast(strip, tall, shade)
	local t = strip:GetParent():CreateTexture(nil, "BACKGROUND", nil, 0)
	t.shyUnder = true
	t:SetPoint("TOPLEFT", strip, "BOTTOMLEFT")
	t:SetPoint("TOPRIGHT", strip, "BOTTOMRIGHT")
	t:SetHeight(tall)
	t:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(t, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, shade)
	return t
end

-- Counts theme changes, so a line's art is updated only once per change.
local lineTurn = 0
Shy:On("SHY_THEME", function() lineTurn = lineTurn + 1 end)

-- Draws a header line in a look. look: false for none. strip: the title strip above it, if there is one.
function UI.LookLine(owner, line, look, strip)
	UI.LineFit(line)
	local zone = look and UI.LOOK_ZONES[look]
	local trimmed = zone and zone.trim
	local kind = look and KINDS[look]
	local flaring = look and UI.LookSays("flare", look) == true
	UI.LineAlpha(line, (trimmed and 0) or (look and UI.LookSays("lineAlpha", look)) or 1)
	-- A look's art over the line. Its `line` function makes it once per line and returns the regions, and a function that
	-- updates them after a theme change.
	local lays = line.shyLays
	if kind and kind.line and line.shyKinds and line.shyKinds[look] then
		local lay = lays and lays[look]
		if lay and line.shyLaid ~= lineTurn then
			line.shyLaid = lineTurn
			lay()
		end
	elseif kind and kind.line then
		line.shyKinds = line.shyKinds or {}
		local regions, lay = kind.line(owner, line, strip)
		regions = regions or {}
		line.shyKinds[look] = regions
		if lay then
			line.shyLays = lays or {}
			line.shyLays[look] = lay
			line.shyLaid = lineTurn
		end
		if line.shyOver then
			for _, t in ipairs(regions) do if t.SetParent and not t.shyUnder then t:SetParent(line.shyOver) end end
		end
		for _, t in ipairs(regions) do
			Kin.Claim(t)   -- marks it as ours, so skinning a game frame doesn't hide it
			if owner.shyHousing then owner.shyHousing[#owner.shyHousing + 1] = t end
		end
	end
	line.shyKindOn = look or nil
	for _, t in ipairs(kind and line.shyKinds and line.shyKinds[look] or {}) do Kin.Again(t) end
	if line.shyKinds then Follow(line) end
	-- A look with a metal trim (UI.LOOK_ZONES) draws that instead. The line itself is at alpha 0 then.
	local trim = line.shyTrim
	if trimmed and not trim then
		trim = (line.shyOver or owner):CreateTexture(nil, "ARTWORK", nil, -1)
		trim:SetPoint("TOPLEFT", line, "TOPLEFT")
		trim:SetPoint("BOTTOMRIGHT", line, "BOTTOMRIGHT")
		Theme.Tint(trim, UI.LookAccent(owner), 1)
		Kin.Claim(trim)
		line.shyTrim = trim
		if owner.shyHousing then owner.shyHousing[#owner.shyHousing + 1] = trim end
	end
	if trim then
		if trimmed then
			trim:SetTexture(trimmed, "REPEAT", "CLAMP")
			trim:SetHorizTile(true)
		end
		line.shyTrimmed = trimmed and true or false
		Follow(line)
	end
	Over(line)
	local flare = line.shyFlare
	if flaring and not flare then
		flare = {}
		-- A glow above the line, in two halves that fade toward the ends.
		for i = 1, 2 do
			local t = UI.LookWear((line.shyOver or owner):CreateTexture(nil, "ARTWORK", nil, -1), UI.GLOSS)
			t:SetTexCoord(0, 1, 1, 0)   -- upside down, so it's brightest at the line
			t:SetPoint("BOTTOMLEFT", line, i == 1 and "TOPLEFT" or "TOP")
			t:SetPoint("BOTTOMRIGHT", line, i == 1 and "TOP" or "TOPRIGHT")
			if strip then t:SetPoint("TOP", strip, "TOP") else t:SetHeight(FLARE_H) end
			flares[t] = i == 1 and { 0, 1 } or { 1, 0 }
			t.shyAccent = owner.shyAccent
			Flare(t, flares[t])
			flare[i] = t
		end
		line.shyFlare = flare
	end
	if flare then
		line.shyFlared = flaring
		Follow(line)
		Over(line)
	end
	if UI.LineChrome and UI.ChromeOf(owner) then UI.LineChrome(line) end
end

-- Color functions for a housing's parts, by name. They read the current look, so they're made only once per housing.
function LOOK.Tones(h)
	local RV = LOOK.RIVETED
	-- Fades with the Background setting.
	local function Through() return min(1, Theme.Strength() * 1.6) end
	local function Well(key)
		return function()
			local w = h.lookZone and h.lookZone[key]
			if not w then return 0, 0, 0, 0 end
			local c = w.color
			return c[1], c[2], c[3], (h.solid and w.solid or w.alpha) * UI.LookThrough(h.look)
		end
	end
	return {
		well = Well("well"),
		foot = Well("footWell"),
		rim = function()
			local c = C.hudStrip
			return UI.LookStrip(h.look, c[1], c[2], c[3], h.solid and 1 or UI.LookAlpha(h.look, c[4]), h)
		end,
		brushed = function() return 1, 1, 1, UI.LookThrough(h.look) end,
		sheen = function() return 1, 1, 1, RV.sheen * (h.solid and RV.solid or 1) * Through() end,
		lit = function() return 1, 1, 1, RV.lit * Through() end,
	}
end
function Kin.Tones(h)
	local tones = h.lookTones
	if not tones then
		tones = LOOK.Tones(h)
		h.lookTones = tones
	end
	return tones
end

-- Makes the shared parts that a look shows on a housing. A well (a sunken area for the content) is only made if there's a
-- header, content or a footer for it. The rims are made later, by UI.LookFit.
function Kin.Need(h, zone)
	local Shows = UI.LookShows
	local deep = zone and zone.well and ((h.zoneHead or 0) > 0 or h.content ~= nil)
	local low = zone and zone.footWell and (h.zoneFoot or 0) > 0
	for _, name in ipairs(Kin.PART_ORDER) do
		local need
		if name == "shade" then
			need = h.shaded
		elseif name == "wellFill" or name == "well" then
			need = deep
		elseif name == "footFill" or name == "footWell" then
			need = low
		elseif name ~= "rims" then
			need = Shows(h, name)
		end
		if need and rawget(h, name) == nil then Kin.Make(h, name) end
	end
end

-- Sets the art and color of a well's part, or of the rims. Hides it if the look has no such well.
Kin.ZONED = { "well", "wellFill", "footWell", "footFill", "rims" }
Kin.WELL_OF = { well = "well", wellFill = "well", footWell = "footWell", footFill = "footWell" }
Kin.TONE_OF = { wellFill = "well", footFill = "foot" }
function Kin.DressWell(h, name, t)
	if name == "rims" then
		local rim = Kin.Tones(h).rim
		for _, region in ipairs(t) do Theme.Paint(region, rim) end
		return
	end
	local zone = h.lookZone
	local w = zone and zone[Kin.WELL_OF[name]]
	if not w then
		t:Hide()
	elseif Kin.TONE_OF[name] then
		Theme.Paint(t, Kin.Tones(h)[Kin.TONE_OF[name]])
	else
		UI.Mipped(t, w.art)
		t:SetTextureSliceMargins(w.slice, w.slice, w.slice, w.slice)
	end
end

-- UI.LookDress(h, look, p): applies a look to a housing. look: nil for the default one, or false for none, which hides all look
-- art, for a panel inside another one. p:
--   fill                 its background texture
--   fitTo, fitInset      what the fill covers. h.to and h.inset by default
--   forged               the regions that only the forged look shows (edge, brackets, caps, facets)
--   metal                the edge's color
--   gloss, line, strip   the parts of its header. Each can be nil
function UI.LookDress(h, look, p)
	if h.chromeApplied and Kin.ClearChrome then Kin.ClearChrome(h) end
	-- Lets the previous look undo what it changed on the window.
	local was = h.look and KINDS[h.look]
	if was and was.undress and h.look ~= (look or Theme.LOOK_DEFAULT) then
		local ok, err = pcall(was.undress, h)
		if not ok then geterrorhandler()(err) end
	end
	h.look = look or Theme.LOOK_DEFAULT
	if p and p.fill then h.fill = p.fill end
	h.bare = look == false or nil   -- UI.Meet skips it
	h.noCorners = nil               -- the look's fit sets it again if needed
	if look == false then
		h.shaded = false
		if h.shadeOn then
			h.shadeOn = false
			Kin.Refill(h)
		end
		for _, region in ipairs(UI.LookParts(h)) do region:Hide() end
		if p and p.line then UI.LookLine(h.owner, p.line, false, p.strip) end
		if UI.Meet then UI.Meet.Fitted(h) end
		return
	end
	h.stamp = Theme.LookStamp()   -- the look's options, to notice when one changes
	h.dressed = (h.dressed or 0) + 1   -- a counter, so a fit knows its values are from an earlier dress
	local began = debugprofilestop()
	if p and p.line then h.line = p.line end
	local Shows = UI.LookShows
	-- The shade darkens the world behind a see-through piece. A solid housing has none: it could be on top of its content, like
	-- the map's border.
	h.shaded = not h.solid and UI.LookShade(look) > 0
	local zone = UI.LOOK_ZONES[h.look]
	h.lookZone = zone
	h.dressing = true
	Kin.Need(h, zone)   -- before the look's regions, so they're drawn below them
	-- Create or show the look's regions and hide those of other looks. Looks with the same `kin` share regions.
	local kind = KINDS[h.look]
	local kept = kind and (kind.kin or h.look) or nil
	if kind then Kin.Kindled(h, kept, kind) end
	Kin.Unkindle(h, kept, kind and h.look or nil)
	-- The shared parts. Kin.Show returns the texture if it's shown.
	for _, region in ipairs(p.forged) do region:SetShown(UI.LookSays("forged", h.look) == true) end
	local t = Kin.Show(h, "shade", h.shaded)
	if t then t:SetAlpha(UI.LookShade(look)) end
	t = Kin.Show(h, "halo", Shows(h, "halo"))
	if t then Theme.Tint(t, UI.LookAccent(h), 1) end
	t = Kin.Show(h, "edge", Shows(h, "edge"))
	if t then Theme.Tint(t, p.metal) end
	t = Kin.Show(h, "pane", Shows(h, "pane"))
	if t then Theme.Tint(t, UI.LookSays("pane", h.look) or WHITE, 1) end
	Kin.Show(h, "frost", Shows(h, "frost"))
	Kin.Show(h, "glaze", Shows(h, "glaze"))
	t = Kin.Show(h, "sky", Shows(h, "sky"))
	if t then t:SetAlpha(1) end
	t = Kin.Show(h, "foot", Shows(h, "foot"))
	if t then t:SetAlpha(UI.LookSays("footAlpha", h.look) or 1) end
	if not Shows(h, "sheen") then Kin.Show(h, "sheen", false) end   -- UI.LookFit shows it if the housing is wide enough
	t = Kin.Show(h, "light", Shows(h, "light"))
	if t then Theme.Tint(t, UI.LookAccent(h), 1) end
	-- The riveted look's metal. Its texture and shine fade with the fill.
	local brushed = Kin.Show(h, "brushed", Shows(h, "brushed"))
	local plateSheen = Kin.Show(h, "plateSheen", Shows(h, "plateSheen"))
	local lit = Kin.Show(h, "brushedLit", Shows(h, "brushedLit"))
	Kin.Show(h, "metalEdge", Shows(h, "metalEdge"))
	for _, name in ipairs(Kin.ZONED) do
		local part = rawget(h, name)
		if part then Kin.DressWell(h, name, part) end
	end
	if brushed then Theme.Tint(brushed, Kin.Tones(h).brushed) end
	if plateSheen then Theme.Tint(plateSheen, Kin.Tones(h).sheen) end
	if lit then Theme.Tint(lit, Kin.Tones(h).lit) end
	h.dressing = false   -- not nil, since adding a key again can make Lua rebuild the whole table
	Kin.AgainWorn(h)   -- restores released textures, before their coordinates are set below
	if p.gloss then p.gloss:SetShown((select(5, UI.LookStrip(look, 0, 0, 0, 1)))) end
	if p.line then UI.LookLine(h.owner, p.line, look, p.strip) end
	-- The fill ends under the edge. `inset`: a number, or a function(housing) that returns one or { left, top, right, bottom }.
	local inset = UI.LookSays("inset", h.look) or LOOK.FILL_IN
	if type(inset) == "function" then inset = inset(h) end
	local lay = h.fillLay or {}
	h.fillLay = lay
	lay.fill, lay.to, lay.at, lay.inset = p.fill, p.fitTo or h.to, p.fitInset or h.inset, inset
	h.fillAt = nil
	Kin.LayFill(h)
	UI.HeadLay(h)
	-- unfilled: the look draws the whole background on this housing.
	p.fill:SetAlpha((kind and kind.unfilled and kind.unfilled(h)) and 0 or 1)
	-- In tooltips, a layer of the fill's color over the look's background makes the text easier to read.
	t = Kin.Show(h, "calm", h.tip == true and UI.LookCalm(h.look) < 1)
	if t then Theme.Rewear(t) end
	if kind and kind.dress then kind.dress(h, p) end
	UI.LookFit(h, true)
	Kin.LayShown(h)
	UI.HeadFit(h)
	UI.HeadAgain(h)
	if UI.LookChrome and (UI.ChromeOf(h.owner) or h.chromeApplied) then UI.LookChrome(h) end
	Kin.dressClock:Lap(debugprofilestop() - began)
end

-- The opacity settings of a single piece: its background, its border and the same for its header (UI.ChromeOf). They multiply
-- the alpha of the look's art, not of the content.
--   UI.LookChrome(h)               applies them to a housing. Called at the end of UI.LookDress
--   UI.LineChrome(line)            applies them to a header line and its art
--   UI.ScaleChrome(region, mult)   multiplies one region's alpha. 1 restores it
--   Kin.ClearChrome(h)             restores everything
do
	local baseAlpha = setmetatable({}, { __mode = "k" })   -- region -> its alpha without this. Only while it's scaled
	-- Which parts count as background and which as border.
	local BG_PARTS = { "shade", "halo", "frost", "glaze", "sky", "sheen", "foot", "brushed", "plateSheen", "brushedLit",
		"wellFill", "footFill", "calm" }
	local BORDER_PARTS = { "edge", "pane", "metalEdge", "light", "well", "footWell",
		"rimTop", "rimBottom", "rimLeft", "rimRight" }
	local NATIVE_BG = { "nativeBg", "nativeStreaks", "nativeTipBg", "nativeTipTop", "nativeRock", "nativeHud", "nativeHouseBg" }
	local NATIVE_TOP = { "nativeRockTop", "nativeHudTop" }
	local NATIVE_EDGE = { "nativeTL", "nativeTR", "nativeBL", "nativeBR", "nativeTop", "nativeBottom", "nativeLeft", "nativeRight" }

	local function Scale(region, mult)
		if not region then return end
		local base = baseAlpha[region]
		if mult >= 0.999 then
			if base ~= nil then
				baseAlpha[region] = nil
				region:SetAlpha(base)
			end
			if region.shyChromePaused then
				region.shyChromePaused = nil
				if region.shyBreath then region.shyBreath:Play() end
				if region.shyTwinkle then region.shyTwinkle:Play() end
				if region.shyDrift then region.shyDrift:Play() end
			end
			return
		end
		if base == nil then
			local cur = region:GetAlpha()
			if issecretvalue(cur) then return end
			base = cur or 1
			baseAlpha[region] = base
		end
		if mult <= 0.001 then
			if region.shyBreath or region.shyTwinkle or region.shyDrift then
				if region.shyBreath then region.shyBreath:Stop() end
				if region.shyTwinkle then region.shyTwinkle:Stop() end
				if region.shyDrift then region.shyDrift:Stop() end
				region.shyChromePaused = true
			end
		elseif region.shyChromePaused then
			region.shyChromePaused = nil
			if region.shyBreath then region.shyBreath:Play() end
			if region.shyTwinkle then region.shyTwinkle:Play() end
			if region.shyDrift then region.shyDrift:Play() end
		end
		region:SetAlpha(base * mult)
	end
	UI.ScaleChrome = Scale

	local function ClearRegion(region)
		if not region then return end
		if baseAlpha[region] ~= nil then
			region:SetAlpha(baseAlpha[region])
			baseAlpha[region] = nil
		end
		if region.shyChromePaused then
			region.shyChromePaused = nil
			if region.shyBreath then region.shyBreath:Play() end
			if region.shyTwinkle then region.shyTwinkle:Play() end
			if region.shyDrift then region.shyDrift:Play() end
		end
	end

	function Kin.ClearChrome(h)
		for _, key in ipairs(BG_PARTS) do ClearRegion(rawget(h, key)) end
		for _, key in ipairs(BORDER_PARTS) do ClearRegion(rawget(h, key)) end
		for _, t in ipairs(h.rivets or Kin.NONE_LIST) do ClearRegion(t) end
		for _, t in ipairs(h.forged or Kin.NONE_LIST) do ClearRegion(t) end
		ClearRegion(rawget(h, "over"))
		for _, parts in pairs(h.kinds or {}) do
			for _, t in ipairs(parts) do ClearRegion(t) end
		end
		for _, pool in pairs(h.pools or {}) do
			for _, t in ipairs(pool.list) do ClearRegion(t) end
		end
	end

	function UI.LineChrome(line)
		if not line then return end
		local owner = line.shyChromeOwner or line:GetParent()
		local ch = UI.ChromeOf(owner)
		local headBorder = ch and ch.headBorder or 1
		local headBg = ch and ch.headBg or 1
		if ramped[line] then Ramp(line, line.shyLineAlpha ~= nil) else Scale(line, headBorder) end
		Scale(line.shyTrim, headBorder)
		Scale(line.shyMarks, headBorder)
		if line.shyFlare then
			for _, t in ipairs(line.shyFlare) do Scale(t, headBorder) end
		end
		if line.shyKinds then
			for _, regions in pairs(line.shyKinds) do
				for _, t in ipairs(regions) do Scale(t, t.shyUnder and headBg or headBorder) end
			end
		end
	end

	local function ScaleNamed(h, name, mult)
		Scale(rawget(h, name), mult)
		local pool = h.pools and h.pools[name]
		if pool then
			for _, t in ipairs(pool.list) do Scale(t, mult) end
		end
	end

	function UI.LookChrome(h)
		if not h then return end
		local owner = h.owner
		local ch = UI.ChromeOf(owner)
		if not ch and not h.chromeApplied then return end
		local isHeader = ch and ch.role == "header"
		local bgM = ch and (isHeader and ch.headBg or ch.bodyBg) or 1
		local borderM = ch and (isHeader and ch.headBorder or ch.bodyBorder) or 1
		local headBgM = ch and ch.headBg or 1
		local headBorderM = ch and ch.headBorder or 1
		local headed = (h.zoneHead or 0) > 0 and not isHeader and not (owner and owner.shyHeadless)

		for _, key in ipairs(BG_PARTS) do Scale(rawget(h, key), bgM) end
		for _, key in ipairs(BORDER_PARTS) do Scale(rawget(h, key), borderM) end
		for _, t in ipairs(h.rivets or Kin.NONE_LIST) do Scale(t, borderM) end
		local hideTopBrackets = headed and headBgM <= 0.001 and headBorderM <= 0.001
		local b1 = h.brackets and h.brackets[1]
		local b2 = h.brackets and h.brackets[2]
		for _, t in ipairs(h.forged or Kin.NONE_LIST) do
			if hideTopBrackets and (t == b1 or t == b2) then
				Scale(t, 0)
			else
				Scale(t, borderM)
			end
		end
		Scale(rawget(h, "over"), borderM)

		local look = h.look
		local kin = KINDS[look] and KINDS[look].kin
		if look == "native" or kin == "native" then
			for _, key in ipairs(NATIVE_BG) do Scale(rawget(h, key), bgM) end
			local topM = headed and headBgM or bgM
			for _, key in ipairs(NATIVE_TOP) do Scale(rawget(h, key), topM) end
			Scale(rawget(h, "nativeHudBand"), headBgM)
			Scale(rawget(h, "nativeHouseBand"), headBgM)
			-- nativeRim: the frame is the edge of the background art.
			local edgeM = rawget(h, "nativeRim") and bgM or borderM
			for _, key in ipairs(NATIVE_EDGE) do Scale(rawget(h, key), edgeM) end
		elseif type(look) == "string" then
			local kind = KINDS[look]
			if kind then
				for _, name in ipairs(kind.face or Kin.NONE_LIST) do ScaleNamed(h, name, bgM) end
				for _, name in ipairs(kind.edge or Kin.NONE_LIST) do
					local m = borderM
					local low = name:lower()
					if (kind.behind and Kin.Listed(kind.behind, name) and (low:find("shad") or low:find("halo") or low:find("glow")))
						or low:find("depth") or low:find("wash") or low:find("drop") then
						m = bgM
					end
					ScaleNamed(h, name, m)
				end
			end
		end

		if h.line then UI.LineChrome(h.line) end

		-- With different values for header and body, the fill and border end at the header's line instead of going behind it.
		-- Place them again when that changes.
		local split = (headed and (headBgM < 0.999 or bgM < 0.999) and 1 or 0)
			+ (headed and headBgM <= 0.001 and 2 or 0)
			+ (headed and headBgM <= 0.001 and headBorderM <= 0.001 and 4 or 0)
		if h.chromeSplit ~= split and not (InCombatLockdown() and owner and owner.IsProtected and owner:IsProtected()) then
			h.chromeSplit = split
			h.fillAt = nil
			Kin.LayAll(h)
		end
		h.chromeApplied = (ch ~= nil) or nil
	end
end

P.Ramp = Ramp
