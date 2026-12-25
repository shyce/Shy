-- Taking our cooldown manager apart in Edit Mode, and its controls on the Edit Mode panel (P.Panel).
--
-- While it's apart, there is one mover per piece: the game's frames from Move.lua, the swing timer and a rogue's
-- combo points ("blades"). An outline ("socket") marks where each belongs. Drop a piece near its socket, on the
-- background ("plate") or on the grey "shell" and it goes back in. Dropped anywhere else it becomes loose:
-- ns.char.loose[key] is set and Shy.HUD saves its position and size.
--
-- Pieces in Move.FREE (the cast bar) can be dragged out without taking the rest apart.

local ADDON, ns = ...
local T = ns.T
local UI, HUD, Theme = Shy.UI, Shy.HUD, Shy.Theme
local abs, floor = math.abs, math.floor
local C = UI.colors

local P = {}
ns.Pieces = P

local SNAP_SEAT = 24   -- dropped this close to its socket, a piece goes back in
local STILL = 4        -- dropped this close to where it was picked up, it counts as not moved
local SHELL_W, SHELL_H = 300, 56
-- Pieces that aren't game frames: key -> HUD box id.
local OWN = { swing = "shydock-swing", blades = "shyrogue-combo" }
local TITLES = { swing = "Swing timer", blades = "Combo points" }
-- A piece's rect in the plan (L.Cockpit in Layout.lua), where the name isn't its key.
local RECT = { essential = "gems", cast = "cast" }

local apart = false
local shell
local sockets = {}   -- key -> frame
local holder         -- parent of the sockets
local tracking       -- the piece being dragged: { box, key, from, wasLoose, docking }
local driver
local plan           -- the last plan passed to P.Refresh or P.Tidy
local lit            -- key of the socket shown in gold, because its piece is close enough to snap in

function P.Apart() return apart end

-- Calls fn(key, box, title) for every piece.
local function Each(fn)
	for _, piece in ipairs(ns.Move.pieces) do fn(piece.key, piece.box, piece.title) end
	for key, id in pairs(OWN) do
		local box = HUD.Find(id)
		if box then fn(key, box, TITLES[key]) end
	end
end

local function KeyOf(box)
	local found
	Each(function(key, each)
		if each == box then found = key end
	end)
	return found
end

local function BoxOf(key)
	local found
	Each(function(each, box)
		if each == key then found = box end
	end)
	return found
end

-- Returns left, bottom, width and height in UIParent units, or nil when the box has no position or it's secret.
local function Rect(box)
	local l, b, w, h = box:GetLeft(), box:GetBottom(), box:GetWidth(), box:GetHeight()
	if l == nil or b == nil or w == nil or h == nil then return nil end
	if issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h) then return nil end
	local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * s, b * s, w * s, h * s
end

-- Returns where the box's bottom left corner goes when it's in place, in UIParent units.
local function SeatOf(key, box)
	if not plan then return nil end
	local point, x, y = ns.Layout.Seat(key, plan)
	if not point then return nil end
	local _, _, w = Rect(box)
	if not w then return nil end
	local left = UIParent:GetWidth() / 2 + x
	if point == "BOTTOMRIGHT" then left = left - w elseif point == "BOTTOM" then left = left - w / 2 end
	return left, y
end

local function Near(box, key)
	local l, b = Rect(box)
	local sl, sb = SeatOf(key, box)
	if not (l and sl) then return false end
	return abs(l - sl) <= SNAP_SEAT and abs(b - sb) <= SNAP_SEAT
end

-- Sockets: a dark recess when the piece is out, gold when it's close enough to snap in, and only a faint outline
-- when the piece is in place.

local GLOW_REACH = 2

