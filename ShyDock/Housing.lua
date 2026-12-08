-- The housing: a frame behind the bottom action bars.
--
-- The bars are protected, so the housing is never anchored to them (it would
-- become protected in combat): it reads their rectangles and is placed by
-- coordinates. A rect can be secret; then the last good one is kept.
-- Only bars forming one block with the main bar are wrapped. Until the console's
-- layout is in use that block is the game's own row: bars side by side, the menu
-- and the bags beside them. Bars lay out a frame late, so each trigger measures
-- next frame and again after SETTLE; in Edit Mode it measures every frame.
--
-- API:
--   Shy.addons.Dock:HousingRect() -> left, bottom, width, height  (UIParent units; nil with no bottom bar)
--   Shy.addons.Dock:Roof() -> y    top of the wings while the console layout is active, or of the flanks'
--                                  racks; else nil (the other corner layouts have nothing beside the bars)
--   Shy.addons.Dock:WingEdges() -> x, x   inner edges of the left and right wings (or racks), from the screen's center
--   Shy.addons.Dock:Seam() -> the gap between any two pieces
--   Shy.addons.Dock:Reach() -> how far a housing reaches past its bar's sides
--   Shy.addons.Dock:UnderSpan() -> left, right, top   the room kept under the floor (ShyXP's bars), UIParent units
--   Shy.addons.Dock:UnderNest(tall) -> left, right, top, gap   ShyXP's strip, `tall` units, taken into the housing's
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

-- The side bars count only where they are stacked with the others (the stack layout).
local BARS = { "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft" }
local MAIN = { "MainActionBar" }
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

local function AnySecret(...)
	for i = 1, select("#", ...) do
		if issecretvalue((select(i, ...))) then return true end
	end
	return false
end

-- { left, bottom, right, top } in UIParent units, nil when off screen; second result true when secret.
local function Rect(bar, originX, originY, scale)
	local visible = bar:IsVisible()
	if issecretvalue(visible) then return nil, true end
	if not visible then return end
	local left, bottom, width, height = bar:GetScaledRect()
	if left == nil then return end
	if AnySecret(left, bottom, width, height) then return nil, true end
	return {
		(left - originX) / scale, (bottom - originY) / scale,
		(left + width - originX) / scale, (bottom + height - originY) / scale,
	}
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
	local originX, originY = UIParent:GetScaledRect()
	local scale = UIParent:GetEffectiveScale()
	local rects = {}
	for i, name in ipairs(main and MAIN or BARS) do
		local side = i > #Console.ORDER
		local rect, secret = nil, false
		if not (loose and side) then rect, secret = Rect(_G[name], originX, originY, scale) end
		if secret then return false end
		if rect then
			rect.main = i == 1
			rect.side = side   -- a side bar: beside the block it is a rack of its own, never one of its rows
			rect.frame = _G[name]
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
				local rect, secret = Rect(frame, originX, originY, scale)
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

local function Head()
	if InCombatLockdown() then return end
	local L = ns.Layout
	local active = L.IsActive()
	local g = active and L.Plan() or nil
	head = g and L.Plates() > 0 and g.head or nil
	alone = g ~= nil and g.role ~= nil and g.role.reveal == true
	loose = not active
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

-- The frame round the bars, reaching H.foot under the housing's foot (the strip nestled there): the bars and the strip
-- its content as one, the same rim under the strip as under the bars.
local function Fit()
	if not H.keep then return end
	local foot = H.foot or 0
	if foot ~= H.reached then
		H.reached = foot
		housing:ClearAllPoints()
		housing:SetPoint("TOPLEFT", dock, "TOPLEFT")
		housing:SetPoint("BOTTOMRIGHT", dock, "BOTTOMRIGHT", 0, -foot)
	end
	-- What the screen's pieces stand against (H.Told): the frame, and the strip under it where it stands apart
	-- (H.apart: from the housing's foot to the strip's). A piece docked under the bars is under them both.
	local down = foot + (H.apart or 0)
	if down ~= H.spanned then
		H.spanned = down
		H.span:ClearAllPoints()
		H.span:SetPoint("TOPLEFT", dock, "TOPLEFT")
		H.span:SetPoint("BOTTOMRIGHT", dock, "BOTTOMRIGHT", 0, -down)
	end
	UI.LookContent(housing.shyLook, H.keep)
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
	dock:Show()
	H.Told()
	Tell(changed, following)
end

-- The minimal layout's reveal (Drawers.lua): the housing grows up over bars 2 and 3 as they fade in, `level` of the
-- way to `top` (the rows' housing's top, UIParent units), and back down as they fade out: one frame round the bars,
-- never a second one over it. Called bare, it stands as last told (the housing measured anew).
local grow = { top = nil, level = 0 }
function H.Grow(top, level)
	if level ~= nil then grow.top, grow.level = top, level end
	local rect = H.rect
	if not rect then return end
	local reach = grow.top and math.max(0, grow.top - rect[4]) * grow.level or 0
	local tall = rect[4] - rect[2] + reach
	if math.abs(dock:GetHeight() - tall) > Console.SAME then dock:SetHeight(tall) end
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
	-- (Racks beside the bars: the flanks', and the open one's where the screen has no room for its shelves.)
	if g.rack.kind == "flank" then return (g.rack.left or g.rack.right) and g.rack.top or nil end
	return nil
end

-- The room kept under the floor (ShyXP's bars): its left and right edges, the main housing's as it stands on the
-- screen (H.rect: as wide as the bars, whatever size Edit Mode gives them; never under the side bars, the gryphons or
-- the corners), and its top, a seam under the floor, in UIParent units from its bottom left. The
-- top is read off the housing where it stands, by as far as the layout in use was written (Layout.lua, L.Drop); a
-- shelf under it while the bars are framed in another layout (the starter, the plate alone, yours). nil while the
-- housing is not on screen, or no room is left under it there (the bars on the screen's foot).
-- (The map in the floor's middle, the bars a block left of it: the room runs under the whole deck, the block and
-- its mirror.)
local function SpanRight(rect)
	local board = ns.Layout.IsActive() and Console.ROLE[ns.Layout.Style()]
	return board and board.map == "mid" and UIParent:GetWidth() - rect[1] or rect[3]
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
	end
	if not left then return nil end
	return left, right, top, gap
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
	local _, barBottom, _, barTall = MainActionBar:GetScaledRect()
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

local function Gryphons()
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
		wanted = ns.Gryphons()
	else
		wanted = not ns.Layout.CapsHidden()
	end
	local show = wanted and MainActionBar:IsShown() and (ours or not GameCaps())
	gryphons:SetShown(show and true or false)
	if not show then return end
	-- As big as the game draws them (Console.GryphonK); their feet on the foot of the bars' background: the housing's
	-- frame while it stands (under the strip nestled in its foot, as the game's stood beside its XP bar), else the game's
	-- own bar art's. In over the bars' end until their toes almost meet the buttons
	-- (Console.GryphonIn).
	local k = Console.GryphonK()
	local into = Console.GryphonIn(k)
	local housed = ns.Housed()
	-- On the game's own bars, just where its end caps stand (the right one past the bags, as Edit Mode has it). A layout
	-- of ours moves the bags away from the bar, so there they keep to the main bar's ends.
	local game = not housed and not ns.Layout.IsActive() and caps ~= nil
	-- In the theme's color: your accent, its gradient across each one where one is worn. The game's own look's color is
	-- its metal (UI.NativeMetal: your color at full strength).
	-- (Standing in for the game's after you went back to its UI: the game's own colors.)
	local color = (UI.LookGameArt() and (UI.NativeMetal and UI.NativeMetal() or WHITE)) or (ns.Left() and WHITE)
		or Shy.Theme.Accent
	for _, s in pairs(gryphons.sides) do
		local t, def = s.t, s.def
		local cap = game and Cap(caps, def)
		t:ClearAllPoints()
		t:SetSize(GRYPHON.w * k, GRYPHON.h * k)
		if housed then
			t:SetPoint("BOTTOM" .. def.point, housing, "BOTTOM" .. def.to, def.x * (into + Console.PAD), 0)
		elseif cap then
			t:SetAllPoints(cap)
		else
			t:SetPoint("BOTTOM" .. def.point, MainActionBar, "BOTTOM" .. def.to, def.x * into, -GRYPHON.art)
		end
		t:SetDesaturated(color ~= WHITE)
		UI.Tint(t, color)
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
	if not s then return nil end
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
local function Dividers()
	local bar = MainActionBar
	for _, key in ipairs({ "HorizontalDividersPool", "VerticalDividersPool" }) do
		local pool = Part(bar, key)
		if pool and pool.EnumerateActive then
			for divider in pool:EnumerateActive() do kit:Hide(divider) end
		end
	end
end

-- The game's gryphons and bands hidden under the housing through a kit, so they can be restored; ours stand in.
local function Under(on)
	if on then
		local caps = MainActionBar.EndCaps
		kit:Hide(caps.LeftEndCap.Texture)
		kit:Hide(caps.RightEndCap.Texture)
		for _, band in ipairs(GAME_BANDS) do
			local frame = _G[band[1]]
			for i = 2, #band do
				local region = Part(frame, band[i])
				if region then kit:Hide(region) end
			end
		end
		Dividers()
	end
end

function H.Apply()
	local on = ns.Housed()
	housing:SetShown(on)
	UI.SetFill(housing, ns.Graphite)
	kit:Repaint(Under, on)   -- (over what it hides: only what it leaves alone comes back)
	Gryphons()
	H.Measure()
end

-- Another color in the same look: painted again, nothing measured.
function H.Recolor()
	UI.SetFill(housing, ns.Graphite)
	kit:Repaint(Under, ns.Housed())
	Gryphons()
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
	UI.Panel(housing, { cap = true, bars = true, facets = false, line = false, brackets = Console.BRACKETS })
	H.art = housing
	-- (Nothing drawn: the housing's reach with the strip under it, for what docks to the bars.)
	H.span = CreateFrame("Frame", nil, dock)
	H.span:SetAllPoints()
	H.span:EnableMouse(false)

	driver = CreateFrame("Frame")
	for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
	Shy.Entered(driver)
	driver:SetScript("OnEvent", function(_, event)
		-- A fight beginning moves no bar unless one is shown in fights only (or out of them) in Edit Mode.
		if event == "PLAYER_REGEN_DISABLED" and not ns.Layout.FightShows(BARS) then return end
		H.Touch()
	end)

	hooksecurefunc("MultiActionBar_Update", H.Touch)   -- a bar turned on or off
	-- The XP bar showing or hiding restacks bars in their default positions.
	EventRegistry:RegisterCallback("EditModeManager.UpdateBottomActionBarPositions", H.Touch, H)
	EventRegistry:RegisterCallback("EditMode.SavedLayouts", H.Touch, H)
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		driver:SetScript("OnUpdate", function() H.Measure(true) end)
	end, H)
	Shy:On("SHY_HUD_LAYOUT", H.Touch)
	Shy:On("SHY_FRAMES", H.Touch)
	-- A Blizzard frame dragged in layout mode is followed as in Edit Mode. (Not the map: nothing of the housing stands
	-- by it.)
	Shy:On("SHY_HUD_MOVING", function(box)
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
