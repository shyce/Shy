-- The racks: the panels behind the two side action bars. Also snaps chat and the damage meter (the "wings") into place
-- beside the main bars, and moves the side bars along with them.
--
-- A rack goes where its bar is by reading the bar's rect. It is never anchored to the bar or drawn on it: the bar is
-- protected, and its layout code measures its regions. Drawers.lua slides the same frame in and out.
--
-- Where a rack goes depends on the plan from Console.Build (`g`):
--   most layouts          beside the main bars
--   rack.kind "rack"      past the outer end of the wing on its side
--   rack.by "roofs"       along the top of that wing
--   rack.joined           one rack around both bars. The first one is used and the second is hidden.
--   none of our layouts   around the bar wherever it is (Loose)
-- A bar you dragged out of its place keeps a rack around it, without a drawer.
--
-- When ShyBars' bars are in ShyCore's housings (Housing.Grouped), those replace the racks. This file then only
-- decides which of them have a drawer (Flyouts).
--
-- Positions are in UIParent units. In a plan x is from the screen's middle, y from its bottom. Rects are { left, bottom,
-- right, top }. A side is 1 (right) or -1 (left).

local ADDON, ns = ...
local T = ns.T
local UI, Theme, Console = Shy.UI, Shy.Theme, ns.Console
local abs, floor, max, min = math.abs, math.floor, math.max, math.min

local R = {}
ns.Rack = R
R.LIGHT_LEVEL = 60   -- frame level of the lit edges, in the HIGH strata

local SETTLE = 0.3
local SLACK = 3        -- a bar this close to its place counts as in it
local REACH = Shy.HUD.FEEL.rejoin   -- a wing dropped this close to its place snaps into it
local LIGHT = 2        -- width of a lit edge
local BRIGHT = 0.75    -- the lit edges' color: 0.5 on Theme.Ramp is the accent, 1 its lightest tone
local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
	"PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }

-- Layout.RackBar picks the bar for each.
local RACKS = {
	{ key = "right", side = 1 },
	{ key = "left", side = -1 },
}
-- frame: its global name. system: its key in Enum.EditModeSystem. wing: its key in Shy.wings, which has how far its art
-- reaches past the frame.
local WINGS = {
	[1] = { frame = "DamageMeter", system = "DamageMeter", wing = "meter" },
	[-1] = { frame = "ChatFrame1", system = "ChatFrame", wing = "chat" },
}

local SIDE_BARS = { "bar4", "bar5" }   -- right, left

-- The bar's frame, ours or the game's, or nil.
local function SideBar(id)
	local bar = Shy.Bars.Get(id)
	return bar and bar.frame or nil
end

