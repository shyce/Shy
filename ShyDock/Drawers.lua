-- The drawers of our layouts: the game's menu with your bags, and one for each side bar (Shy.Drawer). Also the layouts
-- that only show the main bar until you point at it (W.Reveal).
--
-- "menu": the micro menu and the bag bar in one HUD box (W.box) that Arrange.lua places and sizes. Closed, only its
-- header shows. The rows are then "parked" by Arrange.lua, scaled down to almost nothing, so their hidden buttons can't
-- be clicked. With T.db.menuDrawer off it's always open and has no header.
--
-- "rack-right", "rack-left": a side bar and its rack (Rack.lua). The pull is a thin grip between the rack and its host,
-- the piece it's beside. It only shows while the mouse is on one of them. With both bars in one rack (rack.joined),
-- "rack-right" holds both and "rack-left" isn't used.
--
-- "Pinned" is Shy.Drawer's word for open, saved per Edit Mode layout.
-- The action bars are protected, so they are only faded. Drawers read the rects of the game's frames and are never
-- anchored to them.

local ADDON, ns = ...
local T = ns.T
local UI, Console = Shy.UI, ns.Console
local max, min = math.max, math.min

local W = {}
ns.Drawers = W
W.WAIT_PINS = 5   -- seconds after login before setup's picks for the side bars are pinned, so the layouts have loaded

local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
	"PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }

local menu, racks = nil, {}
local driver
local SIDE_OF = { right = 1, left = -1 }

-- Whether both side bars share a rack. `fresh` makes a new plan, for reading or setting a pin before the racks have
-- caught up with a new layout.
local function Joined(fresh)
	local g = not fresh and ns.Rack.plan or nil
	if fresh and ns.Layout.IsActive() then g = ns.Layout.Plan() end
	return g ~= nil and g.rack.joined == true
end

-- Runs fn on both side bar drawers. When a bar changes drawers, the one giving it up has to go first.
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

-- Whether ShyBags hides the game's bag bar.
local function BagsGone()
	local bags = Shy.addons.Bags
	return bags ~= nil and bags.owns.bagbar == true
end

-- Returns the rect of the open menu, without its header. Arrange.lua's numbers come first, because the rows' rects
-- are wrong while they're parked. nil if there's no menu on screen, false while a rect is secret.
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

-- Returns the rect of the menu's header.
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

-- Frame levels inside the menu's box, and `span`, how many it takes in all. The game puts the micro menu 50 levels above
-- its parent, so the header is well above that. `theirs` marks a row as the game's frame for Shy.Layers.
local LAYER = { panel = 1, rows = 2, pull = 72, span = 96, theirs = { theirs = true } }
local rowed = {}   -- the game's rows whose level we set

-- Sets the levels, and gives back rows the menu no longer holds.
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

-- Whether the mouse is on the menu. The open panel can be outside its box.
local function Hit()
	if menu and (Over(menu.pull) or Over(menu.panel)) then return true end
	return W.box ~= nil and Over(W.box)
end

-- The rack's rect as if the drawer were open.
local function RackRect(key)
	return ns.Rack.Placed(key)
end

-- The rect of each rack's host in UIParent units, plus `side`. RackGrip fills it for Near.
local hosts = {}

-- The way a drawer closes, by the side of its host it's docked on.
local FACING = { RIGHT = "left", LEFT = "right", TOP = "bottom", BOTTOM = "top" }

-- For one of ShyBars' side bars docked to another piece: returns its box, its housing and its host. Else nil.
local function Docked(key)
	local box, group = ns.Rack.Flyout(key)
	local host = box and group and Shy.HUD.HostOf(box)
	if not (host and FACING[box.dockedOn]) then return nil end
	return box, group, host
end

-- Returns which side of its host the rack is on (1 right, -1 left), and the host's rect with x from the screen's middle.
local function Outward(side)
	local g = ns.Rack.plan or ns.Layout.Plan()
	local dock = g.rack.slots and g.rack.slots[side] and ns.Rack.Dock(g, side) or nil
	return dock and dock.turned and -side or side, dock and dock.host or Console.Host(g, side)
end

-- The dock (see Rack.lua) of a side bar that lies along the top of chat or the meter. nil in other layouts.
local function Roofed(side)
	local g = ns.Rack.plan or ns.Layout.Plan()
	if g.rack.by ~= "roofs" then return nil end
	return ns.Rack.Dock(g, side)
