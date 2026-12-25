-- The bar at the top right of the map window, and the panel in the map's bottom right corner.
--
-- The bar switches between the drawn map and the terrain, and holds buttons from other files and addons.
-- The panel shows your coordinates, the Off / Follow / Smart switch, and two rows that appear when needed: the
-- mouse's coordinates, and "Keep it here" after you drag a following map away from yourself.
--
--   T:BarButton(key, opts)   adds a button left of the switch, or a menu entry. Does nothing if the key exists.
--     art, size              icon texture and size (12)
--     order                  lower is closer to the switch (0)
--     tip, text              tooltip. No tip means no tooltip.
--     click(button)
--     lit()                  true to highlight the button. Checked when settings change.
--     made(button)           called when the button is created, which is when the map is first used
--     shown()                false hides it. Checked when one of our addons is turned on or off.
--     menu(root)             adds rows to the map menu instead of making a button

local ADDON, ns = ...
local T, View = ns.T, ns.View
local UI = Shy.UI
local C = UI.colors

-- TALL, BAR_X, BAR_Y and SLOT_GAP are repeated in Window.lua (L.plate, L.bar, L.apart).
local TALL = 22
local LOOK_W = 56           -- each half of the switch
local BAR_X, BAR_Y = 11, -11   -- from the top right of the window's strip
local SLOT_GAP = 4
local slots = {}            -- buttons added with T:BarButton: { key, order, opts, plate, button }

local function Up(slot) return not slot.opts.shown or slot.opts.shown() == true end

-- Returns the width the breadcrumb (Nav.lua) has to leave free for the bar.
function ns.BarRoom()
	local plated = 0
	for _, slot in ipairs(slots) do
		if not slot.opts.menu and Up(slot) then plated = plated + 1 end
	end
	return LOOK_W * 2 - BAR_X + 8 + plated * (TALL + SLOT_GAP)
end

-- The corner panel (`plate`).
local PAD, ROW = 9, 18      -- padding and row height
local HOVER = 3             -- how far a row's highlight extends past its text
local INSET = 10            -- from the map's corner. Same as L.corner in Window.lua.
local BESIDE = 4            -- gap to the quest list button
local SPACE = 8             -- between the coordinates and the follow switch
local COMMA = 5             -- between x and y
local NUMBER = 13           -- font size
local FOLLOW = { wide = 150 } -- the Off / Follow / Smart switch
local GLIDE = 0.08          -- roughly how many seconds a row takes to open or close
local READ = 0.05           -- seconds between updates

-- Rows of the panel: `you` and `mouse` are coordinates, `keep` is "Keep it here".
local bar, looks, plate, follow, you, keep, mouse
local readIn = 0            -- seconds until the next update
local elsewhere             -- your map's name when it isn't the one shown, else nil
-- From the last update. mine, name: your map when it isn't the one shown. x, y: the cursor. mouse: true if the view
-- moved since, so the mouse row needs updating even if the cursor didn't move.
local looked = { mine = nil, name = nil, mouse = true }

local function Look(style)
	Shy.Settings.Change("Maps", "style", style)
end

local function Coord(v)
	if C_CVar.GetCVarBool("coordsByTenths") then return string.format("%.1f", v * 100) end
	return tostring(math.floor(v * 100 + 0.5))
end

-- Moves `now` toward `want`, and returns `want` once it's within `close`.
local function Ease(now, want, dt, close)
	local left = (want - now) * math.exp(-dt * 3 / GLIDE)
	if math.abs(left) < close then return want end
	return want - left
end

-- One half of the Map / Terrain switch.
local function Half(style, label)
	local b = CreateFrame("Button", nil, bar)
	b:SetSize(LOOK_W, TALL)
	b.style = style
	b.text = UI.Words(b, UI.TextFont(UI.TYPE.body), C.text)
	b.text:SetPoint("CENTER")
	b.text:SetText(label)
	UI.Press(b, { fill = C.bgHot, bare = true, sink = { b.text } })
	function b:OnLook(s)
		if s.on and not s.down then UI.Paint(self.shyBg, C.fill) end
	end
	b:SetOn(false)
	b:SetScript("OnClick", function() Look(style) end)
	return b
end

