-- The racks: housings behind the side action bars, one at each wing's outer end
-- (in its other ways, a rack at each end of the housing; with the map between
-- the bars, one block round both, the first rack's: the plan's rack.joined).
--
-- Like the housing, a rack follows its bar by reading its rectangle: never
-- anchored to it (the bar is protected) and never drawn on it (a bar measures
-- its regions to lay out). With the console's layout in use it shows only while
-- the bar is in its slot; a bar the player moved elsewhere gets none. Until then
-- a side bar gets a rack wherever it stands (Loose).
--
-- A rack is a housing of ShyCore's (Shy.Housings): Rack.lua places it, and its drawer (Drawers.lua) tucks that very
-- frame toward the rack's host, so there is one frame behind a side bar and never a second one left over it. A bar
-- the player pulled off its dock keeps a rack round it where it stands (its drawer stands down meanwhile), so it can
-- always be seen and put back.
--
-- Docking. A rack stands beside its host. In most layouts that is the action bars.
-- In Bookends (the plan's kind "rack") it is the wing on its side (Console.Host: chat
-- at the left, the damage meter at the right). The tall bar belongs to that window: it
-- stays a seam past its outer end wherever you put the window, and goes with it as you
-- drag it. Where the screen has no room there it stands on the window's other side.
-- In Porch (Console.STANDS' "roofs") it lies along the window's roof the same way.
-- While a wing is dragged within REACH of its place beside the housing, the two edges
-- that will meet light up in the accent: the wing's inner edge and the housing's side.
-- Let go of there, the wing snaps into its place. R.Watch notices a wing that moved
-- with no event to say so.

local ADDON, ns = ...
local T = ns.T
local UI, Theme, Console = Shy.UI, Shy.Theme, ns.Console
local abs, floor, max, min = math.abs, math.floor, math.max, math.min

local R = {}
ns.Rack = R
R.LIGHT_LEVEL = 60   -- a rack's light, over its buttons (HIGH strata)

local SETTLE = 0.3
local SLACK = 3        -- a bar within this of its slot counts as in it
local REACH = Shy.HUD.FEEL.rejoin   -- a wing within this of its place beside the housing docks to it: every seat's reach
local LIGHT = 2        -- a lit edge: the piece's own border, this wide
local BRIGHT = 0.75    -- on the accent's ramp: between the accent (0.5) and its light (1)
local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
	"PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }

-- Layout.RackBar decides which bar each rack holds.
local RACKS = {
	{ key = "right", side = 1 },
	{ key = "left", side = -1 },
}
-- The console's wings: the game's frame, its Edit Mode system, and its art's reach in Shy.wings.
local WINGS = {
	[1] = { frame = "DamageMeter", system = "DamageMeter", wing = "meter" },
	[-1] = { frame = "ChatFrame1", system = "ChatFrame", wing = "chat" },
}

local SIDE_BARS = { "bar4", "bar5" }   -- Layout.RackBar's, by their id in Shy.Bars

-- A side bar's frame (ours or the game's), nil while there is none.
local function SideBar(id)
	local bar = Shy.Bars.Get(id)
	return bar and bar.frame or nil
end

-- The side bars' global names, for the game's own fight settings (Layout.FightShows).
local function SideNames()
	local names = {}
	for _, id in ipairs(SIDE_BARS) do
		local bar = Shy.Bars.Get(id)
		if bar and bar.name then names[#names + 1] = bar.name end
	end
	return names
end
local racks = {}    -- key -> frame
local housings = {} -- key -> its Shy.Housings housing (drawn on that frame)
local lights = {}   -- side -> { wing = frame, host = frame }: the lit edges
local driver, pending
local dragging = false   -- a piece of the game's is being dragged as one of Shy.HUD's

-- Docking

-- The game frame that is the wing on this side: chat at the left, the damage meter at the right.
function R.Wing(side) return rawget(_G, WINGS[side].frame) end
-- The side whose wing a game frame is, nil for none.
function R.WingSide(frame)
	for side, def in pairs(WINGS) do
		if frame ~= nil and rawget(_G, def.frame) == frame then return side end
	end
	return nil
end

-- The wing on this side as it stands: its window and its art's reach round it, as { left, bottom, right,
-- top } with x from the screen's centre. nil when it can't be seen (hidden, or its rectangle secret).
local function WingRect(side)
	local def = WINGS[side]
	local frame = rawget(_G, def.frame)
	if not frame then return nil end
	local left, bottom, right, top = Console.Rect(frame)
	if not left then return nil end
	local reach = Shy.wings[def.wing] or {}   -- { left, top, right, bottom }
	local half = UIParent:GetWidth() / 2
	-- Chat lifts from its foot while its edit box is open, inside its art, which stays where it is.
	bottom = bottom - Shy.HUD.Lifted(frame)
	return { left - (reach[1] or 0) - half, bottom - (reach[4] or 0), right + (reach[3] or 0) - half, top + (reach[2] or 0) }
