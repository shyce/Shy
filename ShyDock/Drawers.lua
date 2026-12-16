-- The console's drawers (Shy.Drawer): the menu's tray under the guide, and the racks beside the dock.
--
-- "menu": the micro menu and the bag bar in a tray of the console's make, as wide as the column. Pull and
-- tray are one HUD box, the menu (W.box): Arrange.lua docks it a seam under the guide while the deck
-- stands in the minimap column, else under the minimap, and stands the rows in it wherever it is. The
-- player drags it like any other piece (by its pull too, as a window by its title bar), and it snaps
-- to what is on the screen. In a drawer (T.db.menuDrawer) the tray
-- is tucked by default: its pull, the piece's header (Shy.Drawer heads the panel with it), is all that
-- shows; the tray slides down out of the pull under the mouse, over what hangs below, and pinned out it takes its
-- room and the column moves down for it. Tucked, the rows are parked (Arrange.lua sizes them down to
-- nothing at their place, through Shy.HUD), so no button nobody can see is clicked over the
-- objectives; they are brought back as the drawer starts out. With the drawer switched off (or the
-- arranging, which it needs) the tray is held out, with no pull (and drawn only while the bar housing is on).
--
-- "rack-right" / "rack-left": each side bar in its rack, out by default. The pull is a grip astride
-- the seam between the rack and its host, the piece it stands beside (the dock in the corner layouts;
-- in the console the wing at that end: the damage meter, or chat): it fills the gap between them, is
-- as tall as the host, and belongs to it: it shows only while the mouse is on the host (or on the
-- grip or the rack). The right rack slides out rightward from it and tucks back leftward, the left
-- one the other way. What slides is the rack itself (a housing of ShyCore's, Rack.lua): the drawer draws no
-- panel of its own, so out it stands as the rack does, on the dock's floor with the dock's pad, and tucked there is
-- nothing of it left to show. A bar pulled off its dock has a rack round it where it stands and no drawer, until it
-- is put back. The stack has no racks and no rack drawers.
-- With the map between the bars the two side bars are one block (the plan's rack.joined), and one drawer:
-- "rack-right" holds both bars, its grip at the map's side as tall as the block, with one pin. "rack-left"
-- is out of use there.
--
-- Like the housing and racks, a drawer follows the game's frames by reading their rectangles, never
-- anchored to them; a bar is protected, and is only ever faded.

local ADDON, ns = ...
local T = ns.T
local UI, Console = Shy.UI, ns.Console
local max, min = math.max, math.min

local W = {}
ns.Drawers = W
W.WAIT_PINS = 5   -- seconds after login before setup's picks for the racks are pinned: the game has handed out its layouts

local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
	"PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }

local menu, racks = nil, {}
local driver
local SIDE_OF = { right = 1, left = -1 }   -- each rack, and the side its drawer slides out to

-- The side bars in one block (the plan's rack.joined): the right rack's drawer holds both. As the racks stand
-- now, or `fresh`, as the layout plans them (a pin read or set before the racks have followed).
local function Joined(fresh)
	local g = not fresh and ns.Rack.plan or nil
	if fresh and ns.Layout.IsActive() then g = ns.Layout.Plan() end
	return g ~= nil and g.rack.joined == true
end

-- The racks' drawers, the one that lets a bar go before the one that takes it.
local ORDER = { [true] = { "left", "right" }, [false] = { "right", "left" } }
local function EachRack(fn)
	for _, key in ipairs(ORDER[Joined()]) do
		local d = racks[key]
		if d then fn(d) end
	end
end
local function Touch(d) d:Touch() end
local function Sync(d) d:Sync() end
local function Apply(d) d:Apply() end

-- No bag row while ShyBags stands the default bar down (its bags are in its window).
local function BagsGone()
	local bags = Shy.addons.Bags
	return bags ~= nil and bags.owns.bagbar == true
end

-- The tray under the pull: where Arrange.lua stands it in the menu's box (A.menu.bay: it homes the rows, and
-- parks them small while the drawer is tucked, so their own rectangles say nothing then), read where the box
-- is now; else a pad round the rows as they stand; nil with neither on screen; false while a rect is secret.
local function MenuRect()
	local tray = ns.Arrange.menu
	if tray then return ns.Arrange.Live(tray.bay) end
	local l, b, r, t = nil, nil, nil, nil
	for i = 1, 2 do
		local frame = i == 1 and _G.MicroMenuContainer or (not BagsGone() and BagsBar or nil)
		local fl, fb, fr, ft = nil, nil, nil, nil
		if frame then fl, fb, fr, ft = Console.Rect(frame) end
		if fl == false then return false end
		if fl then
			l, b = min(l or fl, fl), min(b or fb, fb)
			r, t = max(r or fr, fr), max(t or ft, ft)
		end
	end
	if not l then return nil end
	local pad = Console.PAD
	return l - pad, b - pad, min(UIParent:GetWidth(), r + pad), t + pad
end

-- The menu's pull: the tray's header, the top of the menu's box (Console.Column's pull), as wide as the tray.
-- With the rows not in the box (Shy.HUD hasn't taken them): flush on the tray's top, as wide as it.
local function MenuGrip()
	local tray = ns.Arrange.menu
	if tray then
		if not tray.pull then return nil end
		return ns.Arrange.Live(tray.pull)
	end
	local l, _, r, t = MenuRect()
	if not l then return nil end
	return l, t, r, t + Console.PULL
end

local function MenuFrames()
	return { _G.MicroMenuContainer, not BagsGone() and BagsBar or nil }
end

-- The menu is one piece in the screen's order: its box, the tray's panel on it, the game's rows on that, and the
-- pull with its catcher over them all. The game stands the micro menu 50 levels over its holder
-- (MainMenuBarMicroMenu.xml), so the pull stands well clear of that. A row the tray holds no more is the game's again.
local LAYER = { panel = 1, rows = 2, pull = 72, span = 96, theirs = { theirs = true } }   -- span: the levels all of it takes
local rowed = {}   -- the game's rows kept in the menu's piece

local function Layer()
	local Layers = Shy.Layers
	local unit = Layers and menu and W.box and Layers.Of(W.box)
	if not unit then return end
	if not LAYER.stood then
		LAYER.stood = true
		unit:Keep(menu.panel, LAYER.panel)
		unit:Keep(menu.handle, LAYER.pull)
	end
	for frame in pairs(rowed) do rowed[frame] = false end
	if menu.on then
		for _, frame in ipairs(menu.list) do
			if rowed[frame] == nil then unit:Keep(frame, LAYER.rows, LAYER.theirs) end
			rowed[frame] = true
		end
	end
	for frame, on in pairs(rowed) do
		if not on then
			rowed[frame] = nil
			unit:Forget(frame)
		end
	end
end

local function Over(frame)
	local seen = frame:IsVisible()
	if issecretvalue(seen) or seen ~= true then return false end
	local over = frame:IsMouseOver()
	return not issecretvalue(over) and over == true
end

-- A press on the pull or the tray is a press on the menu: slid out, the tray hangs past its box.
local function Hit()
	if menu and (Over(menu.pull) or Over(menu.panel)) then return true end
	return W.box ~= nil and Over(W.box)
end

-- The rack's whole rectangle, out or tucked (its drawer slides the rack's own frame: what stands now is no bay).
local function RackRect(key)
	return ns.Rack.Placed(key)
end

-- A rack's grip (Console.Grip): astride the seam on the rack's inner side, as tall as the rack's host,
-- the piece it stands beside (Console.Host: the dock in the corner layouts; in the console the wing,
-- the meter or chat). The host's place is kept, in screen units, for Near.
local hosts = {}

-- The edge of its host a docked piece slides toward, by the side it is docked on.
local FACING = { RIGHT = "left", LEFT = "right", TOP = "bottom", BOTTOM = "top" }

-- While the side bars stand in the core's housings, each docked to its host by its dock record: the side bar's
-- piece, its housing and its host, or nil off its dock.
local function Docked(key)
	local box, group = ns.Rack.Flyout(key)
	local host = box and group and Shy.HUD.HostOf(box)
	if not (host and FACING[box.dockedOn]) then return nil end
	return box, group, host
end

-- Which way a rack past its window stands from it now (1 right, -1 left), and what it stands beside: its own side, or
-- the other where the screen has no room there (Rack.lua).
local function Outward(side)
	local g = ns.Rack.plan or ns.Layout.Plan()
	local dock = g.rack.slots and g.rack.slots[side] and ns.Rack.Dock(g, side) or nil
	return dock and dock.turned and -side or side, dock and dock.host or Console.Host(g, side)
end

-- A side bar along its window's roof (Console.STANDS' "roofs"): where it docks now (Rack.lua); nil for any other.
local function Roofed(side)
	local g = ns.Rack.plan or ns.Layout.Plan()
	if g.rack.by ~= "roofs" then return nil end
	return ns.Rack.Dock(g, side)