-- Creates a T:BarButton button.
local function Slot(slot)
	local opts = slot.opts
	local plate = CreateFrame("Frame", nil, View.Window())
	plate:SetFrameLevel(bar:GetFrameLevel())
	plate:SetSize(TALL, TALL)
	UI.Skin(plate, C.bgHot)
	local b = CreateFrame("Button", nil, plate)
	b:SetAllPoints()
	b.glyph = b:CreateTexture(nil, "ARTWORK")
	b.glyph:SetTexture(opts.art)
	b.glyph:SetSize(opts.size or 12, opts.size or 12)
	b.glyph:SetPoint("CENTER")
	UI.Tint(b.glyph, C.text)
	UI.Press(b, { fill = C.bgHot, bare = true, sink = { b.glyph } })
	if opts.lit then
		function b:OnLook(s)
			if s.on and not s.down then UI.Paint(self.shyBg, C.fill) end
		end
		b:SetOn(opts.lit() == true)
	end
	b:SetScript("OnClick", function(self) opts.click(self) end)
	if opts.tip then
		b:SetScript("OnEnter", function(self)
			UI.Tip(self, opts.tip, opts.text, { side = "BOTTOM" })
		end)
		b:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	end
	plate:SetShown(bar:IsShown())
	slot.plate, slot.button = plate, b
	if opts.made then opts.made(b) end
end

-- Creates and places the buttons, right to left from the switch.
local function Slots()
	table.sort(slots, function(a, b) return a.order < b.order end)
	local to = bar
	local window = View.Window()
	for _, slot in ipairs(slots) do
		if not slot.opts.menu and not Up(slot) then
			if slot.plate then slot.plate:Hide() end
		elseif not slot.opts.menu then
			if not slot.plate then Slot(slot) end
			slot.plate:SetShown(bar:IsShown())
			slot.plate:SetParent(window)
			slot.plate:SetFrameStrata(window:GetFrameStrata())
			slot.plate:SetFrameLevel(bar:GetFrameLevel())
			slot.plate:ClearAllPoints()
			slot.plate:SetPoint("RIGHT", to, "LEFT", -SLOT_GAP, 0)
			to = slot.plate
		end
	end
end