local function Socket(key)
	local f = CreateFrame("Frame", nil, holder)
	f:EnableMouse(false)
	f.hollow = f:CreateTexture(nil, "BACKGROUND")
	f.hollow:SetAllPoints()
	f.hollow:SetTexture(Shy.MEDIA .. "HoverRim")
	f.hollow:SetTextureSliceMargins(4, 4, 4, 4)
	f.hollow:SetAlpha(0.85)
	f.well = f:CreateTexture(nil, "BACKGROUND", nil, -1)
	f.well:SetAllPoints()
	f.well:SetColorTexture(0, 0, 0, 0.35)
	f.glow = f:CreateTexture(nil, "ARTWORK")
	f.glow:SetPoint("TOPLEFT", -GLOW_REACH, GLOW_REACH)
	f.glow:SetPoint("BOTTOMRIGHT", GLOW_REACH, -GLOW_REACH)
	f.glow:SetTexture(Shy.Skin.GLOW)
	f.glow:SetTextureSliceMargins(Shy.Skin.GLOW_SLICE, Shy.Skin.GLOW_SLICE, Shy.Skin.GLOW_SLICE, Shy.Skin.GLOW_SLICE)
	f.glow:SetBlendMode("ADD")
	UI.Tint(f.glow, C.alert, 0.55)
	f.outline = CreateFrame("Frame", nil, f)
	f.outline:SetAllPoints()
	UI.Skin(f.outline, { 0, 0, 0, 0 }, C.border)
	sockets[key] = f
	return f
end

local function Paint(key, f, gold)
	-- A piece being dragged counts as out.
	local loose = ns.char.loose[key] or (tracking ~= nil and tracking.key == key)
	f.hollow:SetShown(loose)
	f.well:SetShown(loose)
	f.glow:SetShown(loose and gold)
	f.outline:SetShown(not loose)
	UI.Tint(f.hollow, gold and C.alert or Theme.skin.metal, 0.85)
end

local function Holder()
	if not holder then
		holder = CreateFrame("Frame", "ShyDockSockets", UIParent)
		holder:SetAllPoints(UIParent)
		holder:SetFrameStrata("HIGH")
		holder:SetFrameLevel(40)   -- under the movers
		holder:EnableMouse(false)
	end
	return holder
end

-- Draws the sockets from plan `c`, or from the last plan when nil. Outside the taken-apart mode it only draws the
-- socket of the Move.FREE piece being dragged.
function P.Refresh(c)
	if c then plan = c end
	local only = not apart and tracking and tracking.key or nil
	if not ((apart or only) and plan) then return end
	Holder()
	local middle = UIParent:GetWidth() / 2
	local used = {}
	-- The swing timer and the cast bar use the same row, so only one of their sockets is drawn: the cast bar's,
	-- unless the swing timer alone is out.
	local shared = plan.rects.swing ~= nil and plan.rects.cast ~= nil
	local swingOwns = shared and ns.char.loose.swing == true and not ns.char.loose.cast
	Each(function(key)
		local r = plan.rects[RECT[key] or key]
		if key == "bars" then r = plan.rects.barsWing end
		if only ~= nil and only ~= key then r = nil end
		if shared and only == nil and ((key == "swing" and not swingOwns) or (key == "cast" and swingOwns)) then r = nil end
		if r then
			local f = sockets[key] or Socket(key)
			f:ClearAllPoints()
			f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", middle + r[1], r[2])
			f:SetSize(math.max(1, r[3] - r[1]), math.max(1, r[4] - r[2]))
			Paint(key, f, lit == key)
			f:Show()
			used[key] = true
		end
	end)
	for key, f in pairs(sockets) do
		if not used[key] then f:Hide() end
	end
	holder:Show()
end

local Shelve

-- Dragging

-- Runs each frame of a drag. Lights the socket once the piece is close enough.
local function Watch()
	local box, key = tracking.box, tracking.key
	-- About to dock to another piece, it won't go into its socket.
	tracking.docking = box.docking ~= nil
	local near = not tracking.docking and Near(box, key)
	local want = near and key or nil
	if want ~= lit then
		lit = want
		for each, f in pairs(sockets) do Paint(each, f, lit == each) end
	end
end

-- Is the piece's center over the cooldown manager's background? plan.low includes the cast bar's row, open or not.
local function Over(box)
	local l, b, w, h = Rect(box)
	local r = plan and plan.rects.box
	if not (l and r) then return false end
	local x, y = l + w / 2 - UIParent:GetWidth() / 2, b + h / 2
	return x >= r[1] and x <= r[3] and y >= math.min(r[2], plan.low or r[2]) and y <= r[4]
