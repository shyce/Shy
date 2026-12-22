-- Shy.UI's housings in detail: a look's borders, corners and sides, its head (the title strip, its rail
-- and its line), the light of a row, and the bodies and feet a housing fits round.
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, B, C, max, min = Shy.UI, Shy.Theme, Shy.Brand, Shy.UI.colors, math.max, math.min
local BRACKETS, Color, FLARE_H, Flare, Follow, KINDS = P.BRACKETS, P.Color, P.FLARE_H, P.Flare, P.Follow, P.KINDS
local Kin, LOOK, Over, WHITE, flares = P.Kin, P.LOOK, P.Over, P.WHITE, P.flares

-- What stands in a header (a title, a count, a tab, a button): its `point` on the header's middle (where every
-- header's words stand: between its lip and its line), on `side` of it ("LEFT", "RIGHT" or "CENTER"), `x` along.
-- `house` is any header's owner: a UI.Panel with a title, or a kit plate's set with one (a docked piece places its
-- controls in the header of the housing it stands in this way, whichever that is).
--   UI.OnHead(count, "RIGHT", house, "RIGHT", -PAD)
-- UI.HeadPoint gives the same as an anchor, { point, to, relativePoint, x, y }: for a kit's Place (a region of the
-- game's, put back when the kit lets go).
-- (Kin.HeadAt: the same five as values, for a part stood at once: nothing made.)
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

-- A header's middle down from its top edge: half way between its lip (UI.HEAD's: a console piece's or a window's)
-- and its line, the line `rim + strip` under that edge.
function UI.HeadMiddle(rim, strip, lip)
	return (lip + rim + strip) / 2
end

