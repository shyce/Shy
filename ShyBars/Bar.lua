-- The bars: making them, laying out their buttons, and listing them for other addons (Shy.Bars).
--
-- `bar.box` is the movable piece in Edit Mode, and `bar.frame` the secure frame inside it that holds the buttons.
-- Addon code can't change either in combat, so changes wait for it to end. `bar.pending` is true meanwhile.
--
-- `set` is a bar's saved settings, T.db.bars[id]. Sizes are in the bar's units, before its scale.
--
--   Bar.Build()                 makes the bars that are on and don't exist yet
--   Bar.Get(id), Bar.List()     one bar, such as "bar2", or all of them. Only bars that were made.
--   Bar.Apply(bar)              applies its settings
--   Bar.ApplyAll()              the same for every bar
--   Bar.Measure(set, columns)   returns width, height, columns, rows. `columns` defaults to the setting.
--   Bar.Place(set, index, columns, rows)   returns point, x, y for a button
--   Bar.PagerAt(set, side)      returns point, relative point, x, y, width, height for a page arrow.
--                               side: 1 is next, -1 is previous
--   Bar.Paged(set)              whether the bar has page arrows
--   Bar.Columns(set, width, height)   how many buttons per row best fit the width, or the height if width is nil
--   Bar.Flyout(bar)             which way its flyouts open: "UP", "DOWN", "LEFT" or "RIGHT"
--   Bar.Row(bar)                whether its buttons use the game's art for bars that have no frame
--   Bar.Art(bar)                draws or hides the game's bar art behind the main bar
--   Bar.Provide()               makes Shy.Bars list our bars while they're on, or the game's

local ADDON, ns = ...
local T = ns.T
local HUD, UI = Shy.HUD, Shy.UI
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local Bar = {}
ns.Bar = Bar

-- The game shows a different bar for these. Other vehicles and possessed units use our main bar (Override.lua).
Bar.HIDE = "[petbattle][vehicleui] hide; show"

-- Runs when that rule or Override.Follow changes the bar's state. A plain "visibility" driver can't do both: it sets
-- the rule's answer again several times a second, which would show the bar over the game's.
local SEEN = [[
	if self:GetAttribute("state-seen") == "hide" or self:GetAttribute("state-gamebar") == "shown" then
		self:Hide()
	else
		self:Show()
	end
]]

-- Which way the buttons fill. `columns` means down (or up) a column first, then on to the next column.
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

-- The main bar's page arrows (Pager.lua) hang just outside each end, so they don't add to the bar's size.
Bar.PAGE = 10 / 45    -- thickness, as a share of the button size
Bar.PAGER = 10 / 24   -- thickness over length
Bar.OVER = 3 / 45     -- overlap onto the end button, as a share of its size
local function Paged(set) return set.pager == true and set.switch == true end
Bar.Paged = Paged

-- Returns an arrow's thickness, length and overlap for a button size.
local function Capsule(size)
	local thick = max(1, floor(size * Bar.PAGE + 0.5))
	return thick, floor(thick / Bar.PAGER + 0.5), floor(size * Bar.OVER + 0.5)
end

-- A bar that fills by columns works out its rows from `columns` first, then how many columns those rows need. It can
-- end up with fewer than asked for, as the game's side bars do.
function Bar.Measure(set, columns)
	local n = Count(set)
	columns = max(1, min(n, columns or set.columns or n))
	local rows = ceil(n / columns)
	local down = (GROW[set.grow] or GROW.rightdown).columns
	if down then columns = ceil(n / rows) end
	local size, gap, pad = set.size, set.spacing, set.padding
	local width = 2 * pad + columns * size + (columns - 1) * gap
	local height = 2 * pad + rows * size + (rows - 1) * gap
	-- Each row (or column) starts `stagger` further along than the last.
	if down then height = height + (columns - 1) * set.stagger else width = width + (rows - 1) * set.stagger end
	return width, height, columns, rows
end

