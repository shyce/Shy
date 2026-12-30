-- The housing (the frame behind the bottom action bars) and the gryphons at the main bar's ends.
--
-- The bars are protected, and anchoring the housing to them would make it protected too. So it reads where the bars
-- are and places itself by coordinates. A position can be secret, and then the last one is kept.
--
-- Who draws the housing depends on the bars:
--   the game's bars   this file measures the block of bars around the main one and places the frame (H.house). A
--                     bottom bar outside that block gets a separate frame (H.Lone)
--   ShyBars' bars     Shy.Housings.Groups draws one frame per group of docked bars, anchored to the group, so it
--                     follows a drag without measuring. This file only sets how it looks (Want)
-- Either way it's measured here, because the wings, racks and gryphons need its position (H.rect).
--
-- Bars finish laying out a frame late, so H.Touch measures on the next frame and again after SETTLE seconds. The game's
-- bars are followed every frame while Edit Mode is open.
--
-- Other addons call the T: methods through Shy.Console, which documents them. SHY_CONSOLE fires when H.rect, the roof
-- or the nest (see Nest) changes.

local ADDON, ns = ...
local T = ns.T
local UI, Console = Shy.UI, ns.Console
local max, min = math.max, math.min

local H = {}
ns.Housing = H
H.SEEN = 0.05   -- alpha below this counts as invisible

local BARS = { "bar1", "bar2", "bar3", "bar4", "bar5" }   -- ids in Shy.Bars. The last two are the side bars
local MAIN = { "bar1" }
local ROW = { "MicroMenuContainer", "BagsBar" }   -- beside the main bar in the game's layouts
local NEAR = 12        -- stacked bars up to this far apart are one block
local BESIDE = 24      -- the same for bars side by side. The game's two upper bars are 22 apart
local SETTLE = 0.3     -- seconds until bars have finished laying out

local EVENTS = {
	"PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
	"PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
	"UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_BONUS_ACTIONBAR",
	"UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE", "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID",
}

-- dock: an empty frame at the housing's position, which other pieces anchor to. housing: the art on it.
local dock, housing, driver
local kit = Shy.Skin.NewKit()   -- hides the game's art and can restore it

local function Frame(id)
	local bar = Shy.Bars.Get(id)
	return bar and bar.frame or nil
end
H.Frame = Frame

local function Main() return Frame("bar1") end

