-- The racks: housings behind the side action bars, one at each wing's outer end
-- (in the open layout, a shelf at each end of the housing; with the map between
-- the bars, one block round both, the first rack's: the plan's rack.joined).
--
-- Like the housing, a rack follows its bar by reading its rectangle: never
-- anchored to it (the bar is protected) and never drawn on it (a bar measures
-- its regions to lay out). With the console's layout in use it shows only while
-- the bar is in its slot; a bar the player moved elsewhere gets none. Until then
-- a side bar gets a rack wherever it stands (Loose).
--
-- Docking. A rack stands beside its host, the outermost piece of the console that
-- is really there on its side. In the console the plan has that as the wing
-- (Console.Host: the damage meter at the right, chat at the left). What is
-- there is looked at, not assumed: a wing standing beside the housing (its inner
-- end within REACH of a seam off the housing's side, its foot within REACH of
-- the floor) is docked, wherever exactly the player left it, and its rack docks
-- to its outer end as that stands, however wide the wing is now. A wing anywhere
-- else is not part of the console, so its rack docks to the action bars
-- instead, a seam off the housing's side where the wing stood, and goes back
-- when the wing does (Arrange.lua moves the bar through Shy.HUD). While a wing
-- is dragged within reach, the two edges that will meet light up in the accent:
-- the wing's inner edge and the housing's side. Let go of there, a wing dragged
-- as a piece of Shy.HUD's snaps into its place. R.Watch notices a wing that
-- moved with no event to say so.

local ADDON, ns = ...
local T = ns.T
local UI, Theme, Console = Shy.UI, Shy.Theme, ns.Console
local abs, floor, max, min = math.abs, math.floor, math.max, math.min

local R = {}
ns.Rack = R
R.LIGHT_LEVEL = 60   -- a rack's light, over its buttons (HIGH strata)

local SETTLE = 0.3
local SLACK = 3        -- a bar within this of its slot counts as in it
local REACH = 20       -- a wing within this of its place beside the housing docks to it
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

local SIDE_BARS = { "MultiBarRight", "MultiBarLeft" }   -- Layout.RackBar's
local racks = {}    -- key -> frame
local lights = {}   -- side -> { wing = frame, host = frame }: the lit edges
local driver, pending
local dragging = false   -- a piece of the game's is being dragged as one of Shy.HUD's

-- Docking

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
--   home            true where the layout has it; false while it is docked somewhere else (the action
--                   bars, or a wing that stands a little off its place or is wider than it was)
function R.Dock(g, side)
	local slot = g.rack.slots[side]
	local dock = { inner = slot[1], bottom = slot[2], host = Console.Host(g, side), home = true }
	if g.rack.kind ~= "rack" or not HasWing(g, side) then return dock end
	local h = g.housing
	local there, wing = R.WingThere(g, side)
	if there and wing then
		-- Beside the wing as it stands.
		dock.host = wing
		dock.inner = side > 0 and wing[3] + Console.SEAM + Console.PAD or wing[1] - Console.SEAM - Console.PAD
	elseif not there then
		dock.host = { h.left, h.bottom, h.right, h.top }
		dock.inner = Side(g, side) + side * (Console.SEAM + Console.PAD)
	end
	dock.home = abs(dock.inner - slot[1]) < Console.HAIR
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
	if not (box and box.foreign and ns.Layout.IsActive()) then return end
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
	R.Touch()
	ns.Arrange.Soon("wings sized")
end

-- The wings looked at the frame after anything that can move them is told (R.Start): a wing anchored anew (by the
-- game or by hand), shown, hidden or sized, a piece let go of, Edit Mode closed, the screen's size, a wing's art.
-- Never on a timer.
local look = { hooked = {} }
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
	racks[def.key]:Hide()
	Hold(def)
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
	return nil   -- the bar isn't at its dock: the player moved it, or it is on its way there
end

-- A rack's frame round what it holds. `left` to `right`: the bars' own, a pad out. `low` to `high`: the frame's foot
-- and top. `foot` to `head`: the buttons', its content (a look with a well sinks them, its rim round them).
local function Frame(def, left, low, right, high, foot, head)
	local rack = R.Dressed(racks[def.key])
	rack:ClearAllPoints()
	rack:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left - Console.PAD, low)
	rack:SetSize(right - left + 2 * Console.PAD, high - low)
	UI.LookContent(rack.shyLook, { Console.PAD, high - head, Console.PAD, foot - low })
	rack:Show()