-- "Next" is on the right, or at the top of a bar that fills by columns.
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
-- The methods Shy.Bars expects on a bar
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
-- Returns: fills by rows, how many rows (or columns), button count, grows right, grows up.
function Shape:Grid()
	local set = Set(self)
	local _, _, columns, rows = Bar.Measure(set)
	local grow = GROW[set.grow] or GROW.rightdown
	local across = not grow.columns
	return across, across and rows or columns, Count(set), grow.right, not grow.down
end
function Shape:Hides()
	return Shy.Visible ~= nil and Shy.Visible.Choice(self.box.id) ~= "always"
end
-- Other buttons that count as part of the bar for hover: the page arrows.
function Shape:Extras()
	if self.id == "bar1" and ns.Pager then return ns.Pager.Extras() end
	return NONE
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------

-- Away from the nearest screen edge. A bar one button wide opens sideways, any other up or down.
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

-- Returns the game's "Lock Action Bars" option, and the key that lets you drag off a locked bar (false for none).
local PICKUP = { SHIFT = "shift", CTRL = "ctrl", ALT = "alt" }
local function Lock()
	return GetCVarBool("lockActionBars") and true or false, PICKUP[GetModifiedClick("PICKUPACTION")] or false
end

-- The options for Button.Apply. One table, reused for every bar. Lay adds `empty`, which each bar sets for itself.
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

-- Lets the buttons take clicks, or not. bar.mouse is false while a "when it shows" rule hides the bar.
local function Mouse(bar)
	local takes = bar.mouse ~= false and not Set(bar).through
	if bar.mouseTakes == takes then return end
	bar.mouseTakes = takes
	for _, cell in ipairs(bar.cells) do cell.button:EnableMouse(takes) end
end

---------------------------------------------------------------------------
-- The game's bar art
---------------------------------------------------------------------------

-- With a theme that uses the game's button art, the main bar gets the game's frame and dividers too. Only on the
-- game's layouts, since ours draw a frame around the bars already, and not if Edit Mode's "Hide Bar Art" is on.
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

-- Metal colors a texture to match the theme. GameWay returns whether bar art is hidden, and whether the layout is one
-- of the game's.
local Metal, GameWay = Shy.Slot.BarMetal, Shy.Slot.GameWay

-- True for every bar but the main one on the game's layouts, or for all of them if the bar art is hidden. Always false
-- on ours.
function Bar.Row(bar)
	local hidden, where = GameWay()
	return where and not (bar.id == ART.main and not hidden)
end

-- Hides the theme's version of the frame, which is nine textures.
local function NineAway(bar)
	for _, t in ipairs(bar.art and bar.art.nine or NONE) do t:Hide() end
end

