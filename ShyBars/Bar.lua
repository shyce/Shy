-- A bar: a secure frame of our buttons, standing in a piece of the screen of the core's (Shy.HUD) and wearing its
-- "when it shows" rules (Shy.Visible). The piece moves, docks and fades it like any other. The bar lays its buttons
-- out in a grid: so many a row, rows stacked the way it grows, each row stood a little further along (its stagger).
-- Dragging its edge lays the buttons in more or fewer rows; their size is a setting of its own.
--
-- The game guards secure frames in a fight: whatever would change one waits for the fight's end (ns.Safe), and the
-- bar says so (bar.pending). Nothing locks the rest of the screen meanwhile.
--
--   Bar.Build()               every bar that is on and not made yet, made (after the fight, in one)
--   Bar.Get(id) / Bar.List()  a bar made, by id ("bar2") / every bar made, in order
--   Bar.Apply(bar)            a bar as its settings say: shown or not, its buttons laid, sized and dressed
--   Bar.ApplyAll()            every bar made
--   Bar.Measure(set, columns) -> width, height, columns, rows   the size a bar's settings take (columns: as asked,
--                             else the settings'), in its own units
--   Bar.Place(set, index, columns, rows) -> point, x, y   where a button stands on its bar, from that corner
--   Bar.PagerAt(set, side) -> point, relative, x, y, width, height   where one of the main bar's page capsules
--                             stands past an end of its box, and its size (side 1 forward, -1 back);
--                             Bar.Paged(set) whether it has them
--   Bar.GROW                  the ways a bar fills ("rightdown": a row to the right, rows going down; "downright":
--                             a column down, columns going right, as the game's bars down the screen's side)
--   Bar.Provide()             the family's list of bars (Shy.Bars) is ours while our bars are on, the game's else
--   Bar.Columns(set, width, height) -> columns   how many a row fit a size: the width when given, else the height
--   Bar.Flyout(bar) -> "UP" | "DOWN" | "LEFT" | "RIGHT"   which way its flyouts open: away from the nearest edge
--   Bar.HIDE                  the bar's own hard hides, as a state driver's rule
--   Bar.Art(bar)              the game's main bar art behind the main bar, where the look wears the game's buttons;
--                             and whether the bar has bar art at all (bar.row: none, its buttons wear the game's
--                             add-row art)
--
-- A bar holds what Shy.Bars says of one: id, kind, title, name, command, rule ("shybars.<id>": the rule its piece
-- wears), frame, cells ({ button, index, command, slot, ours } each), and Shown(), Visible(), Grid(), Hides(),
-- Extras().

local ADDON, ns = ...
local T = ns.T
local HUD, UI = Shy.HUD, Shy.UI
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local Bar = {}
ns.Bar = Bar

-- The game's main bar goes away while a vehicle with its own interface or a pet battle puts up a bar of its own
-- (ActionBarController): ours too. Every other bar the game puts up for what you control, ours page to
-- (Override.lua).
Bar.HIDE = "[petbattle][vehicleui] hide; show"

-- right: buttons go to the right (else to the left); down: downward (else upward). columns: the buttons fill a
-- column first and the columns stand side by side (the game's bars down the screen's side); else a row first.
local GROW = {
	rightdown = { right = true, down = true },
	rightup = { right = true, down = false },
	leftdown = { right = false, down = true },
	leftup = { right = false, down = false },
	downright = { right = true, down = true, columns = true },
	downleft = { right = false, down = true, columns = true },
	upright = { right = true, down = false, columns = true },
	upleft = { right = false, down = false, columns = true },
}
Bar.GROW = GROW

local NONE = {}
local made, list = {}, {}

local function Set(bar)
	return T.db.bars[bar.id]
end

---------------------------------------------------------------------------
-- The grid
---------------------------------------------------------------------------

local function Count(set)
	return max(1, min(NUM_ACTIONBAR_BUTTONS, set.buttons or NUM_ACTIONBAR_BUTTONS))
end