end

-- A wing that can't be seen is taken to be where the console's setup put it unless the player moved it
-- since (in Edit Mode: the layout says; or by dragging it: Shy.HUD says).
local function Anchored(side)
	local def = WINGS[side]
	local system = Enum.EditModeSystem[def.system]
	if system == nil or not ns.Layout.InPlace(system) then return false end
	local frame = rawget(_G, def.frame)
	local box = frame and Shy.HUD.Adopted(frame)
	return not (box and ns.Placed(box))
end

-- The housing's side as what stands beside it sees it: past the gryphons' room (the plan's cap).
local function Side(g, side)
	local h, cap = g.housing, g.cap or 0
	return side > 0 and h.right + cap or h.left - cap
end

-- How far the wing stands from its place beside the housing: its inner end from a seam off the housing's
-- side, and its foot from the floor.
local function Off(g, side, wing)
	local inner = side > 0 and wing[1] or wing[3]
	local beside = Side(g, side) + side * Console.SEAM
	return abs(inner - beside), abs(wing[2] - g.floor)
end

-- Is the wing on this side docked: standing beside the housing? Returns that, and the wing's rectangle
-- when it can be seen.
function R.WingThere(g, side)
	local wing = WingRect(side)
	if not wing then return Anchored(side), nil end
	local across, up = Off(g, side, wing)
	return across <= REACH and up <= REACH, wing
end

-- Does the plan have a wing on this side for a rack to stand beside? (Only the console does.)
local function HasWing(g, side)
	if Console.CORNERS[g.style] then return false end
	local host, h = Console.Host(g, side), g.housing
	return not (host[1] == h.left and host[3] == h.right)
end

-- Where the rack on this side docks:
--   inner, bottom   its bar's inner edge as x from the screen's centre, and its bottom
--   host            { left, bottom, right, top } of what it stands beside (x from the centre)
--   home            true where the layout has it; false while its wing stands elsewhere or has another size
--   wing            true where its place is past a wing (Bookends): it docks to no bar
--   turned          true while it stands on the wing's other side (the wing at the screen's edge)
--   under           true while a bar of the roofs' stands under its window (the window at the screen's top)