-- Out of combat only: it anchors to secure frames.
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
			NineAway(bar)
		end
		return
	end
	if not bar.art then
		local holder = CreateFrame("Frame", nil, bar.frame)
		holder:SetAllPoints(bar.frame)
		bar.art = { frame = bar.frame:CreateTexture(nil, "BACKGROUND", nil, -3), holder = holder, dividers = {} }
	end
	local art = bar.art
	-- The art is made for the game's button size, so scale it to ours.
	local k = set.size / game.button
	local pad, out = set.padding, game.out
	local frame = art.frame
	-- A theme's frame is a plain file, so it's cut into nine textures here. The game does that only for atlases.
	local own = UI.GamePiece and UI.GamePiece(game.frame)
	if own and own.slice then
		frame:Hide()
		art.nine = art.nine or {}
		Shy.Slot.BarNine(art.nine, bar.frame, bar.frame, own, pad - out[1] * k, -pad + out[2] * k, -pad + out[3] * k,
			pad - out[4] * k, k)
	else
		NineAway(bar)
		frame:SetAtlas(game.frame)
		frame:SetScale(k)
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", bar.frame, "TOPLEFT", pad / k - out[1], -pad / k + out[2])
		frame:SetPoint("BOTTOMRIGHT", bar.frame, "BOTTOMRIGHT", -pad / k + out[3], pad / k - out[4])
		Metal(frame)
		frame:Show()
	end
	-- Dividers go above the buttons, under their text. Only for a single row of buttons close together.
	art.holder:SetFrameLevel(bar.frame:GetFrameLevel() + 2)
	local d = game.divider
	local n = max(1, min(NUM_ACTIONBAR_BUTTONS, set.buttons or NUM_ACTIONBAR_BUTTONS))
	local _, _, _, rows = Bar.Measure(set)
	local split = rows == 1 and set.spacing <= d.gap * k + 0.01
	local used = 0
	if split then
		local width = d.width * k
		local capTop = UI.GamePiece and UI.GamePiece(d.top) or C_Texture.GetAtlasInfo(d.top)
		local capBottom = UI.GamePiece and UI.GamePiece(d.bottom) or C_Texture.GetAtlasInfo(d.bottom)
		local topTall = (capTop and capTop.height or d.width) * k
		local bottomTall = (capBottom and capBottom.height or d.width) * k
		-- Each hangs on the left edge of the button to its right. Which one that is depends on the fill direction.
		local right = (GROW[set.grow] or GROW.rightdown).right
		for i = 2, n do
			local button = bar.cells[right and i or i - 1].button
			used = used + 1
			local one = Divider(bar, used)
			Shy.Slot.GameWear(one.top, d.top)
			one.top:ClearAllPoints()
			one.top:SetPoint("TOPRIGHT", button, "TOPLEFT", d.over * k, 0)
			one.top:SetSize(width, topTall)
			Shy.Slot.GameWear(one.bottom, d.bottom)
			one.bottom:ClearAllPoints()
			one.bottom:SetPoint("BOTTOMRIGHT", button, "BOTTOMLEFT", d.over * k, 0)
			one.bottom:SetSize(width, bottomTall)
			Shy.Slot.GameWear(one.center, d.center)
			one.center:ClearAllPoints()
			one.center:SetPoint("TOPLEFT", one.top, "BOTTOMLEFT", 0, 0)
			one.center:SetPoint("BOTTOMRIGHT", one.bottom, "TOPRIGHT", 0, 0)
			for _, t in pairs(one) do
				Metal(t, bar.frame)
				t:Show()
			end
		end
	end
	for i = used + 1, #art.dividers do
		for _, t in pairs(art.dividers[i]) do t:Hide() end
	end
	art.holder:Show()
end

-- Out of combat only. deferTouch: the caller will call Shy.Bars.Touch itself.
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
	-- Lay calls HUD.Update itself. If it has to wait, update the box now.
	if not ns.Safe(bar, function() Lay(bar, deferTouch) end) then
		HUD.Update(bar.box)
		bar.pending = true
	end
end

function Bar.ApplyAll()
	for _, bar in ipairs(list) do Bar.Apply(bar, true) end
	Shy.Bars.Touch()
end

local function ArtAgain()
	for _, bar in ipairs(list) do ns.Safe("art:" .. bar.id, function() Bar.Art(bar) end) end
	if ns.Pager then ns.Pager.Apply() end
end
for _, name in ipairs({ "SHY_THEME", "SHY_LAYOUTS", "SHY_CONSOLE", "SHY_HUD_THEIRS", "SHY_SLOT_STYLE", "SHY_SLEPT",
	"SHY_JOINED" }) do
	Shy:On(name, Shy.Clocked("ShyBars: the game's bar art", ArtAgain))
end

-- Copies the game's lock and pickup key to every button when they change.
local function Relock()
	local lock, pickup = Lock()
	for _, bar in ipairs(list) do
		for _, cell in ipairs(bar.cells) do ns.Button.Relock(cell.button, lock, pickup) end
	end
end
Relock = Shy.Clocked("ShyBars: the game's lock", Relock)
local locks = CreateFrame("Frame")
locks:RegisterEvent("CVAR_UPDATE")
locks:RegisterEvent("UPDATE_BINDINGS")   -- the pickup key is saved with the key binds
locks:SetScript("OnEvent", function(_, event, name)
	if event == "CVAR_UPDATE" and name ~= "lockActionBars" then return end
	Relock()
end)
Settings.SetOnValueChangedCallback("PICKUPACTION", function() Relock() end)

-- Updates which way the flyouts open after the bar moves.
local function Turn(bar)
	local flyout = Bar.Flyout(bar)
	for _, cell in ipairs(bar.cells) do
		if cell.button:GetAttribute("flyoutDirection") ~= flyout then cell.button:SetAttribute("flyoutDirection", flyout) end
	end