-- Global names, which Layout.FightShows takes.
local function SideNames()
	local names = {}
	for _, id in ipairs(SIDE_BARS) do
		local bar = Shy.Bars.Get(id)
		if bar and bar.name then names[#names + 1] = bar.name end
	end
	return names
end
local racks = {}    -- key -> frame
local housings = {} -- key -> the Shy.Housings housing drawn on that frame
local lights = {}   -- side -> { wing = frame, host = frame }, the lit edges
local driver, pending
local dragging = false   -- one of the game's frames is being dragged

-- Docking

-- The game's frame on this side: the damage meter at the right, chat at the left.
function R.Wing(side) return rawget(_G, WINGS[side].frame) end
-- Returns the side of a wing's frame, or nil if it isn't one.
function R.WingSide(frame)
	for side, def in pairs(WINGS) do
		if frame ~= nil and rawget(_G, def.frame) == frame then return side end
	end
	return nil
end

-- Returns the wing's rect including its art, or nil if it's hidden or its rect is secret.
local function WingRect(side)
	local def = WINGS[side]
	local frame = rawget(_G, def.frame)
	if not frame then return nil end
	local left, bottom, right, top = Console.Rect(frame)
	if not left then return nil end
	local reach = (def.wing == "chat" and ns.Layout.ChatReach() or Shy.wings[def.wing]) or {}   -- { left, top, right, bottom }
	local half = UIParent:GetWidth() / 2
	-- Chat's bottom moves up while its edit box is open, but its art stays.
	bottom = bottom - Shy.HUD.Lifted(frame)
	return { left - (reach[1] or 0) - half, bottom - (reach[4] or 0), right + (reach[3] or 0) - half, top + (reach[2] or 0) }
end

-- Whether a wing with no readable rect is still where our layout put it: you moved it neither in Edit Mode nor by
-- dragging its title.
local function Anchored(side)
	local def = WINGS[side]
	local system = Enum.EditModeSystem[def.system]
	if system == nil or not ns.Layout.InPlace(system) then return false end
	local frame = rawget(_G, def.frame)
	local box = frame and Shy.HUD.Adopted(frame)
	return not (box and ns.Placed(box))
end

-- The x of the main bars' edge on this side, past the gryphon (g.cap).
local function Side(g, side)
	local h, cap = g.housing, g.cap or 0
	return side > 0 and h.right + cap or h.left - cap
end

-- Returns how far the wing is from its place beside the main bars, across and up.
local function Off(g, side, wing)
	local inner = side > 0 and wing[1] or wing[3]
	local beside = Side(g, side) + side * Console.SEAM
	return abs(inner - beside), abs(wing[2] - g.floor)
end

-- Returns whether the wing is beside the main bars, or close enough to snap there, and its rect if readable.
function R.WingThere(g, side)
	local wing = WingRect(side)
	if not wing then return Anchored(side), nil end
	local across, up = Off(g, side, wing)
	return across <= REACH and up <= REACH, wing
end

-- Whether this layout has a wing beside the main bars on this side.
local function HasWing(g, side)
	if Console.CORNERS[g.style] then return false end
	local host, h = Console.Host(g, side), g.housing
	return not (host[1] == h.left and host[3] == h.right)
end

-- A dock is where a side bar and its rack go. R.Dock returns one:
--   inner, bottom   the bar's edge nearest the main bars, and its bottom
--   host            the rect of what it's beside
--   home            false while its wing has moved or has another size than the plan's
--   wing            true if it's at a wing and not at the main bars
--   turned          true if it's on the wing's inner side, because there's no room past it
--   under           true if it's under the wing, because there's no room above it

-- Moves `dock` past the wing's outer end, centred on its height and kept on the screen.
local function Beyond(g, side, dock)
	local wing = WingRect(side)
	if not wing then return dock end
	local plan, width, block = dock.host, g.rack.width, g.rack.block
	dock.host = wing
	local tall, outer = wing[4] - wing[2], side > 0 and wing[3] or wing[1]
	if abs(outer - (side > 0 and plan[3] or plan[1])) <= SLACK and abs(wing[2] - plan[2]) <= SLACK
		and abs(wing[4] - plan[4]) <= SLACK then
		return dock   -- the wing hasn't moved, so the plan's numbers are exact
	end
	local edge = UIParent:GetWidth() / 2
	local inner = outer + side * (Console.SEAM + Console.PAD)
	if side * (inner - side * Console.PAD) + width > edge then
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

-- Moves `dock` to the middle of the wing's top edge, or under the wing.
local function Along(g, side, dock)
	local wing = WingRect(side)
	if not wing then return dock end
	local plan, rack = dock.host, g.rack
	dock.host = wing
	local near = true
	for i = 1, Console.SIDES do near = near and abs(wing[i] - plan[i]) <= SLACK end
	if near then return dock end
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
	-- Its place is written, whatever became of chat or the meter beside it.
	if g.set then
		return { inner = slot[1], bottom = slot[2], host = Console.Host(g, side), home = true, wing = past or g.rack.by == "roofs" }
	end
	if g.rack.by == "roofs" then
		local dock = { inner = slot[1], bottom = slot[2], host = Console.Host(g, side), home = true, wing = true }
		return (side < 0 or g.meter) and Along(g, side, dock) or dock
	end
	local dock = { inner = slot[1], bottom = slot[2], host = Console.Host(g, side), home = true, wing = past }
	-- Without a meter the plan already has the right one past the main bars.
	if past and HasWing(g, side) then return Beyond(g, side, dock) end
	return dock
end

-- The lit edges. While you drag a wing close enough to snap, its inner edge and the main bars' edge light up.
local function Arranging()
	return dragging or EditModeManagerFrame:IsEditModeActive()
end

-- Places a light just inside a piece's edge at x. inward: 1 if the piece is to the right of x, -1 to the left.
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
				-- Not if it's already in its place.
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

-- Snaps a wing you dropped close to its place, by forgetting where you dragged it. The layout has it there. HUD.Free is
-- true while you hold Shift, which turns snapping off. One you moved in Edit Mode itself isn't touched.
local function Seat(box)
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

-- The wings' rects at the last check: four whole numbers a side, or false for one that couldn't be read.
local watched
local SIDES = { 1, -1 }
-- Places everything that depends on the wings again if one of them changed.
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
	-- The side bars at the wings move now, not next frame.
	if ns.Bars then
		for _, side in ipairs(SIDES) do ns.Bars.Beside(R.plan, R.Wing(side)) end
	end
	R.Touch()
	ns.Arrange.Soon("wings sized")
end

-- R.Look runs R.Watch next frame. Call it after anything that can move, resize, show or hide a wing. The game fires no
-- event for that, so the wings' methods and scripts are hooked too.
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
		-- homeReach: how close HUD needs it to snap back. The same as for the lights.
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

-- For other addons. Returns whether our layout has room for the left and the right side bar with both turned on, or nil
-- if none of our layouts is in use. A third value says what would make room: "gryphons" (turn them off) or "screen" (a
-- wider one). A bar without room stays where the game puts it.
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

-- The bars in each rack now, or none while it's hidden. Drawers.lua reads it.
local held = { right = {}, left = {} }
function R.Holds(key)
	return held[key]
end

-- Sets the bars in a rack. SetBlock makes pieces you drag snap to the rack and not to the bar in it.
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

-- Places a rack. keep: how far the buttons are from its left, top, right and bottom, for UI.LookContent. off: true for
-- a bar you moved out of its place, which turns the drawer off.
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

-- While ShyBars' bars are in ShyCore's housings, returns the side bar's box, and the housing behind it if it has one to
-- itself. Else nil.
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

-- Returns the rack's left, bottom, right, top as if its drawer were open, or nil while it's hidden.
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

-- What Drawers.lua slides: an object that passes its calls on to the rack, or to ShyCore's housing while that's in use.
-- Each side always gets the same one. nil before the racks are made.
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

-- Places a rack around a bar you moved out of its place.
local function Stray(def, left, bottom, right, top, bar, mate)
	local l, b, r, t = Console.Wrap(left, bottom, right, top)
	Place(def, l, b, r, t, { Console.PAD, t - top, Console.PAD, bottom - b }, true)
	Hold(def, bar, mate)
end

-- The plan's rect for this side's rack, or for the one both share. nil if there's none.
local function Planned(def, g)
	if not g.rack[def.key] then return nil end
	return g.rack.rects[def.side] or (g.rack.joined and g.rack.rects[RACKS[1].side]) or nil
end

-- Returns the rect of the bar for this rack, the bar, and where it is: true in its place, false where it last was in
-- place, "off" if you moved it. Returns nil if there's no bar, and false if its rect is secret, so nothing should change.
local function Stands(def, g)
	local bar = ns.Housed() and ns.Layout.RackBar(def.side)
	if not bar then return nil end
	local left, bottom, right, top = Console.Rect(bar)
	if not left then return left end
	if not Planned(def, g) then return nil end   -- no room on this screen, or it's a row of the main bars
	local middle = UIParent:GetWidth() / 2
	local dock = R.Dock(g, def.side)
	local edge = def.side > 0 and left or right
	-- ns.char.docks saves where the bar last was in its place: { left, bottom, layout }. If it's still there, the plan
	-- moved and not the bar. That happens when the bars can't follow the plan yet.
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
	return left, bottom, right, top, bar, "off"
end

-- Places a rack. left, right: the bars' edges. low, high: the rack's bottom and top. foot, head: the buttons'.
local function Frame(def, left, low, right, high, foot, head)
	Place(def, left - Console.PAD, low, right + Console.PAD, high, { Console.PAD, high - head, Console.PAD, foot - low })
end

-- If one of ShyBars' side bars is docked to the main bar, places its rack against the main panel, as tall as that one.
-- Returns whether it did.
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
	-- The plan's height, moved up or down with the wing, or with a bar that can't follow the plan yet.
	local planned = g.rack.rects[def.side]
	local dock = R.Dock(g, def.side)
	local shift = home and dock.bottom - g.rack.slots[def.side][2] or bottom - dock.bottom
	Frame(def, left, planned[2] + shift, right, planned[4] + shift, bottom, top)
	Hold(def, bar)
end

-- Places one rack around both bars, for rack.joined. A bar you moved out gets the second rack to itself.
local block = {}
local function Block(g)
	local first, second = RACKS[1], RACKS[2]
	local l, r, low, high, foot, head
	local n = 0
	local off   -- the bars you moved out
	for _, def in ipairs(RACKS) do
		local left, bottom, right, top, bar, home = Stands(def, g)
		if left == false then return end
		if home == "off" then
			off = off or {}
			off[#off + 1] = { left, bottom, right, top, bar }
		elseif left then
			-- In its place, use the plan's exact height.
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

-- Without our layout, the side bars are wherever the game or you put them. Two that are close together share a rack.
local TOGETHER = 12   -- the widest gap between two bars that share one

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
			if left == false then return end   -- the rect is secret, so nothing changes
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
			-- Right beside the main bars, make it as tall as their panel.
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

-- Keys each rack's housing to its ShyBars bar. Not while ShyCore's housings are in use, which have the key themselves.
local function Keys(grouped)
	for i, def in ipairs(RACKS) do
		local bar = not grouped and Shy.Bars.Provided() and Shy.Bars.Get(SIDE_BARS[i])
		if housings[def.key] then housings[def.key]:Key(bar and bar.rule or nil) end
	end
end

-- Whether ShyBars' side bar is in its place at a wing. It isn't docked to anything there.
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

-- For bars in ShyCore's housings: hides our racks and says which side bars have a drawer. One that's neither docked nor
-- in its place at a wing has none.
local function Flyouts()
	Keys(true)
	for _, def in ipairs(RACKS) do
		if racks[def.key] then
			local box, group = Flyout(def.key)
			Away(def)
			if group then
				-- Console.LONE: layouts where a side bar has nothing beside it to slide into.
				local rack = R.plan and R.plan.rack
				local lone = rack and (Console.LONE[rack.by] or rack.lone and rack.lone[def.side])
				racks[def.key].shyOff = lone or not (Shy.HUD.HostOf(box) or AtHome(def)) or nil
				held[def.key][1] = SideBar(SIDE_BARS[def.side > 0 and 1 or 2])
			end
		end
	end
end

function R.Measure()
	local g = ns.Layout.IsActive() and ns.Layout.Plan() or nil
	R.plan = g   -- also read by Drawers.lua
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
	if ns.Drawers then ns.Drawers.Sync() end
end

-- ShyCore placed its housings again. Needs no new plan.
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

-- Runs on every theme change. Only another look changes where the racks go, so a new color does nothing here.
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

-- Gives a rack its art the first time it shows.
local PANEL = { cap = true, bars = true, facets = false, line = false, brackets = Console.BRACKETS }
function R.Dressed(rack)
	if not rack.shyLook then
		UI.Panel(rack, PANEL)
		UI.SetFill(rack, ns.Graphite)
	end
	return rack
end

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

-- Whether our layout puts this side's bar in a rack, not in a row of the main bars.
function R.Racked(side)
	local g = ns.Layout.IsActive() and (R.plan or ns.Layout.Plan()) or nil
	local rack = g and g.rack
	return rack ~= nil and rack.kind ~= "row" and rack.slots ~= nil and rack.slots[side] ~= nil
end

function R.Start()
	-- Makes ShyCore draw a separate housing for these bars when they're docked.
	local docks = Shy.HUD.Docks
	if docks and docks.Racked then
		for _, def in ipairs(RACKS) do
			docks.Racked(SIDE_BARS[def.side > 0 and 1 or 2], function() return R.Racked(def.side) end)
		end
	end
	for _, def in ipairs(RACKS) do
		local rack = CreateFrame("Frame", "ShyDockRack" .. def.key:gsub("^%l", string.upper), UIParent)
		-- Under the buttons, which are MEDIUM.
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
		-- Combat only matters to the game's bars if one is set to show only in combat, or only out of it.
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
	Shy:On("SHY_HOUSINGS", R.Housed)
	EventRegistry:RegisterCallback("EditMode.SavedLayouts", R.Touch, R)
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		-- ShyCore's housings are anchored to the bars and follow by themselves. Racks have to be measured every frame.
		if ns.Housing.Grouped() then return end
		driver:SetScript("OnUpdate", R.Measure)
	end, R)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		driver:SetScript("OnUpdate", nil)
		R.Touch()
	end, R)
	Shy:On("SHY_CONSOLE", R.Touch)
	-- Fires when a layout switch is done. Measures now and not next frame, so the racks don't lag behind. The main bars'
	-- panel goes first, because the racks read it.
	Shy:On("SHY_SETTLED", function()
		ns.Housing.Measure()
		R.Measure()
	end)
	Shy:On("SHY_THEME", R.Rewear)
	worn.look, worn.stamp = Theme.Look(), Theme.LookStamp()
	-- Loose side bars only have racks while ShySkin styles the action bars.
	Shy:On("SHY_SETTING", function(addon, key)
		if addon ~= nil and addon == Shy.addons.Skin and (key == "on" or key == "modules.bars") then R.Touch() end
	end)
	-- Measures every frame while you drag one of the game's frames. Not for the minimap, which has no rack.
	Shy:On("SHY_HUD_MOVING", function(box)
		if box.foreign and box.foreign ~= MinimapCluster then
			if R.WingSide(box.foreign) then WatchAlong(box) end
			dragging = true
			driver:SetScript("OnUpdate", R.Measure)
		end
	end)
	Shy:On("SHY_HUD_MOVED", function(box)
		dragging = false
		if ns.Housing.Grouped() or not EditModeManagerFrame:IsEditModeActive() then driver:SetScript("OnUpdate", nil) end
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