-- Bookends' tall bar by its window as that stands now: a seam past its outer end, in the middle of its height, and
-- wholly on the screen.
local function Beyond(g, side, dock)
	local wing = WingRect(side)
	if not wing then return dock end   -- (out of sight: at its planned place)
	local plan, width, block = dock.host, g.rack.width, g.rack.block
	dock.host = wing
	local tall, outer = wing[4] - wing[2], side > 0 and wing[3] or wing[1]
	if abs(outer - (side > 0 and plan[3] or plan[1])) <= SLACK and abs(wing[2] - plan[2]) <= SLACK
		and abs(wing[4] - plan[4]) <= SLACK then
		return dock   -- (its window is at home: the plan's own place, to the pixel)
	end
	local edge = UIParent:GetWidth() / 2
	local inner = outer + side * (Console.SEAM + Console.PAD)
	if side * (inner - side * Console.PAD) + width > edge then
		-- No room past it: on its other side, the same seam off.
		local near = side > 0 and wing[1] or wing[3]
		inner = near - side * (Console.SEAM + width - Console.PAD)
		dock.turned = true
	end
	dock.inner = inner
	local bottom = wing[2] + Console.RIM + max(0, (tall - Console.RIM - Console.LIP - block) / 2)
	dock.bottom = max(Console.RIM, min(bottom, UIParent:GetHeight() - Console.LIP - block))
	dock.home = false
	return dock
end

-- Porch's side bar by its window as that stands now: along its roof in its middle, or under its foot where the screen
-- has no room over it.
local function Along(g, side, dock)
	local wing = WingRect(side)
	if not wing then return dock end   -- (out of sight: at its planned place)
	local plan, rack = dock.host, g.rack
	dock.host = wing
	local near = true
	for i = 1, Console.SIDES do near = near and abs(wing[i] - plan[i]) <= SLACK end
	if near then return dock end   -- (its window is at home: the plan's own place, to the pixel)
	local reach = max(0, UIParent:GetWidth() / 2 - rack.width / 2)
	local middle = max(-reach, min(reach, (wing[1] + wing[3]) / 2))
	dock.inner = middle - side * (rack.width / 2 - Console.PAD)
	dock.bottom = wing[4] + Console.SEAM + Console.RIM
	if dock.bottom + rack.block + Console.LIP > UIParent:GetHeight() then
		dock.bottom = max(Console.RIM, wing[2] - Console.SEAM - Console.LIP - rack.block)
		dock.under = true
	end
	dock.home = false
	return dock
end

function R.Dock(g, side)
	local slot = g.rack.slots[side]
	local past = g.rack.kind == "rack"
	if g.rack.by == "roofs" then
		local dock = { inner = slot[1], bottom = slot[2], host = Console.Host(g, side), home = true, wing = true }
		return (side < 0 or g.meter) and Along(g, side, dock) or dock
	end
	local dock = { inner = slot[1], bottom = slot[2], host = Console.Host(g, side), home = true, wing = past }
	-- (With no meter the plan has it past the bars, at its own height there.)
	if past and HasWing(g, side) then return Beyond(g, side, dock) end
	return dock
end

-- The lit edges: while the screen is being arranged (Edit Mode, or a piece dragged), a wing within reach
-- of its place but not in it yet shows that it will dock: its inner border and the housing's border on that
-- side turn a brighter accent. Each light lies inside its own piece's edge, so it is the border that
-- changes color, with the seam between the two left dark.
local function Arranging()
	return dragging or EditModeManagerFrame:IsEditModeActive()
end

-- `x` is the piece's edge; `inward` is the way into the piece from it (1 rightward, -1 leftward).
local function Edge(frame, x, inward, bottom, top)
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", inward > 0 and x or x - LIGHT, bottom)
	frame:SetSize(LIGHT, max(1, top - bottom))
	frame:Show()
end

local function Lights(g)
	local half = UIParent:GetWidth() / 2
	for _, side in ipairs({ 1, -1 }) do
		local pair = lights[side]
		local lit = false
		if pair and g and Arranging() and HasWing(g, side) then
			local there, wing = R.WingThere(g, side)
			if there and wing then
				local across, up = Off(g, side, wing)
				-- In its place already: nothing to say.
				if across > Console.HAIR or up > Console.HAIR then
					local h = g.housing
					Edge(pair.wing, half + (side > 0 and wing[1] or wing[3]), side, wing[2], wing[4])
					Edge(pair.host, half + (side > 0 and h.right or h.left), -side, h.bottom, h.top)
					lit = true
				end
			end
		end
		if pair and not lit then
			pair.wing:Hide()
			pair.host:Hide()
		end
	end
end

-- Whether the edges on this side are lit.
function R.Lit(side)
	local pair = lights[side]
	return pair ~= nil and pair.wing:IsShown() and pair.host:IsShown()
end

-- A wing let go of within reach of its place snaps into it: dragged as a piece of Shy.HUD's (its title, or
-- in layout mode) it is handed back to the layout, which has it there. (One moved in Edit Mode is Edit
-- Mode's to place: it docks where it was left.)
local function Seat(box)
	-- (Shift held: it stays exactly where you let go of it.)
	if not (box and box.foreign and ns.Layout.IsActive()) or Shy.HUD.Free() then return end
	local g = ns.Layout.Plan()
	for _, side in ipairs({ 1, -1 }) do
		local def = WINGS[side]
		local system = Enum.EditModeSystem[def.system]
		if box.foreign == rawget(_G, def.frame) and HasWing(g, side) and Shy.HUD.IsPlaced(box) then
			if R.WingThere(g, side) and system ~= nil and ns.Layout.InPlace(system) then Shy.HUD.Forget(box) end
		end
	end
end

-- A wing moved, came or went: nothing says so (the meter is dragged by its title at any time), so the
-- wings are looked at twice a second, and what follows them is told when one has changed.
-- The wings as last looked at: four whole numbers a side, or false for a wing not seen. Compared in place.
local watched
local SIDES = { 1, -1 }
function R.Watch()
	local first = watched == nil
	watched = watched or {}
	local changed = false
	for s, side in ipairs(SIDES) do
		local wing = WingRect(side)
		for i = 1, Console.SIDES do
			local v = wing and floor(wing[i] + 0.5) or false
			local at = (s - 1) * Console.SIDES + i
			if watched[at] ~= v then
				watched[at] = v
				changed = true
			end
		end
	end
	if first or not changed or not ns.Layout.IsActive() then return end
	-- (The side bars that stand by them go along at once, whatever moved them.)
	if ns.Bars then
		for _, side in ipairs(SIDES) do ns.Bars.Beside(R.plan, R.Wing(side)) end
	end
	R.Touch()
	ns.Arrange.Soon("wings sized")
end

-- The wings looked at the frame after anything that can move them is told (R.Start): a wing anchored anew (by the
-- game or by hand), shown, hidden or sized, a piece let go of, Edit Mode closed, the screen's size, a wing's art.
-- Never on a timer.
local look = { hooked = {}, along = setmetatable({}, { __mode = "k" }) }
local function Along(box)
	if box and box.foreign and ns.Bars then ns.Bars.Beside(R.plan, box.foreign) end
end
local function WatchAlong(box)
	if not box or look.along[box] then return end
	look.along[box] = true
	Shy:OnFor("SHY_HUD_DRAGGING", box, Along)
	Shy:OnFor("SHY_HUD_CARRIED", box, Along)
	Shy:OnFor("SHY_HUD_SIZING", box, Along)
end
local function Looked()
	look.due = nil
	for _, def in pairs(WINGS) do
		local frame = rawget(_G, def.frame)
		if frame and not look.hooked[frame] then
			look.hooked[frame] = true
			hooksecurefunc(frame, "SetPoint", R.Look)
			frame:HookScript("OnShow", R.Look)
			frame:HookScript("OnHide", R.Look)
			frame:HookScript("OnSizeChanged", R.Look)
		end
		-- (Brought back near its place it goes home from as far off as it lights up there.)
		local box = frame and Shy.HUD.Adopted(frame)
		if box then
			box.homeReach = REACH
			WatchAlong(box)
		end
	end
	R.Watch()
end
function R.Look()
	if look.due then return end
	look.due = true
	C_Timer.After(0, Looked)
end

-- For other addons: with both side bars on, does your console have a place for each?  -> left, right, how
-- left: the game's left side bar, at the console's left; right: its right one. nil with no console in use: a side
-- bar switched on stands where the game has it. So does one the console has no room for on this screen, and `how`
-- says what would give it a place: "gryphons" (the console without the game's gryphons has room), else "screen" (a
-- wider one).
function T:SideBars()
	local L = ns.Layout
	if not L.IsActive() then return nil end
	local g, now = L.Plan(nil, true, nil, L.KEYED)
	local left, right = g.rack.left == true, g.rack.right == true
	if left and right then return true, true end
	local how = "screen"
	if now.gryphons then
		local bare = {}
		for key, value in pairs(now) do bare[key] = value end
		bare.gryphons = false
		local rack = Console.Build(bare).rack
		if rack.left and rack.right then how = "gryphons" end
	end
	return left, right, how
end

-- The racks

-- The bars each rack's frame is round now, for its drawer: none while it is away.
local held = { right = {}, left = {} }
function R.Holds(key)
	return held[key]
end

-- The screen's pieces stand against the rack, not the bar in it (Shy.HUD.SetBlock).
local function Hold(def, bar, mate)
	local list = held[def.key]
	list[1], list[2] = bar, mate
	Shy.HUD.SetBlock(racks[def.key], list, R.TITLE)
end
R.TITLE = "the side bars"

local function Away(def)
	local rack = racks[def.key]
	rack.shyOff = nil
	if housings[def.key] then housings[def.key]:Away() else rack:Hide() end
	Hold(def)
end

-- Stand a rack at left, bottom, right, top with its buttons `keep` in from its sides (UI.LookContent's). `off`: round
-- a bar the player moved off its dock: its drawer stands down meanwhile.
local function Place(def, left, bottom, right, top, keep, off)
	local rack = R.Dressed(racks[def.key])
	rack.shyOff = off or nil
	local h = housings[def.key]
	if h then
		h:Place(left, bottom, right, top, keep)
		return
	end
	rack:ClearAllPoints()
	rack:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
	rack:SetSize(right - left, top - bottom)
	UI.LookContent(rack.shyLook, keep)
	rack:Show()
end

-- Is the rack standing (out or tucked by its drawer)? Its whole rectangle: left, bottom, right, top; nil while away.
-- The side bar's piece of ours on this side, and the housing behind its own group (a flyout's), while the bars stand
-- in the core's housings (Housing.Grouped).
local function Flyout(key)
	if not (ns.Housing.Grouped and ns.Housing.Grouped()) then return nil end
	for i, def in ipairs(RACKS) do
		if def.key == key then
			local box = Shy.HUD.Find("shybars." .. SIDE_BARS[i])
			local h = box and Shy.Housings.Groups.Of(box)
			return box, h and h.root == box and h or nil
		end
	end
	return nil
end
R.Flyout = Flyout

function R.Placed(key)
	local box, group = Flyout(key)
	if box then
		if not group then return nil end
		return group:Rect()
	end
	local h = housings[key]
	if h then return h:Rect() end
	local rack = racks[key]
	if not (rack and rack:IsShown()) then return nil end
	local l, b = rack:GetLeft(), rack:GetBottom()
	if l == nil or b == nil then return nil end
	return l, b, l + rack:GetWidth(), b + rack:GetHeight()
end

-- Its housing, for its drawer to slide (nil before the racks are made): the rack's, or the housing behind the side
-- bar's own group while the bars stand in the core's housings. One stand-in a side, so the drawer keeps one.
local wraps = {}
local Wrap = {}
Wrap.__index = Wrap
function Wrap:Now()
	local box, group = Flyout(self.key)
	if box then return group end
	return housings[self.key]
end
function Wrap:Out(side, k)
	local h = self:Now()
	if h then h:Out(side, k) end
end
function Wrap:Rect()
	local h = self:Now()
	if h then return h:Rect() end
	return nil
end
function R.Housing(key)
	if not housings[key] then return nil end
	local w = wraps[key]
	if not w then
		w = setmetatable({ key = key, frame = racks[key] }, Wrap)
		wraps[key] = w
	end
	return w
end

-- Round a bar where it stands, off its dock.
local function Stray(def, left, bottom, right, top, bar, mate)
	local l, b, r, t = Console.Wrap(left, bottom, right, top)
	Place(def, l, b, r, t, { Console.PAD, t - top, Console.PAD, bottom - b }, true)
	Hold(def, bar, mate)
end

-- The frame the plan has round this side's bar: its own rack, or the block the two bars share (the first's).
local function Planned(def, g)
	if not g.rack[def.key] then return nil end
	return g.rack.rects[def.side] or (g.rack.joined and g.rack.rects[RACKS[1].side]) or nil
end

-- The bar a rack is to hold, where it stands: left, bottom, right, top, the bar, and whether it is at its dock.
-- nil with none to hold; false while its rectangle is secret (what stands is kept).
local function Stands(def, g)
	local bar = ns.Housed() and ns.Layout.RackBar(def.side)
	if not bar then return nil end
	local left, bottom, right, top = Console.Rect(bar)
	if not left then return left end
	if not Planned(def, g) then return nil end   -- no room for a rack on this screen, or a row in the housing (Console.Build)
	local middle = UIParent:GetWidth() / 2
	local dock = R.Dock(g, def.side)
	local edge = def.side > 0 and left or right
	-- At its dock it is remembered there, for good (the character's). Off it, it keeps its frame while it stands
	-- where it last docked: the plan moved, not the bar (the map between the bars a little wider or narrower: the
	-- bars are fitted round it again when they can be).
	local docks = ns.char.docks
	local was = docks and docks[def.key]
	if abs(edge - middle - dock.inner) <= SLACK and abs(bottom - dock.bottom) <= SLACK then
		if not (was and was[3] == g.style and abs(was[1] - left) <= Console.HAIR and abs(was[2] - bottom) <= Console.HAIR) then
			docks = docks or {}
			docks[def.key] = { left, bottom, g.style }
			ns.char.docks = docks
		end
		return left, bottom, right, top, bar, true
	end
	if was and was[3] == g.style and abs(was[1] - left) <= SLACK and abs(was[2] - bottom) <= SLACK then
		return left, bottom, right, top, bar, false
	end
	return left, bottom, right, top, bar, "off"   -- the bar isn't at its dock: the player moved it (or it is on its way)
end

-- A rack's frame round what it holds. `left` to `right`: the bars' own, a pad out. `low` to `high`: the frame's foot
-- and top. `foot` to `head`: the buttons', its content (a look with a well sinks them, its rim round them).
local function Frame(def, left, low, right, high, foot, head)
	Place(def, left - Console.PAD, low, right + Console.PAD, high, { Console.PAD, high - head, Console.PAD, foot - low })
end

-- A side bar of ours docked beside the main bar: its rack round it where it stands, as tall as the housing, its
-- inner edge where the housing's is (the seam's middle: Housing.Meets). False when it isn't docked there.
local function Beside(def, left, bottom, right, top, bar)
	local main = Shy.Bars.Provided() and Shy.HUD.Find("shybars.bar1")
	local box = main and Shy.HUD.Find("shybars." .. SIDE_BARS[def.side > 0 and 1 or 2])
	local housed = ns.Housing.rect
	if not (box and housed and Shy.HUD.HostOf(box) == main) then return false end
	local l, b, r, t = Console.Wrap(left, bottom, right, top)
	if def.side > 0 then l = housed[3] else r = housed[1] end
	b, t = min(b, housed[2]), max(t, housed[4])
	Place(def, l, b, r, t, { left - l, t - top, r - right, bottom - b })
	Hold(def, bar)
	return true
end

local function Measure(def, g)
	local left, bottom, right, top, bar, home = Stands(def, g)
	if left == false then return end
	if not left then return Away(def) end
	if home == "off" then
		if Beside(def, left, bottom, right, top, bar) then return end
		return Stray(def, left, bottom, right, top, bar)
	end
	-- From the plan's foot to its top: the wings' in the console, the rack's own beside the housing in its
	-- other ways. Where the bar stands off the plan's row (the plan moved, the bar not yet: what is under the bars grew
	-- since the console was set up), the frame goes with the bar, round its buttons.
	local planned = g.rack.rects[def.side]
	-- (Along a roof it goes with its window: the frame as far from the plan's as the bar's place is.)
	local dock = R.Dock(g, def.side)
	local shift = home and dock.bottom - g.rack.slots[def.side][2] or bottom - dock.bottom
	Frame(def, left, planned[2] + shift, right, planned[4] + shift, bottom, top)
	Hold(def, bar)