end

-- The side the drawer tucks toward: the one facing its host, read off its dock.
local function RackSide(key, side)
	local box = Docked(key)
	if box then return FACING[box.dockedOn] end
	local along = Roofed(side)
	if along then return along.under and "top" or "bottom" end
	return Outward(side) > 0 and "left" or "right"
end

-- What the drawer hangs from: the side bar's piece while it is docked, so its pull goes where the bar goes.
local function RackBy(key)
	return (Docked(key))
end

-- Docked: the grip astride the seam between its housing and its host's, as long as the two stand side by side.
-- Read off both as they stand now, never the plan.
local function DockGrip(key, side)
	local box, group, host = Docked(key)
	local l, b, r, t = group:Rect()
	local hosted = Shy.Housings.Groups.Of(host)
	local hl, hb, hr, ht
	if hosted then hl, hb, hr, ht = hosted:Rect() end
	if not hl then
		local x, y, w, h = Shy.HUD.Act.Rect(host)
		if not x then return nil end
		hl, hb, hr, ht = x, y, x + w, y + h
	end
	if not l then return nil end
	local at = hosts[key] or {}
	at[1], at[2], at[3], at[4], at.side = hl, hb, hr, ht, side
	hosts[key] = at
	local on, grip = box.dockedOn, Console.GRIP / 2
	if on == "RIGHT" or on == "LEFT" then
		local seam = on == "RIGHT" and (l + hr) / 2 or (r + hl) / 2
		return seam - grip, max(b, hb), seam + grip, min(t, ht)
	end
	local seam = on == "TOP" and (b + ht) / 2 or (t + hb) / 2
	return max(l, hl), seam - grip, min(r, hr), seam + grip