end

local function OnShell(box)
	if not (apart and shell) then return false end
	local l, b, w, h = Rect(box)
	local sl, sb, sw, sh = Rect(shell)
	if not (l and sl) then return false end
	local x, y = l + w / 2, b + h / 2
	return x >= sl and x <= sl + sw and y >= sb and y <= sb + sh
end

-- Was it only clicked, or dragged a hair? `from` is { left, bottom } at pickup.
local function Unmoved(from, box)
	local l, b = Rect(box)
	return from ~= nil and l ~= nil and abs(l - from[1]) <= STILL and abs(b - from[2]) <= STILL
end

P.Watching = Watch   -- for tests

-- docked: dropped onto another piece's edge, so it stays there even if its socket is close.
local function Dropped(box, key, from, wasLoose, docked)
	if not docked and Unmoved(from, box) then
		ns.char.loose[key] = wasLoose
		if not wasLoose then HUD.Forget(box) end
	elseif not docked and (Near(box, key) or Over(box) or OnShell(box)) then
		ns.char.loose[key] = nil
		HUD.Forget(box, true)
	else
		ns.char.loose[key] = true
		if box.foreign then box.given = nil end
	end
	lit = nil
	ns.Move.Touch()
	ns.Arrange.Soon("pieces")
	T:Apply()
end

-- The shell is a grey box that replaces the cooldown manager's box (Move.handle) while it's apart. It keeps the
-- same panel and menu, and Shelve puts it at the left of the screen's empty middle.
function Shelve()
	if not shell or ns.Placed(shell) then return end
	local left, bottom, _, top = HUD.Room(shell)
	HUD.SetHome(shell, { "LEFT", "BOTTOMLEFT", left, (bottom + top) / 2 })
end

local function Shell()
	shell = HUD.Create({
		id = "shydock-shell", title = "Cooldown manager", group = "screen",
		width = SHELL_W, height = SHELL_H,
		point = { "CENTER", "CENTER", 0, 0 },   -- Shelve moves it
		shown = function() return false end,      -- never outside Edit Mode
		away = function() return not apart end,
		grey = function() return "Taken apart  \194\183  drop a piece here to put it back" end,
	})
	shell.ownSize = true
	shell.panel = function(...) return P.Panel(...) end
	shell.menu = function(root) if ns.Move.handle.menu then ns.Move.handle.menu(root) end end
	P.shell = shell
end

-- Entering and leaving

-- Opens Edit Mode if it isn't open. Returns false when it can't, in combat for one.
function P.Enter()
	if apart then return true end
	if InCombatLockdown() then return false end
	if not HUD.IsUnlocked() then HUD.SetUnlocked(true) end
	if not HUD.IsUnlocked() then return false end
	apart = true
	Holder()
	for key, id in pairs(OWN) do
		local box = HUD.Find(id)
		if box then HUD.SetStill(box, false) end
	end
	ns.Cockpit.SetApart(true)
	HUD.Update(ns.Move.handle)
	Shelve()
	HUD.Update(shell)
	ns.Move.Sync()
	ns.Arrange.Soon("pieces")
	return true
end

function P.Leave()
	if not apart then return end
	apart = false
	tracking, lit = nil, nil
	if driver then driver:Hide() end
	if holder then holder:Hide() end
	ns.Cockpit.SetApart(false)
	HUD.Update(ns.Move.handle)
	if shell then HUD.Update(shell) end
	ns.Move.Sync()
	ns.Arrange.Soon("pieces")
	T:Apply()
end

function P.Toggle()
	if apart then P.Leave() else P.Enter() end
end

-- Taking a piece out and putting it back

function P.SetLoose(key, loose)
	local box = BoxOf(key)
	if loose then
		-- "wait": Move.lua puts it under the cooldown manager until you drag it somewhere.
		ns.char.loose[key] = "wait"
		if box then
			if box.foreign then box.given, box.placed = nil, nil end
			HUD.SetStill(box, false)
			HUD.Forget(box, true)
		end
	else
		ns.char.loose[key] = nil
		if box then HUD.Forget(box, true) end
	end
	ns.Move.Touch()
	ns.Arrange.Soon("pieces")
	T:Apply()