-- Returns the `menu` functions to show in the map menu, in order.
function ns.MenuTools()
	table.sort(slots, function(a, b) return a.order < b.order end)
	local out = {}
	for _, slot in ipairs(slots) do
		if slot.opts.menu and Up(slot) then out[#out + 1] = slot.opts.menu end
	end
	return out
end

function T:BarButton(key, opts)
	for _, slot in ipairs(slots) do
		if slot.key == key then return end
	end
	slots[#slots + 1] = { key = key, order = opts.order or 0, opts = opts }
	if bar then Slots() end
	if ns.BarRoomChanged then ns.BarRoomChanged() end
end

-- One of our addons was turned on or off, so `shown` may have changed.
local function Again()
	if bar then Slots() end
	if ns.BarRoomChanged then ns.BarRoomChanged() end
end
Shy:On("SHY_SLEPT", Again)
Shy:On("SHY_JOINED", Again)

-- The view moved to or from the map window. The bar goes with it.
View.OnHost(function()
	if not bar then return end
	local window = View.Window()
	bar:SetParent(window)
	bar:SetFrameStrata(window:GetFrameStrata())
	bar:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_TOPMOST") + 200)
	bar:ClearAllPoints()
	bar:SetPoint("TOPRIGHT", View.Strip(), "TOPRIGHT", BAR_X, BAR_Y)
	Slots()
end)

-- The panel's rows

-- x and y are separate, right-aligned texts, so the digits don't shift as they change.
local function Numbers(row, color, right)
	row.x = UI.Words(row, NUMBER, color, { justify = "RIGHT" })
	row.y = UI.Words(row, NUMBER, color, { justify = "RIGHT" })
	row.y:SetPoint("RIGHT", -right, 0)
end

-- Shows coordinates in a row. Runs often, so it only builds text when the rounded numbers change.
local function Say(row, x, y)
	local tenths = C_CVar.GetCVarBool("coordsByTenths")
	local k = tenths and 1000 or 100
	local sx, sy = math.floor(x * k + 0.5), math.floor(y * k + 0.5)
	if row.sx == sx and row.sy == sy and row.k == k then return end
	row.sx, row.sy, row.k = sx, sy, k
	if tenths then
		row.x:SetText(string.format("%.1f,", x * 100))
		row.y:SetText(string.format("%.1f", y * 100))
	else
		row.x:SetText(string.format("%d,", math.floor(x * 100 + 0.5)))
		row.y:SetText(tostring(math.floor(y * 100 + 0.5)))
	end
end

local function Unsay(row)
	if row.sx == nil then return end
	row.sx, row.sy = nil, nil
	row.x:SetText("")
	row.y:SetText("")
end

local function Dim(row, dim)
	dim = dim == true
	if row.dim == dim then return end
	row.dim = dim
	UI.Ink(row.x, dim and C.dim or C.text)
	UI.Ink(row.y, dim and C.dim or C.text)
end

-- Places a row `y` above the panel's bottom, `inset` from its sides.
local function Lift(row, y, inset)
	row:ClearAllPoints()
	row:SetPoint("BOTTOMLEFT", inset or 0, y)
	row:SetPoint("BOTTOMRIGHT", -(inset or 0), y)
end

local function MouseAt(y)
	mouse:ClearAllPoints()
	mouse:SetPoint("BOTTOMLEFT", PAD - HOVER, y)
end

-- Sizes the panel for the widest coordinates, so it doesn't change width as you move.
local function Width()
	local on = T.db.coords == true
	you:SetShown(on)
	local wide = PAD + math.ceil(follow:GetWidth()) + PAD
	if on then
		local sample = you.x
		sample:SetText(Coord(0.888) .. ",")
		local x = sample:GetStringWidth()
		sample:SetText(Coord(0.888))
		local y = sample:GetStringWidth()
		sample:SetText("")
		you.sx = nil
		local numbers = math.ceil(x) + COMMA + math.ceil(y)
		for _, row in ipairs({ you, mouse }) do
			row.x:SetPoint("RIGHT", row.y, "RIGHT", -(math.ceil(y) + COMMA), 0)
			row:SetWidth(numbers + 2 * HOVER)
		end
		wide = wide + numbers + SPACE
	end
	wide = math.max(wide, PAD + math.ceil(keep.text:GetStringWidth()) + PAD)
	plate:SetWidth(wide)
	readIn = 0
	looked.mouse = true
end

-- Places the panel in the corner, or beside the quest list button if that's shown.
local function Stand()
	if not plate then return end
	local toggle = ns.Window and ns.Window.Toggle and ns.Window.Toggle()
	local right = INSET
	if toggle and toggle:IsShown() then right = INSET + toggle:GetWidth() + BESIDE end
	-- Anchor offsets are scaled by the panel's scale (Maps.OVER), so divide it out.
	local k = Shy.Maps.OVER
	plate:ClearAllPoints()
	plate:SetPoint("BOTTOMRIGHT", View.Port(), "BOTTOMRIGHT", -right / k, INSET / k)
end
-- Window.Dock calls this when the quest list button appears or goes away.
ns.PlacePanel = Stand

local function Paint()
	if not bar then return end
	for _, b in ipairs(looks) do b:SetOn(T.db.style == b.style) end
	for _, slot in ipairs(slots) do
		if slot.button and slot.opts.lit and not slot.opts.menu then slot.button:SetOn(slot.opts.lit() == true) end
	end
	follow:Refresh()
	Width()
end

-- Centers the map on you. Switches to your zone if you're not on the map shown.
local function FindMe()
	if not View.PlayerAt(View.Map()) and not View.Show(MapUtil.GetDisplayableMapForPlayer(), "here") then return end
	View.Seek(math.max(View.Scale() / View.Fit(), 1.5))
end
ns.FindMe = FindMe

local function Tip(self)
	UI.Tip(self, elsewhere and ("In " .. elsewhere) or "Where you are", nil, { side = "TOP" })
end

-- Updates the rows every READ seconds, and sets keep.on and mouse.on. Tick opens and closes those two rows.
local function Read()
	local map = View.Map()
	elsewhere = nil
	local x, y, dim
	if map then
		x, y = View.PlayerAt(map)
		if not x then
			-- You're on another map. Show your coordinates there, dimmed, with that map's name in the tooltip.
			local mine = C_Map.GetBestMapForUnit("player")
			local mx, my = View.PlayerAt(mine)
			if mx and looked.mine ~= mine then
				local info = Shy.MapInfo(mine)
				looked.mine, looked.name = mine, info and info.name
			end
			if mx and looked.name then x, y, dim, elsewhere = mx, my, true, looked.name end
		end
	end
	if x then Say(you, x, y) else Unsay(you) end
	Dim(you, dim)

	-- "Keep it here" shows when you've dragged a following map until you're out of view.
	keep.on = map ~= nil and T.db.follow == true and View.Astray() and x ~= nil and not dim
		and not View.SeesYou() and not View.Busy()

	local mx, my = Shy.Hover.Cursor()
	if not looked.mouse and mx == looked.x and my == looked.y then return end
	looked.mouse, looked.x, looked.y = false, mx, my
	mouse.on = false
	if map and T.db.coords == true and View.Port():IsMouseOver() and not plate:IsMouseOver() then
		local cx, cy = View.Cursor(nil, mx, my)
		if cx then
			Say(mouse, cx, cy)
			mouse.on = true
		end
	end
end

local function Build()
	bar = CreateFrame("Frame", nil, View.Window())
	bar:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_TOPMOST") + 200)
	bar:SetSize(LOOK_W * 2, TALL)
	bar:SetPoint("TOPRIGHT", View.Strip(), "TOPRIGHT", BAR_X, BAR_Y)
	bar:EnableMouse(true)
	UI.Skin(bar, C.bgHot)
	looks = { Half("drawn", "Map"), Half("terrain", "Terrain") }
	looks[1]:SetPoint("LEFT", bar, "LEFT", 0, 0)
	looks[2]:SetPoint("LEFT", looks[1], "RIGHT", 0, 0)
	Slots()

	-- The panel clips its rows, so they come into view as it grows.
	plate = CreateFrame("Frame", nil, View.Chrome())
	plate:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_TOPMOST") + 150)
	plate:EnableMouse(true)
	plate:SetClipsChildren(true)
	plate:SetScale(Shy.Maps.OVER)
	UI.Panel(plate, { brackets = false })
	plate.height = PAD * 2 + ROW
	plate:SetHeight(plate.height)

	follow = UI.Segmented(plate, { "Off", "Follow", "Smart" },
		function() return not T.db.follow and 1 or T.db.followSmart and 3 or 2 end,
		function(index)
			Shy.Settings.Change("Maps", "followYou", index == 1 and "off" or index == 3 and "smart" or "me")
			-- Change does nothing if it's already set to this, but a map you dragged away should still come back.
			if index > 1 then FindMe() end
		end,
		{ width = FOLLOW.wide, height = ROW, tips = {
			"The map stays where you put it.",
			"You stay in the middle of the map.",
			"You stay in view, with some of the way ahead." } })
	follow:ClearAllPoints()
	follow:SetPoint("BOTTOMRIGHT", -PAD, PAD)

	you = CreateFrame("Button", nil, plate)
	you:SetHeight(ROW)
	you:SetPoint("BOTTOMLEFT", PAD - HOVER, PAD)
	Numbers(you, C.text, HOVER)
	UI.Press(you, { fill = C.bgHot, bare = true, sink = { you.x, you.y } })
	you:SetScript("OnClick", FindMe)
	you:SetScript("OnEnter", Tip)
	you:SetScript("OnLeave", function(self) UI.TipHide(self) end)

	keep = CreateFrame("Button", nil, plate)
	keep:SetHeight(ROW)
	Lift(keep, PAD + ROW, HOVER)
	keep.text = UI.Text(keep, "Keep it here", NUMBER, true, C.head)
	keep.text:SetPoint("CENTER")
	UI.KeyPress(keep, { fill = C.fill, words = keep.text, sink = { keep.text } })
	keep:SetScript("OnClick", function() Shy.Settings.Change("Maps", "followYou", "off") end)
	keep:SetAlpha(0)
	keep:Hide()
	keep.on, keep.h = false, 0   -- h: how far the row is open

	mouse = CreateFrame("Frame", nil, plate)
	mouse:SetHeight(ROW)
	Numbers(mouse, C.hot, HOVER)
	MouseAt(PAD + ROW)
	mouse:SetAlpha(0)
	mouse.on, mouse.h, mouse.alpha = false, 0, 0
	plate.follow, plate.you, plate.keep, plate.mouse = follow, you, keep, mouse

	Stand()
	Paint()
end

ns.Layer({
	id = "controls",
	Use = function(on)
		if on and not bar then Build() end
		if bar then
			bar:SetShown(on)
			for _, slot in ipairs(slots) do
				if slot.plate then slot.plate:SetShown(on and Up(slot)) end
			end
			plate:SetShown(on)
			Stand()
		end
	end,
	Open = function()
		looked.mouse = true
		Stand()
		Paint()
	end,
	-- The map moved, so the mouse is over a different spot.
	Map = function() looked.mouse = true end,
	Scale = function() looked.mouse = true end,
	Pan = function() looked.mouse = true end,
	Tick = function(dt)
		-- The overlay doesn't show the panel.
		if View.Overlaid() then return end
		readIn = readIn - dt
		if readIn <= 0 then
			readIn = READ
			Read()
		end
		-- Open or close the two extra rows. The mouse row sits above "Keep it here" and moves up with it.
		local keepH = keep.on and ROW or 0
		if keep.h ~= keepH then
			keep.h = Ease(keep.h, keepH, dt, 0.5)
			keep:SetAlpha(keep.h / ROW)
			keep:SetShown(keep.h > 0)
			MouseAt(PAD + ROW + keep.h)
		end
		local mouseH = mouse.on and ROW or 0
		if mouse.h ~= mouseH then mouse.h = Ease(mouse.h, mouseH, dt, 0.5) end
		local height = PAD * 2 + ROW + keep.h + mouse.h
		if plate.height ~= height then
			plate.height = height
			plate:SetHeight(height)
		end
		local want = mouse.on and 1 or 0
		if mouse.alpha ~= want then
			mouse.alpha = Ease(mouse.alpha, want, dt, 0.02)
			mouse:SetAlpha(mouse.alpha)
		end
		-- True keeps this running every frame.
		return keep.h ~= keepH or mouse.h ~= mouseH or mouse.alpha ~= want
	end,
})

ns.OnApply(Paint)