end

local function RackGrip(key, side)
	if Docked(key) then return DockGrip(key, side) end
	local l, b, r, t = RackRect(key)
	if not l then
		hosts[key] = nil
		return nil
	end
	local along = Roofed(side)
	if along then
		local half, host, at = UIParent:GetWidth() / 2, along.host, hosts[key] or {}
		at[1], at[2], at[3], at[4], at.side = host[1] + half, host[2], host[3] + half, host[4], side
		hosts[key] = at
		local seam = along.under and t + Console.SEAM / 2 or b - Console.SEAM / 2
		return l, seam - Console.GRIP / 2, r, seam + Console.GRIP / 2
	end
	-- The host is what the rack stands beside now (Rack.lua: its window, or the action bars), by the plan the rack was
	-- stood by.
	local out, host = Outward(side)
	local half = UIParent:GetWidth() / 2
	local at = hosts[key] or {}
	at[1], at[2], at[3], at[4], at.side = host[1] + half, host[2], host[3] + half, host[4], side
	hosts[key] = at
	local centre = (out > 0 and l or r) - out * Console.SEAM / 2
	return centre - Console.GRIP / 2, host[2], centre + Console.GRIP / 2, host[4]
end

-- The mouse on a rack's host: its grip shows only then (or with the mouse on the grip or the rack). The gryphon on
-- that side counts as the host's: it stands in the way between the bars and the rack, where the hand goes.
local function Near(key)
	local host = hosts[key]
	if not host then return false end
	local x, y = GetCursorPosition()
	if x == nil or issecretvalue(x) or issecretvalue(y) then return false end
	local scale = UIParent:GetEffectiveScale()
	x, y = x / scale, y / scale
	if x >= host[1] and x <= host[3] and y >= host[2] and y <= host[4] then return true end
	local l, b, r, t = ns.Housing.GryphonRect(host.side)
	return l ~= nil and x >= l and x <= r and y >= b and y <= t