end

function P.PutAll()
	for key in pairs(ns.char.loose) do
		local box = BoxOf(key)
		if box then HUD.Forget(box, true) end
	end
	wipe(ns.char.loose)
	ns.Move.Touch()
	ns.Arrange.Soon("pieces")
	T:Apply()
end

function P.AnyLoose()
	return next(ns.char.loose) ~= nil
end

-- Adds to a piece's right-click menu in Edit Mode.
function P.Menu(root, piece)
	local key = piece.key
	local own = root:CreateCheckbox("Separate", function() return ns.char.loose[key] and true or false end,
		function() P.SetLoose(key, not ns.char.loose[key]) end)
	own:SetTooltip("Ticked, it stays where you put it. Unticked, it's back in the cooldown manager.")
end

-- The Edit Mode panel

local ROW_LABEL = 14   -- height of the label above the choices
local CHIP_H = 26      -- height of a choice button
local DESC = {
	side = "Which side the tracked bars hang off.",
}

local function Setting(key)
	return function() return T.db[key] end, function(v) Shy.Settings.Change("Dock", key, v) end
end

-- A label with a button for each of `keys` under it, one picked at a time. make(button, key, width, height) draws the
-- button's content.
local function Row(panel, group, width, label, keys, height, get, set, make, desc)
	local V = ns.Vessel
	local row = CreateFrame("Frame", nil, panel)
	row:SetSize(width, ROW_LABEL + height)
	row.label = UI.Text(row, label, UI.TYPE.note, false, C.dim)
	row.label:SetPoint("TOPLEFT")
	row.buttons = {}
	local each = (width - (#keys - 1) * 6) / #keys
	for i, key in ipairs(keys) do
		local b = CreateFrame("Button", nil, row)
		b:SetSize(each, height)
		b:SetPoint("TOPLEFT", (i - 1) * (each + 6), -ROW_LABEL)
		b:SetScript("OnClick", function()
			if InCombatLockdown() then return end
			set(key)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			group:Refresh()
		end)
		UI.Help(b, V.NAMES[key], V.WORDS[key] or desc)
		UI.KeyPress(b, { fill = C.bg })
		make(b, key, each, height)
		row.buttons[key] = b
	end
	function row:Refresh()
		local picked = get()
		for key, b in pairs(self.buttons) do
			local lit = picked == key
			b:SetOn(lit)
			if b.Draw then b:Draw(lit) end
		end
	end
	group:Add(row)
	return row
end

-- A small box for SideChip's drawing of the cooldown manager and its bars.
local function Little(parent, w, h)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(w, h)
	UI.Skin(f, C.panel, Theme.skin.metal)
	return f
end

local function SideChip(b, key)
	local V = ns.Vessel
	local box = Little(b, 18, 14)
	local flap = Little(b, 8, 8)
	box:SetPoint("LEFT", key == "left" and 14 or 5, 0)
	flap:SetPoint(key == "left" and "RIGHT" or "LEFT", box, key == "left" and "LEFT" or "RIGHT", key == "left" and -2 or 2, 0)
	b.name = UI.Text(b, V.NAMES[key], UI.TYPE.note, true)
	b.name:SetPoint("RIGHT", -6, 0)
end

-- Built once, then laid out each time the panel opens. Put(row, height) places a row under the last one.
function P.Panel(panel, Put, group, width)
	local v = panel.vessel
	if not v then
		v = {}
		local L, V = ns.Layout, ns.Vessel
		local getSide, setSide = Setting("barsSide")
		v.side = Row(panel, group, width, "Tracked bars", V.SIDES, CHIP_H, getSide, setSide, SideChip, DESC.side)
		-- Applied when the slider is released (`settle`), since each change lays the whole cooldown manager out again.
		local function Size() return floor((T.db.cockpitScale or 1) * 100 + 0.5) end
		v.size = group:Slider(panel, "Size", floor(L.SCALE_MIN * 100 + 0.5), floor(L.SCALE_MAX * 100 + 0.5), floor(L.SCALE_STEP * 100 + 0.5),
			function() return v.asked or Size() end,
			function(x) v.asked = x end,
			{ width = width, format = function(x) return x .. "%" end,
				desc = "Scales the whole cooldown manager, from 75% to 150%.",
				settle = function(x)
					v.asked = nil
					if x ~= Size() then V.Wear({ scale = x / 100 }) end
				end })
		v.actions = CreateFrame("Frame", nil, panel)
		v.actions:SetSize(width, 22)
		local half = (width - 6) / 2
		v.apart = UI.Button(v.actions, "Take apart", half, function()
			P.Toggle()
			group:Refresh()
		end)
		v.apart:SetPoint("LEFT")
		UI.Help(v.apart, "Take apart", "You can drag each piece out, or drop it back in place.")
		v.all = UI.Button(v.actions, "Put all back", half, function()
			P.PutAll()
			group:Refresh()
		end)
		v.all:SetPoint("RIGHT")
		UI.Help(v.all, "Put all back", "Puts back every piece you took out or moved in Edit Mode.")
		function v.actions:Refresh()
			v.apart:SetLabel(apart and "Put together" or "Take apart")
			v.all:SetUsable(P.AnyLoose(), "Every piece is in place.")
		end
		group:Add(v.actions)
		panel.vessel = v
	end
	Put(v.side, ROW_LABEL + CHIP_H)
	Put(v.size, 38)
	Put(v.actions, 22)
end

function P.Apply()
	if apart then P.Refresh() end
end

local function Lifted(box)
	local key = KeyOf(box)
	if not key or not (apart or ns.Move.FREE[key]) then return end
	local l, b = Rect(box)
	tracking = { box = box, key = key, from = l and { l, b } or nil, wasLoose = ns.char.loose[key] }
	if not driver then
		driver = CreateFrame("Frame")
		driver:SetScript("OnUpdate", Watch)
	end
	driver:Show()
	P.Refresh()
	Watch()   -- so the socket is right before the first OnUpdate
end

local function LetGo(box)
	if not (tracking and tracking.box == box) then return end
	local key, from, wasLoose = tracking.key, tracking.from, tracking.wasLoose
	local docked = tracking.docking or box.docking ~= nil or HUD.DockedByHand(box) ~= nil
	tracking = nil
	if driver then driver:Hide() end
	if not apart and holder then holder:Hide() end
	Dropped(box, key, from, wasLoose, docked)
end

-- Edit Mode drags Blizzard's frames, so follow its drag handlers. Not every frame has them.
local watched = {}
function P.Watch(piece)
	local frame = piece.box.foreign
	if not frame or watched[frame] then return end
	watched[frame] = true
	if type(frame.OnDragStart) == "function" then hooksecurefunc(frame, "OnDragStart", function() Lifted(piece.box) end) end
	if type(frame.OnDragStop) == "function" then hooksecurefunc(frame, "OnDragStop", function() LetGo(piece.box) end) end
end

-- Puts back loose pieces that shouldn't be out: a stance or totem bar this character doesn't have, or a piece lying
-- on top of the cooldown manager. Move.Sync calls it with the plan.
function P.Tidy(c)
	if tracking or InCombatLockdown() then return end
	if c then plan = c end
	for key, how in pairs(ns.char.loose) do
		local box = BoxOf(key)
		if ns.Move.Unused(key) or (box and how ~= "wait" and not HUD.DockedByHand(box) and Over(box)) then
			ns.char.loose[key] = nil
			if box then HUD.Forget(box, true) end
		end
	end
end

function P.Start()
	Shell()
	Shy:On("SHY_HUD_LAYOUT", function(on)
		if not on then P.Leave() end
	end)
	Shy:On("SHY_HUD_MOVING", Lifted)
	Shy:On("SHY_HUD_MOVED", LetGo)
	for _, piece in ipairs(ns.Move.pieces) do P.Watch(piece) end
	Shy:On("SHY_COCKPIT", function()
		if apart then P.Refresh() end
	end)
end