end

-- The way the drawer closes, toward its host.
local function RackSide(key, side)
	local box = Docked(key)
	if box then return FACING[box.dockedOn] end
	local along = Roofed(side)
	if along then return along.under and "top" or "bottom" end
	return Outward(side) > 0 and "left" or "right"
end

-- What the grip is anchored to, so it moves with a docked bar.
local function RackBy(key)
	return (Docked(key))
end

-- The grip's rect for a docked bar: centred on the gap between the bar and its host, as long as the edge they share.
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

-- Returns the grip's rect, or nil while the rack is hidden.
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
	local out, host = Outward(side)
	local half = UIParent:GetWidth() / 2
	local at = hosts[key] or {}
	at[1], at[2], at[3], at[4], at.side = host[1] + half, host[2], host[3] + half, host[4], side
	hosts[key] = at
	local centre = (out > 0 and l or r) - out * Console.SEAM / 2
	return centre - Console.GRIP / 2, host[2], centre + Console.GRIP / 2, host[4]
end

-- Whether the mouse is on the rack's host. The gryphon counts too, because the mouse crosses it on the way to the rack.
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

-- Whether the menu's rows should be parked: the drawer is fully closed and you're out of combat. In combat the game's
-- frames can't be scaled, so they keep their size and a frame over them catches the clicks.
local fighting = false
function W.Parked()
	return menu ~= nil and menu.on and not fighting and T.db.menuDrawer and T.db.arrange
		and menu.want ~= true and menu.level <= 0
end

-- Whether the menu is open now. Edit Mode opens it without pinning it.
function W.Out()
	return menu ~= nil and menu.want == true
end

-- Runs when the menu starts to open or has closed. Arrange parks the rows or brings them back.
local function Rehang()
	if ns.Arrange.On() then ns.Arrange.Apply("drawer") end
end

-- Everything the drawers' places depend on, as a flat list of numbers and booleans: at the last W.Touch, and now. The
-- two tables are reused.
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
	-- For the reveal. These bars can move without the housing changing.
	n = Put(into, n, W.RowsRect())
	local L = ns.Layout
	local role = L.IsActive() and Console.ROLE[L.Style()] or nil
	into[n + 1], into[n + 2], into[n + 3] = W.Parked() and true or false, Joined(), role ~= nil and role.reveal == true
	return n + 3
end

-- Places the drawers again, if anything they depend on moved. It's called for many things that don't move them.
-- Arrange.lua calls it right after placing the menu, so its header doesn't lag a frame behind.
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

-- Call after the racks moved, showed or hid. A drawer that's sliding keeps sliding.
function W.Sync()
	W.Made()
	EachRack(Sync)
	W.Reveal()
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

-- Whether a side bar's drawer is pinned open. key: "right" or "left". Without our layout it's always true.
function W.RackOut(key)
	if not ns.Layout.IsActive() then return true end
	local d = W.Rack(Joined(true) and "right" or key)
	if not d then return true end
	return d:IsOpen() == true
end

-- Whether this side bar has a drawer to itself.
function W.RackThere(key)
	local d = racks[key]
	return d ~= nil and d.on == true and not Joined(true)
end

-- Whether both side bars share a drawer.
function W.BlockThere()
	local d = racks.right
	return d ~= nil and d.on == true and Joined(true)
end

-- Pins the side bars' drawers from { right = open, left = open }. nil leaves that side alone. A shared drawer opens if
-- either is true. Returns false without our layout, since pins are saved per layout.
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

-- The reveal, for layouts with `reveal` in Console.ROLE. Only the main bar shows. The others fade in while you point at
-- the bars, carry something to drop on one, or are in Edit Mode, and the main bars' panel grows around them.
-- It's a Shy.Visible piece with a fixed rule. While it's on it replaces any rule you set for those bars, and the side
-- bars have no drawers. The bars are only faded, so their keys keep working.
local REVEAL = { id = "shydock-reveal", rule = { when = { point = true }, rest = 0 },
	why = "Your layout shows this bar when you point at your bars." }
local ROWS = { "bar2", "bar3" }

-- The bar's frame, ours or the game's, or nil.
local function RowFrame(id)
	local bar = Shy.Bars.Get(id)
	return bar and bar.frame or nil
end