end

-- The tucked rows are parked (Arrange.lua): the drawer on and all the way in. Never in a fight, where a
-- frame of the game's may not be sized: they wait at their place then, out of sight under a catcher.
local fighting = false
function W.Parked()
	return menu ~= nil and menu.on and not fighting and T.db.menuDrawer and T.db.arrange
		and menu.want ~= true and menu.level <= 0
end

-- The drawer starts out, or is all the way in: the rows are brought back, or parked, at once.
local function Rehang()
	if ns.Arrange.On() then ns.Arrange.Apply("drawer") end
end

-- What the drawers were last stood by (W.Touch): the menu's tray and pull, the racks, the housing, plain values in
-- order. Filled in place.
local stood, standing = {}, {}
local function Put(into, n, a, b, c, d)
	into[n + 1], into[n + 2], into[n + 3], into[n + 4] = a or false, b or false, c or false, d or false
	return n + 4
end
local function Stood(into)
	local n = Put(into, 0, MenuRect())
	n = Put(into, n, MenuGrip())
	n = Put(into, n, RackRect("right"))
	n = Put(into, n, RackRect("left"))
	local rect = ns.Housing.rect
	if rect then n = Put(into, n, rect[1], rect[2], rect[3], rect[4]) else n = Put(into, n) end
	-- (Bars 2 and 3 where they stand: the reveal reads them, and they move as a layout lays them, the housing not.)
	n = Put(into, n, W.RowsRect())
	local L = ns.Layout
	local role = L.IsActive() and Console.ROLE[L.Style()] or nil
	into[n + 1], into[n + 2], into[n + 3] = W.Parked() and true or false, Joined(), role ~= nil and role.reveal == true
	return n + 3
end