end

-- The two bars in one block (the plan's rack.joined): one frame round both, the first rack's, and none for the
-- second. A bar is in it while it stands at its dock, or where it last docked. The frame is round those that are: a
-- rim under the lowest row and a lip over the highest.
local block = {}
local function Block(g)
	local first, second = RACKS[1], RACKS[2]
	local l, r, low, high, foot, head
	local n = 0
	local off   -- a bar moved off its dock: a rack round it where it stands, the second rack's (the first's with none docked)
	for _, def in ipairs(RACKS) do
		local left, bottom, right, top, bar, home = Stands(def, g)
		if left == false then return end
		if home == "off" then
			off = off or {}
			off[#off + 1] = { left, bottom, right, top, bar }
		elseif left then
			-- (At its dock a bar's row is the plan's; where it last docked, as it stands.)
			local b = home and g.rack.slots[def.side][2] or bottom
			local t = b + top - bottom
			l, r = min(l or left, left), max(r or right, right)
			low, high = min(low or b, b), max(high or t, t)
			foot, head = min(foot or bottom, bottom), max(head or top, top)
			n = n + 1
			block[n] = bar
		end
	end
	local spare = { second }
	if n == 0 then spare = { first, second } end
	for i, def in ipairs(spare) do
		local o = off and off[i]
		if o then Stray(def, o[1], o[2], o[3], o[4], o[5]) else Away(def) end
	end
	if n == 0 then return end
	Frame(first, l, low - Console.RIM, r, high + Console.LIP, foot, head)
	Hold(first, block[1], n > 1 and block[2] or nil)
end

-- Until the console's layout is in use the side bars stand as the game's layout or the player's own has them:
-- upright at the screen's edge, side by side. Each gets a rack round it where it stands, the two one rack while
-- they stand together. (They are never the housing's there: Housing.lua's Block.)
local TOGETHER = 12   -- side bars no further apart than this share a rack

local function Together(a, b)
	local across = min(a[3], b[3]) - max(a[1], b[1])
	local down = min(a[4], b[4]) - max(a[2], b[2])
	local aside = max(a[1] - b[3], b[1] - a[3], 0)
	local apart = max(a[2] - b[4], b[2] - a[4], 0)
	return (down > 0 and aside <= TOGETHER) or (across > 0 and apart <= TOGETHER)
end

local function Loose()
	local rects = {}
	local housed = ns.Housed() and ns.Housing.rect or nil
	if ns.Racked() then
		for _, id in ipairs(SIDE_BARS) do
			local bar = SideBar(id)
			local left, bottom, right, top
			if bar then left, bottom, right, top = Console.Rect(bar) end
			if left == false then return end   -- secret rect: keep the last position
			if left then rects[#rects + 1] = { left, bottom, right, top, bar = bar } end
		end
	end
	if #rects == 2 and Together(rects[1], rects[2]) then
		local a, b = rects[1], rects[2]
		rects = { { min(a[1], b[1]), min(a[2], b[2]), max(a[3], b[3]), max(a[4], b[4]), bar = a.bar, mate = b.bar } }
	end
	for i, def in ipairs(RACKS) do
		local rect = rects[i]
		if rect then
			local left, bottom, right, top = Console.Wrap(rect[1], rect[2], rect[3], rect[4])
			-- Beside the housing (a side bar laid down there) it is as tall as the housing: one line along
			-- the top, one along the foot.
			if housed and bottom < housed[4] and top > housed[2]
				and max(left - housed[3], housed[1] - right) <= 2 * Console.SEAM and abs(top - housed[4]) <= Console.LIP then
				bottom, top = housed[2], housed[4]
			end
			Place(def, left, bottom, right, top, { Console.PAD, top - rect[4], Console.PAD, rect[2] - bottom })
			Hold(def, rect.bar, rect.mate)
		else
			Away(def)
		end
	end
end

-- Bars of ours keep a rack each, bar 4 the right and bar 5 the left: each rack's housing is keyed by its bar. Not while
-- they stand in the housing behind their dock group: that one is keyed by its host.
local function Keys(grouped)
	for i, def in ipairs(RACKS) do
		local bar = not grouped and Shy.Bars.Provided() and Shy.Bars.Get(SIDE_BARS[i])
		if housings[def.key] then housings[def.key]:Key(bar and bar.rule or nil) end
	end
end

-- A side bar of ours at the plan's home beside its wing: it stands there undocked (Bars.lua's Docked).
local function AtHome(def)
	local g = R.plan
	if not (g and g.rack.kind == "rack" and g.rack.slots and g.rack.slots[def.side]) then return false end
	local bar = SideBar(SIDE_BARS[def.side > 0 and 1 or 2])
	if not bar then return false end
	local left, bottom, right = Console.Rect(bar)
	if not left then return false end
	local dock = R.Dock(g, def.side)
	local edge = (def.side > 0 and left or right) - UIParent:GetWidth() / 2
	return dock.wing and abs(edge - dock.inner) <= SLACK and abs(bottom - dock.bottom) <= SLACK
end

-- Bars of ours stand in the housing behind their dock group: the rack's own frame away, the flyout's housing standing
-- for it, its drawer's, round the side bar it holds. Off its dock (or its home beside the wing) the bar keeps its
-- housing and no drawer.
local function Flyouts()
	Keys(true)
	for _, def in ipairs(RACKS) do
		if racks[def.key] then
			local box, group = Flyout(def.key)
			Away(def)
			if group then
				-- (Standing beside nothing they could slide to, they have no drawer: Console.LONE.)
				local lone = R.plan and Console.LONE[R.plan.rack.by]
				racks[def.key].shyOff = lone or not (Shy.HUD.HostOf(box) or AtHome(def)) or nil
				held[def.key][1] = SideBar(SIDE_BARS[def.side > 0 and 1 or 2])
			end
		end
	end
end

function R.Measure()
	local g = ns.Layout.IsActive() and ns.Layout.Plan() or nil
	R.plan = g   -- the plan the racks stand by, for their drawers' grips
	if ns.Housing.Grouped and ns.Housing.Grouped() then
		Flyouts()
	else
		Keys(false)
		if g and g.rack.joined then
			Block(g)
		elseif g then
			for _, def in ipairs(RACKS) do Measure(def, g) end
		else
			Loose()
		end
	end
	Lights(g)
	if ns.Drawers then ns.Drawers.Sync() end   -- the racks' drawers follow their racks
end

-- The core's housings laid again: the side bars' own stand for the racks, their drawers with them. Nothing planned.
function R.Housed()
	if not ns.Housing.Grouped() then return end
	Flyouts()
	if ns.Drawers then ns.Drawers.Sync() end
end

local function Settled()
	pending = nil
	R.Measure()
end
function R.Touch()
	if pending then return end
	pending = true
	C_Timer.After(0, R.Measure)
	C_Timer.After(SETTLE, Settled)
end

-- Another look, or the same one changed: the racks come or go with it, and their rims change. Another color is the
-- theme's own paint, and nothing of the racks moves for it.
local worn = {}
function R.Rewear()
	local look, stamp = Theme.Look(), Theme.LookStamp()
	if worn.look == look and worn.stamp == stamp then return end
	worn.look, worn.stamp = look, stamp
	R.Touch()
end

function R.Apply()
	for _, rack in pairs(racks) do
		if rack.shyLook then UI.SetFill(rack, ns.Graphite) end
	end
	R.Measure()
end

-- A rack's look, made the first time it shows: a screen without side bars in racks never builds one.
local PANEL = { cap = true, bars = true, facets = false, line = false, brackets = Console.BRACKETS }
function R.Dressed(rack)
	if not rack.shyLook then
		UI.Panel(rack, PANEL)
		UI.SetFill(rack, ns.Graphite)
	end
	return rack
end

-- A lit edge: a border's width of the accent a tone brighter, over everything, taking no mouse.
local function Bright()
	return Theme.Ramp(BRIGHT)
end

local function Light()
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetFrameStrata("HIGH")
	f:SetFrameLevel(R.LIGHT_LEVEL)
	f:EnableMouse(false)
	f:Hide()
	f.line = f:CreateTexture(nil, "ARTWORK")
	f.line:SetAllPoints()
	UI.Paint(f.line, Bright, 1)
	return f
end

-- Whether the layout stands this side's bar in a rack, not as a row of the housing.
function R.Racked(side)
	local g = ns.Layout.IsActive() and (R.plan or ns.Layout.Plan()) or nil
	local rack = g and g.rack
	return rack ~= nil and rack.kind ~= "row" and rack.slots ~= nil and rack.slots[side] ~= nil
end

function R.Start()
	-- (A side bar in a rack keeps its own housing and drawer on any side of the bars it docks to.)
	local docks = Shy.HUD.Docks
	if docks and docks.Racked then
		for _, def in ipairs(RACKS) do
			docks.Racked(SIDE_BARS[def.side > 0 and 1 or 2], function() return R.Racked(def.side) end)
		end
	end
	for _, def in ipairs(RACKS) do
		local rack = CreateFrame("Frame", "ShyDockRack" .. def.key:gsub("^%l", string.upper), UIParent)
		-- LOW, like the housing: under the bar's buttons (MEDIUM).
		rack:SetFrameStrata("LOW")
		rack:SetFrameLevel(Console.HOUSING_LEVEL)
		rack:EnableMouse(false)
		rack:Hide()
		racks[def.key] = rack
		if Shy.Housings then housings[def.key] = Shy.Housings.New({ frame = rack, make = PANEL, fill = ns.Graphite }) end
		lights[def.side] = { wing = Light(), host = Light() }
	end
	R.frames, R.lights = racks, lights

	driver = CreateFrame("Frame")
	for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
	Shy.Entered(driver)
	driver:SetScript("OnEvent", function(_, event)
		-- A fight beginning moves no side bar unless one is shown in fights only (or out of them) in Edit Mode.
		-- (Bars of ours wear rules of their own for a fight: looked at each time.)
		if event == "PLAYER_REGEN_DISABLED" and not Shy.Bars.Provided() and not ns.Layout.FightShows(SideNames()) then
			return
		end
		R.Touch()
		R.Look()
	end)
	hooksecurefunc("MultiActionBar_Update", R.Touch)
	Keys(ns.Housing.Grouped and ns.Housing.Grouped())
	Shy:On("SHY_BARS", function(what)
		if not ns.Paged(what) then R.Touch() end
	end)
	-- (The core's housings laid again: the side bars' own stand for the racks, their drawers with them.)
	Shy:On("SHY_HOUSINGS", R.Housed)
	EventRegistry:RegisterCallback("EditMode.SavedLayouts", R.Touch, R)
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		-- (Bars of ours: their group's housing hangs from them, so nothing is followed while they move.)
		if ns.Housing.Grouped() then return end
		driver:SetScript("OnUpdate", R.Measure)
	end, R)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		driver:SetScript("OnUpdate", nil)
		R.Touch()
	end, R)
	Shy:On("SHY_CONSOLE", R.Touch)
	-- (A layout switched in one call: the housing, then the racks round it, measured now so they come with it.)
	Shy:On("SHY_SETTLED", function()
		ns.Housing.Measure()
		R.Measure()
	end)
	-- (Another look, or your action bars dressed or let go of: the racks round loose side bars come or go with them.)
	Shy:On("SHY_THEME", R.Rewear)
	worn.look, worn.stamp = Theme.Look(), Theme.LookStamp()
	Shy:On("SHY_SETTING", function(addon, key)
		if addon ~= nil and addon == Shy.addons.Skin and (key == "on" or key == "modules.bars") then R.Touch() end
	end)
	-- A Blizzard frame dragged in layout mode (or by a handle of Shy.HUD's, as the meter's title) is followed
	-- as in Edit Mode; let go of within reach of its place, a wing snaps into it. (Not the map: no rack stands by it.)
	Shy:On("SHY_HUD_MOVING", function(box)
		if box.foreign and box.foreign ~= MinimapCluster then
			if R.WingSide(box.foreign) then WatchAlong(box) end
			dragging = true
			driver:SetScript("OnUpdate", R.Measure)
		end
	end)
	-- Side bars beside chat or the damage meter follow via WatchAlong (Shy:OnFor on the wing boxes only).
	Shy:On("SHY_HUD_MOVED", function(box)
		dragging = false
		if not EditModeManagerFrame:IsEditModeActive() then driver:SetScript("OnUpdate", nil) end
		Seat(box)
		R.Measure()
		R.Touch()
		R.Look()
	end)
	Shy:On("SHY_HUD_RESIZED", R.Look)
	Shy:On("SHY_WINGS", R.Look)
	EventRegistry:RegisterCallback("EditMode.Exit", R.Look, look)
	R.Look()
end