end

---------------------------------------------------------------------------
-- Resizing
---------------------------------------------------------------------------

-- Outside Edit Mode the resize handles need Shift, so you can't catch one by accident. Returns nil for all handles, or
-- an empty list for none. bar.held keeps them during a drag, even if you let go of Shift.
local NO_HANDLES = {}
local function Handles(bar)
	if HUD.IsUnlocked() or IsShiftKeyDown() or bar.held then return nil end
	return NO_HANDLES
end

-- grip:Follow() calls Handles again.
local shift = CreateFrame("Frame")
shift:RegisterEvent("MODIFIER_STATE_CHANGED")
shift:SetScript("OnEvent", Shy.Clocked("ShyBars: handles on Shift", function(_, _, key)
	if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
	for _, bar in ipairs(list) do
		local grip = HUD.Grip(bar.box)
		if grip then grip:Follow() end
	end
end))

-- Changes how many buttons fit in a row while you drag a handle. Does nothing in combat.
--   wider, taller   growth since the drag started; nil if the handle doesn't change it
--   phase           "start", "drag" or "stop"
--   point           the handle, such as "TOPRIGHT". The opposite side stays put.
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
		-- You may have let go of Shift during the drag.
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
-- Making the bars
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
		-- Keeps it out of Edit Mode too.
		away = function() return InputUtil.IsGamepadUIEnabled() end,
		switch = {
			get = function() return Set(bar).on == true end,
			set = function(on) Shy.Settings.Change("Bars", "bars." .. id .. ".on", on and true or false) end,
			hint = "Shows this bar.",
		},
		grip = { shape = function(...) return Reshape(bar, ...) end, points = function() return Handles(bar) end,
			tip = "Drag to fit more or fewer buttons in a row." },
		shows = { mouse = function(on)
			bar.mouse = on
			if not InCombatLockdown() then Mouse(bar) end
		end },
	})
	bar.box.ownSize = true   -- no scale option: the button size setting does that
	local frame = CreateFrame("Frame", bar.name, bar.box, "SecureHandlerStateTemplate")
	frame:SetAllPoints(bar.box)
	bar.frame = frame
	frame:SetAttribute("_onstate-seen", SEEN)
	frame:SetAttribute("_onstate-gamebar", SEEN)
	RegisterStateDriver(frame, "seen", Bar.HIDE)
	-- Make the buttons at their final size and art, so Lay doesn't have to redo each one.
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

-- T:Apply lays the bars out right after this. If making them had to wait for combat to end, that already ran, so it's
-- done here.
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
-- Our bars in Shy.Bars
---------------------------------------------------------------------------

-- Stands in for a bar that hasn't been made. It has no frame and no buttons.
local Unmade = {}
Unmade.__index = Unmade
function Unmade:Shown() return false end
function Unmade:Visible() return false end
Unmade.Grid = Shape.Grid
function Unmade:Hides() return false end
function Unmade:Extras() return NONE end

-- Returns our eight bars, then the game's stance, pet and possess bars.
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

-- Callbacks from Want, run once the bars are laid out.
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
	-- Returning nil lets Shy.Bars read the cell as the game's.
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
	-- Another addon turns bars on or off: set = { bar2 = true, bar4 = false }. Calls opts.done(true) when it's done.
	Want = function(set, opts)
		for id, on in pairs(set) do
			local mine = T.db.bars[id]
			if mine then mine.on = on and true or false end
		end
		T:Apply()
		if ns.RefreshOptions then ns.RefreshOptions() end
		-- Updates the On box in Edit Mode.
		for id in pairs(set) do
			if T.db.bars[id] then Shy:Fire("SHY_SWITCH", "shybars." .. id) end
		end
		if opts and opts.done then wanted[#wanted + 1] = opts.done end
		return ns.Safe("want", Done)
	end,
}

function Bar.Provide()
	Shy.Bars.Provide(T:IsOn() and provider or nil)
end

-- Tells Shy.HUD which bars of ours replace the game's, so the frames the game stacks above its bars clear ours.
Shy.Bars.Standing(function(id)
	local bar = made[id]
	return bar and ns.Up() and bar.frame or nil
end)