-- (The column stacked again: the menu's pull and tray go with it in that same frame, never a frame behind.) Only
-- once something they stand by moved: the screen is stacked again for many things that leave them where they are.
function W.Touch()
	W.Made()
	local n, same = Stood(standing), true
	for i = 1, n do
		if standing[i] ~= stood[i] then
			same = false
			break
		end
	end
	if same and #stood == n then return end
	stood, standing = standing, stood
	W.Reveal()
	if menu then
		menu:Measure()
		menu:Touch()
		Layer()
	end
	EachRack(Touch)
end

-- The racks moved, came or went: their drawers follow, as they are (one out under the mouse stays out).
function W.Sync()
	W.Made()
	EachRack(Sync)
	W.Reveal()   -- (the reveal's list of bars and their rectangles with them)
end

function W.Apply()
	if not Shy.Drawer then return end
	W.Made()
	W.Reveal()
	if menu then
		menu:Apply()
		Layer()
	end
	EachRack(Apply)
end

-- A side bar's drawer out ("right" or "left"), as the console's layout keeps it; out until it is in use. In one
-- block the two answer alike: the block's.
function W.RackOut(key)
	if not ns.Layout.IsActive() then return true end
	local d = W.Rack(Joined(true) and "right" or key)
	if not d then return true end
	return d:IsOpen() == true
end

-- A rack's drawer in use: the layout has a side bar there in a rack of its own, out of the reveal.
function W.RackThere(key)
	local d = racks[key]
	return d ~= nil and d.on == true and not Joined(true)
end

-- The two side bars' one drawer in use: the layout has them in one block, out of the reveal.
function W.BlockThere()
	local d = racks.right
	return d ~= nil and d.on == true and Joined(true)
end

-- The picks for the racks ({ right = out, left = out }): pinned while the console's layout is in use
-- (a drawer's pin is kept per layout). Returns whether they could be.
-- One block has one pin: it is out when either side is picked out, and tucked when none that is picked is.
function W.PinRacks(sides)
	if not ns.Layout.IsActive() then return false end
	if Joined(true) then
		local d = W.Rack("right")
		local out = sides.right == true or sides.left == true
		if d and (sides.right ~= nil or sides.left ~= nil) and d:IsOpen() ~= out then d:Pin(out) end
		return true
	end
	for key in pairs(SIDE_OF) do
		local d = sides[key] ~= nil and W.Rack(key)
		if d and d:IsOpen() ~= sides[key] then d:Pin(sides[key]) end
	end
	return true
end

-- The reveal, the minimal layout's (Console.ROLE's `reveal`): the main bar alone shows. Bars 2 and 3 and the side
-- bars in their racks fade in while you point anywhere over the bars, and out a moment after you leave, the bars'
-- housing growing up round bars 2 and 3 as they come and back down as they go (Housing.Grow): one frame, never two.
-- It is a piece of the family's "when it shows" kit (Shy.Visible) with a rule of its own: shown while pointed at.
-- So they are faded and nothing else, their keys work all the while and a fight changes nothing; they show too
-- while you carry a spell or an item to drop on a bar, and in Edit Mode. The bars are its alone meanwhile: a rule
-- you set on one of them stands down, and the racks' drawers too.
local REVEAL = { id = "shydock-reveal", rule = { when = { point = true }, rest = 0 },
	why = "The minimal layout brings this bar in when you point at your bars." }
local ROWS = { "bar2", "bar3" }   -- by their id in Shy.Bars: ours, else the game's
local SIDES = { right = 1, left = -1 }

-- A row's frame, nil while there is none.
local function RowFrame(id)
	local bar = Shy.Bars.Get(id)
	return bar and bar.frame or nil
end

-- What the reveal fades for a bar frame: a bar of ours by its piece, so the housing behind its group fades with it
-- (the core's housings follow their pieces' alpha). The game's bars by their own frame.
local function Faded1(frame)
	for _, bar in ipairs(Shy.Bars.List()) do
		if bar.frame == frame then
			local box = Shy.HUD.Find(bar.rule)
			if box and not box.foreign then return box end
		end
	end
	return frame
end

-- The "when it shows" rule a bar frame wears (its def's `rule`), nil for a frame no bar lists.
local function RuleOf(frame)
	for _, bar in ipairs(Shy.Bars.List()) do
		if bar.frame == frame then return bar.rule end
	end
	return nil
end
local shown = { on = false }
local reveal
local faded, rowsAt = {}, {}

-- The frames the reveal fades: bars 2 and 3, the side bars and their racks, listed anew. (The housing grows over
-- bars 2 and 3 as they come: H.Grow.)
local function Faded()
	local n = 0
	for _, id in ipairs(ROWS) do
		local frame = RowFrame(id)
		if frame then n = n + 1; faded[n] = Faded1(frame) end
	end
	for key, side in pairs(SIDES) do
		local bar = ns.Layout.RackBar(side)
		if bar then n = n + 1; faded[n] = Faded1(bar) end
		local rack = ns.Rack.frames and ns.Rack.frames[key]
		if rack then n = n + 1; faded[n] = rack end
	end
	for i = n + 1, #faded do faded[i] = nil end
	return faded
end

-- Where bars 2 and 3 stand, wrapped as the housing is (the bars' own rectangles, read, never anchored to: they are
-- protected); none with neither on screen, kept as it was while a rectangle is secret.
-- Their rectangles as one: l, b, r, t; nil with neither on screen; false while one is secret.
local RACK_ROWS = { "bar4", "bar5" }   -- the side bars, where the layout stands them as rows over bars 2 and 3
function W.RowsRect()
	local l, b, r, t
	-- (The plan the racks stand by: read, not planned anew.)
	local sideRows = ns.Rack.plan ~= nil and ns.Rack.plan.sideRows
	for i = 1, #ROWS + #RACK_ROWS do
		local id = ROWS[i] or (sideRows and RACK_ROWS[i - #ROWS])
		local frame = id and RowFrame(id)
		if frame then
			local fl, fb, fr, ft = Console.Rect(frame)
			if fl == false then return false end
			if fl then l, b, r, t = min(l or fl, fl), min(b or fb, fb), max(r or fr, fr), max(t or ft, ft) end
		end
	end
	return l, b, r, t
end

local function Rows()
	local l, b, r, t = W.RowsRect()
	if l == false then return end
	if not (l and shown.on and ns.Housed()) then
		shown.rows = nil
		return
	end
	-- (Where the mouse calls them, and how far the housing grows.)
	rowsAt[1], rowsAt[2], rowsAt[3], rowsAt[4] = Console.Wrap(l, b, r, t)
	shown.rows = rowsAt
end

local function In(x, y, l, b, r, t)
	return l ~= nil and x >= l and x <= r and y >= b and y <= t
end

-- Between the side bars past your frames (Console.STANDS' "past") while the bars are out: your frames stand there, and
-- the way from the rows to a side bar goes over them.
local function Between(x, y)
	local plan = ns.Rack.plan
	if not (shown.out and plan and plan.stand == "past") then return false end
	local ll, lb, _, lt = RackRect("left")
	local _, _, rr = RackRect("right")
	return ll ~= nil and rr ~= nil and In(x, y, ll, lb, rr, lt)
end

-- Is the mouse over the bars: the housing, the rows' housing, a rack (each as the console keeps its rectangle)?
local function Over(x, y)
	local scale = UIParent:GetEffectiveScale()
	x, y = x / scale, y / scale
	local housing, rows = ns.Housing.rect, shown.rows
	return (housing ~= nil and In(x, y, housing[1], housing[2], housing[3], housing[4]))
		or (rows ~= nil and In(x, y, rows[1], rows[2], rows[3], rows[4]))
		or In(x, y, RackRect("right")) or In(x, y, RackRect("left")) or Between(x, y)
end

-- Whether the layout in use reveals its bars.
function W.Revealing()
	return shown.on
end

-- The housing and the racks go with their bars: a bar that comes and goes by a rule of its own ("when it shows")
-- takes the frame behind it along, as shown as the most shown bar it holds. Which bars each holds is read as the
-- console moves, never as they fade.
local with = { housing = {}, right = {}, left = {}, frames = { housing = {}, right = {}, left = {} }, held = {}, none = {} }

local function With()
	local V = Shy.Visible
	local held = with.held
	wipe(held)
	for key in pairs(SIDES) do
		wipe(with[key])
		wipe(with.frames[key])
		local rack = ns.Rack.frames and ns.Rack.frames[key]
		-- (The bars its frame is round: one, or both in one block.)
		for _, bar in ipairs(rack and ns.Rack.Placed(key) and ns.Rack.Holds(key) or with.none) do
			held[bar] = true
			-- (While the layout reveals its bars the racks are the reveal's.)
			local rule = not shown.on and RuleOf(bar)
			if rule then with[key][#with[key] + 1] = rule end
		end
		if with[key][1] then
			-- (Out of its drawer the rack is its own panel; in one, the drawer draws the panel that slides.)
			local d = racks[key]
			with.frames[key][1] = (d and d.on and d.panel) or rack
		end
	end
	wipe(with.housing)
	wipe(with.frames.housing)
	local rect = ns.Housing.rect
	if rect and ns.Housing.dock then
		local frames = with.frames.housing
		frames[1] = ns.Housing.dock
		frames[2] = ns.Housing.caps   -- (the dock's own gryphons, once it has drawn them)
		V.Ruled(function(def)
			local bar = def.frame
			local l, b, r, t = nil, nil, nil, nil
			if bar and not held[bar] then l, b, r, t = Console.Rect(bar) end
			-- (A bar whose middle stands in the housing is one of its rows.)
			if l and In((l + r) / 2, (b + t) / 2, rect[1], rect[2], rect[3], rect[4]) then
				with.housing[#with.housing + 1] = def.rule
			end
		end)
		-- (Bars 2 and 3 are the reveal's meanwhile: the housing stays for them as they come.)
		if shown.on then with.housing[#with.housing + 1] = REVEAL.id end
	end
	if with.told then return end
	with.told = true
	for _, key in ipairs({ "housing", "right", "left" }) do
		V.Follow("shydock-" .. key, {
			of = function() return with[key] end,
			frames = function() return with.frames[key] end,
			firm = key ~= "housing",
		})
	end
end

-- The layout came, went or moved: the reveal starts, stops (every frame its own alpha back) or follows, and what
-- goes with the bars is listed anew.
function W.Reveal()
	if not (driver and Shy.Visible) then return end
	local L = ns.Layout
	local role = L.IsActive() and Console.ROLE[L.Style()] or nil
	local on = role ~= nil and role.reveal == true
	local changed = on ~= shown.on
	shown.on = on
	-- (Just turned on, bars 2 and 3 may still stand where the last layout had them: the mouse is first looked at
	-- without them, and they are read after. W.Touch reads them again once they stand in this layout's places.)
	local fresh = changed and on
	if fresh then shown.rows = nil else Rows() end
	With()
	if reveal then
		reveal:Touch()
	else
		reveal = Shy.Visible.Wear(REVEAL.id, {
			title = "Bars", frames = Faded, over = Over, carry = true, firm = true, takes = REVEAL.why,
			rule = function() return REVEAL.rule end,
			shown = function() return shown.on end,
			onLevel = function(level)
				shown.out = level > 0
				ns.Housing.Grow(shown.rows and shown.rows[4] or nil, shown.on and level or 0)
			end,
		})
	end
	if changed then
		-- (The racks' drawers stand down for it, or come back: what goes with the bars is theirs to say.)
		EachRack(Apply)
		With()
		reveal:Touch()
	end
	if fresh then Rows() end
end

-- What the menu docks under: the deck while it's up, else the quests.
local function UnderQuests()
	local deck = ns.Deck and ns.Deck.base
	if deck and deck:IsShown() then return deck end
	local quests = Shy.HUD.Find("shyquest")
	if quests and quests:IsShown() then return quests end
	return nil
end

-- The drawers are made the first time they're wanted, so a screen without a console of ours builds none: the menu's
-- once a console is in use, a rack's once its rack is on the screen (or its pin is read or set). Made and applied in
-- the same call that shows them, never a frame late.
function W.Menu()
	if menu or not W.started then return menu end
	menu = Shy.Drawer.Create({
		id = "menu", title = "Menu", side = "top", default = "tucked", over = true, pad = 0,
		frames = MenuFrames, rect = MenuRect, grip = MenuGrip, carry = W.box,
		shown = function() return ns.Layout.IsActive() end,
		held = function() return not (T.db.menuDrawer and T.db.arrange) end,
		paneled = function() return (T.db.menuDrawer and T.db.arrange) or ns.Housed() end,
		catch = function() return not ns.Arrange.parked end,
		onOut = Rehang, onTucked = Rehang,
		help = "The game's menu and your bags.",
	})
	menu:Apply()
	Layer()
	return menu
end

-- A rack slides out away from the dock: the right one's grip is on its left, the left one's on its right.
function W.Rack(key)
	local d, side = racks[key], SIDE_OF[key]
	if d or not (W.started and side and ns.Rack.frames[key]) then return d end
	d = Shy.Drawer.Create({
		id = "rack-" .. key, title = "Side bar", default = "open", pad = 0, bars = true,
		-- (Its pull on the side facing its host, and hung from its bar: it goes where the bar goes, turned as it docks.)
		side = function() return RackSide(key, side) end,
		by = function() return RackBy(key) end,
		-- (The bars its rack is round: one, or both side bars in one block.)
		frames = function() return ns.Rack.Holds(key) end,
		rect = function() return RackRect(key) end,
		grip = function() return RackGrip(key, side) end,
		near = function() return Near(key) end,
		-- (The rack is a housing of the core's: the drawer slides it, and draws no panel of its own over it.)
		wrap = ns.Rack.Housing(key),
		housing = not ns.Rack.Housing(key) and ns.Rack.frames[key] or nil,
		-- (Not while its bar is off its dock: the rack stands round it where it is, with no drawer.)
		shown = function()
			return ns.Layout.IsActive() and not shown.on and ns.Rack.Placed(key) ~= nil and not ns.Rack.frames[key].shyOff
		end,
		help = function()
			if #ns.Rack.Holds(key) > 1 then return "Click to put these bars away, or to bring them back." end
			return "Click to put this bar away, or to bring it back."
		end,
	})
	racks[key] = d
	d:Apply()
	return d
end

-- Whatever is wanted now and not made yet.
function W.Made()
	if not (W.started and ns.Layout.IsActive()) then return end
	if not menu then W.Menu() end
	for key in pairs(SIDE_OF) do
		if racks[key] == nil and ns.Rack.frames[key] and ns.Rack.Placed(key) then W.Rack(key) end
	end
end

function W.Start()
	if not Shy.Drawer then return end
	W.revealer = Shy.Visible and Shy.Visible.driver or nil   -- (what steps the reveal: the kit's own clock)
	-- The menu's box: pull and tray as one piece of the HUD. It draws nothing (the drawer does) and takes no
	-- mouse but its mover's in layout mode and the pull's; Arrange.lua sizes it and gives it its home.
	W.box = Shy.HUD.Create({
		id = "shydock-menu", title = "Menu", name = "ShyDockMenu", group = "screen",
		width = Console.DECK, height = Console.PULL, hang = true, grip = false,
		layer = { hit = Hit, span = LAYER.span },
		-- Docked under the quests (the deck, while they stand in it): it goes where they go, and comes away only when
		-- you drag it off. With no quests up, it stands at its home under the map.
		dock = { to = UnderQuests, side = "BOTTOM", label = "Under the quests" },
		point = { "TOPRIGHT", "TOPRIGHT", -Console.CORNER, -Console.PLACEHOLDER },   -- placeholder until Arrange.lua gives it a home
		shown = function() return ns.Arrange.menu ~= nil end,
		away = function() return ns.Arrange.menu == nil end,
		-- (No switch: the menu stays on the screen with its drawer off. "Menu in a drawer" is a row in its panel.)
	})
	-- (Dragged, or carried along under the quests you hold: the menu's pull, panel and catcher hang on it, so the
	-- engine moves them with it. Let go, they are measured again: W.Touch.)
	W.started = true
	for _, name in ipairs({ "MicroMenuContainer", "BagsBar" }) do
		local frame = _G[name]
		if frame and frame.Layout then hooksecurefunc(frame, "Layout", W.Touch) end
	end
	driver = CreateFrame("Frame")
	for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
	Shy.Entered(driver)
	driver:SetScript("OnEvent", Shy.Clocked("ShyDock drawers: the game's news", function(_, event)
		-- A fight begins: the parked rows are brought back while they still may be; after it they are parked again.
		-- Rows that aren't parked (the drawer pinned out, or no drawer) have nothing to change as it begins.
		-- (Only their scale changes: Arrange.Park sets that alone, and nothing else is arranged again.)
		if event == "PLAYER_REGEN_DISABLED" then
			fighting = true
			if not ns.Arrange.parked then return end
			if ns.Arrange.On() then ns.Arrange.Park() end
			menu:Measure()   -- the catcher over them, at once
		elseif event == "PLAYER_REGEN_ENABLED" then
			fighting = false
			if ns.Arrange.On() and ns.Arrange.parked ~= W.Parked() then
				ns.Arrange.Park()
				menu:Measure()
			end
		end
		W.Touch()
	end))
	EventRegistry:RegisterCallback("EditMode.SavedLayouts", W.Touch, W)
	EventRegistry:RegisterCallback("EditMode.Exit", W.Touch, W)
	Shy:On("SHY_HUD_MOVED", W.Touch)
	Shy:On("SHY_CONSOLE", W.Touch)
	Shy:On("SHY_BAGS_OWNS", function(piece)
		if piece == "bagbar" then W.Apply() end
	end)
	W.Apply()
	-- Setup's picks for the racks wait for its reload when the layout they're for wasn't in use yet (ns.char.sides),
	-- once the game has handed out its layouts.
	if ns.char.sides then
		C_Timer.After(W.WAIT_PINS, function()
			if ns.char.sides and W.PinRacks(ns.char.sides) then ns.char.sides = nil end
		end)
	end
end