-- The border of a look: how far in from a housing's edge the frame's inner face stands on each side, in units
-- { left, top, right, bottom }. Whatever stands in a housing nests inside it (a header's icon and title from the
-- left, its controls from the right, a piece's content all round), so nothing of ours sits on the frame in any
-- look, and a frame that grows (Heritage's Frame option) moves them in with it. Every look names it through its
-- `border` (a number for all four sides, a table of four, or a function(housing) for a frame sized by the piece); a
-- built-in look's is its fill's inset, the edge a hairline. Read it only through UI.LookBorder: the one measure both
-- header makers (UI.Head, kit:Head) nest by.

local function Sides(b)
	if type(b) == "table" then return b[1] or b.left or 0, b[2] or b.top or 0, b[3] or b.right or 0, b[4] or b.bottom or 0 end
	b = tonumber(b) or 0
	return b, b, b, b
end

-- A housing still owed the theme's dress (shut when it changed) puts it on before it is measured. Set with Redress.
-- P.Due(h): what a housing owes, done (made with the panels)

-- The look `x` is in: a look's key, a housing (UI.LookBuild's), or nil for a piece wearing no look (the forged
-- make's measure).
local function LookOf(x)
	local h = type(x) == "table" and x or nil
	if h and h.owed then P.Due(h) end
	local name = h and (type(h.look) == "string" and h.look or h.building) or x
	if type(name) == "table" then name = name.look end
	return name, h
end

-- A look whose frame is its edge's nine slice (its `crisp`) measures its border and its
-- inside in that art's texels. The art is drawn crisp (Kin.Lay), so each stands where the art's texel does: its texels
-- at the step drawn, a whole number of pixels. On a housing at the scale it stands at (fitted yet or not); asked of a
-- look by name, at the screen's, so a game window's header and ours agree (UI.Texels).
-- Pixels a unit where a housing stands: as last fitted, else read off its owner; nil for none.
function UI.LookPer(h)
	if type(h) ~= "table" then return nil end
	return h.per or (h.owner and h.owner.GetEffectiveScale and UI.Per(h.owner)) or nil
end
local function Fitted(name, h, l, t, r, b)
	if not UI.LookSays("crisp", name or Theme.LOOK_DEFAULT) then return l, t, r, b end
	local per, Texels = UI.LookPer(h), UI.Texels
	return Texels(l, per), Texels(t, per), Texels(r, per), Texels(b, per)
end
Kin.Fitted = Fitted

-- left, top, right, bottom of the border in that look (its `border`).
function UI.LookBorder(x)
	local name, h = LookOf(x)
	local m = name and UI.LookMeta(name)
	local b = m and (m.border or m.headOut) or LOOK.FILL_IN
	if type(b) == "function" then b = b(h) end
	return Fitted(name, h, Sides(b))
end

-- Where a fill, a plate or a background laid over a housing stands flush inside its frame: left, top, right, bottom,
-- in from its edge. A look's own `inside` where its frame's art reaches further in than its border; else its border.
-- Pass the housing: its mini make answers for itself. Nil: the look worn.
function UI.LookInside(x)
	x = x or Theme.Look()
	local name, h = LookOf(x)
	local n = name and UI.LookSays("inside", name)
	if type(n) == "function" then n = n(h) end
	if n ~= nil then return Fitted(name, h, Sides(n)) end
	return UI.LookBorder(x)
end

-- Where a look's frame art visibly ends, in from the edge: left, top, right, bottom. A look's own `reach` where its
-- border keeps a clear gap past its art; else UI.LookInside. Content with a margin of its own on both sides (the bags'
-- rail) stands by this, so its room reads the same either side.
function UI.LookReach(x)
	x = x or Theme.Look()
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local n = kind and kind.reach
	if type(n) == "function" then n = n(h) end
	if n ~= nil then return Fitted(name, h, Sides(n)) end
	return UI.LookInside(x)
end

-- Where what a piece holds stands flush inside its frame, on whole pixels: left, top, right, bottom in from its edge,
-- each the frame's (UI.LookBorder; `inside` true: where its art ends, UI.LookInside) rounded to the pixel where it
-- stands, and `gap` units more (a whole number of pixels, at least one: the same all round). `per`: pixels a unit
-- (the housing's own when it is one and none is given); without one, the measures as they are. `most`: no side
-- further in than that, so a thick frame's inner work lies under what's laid. What a bar, a fill or a plate's content
-- lays by, so it meets the frame's art on every side alike.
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

-- Where a bar, a fill or a run of cells laid over a housing reaches on each side: left, top, right, bottom in from its
-- edge, each a whole number of pixels. Flush with the inside of its frame (UI.LookInside), so it neither runs under
-- the frame nor leaves a strip of ground short of it. A look whose frame stands over what its housing holds (its
-- owner raises it: shyLineOver) may let a fill run on under it (its kind's `under`). `per`: pixels a unit (the
-- housing's own, else the screen's). Every row of cells in a drawer or a tray is laid by this.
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

-- Where content that sits flush in a housing (a map, a picture) stands in from its edge: left, top, right, bottom,
-- on whole pixels. Padded content (buttons, words) goes by the border instead (UI.LookBorder, UI.BodyFlush).
-- Inside where the frame's art ends (UI.LookInside) by the look's `holds`, and clear of a cut corner (UI.LookCut), so
-- neither lies over the other however thick the frame. A look that draws its art over what the piece holds (the
-- owner's shyLineOver: UI.LookOver) says where it meets the art instead (its `flush`): its edge hides under it.
-- `per`: pixels a unit (the housing's own, else the screen's).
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

-- The shadow a content placed in a housing sinks under at its edges (UI.LookHold's): depth, dark, tight depth, tight
-- dark, in units and alphas. Nil where the look sinks none.
function UI.LookSunk(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local sunk = kind and kind.sunk
	if type(sunk) == "function" then sunk = sunk(h) end
	if sunk == false then return nil end
	sunk = type(sunk) == "table" and sunk or LOOK.SUNK
	return sunk[1], sunk[2], sunk[3], sunk[4]
end

-- How far a look's frame cuts into its inside at a corner (45 degrees, that far along each side): its own `cut`, a
-- number or function(housing) giving one; none for a frame whose inside is square. What fills the frame's end (a
-- level's tab) is cut so, to cover none of the frame's corner (UI.LevelTabCut).
function UI.LookCut(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local cut = kind and kind.cut
	if type(cut) == "function" then cut = cut(h) end
	return type(cut) == "number" and cut or 0
end

-- How far in from a housing's edges its frame's face stands round a header (left, top, right): the look's own
-- `headIn` (a number for every side, or function(housing) giving one) where its frame keeps a clear gap for content that
-- a header's words and controls needn't (Grove's garland, its bark thinner than its band), else its border
-- (UI.LookBorder). Every header measure nests by this: HeadLeft, HeadMid, HeadInnerTop, HeadCloseRight, HeadGrow,
-- HeadDrop.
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

-- left, top, right, bottom: how much further in than the family's own margins a window lays its content in this look
-- (the top's under its head), so nothing it holds stands on the look's work round its edge (a look of its own file's
-- `content`: a number for all four sides, a table of four, or function(housing)); 0 for the core's looks. A window
-- never reads it: it lays its content on its body (UI.Body), which the core keeps there.
function UI.LookContentIn(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local c = kind and kind.content
	if type(c) == "function" then c = c(h) end
	return Sides(c or 0)
end

-- A window's body: the frame its content is laid on, the window's own rect less what its look keeps clear round the
-- edge (UI.LookContentIn), moved whenever the look or its options change. Everything a window holds below its head,
-- its foot included, stands on the body with the family's own margins, never on the window's edge, and the window is
-- that much bigger than its content, so no window measures a look. UI.Head gives every window with a header one.
--   local body = UI.Body(box)
--   list:SetPoint("TOPLEFT", body, "TOPLEFT", 8, -40)
-- Its size is the window's less the clearance (UI.BodySize). A window that flows (a grip with `flow`) is told its
-- body's size, and every size it is made, kept and held at is its body's (Grip.lua); one that sizes itself says how
-- big it is as though its look kept nothing clear (UI.BodyFit), and wears the clearance besides, now and whenever
-- it changes. "SHY_BODY" (window) fires as a body's clearance changes.
-- A window holding a protected frame (a secure button) is protected itself: in a fight its body is placed and its
-- size worn once the fight is over.
UI.BodyWaiting = setmetatable({}, { __mode = "k" })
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
		l, t, r, b = f.shyBodyIn()   -- (a window standing over its header says where its body stands: UI.WindowFold)
	else
		l, t, r, b = UI.LookContentIn(f.shyLook)
		t = t + (f.shyLook and f.shyLook.headGrow or 0)   -- (under a header grown for its look: UI.HeadFit)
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
		if f.shyLook then UI.LookFit(f.shyLook, true) end   -- (its look may lay its inset work now: g.cleared)
	end
	UI.PlaceBody(f)
	return body
end

-- left, top, right, bottom the body stands in from its window's edges now; 0 for a window without a body.
function UI.BodyIn(f)
	local body = f and f.shyBody
	if not body then return 0, 0, 0, 0 end
	local i = body.shyIn
	return i[1], i[2], i[3], i[4]
end

-- left, right, bottom: how far in from its body's edges a fill laid across a window stands, so it meets the inside of
-- the look's frame and covers none of its work (UI.LookInside, less what the body stands in already). A window's
-- strips (UI.PlaceFoot, UI.PlaceBand) and the talk's shell lay by it. 0 where the body clears it all.
function UI.BodyFlush(f)
	local h = f and f.shyLook
	local l, _, r, b = (h and UI.LookInside or UI.LookBorder)(h)
	local il, _, ir, ib = UI.BodyIn(f)
	return max(0, l - il), max(0, r - ir), max(0, b - ib)
end

-- The same to where the look's art visibly ends (UI.LookReach): for content that brings its own margin.
function UI.BodyReach(f)
	local h = f and f.shyLook
	local l, _, r, b = (h and UI.LookReach or UI.LookBorder)(h)
	local il, _, ir, ib = UI.BodyIn(f)
	return max(0, l - il), max(0, r - ir), max(0, b - ib)
end

-- The body's width and height: the window's less its look's clearance.
function UI.BodySize(f)
	local l, t, r, b = UI.BodyIn(f)
	return f:GetWidth() - l - r, f:GetHeight() - t - b
end

-- The width a window's band and foot stand across (UI.PlaceBand, UI.PlaceFoot): its body's less the look's frame each
-- side (UI.BodyFlush). What a window lays between them goes by it, so nothing runs under a thick frame.
function UI.BodyAcross(f)
	local l, r = UI.BodyFlush(f)
	return UI.BodySize(f) - l - r
end

-- A window that sizes itself to what it holds: `width` and `height` as though its look kept nothing clear round
-- its edge (its body's size plus the family's own margins). The window wears that and the look's clearance (a
-- piece of the HUD through Shy.HUD.Resize), and again whenever the clearance changes.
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

-- How far past a housing's edge its frame is drawn, in units (a look of its own file's `out`: a number, or
-- function(housing) for a frame that differs by piece: its mini); 0 for a look whose frame keeps inside the edge. What
-- stands against a housing from outside keeps this clear of it (the first cell under the head's plate: Shy.Top).
function UI.LookOut(x)
	local name, h = LookOf(x)
	local kind = name and KINDS[name]
	local out = kind and kind.out
	if type(out) == "function" then out = out(h) end
	return tonumber(out) or 0
end

-- A tail off a housing's foot (a chat bubble's) in the look it wears: the look's own foot edge running on down the
-- tail's flanks to its point (Media/Tail<name><layer>, measured in Shy.Tails), over the look's own face laid again
-- inside it. Returns the tail's name, its measures, its edge layers as the look colors its own edge ({ layer =,
-- color = (a table or function), alpha =, blend = }) and its inside as the look lays its face, bottom up ({ fill =
-- true }: the housing's fill; { color =, alpha =, file =, tile = units a repeat, blend = }), cut to
-- Media/Tail<name>Inside. Media/Tail<name>Notch is cut from the housing's own edge (UI.LookEdges). A look of its own
-- file says its own (UI.LookKind's `tail(h) -> name, layers, inside`); the core's are here.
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
-- The core's parts that draw a housing's edge (not its face, not what lies behind it).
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

-- The regions that draw a housing's edge in the look it wears now (the forged edge, the core's edge parts, its
-- rivets, a look kind's `edge` regions and pools but what lies behind the piece): what a tail is cut from. Into
-- `out` if given.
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

-- A housing's corner accents in the look it wears now: corner ("TL", "TR", "BL", "BR") -> its regions, by name on
-- the housing or themselves. A look kind's `corners`; the forged make's brackets. nil for a look with none.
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

-- What a housing's look lays along each side, apart from its rim: side ("T", "B", "L", "R") -> its regions, by name on
-- the housing. A look kind's `sides`. nil for a look whose frame is one piece.
function UI.LookSides(h)
	local kind = KINDS[h.look]
	return kind and kind.sides or nil
end

-- The frame a look's work round the edge stands on over what the housing holds, made the first time it is asked for:
-- over a window's content (`levels` over the window's own), or just over the frame a piece says is drawn over it (its
-- owner's shyLineOver: the minimap's map). nil on any other piece: what it holds stays whole, the work under it.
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
		-- (Over the lined frame's own line too, a level up on its child: flush content's edge hides under the art.)
		over:SetFrameStrata(lined:GetFrameStrata())
		over:SetFrameLevel(lined:GetFrameLevel() + 2)
	else
		over:SetFrameLevel(owner:GetFrameLevel() + (levels or 1))
	end
	-- (The looks that asked for it: UI.LookRaised.)
	if type(h.look) == "string" then
		h.raised = h.raised or {}
		h.raised[h.look] = true
	end
	return over
end

-- The frame a housing's look lays its art on over what the housing holds (UI.LookOver), while the look it wears does
-- that; nil for any other look. What must read through that art washes it from just over this frame (UI.Wash).
function UI.LookRaised(h)
	local name, x = LookOf(h)
	if type(x) ~= "table" or not x.over or not x.raised or not x.raised[name] then return nil end
	return x.over
end

-- A wash: one texture that multiplies all drawn under it where it stands (the game's MOD blend). A bar under a look's
-- raised art (snow, moss, a garland) wears its fill's color on a wash just over that art: all of it there takes the
-- color at once, whatever the look draws, at no cost a frame. A multiply ignores alpha, so it would tint the world
-- through a faded screen: every wash stands down while the HUD fades.
--   UI.Wash(parent, told) -> wash   a texture on a frame of its own; place and size it as you like. told(on): it came or
--                                   went (stood over art, put away, the HUD faded or back)
--   UI.WashOver(wash, over) -> on   stands it just over `over` (UI.LookRaised's frame), or puts it away (nil)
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

-- The border's right side alone, as the header makers of old asked it.
function UI.LookHeadIn(look)
	local _, _, right = UI.LookHeadSides(look)
	return right
end

-- How far a look's frame draws past the forged make's hairline on this housing (a look of its own file only).
function UI.LookFrameOut(look)
	local name = LookOf(look)
	if not (name and KINDS[name]) then return 0 end
	local l, t, r, b = UI.LookBorder(look)
	return max(l, t, r, b)
end

-- The look housing on a header: a kit plate's `.look`, a panel's shyLook, or the housing itself.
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

function UI.HeadLookOut(house)
	return UI.LookHeadIn(HeadLook(house))
end

-- A header's inner edges: the plate's inset plus the look's border on that side.
local function HeadInset(house)
	if not house then return 0, 0, 0, 0 end
	local inset = house.bounds and house.bounds.inset or house.inset or { 0, 0, 0, 0 }
	return inset[1] or 0, inset[2] or 0, inset[3] or 0, inset[4] or 0
end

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

-- How far in from a housing's top-right edge its header's inner margin stands: the inner edge plus the
-- strip's pad and its clear, so a control's border does not sit on the frame.
function UI.HeadEdgeRight(house)
	if not house then return 0 end
	return UI.HeadCloseRight(house)
end

-- Content inset on a HUD piece wearing a look: the forged band plus a thick frame's outreach (Royal, Heritage bold).
function UI.LookFillIn(look)
	return UI.LookArt.FILL_IN + UI.LookFrameOut(look)
end

-- How far in a bar's fill stands inside a plaque's frame in a look (the one worn when nil): its own `fillIn` (a frame
-- whose cut corners would show a square fill's past them), else under the edge's band.
function UI.LookFillInset(look)
	local kind = KINDS[LookOf(look) or Theme.Look()]
	return kind and kind.fillIn or LOOK.FILL_IN
end

-- A piece's dress: what a look says one kind of piece on screen wears inside its housing, as the game it follows
-- draws that piece. Its header's lettering and fold button, its rows, its bars. Each kind is told on its own, so one
-- can be worn without the rest. A piece asks for its dress and, with none, keeps its own make.
--   UI.PieceDress(look, part, def)   `look` dresses `part` ("tracker", "xp", "cast"...) so. def.look is set to it.
--     def.head   its header (UI.PieceHead lays it): { tall, x, right, title, words, fold }
--                  tall: the header's height, its words and controls on its middle
--                  x, right: where its words start, and what its own parts keep clear of at the right
--                  title: a global string's name, said in place of the piece's own title
--                  words: its lettering (UI.DressWords)        fold: its fold button (UI.DressKey), at its right
--   UI.Dressed(part) -> def, or nil in a look that says none
--   UI.DressArt(texture, dress, name, sized) -> width, height   one of its pictures by the name the game gives it,
--                  whole; sized: at the size it was drawn for
--   UI.DressCut(texture, dress, name, x0, x1) -> width, height   the same cut across, from x0 to x1 of its width
--   UI.DressThree(owner, layer, sublevel) -> three   a long picture whose ends keep their shape at any length:
--                  three:Wear(dress, name, capL, capR, from, to), three:Stand(to, x, y, tall, k),
--                  three:SetWidth(w), three:SetShown(on). three.squeeze = true: narrower than its two ends,
--                  they shrink together
--   UI.DressWords(fs, words)   a string lettered so: { font = a font object's name, color = { r, g, b } }. nil: the
--                  font it had before it was first dressed (its owner inks it again). own = true: that font's
--                  face at the string's own size
--     def.type   how the piece's strings are lettered, by role: { all = words, [role] = words }. A role's words
--                may say inks of their own over the piece's (`inks`, as def.inks)
--     def.inks   the inks its words and marks wear in place of the theme's, by the theme's name for each
--                (UI.colors' keys, and "accent"): { text = { r, g, b }, dim = ... }
--   UI.DressPiece(frame, part)        a frame that holds such a piece: everything under it wears the dress's inks
--   UI.DressLetter(fs, part, role)    a string of the piece: lettered as its role's words, or `all`
--   UI.DressSweep(frame, part)        every string under `frame` not yet told, as `all`
--   UI.DressKeep(fs)                  a string a sweep leaves alone: its owner letters it
--   UI.DressKey(owner, dress, key, state) -> art   a button's pictures on `owner`, made once: key = { w, h, light,
--                  [state] = { up, down } }. art.up, art.down, art.light: only `up` shows until its owner says
--                  (art:Press(on), art:Light(on)). key nil: put away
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
	function UI.DressArt(t, dress, name, sized)
		local own = Shy.Slot.GameWear(t, name, dress.look)
		local w, tall
		if own then
			w, tall = own.width, own.height
		else
			local info = C_Texture.GetAtlasInfo(name)
			if info then w, tall = info.width, info.height end
		end
		if sized and w then t:SetSize(w, tall) end
		return w, tall
	end
	-- One of its pictures cut across: from `x0` to `x1` of its width, in its units.
	function UI.DressCut(t, dress, name, x0, x1)
		local info = Shy.Slot.GameWear(t, name, dress.look) or C_Texture.GetAtlasInfo(name)
		if not info then return nil end
		local u0, u1, w = info.leftTexCoord, info.rightTexCoord, info.width
		t:SetTexCoord(u0 + (u1 - u0) * x0 / w, u0 + (u1 - u0) * x1 / w, info.topTexCoord, info.bottomTexCoord)
		return w, info.height
	end
	-- A long picture in three: its ends as they are drawn, the run between them stretched.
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
	-- Its art: `capL` and `capR` units of its ends kept, the run cut from `from` to `to` of it (nil: all between).
	function Three:Wear(dress, name, capL, capR, from, to)
		local w = UI.DressCut(self.left, dress, name, 0, capL)
		if not w then return end
		UI.DressCut(self.run, dress, name, from or capL, to or (w - capR))
		UI.DressCut(self.right, dress, name, w - capR, w)
		if self.capL == capL and self.capR == capR then return end
		-- (Its ends sized again if it was stood before it had its art: a width of 0 draws the whole sheet's.)
		self.capL, self.capR = capL, capR
		self.w, self.tight = nil, nil
		self.left:SetWidth(capL * self.k)
		self.right:SetWidth(capR * self.k)
	end
	-- Stood on `to`: its left `x` in from to's left, its top `y` under to's top, `tall` high, its ends `k` times
	-- their size.
	function Three:Stand(to, x, y, tall, k)
		self.k, self.w, self.tight = k, nil, nil
		self.left:ClearAllPoints()
		self.left:SetPoint("TOPLEFT", to, "TOPLEFT", x, -y)
		self.left:SetSize(self.capL * k, tall)
		self.right:SetWidth(self.capR * k)
	end
	-- As wide as `w` in all. Narrower than its two ends: they shrink together where it says `squeeze`, as the game
	-- draws a bar's fill; else nothing of it shows, and this answers false.
	local SLIVER = 0.01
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
	-- (What a string had before its first dress: a title's size and flags, or its font as it was set.)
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
			-- (The font's face at the size the string was made in.)
			local file = object:GetFont()
			local size = was.title and was.title.size or was.size
			-- (Set again when something else has lettered the string since: the theme, for another font.)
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
	-- A piece's strings and inks by its dress: each lettered again as another look is worn.
	local lettered = setmetatable({}, { __mode = "k" })   -- string -> { part, role }
	local pieces = setmetatable({}, { __mode = "k" })     -- frame -> its part
	local maps = setmetatable({}, { __mode = "k" })       -- dress -> its inks as the theme takes them
	-- (The color tables the theme knows by the names a dress uses: UI.colors', and "accent".)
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
	-- (A role's own inks over the piece's: one map a role, kept.)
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
	-- (A string someone else letters, a header's title: a sweep passes it by.)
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
	Shy:On("SHY_THEME", function()
		for frame, part in pairs(pieces) do Theme.Inks(frame, Inks(UI.Dressed(part))) end
		for fs, l in pairs(lettered) do
			if l then Letter(fs, l) end
		end
	end)
	-- (Another font: the theme may have set its own on a string of ours again.)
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
	-- A dressed header as a head's band (UI.HeadBand): one table a dress, kept.
	-- (Only on a housing whose header can be made that tall: a panel's.)
	-- (Two a header: with its fold button's room at the right where the button shows, and without.)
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
-- The housing a header's owner wears: a panel's, a kit plate's, or the housing itself.
function Kin.HeadHouse(house)
	return house.shyLook or (type(house.look) == "table" and house.look) or house
end

-- The bar a look lays a window's head on, its own title bar (the native look's), or nil: the head is its size's.
-- A piece whose dress says its header (UI.PieceDress) stands on that one.
--   .height  the bar's height (the head's, laid on it)    .mid      its middle, down from the top
--   .left    where its words start (past a portrait)      .right    what its controls keep clear of at the right
--   .after   where what follows the words starts (tabs)  .control  a button's height on it
--   .text    the size of words standing on it (tabs)       .font     its title's font object, for words after it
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

-- The words a window's name stands in now: the look's own on a bar of its own (its kind's `titleText`: the native
-- look's middle), else its head's title.
function UI.TitleWords(box)
	local h = box and box.shyLook
	if h and h.owed then P.Due(h) end
	local kind = h and type(h.look) == "string" and KINDS[h.look]
	local own = kind and kind.titleText and kind.titleText(h)
	if own then return own end
	return box and box.head and box.head.title or nil
end

-- Where a header × sits: in from the look's inner face by as much room as the strip leaves over it, so the corner
-- it stands in is square in every size and look; never nearer than the row's pad and the clear, so the control's
-- border does not sit on the frame. (On a look's own bar: where the controls start, less one control and its apart,
-- so what is counted from the × lands clear of it.)
function UI.HeadCloseRight(house, size)
	size = size or UI.HEAD.window
	local band = UI.HeadBand(house)
	if band then return band.right - size.control - (size.apart or 2) end
	local over = UI.HeadMid(house, size) - size.control / 2 - UI.HeadInnerTop(house)
	return UI.HeadInnerRight(house) + max(over, (size.rowPad or 1) + (size.clear or 0))
end

-- Where a header's words begin from the left (its icon first, when it has one): the strip's pad, counted from the
-- look's inner face as the forged make's pad is from its hairline, so a thick frame moves the title in with it.
function UI.HeadLeft(house, size)
	size = size or UI.HEAD.window
	local band = UI.HeadBand(house)
	if band then return band.left end
	-- (The pad is from the outside: the forged hairline, as drawn there, is taken back off.)
	return UI.HeadInnerLeft(house) + size.pad - UI.Texels(LOOK.FILL_IN, UI.LookPer(HeadLook(house)))
end

-- The title strip's numbers on a header's owner (a kit plate, a panel, or a panel's shyLook).
local function HeadStrip(house)
	if not house then return nil end
	if house.headStripTop then return house end
	if house.shyLook and house.shyLook.headStripTop then return house.shyLook end
	return house
end

-- The strip's middle down from the piece's top: the stored head mid (lip to line). A look
-- does not move it; titles, OnHead and the × all stand here.
-- (The words keep clear of a look whose frame is thicker over the strip than its lip: its room starts at the frame's
-- inner face then, so a title never sits on the metal.)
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
	local lip = 2 * mid - line   -- (mid is half way from the lip to the line)
	if face > lip then mid = (face + line) / 2 end
	return mid
end

-- How far down from the piece's top the strip's room begins: its own top, or a thick frame's inner face over it.
function UI.HeadInnerTop(house)
	local top = UI.LookHeadTop(HeadLook(house))
	local _, inset = HeadInset(house)
	local strip = HeadStrip(house)
	return max(inset + top, strip and strip.headStripTop or 0)
end

-- How much taller a window's header stands in a look whose frame is thick over its strip: just enough that its
-- controls keep their least gap (its size's `clear`, else 2) to the frame's face over them and to the line under
-- them. 0 where they fit (they stand evenly between the two: UI.HeadMid), on a look's own title bar (UI.HeadBand),
-- and on any header that isn't a window's (a console piece keeps UI.HeadDrop's).
function UI.HeadGrow(house)
	-- (A piece whose dress says how tall its header is: its strip and line end there.)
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
-- How much a header of `size` grows to hold its controls in `room` (its frame's face to its line), their least gap
-- (its `clear`, else 2) over and under them: the one rule for every header, ours (UI.HeadGrow) and a game window's
-- (kit:Head, as ShySkin frames one: UI.HeadGrowFor).
function UI.HeadRoomGrow(size, room)
	return max(0, math.ceil(size.control + 2 * (size.clear or 2) - room))
end
-- A header of `size` made on a frame of the game's in `look` (the theme's when nil): how much it grows there.
function UI.HeadGrowFor(size, look)
	local top = UI.LookHeadTop(look or Theme.Look())
	if type(top) ~= "number" or issecretvalue(top) then return 0 end
	return UI.HeadRoomGrow(size, size.line - top)
end

-- A header's strip and line inside its frame's edge, on whole pixels. The edge is drawn crisp (Kin.Lay), so its inner
-- face moves with the scale: the strip starts there (`rim` texels of the edge's art in from `to`'s top and sides) and
-- runs down to the line, `rim` + `height` units under the top; the line runs between the edge's faces. Either may be
-- missing (a piece with no title has a line alone, under the edge). Laid again whenever its housing finds a new scale
-- (UI.LookFit) and when the head grows (UI.HeadFit): every header of ours, a panel's or a kit plate's, sits so.
--   UI.HeadParts(h, { strip, line, to, inset = { l, t, r }, rim, height, under })   `under`: the line hangs from the
--                                                    strip's foot itself (a kit plate's: UI.HeadLine's `under`)
--   UI.HeadLay(h)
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
	-- The edge's inner face, in from `to`'s top and sides: its texels as a crisp look draws them (as its border is
	-- measured: Kin.Fitted), else as written; on a whole pixel.
	local e = UI.Px((Kin.Fitted(h.look, h, rim, rim, rim, rim)), per, per and 1 or 0)
	local foot = UI.Px(parts.rim + parts.height, per)          -- the line's top, down from `to`'s top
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

-- A window's header stood as tall as its look asks (UI.HeadGrow): its strip and line, the head's own height and what
-- it holds, and its body under it (so a window's content moves down with it). The head's own ground is the strip's
-- rect (UI.Panel's shyHeadBack), so it grows with it.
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
	-- (A kit plate's numbers are its set's: its owner is a frame of the game's, never written on.)
	local set = house.plateSet
	if set then
		set.headStripH, set.headLine = strip, top + strip
		if set.headY0 == nil then set.headY0 = set.headY end
		-- (Its middle counts from what it is fitted to: its own top stands its inset under that.)
		set.headY = dressed and ((parts and parts.inset and parts.inset[2] or 0) + house.headY) or set.headY0
	else
		f.shyHeadMid = house.headY
		if f.head and f.head.Place then f.head:Place() end
	end
	-- (A piece's header standing on it, on its new middle.)
	local head = UI.PieceHeadOn and UI.PieceHeadOn(set or f)
	if head then head:Place() end
	if not set and f.shyBody then UI.PlaceBody(f) end
	-- (A dress come or gone: what the look lays along the head is fitted to its new height.)
	if redressed then UI.LookFit(house) end
end

-- How far a console piece's words and controls stand under its strip's own middle (UI.HEAD_MID) in the look it wears.
-- A frame thicker than the lip eats room over the words, so they move down half that. They then sit as far from the
-- frame as from the line. 0 on a thin edge, 3 at most. `house`: the piece's housing, or nil for the look worn.
-- A housing not yet dressed in the look worn (its words placed before it is painted again) goes by that look.
function UI.HeadDrop(house)
	local x = house and HeadLook(house)
	if type(x) == "table" and Kin.DressBand(x) then return 0 end
	local worn = Theme.Look()
	if not (type(x) == "table" and x.look == worn) then x = worn end
	local top = UI.LookHeadTop(x)
	if type(top) ~= "number" or issecretvalue(top) or top <= UI.HEAD.piece.lip then return 0 end
	return min(3, (top - UI.HEAD.piece.lip) / 2)
end

-- A console piece's header, laid one way for every piece (UI.PieceHead uses these; nothing else measures a piece's
-- header). Words and controls stand on the strip's middle, down by UI.HeadDrop in a thick frame. They start at
-- UI.PieceLeft and end at UI.PieceRight, nested in the look's frame the same on both sides. `house`: a UI.Panel with
-- a title, or a kit plate with one. `x` is in from `side`'s edge (- is outward: a button's room round its glyph).
--   UI.PiecePoint(point, house, side, x) -> { point, to, relativePoint, x, y }   an anchor, for a kit's Place
--   UI.OnPiece(region, point, house, side, x)   a part stood so (a piece's tools standing in another's header too)
-- (Kin.PieceAt: the same five as values, for a part stood at once: nothing made.)
function Kin.PieceAt(point, house, side, x)
	side = side or "LEFT"
	x = x or 0
	if side == "LEFT" then
		x = UI.PieceLeft(house) + x
	elseif side == "RIGHT" then
		x = -(UI.PieceRight(house) + x)
	end
	local p, to, rel, ax, y = Kin.HeadAt(point, house, side, x)
	return p, to, rel, ax, y - UI.HeadDrop(house)
end
function UI.PiecePoint(point, house, side, x)
	return { Kin.PieceAt(point, house, side, x) }
end
function UI.OnPiece(region, point, house, side, x)
	region:ClearAllPoints()
	region:SetPoint(Kin.PieceAt(point, house, side, x))
end
-- The strip's middle down from the header's top edge, the drop counted.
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

-- SetPoint y on TOP* anchors for a title strip (same sign as Kit:Head's mid = -headY).
function UI.HeadStripMid(house, size, _)
	return -UI.HeadMid(house, size)
end

-- Where a header's title and other controls must end before the × and the room it keeps.
function UI.HeadCloseReserve(house, size, closeW)
	size = size or UI.HEAD.window
	closeW = closeW or size.control
	return UI.HeadCloseRight(house, size) + closeW + (size.gap or 8)
end

-- Packed controls on a skinned game window's title strip (a Kit:Head plate set).
UI.HeadRail = {}

local function HeadRailEntry(entry)
	if type(entry) == "table" and (entry[1] or entry.region) then
		return entry[1] or entry.region, entry.y or 0, entry.gap
	end
	return entry, 0, nil
end

-- Width of `leading` on the title strip (`apart` before each control, then the control).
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

-- How far in from `to`'s top-right the title's RIGHT anchor sits (Kit:Head's `right` term).
-- The ×'s reserve (look-aware: Heritage Frame) plus any leading packed beside it, then the title's gap.
function UI.HeadRail.TitleRight(house, pack, size)
	size = size or UI.HEAD.window
	return UI.HeadCloseRight(house, size) + size.control + UI.HeadRail.LeadingReserve(pack and pack.leading, size, pack and pack.gap) + (size.gap or 8)
end

-- pack.close: the game's CloseButton; pack.leading: right-to-left beside it (leading[1] next to the ×).
-- pack.moveClose: false keeps Blizzard's × anchor (only leading are placed); default true on Kit:Head sets.
-- kit: Shy.Skin kit, so anchors restore on Refresh (optional).
-- Same inset as UI.HeadCloseRight: one strip pad inside the look's inner edge.
function UI.HeadRail.CloseSlotRight(house, size)
	return UI.HeadCloseRight(house, size)
end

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
	elseif not close then
		right = UI.HeadCloseRight(house, size)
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

-- A panel's header shown, or put away whole (a piece docked in a housing whose header it borrows): its strip, its
-- gloss and its line, and with the line what lies over it (the trim, the seam, the flare, its marks). Dressing the
-- panel in a look again keeps it so.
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

-- Whether a header's line shows has two halves. Its owner says whether it wants one (a head shown, a fold open). Its
-- look says whether it wears one (the game's own look wears none). Each sets only its half, so neither undoes the
-- other. (They once took turns: a drawer's slide showed the line each step, the look's fit hid it the next frame.)
-- A fold's line is the fold's alone in every look: it shows the piece is open (UI.PieceHead marks it).
--   UI.LineWanted(line, on)   the owner's half
--   UI.LineAway(line, away)   the look's half
function UI.LineWanted(line, on)
	line.shyWanted = on and true or false
	line:SetShown(line.shyWanted and not line.shyAway)
end
function UI.LineAway(line, away)
	line.shyAway = (away and not line.shyFold) or nil
	line:SetShown(line.shyWanted ~= false and not line.shyAway)
end

-- A header's accent line, the one make every header wears (UI.Panel's, a kit plate's, kit:Line's, UI.Header's, a
-- page's tabs'): a texture of its owner's (regions only, so it is safe on a frame of the game's), the accent's ramp
-- along it, UI.LINE fitted to the pixel. `under`: laid along that region's foot; nil, placed by the caller. Its look
-- is UI.LookLine's (the riveted trim, a look kind's own), its lit stretches UI.LineMark's.
--   local line = UI.HeadLine(owner, strip)
local ramped = setmetatable({}, { __mode = "k" })
-- One color: the accent from its deep shade to its light. A ramp worn: the ramp itself (Theme's "The gradient"),
-- the line being painted in the accent.
-- Laid at the alpha the line is held at (UI.LineAlpha), and the colors carry it: a texture's tint and its alpha are
-- one value, so a line its look put away would come back whole as the ramp is laid again. `own`: that alpha even in
-- the game's own look, which wears no accent lines (put away there, given back after; a window's own head line the
-- native look puts away itself, by the look the window wears).
-- (Its two colors made once and filled in place: the game copies them as the gradient is set.)
local LINE_RAMP = { white = { 1, 1, 1, 1 } }
local function Ramp(line, own)
	local a = (line.shyLineAlpha or 1) * UI.ChromeScale(line.shyChromeOwner or line:GetParent(), "headBorder")
	if line.shyAccent then
		-- A sample's own accent, one color. (A ramp laid before stays in the corners' colors under a paint: gone first.)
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
	-- (Set after the paint too: a ramp is drawn in slices that copy the line's alpha as it is set, and the paint may
	-- have just made them.)
	line:SetAlpha(a)
end
do
	local function Reramp(line)
		if ramped[line] then Ramp(line) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(ramped, Reramp) end)
end

function UI.HeadLine(owner, under)
	local line = owner:CreateTexture(nil, "BORDER", nil, 2)   -- over the edge (0) and the brackets (1)
	if under then
		line:SetPoint("TOPLEFT", under, "BOTTOMLEFT")
		line:SetPoint("TOPRIGHT", under, "BOTTOMRIGHT")
	end
	line:SetColorTexture(1, 1, 1, 1)
	UI.LineFit(line)
	line.shyAccent = owner.shyAccent
	line.shyChromeOwner = owner
	ramped[line] = true
	Ramp(line)
	return line
end

-- The alpha a header's line is held at, kept as the theme changes: its look's (UI.LookLine), or its owner's for a
-- line it keeps put away with its marks still lit. 1 or nil: whole.
function UI.LineAlpha(line, a)
	if a == 1 then a = nil end
	if line.shyLineAlpha ~= a then
		line.shyLineAlpha = a
		if ramped[line] then return Ramp(line, true) end
	end
	line:SetAlpha(a or 1)
end

-- A lit stretch of a header's line: an open tab's. As tall as the line, fitted to the
-- pixel the same way, and dressed by the look as the line is (a trimmed look's: a length of the same trim, lit; the
-- others': a plain bar of light). Marks stand over the line on a frame of their own, so a look that puts the line
-- itself away (Riveted, a look kind's) keeps them, and they go when the line is hidden.
--   local mark = UI.LineMark(owner, line, color)   -- color: Theme.light unless told (a table or a function)
--   mark:Span(from, to, inLeft, inRight)           -- from `from`'s left edge to `to`'s right (`from`'s unless told)
-- The mark is a texture: Show, Hide, SetShown, SetAlpha as any.
local marks = setmetatable({}, { __mode = "k" })
local function DressMark(mark)
	local zone = UI.LOOK_ZONES[Theme.Look()]
	if zone and zone.trim then
		mark:SetTexture(zone.trim, "REPEAT", "CLAMP")
		mark:SetHorizTile(true)
	else
		mark:SetColorTexture(1, 1, 1, 1)
	end
	-- (None in the game's own look: an open tab says so by its words alone.)
	Theme.Tint(mark, mark.shyColor, UI.LookSays("accentLines") == false and 0 or 1)
end
do
	local function Remark(mark)
		if marks[mark] then DressMark(mark) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(marks, Remark) end)
end

local function Span(mark, from, to, inLeft, inRight)
	mark:ClearAllPoints()
	mark:SetPoint("TOP", mark.shyLine, "TOP")
	mark:SetPoint("LEFT", from, "LEFT", inLeft or 0, 0)
	mark:SetPoint("RIGHT", to or from, "RIGHT", -(inRight or inLeft or 0), 0)
end

function UI.LineMark(owner, line, color)
	local holder = line.shyMarks
	if not holder then
		holder = CreateFrame("Frame", nil, owner)
		holder:SetAllPoints(owner)
		holder:EnableMouse(false)
		-- Over the line: above a line that is a frame of its own, else above its owner's regions.
		holder:SetFrameLevel((line:IsObjectType("Frame") and line or owner):GetFrameLevel() + 1)
		line.shyMarks = holder
		if owner.shyHousing then owner.shyHousing[#owner.shyHousing + 1] = holder end
		Follow(line)
		Over(line)
	end
	local mark = holder:CreateTexture(nil, "ARTWORK")
	mark.shyLine, mark.shyColor, mark.Span = line, color or Theme.light, Span
	UI.LineFit(mark)
	marks[mark] = true
	DressMark(mark)
	return mark
end

-- A row or line that opens something, lit the one way the family lights one: under the mouse a pane of the accent
-- with a bar of it down its left; while it is the one being looked at (held: its page open, its ground lit on the
-- map) the bar stays at full strength over a fainter pane, so what you clicked reads as the one shown.
--   light = UI.RowLight(frame [, out [, host]])   out = { left, top, right, bottom }: how far past the frame it
--                                                 reaches. host: the frame whose regions it is (a frame laid over
--                                                 words that are its parent's: the light under them, not over).
--                                                 out.bare: the pane alone, no bar (a fold's head: its spine is its bar)
--   light:Set(over, held)
--   light:Press(on)   held down by its open menu (UI.ContextMenu's opts.row): the pressed fill, the bar at full
--                     strength. The menu sets and clears it; the row's own Set calls keep it.
--   UI.ROW_INSET   where a lit row's content starts, lit or not: past the bar with a little room after it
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
	-- (On a host, the frame's hiding does not hide them: they go with it.)
	if host and host ~= frame and not (Shy.IsScriptless and Shy.IsScriptless(frame)) then
		frame:HookScript("OnHide", function() light:Set(false, false) end)
	end
	function light:Set(over, held)
		self.over, self.held = over and true or false, held and true or false
		local on = self.over or self.held or self.pressed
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

-- A header's line stood over the frames of the window it is on (a game window's own, which stand over anything drawn on
-- the window itself): the line, and all a look lays on it (a metal trim, its flare, a look's own pieces), on `over`.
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

-- The shadow a head casts on the piece under it, for a look whose head stands proud of its piece (a ribbon, a band of
-- leaves): `tall` units down from the strip's foot, `shade` dark under the head and gone by its end. It lies under the
-- head's words (shyUnder); a look's `line` names it among its regions, so it shows with the head.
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

-- Theme changes so far: a line's look art is laid again at most once a change (UI.LookLine).
local lineTurn = 0
Shy:On("SHY_THEME", function() lineTurn = lineTurn + 1 end)

function UI.LookLine(owner, line, look, strip)
	UI.LineFit(line)
	local zone = look and UI.LOOK_ZONES[look]
	local trimmed = zone and zone.trim
	local kind = look and KINDS[look]
	local flaring = look and UI.LookSays("flare", look) == true
	UI.LineAlpha(line, (trimmed and 0) or (look and UI.LookSays("lineAlpha", look)) or 1)
	-- A look kind's own regions over the line (UI.LookKind's `line`): made once a line, shown with it while worn.
	-- Its second return lays them in the look's options as they are now. Whoever wears the line (a housing, or
	-- an inner piece whose housing is another frame: the meter's head) gets them laid again as the theme changes.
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
			Kin.Claim(t)   -- on a game frame's line: ours, never taken for the game's art
			if owner.shyHousing then owner.shyHousing[#owner.shyHousing + 1] = t end
		end
	end
	line.shyKindOn = look or nil
	for _, t in ipairs(kind and line.shyKinds and line.shyKinds[look] or {}) do Kin.Again(t) end
	if line.shyKinds then Follow(line) end
	-- A look whose line is a trim of metal (UI.LOOK_ZONES): the trim over the line, the line itself put away.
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
		-- Two halves, each fading toward its own end: brightest in the middle, gone at the ends.
		for i = 1, 2 do
			local t = UI.LookWear((line.shyOver or owner):CreateTexture(nil, "ARTWORK", nil, -1), UI.GLOSS)
			t:SetTexCoord(0, 1, 1, 0)   -- flipped: light from below, from the line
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

-- A housing's own colors, each read from the look it wears now (h.look, h.lookZone): made once a housing.
function LOOK.Tones(h)
	local RV = LOOK.RIVETED
	-- (The plate is the ground: on a window as on a piece, it fades with the Background.)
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
-- A housing's tones, made the first time a part of it asks.
function Kin.Tones(h)
	local tones = h.lookTones
	if not tones then
		tones = LOOK.Tones(h)
		h.lookTones = tones
	end
	return tones
end

-- The shared parts a look shows on h, made now: at a dress, before a look kind's own regions are. A well only where it
-- is sunk now (under a head, round a placed content, over a foot band); one sunk later is made then. The rims are
-- made as a fit lays them (a look kind with a well wears none).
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

-- A well's part (or the rims) in the look's zones: its art and color, or hidden in a look without that well.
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

-- Dresses a housing in a look. p: fill = its fill texture (fitted to h.to inside h.inset unless p.fitTo and
-- p.fitInset say where), forged = the regions of the forged make alone (the edge, brackets, caps, facets),
-- metal = the color of its edge, gloss / line / strip = its title strip's. look = false: no look at all, every
-- region of the looks put away and the forged make's left as its owner has them (an inner piece).
function UI.LookDress(h, look, p)
	if h.chromeApplied and Kin.ClearChrome then Kin.ClearChrome(h) end
	-- (Leaving a look of its own file: it gives back what it changed of the window's own, its `undress`.)
	local was = h.look and KINDS[h.look]
	if was and was.undress and h.look ~= (look or Theme.LOOK_DEFAULT) then
		local ok, err = pcall(was.undress, h)
		if not ok then geterrorhandler()(err) end
	end
	h.look = look or Theme.LOOK_DEFAULT
	if p and p.fill then h.fill = p.fill end
	h.bare = look == false or nil   -- in no look: part of the piece it stands in, with no outline of its own (UI.Meet)
	h.noCorners = nil               -- (a look's fit says so again: a piece it gives none of its frame)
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
	h.stamp = Theme.LookStamp()   -- the look options dressed in (a change of one dresses it again)
	h.dressed = (h.dressed or 0) + 1   -- counts its dresses: what a fit set for one dress it sets again for the next
	local began = debugprofilestop()
	if p and p.line then h.line = p.line end
	local Shows = UI.LookShows
	-- The shade is for a piece the world shows through; a window's housing may stand over its content (a
	-- map's border frame over the map), so a solid one casts none (nor one too small for it: LookFit).
	h.shaded = not h.solid and UI.LookShade(look) > 0
	-- The content's well, in the look's zones (its shape is LookFit's).
	local zone = UI.LOOK_ZONES[h.look]
	h.lookZone = zone
	-- The shared parts this look shows, made before a look kind's own regions: drawn under them, as they always were.
	h.dressing = true
	Kin.Need(h, zone)
	-- A look of its own file: its regions made the first time, every other kind's put away.
	-- (A kind that wears another's regions, its `kin`, is kept under that one's key: one set for the two.)
	local kind = KINDS[h.look]
	local kept = kind and (kind.kin or h.look) or nil
	if kind then Kin.Kindled(h, kept, kind) end
	Kin.Unkindle(h, kept, kind and h.look or nil)
	-- The core's shared regions, as the look's `parts` show them; the forged make's own, where it wears that make.
	-- (One it hides is hidden only if it was ever made.)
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
	if not Shows(h, "sheen") then Kin.Show(h, "sheen", false) end   -- LookFit shows it when the pane is wide enough
	t = Kin.Show(h, "light", Shows(h, "light"))
	if t then Theme.Tint(t, UI.LookAccent(h), 1) end
	-- The steel: its brushing and sheen fade with the fill (the world through it is never filmed over), the sheen a
	-- little softer in a window, over what is written there.
	local brushed = Kin.Show(h, "brushed", Shows(h, "brushed"))
	local plateSheen = Kin.Show(h, "plateSheen", Shows(h, "plateSheen"))
	local lit = Kin.Show(h, "brushedLit", Shows(h, "brushedLit"))
	Kin.Show(h, "metalEdge", Shows(h, "metalEdge"))
	-- The wells and the rims made so far, in this look's zones (those made later are dressed as they are made).
	for _, name in ipairs(Kin.ZONED) do
		local part = rawget(h, name)
		if part then Kin.DressWell(h, name, part) end
	end
	if brushed then Theme.Tint(brushed, Kin.Tones(h).brushed) end
	if plateSheen then Theme.Tint(plateSheen, Kin.Tones(h).sheen) end
	if lit then Theme.Tint(lit, Kin.Tones(h).lit) end
	h.dressing = false   -- (false, not nil: a key that comes and goes has the table laid out again)
	-- Restore art on shown parts and the active look's regions before kind.dress and LookFit lay coordinates on them.
	Kin.AgainWorn(h)
	-- The title strip: its gloss where the look has one (UI.LookStrip); its line by look (UI.LookLine).
	if p.gloss then p.gloss:SetShown((select(5, UI.LookStrip(look, 0, 0, 0, 1)))) end
	if p.line then UI.LookLine(h.owner, p.line, look, p.strip) end
	-- The fill is set in under the edge's band (the forged edge covers its own). A look's own `inset`: one number for
	-- every side, or a function of the housing giving that or { left, top, right, bottom } (a frame of the game's whose
	-- border hangs further out one side, as its background sits).
	local inset = UI.LookSays("inset", h.look) or LOOK.FILL_IN
	if type(inset) == "function" then inset = inset(h) end
	local lay = h.fillLay or {}   -- (its own, filled in place at each dress)
	h.fillLay = lay
	lay.fill, lay.to, lay.at, lay.inset = p.fill, p.fitTo or h.to, p.fitInset or h.inset, inset
	h.fillAt = nil
	Kin.LayFill(h)
	UI.HeadLay(h)   -- (its strip inside this look's edge)
	-- (A look that lays a ground of its own on this housing puts our fill away: its `unfilled`.)
	p.fill:SetAlpha((kind and kind.unfilled and kind.unfilled(h)) and 0 or 1)
	-- A tooltip's words stand on a calm ground: the look's face under the fill's color laid again (UI.LookCalm).
	t = Kin.Show(h, "calm", h.tip == true and UI.LookCalm(h.look) < 1)
	if t then Theme.Rewear(t) end
	if kind and kind.dress then kind.dress(h, p) end
	UI.LookFit(h, true)
	Kin.LayShown(h)
	UI.HeadFit(h)
	if UI.LookChrome and (UI.ChromeOf(h.owner) or h.chromeApplied) then UI.LookChrome(h) end
	Kin.dressClock:Lap(debugprofilestop() - began)
end

-- Per-piece chrome opacity multipliers applied cleanly across every built-in and custom look.
-- Base alphas are remembered weakly (number values only -> zero Lua 5.1 weak-key leak) so scaling
-- to 0% and back restores each region's exact original alpha without touching content text or icons.
do
	local baseAlpha = setmetatable({}, { __mode = "k" })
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
			-- (A frame that is its ground's own edge goes with the ground.)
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

		-- Re-lay fill and outer border when crossing the header-split boundary so header and body never bleed into each other.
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

-- (For the parts after this one.)
P.Ramp = Ramp