-- What to fade for a bar. For ShyBars' bars it's the HUD box, because the housing behind it follows the box's alpha.
local function Faded1(frame)
	for _, bar in ipairs(Shy.Bars.List()) do
		if bar.frame == frame then
			local box = Shy.HUD.Find(bar.rule)
			if box and not box.foreign then return box end
		end
	end
	return frame
end

-- The bar's Shy.Visible id, or nil if the frame isn't a bar.
local function RuleOf(frame)
	for _, bar in ipairs(Shy.Bars.List()) do
		if bar.frame == frame then return bar.rule end
	end
	return nil
end
local shown = { on = false }
local reveal
local faded, rowsAt = {}, {}

-- Returns the frames the reveal fades, always in the same table.
local function Faded()
	local n = 0
	for _, id in ipairs(ROWS) do
		local frame = RowFrame(id)
		if frame then n = n + 1; faded[n] = Faded1(frame) end
	end
	for key, side in pairs(SIDE_OF) do
		local bar = ns.Layout.RackBar(side)
		if bar then n = n + 1; faded[n] = Faded1(bar) end
		local rack = ns.Rack.frames and ns.Rack.frames[key]
		if rack then n = n + 1; faded[n] = rack end
	end
	for i = n + 1, #faded do faded[i] = nil end
	return faded
end

-- Returns one rect around the bars above the main bar, nil if none show, or false while one is secret.
local RACK_ROWS = { "bar4", "bar5" }   -- counted too in layouts that stack the side bars above bars 2 and 3
function W.RowsRect()
	local l, b, r, t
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

-- Updates shown.rows: that rect with the panel's margins, or nil. It's where the mouse brings the bars in, and how far
-- the panel grows.
local function Rows()
	local l, b, r, t = W.RowsRect()
	if l == false then return end
	if not (l and shown.on and ns.Housed()) then
		shown.rows = nil
		return
	end
	rowsAt[1], rowsAt[2], rowsAt[3], rowsAt[4] = Console.Wrap(l, b, r, t)
	shown.rows = rowsAt
end

local function In(x, y, l, b, r, t)
	return l ~= nil and x >= l and x <= r and y >= b and y <= t
end

-- Whether the mouse is between the two side bars, in layouts that put your unit frames there. You cross those frames to
-- reach a side bar, and the bars shouldn't fade on the way.
local function Between(x, y)
	local plan = ns.Rack.plan
	if not (shown.out and plan and plan.stand == "past") then return false end
	local ll, lb, _, lt = RackRect("left")
	local _, _, rr = RackRect("right")
	return ll ~= nil and rr ~= nil and In(x, y, ll, lb, rr, lt)
end

-- Whether the mouse is on the bars. x, y: the raw cursor position.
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

-- Panels fade with their bars, when you've set when a bar shows. A panel is as visible as its most visible bar.
--   housing, right, left   lists of Shy.Visible ids of the bars in that panel
--   frames                 the frames to fade for each
--   held                   bar frame -> true for bars in a rack
local with = { housing = {}, right = {}, left = {}, frames = { housing = {}, right = {}, left = {} }, held = {}, none = {} }