-- The main bar's page caps (Pager.lua): a steel half at each end, back at the start and forward at the end. Each lies
-- flat a little over the end button's border and reaches past it into the margin a housing keeps round the bar,
-- clear of the seam's far side, so the bar's box stays its buttons'. PAGE: a cap's thickness over a button's size;
-- PAGER: its thickness over its length, the art's; OVER: how much of it lies on the button, over a button's size.
Bar.PAGE = 10 / 45
Bar.PAGER = 10 / 24
Bar.OVER = 3 / 45
local function Paged(set) return set.pager == true and set.switch == true end
Bar.Paged = Paged

-- A cap's thickness, length and the part of it on the button, for buttons of `size`.
local function Capsule(size)
	local thick = max(1, floor(size * Bar.PAGE + 0.5))
	return thick, floor(thick / Bar.PAGER + 0.5), floor(size * Bar.OVER + 0.5)
end

-- (Filled a column first, as many rows as `columns` asks for, and as many columns as those rows take: the game's
-- own count for a bar down the side.)
function Bar.Measure(set, columns)
	local n = Count(set)
	columns = max(1, min(n, columns or set.columns or n))
	local rows = ceil(n / columns)
	local down = (GROW[set.grow] or GROW.rightdown).columns
	if down then columns = ceil(n / rows) end
	local size, gap, pad = set.size, set.spacing, set.padding
	local width = 2 * pad + columns * size + (columns - 1) * gap
	local height = 2 * pad + rows * size + (rows - 1) * gap
	-- (Each row stands a little further along; filled by columns, each column a little further down.)
	if down then height = height + (columns - 1) * set.stagger else width = width + (rows - 1) * set.stagger end
	return width, height, columns, rows
end

-- Where a page cap stands by its bar and its size: point, the bar's point it hangs from, x, y, width, height. side 1
-- is the forward one (at a row's right end, a column's top), -1 the back one. Each is in the middle of its end,
-- across the bar, its OVER on the end button.
function Bar.PagerAt(set, side)
	local thick, long, over = Capsule(set.size)
	if (GROW[set.grow] or GROW.rightdown).columns then
		if side > 0 then return "BOTTOM", "TOP", 0, -over, long, thick end
		return "TOP", "BOTTOM", 0, over, long, thick
	end
	if side > 0 then return "LEFT", "RIGHT", -over, 0, thick, long end
	return "RIGHT", "LEFT", over, 0, thick, long
end

function Bar.Place(set, index, columns, rows)
	local grow = GROW[set.grow] or GROW.rightdown
	local row, column
	if grow.columns then
		column, row = floor((index - 1) / rows), (index - 1) % rows
	else
		row, column = floor((index - 1) / columns), (index - 1) % columns
	end
	local step = set.size + set.spacing
	local x = set.padding + column * step
	local y = set.padding + row * step
	if grow.columns then y = y + column * set.stagger else x = x + row * set.stagger end
	local point = (grow.down and "TOP" or "BOTTOM") .. (grow.right and "LEFT" or "RIGHT")
	return point, grow.right and x or -x, grow.down and -y or y
end

-- The most a row that fits the width (to the nearest button), else the rows that fit the height.
function Bar.Columns(set, width, height)
	local n = Count(set)
	local half = (set.size + set.spacing) / 2
	if width then
		for columns = n, 1, -1 do
			if Bar.Measure(set, columns) <= width + half then return columns end
		end
		return 1
	end
	if height then
		local rows = max(1, min(n, floor((height - 2 * set.padding + set.spacing) / (set.size + set.spacing) + 0.5)))
		return ceil(n / rows)
	end
	return max(1, min(n, set.columns))
end