-- The bars' global names, for Layout.FightShows.
local names = {}
local function Names(ids)
	wipe(names)
	for _, id in ipairs(ids) do
		local bar = Shy.Bars.Get(id)
		if bar and bar.name then names[#names + 1] = bar.name end
	end
	return names
end

-- Returns { left, bottom, right, top } in UIParent units, or nil when off screen. The second result is true when the
-- position is secret.
local function Rect(bar)
	local left, bottom, right, top = UI.ScreenRect(bar)
	if left == false then return nil, true end
	if not left then return end
	return { left, bottom, right, top }
end

-- Whether `rect` is above or below the block, within NEAR.
local function Stacked(rect, block)
	local across = min(rect[3], block[3]) - max(rect[1], block[1])
	local narrower = min(rect[3] - rect[1], block[3] - block[1])
	local apart = max(rect[2] - block[4], block[2] - rect[4], 0)
	return across >= narrower / 2 and apart <= NEAR
end

-- Whether `rect` is beside the block, within BESIDE. `row` is the main bar's bottom and top.
local function Beside(rect, block, row)
	local down = min(rect[4], row[2]) - max(rect[2], row[1])
	local shorter = min(rect[4] - rect[2], row[2] - row[1])
	local aside = max(rect[1] - block[3], block[1] - rect[3], 0)
	return down >= shorter / 2 and aside <= BESIDE
end

-- Finds the block of bars around the main bar, or around the lowest one if the main bar is hidden. Returns its
-- rectangle, nil with no bar on screen, or false if a position is secret.
-- `main`: only the main bar.
-- `loose`: no layout of ours is in use. Then the block is one row, like the game's bar background: the main bar and
-- whatever is beside it, menu and bags included. Bars stacked above it aren't part of it.
-- H.inside lists the block's frames, starting with the one it was built from.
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
			rect.side = side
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
	local row = { block[2], block[4] }
	if loose and not main then
		for _, name in ipairs(ROW) do
			local frame = _G[name]
			-- ShyBags hides the bag bar with a roleset. IsShown still returns true then.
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

-- Makes pieces dock to the whole housing instead of to a single bar. Not called while the bars are briefly gone (a
-- vehicle), so docked pieces stay put.
function H.Told()
	Shy.HUD.SetBlock(H.span, ns.Housed() and H.inside or nil, H.TITLE)
end
H.TITLE = "the action bars"

-- What the layout in use asks for. Not updated in combat.
-- head: how far the housing reaches above the top row, when ShyFrames' player and target frames are on it
-- alone: the layout shows only the main bar until you point at it (Drawers.lua), so the housing is just that bar's
-- loose: no layout of ours is in use
local head, alone, loose

-- Every bar shows while Edit Mode is open, so `alone` is off then.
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
	if alone ~= was and H.Grouped() and Shy.Housings and Shy.Housings.Groups then Shy.Housings.Groups.Soon() end
end

-- The nest: ShyXP's bar can sit inside the housing, under the action bars. That needs its room to start right under the
-- housing, be as wide, and be deep enough for the border below it. Returns left, right, top and gap (the border's
-- thickness), or nil if it can't.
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

-- When one of ShyBars' side bars is docked beside the main bar, the housing and its rack meet halfway between them.
-- Returns that x for the left and the right, nil for a side with no bar. `bars` is the block's rectangle.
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

-- The key for Shy.Housings.Of.
function H.Key()
	local bar = Shy.Bars.Get("bar1")
	return bar and bar.rule or nil
end

-- Whether Shy.Housings.Groups draws the housings (ShyBars' bars) instead of this file and Rack.lua (the game's bars).
function H.Grouped()
	return ns.Housed() and ns.Bars ~= nil and ns.Bars.Ours()
end

-- The housing Shy.Housings.Groups drew behind the main bar, or nil.
function H.Group()
	local main = H.Grouped() and Shy.HUD.Find("shybars.bar1")
	local h = main and Shy.Housings.Groups.Of(main)
	return h and h.root == main and h or nil
end

-- How far the main bar's group housing reaches past its usual edges, in units:
-- H.lift   up, for `head`
-- H.reach  up, over rows that are fading in (H.Grow)
-- H.foot   down, around ShyXP's bar in the nest
H.lift, H.reach = 0, 0
local BAR_PIECE = "^shybars%.bar%d$"
local grouped = { make = { cap = true, bars = true, facets = false, line = false, brackets = 10 }, level = 30, strata = "LOW" }
-- H.held (set by Want): the XP bar is docked into the group, so the group already makes room for it.
grouped.shape = function(root, l, b, r, t)
	if root.id ~= "shybars.bar1" then return l, b, r, t end
	return l, b - (not H.held and H.foot or 0), r, t + H.lift + H.reach
end
-- When `alone`, the other bars aren't part of the group's size. The housing grows over them as they fade in instead.
grouped.skip = function(box) return alone and type(box.id) == "string" and box.id:find(BAR_PIECE) ~= nil end

-- Shy.Housings.Groups calls this for each group: how its housing looks, or nil for none. `root` is the piece the
-- others are docked to.
local ROWS_ALONE = { ["shybars.bar2"] = true, ["shybars.bar3"] = true }
local function Want(root, members)
	if not H.Grouped() then return nil end
	if alone and root and ROWS_ALONE[root.id] then return nil end   -- the main housing grows over these
	-- The game's layouts use H.GAME_SETS instead.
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

-- Places the housing at the dock's position, H.foot lower. Skips the work if nothing changed.
local drawn = {}   -- the last position drawn
local function Draw()
	local house = H.house
	if not house then
		housing:SetShown(ns.Housed())
		return
	end
	local rect, keep = H.rect, H.keep
	local grouped = H.Grouped()
	house:Key(not grouped and H.Key() or nil)
	if grouped then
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

-- Draws the housing, and sizes H.span, which pieces dock to. H.span also covers ShyXP's bar when that sits below the
-- housing instead of in the nest (H.apart: how far down), so a piece docked under the bars goes under both.
local function Fit()
	if not H.keep then return end
	Draw()
	local down = (H.foot or 0) + (H.apart or 0)
	if down ~= H.spanned then
		H.spanned = down
		H.span:ClearAllPoints()
		H.span:SetPoint("TOPLEFT", dock, "TOPLEFT")
		H.span:SetPoint("BOTTOMRIGHT", dock, "BOTTOMRIGHT", 0, -down)
	end
end

-- Fires SHY_CONSOLE if anything changed. `following` skips checking the nest, which is too slow for every frame.
local function Tell(changed, following)
	local roof = T:Roof()
	local nests = H.nests
	if following ~= true then nests = Nest() ~= nil end
	if changed or roof ~= H.roof or nests ~= H.nests then
		H.roof, H.nests = roof, nests
		Shy:Fire("SHY_CONSOLE")
	end
end

-- Measures the bars and moves the housing to fit. `following` is true when this runs every frame.
function H.Measure(following)
	if following ~= true then
		Head()
		-- At login or after a layout change, the main bar and the game's end caps can show up late.
		if H.Gryphons then H.Gryphons() end
	end
	local bars = Block(alone, loose)
	if bars == false then return end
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
	-- How far the buttons are from each edge (left, top, right, bottom), so a look can draw its border around them.
	local keep = H.keep or {}
	keep[1], keep[2], keep[3], keep[4] = bars[1] - left, top - bars[4], right - bars[3], bars[2] - bottom
	H.keep = keep
	Fit()
	H.Grow()   -- `alone` may have changed
	dock:Show()
	H.Told()
	Tell(changed, following)
	if following ~= true and Shy.Housings then Shy.Housings.Touch() end
end

-- Drawers.lua calls this as it fades bars 2 and 3 in or out: the housing grows over them. `top` is how high it ends up
-- (UIParent units), `level` how much of the way it is now (0 to 1). With no arguments, uses the last ones again.
local grow = { top = nil, level = 0 }
function H.Grow(top, level)
	if level ~= nil then grow.top, grow.level = top, level end
	local rect = H.rect
	if not rect then return end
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

-- Chat's and the meter's rects with their borders: { left, bottom, right, top }, left and right from the middle of the
-- screen. Measured, because a new theme changes the width of the borders at once and the windows' places only at the next
-- fit. A window you've moved has the plan's rect. The second is nil without a meter.
H.WING_NEAR = 16   -- a window further than this from its planned place has been moved
function H.Wing(frame, art, reach)
	local l, b, r, t = Shy.UI.ScreenRect(frame, true)
	if not (l and reach) then return art end
	local half = UIParent:GetWidth() / 2
	local at = { l - half - reach[1], b - reach[4], r - half + reach[3], t + reach[2] }
	for i = 1, 4 do
		if math.abs(at[i] - art[i]) > H.WING_NEAR then return art end
	end
	return at
end
function H.Wings(g)
	local meter = rawget(_G, "DamageMeter")
	return H.Wing(ChatFrame1, g.chat.art, ns.Layout.ChatReach()),
		g.meter and (meter and H.Wing(meter, g.meter.art, Shy.wings.meter) or g.meter.art) or nil
end
-- `top` (the planned top edge of both), or the top of the taller one now.
function H.OverWings(g, top)
	if not g.chat then return top end
	local chat, meter = H.Wings(g)
	-- Only a window that reaches the planned top counts: some layouts have chat lower than the meter.
	for _, w in pairs({ { chat, g.chat.art }, { meter, g.meter and g.meter.art } }) do
		if w[1] and w[2] and math.abs(w[2][4] - top) < Console.HAIR then top = math.max(top, w[1][4]) end
	end
	return top
end

-- The top of chat, the damage meter or the side bars beside the bars, from the bottom of the screen. ShyMaps opens its
-- window above it, and with the old rules ShyFrames puts its small frames on it. nil when nothing there is that tall.
function T:Roof()
	if not ns.Layout.IsActive() then return nil end
	local style = ns.Layout.Style()
	if Console.ROLES[style] then return nil end   -- T:UnitHomes places the frames in these
	local g = ns.Layout.Plan()
	if g.set then return g.wingTop end   -- written, whatever chat's real height is
	if not Console.CORNERS[style] then return H.OverWings(g, g.wingTop) end
	if g.roofed then return H.OverWings(g, g.line) end
	if g.rack.kind == "flank" then return (g.rack.left or g.rack.right) and g.rack.top or nil end
	return nil
end

-- The right end of the room under the bars. Layouts with something in the middle of the floor have the bars left of it
-- and the side bars right of it, and there the room runs under both.
local function SpanRight(rect)
	if not (ns.Layout.IsActive() and Console.Mid(ns.Layout.Style())) then return rect[3] end
	local rack = ns.Layout.Plan().rack
	return rack and (rack.left or rack.right) and UIParent:GetWidth() - rect[1] or rect[3]
end

-- The room under the bars, for ShyXP's bar: left, right and top. nil with no housing, or when the bars are too low.
function T:UnderSpan()
	local rect = H.rect
	if not rect then return nil end
	if not ns.Layout.IsActive() then
		local top = rect[2] - Console.SHELF
		if top <= Console.SHELF then return nil end
		return rect[1], rect[3], top
	end
	local set = ns.Layout.Plan().set
	if set then
		local xp, half = set.xp, UIParent:GetWidth() / 2
		return xp[1] + half, xp[3] + half, xp[4]
	end
	local top = rect[2] - ns.Layout.Drop(ns.Layout.Plan())
	return rect[1], SpanRight(rect), top
end

-- Grows the housing down around a bar `tall` high, and returns where it goes (see Nest). nil if it can't, and then the
-- bar sits in the room under the housing. Call with nil when the bar is gone.
function T:UnderNest(tall)
	local left, right, top, gap = Nest()
	if not tall then left = nil end
	local foot = left and tall + gap or 0
	local apart = 0   -- see Fit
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

-- How wide ShyXP's bar would be, in the nest or under the housing. Changes nothing.
function T:UnderWidth()
	local left, right = Nest()
	if not left then left, right = T:UnderSpan() end
	return left and right - left or nil
end

-- Whether the game's experience bar fits under the bars. Edit Mode has a minimum width for it.
-- Must not call Layout.Plan or SpanRight: a plan asks ShyXP for its size, and ShyXP asks this. So it checks the side
-- bars directly.
function T:UnderFitsGame()
	local rect, L = H.rect, ns.Layout
	if not (rect and L.IsActive()) then return true end
	local set = not ns.Places.old and ns.Places.Set(L.Style(), L.Size(), UIParent:GetWidth(), UIParent:GetHeight())
	if set then return set.xp.w >= L.LeastStatusWidth() end
	local right = rect[3]
	if Console.Mid(L.Style()) and (L.SideShown("bar4") or L.SideShown("bar5")) then
		right = UIParent:GetWidth() - rect[1]
	end
	return right - rect[1] >= L.LeastStatusWidth()
end

function T:Seam()
	return Console.SEAM
end

function T:Reach()
	return ns.Racked() and Console.PAD or 0
end

-- The inner edges of whatever T:Roof is the top of, from the screen's center.
function T:WingEdges()
	local rect = H.rect
	if not (rect and ns.Layout.IsActive()) then return nil end
	local style = ns.Layout.Style()
	local half = UIParent:GetWidth() / 2
	if Console.ROLES[style] or ns.Layout.Plan().set then return nil end
	if Console.CORNERS[style] then
		local g = ns.Layout.Plan()
		if g.roofed then
			local chat, meter = H.Wings(g)
			return chat[3], meter and meter[1] or rect[3] + Console.SEAM - half
		end
		if g.rack.kind ~= "flank" then return nil end
		local cap = g.cap or 0   -- the gryphons' width
		return rect[1] - cap - Console.SEAM - half, rect[3] + cap + Console.SEAM - half
	end
	local g = ns.Layout.Plan()
	if g.rack.kind == "flank" and (g.rack.left or g.rack.right) then
		local chat, meter = H.Wings(g)
		return chat[3], meter and meter[1] or g.rack.rects[1] and g.rack.rects[1][3] + Console.SEAM or rect[3] + Console.SEAM - half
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

---------------------------------------------------------------------------
-- The gryphons
--
-- We always draw our gryphons and hide Blizzard's ("end caps"), so the setting and the theme's color work the same on
-- every layout.
--   on our layouts     the gryphons setting shows them
--   on any other       they show whenever that layout would show the game's
-- Each end is also a piece in Edit Mode. Its offset and switch are saved in its HUD entry (out, up, off).
---------------------------------------------------------------------------

local GRYPHON = Console.GRYPHON
local WHITE = { 1, 1, 1 }
local gryphons

local function Seen(region)
	if not (region and region.IsVisible and region.GetAlpha) then return false end
	local up, alpha = region:IsVisible(), region:GetAlpha()
	if issecretvalue(up) or issecretvalue(alpha) then return true end
	return up and alpha > H.SEEN
end
-- Whether the game's end caps are really visible. Checked after leaving (ns.Left), so there are never two pairs.
local function GameCaps()
	local caps = MainActionBar.EndCaps
	local left = caps and caps.LeftEndCap
	if not (left and left.Texture) then return false end
	return Seen(caps) and Seen(left) and Seen(left.Texture)
end

-- The game's end cap whose place ours should take, or nil to use the bar's end instead. It counts if the player moved
-- it, or it's level with the main bar. (The right one follows the bags, which may be elsewhere.)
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

-- Edit Mode's "Hide Bar Art" for the main bar. The game hides its end caps with it.
local function BarArtHidden()
	local hidden = MainActionBar and rawget(MainActionBar, "hideBarArt")
	if issecretvalue(hidden) then return false end
	return hidden == true
end
-- Whether the layout shows gryphons. Ignores the switch of each end (H.EndOn).
function H.EndsWanted()
	if ns.Layout.IsActive() then return ns.Gryphons() end
	return not ns.Layout.CapsHidden() and not BarArtHidden()
end

-- side: the direction away from the bar (-1 left, 1 right)
-- held: the offset during a drag { out, up }. from: the offset it started at
-- piece: its Edit Mode piece
-- making: guards EndPieces, because creating a piece calls Gryphons again
H.ENDS = {
	left = { id = "shydock.ends.left", title = "Left bar end", key = "left", side = -1 },
	right = { id = "shydock.ends.right", title = "Right bar end", key = "right", side = 1 },
	making = false,
}
local Gryphons
local function Round(v) return math.floor(v + 0.5) end
-- How far the player moved an end ("left" or "right"): out from the bar, and up.
function H.EndOffsets(key)
	local E = H.ENDS[key]
	if E.held then return E.held[1], E.held[2] end
	local saved = E.piece and Shy.HUD.Entry(E.piece)
	return saved and saved.out or 0, saved and saved.up or 0
end
-- Whether one end is switched on.
function H.EndOn(key)
	local E = H.ENDS[key]
	local saved = E.piece and Shy.HUD.Entry(E.piece)
	return not (saved and saved.off)
end
function H.EndWanted(key) return H.EndsWanted() and H.EndOn(key) end
-- `done`: false during a drag, true when it's dropped, "nudge" for an arrow key. dx and dy are in screen units.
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
-- Turning an end on also turns on the gryphons setting, which would otherwise keep it hidden.
local function SwitchEnd(E, on)
	on = on and true or false
	local saved = Shy.HUD.Entry(E.piece, true)
	saved.off = (not on) or nil
	if on and ns.Layout.IsActive() and not ns.Gryphons() then Shy.Settings.Change("Dock", "gryphons", true) end
	Gryphons()
	local undo = Shy.HUD.Undo
	if undo and undo.Note then undo.Note(E.piece, on and "switched on" or "switched off") end
end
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
-- Whether the gryphons can't be shown, so Edit Mode doesn't offer them: on the gamepad screen, or when your own layout
-- hides the end caps or the bar art.
function H.EndsAway()
	if Shy.PadScreen ~= nil and Shy.PadScreen.Away("ends") then return true end
	return not ns.Layout.IsActive() and not H.EndsWanted()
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

-- Creates, shows, places and colors the gryphons. Safe to call at any time.
function Gryphons()
	EndPieces()
	if not gryphons then
		gryphons = CreateFrame("Frame", nil, UIParent)
		H.caps = gryphons   -- Drawers.lua fades them with the bars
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
	-- Hidden again every time, because a theme change or Edit Mode can bring them back.
	local caps, ours = MainActionBar.EndCaps, not ns.Left()
	if ours and caps and caps.LeftEndCap and caps.RightEndCap then
		kit:Hide(caps.LeftEndCap.Texture)
		kit:Hide(caps.RightEndCap.Texture)
	end
	local wanted
	if ours and ns.Layout.IsActive() then
		-- capsOff: the screen is too narrow for them.
		local g = ns.Layout.Plan()
		wanted = ns.Gryphons() and not (g and g.capsOff)
	else
		wanted = not ns.Layout.CapsHidden() and not BarArtHidden()
	end
	local main = Main()
	local show = wanted and not H.EndsAway() and main ~= nil and main:IsShown() and (ours or not GameCaps())
	-- `each`: which ends show. `hung`: the housing they're anchored to, if they follow it by themselves (SHY_HOUSINGS).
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
	-- What they're anchored to, in order: the slab, the game's end cap, the housing, or the main bar itself.
	-- `into`: how far they overlap the bar.
	local k = Console.GryphonK()
	local into = Console.GryphonIn(k)
	local housed = ns.Housed()
	local art = housing
	if H.Grouped() then
		local group = H.Group()
		art = group and group.frame or nil
		if not art then housed = false end   -- not drawn yet
	end
	local stone, texel
	if ns.Slab then stone, texel = ns.Slab.Frame() end
	local CAP = stone and UI.LookSays("slab").CAP
	-- On the game's layouts the bottom row has a housing from H.GAME_SETS.
	local strip = ns.Layout.OnGame() and not Shy.Slot.GameBar(Shy.Theme.Look()) and H.sets[1]
	if stone then
		strip = nil
	elseif strip and strip.frame:IsShown() then
		art, housed = strip.frame, true
	else
		strip = nil
	end
	-- `game`: use the end caps' place.
	local game = (not housed or ns.Layout.OnGame()) and not ns.Layout.IsActive() and caps ~= nil and not strip and not stone
	if H.Grouped() and housed and not strip and not game and not stone then gryphons.hung = art end
	-- White means the art's original colors.
	local color = (UI.LookGameArt() and (UI.NativeMetal and UI.NativeMetal() or WHITE)) or (ns.Left() and WHITE)
		or Shy.Theme.Accent
	-- A look can set different art for them (`ends`), one per faction.
	local ends = UI.LookSays("ends")
	local side = UnitFactionGroup("player")
	local faction = ends and not issecretvalue(side) and ends[side or ""]
	if ends then into = ends.into * k end
	for key, s in pairs(gryphons.sides) do
		local t, def = s.t, s.def
		local out, up = H.EndOffsets(key)
		local cap = game and Cap(caps, def)
		Shy.Slot.GameWear(t, faction and faction[key] or def.atlas)
		t:ClearAllPoints()
		t:SetSize((ends or GRYPHON).w * k, (ends or GRYPHON).h * k)
		if stone then
			t:SetSize(CAP.w * texel, CAP.h * texel)
			t:SetPoint("BOTTOM" .. def.point, stone, "BOTTOM" .. def.to, def.x * (CAP.into * texel - out), up)
		elseif cap and ends then
			-- The look's art isn't the end cap's size, so it's lined up by the inner bottom corner.
			t:SetPoint("BOTTOM" .. def.point, cap, "BOTTOM" .. def.point, -def.x * (out + (GRYPHON.toes - ends.into) * k), up)
		elseif cap and out == 0 and up == 0 then
			t:SetAllPoints(cap)
		elseif cap then
			t:SetPoint("TOPLEFT", cap, "TOPLEFT", -def.x * out, up)
			t:SetPoint("BOTTOMRIGHT", cap, "BOTTOMRIGHT", -def.x * out, up)
		elseif housed then
			-- On an Edit Mode layout you made, the menu and bags can stand right beside the bar's housing.
			local past = (strip or ns.Layout.IsActive()) and 0 or H.PastEnd(art, key)
			t:SetPoint("BOTTOM" .. def.point, art, "BOTTOM" .. def.to, def.x * (into + Console.PAD - out - past), up)
		else
			t:SetPoint("BOTTOM" .. def.point, main, "BOTTOM" .. def.to, def.x * (into - out), up - GRYPHON.art)
		end
		t:SetDesaturated(color ~= WHITE)
		-- The gryphons' frame has no size, so a gradient needs the bar to run across.
		Shy.Theme.Along(t, main)
		UI.Tint(t, color)
	end
	-- The Edit Mode pieces cover their gryphon, so you can click it.
	for key, s in pairs(gryphons.sides) do
		local piece = H.ENDS[key].piece
		if piece then
			piece:ClearAllPoints()
			piece:SetAllPoints(s.t)
		end
	end
end
-- Only the color. Use the same colors as Gryphons.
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

-- Whether at least one gryphon shows.
function H.GryphonsShown() return gryphons ~= nil and gryphons:IsShown() == true end

-- Returns a gryphon's left, bottom, right and top in UIParent units, or nil if it's hidden. `side`: 1 right, -1 left.
function H.GryphonRect(side)
	if not (gryphons and gryphons:IsShown()) then return nil end
	local s = gryphons.sides[side > 0 and "right" or "left"]
	if not (s and s.t:IsShown()) then return nil end
	local l, b, w, tall = s.t:GetRect()
	if not (l and b and w and tall) or issecretvalue(l) or issecretvalue(b) then return nil end
	return l, b, l + w, b + tall
end
-- Edit Mode and layout changes bring the game's end caps back. A frame later, so the game is done.
local function Recheck() if gryphons then RunNextFrame(Gryphons) end end
EventRegistry:RegisterCallback("EditMode.Enter", Recheck, H)
EventRegistry:RegisterCallback("EditMode.Exit", Recheck, H)
local layouts = CreateFrame("Frame")
layouts:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
layouts:SetScript("OnEvent", Recheck)

---------------------------------------------------------------------------
-- The game's bar art, hidden behind the housing
---------------------------------------------------------------------------

-- Each is a frame's name, then the parts of it to hide.
local GAME_BANDS = { { "MainActionBar", "BorderArt" }, { "MicroMenu", "BorderArt", "BackgroundArt" },
	{ "BagsBar", "BorderArt" } }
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

-- Runs inside kit:Repaint, which restores anything it doesn't hide again.
local function Under(on)
	if on then
		local caps = MainActionBar.EndCaps
		kit:Hide(caps.LeftEndCap.Texture)
		kit:Hide(caps.RightEndCap.Texture)
		-- The menu and bags keep their art when nothing of ours is drawn behind them: in a look that uses the game's art,
		-- and with the game's bars on a layout that isn't ours.
		local keep = UI.LookGameArt() or not (ns.Layout.IsActive() or H.Grouped())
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

---------------------------------------------------------------------------
-- Other housings
---------------------------------------------------------------------------

-- The game's bars that aren't in the block or in a rack get one housing each.
local LONE = { "bar2", "bar3", "bar6", "bar7", "bar8" }
H.lone = {}   -- bar id -> its housing
local none = {}
local RACK_KEYS = { "right", "left" }
-- Returns { the bar's frame } if it needs a separate housing, or an empty list.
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

-- With ShyBars' bars on one of the game's layouts, housings go where the game has its bar art. Each set is a list
-- of bar ids and frame names that share a housing:
--   1  the bottom row: the main bar, and whatever else touches it (as in Classic)
--   2  the two side bars
--   3  the menu and bags, when they're away from the main bar (as in Modern)
-- Bars 2 and 3 and the pet bar get none. If the look's action buttons use the game's art, the main bar and XP bar
-- (MAIN_ART) keep the game's background too.
H.GAME_SETS = { { "bar1", "MicroMenuContainer", "BagsBar", "xp" }, { "bar4", "bar5" }, { "MicroMenuContainer", "BagsBar" } }
H.STRIP, H.APART = 1, 3
H.MAIN_ART = { bar1 = true, xp = true }
H.JOIN = 12   -- pieces up to this far apart count as touching (UIParent units)
H.sets = {}   -- index in H.GAME_SETS -> its housing
-- Whether a frame is on screen. One hidden by a roleset isn't, whatever IsVisible says (see Block).
local function Showing(frame)
	if frame and frame:IsRolesetFiltered() then return false end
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
-- Whether this is an Edit Mode layout you made, with ShyBars' bars on it. Shy.Housings.Groups houses the bars there. The
-- menu and bags join the main bar's housing if they touch it (H.row), and share one of set 3 if they don't.
local function OwnLayout()
	return H.Grouped() and not ns.Layout.IsActive() and not ns.Layout.OnGame()
end
-- Fills `strip` (set 1) and `apart` (set 3) with the frames that belong in them now. On a layout you made, the XP bar
-- counts for neither, because it has a housing of Shy.Housings.Groups.
local strip, apart, pool = {}, {}, {}
local function Strips()
	wipe(strip)
	wipe(apart)
	wipe(pool)
	local own = OwnLayout()
	local gameArt = not own and Shy.Slot.GameBar(Shy.Theme.Look()) ~= nil
	for _, name in ipairs(H.GAME_SETS[H.STRIP]) do
		local frame
		if name == "xp" and own then
			frame = nil
		elseif name == "xp" then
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
	-- The XP bar never gets a housing by itself.
	if UI.LookGameArt() then return end
	for _, frame in ipairs(pool) do
		local box = Shy.HUD.Docks.Piece("xp")
		if frame ~= (box and (box.foreign or box)) then apart[#apart + 1] = frame end
	end
end

-- How far the menu and bags reach past `art` on one side ("left" or "right"), in UIParent units, if they touch the main
-- bar directly or through each other. 0 if they don't, or if a position is secret. The XP bar doesn't count: it can be as
-- wide as the screen.
function H.PastEnd(art, key)
	local left, _, right = UI.ScreenRect(art)
	local bar, menu, bags = Frame("bar1"), rawget(_G, "MicroMenuContainer"), rawget(_G, "BagsBar")
	if not left or not Showing(bar) then return 0 end
	local function Box(frame)
		if not Showing(frame) then return nil end
		local l, b, r, t = UI.ScreenRect(frame)
		return l and { l = l, b = b, r = r, t = t } or nil
	end
	local function Touch(a, b)
		return a ~= nil and b ~= nil and math.max(a.l - b.r, b.l - a.r) <= H.JOIN and math.max(a.b - b.t, b.b - a.t) <= H.JOIN
	end
	bar, menu, bags = Box(bar), Box(menu), Box(bags)
	local menuIn, bagsIn = Touch(menu, bar), Touch(bags, bar)
	if Touch(menu, bags) and (menuIn or bagsIn) then menuIn, bagsIn = true, true end
	local past = 0
	local function Count(box)
		if key == "right" and (box.l + box.r) / 2 > right then past = math.max(past, box.r - right) end
		if key == "left" and (box.l + box.r) / 2 < left then past = math.max(past, left - box.l) end
	end
	if menuIn then Count(menu) end
	if bagsIn then Count(bags) end
	return past
end

-- The game's micro buttons are shorter than action buttons and sit off the main bar's center line. On a shared
-- background that shows, so the menu is moved inside its container until the centers match. The container stays where it
-- is, because the main bar and the bags are anchored to it.
local LEVEL_MOST = 10   -- UIParent units. Farther off, the menu isn't in one row with the bar
local centers = {}      -- "strip" or "slab" -> the center line that background wants, in UIParent units
local function Level()
	local menu, box = rawget(_G, "MicroMenu"), rawget(_G, "MicroMenuContainer")
	-- A vehicle bar or pet battle gives the menu another parent for a while.
	if not (menu and box) or menu:GetParent() ~= box then return end
	if InCombatLockdown() and menu:IsProtected() then return end
	local point, to, toPoint, x, was = menu:GetPoint(1)
	if to ~= box then return end
	local offset, y = 0, centers.slab or centers.strip
	if y then
		local left, bottom, _, top = UI.ScreenRect(box, true)
		if left == false then return end   -- secret
		local off = left and y - (bottom + top) / 2 or 0
		if math.abs(off) <= LEVEL_MOST then
			offset = off * UIParent:GetEffectiveScale() / menu:GetEffectiveScale()
		end
	end
	if math.abs(offset - was) > 0.01 then menu:SetPoint(point, box, toPoint, x, offset) end
end
-- `y`: the center line for the menu in UIParent units, or nil if `who` has no background behind it.
function H.LevelMenu(who, y)
	centers[who] = y
	Level()
end

local function StripCenter()
	local menu = rawget(_G, "MicroMenuContainer")
	for i = 2, #strip do   -- the main bar is first
		if strip[i] == menu then
			local left, bottom, _, top = UI.ScreenRect(strip[1])
			if left == false then return centers.strip end   -- secret, so keep the last one
			return left and (bottom + top) / 2 or nil
		end
	end
	return nil
end

-- On an Edit Mode layout you made: the bounds of the menu and bags in one row with the main bar, in UIParent units.
-- Empty if neither is. The same in every look: housings aren't measured in combat, so bounds that depended on the look
-- would be wrong after a theme change there.
H.row = {}
local function Row()
	local l, b, r, t = nil, nil, nil, nil
	for i = 2, #strip do   -- the main bar is first
		local fl, fb, fr, ft = UI.ScreenRect(strip[i])
		if fl == false then return end   -- secret, so keep the last bounds
		if fl then
			l, b, r, t = math.min(l or fl, fl), math.min(b or fb, fb), math.max(r or fr, fr), math.max(t or ft, ft)
		end
	end
	local row = H.row
	if row[1] == l and row[2] == b and row[3] == r and row[4] == t then return end
	row[1], row[2], row[3], row[4] = l, b, r, t
	Shy.Housings.Groups.Soon()
end
grouped.more = function(root)
	if root.id ~= "shybars.bar1" or not OwnLayout() then return nil end
	return H.row[1], H.row[2], H.row[3], H.row[4]
end

local function SetFrames(set, list)
	wipe(list)
	if OwnLayout() then
		if set == H.GAME_SETS[H.STRIP] then
			Strips()
			Row()
			H.LevelMenu("strip", H.row[1] and StripCenter() or nil)
		elseif set == H.GAME_SETS[H.APART] then
			Strips()
			for _, frame in ipairs(apart) do list[#list + 1] = frame end
		end
		return list
	end
	if not (H.Grouped() and ns.Layout.OnGame()) then
		if set == H.GAME_SETS[H.STRIP] then H.LevelMenu("strip", nil) end
		return list
	end
	if set == H.GAME_SETS[H.STRIP] or set == H.GAME_SETS[H.APART] then
		Strips()
		if set == H.GAME_SETS[H.STRIP] then H.LevelMenu("strip", StripCenter()) end
		for _, frame in ipairs(set == H.GAME_SETS[H.STRIP] and strip or apart) do list[#list + 1] = frame end
		return list
	end
	for _, name in ipairs(set) do
		local frame = Frame(name) or (not name:find("^bar%d$") and rawget(_G, name)) or nil
		if Showing(frame) then list[#list + 1] = frame end
	end
	return list
end

-- Whether a set still counts as housed while its pieces are briefly hidden, so what's docked to it stays put.
local function SetStays(set)
	if OwnLayout() then return set == H.GAME_SETS[H.APART] and not UI.LookGameArt() end
	if not (H.Grouped() and ns.Layout.OnGame()) then return false end
	if set == H.GAME_SETS[H.STRIP] then return Shy.Slot.GameBar(Shy.Theme.Look()) == nil end
	if set == H.GAME_SETS[H.APART] then return not UI.LookGameArt() end
	return true
end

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
	-- Other housings stop at the edge of this one instead of overlapping it.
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
		if h.frame.shyLook then UI.SetFill(h.frame, ns.Graphite) end   -- no shyLook: not built yet
	end
	for _, h in pairs(H.sets) do
		if h.frame.shyLook then UI.SetFill(h.frame, ns.Graphite) end
	end
	if not on then Draw() end   -- when on, Measure draws it
	UI.SetFill(housing, ns.Graphite)
	kit:Repaint(Under, on)
	Gryphons()
	H.Measure()
	if Shy.Housings and Shy.Housings.Touch then Shy.Housings.Touch() end
end

-- For a theme change that only changes colors. Measures and moves nothing.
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
	-- The game brings the dividers back whenever the bar changes.
	if MainActionBar and MainActionBar.UpdateDividers then
		hooksecurefunc(MainActionBar, "UpdateDividers", function() if ns.Housed() then Dividers() end end)
	end
	-- The game anchors the menu to its container again at every layout.
	if rawget(_G, "MicroMenu") and MicroMenu.AnchorToMenuContainer then
		hooksecurefunc(MicroMenu, "AnchorToMenuContainer", Level)
	end
	dock = CreateFrame("Frame", "ShyDockHousing", UIParent)
	-- Below the bars (MEDIUM) and above the chat window, which is also LOW and raises itself on a click.
	if Shy.Layers then
		Shy.Layers.Put(dock, "floor", Console.HOUSING_LEVEL)
	else
		dock:SetFrameStrata("LOW")
		dock:SetFrameLevel(Console.HOUSING_LEVEL)
	end
	dock:EnableMouse(false)
	dock:Hide()
	H.dock = dock
	-- The game's XP and reputation bars have a fixed strata of LOW, under a container at MEDIUM. At their level from the
	-- XML, a housing covers their fill and background but not the container's border.
	local tracks = rawget(_G, "StatusTrackingBarManager")
	for _, container in ipairs(tracks and tracks.barContainers or {}) do
		for _, bar in pairs(container.bars) do bar:SetFrameLevel(Console.HOUSING_LEVEL + 1) end
	end

	housing = CreateFrame("Frame", nil, dock)
	housing:SetAllPoints()
	housing:EnableMouse(false)
	local make = { cap = true, bars = true, facets = false, line = false, brackets = Console.BRACKETS }
	UI.Panel(housing, make)
	H.art = housing
	H.house = Shy.Housings and Shy.Housings.New({ frame = housing, make = make, fill = ns.Graphite, key = H.Key() })
	-- What pieces dock to (see Fit). Draws nothing.
	H.span = CreateFrame("Frame", nil, dock)
	H.span:SetAllPoints()
	H.span:EnableMouse(false)

	H.Lone()
	if ns.Slab then ns.Slab.Start() end

	driver = CreateFrame("Frame")
	for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
	Shy.Entered(driver)
	driver:SetScript("OnEvent", function(_, event)
		-- Entering combat only matters if a bar shows or hides because of it.
		if event == "PLAYER_REGEN_DISABLED" and not Shy.Bars.Provided() and not ns.Layout.FightShows(Names(BARS)) then
			return
		end
		H.Touch()
	end)

	hooksecurefunc("MultiActionBar_Update", H.Touch)   -- a bar turned on or off
	Shy:On("SHY_BARS", function(what)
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
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		H.Measure()
		if H.Grouped() then return end
		driver:SetScript("OnUpdate", function() H.Measure(true) end)
	end, H)
	if Shy.Housings and Shy.Housings.Groups then
		Shy.Housings.Groups.Want(Want)
		-- Gryphons still anchored to the same housing have already moved with it. If the main bar was hidden they still
		-- need an update, even though its housing may stay for the other bars.
		Shy:On("SHY_HOUSINGS", function()
			if not H.Grouped() then return end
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
	-- `foreign` is a Blizzard frame dragged by our mover, which doesn't open the game's Edit Mode. The minimap can't
	-- affect the housing.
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
