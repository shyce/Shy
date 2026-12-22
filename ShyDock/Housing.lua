-- The housing: a frame behind the bottom action bars.
--
-- The bars are protected, so the housing is never anchored to them (it would
-- become protected in combat): it reads their rectangles and is placed by
-- coordinates. A rect can be secret; then the last good one is kept.
-- Its frame is a housing of ShyCore's (Shy.Housings, H.house), keyed by the main bar's dock group (H.Key) and placed
-- here round the block. The art is the console's (UI.Panel's bars make), the gryphons stand at its ends (Gryphons).
-- Every other bottom bar (bars 2 and 3 off the block, bars 6 to 8 anywhere) wears a frame of its own: a housing of
-- ShyCore's (Shy.Housings) that follows the bar wherever it is dragged, in Edit Mode or unlocked. One docked against
-- another, or against this housing, meets it edge on edge, so the two wear one outline (UI.Meet); pulled apart, each
-- has its own again. (H.Lone)
-- Only bars forming one block with the main bar are wrapped. Until the console's
-- layout is in use that block is the game's own row: bars side by side, the menu
-- and the bags beside them. Bars lay out a frame late, so each trigger measures
-- next frame and again after SETTLE; in Edit Mode it measures every frame.
--
-- API (other addons ask through ShyCore's Shy.Console, which ShyDock.lua fills with these; HousingRect is its Housing):
--   T:HousingRect() -> left, bottom, width, height  (UIParent units; nil with no bottom bar)
--   T:Roof() -> y    top of the wings while the console layout is active, or of the flanks'
--                                  racks; else nil (the other corner layouts have nothing beside the bars)
--   T:WingEdges() -> x, x   inner edges of the left and right wings (or racks), from the screen's center
--   T:Seam() -> the gap between any two pieces
--   T:Reach() -> how far a housing reaches past its bar's sides
--   T:UnderSpan() -> left, right, top   the room kept under the floor (ShyXP's bars), UIParent units
--   T:UnderNest(tall) -> left, right, top, gap   ShyXP's strip, `tall` units, taken into the housing's
--                                  foot: its frame grows down round it. nil when it can't (then the strip stands in the
--                                  room with a frame of its own); tall nil: the strip is gone
--   "SHY_CONSOLE" on the bus       fired only when the rect, the roof or whether the strip can nestle changed

local ADDON, ns = ...
local T = ns.T
local UI, Console = Shy.UI, ns.Console
local max, min = math.max, math.min

local H = {}
ns.Housing = H
H.SEEN = 0.05   -- a frame fainter than this isn't seen

-- The bars by their id in Shy.Bars: ours where a bar addon of ours fills the list, else the game's. The side bars
-- count only where they are stacked with the others (the stack layout).
local BARS = { "bar1", "bar2", "bar3", "bar4", "bar5" }
local MAIN = { "bar1" }
local ROW = { "MicroMenuContainer", "BagsBar" }   -- in the bars' row in the game's own layout
local NEAR = 12        -- bars no further apart than this are one block
local BESIDE = 24      -- side by side in the game's own layout (its two upper bars stand 22 apart)
local SETTLE = 0.3     -- bars have finished laying out by now

local EVENTS = {
	"PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
	"PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
	"UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_BONUS_ACTIONBAR",
	"UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE", "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID",
}

local dock, housing, driver
local kit = Shy.Skin.NewKit()

-- A bar's frame by its id in Shy.Bars, nil while there is none.
local function Frame(id)
	local bar = Shy.Bars.Get(id)
	return bar and bar.frame or nil
end
H.Frame = Frame

-- The main bar's frame: ours or the game's.
local function Main() return Frame("bar1") end

-- The bars' global names, for the game's own fight settings (Layout.FightShows).
local names = {}
local function Names(ids)
	wipe(names)
	for _, id in ipairs(ids) do
		local bar = Shy.Bars.Get(id)
		if bar and bar.name then names[#names + 1] = bar.name end
	end
	return names
end

-- { left, bottom, right, top } in UIParent units, nil when off screen; second result true when secret.
local function Rect(bar)
	local left, bottom, right, top = UI.ScreenRect(bar)
	if left == false then return nil, true end
	if not left then return end
	return { left, bottom, right, top }
end

-- Stacked on the block: overlapping horizontally and within NEAR vertically.
local function Stacked(rect, block)
	local across = min(rect[3], block[3]) - max(rect[1], block[1])
	local narrower = min(rect[3] - rect[1], block[3] - block[1])
	local apart = max(rect[2] - block[4], block[2] - rect[4], 0)
	return across >= narrower / 2 and apart <= NEAR
end

-- Beside it in one row: overlapping `row` (a bottom and a top) by half the shorter, within BESIDE of the block.
local function Beside(rect, block, row)
	local down = min(rect[4], row[2]) - max(rect[2], row[1])
	local shorter = min(rect[4] - rect[2], row[2] - row[1])
	local aside = max(rect[1] - block[3], block[1] - rect[3], 0)
	return down >= shorter / 2 and aside <= BESIDE
end

-- The block around the main bar (or the lowest bar); `main` alone: the main bar's own. nil with no bar on screen;
-- false when a rect was secret. `loose`: the console's layout isn't the one in use, so the bars stand as the game's
-- layout or the player's own has them. There the housing is the main bar's row alone, as the game's own band was:
-- the bars, the menu and the bags beside it. Bars stacked over it stand bare; the side bars wear racks of their own
-- (Rack.lua's Loose).
-- H.inside: the frames in the block as last found, the one it grew from first (the main bar, where it is up).
H.inside = {}
local function Block(main, loose)
	local rects = {}
	for i, id in ipairs(main and MAIN or BARS) do
		local side = i > #Console.ORDER
		local frame = Frame(id)
		local rect, secret = nil, false
		if frame and not (loose and side) then rect, secret = Rect(frame) end
		if secret then return false end
		if rect then
			rect.main = i == 1
			rect.side = side   -- a side bar: beside the block it is a rack of its own, never one of its rows
			rect.frame = frame
			rects[#rects + 1] = rect
		end
	end
	local inside = H.inside
	if #rects == 0 then return nil end
	local seed = 1
	for i, rect in ipairs(rects) do
		if rect.main then
			seed = i
			break
		end
		if rect[2] < rects[seed][2] then seed = i end
	end
	local block = table.remove(rects, seed)
	local row = { block[2], block[4] }   -- (the main bar's own height: what stands in its row)
	-- (The menu and the bags only join a block of bars: with no bar on screen there is none.)
	if loose and not main then
		for _, name in ipairs(ROW) do
			local frame = _G[name]
			-- (One stood down by its rolesets is shown still, and off the screen: ShyBags' way with the bags.)
			if not frame:IsRolesetFiltered() then
				local rect, secret = Rect(frame)
				if secret then return false end
				if rect then rect.frame = frame end
				rects[#rects + 1] = rect
			end
		end
	end
	local n = 1
	inside[1] = block.frame
	local grew = true
	while grew do
		grew = false
		for i = #rects, 1, -1 do
			local rect = rects[i]
			if (loose and Beside(rect, block, row)) or (not loose and Stacked(rect, block)) then
				block[1], block[2] = min(block[1], rect[1]), min(block[2], rect[2])
				block[3], block[4] = max(block[3], rect[3]), max(block[4], rect[4])
				n = n + 1
				inside[n] = rect.frame
				table.remove(rects, i)
				grew = true
			end
		end
	end
	for i = #inside, n + 1, -1 do inside[i] = nil end
	return block
end

-- The housing told to the screen's pieces (Shy.HUD.SetBlock): they stand against its frame, foot and all, not
-- against the one bar nearest. Taken back while the bars wear no frame. (Kept while the bars are away a moment, a
-- vehicle's bar up: what hangs under the housing stays where it is.)
function H.Told()
	Shy.HUD.SetBlock(H.span, ns.Housed() and H.inside or nil, H.TITLE)
end
H.TITLE = "the action bars"

-- With ShyFrames' plates over the housing, `head` raises its top so the plates meet
-- the roof (Console.Build). `alone`: the layout shows the main bar alone and fades the others in while you point
-- at them (the minimal one): the housing is the main bar's, the others have one of their own that fades with them
-- (Drawers.lua). `loose`: the console's layout isn't the one in use, so the housing goes round the bars as they
-- stand (Block). Never recomputed in combat.
local head, alone, loose

-- Edit Mode (or the layout unlock) is open: every bar shows, so the bars stand in one housing, rows and all, to be
-- dragged and docked as in any layout.
local function Editing()
	local manager = _G.EditModeManagerFrame
	return (manager ~= nil and manager:IsEditModeActive() == true) or Shy.HUD.IsUnlocked() == true
end

local function Head()
	if InCombatLockdown() then return end
	local L = ns.Layout
	local active = L.IsActive()
	local g = active and L.Plan() or nil
	head = g and L.Plates() > 0 and g.head or nil
	local was = alone
	alone = g ~= nil and g.role ~= nil and g.role.reveal == true and not Editing()
	loose = not active
	-- (The rows join the main group, or leave it, as Edit Mode opens or closes.)
	if alone ~= was and H.Grouped() and Shy.Housings and Shy.Housings.Groups then Shy.Housings.Groups.Soon() end
end

-- Where ShyXP's strip nestles in the housing's foot: as wide as the bars, the bars' own rim between them, the housing's
-- foot its top. Only where the strip's room is right under the floor (nothing between: a pet deck, a row kept for one),
-- as wide as the housing, and deep enough for the rim under it too. left, right, top, gap; nil when it can't.
local function Nest()
	local rect, keep = H.rect, H.keep
	if not (rect and keep and ns.Housed()) then return nil end
	local left, right, top = T:UnderSpan()
	if not left then return nil end
	local drop = rect[2] - top
	if drop > Console.SHELF + Console.SAME or math.abs(right - rect[3]) > Console.SAME then return nil end
	if keep[4] > drop + Console.SEAM + Console.SAME then return nil end
	return rect[1] + keep[1], rect[3] - keep[3], rect[2], keep[4]
end

-- Where the housing round `bars` (left, bottom, right, top) meets the racks of side bars of ours docked beside the
-- main bar: the middle of each seam, left then right; nil on a side with none.
local SIDES = { { id = "bar5", side = -1 }, { id = "bar4", side = 1 } }
local meets = {}
function H.Meets(bars)
	meets[1], meets[2] = nil, nil
	local main = Shy.Bars.Provided() and Shy.HUD.Find("shybars.bar1")
	if not main then return nil, nil end
	for i, def in ipairs(SIDES) do
		local box = Shy.HUD.Find("shybars." .. def.id)
		local frame = box and Shy.HUD.HostOf(box) == main and Frame(def.id)
		local rect = frame and Rect(frame)
		if rect then meets[i] = def.side > 0 and (bars[3] + rect[1]) / 2 or (rect[3] + bars[1]) / 2 end
	end
	return meets[1], meets[2]
end

-- The main bar's dock group: the key of the housing behind it (Shy.Housings.Of).
function H.Key()
	local bar = Shy.Bars.Get("bar1")
	return bar and bar.rule or nil
end

-- Bars of ours stand in the core's housings, one behind each dock group (Shy.Housings.Groups): hung from the group's
-- host, so a drag carries them, split as a bar is pulled out and joined as it docks. The game's bars keep the frame
-- placed here (Draw) and the racks' (Rack.lua).
function H.Grouped()
	return ns.Housed() and ns.Bars ~= nil and ns.Bars.Ours()
end

-- The main bar's group housing: its frame, while the bars stand in one.
function H.Group()
	local main = H.Grouped() and Shy.HUD.Find("shybars.bar1")
	local h = main and Shy.Housings.Groups.Of(main)
	return h and h.root == main and h or nil
end

-- What the console's housing adds round the main bar's group: its top raised for the plates over it (head) and as the
-- minimal layout's rows fade in (H.Grow); its foot lowered round ShyXP's strip nestled there (H.foot). In units, off
-- the group's own edges: laid with the group, never measured as it moves.
H.lift, H.reach = 0, 0
local BAR_PIECE = "^shybars%.bar%d$"
local grouped = { make = { cap = true, bars = true, facets = false, line = false, brackets = 10 }, level = 30, strata = "LOW" }
-- (The strip docked into the group is one of its pieces: no room is kept for it as for one nestled. H.held: the main
-- bar's group holds a housed piece, as last asked by Want.)
grouped.shape = function(root, l, b, r, t)
	if root.id ~= "shybars.bar1" then return l, b, r, t end
	return l, b - (not H.held and H.foot or 0), r, t + H.lift + H.reach
end
-- (In the minimal layout the rows fade in and out (Drawers.lua): the main housing grows over them as they come, H.Grow,
-- and holds no other bar.)
grouped.skip = function(box) return alone and type(box.id) == "string" and box.id:find(BAR_PIECE) ~= nil end

-- The make of every housed group (which groups are housed is the core's: the bars', and any you turn on), while the
-- bars are ours and wear the bar frame.
local ROWS_ALONE = { ["shybars.bar2"] = true, ["shybars.bar3"] = true }
local function Want(root, members)
	if not H.Grouped() then return nil end
	-- (The minimal layout's rows fade in under the main housing as it grows over them: no second frame of their own.)
	if alone and root and ROWS_ALONE[root.id] then return nil end
	-- (One of the game's own layouts: its housings are the strip and the side bars' pair, H.GAME_SETS.)
	if ns.Layout.OnGame() then return nil end
	if root and root.id == "shybars.bar1" then
		local held = false
		for _, box in ipairs(members or Shy.Housings.Groups.none) do
			if box.housed then held = true end
		end
		H.held = held
	end
	grouped.fill, grouped.level = ns.Graphite, Console.HOUSING_LEVEL
	grouped.make.brackets = Console.BRACKETS
	return grouped
end
H.Want = Want

-- The housing is ShyCore's (Shy.Housings), keyed by the main bar's dock group and placed here: the dock's rect (its
-- top grown by H.Grow) and H.foot under it. Away while the bars wear no frame.
local drawn = {}
local function Draw()
	local house = H.house
	if not house then
		housing:SetShown(ns.Housed())
		return
	end
	local rect, keep = H.rect, H.keep
	-- (Bars of ours: the core's housing behind their group stands in its place, keyed by the main bar, laid again for
	-- what changed.)
	local grouped = H.Grouped()
	house:Key(not grouped and H.Key() or nil)
	if grouped then
		-- (Laid again only when what was measured here changed: a measure runs twice a touch.)
		local l, b, r, t
		if rect then l, b, r, t = rect[1], rect[2] - (H.foot or 0), rect[3], rect[2] + dock:GetHeight() end
		if not (drawn.grouped and drawn[1] == l and drawn[2] == b and drawn[3] == r and drawn[4] == t) then
			drawn.grouped, drawn[1], drawn[2], drawn[3], drawn[4] = true, l, b, r, t
			house:Away()
			Shy.Housings.Groups.Soon()
		end
		return
	end
	drawn.grouped = nil
	if not (ns.Housed() and rect and keep) then
		drawn[1] = nil
		house:Away()
		return
	end
	local l, b, r, t = rect[1], rect[2] - (H.foot or 0), rect[3], rect[2] + dock:GetHeight()
	if drawn[1] == l and drawn[2] == b and drawn[3] == r and drawn[4] == t and drawn[5] == keep[1] and drawn[6] == keep[2]
		and drawn[7] == keep[3] and drawn[8] == keep[4] and housing:IsShown() then
		return
	end
	drawn[1], drawn[2], drawn[3], drawn[4], drawn[5], drawn[6], drawn[7], drawn[8] = l, b, r, t, keep[1], keep[2], keep[3], keep[4]
	house:Place(l, b, r, t, keep)
end

-- The frame round the bars, reaching H.foot under the housing's foot (the strip nestled there): the bars and the strip
-- its content as one, the same rim under the strip as under the bars.
local function Fit()
	if not H.keep then return end
	Draw()
	-- What the screen's pieces stand against (H.Told): the frame, and the strip under it where it stands apart
	-- (H.apart: from the housing's foot to the strip's). A piece docked under the bars is under them both.
	local down = (H.foot or 0) + (H.apart or 0)
	if down ~= H.spanned then
		H.spanned = down
		H.span:ClearAllPoints()
		H.span:SetPoint("TOPLEFT", dock, "TOPLEFT")
		H.span:SetPoint("BOTTOMRIGHT", dock, "BOTTOMRIGHT", 0, -down)
	end
end

-- `following`: Edit Mode's every frame, where whether the strip nestles is left as last asked (it plans the layout).
local function Tell(changed, following)
	local roof = T:Roof()
	local nests = H.nests
	if following ~= true then nests = Nest() ~= nil end
	if changed or roof ~= H.roof or nests ~= H.nests then
		H.roof, H.nests = roof, nests
		Shy:Fire("SHY_CONSOLE")
	end
end

-- following = true while Edit Mode is open and this runs every frame.
function H.Measure(following)
	if following ~= true then
		Head()
		-- (The gryphons looked at again as the bars settle: the main bar and the game's own end caps come up a moment
		-- after the first look, at login and as a layout is applied.)
		if H.Gryphons then H.Gryphons() end
	end
	local bars = Block(alone, loose)
	if bars == false then return end   -- secret rect: keep the last position
	if not bars then
		dock:Hide()
		local had = H.rect ~= nil
		H.rect = nil
		Tell(had)
		return
	end
	local left, bottom, right, top = Console.Wrap(bars[1], bars[2], bars[3], bars[4], head)
	local lift = head and math.max(0, head - Console.LIP) or 0
	if lift ~= H.lift then
		H.lift = lift
		if H.Grouped() then Shy.Housings.Groups.Soon() end
	end
	-- (A side bar docked beside the main bar: the housing and its rack meet in the seam's middle.)
	local leftMeet, rightMeet = H.Meets(bars)
	if leftMeet then left = math.max(left, leftMeet) end
	if rightMeet then right = math.min(right, rightMeet) end
	local was = H.rect
	local changed = not (was and was[1] == left and was[2] == bottom and was[3] == right and was[4] == top)
	if changed then
		H.rect = { left, bottom, right, top }
		dock:ClearAllPoints()
		dock:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
		dock:SetSize(right - left, top - bottom)
		H.Grow()
	end
	-- The buttons are its content: a look with a well sinks them, its rim round them.
	local keep = H.keep or {}
	keep[1], keep[2], keep[3], keep[4] = bars[1] - left, top - bars[4], right - bars[3], bars[2] - bottom
	H.keep = keep
	Fit()
	H.Grow()   -- (as last told: the reach follows whether the rows stand apart now)
	dock:Show()
	H.Told()
	Tell(changed, following)
	if following ~= true and Shy.Housings then Shy.Housings.Touch() end
end

-- The minimal layout's reveal (Drawers.lua): the housing grows up over bars 2 and 3 as they fade in, `level` of the
-- way to `top` (the rows' housing's top, UIParent units), and back down as they fade out: one frame round the bars,
-- never a second one over it. Called bare, it stands as last told (the housing measured anew).
local grow = { top = nil, level = 0 }
function H.Grow(top, level)
	if level ~= nil then grow.top, grow.level = top, level end
	local rect = H.rect
	if not rect then return end
	-- (None while the rows stand in the housing themselves: Edit Mode.)
	local reach = alone and grow.top and math.max(0, grow.top - rect[4]) * grow.level or 0
	if math.abs(reach - H.reach) > Console.SAME then
		H.reach = reach
		if H.Grouped() then Shy.Housings.Groups.Soon() end
	end
	local tall = rect[4] - rect[2] + reach
	if math.abs(dock:GetHeight() - tall) > Console.SAME then
		dock:SetHeight(tall)
		Draw()
	end
end

function T:HousingRect()
	local rect = H.rect
	if not rect then return nil end
	return rect[1], rect[2], rect[3] - rect[1], rect[4] - rect[2]
end

-- What stands beside the bars for the small unit frames to stand on: the wings' roof, or the
-- flanks' racks' top. The other corner layouts have nothing beside the bars that tall, unless the
-- screen is too narrow for the small frames beside the plates: then they stand on the wings' roofs there too.
function T:Roof()
	if not ns.Layout.IsActive() then return nil end
	local style = ns.Layout.Style()
	if Console.ROLES[style] then return nil end   -- by role your frames stand round your character (T:UnitHomes)
	if not Console.CORNERS[style] then return ns.Layout.Plan().wingTop end
	local g = ns.Layout.Plan()
	if g.roofed then return g.line end
	-- (Racks beside the bars: the flanks' and the open one's.)
	if g.rack.kind == "flank" then return (g.rack.left or g.rack.right) and g.rack.top or nil end
	return nil
end

-- The room kept under the floor (ShyXP's bars): its left and right edges, the main housing's as it stands on the
-- screen (H.rect: as wide as the bars, whatever size Edit Mode gives them; never under the side bars, the gryphons or
-- the corners), and its top, a seam under the floor, in UIParent units from its bottom left. The
-- top is read off the housing where it stands, by as far as the layout in use was written (Layout.lua, L.Drop); a
-- shelf under it while the bars are framed in another layout (the starter, the plate alone, yours). nil while the
-- housing is not on screen, or no room is left under it there (the bars on the screen's foot).
-- (The map or the cooldown manager in the floor's middle, the bars a block left of it: the room runs under the whole
-- deck, the block and its mirror.)
-- (The middle's layouts: under both decks, the bars' and the side bars' mirror of it, while that one stands.)
local function SpanRight(rect)
	if not (ns.Layout.IsActive() and Console.Mid(ns.Layout.Style())) then return rect[3] end
	local rack = ns.Layout.Plan().rack
	return rack and (rack.left or rack.right) and UIParent:GetWidth() - rect[1] or rect[3]
end

function T:UnderSpan()
	local rect = H.rect
	if not rect then return nil end
	if not ns.Layout.IsActive() then
		local top = rect[2] - Console.SHELF
		if top <= Console.SHELF then return nil end
		return rect[1], rect[3], top
	end
	-- (Always right under the bars, whatever came to stand there since the console was set up: a pet deck written
	-- for less room gives way at the next setup, never the bars.)
	local top = rect[2] - ns.Layout.Drop(ns.Layout.Plan())
	return rect[1], SpanRight(rect), top
end

function T:UnderNest(tall)
	local left, right, top, gap = Nest()
	if not tall then left = nil end
	local foot = left and tall + gap or 0
	-- (Standing apart in the room under the floor: how far its foot is under the housing's.)
	local apart = 0
	if tall and not left and H.rect then
		local _, _, at = T:UnderSpan()
		if at then apart = math.max(0, H.rect[2] - at + tall) end
	end
	if foot ~= H.foot or apart ~= H.apart then
		H.foot, H.apart = foot, apart
		Fit()
		if H.Grouped() then Shy.Housings.Groups.Soon() end
	end
	if not left then return nil end
	return left, right, top, gap
end

-- How wide the strip stands free: in the housing's foot where that takes it in, else the room under the floor.
-- Nothing of the housing is changed by asking.
function T:UnderWidth()
	local left, right = Nest()
	if not left then left, right = T:UnderSpan() end
	return left and right - left or nil
end

-- Whether the game's own experience bar fits the room under the bars: Edit Mode keeps it no narrower than its least
-- (Layout.LeastStatusWidth), wider than the bars of most layouts. True while there is no such room. Read off the
-- housing as it stands and nothing else: the layout's plan asks ShyXP for its room (UnderRoom), which asks this, so
-- reading the plan here would go round for ever.
function T:UnderFitsGame()
	local rect = H.rect
	if not (rect and ns.Layout.IsActive()) then return true end
	return SpanRight(rect) - rect[1] >= ns.Layout.LeastStatusWidth()
end

-- The gap between any two pieces of the console.
function T:Seam()
	return Console.SEAM
end

-- How far a housing reaches past its bar's sides (the bars' own, a rack's): what stands beside a bar keeps that
-- clear of it, and a seam. 0 with no housing and no rack (ns.Racked: side bars racked without the bar frame too).
function T:Reach()
	return ns.Racked() and Console.PAD or 0
end

-- Where the wings begin, from the screen's center: the left wing's right edge, the right wing's left edge.
-- In a corner layout whose small frames stand on the wings' roofs, the wings' inner ends.
function T:WingEdges()
	local rect = H.rect
	if not (rect and ns.Layout.IsActive()) then return nil end
	local style = ns.Layout.Style()
	local half = UIParent:GetWidth() / 2
	if Console.ROLES[style] then return nil end
	if Console.CORNERS[style] then
		local g = ns.Layout.Plan()
		if g.roofed then return g.chat.art[3], g.meter and g.meter.art[1] or rect[3] + Console.SEAM - half end
		if g.rack.kind ~= "flank" then return nil end
		-- (The racks' inner ends: past the gryphons' room, as the racks stand.)
		local cap = g.cap or 0
		return rect[1] - cap - Console.SEAM - half, rect[3] + cap + Console.SEAM - half
	end
	-- (The console: its wings' inner ends, past the racks beside the rows when they stand there.)
	local g = ns.Layout.Plan()
	if g.rack.kind == "flank" and (g.rack.left or g.rack.right) then
		return g.chat.art[3], g.meter and g.meter.art[1] or g.rack.rects[1] and g.rack.rects[1][3] + Console.SEAM or rect[3] + Console.SEAM - half
	end
	return rect[1] - Console.SEAM - half, rect[3] + Console.SEAM - half
end

local pending
function H.Touch()
	if pending then return end
	pending = true
	C_Timer.After(0, function() H.Measure() end)
	C_Timer.After(SETTLE, function()
		pending = nil
		H.Measure()
	end)
end

-- The gryphons (ns.Gryphons: as the look has them, or as you said), ours in any layout: the game's own art at the main bar's ends where the game sets
-- them (its end caps, Camelot's), at the bars' size and never over the game's. In the game's own look as the game
-- colors them (silver in its silver); in another, its metal. Edit Mode's own stand down under the housing, and our
-- layout hides them: these stand in for them, and the layout keeps room for them (Console's GRYPHON).
local GRYPHON = Console.GRYPHON
local WHITE = { 1, 1, 1 }
local gryphons

-- The game's own end caps can really be seen (not hidden by its layout, nor faded). Asked only once you've gone back to
-- the game's UI (ns.Left): ours stand in for them till the reload, never as well as them.
local function Seen(region)
	if not (region and region.IsVisible and region.GetAlpha) then return false end
	local up, alpha = region:IsVisible(), region:GetAlpha()
	if issecretvalue(up) or issecretvalue(alpha) then return true end   -- (unreadable: taken as the game's own)
	return up and alpha > H.SEEN
end
local function GameCaps()
	local caps = MainActionBar.EndCaps
	local left = caps and caps.LeftEndCap
	if not (left and left.Texture) then return false end
	return Seen(caps) and Seen(left) and Seen(left.Texture)
end

-- The game's own end cap for a side, a frame Edit Mode places, when ours should stand just there: you moved it, or it
-- stands on the main bar's row (the left by the bar, the right past the bags). nil otherwise: an old console's layout
-- that took the bags off the row carries the right one away with them, so ours keep to the bar's end.
local function Cap(caps, def)
	local cap = caps and caps[def.cap]
	if type(cap) ~= "table" or type(cap.GetScaledRect) ~= "function" then return nil end
	if cap.IsInDefaultPosition and cap:IsInDefaultPosition() == false then return cap end
	local _, bottom, _, tall = cap:GetScaledRect()
	local main = Main()
	if not main then return nil end
	local _, barBottom, _, barTall = main:GetScaledRect()
	for _, v in ipairs({ bottom or false, tall or false, barBottom or false, barTall or false }) do
		if v == false or issecretvalue(v) then return nil end
	end
	if bottom < barBottom + barTall and barBottom < bottom + tall then return cap end
	return nil
end

-- Whether the gryphons show is the gryphons setting alone (setup's Screen page and Settings set it), on a layout of ours;
-- on the game's own and yours, as that layout has the game's own (Edit Mode's setting on them). A theme, a look or
-- the bar frame only moves them and colors them. While ShyDock has the bar's ends the game's own are always put away,
-- so a pair of each never shows, and nothing of the game's or a look's can take them off.
-- On the game's own layouts a layout that hides the main bar's art (its hideBarArt) hides them, as the game hides its
-- end caps with it.

-- Whether the layout in use hides the main bar's art (the game's own setting, read off its main bar).
local function BarArtHidden()
	local hidden = MainActionBar and rawget(MainActionBar, "hideBarArt")
	if issecretvalue(hidden) then return false end
	return hidden == true
end
-- Whether the ends show by the layout's word: the gryphons setting on a layout of ours, else the game layout's own.
function H.EndsWanted()
	if ns.Layout.IsActive() then return ns.Gryphons() end
	return not ns.Layout.CapsHidden() and not BarArtHidden()
end

-- Each end as a piece of Edit Mode of its own ("Left bar end", "Right bar end"): picked, moved, nudged, switched off
-- and reset alone. Its place is an offset off its group's end (out past it, up), and its switch an `off` flag: both
-- in the piece's own entry (HUD.Entry), so every layout, undo, revert and reset carries them. `held`: the offset
-- while a drag or a step is in hand. `side`: which way on screen is out (-1 left, 1 right).
H.ENDS = {
	left = { id = "shydock.ends.left", title = "Left bar end", key = "left", side = -1 },
	right = { id = "shydock.ends.right", title = "Right bar end", key = "right", side = 1 },
	making = false,
}
local Gryphons
local function Round(v) return math.floor(v + 0.5) end
-- The offset of one end (a key of H.ENDS): out past its group's end, and up.
function H.EndOffsets(key)
	local E = H.ENDS[key]
	if E.held then return E.held[1], E.held[2] end
	local saved = E.piece and Shy.HUD.Entry(E.piece)
	return saved and saved.out or 0, saved and saved.up or 0
end
-- Whether one end shows by its own switch, the layout's word aside.
function H.EndOn(key)
	local E = H.ENDS[key]
	local saved = E.piece and Shy.HUD.Entry(E.piece)
	return not (saved and saved.off)
end
-- Whether one end is wanted: the layout's word and its own switch.
function H.EndWanted(key) return H.EndsWanted() and H.EndOn(key) end
-- A drag (done false, then true) or an arrow key's step (done "nudge"), in screen units.
local function CarryEnd(E, dx, dy, done)
	local out, up = H.EndOffsets(E.key)
	if done == "nudge" then
		out, up = out + E.side * dx, up + dy
	else
		if not E.from then E.from = { out, up } end
		out, up = E.from[1] + E.side * dx, E.from[2] + dy
	end
	out, up = Round(out), Round(up)
	if done then
		E.held, E.from = nil, nil
		local saved = Shy.HUD.Entry(E.piece, true)
		saved.out = out ~= 0 and out or nil
		saved.up = up ~= 0 and up or nil
	else
		E.held = E.held or {}
		E.held[1], E.held[2] = out, up
	end
	Gryphons()
end
-- Switched on or off: its own flag in its entry. Switched on while the layout's word hides both (the gryphons setting
-- on a layout of ours), that word goes on too; the other end keeps its own flag.
local function SwitchEnd(E, on)
	on = on and true or false
	local saved = Shy.HUD.Entry(E.piece, true)
	saved.off = (not on) or nil
	if on and ns.Layout.IsActive() and not ns.Gryphons() then Shy.Settings.Change("Dock", "gryphons", true) end
	Gryphons()
	local undo = Shy.HUD.Undo
	if undo and undo.Note then undo.Note(E.piece, on and "switched on" or "switched off") end
end
-- Its place reset (the panel's Reset, Place or all of it): back on its group's end.
Shy:On("SHY_HUD_RESET", function(box, what)
	if what == "size" then return end
	for _, key in ipairs({ "left", "right" }) do
		local E = H.ENDS[key]
		if E.piece and box == E.piece then
			local saved = Shy.HUD.Entry(box)
			if saved then saved.out, saved.up = nil, nil end
			Gryphons()
		end
	end
end)
-- The gamepad's screen puts the ends away (Shy.PadScreen): hidden, not only faded, so nothing makes way for them.
function H.EndsAway()
	return Shy.PadScreen ~= nil and Shy.PadScreen.Away("ends")
end
for _, event in ipairs({ "SHY_PAD_SCREEN", "SHY_PAD_SHOWN" }) do
	Shy:On(event, function()
		if not gryphons then return end
		Gryphons()
		for _, key in ipairs({ "left", "right" }) do
			local piece = H.ENDS[key].piece
			if piece then Shy.HUD.Update(piece) end
		end
	end)
end
local function EndPieces()
	local ENDS = H.ENDS
	if ENDS.right.piece or ENDS.making or not (Shy.HUD and Shy.HUD.Entry) then return end
	ENDS.making = true
	for _, key in ipairs({ "left", "right" }) do
		local E = ENDS[key]
		E.piece = Shy.HUD.Create({
			id = E.id, title = E.title, width = 1, height = 1, point = { "BOTTOM", "BOTTOM", 0, 0 },
			group = "screen", seat = false, nodock = true,
			shown = function()
				local side = gryphons and gryphons.sides[key]
				return gryphons ~= nil and gryphons:IsShown() == true and side ~= nil and side.t:IsShown() == true
			end,
			away = H.EndsAway,
			place = function() Gryphons() end,
			carry = function(_, dx, dy, done) CarryEnd(E, dx, dy, done) end,
			switch = {
				get = function() return H.EndWanted(key) end,
				set = function(on) SwitchEnd(E, on) end,
				hint = key == "left" and "The gryphon at the left end of your main bar."
					or "The gryphon at the right end of your main bar.",
			},
		})
		E.piece.ownSize = true
	end
	ENDS.making = false
end

function Gryphons()
	EndPieces()
	if not gryphons then
		gryphons = CreateFrame("Frame", nil, UIParent)
		H.caps = gryphons   -- (they come and go with the bars: Drawers.lua)
		gryphons:SetFrameStrata("MEDIUM")
		gryphons:SetFrameLevel(GRYPHON.level)
		gryphons:EnableMouse(false)
		gryphons.sides = {}
		for _, side in ipairs(GRYPHON.sides) do
			local t = gryphons:CreateTexture(nil, "OVERLAY", nil, GRYPHON.sublevel)
			t:SetAtlas(side.atlas)
			gryphons.sides[side.key] = { t = t, def = side }
		end
	end
	-- (The game's own put away again each time, whatever brought them back since: a look repainted as themes are tried,
	-- Edit Mode laying the bars out again.)
	local caps, ours = MainActionBar.EndCaps, not ns.Left()
	if ours and caps and caps.LeftEndCap and caps.RightEndCap then
		kit:Hide(caps.LeftEndCap.Texture)
		kit:Hide(caps.RightEndCap.Texture)
	end
	-- (On a layout of ours, as the gryphons setting has them. On the game's own or yours, where the game would stand its
	-- own: a layout of yours that hides them in Edit Mode keeps them hidden.)
	local wanted
	if ours and ns.Layout.IsActive() then
		-- (On a narrow screen the layout may give their room to the side bars: Console's capsOff.)
		local g = ns.Layout.Plan()
		wanted = ns.Gryphons() and not (g and g.capsOff)
	else
		wanted = not ns.Layout.CapsHidden() and not BarArtHidden()
	end
	local main = Main()
	local show = wanted and not H.EndsAway() and main ~= nil and main:IsShown() and (ours or not GameCaps())
	-- (Each end by its own switch too.)
	local each = gryphons.each or {}
	gryphons.each, gryphons.hung = each, nil
	for key, s in pairs(gryphons.sides) do
		each[key] = show and H.EndOn(key)
		s.was = s.t:IsShown()
		s.t:SetShown(each[key] and true or false)
	end
	local was = gryphons:IsShown()
	gryphons:SetShown(show and (each.left or each.right) and true or false)
	if not H.ENDS.making then
		for key, s in pairs(gryphons.sides) do
			local piece = H.ENDS[key].piece
			if piece and (was ~= gryphons:IsShown() or s.was ~= s.t:IsShown()) then Shy.HUD.Update(piece) end
		end
	end
	if not gryphons:IsShown() then return end
	-- As big as the game draws them (Console.GryphonK); their feet on the foot of the bars' background: the housing's
	-- frame while it stands (under the strip nestled in its foot, as the game's stood beside its XP bar), else the game's
	-- own bar art's. In over the bars' end until their toes almost meet the buttons
	-- (Console.GryphonIn).
	local k = Console.GryphonK()
	local into = Console.GryphonIn(k)
	local housed = ns.Housed()
	-- (Bars of ours: on the ends of their group's housing, hung from it, so they go where it goes. Until it is laid,
	-- by the bar's own ends.)
	local art = housing
	if H.Grouped() then
		local group = H.Group()
		art = group and group.frame or nil
		if not art then housed = false end
	end
	-- (One of the game's own layouts in a look of ours: on the ends of the bottom strip's housing, H.GAME_SETS.)
	local strip = ns.Layout.OnGame() and not Shy.Slot.GameBar() and H.sets[1]
	if strip and strip.frame:IsShown() then
		art, housed = strip.frame, true
	else
		strip = nil
	end
	-- On the game's own bars, just where its end caps stand (the right one past the bags, as Edit Mode has it). A layout
	-- of ours moves the bags away from the bar, so there they keep to the main bar's ends.
	-- (One of the game's own layouts: where it stands its end caps, the bars housed or not.)
	local game = (not housed or ns.Layout.OnGame()) and not ns.Layout.IsActive() and caps ~= nil and not strip
	-- (Hung from the main group's frame: they follow it as it is laid again, SHY_HOUSINGS.)
	if H.Grouped() and housed and not strip and not game then gryphons.hung = art end
	-- In the theme's color: your accent, its gradient across each one where one is worn. The game's own look's color is
	-- its metal (UI.NativeMetal: your color at full strength).
	-- (Standing in for the game's after you went back to its UI: the game's own colors.)
	local color = (UI.LookGameArt() and (UI.NativeMetal and UI.NativeMetal() or WHITE)) or (ns.Left() and WHITE)
		or Shy.Theme.Accent
	-- A look with bar ends of its own (its `ends`): its art, your faction's, at its own size and as far in over the
	-- bar's end as it stands them. Their feet stay where ours stand.
	local ends = UI.LookSays("ends")
	local side = UnitFactionGroup("player")
	local faction = ends and not issecretvalue(side) and ends[side or ""]
	if ends then into = ends.into * k end
	for key, s in pairs(gryphons.sides) do
		local t, def = s.t, s.def
		-- (Moved off its end as Edit Mode left it: out past it, and up.)
		local out, up = H.EndOffsets(key)
		local cap = game and Cap(caps, def)
		Shy.Slot.GameWear(t, faction and faction[key] or def.atlas)
		t:ClearAllPoints()
		t:SetSize((ends or GRYPHON).w * k, (ends or GRYPHON).h * k)
		if cap and ends then
			-- (The game's own end cap is its own art's size: ours by its inner foot, as far out as the look stands it.)
			t:SetPoint("BOTTOM" .. def.point, cap, "BOTTOM" .. def.point, -def.x * (out + (GRYPHON.toes - ends.into) * k), up)
		elseif cap and out == 0 and up == 0 then
			t:SetAllPoints(cap)
		elseif cap then
			t:SetPoint("TOPLEFT", cap, "TOPLEFT", -def.x * out, up)
			t:SetPoint("BOTTOMRIGHT", cap, "BOTTOMRIGHT", -def.x * out, up)
		elseif housed then
			t:SetPoint("BOTTOM" .. def.point, art, "BOTTOM" .. def.to, def.x * (into + Console.PAD - out), up)
		else
			t:SetPoint("BOTTOM" .. def.point, main, "BOTTOM" .. def.to, def.x * (into - out), up - GRYPHON.art)
		end
		t:SetDesaturated(color ~= WHITE)
		UI.Tint(t, color)
	end
	-- Each piece stands over its own end, so Edit Mode's line and a press on it are that end's.
	for key, s in pairs(gryphons.sides) do
		local piece = H.ENDS[key].piece
		if piece then
			piece:ClearAllPoints()
			piece:SetAllPoints(s.t)
		end
	end
end
-- Re-tint visible gryphons for a color-only theme change without re-anchoring or reading the plan.
local function RecolorGryphons()
	if not (gryphons and gryphons:IsShown()) then return end
	local color = (UI.LookGameArt() and (UI.NativeMetal and UI.NativeMetal() or WHITE)) or (ns.Left() and WHITE)
		or Shy.Theme.Accent
	for _, s in pairs(gryphons.sides) do
		if s.t:IsShown() then
			s.t:SetDesaturated(color ~= WHITE)
			UI.Tint(s.t, color)
		end
	end
end
H.Gryphons = Gryphons

-- Where the gryphon on a side (1 right, -1 left) stands while it shows: left, bottom, right, top in UIParent units;
-- nil otherwise. (Pointing at it shows that side's rack grip: Drawers.lua.)
-- Whether ours stand at the bar's ends now.
function H.GryphonsShown() return gryphons ~= nil and gryphons:IsShown() == true end

function H.GryphonRect(side)
	if not (gryphons and gryphons:IsShown()) then return nil end
	local s = gryphons.sides[side > 0 and "right" or "left"]
	if not (s and s.t:IsShown()) then return nil end
	local l, b, w, tall = s.t:GetRect()
	if not (l and b and w and tall) or issecretvalue(l) or issecretvalue(b) then return nil end
	return l, b, l + w, b + tall
end
-- Edit Mode shows the game's own while it's open: ours step aside, and come back after (a frame on, once it has).
local function Recheck() if gryphons then RunNextFrame(Gryphons) end end
EventRegistry:RegisterCallback("EditMode.Enter", Recheck, H)
EventRegistry:RegisterCallback("EditMode.Exit", Recheck, H)
-- Another layout in use: the game's end caps or the main bar's ends, whichever ours keep to now.
local layouts = CreateFrame("Frame")
layouts:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
layouts:SetScript("OnEvent", Recheck)

-- The game's own frames round its bars, put away under the housing (it is their frame now, one round the block, as
-- in the console's layouts): the main bar's band and the dividers between its buttons, the menu's band and ground,
-- the bags' band. (by frame name: the parts of it.)
local GAME_BANDS = { { "MainActionBar", "BorderArt" }, { "MicroMenu", "BorderArt", "BackgroundArt" },
	{ "BagsBar", "BorderArt" } }
-- (A part as the game names it, should it have it: a region, or a pool of them.)
local function Part(frame, key)
	local part = frame and frame[key]
	return type(part) == "table" and part or nil
end
local DIVIDER_POOLS = { "HorizontalDividersPool", "VerticalDividersPool" }
local function Dividers()
	local bar = MainActionBar
	for _, key in ipairs(DIVIDER_POOLS) do
		local pool = Part(bar, key)
		if pool and pool.EnumerateActive then
			for divider in pool:EnumerateActive() do kit:Hide(divider) end
		end
	end
end

-- The game's gryphons and bands hidden under the housing through a kit, so they can be restored; ours stand in.
-- A look that keeps the game's art keeps the menu's and the bags' own frames: no housing of ours stands behind them.
local function Under(on)
	if on then
		local caps = MainActionBar.EndCaps
		kit:Hide(caps.LeftEndCap.Texture)
		kit:Hide(caps.RightEndCap.Texture)
		local keep = UI.LookGameArt()
		for n, band in ipairs(GAME_BANDS) do
			local frame = not (keep and n > 1) and _G[band[1]] or nil
			for i = 2, #band do
				local region = Part(frame, band[i])
				if region then kit:Hide(region) end
			end
		end
		Dividers()
	end
end

-- The bars that wear a frame of their own: on the screen, not in the block (H.inside), not in a rack, while the bars
-- are dressed. Not in the minimal layout, whose other rows fade in a housing of their own (Drawers.lua). The side bars
-- are the racks' (Rack.lua), wherever they stand.
local LONE = { "bar2", "bar3", "bar6", "bar7", "bar8" }
H.lone = {}   -- bar id -> its housing
local none = {}
local RACK_KEYS = { "right", "left" }
local function Lone(id)
	local bar = Frame(id)
	if not (bar and ns.Housed() and not alone) or H.Grouped() then return none end
	for _, frame in ipairs(H.inside) do
		if frame == bar then return none end
	end
	if ns.Rack and ns.Rack.Holds then
		for _, key in ipairs(RACK_KEYS) do
			for _, frame in ipairs(ns.Rack.Holds(key) or none) do
				if frame == bar then return none end
			end
		end
	end
	return { bar }
end

-- On one of the game's own layouts with bars of ours, what wears a housing, as the game backs them: the bottom row as
-- one strip (the main bar with the menu, the bags and the experience bar where they stand against it: Classic), the
-- menu and the bags as one where they stand apart from it (Modern's corner), and the two side bars as one. Each a list
-- of pieces, a game frame by its name or a bar by its id; the upper bars and the pet bar stand bare. Only what shows
-- takes room. Where the bars wear the game's own buttons (Shy.Slot.GameBar) the main bar wears the game's own frame and
-- the experience bar the game's (MAIN_ART); in a look that keeps the game's art the menu and the bags keep theirs too.
H.GAME_SETS = { { "bar1", "MicroMenuContainer", "BagsBar", "xp" }, { "bar4", "bar5" }, { "MicroMenuContainer", "BagsBar" } }
H.STRIP, H.APART = 1, 3   -- the strip's set, and the set of what stands apart from it
H.MAIN_ART = { bar1 = true, xp = true }
-- Pieces this close (both ways, UIParent units) read as one row: the game's Classic strip stands its parts a few units
-- apart; Modern's corner stands hundreds away.
H.JOIN = 12
H.sets = {}   -- index in H.GAME_SETS -> its housing
local function Showing(frame)
	local shown = frame and frame:IsVisible()
	local alpha = frame and frame:GetAlpha()
	return shown and not issecretvalue(shown) and not issecretvalue(alpha) and alpha > 0
end
local function Near(a, b)
	local Rect = Shy.HUD.Act.Rect
	local al, ab, aw, ah = Rect(a)
	local bl, bb, bw, bh = Rect(b)
	if not (al and bl) then return false end
	return math.max(al - (bl + bw), bl - (al + aw), 0) <= H.JOIN and math.max(ab - (bb + bh), bb - (ab + ah), 0) <= H.JOIN
end
-- The strip from the main bar: each piece that shows and stands against one already in it.
local strip, apart, pool = {}, {}, {}
local function Strips()
	wipe(strip)
	wipe(apart)
	wipe(pool)
	local gameArt = Shy.Slot.GameBar() ~= nil
	for _, name in ipairs(H.GAME_SETS[H.STRIP]) do
		local frame
		if name == "xp" then
			local box = Shy.HUD.Docks.Piece("xp")
			frame = box and (box.foreign or box)
		else
			frame = Frame(name) or (not name:find("^bar%d$") and rawget(_G, name)) or nil
		end
		if Showing(frame) and not (gameArt and H.MAIN_ART[name]) then
			if name == "bar1" then strip[1] = frame else pool[#pool + 1] = frame end
		end
	end
	if strip[1] then
		local grew = true
		while grew do
			grew = false
			for i = #pool, 1, -1 do
				for _, held in ipairs(strip) do
					if Near(pool[i], held) then
						strip[#strip + 1] = table.remove(pool, i)
						grew = true
						break
					end
				end
			end
		end
	end
	-- (What stands apart: the menu and the bags, never the experience bar alone. A look that keeps the game's art keeps
	-- their own frames: none of ours.)
	if UI.LookGameArt() then return end
	for _, frame in ipairs(pool) do
		local box = Shy.HUD.Docks.Piece("xp")
		if frame ~= (box and (box.foreign or box)) then apart[#apart + 1] = frame end
	end
end
local function SetFrames(set, list)
	wipe(list)
	if not (H.Grouped() and ns.Layout.OnGame()) then return list end
	if set == H.GAME_SETS[H.STRIP] or set == H.GAME_SETS[H.APART] then
		Strips()
		for _, frame in ipairs(set == H.GAME_SETS[H.STRIP] and strip or apart) do list[#list + 1] = frame end
		return list
	end
	for _, name in ipairs(set) do
		local frame = Frame(name) or (not name:find("^bar%d$") and rawget(_G, name)) or nil
		if Showing(frame) then list[#list + 1] = frame end
	end
	return list
end

-- Whether a set's housing comes back round its pieces once they show again.
local function SetStays(set)
	if not (H.Grouped() and ns.Layout.OnGame()) then return false end
	if set == H.GAME_SETS[H.STRIP] then return Shy.Slot.GameBar() == nil end
	if set == H.GAME_SETS[H.APART] then return not UI.LookGameArt() end
	return true
end

-- The housing's pads past what it holds: the look's art and the family margin, as every group's (Shy.Housings.Pads).
local function Padded(l, b, r, t)
	local pl, pt, pr, pb = Shy.Housings.Pads()
	return l - pl, b - pb, r + pr, t + pt
end

function H.Sets()
	if not Shy.Housings then return end
	for i, set in ipairs(H.GAME_SETS) do
		if not H.sets[i] then
			local list = {}
			H.sets[i] = Shy.Housings.New({
				make = { cap = true, bars = true, facets = false, line = false, brackets = Console.BRACKETS },
				fill = ns.Graphite, level = Console.HOUSING_LEVEL,
				frames = function() return SetFrames(set, list) end,
				stays = function() return SetStays(set) end,
				shape = Padded,
			})
		end
	end
end

function H.Lone()
	if not Shy.Housings then return end
	for _, id in ipairs(LONE) do
		-- (Each keyed by its own bar: undocked, a bar is the host of a group of its own.)
		local bar = Shy.Bars.Get(id)
		if H.lone[id] then H.lone[id]:Key(bar and bar.rule or nil) end
		if not H.lone[id] and Frame(id) then
			local list = {}
			H.lone[id] = Shy.Housings.New({
				make = { cap = true, bars = true, facets = false, line = false, brackets = Console.BRACKETS },
				fill = ns.Graphite, level = Console.HOUSING_LEVEL, key = bar and bar.rule or nil,
				frames = function()
					local now = Lone(id)
					wipe(list)
					for i, frame in ipairs(now) do list[i] = frame end
					return list
				end,
				stays = function() return #Lone(id) > 0 end,
				shape = function(l, b, r, t) return Console.Wrap(l, b, r, t) end,
			})
		end
	end
	H.Sets()
	-- (This housing stands still for them: one beside it stops at its edge.)
	Shy.Housings.Stand("shydock-housing", function()
		local rect = H.rect
		if not (rect and dock and dock:IsShown()) then return nil end
		return rect[1], rect[2], rect[3], dock:GetHeight() + rect[2]
	end)
	Shy.Housings.Touch()
end

function H.Apply()
	local on = ns.Housed()
	for _, h in pairs(H.lone) do
		if h.frame.shyLook then UI.SetFill(h.frame, ns.Graphite) end   -- (one never shown is dressed when it is)
	end
	for _, h in pairs(H.sets) do
		if h.frame.shyLook then UI.SetFill(h.frame, ns.Graphite) end
	end
	if not on then Draw() end   -- (on: placed as it is measured below)
	UI.SetFill(housing, ns.Graphite)
	kit:Repaint(Under, on)   -- (over what it hides: only what it leaves alone comes back)
	Gryphons()
	H.Measure()
	-- (The strip holds the main bar or not as the look wears the game's buttons or not: measured again.)
	if Shy.Housings and Shy.Housings.Touch then Shy.Housings.Touch() end
end

-- Color-only theme change in the same look: recolor visible housings and gryphons without measuring or moving frames.
function H.Recolor()
	if housing and housing:IsShown() then UI.SetFill(housing, ns.Graphite) end
	for _, h in pairs(H.lone) do
		if h.frame.shyLook and h.frame:IsShown() then UI.SetFill(h.frame, ns.Graphite) end
	end
	for _, h in pairs(H.sets) do
		if h.frame.shyLook and h.frame:IsShown() then UI.SetFill(h.frame, ns.Graphite) end
	end
	RecolorGryphons()
end

function H.Start()
	-- (The game lays its main bar's dividers anew as the bar changes: put away again under the housing.)
	if MainActionBar and MainActionBar.UpdateDividers then
		hooksecurefunc(MainActionBar, "UpdateDividers", function() if ns.Housed() then Dividers() end end)
	end
	dock = CreateFrame("Frame", "ShyDockHousing", UIParent)
	-- On the floor (LOW): under the bars (MEDIUM, ActionBarMixin:UpdateFrameStrata) and over ShyChat's wing
	-- (BACKGROUND). Level 30 clears the chat window (LOW, level 5, raised on click).
	if Shy.Layers then
		Shy.Layers.Put(dock, "floor", Console.HOUSING_LEVEL)
	else
		dock:SetFrameStrata("LOW")
		dock:SetFrameLevel(Console.HOUSING_LEVEL)
	end
	dock:EnableMouse(false)
	dock:Hide()
	H.dock = dock

	housing = CreateFrame("Frame", nil, dock)
	housing:SetAllPoints()
	housing:EnableMouse(false)
	local make = { cap = true, bars = true, facets = false, line = false, brackets = Console.BRACKETS }
	UI.Panel(housing, make)
	H.art = housing
	H.house = Shy.Housings and Shy.Housings.New({ frame = housing, make = make, fill = ns.Graphite, key = H.Key() })
	-- (Nothing drawn: the housing's reach with the strip under it, for what docks to the bars.)
	H.span = CreateFrame("Frame", nil, dock)
	H.span:SetAllPoints()
	H.span:EnableMouse(false)

	H.Lone()

	driver = CreateFrame("Frame")
	for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
	Shy.Entered(driver)
	driver:SetScript("OnEvent", function(_, event)
		-- A fight beginning moves no bar unless one is shown in fights only (or out of them) in Edit Mode.
		-- (Bars of ours wear rules of their own for a fight: measured each time.)
		if event == "PLAYER_REGEN_DISABLED" and not Shy.Bars.Provided() and not ns.Layout.FightShows(Names(BARS)) then
			return
		end
		H.Touch()
	end)

	hooksecurefunc("MultiActionBar_Update", H.Touch)   -- a bar turned on or off
	-- Bars of ours came, went, showed or hid: measured again, and the ones that wear a frame of their own made.
	Shy:On("SHY_BARS", function(what)
		-- (A page turned alone: no bar changed its shape.)
		if ns.Paged(what) then return end
		if what and what.list then
			if H.house then H.house:Key(not H.Grouped() and H.Key() or nil) end
			H.Lone()
		end
		H.Touch()
	end)
	-- The XP bar showing or hiding restacks bars in their default positions.
	EventRegistry:RegisterCallback("EditModeManager.UpdateBottomActionBarPositions", H.Touch, H)
	EventRegistry:RegisterCallback("EditMode.SavedLayouts", H.Touch, H)
	-- (Bars of ours stand in housings hung from them: nothing is measured while they move, only once they land.)
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		H.Measure()   -- (the rows joined to the housing, as every bar shows)
		if H.Grouped() then return end
		driver:SetScript("OnUpdate", function() H.Measure(true) end)
	end, H)
	if Shy.Housings and Shy.Housings.Groups then
		Shy.Housings.Groups.Want(Want)
		-- (Laid again: the gryphons stand on the main group's ends.)
		-- (Shown and hung from the same frame as before: anchored to it, they moved with it.)
		Shy:On("SHY_HOUSINGS", function()
			if not H.Grouped() then return end
			-- (The main bar hidden with the rest of its group still up: looked at again, they go with it.)
			local main = Main()
			if gryphons and gryphons.hung and gryphons:IsShown() and main and main:IsShown() then
				local group = H.Group()
				if group and group.frame == gryphons.hung then return end
			end
			Gryphons()
		end)
	end
	Shy:On("SHY_HUD_LAYOUT", H.Touch)
	Shy:On("SHY_FRAMES", H.Touch)
	-- A Blizzard frame dragged in layout mode is followed as in Edit Mode. (Not the map: nothing of the housing stands
	-- by it.)
	Shy:On("SHY_HUD_MOVING", function(box)
		if H.Grouped() then return end
		if box.foreign and box.foreign ~= MinimapCluster then driver:SetScript("OnUpdate", function() H.Measure(true) end) end
	end)
	Shy:On("SHY_HUD_MOVED", function()
		if not EditModeManagerFrame:IsEditModeActive() then driver:SetScript("OnUpdate", nil) end
		H.Touch()
	end)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		driver:SetScript("OnUpdate", nil)
		H.Touch()
	end, H)
end