-- Fills the lists. The first call registers them with V.Follow, which reads them on every fade.
local function With()
	local V = Shy.Visible
	local held = with.held
	wipe(held)
	for key in pairs(SIDE_OF) do
		wipe(with[key])
		wipe(with.frames[key])
		local rack = ns.Rack.frames and ns.Rack.frames[key]
		for _, bar in ipairs(rack and ns.Rack.Placed(key) and ns.Rack.Holds(key) or with.none) do
			held[bar] = true
			-- During the reveal, that fades the racks.
			local rule = not shown.on and RuleOf(bar)
			if rule then with[key][#with[key] + 1] = rule end
		end
		if with[key][1] then
			-- A drawer that draws a panel hides the rack's.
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
		frames[2] = ns.Housing.caps   -- the gryphons, or nil until they're drawn
		V.Ruled(function(def)
			local bar = def.frame
			local l, b, r, t = nil, nil, nil, nil
			if bar and not held[bar] then l, b, r, t = Console.Rect(bar) end
			-- A bar is in the panel if its middle is.
			if l and In((l + r) / 2, (b + t) / 2, rect[1], rect[2], rect[3], rect[4]) then
				with.housing[#with.housing + 1] = def.rule
			end
		end)
		-- Keeps the panel visible while the reveal shows bars 2 and 3.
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

-- Turns the reveal on or off for the layout in use, and reads the bars' rects and panels again. Call after either moved.
function W.Reveal()
	if not (driver and Shy.Visible) then return end
	local L = ns.Layout
	local role = L.IsActive() and Console.ROLE[L.Style()] or nil
	local on = role ~= nil and role.reveal == true
	local changed = on ~= shown.on
	shown.on = on
	-- Right after turning on, bars 2 and 3 may still be where the last layout had them, so the first mouse check skips
	-- them. W.Touch reads them again once they've moved.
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
		-- The drawers turn off for the reveal or come back after it, which changes the lists in With.
		EachRack(Apply)
		With()
		reveal:Touch()
	end
	if fresh then Rows() end
end

-- What the menu docks under: the deck (Deck.lua) while it shows, else ShyQuest's quests, else nil.
local function UnderQuests()
	local deck = ns.Deck and ns.Deck.base
	if deck and deck:IsShown() then return deck end
	local quests = Shy.HUD.Find("shyquest")
	if quests and quests:IsShown() then return quests end
	return nil
end

-- W.Menu and W.Rack return a drawer, making it on the first call, so a screen without our layout has none. nil before
-- W.Start.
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

function W.Rack(key)
	local d, side = racks[key], SIDE_OF[key]
	if d or not (W.started and side and ns.Rack.frames[key]) then return d end
	d = Shy.Drawer.Create({
		id = "rack-" .. key, title = "Side bar", default = "open", pad = 0, bars = true,
		side = function() return RackSide(key, side) end,
		by = function() return RackBy(key) end,
		frames = function() return ns.Rack.Holds(key) end,
		rect = function() return RackRect(key) end,
		grip = function() return RackGrip(key, side) end,
		near = function() return Near(key) end,
		-- wrap: the drawer slides the rack itself. housing: it hides the rack and slides a separate panel.
		wrap = ns.Rack.Housing(key),
		housing = not ns.Rack.Housing(key) and ns.Rack.frames[key] or nil,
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

-- Makes the drawers that are needed now.
function W.Made()
	if not (W.started and ns.Layout.IsActive()) then return end
	if not menu then W.Menu() end
	for key in pairs(SIDE_OF) do
		if racks[key] == nil and ns.Rack.frames[key] and ns.Rack.Placed(key) then W.Rack(key) end
	end
end

function W.Start()
	if not Shy.Drawer then return end
	W.revealer = Shy.Visible and Shy.Visible.driver or nil   -- the frame whose OnUpdate fades the reveal
	-- An invisible box around the menu. The drawer draws everything.
	W.box = Shy.HUD.Create({
		id = "shydock-menu", title = "Menu", name = "ShyDockMenu", group = "screen",
		width = Console.DECK, height = Console.PULL, hang = true, grip = false,
		layer = { hit = Hit, span = LAYER.span },
		-- Without quests on screen it goes under the minimap.
		dock = { to = UnderQuests, side = "BOTTOM", label = "Under the quests" },
		point = { "TOPRIGHT", "TOPRIGHT", -Console.CORNER, -Console.PLACEHOLDER },   -- until Arrange.lua places it
		shown = function() return ns.Arrange.menu ~= nil end,
		away = function() return ns.Arrange.menu == nil end,
	})
	W.box.parts = function() return menu and { menu.panel, menu.pull } or {} end
	W.started = true
	for _, name in ipairs({ "MicroMenuContainer", "BagsBar" }) do
		local frame = _G[name]
		if frame and frame.Layout then hooksecurefunc(frame, "Layout", W.Touch) end
	end
	driver = CreateFrame("Frame")
	for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
	Shy.Entered(driver)
	driver:SetScript("OnEvent", Shy.Clocked("ShyDock drawers: the game's news", function(_, event)
		-- Parked rows get their size back as combat starts, the last moment they can be scaled, and are parked again
		-- after it.
		if event == "PLAYER_REGEN_DISABLED" then
			fighting = true
			if not ns.Arrange.parked then return end
			if ns.Arrange.On() then ns.Arrange.Park() end
			menu:Measure()   -- puts the click catcher over them now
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
	-- Setup saves its picks here if the layout wasn't in use yet when you made them.
	if ns.char.sides then
		C_Timer.After(W.WAIT_PINS, function()
			if ns.char.sides and W.PinRacks(ns.char.sides) then ns.char.sides = nil end
		end)
	end
end