---------------------------------------------------------------------------
-- What the family reads of a bar (Shy.Bars' shape)
---------------------------------------------------------------------------

local Shape = {}
Shape.__index = Shape

local function Known(v)
	if v == nil or issecretvalue(v) then return nil end
	return v
end

function Shape:Shown()
	return Known(self.box:IsShown()) == true and Known(self.frame:IsShown()) == true
end
function Shape:Visible()
	return Known(self.frame:IsVisible())
end
function Shape:Grid()
	local set = Set(self)
	local _, _, columns, rows = Bar.Measure(set)
	local grow = GROW[set.grow] or GROW.rightdown
	-- (Filled by rows, its lines are rows; by columns, columns.)
	local across = not grow.columns
	return across, across and rows or columns, Count(set), grow.right, not grow.down
end
function Shape:Hides()
	return Shy.Visible ~= nil and Shy.Visible.Choice(self.box.id) ~= "always"
end
-- (The main bar's page capsules, while they show.)
function Shape:Extras()
	if self.id == "bar1" and ns.Pager then return ns.Pager.Extras() end
	return NONE
end

---------------------------------------------------------------------------
-- Laying it out
---------------------------------------------------------------------------

-- Away from the nearest edge: a bar one button wide opens sideways, any other up or down.
function Bar.Flyout(bar)
	local left, bottom, right, top = UI.ScreenRect(bar.box, true)
	local width, height = UIParent:GetWidth(), UIParent:GetHeight()
	local _, _, columns = Bar.Measure(Set(bar))
	if not left then return columns == 1 and "LEFT" or "UP" end
	if columns == 1 then
		return (left + right) / 2 > width / 2 and "LEFT" or "RIGHT"
	end
	return (bottom + top) / 2 > height / 2 and "DOWN" or "UP"
end

-- The game's own "Lock Action Bars" and its pickup key (Options, Action Bars): locked, a button comes off its bar
-- only with that key held. false for no key.
local PICKUP = { SHIFT = "shift", CTRL = "ctrl", ALT = "alt" }
local function Lock()
	return GetCVarBool("lockActionBars") and true or false, PICKUP[GetModifiedClick("PICKUPACTION")] or false
end

-- What a button wears: the addon's text and range settings, one table for all of them. (Empty buttons are each
-- bar's own: Lay sets them.)
local dress = {}
local function Dress()
	local db = T.db
	dress.keys, dress.macros, dress.counts, dress.numbers = db.keys, db.macros, db.counts, db.numbers
	dress.range = db.range
	dress.lock, dress.pickup = Lock()
	dress.gloss, dress.frames, dress.active, dress.tips = db.gloss, db.frames, db.active, db.tips
	dress.afford, dress.affordColor, dress.fit, dress.casts = db.afford, db.affordColor, db.fit, db.casts
	return dress
end

local function Mouse(bar)
	local takes = bar.mouse ~= false and not Set(bar).through
	if bar.mouseTakes == takes then return end
	bar.mouseTakes = takes
	for _, cell in ipairs(bar.cells) do cell.button:EnableMouse(takes) end
end

---------------------------------------------------------------------------
-- The game's bar art
---------------------------------------------------------------------------

-- Where the buttons wear the game's own art (Shy.Slot.GameBar), the main bar wears the game's main bar art as its own
-- bar has it: its frame round the buttons, and a divider between two buttons in one row standing close. On the game's
-- own layouts only (the housing stands round the bars on the console's), and not while the layout in use hides the
-- game's bar art (its main bar keeps that setting: hideBarArt). The frame and dividers wear the game's metal, as the
-- game's bars do in the look.
local ART = { main = "bar1" }

local function Divider(bar, i)
	local all = bar.art.dividers
	local d = all[i]
	if d then return d end
	local holder = bar.art.holder
	d = { top = holder:CreateTexture(nil, "ARTWORK"), bottom = holder:CreateTexture(nil, "ARTWORK"),
		center = holder:CreateTexture(nil, "ARTWORK") }
	all[i] = d
	return d
end

-- (The game's frames beside it, the menu's and the bags', wear the look's metal only through the skin: without it all
-- three stay as the game ships them, one metal. "The game's" frames picked by name: as the client draws it.)
local PLAIN = { 1, 1, 1 }
local function Metal(t)
	local color, grey = Shy.Slot.GameMetal()
	if not Shy.addons.Skin or Shy.Slot.Style() == "native" then color, grey = PLAIN, false end
	t:SetDesaturated(grey)
	t:SetVertexColor(color[1], color[2], color[3])
end

-- Whether the game's main bar hides its art, and whether the layout in use is one of the game's (with the console
-- here; without it, every layout is).
local function GameWay()
	local main = rawget(_G, "MainActionBar")
	local hidden = main and rawget(main, "hideBarArt")
	if issecretvalue(hidden) then hidden = false end
	local console = Shy.Console
	return hidden and true or false, not console.Present() or console.GameLayout() == true
end

-- Whether the bar has no bar art, as the game says it of its own bars (bar.row). On the game's layouts: every bar but
-- the main one, and the main one too where the layout hides its art; its buttons wear the add-row art (Button.Row).
-- On any other layout every bar's buttons wear the main bar's.
function Bar.Row(bar)
	local hidden, where = GameWay()
	return where and not (bar.id == ART.main and not hidden)
end

-- (Out of a fight only: anchored on the secure bar.)
function Bar.Art(bar)
	local game = bar.id == ART.main and Shy.Slot.GameBar() or nil
	local hidden, where = GameWay()
	local set = Set(bar)
	local on = game ~= nil and not hidden and where and set.on == true
	local row = Bar.Row(bar)
	if bar.row ~= row then
		bar.row = row
		for _, cell in ipairs(bar.cells) do ns.Button.Row(cell.button, row) end
	end
	if not on then
		if bar.art then
			bar.art.frame:Hide()
			bar.art.holder:Hide()
		end
		return
	end
	if not bar.art then
		local holder = CreateFrame("Frame", nil, bar.frame)
		holder:SetAllPoints(bar.frame)
		bar.art = { frame = bar.frame:CreateTexture(nil, "BACKGROUND", nil, -3), holder = holder, dividers = {} }
	end
	local art = bar.art
	-- (The game's art is drawn for its 45-unit button: here at the bar's own size.)
	local k = set.size / game.button
	local pad, out = set.padding, game.out
	local frame = art.frame
	frame:SetAtlas(game.frame)
	frame:SetScale(k)
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", bar.frame, "TOPLEFT", pad / k - out[1], -pad / k + out[2])
	frame:SetPoint("BOTTOMRIGHT", bar.frame, "BOTTOMRIGHT", -pad / k + out[3], pad / k - out[4])
	Metal(frame)
	frame:Show()
	-- The dividers: above the buttons, under their words.
	art.holder:SetFrameLevel(bar.frame:GetFrameLevel() + 2)
	local d = game.divider
	local n = max(1, min(NUM_ACTIONBAR_BUTTONS, set.buttons or NUM_ACTIONBAR_BUTTONS))
	local _, _, _, rows = Bar.Measure(set)
	local split = rows == 1 and set.spacing <= d.gap * k + 0.01
	local used = 0
	if split then
		local width = d.width * k
		local capTop, capBottom = C_Texture.GetAtlasInfo(d.top), C_Texture.GetAtlasInfo(d.bottom)
		local topTall = (capTop and capTop.height or d.width) * k
		local bottomTall = (capBottom and capBottom.height or d.width) * k
		-- (Each between two buttons, at the left edge of the one further right.)
		local right = (GROW[set.grow] or GROW.rightdown).right
		for i = 2, n do
			local button = bar.cells[right and i or i - 1].button
			used = used + 1
			local one = Divider(bar, used)
			one.top:SetAtlas(d.top)
			one.top:ClearAllPoints()
			one.top:SetPoint("TOPRIGHT", button, "TOPLEFT", d.over * k, 0)
			one.top:SetSize(width, topTall)
			one.bottom:SetAtlas(d.bottom)
			one.bottom:ClearAllPoints()
			one.bottom:SetPoint("BOTTOMRIGHT", button, "BOTTOMLEFT", d.over * k, 0)
			one.bottom:SetSize(width, bottomTall)
			one.center:SetAtlas(d.center)
			one.center:ClearAllPoints()
			one.center:SetPoint("TOPLEFT", one.top, "BOTTOMLEFT", 0, 0)
			one.center:SetPoint("BOTTOMRIGHT", one.bottom, "TOPRIGHT", 0, 0)
			for _, t in pairs(one) do
				Metal(t)
				t:Show()
			end
		end
	end
	for i = used + 1, #art.dividers do
		for _, t in pairs(art.dividers[i]) do t:Hide() end
	end
	art.holder:Show()
end

-- (Out of a fight only: every call here touches a secure frame.)
local function Lay(bar, deferTouch)
	bar.pending = nil
	local set = Set(bar)
	local n = Count(set)
	local width, height, columns, rows = Bar.Measure(set)
	local flyout = Bar.Flyout(bar)
	local opts = Dress()
	opts.empty = set.empty
	local resized = false
	for i, cell in ipairs(bar.cells) do
		local button = cell.button
		if i <= n then
			if ns.Button.Size(button, set.size, true) then resized = true end
			local point, x, y = Bar.Place(set, i, columns, rows)
			button:ClearAllPoints()
			button:SetPoint(point, bar.frame, point, x, y)
			if button:GetAttribute("flyoutDirection") ~= flyout then button:SetAttribute("flyoutDirection", flyout) end
			ns.Button.Apply(button, opts)
			if not button:IsShown() then button:Show() end
		else
			if button:IsShown() then button:Hide() end
		end
	end
	if resized then Shy.Skin.Reword() end
	Mouse(bar)
	HUD.Resize(bar.box, width, height)
	HUD.Update(bar.box)
	if bar.id == "bar1" and ns.Pager then ns.Pager.Apply() end
	Bar.Art(bar)
	if ns.Paging then ns.Paging.Apply(bar) end
	if not deferTouch then Shy.Bars.Touch() end
end

function Bar.Apply(bar, deferTouch)
	-- In combat, HUD.Update handles box visibility now and Lay waits for combat end.
	-- Out of combat, Lay runs immediately and calls HUD.Update itself.
	if not ns.Safe(bar, function() Lay(bar, deferTouch) end) then
		HUD.Update(bar.box)
		bar.pending = true
	end
end

function Bar.ApplyAll()
	for _, bar in ipairs(list) do Bar.Apply(bar, true) end
	Shy.Bars.Touch()
end

-- The game's bar art again as the look, the layout or the console changes.
local function ArtAgain()
	for _, bar in ipairs(list) do ns.Safe("art:" .. bar.id, function() Bar.Art(bar) end) end
end
for _, name in ipairs({ "SHY_THEME", "SHY_LAYOUTS", "SHY_CONSOLE", "SHY_HUD_THEIRS", "SHY_SLOT_STYLE", "SHY_SLEPT",
	"SHY_JOINED" }) do
	Shy:On(name, Shy.Clocked("ShyBars: the game's bar art", ArtAgain))
end

-- The game's lock or its pickup key changed: every button follows.
local function Relock()
	local lock, pickup = Lock()
	for _, bar in ipairs(list) do
		for _, cell in ipairs(bar.cells) do ns.Button.Relock(cell.button, lock, pickup) end
	end
end
Relock = Shy.Clocked("ShyBars: the game's lock", Relock)
local locks = CreateFrame("Frame")
locks:RegisterEvent("CVAR_UPDATE")
locks:RegisterEvent("UPDATE_BINDINGS")   -- (the pickup key is kept with the key binds)
locks:SetScript("OnEvent", function(_, event, name)
	if event == "CVAR_UPDATE" and name ~= "lockActionBars" then return end
	Relock()
end)
Settings.SetOnValueChangedCallback("PICKUPACTION", function() Relock() end)

-- Only the way its flyouts open, as the bar is moved.
local function Turn(bar)
	local flyout = Bar.Flyout(bar)
	for _, cell in ipairs(bar.cells) do
		if cell.button:GetAttribute("flyoutDirection") ~= flyout then cell.button:SetAttribute("flyoutDirection", flyout) end
	end
end

---------------------------------------------------------------------------
-- Its edge, dragged
---------------------------------------------------------------------------

-- Its edges take hold only while you hold Shift, so a press meant for a button never reshapes the bar. Edit Mode
-- holds them as it holds every piece, and a drag under way keeps its handle as Shift is let go.
local NO_HANDLES = {}
local function Handles(bar)
	if HUD.IsUnlocked() or IsShiftKeyDown() or bar.held then return nil end
	return NO_HANDLES
end

-- Shift pressed or let go: the bars' handles come or go.
local shift = CreateFrame("Frame")
shift:RegisterEvent("MODIFIER_STATE_CHANGED")
shift:SetScript("OnEvent", Shy.Clocked("ShyBars: handles on Shift", function(_, _, key)
	if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
	for _, bar in ipairs(list) do
		local grip = HUD.Grip(bar.box)
		if grip then grip:Follow() end
	end
end))

-- The grip asks for a bar wider or taller (its own units, since it was taken hold of): the buttons are laid again
-- in as many a row as fit, live. What lies opposite the handle stays where it was.
local function Reshape(bar, wider, taller, phase, point)
	if phase == "start" then
		bar.held = true
		bar.shaping = nil
		if InCombatLockdown() then return end
		local width, height, columns = Bar.Measure(Set(bar))
		bar.shaping = { width = width, height = height, columns = columns, hold = HUD.Hold(bar.box, point) }
		return
	end
	if phase == "stop" then
		bar.held = nil
		-- (Shift let go during the drag: its handles go once it's over.)
		C_Timer.After(0, function()
			local grip = HUD.Grip(bar.box)
			if grip then grip:Follow() end
		end)
	end
	local s = bar.shaping
	if not s or InCombatLockdown() then return end
	local set = Set(bar)
	local columns = Bar.Columns(set, wider and s.width + wider, taller and s.height + taller)
	if columns ~= set.columns then
		set.columns = columns
		Lay(bar)
	end
	s.hold(phase == "stop")
	if phase == "stop" then
		bar.shaping = nil
		if ns.RefreshOptions then ns.RefreshOptions() end
	end
end

---------------------------------------------------------------------------
-- Making one
---------------------------------------------------------------------------

local function Make(id)
	local slot = ns.Slots.Get(id)
	local bar = setmetatable({ id = id, key = slot.key, kind = "action", title = slot.title, command = slot.command,
		name = "ShyBars" .. slot.key, rule = "shybars." .. id, cells = {} }, Shape)
	local set = Set(bar)
	local width, height = Bar.Measure(set)
	local point = set.point
	bar.box = HUD.Create({
		id = "shybars." .. id,
		title = slot.title,
		width = width,
		height = height,
		point = { point[1], point[2], point[3], point[4] },
		group = "screen",
		secure = true,
		inCombat = true,
		bars = true,
		addon = ADDON,
		shown = function() return ns.Up() and Set(bar).on == true end,
		-- (In the gamepad's mode it is no piece of the screen: Edit Mode leaves it out too, and nothing makes way for it.)
		away = function() return InputUtil.IsGamepadUIEnabled() end,
		-- (Its "Shown" setting: the panel's On.)
		switch = {
			get = function() return Set(bar).on == true end,
			set = function(on) Shy.Settings.Change("Bars", "bars." .. id .. ".on", on and true or false) end,
			hint = "The bar is on your screen.",
		},
		grip = { shape = function(...) return Reshape(bar, ...) end, points = function() return Handles(bar) end,
			tip = "Drag to lay the buttons in more or fewer rows." },
		shows = { mouse = function(on)
			bar.mouse = on
			if not InCombatLockdown() then Mouse(bar) end
		end },
	})
	bar.box.ownSize = true
	local frame = CreateFrame("Frame", bar.name, bar.box, "SecureHandlerStateTemplate")
	frame:SetAllPoints(bar.box)
	bar.frame = frame
	RegisterStateDriver(frame, "visibility", Bar.HIDE)
	-- Build buttons at the bar's configured size so Apply/Lay does not rebuild each slot.
	bar.row = Bar.Row(bar)
	for i = 1, NUM_ACTIONBAR_BUTTONS do
		local button = ns.Button.New(bar, i, set.size)
		local command, at = ns.Slots.Command(id, i), ns.Slots.Slot(id, i)
		button.command = command
		ns.Button.SetSlot(button, at)
		bar.cells[i] = { button = button, index = i, command = command, slot = at, ours = true }
	end
	if ns.Paging then ns.Paging.Attach(bar) end
	made[id] = bar
	list[#list + 1] = bar
	return bar
end

local function ById(a, b) return a.id < b.id end

-- (Made now, the caller lays them next, T:Apply. Made at a fight's end, they are laid here.)
function Bar.Build()
	local later = InCombatLockdown()
	ns.Safe("build", function()
		local any = false
		for _, id in ipairs(ns.IDS) do
			if not made[id] and T.db.bars[id].on then
				Make(id)
				any = true
			end
		end
		if any then table.sort(list, ById) end
		if any and later then
			Bar.ApplyAll()
			if ns.Keys then ns.Keys.Bind() end
		end
	end)
end

function Bar.Get(id) return made[id] end
function Bar.List() return list end

-- (Moved, docked or put back: its flyouts open away from the edge it now stands by.)
local function Moved(box)
	for _, bar in ipairs(list) do
		if bar.box == box then ns.Safe(bar.box, function() Turn(bar) end) end
	end
end
Shy:On("SHY_HUD_MOVED", Moved)
Shy:On("SHY_HUD_PLACES", function()
	for _, bar in ipairs(list) do ns.Safe(bar.box, function() Turn(bar) end) end
end)

---------------------------------------------------------------------------
-- The family's list of bars (Shy.Bars), while ours are on
---------------------------------------------------------------------------

-- Our eight bars in the game's numbering, then the game's own stance, pet and possess bars. A bar of ours not made
-- yet stands in it as a game bar the client has no frame for: no frame, no buttons.
local Unmade = {}
Unmade.__index = Unmade
function Unmade:Shown() return false end
function Unmade:Visible() return false end
Unmade.Grid = Shape.Grid
function Unmade:Hides() return false end
function Unmade:Extras() return NONE end

local listed, unmade = {}, {}
local function Listed()
	wipe(listed)
	for _, id in ipairs(ns.IDS) do
		local bar = made[id]
		if not bar then
			bar = unmade[id]
			if not bar then
				local slot = ns.Slots.Get(id)
				bar = setmetatable({ id = id, key = slot.key, kind = "action", title = slot.title, command = slot.command,
					name = "ShyBars" .. slot.key, rule = "shybars." .. id, cells = {} }, Unmade)
				unmade[id] = bar
			end
		end
		listed[#listed + 1] = bar
	end
	for _, game in ipairs(Shy.Bars.Game()) do
		if game.kind ~= "action" then listed[#listed + 1] = game end
	end
	return listed
end

-- (What asked for bars hears once they are laid: after the fight, when asked in one.)
local wanted = {}
local function Done()
	local fns = wanted
	wanted = {}
	for _, fn in ipairs(fns) do
		local ok, err = pcall(fn, true)
		if not ok then geterrorhandler()(err) end
	end
end

local provider = {
	List = Listed,
	-- (A cell of ours holds the slot its button's action says now; the game's stance and pet cells are the core's.)
	-- (The hub keeps each button's slot as its attribute changes: read there, not asked of the button.)
	Slot = function(cell)
		if not cell.ours then return nil end
		local st = ns.Events and ns.Events.S[cell.button]
		local action
		if st then action = st.action else action = cell.button:GetAttribute("action") end
		return type(action) == "number" and action or nil
	end,
	On = function(id)
		local set = T.db.bars[id]
		if not set then return nil end
		return set.on == true
	end,
	-- Another part asks for bars on or off (the console, the keys): ours, as it asks. done(true) once they are laid.
	Want = function(set, opts)
		for id, on in pairs(set) do
			local mine = T.db.bars[id]
			if mine then mine.on = on and true or false end
		end
		T:Apply()
		if ns.RefreshOptions then ns.RefreshOptions() end
		if opts and opts.done then wanted[#wanted + 1] = opts.done end
		return ns.Safe("want", Done)
	end,
}

-- The family reads our bars while ours are on, the game's while they're off (standing in till the reload too).
function Bar.Provide()
	Shy.Bars.Provide(T:IsOn() and provider or nil)
end

-- Ours up in the game's place, on or standing in till the reload: the game's stacks clear them (Shy.HUD).
Shy.Bars.Standing(function(id)
	local bar = made[id]
	return bar and ns.Up() and bar.frame or nil
end)