end

local function Measure(def, g)
	local left, bottom, right, top, bar, home = Stands(def, g)
	if left == false then return end
	if not left then return Away(def) end
	-- From the plan's foot to its top: the wings' in the console, the housing's foot to the shelf's top in the open
	-- layout. Where the bar stands off the plan's row (the plan moved, the bar not yet: what is under the bars grew
	-- since the console was set up), the frame goes with the bar, round its buttons.
	local planned = g.rack.rects[def.side]
	local shift = home and 0 or bottom - R.Dock(g, def.side).bottom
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
	for _, def in ipairs(RACKS) do
		local left, bottom, right, top, bar, home = Stands(def, g)
		if left == false then return end
		if left then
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
	Away(second)
	if n == 0 then return Away(first) end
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
		for _, name in ipairs(SIDE_BARS) do
			local left, bottom, right, top = Console.Rect(_G[name])
			if left == false then return end   -- secret rect: keep the last position
			if left then rects[#rects + 1] = { left, bottom, right, top, bar = _G[name] } end
		end
	end
	if #rects == 2 and Together(rects[1], rects[2]) then
		local a, b = rects[1], rects[2]
		rects = { { min(a[1], b[1]), min(a[2], b[2]), max(a[3], b[3]), max(a[4], b[4]), bar = a.bar, mate = b.bar } }
	end
	for i, def in ipairs(RACKS) do
		local rack, rect = racks[def.key], rects[i]
		if rect then
			local left, bottom, right, top = Console.Wrap(rect[1], rect[2], rect[3], rect[4])
			-- Beside the housing (a side bar laid down there) it is as tall as the housing: one line along
			-- the top, one along the foot.
			if housed and bottom < housed[4] and top > housed[2]
				and max(left - housed[3], housed[1] - right) <= 2 * Console.SEAM and abs(top - housed[4]) <= Console.LIP then
				bottom, top = housed[2], housed[4]
			end
			R.Dressed(rack)
			rack:ClearAllPoints()
			rack:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
			rack:SetSize(right - left, top - bottom)
			UI.LookContent(rack.shyLook, { Console.PAD, top - rect[4], Console.PAD, rect[2] - bottom })
			rack:Show()
			Hold(def, rect.bar, rect.mate)
		else
			Away(def)
		end
	end
end

function R.Measure()
	local g = ns.Layout.IsActive() and ns.Layout.Plan() or nil
	R.plan = g   -- the plan the racks stand by, for their drawers' grips
	if g and g.rack.joined then
		Block(g)
	elseif g then
		for _, def in ipairs(RACKS) do Measure(def, g) end
	else
		Loose()
	end
	Lights(g)
	if ns.Drawers then ns.Drawers.Sync() end   -- the racks' drawers follow their racks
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

function R.Start()
	for _, def in ipairs(RACKS) do
		local rack = CreateFrame("Frame", "ShyDockRack" .. def.key:gsub("^%l", string.upper), UIParent)
		-- LOW, like the housing: under the bar's buttons (MEDIUM).
		rack:SetFrameStrata("LOW")
		rack:SetFrameLevel(Console.HOUSING_LEVEL)
		rack:EnableMouse(false)
		rack:Hide()
		racks[def.key] = rack
		lights[def.side] = { wing = Light(), host = Light() }
	end
	R.frames, R.lights = racks, lights

	driver = CreateFrame("Frame")
	for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
	Shy.Entered(driver)
	driver:SetScript("OnEvent", function(_, event)
		-- A fight beginning moves no side bar unless one is shown in fights only (or out of them) in Edit Mode.
		if event == "PLAYER_REGEN_DISABLED" and not ns.Layout.FightShows(SIDE_BARS) then return end
		R.Touch()
		R.Look()
	end)
	hooksecurefunc("MultiActionBar_Update", R.Touch)
	EventRegistry:RegisterCallback("EditMode.SavedLayouts", R.Touch, R)
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		driver:SetScript("OnUpdate", R.Measure)
	end, R)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		driver:SetScript("OnUpdate", nil)
		R.Touch()
	end, R)
	Shy:On("SHY_CONSOLE", R.Touch)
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
			dragging = true
			driver:SetScript("OnUpdate", R.Measure)
		end
	end)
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
