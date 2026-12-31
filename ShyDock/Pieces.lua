-- The parts of our cooldown manager: which ones you've taken out of it, and how they go back in.
--
-- A part is one of the game's frames that Move.lua places (cooldown rows, health and power, cast bar, stances...), the
-- swing timer or a rogue's combo points. A joined part is placed by the plan (L.Cockpit in Layout.lua). One that's out is
-- an ordinary HUD box, and Shy.HUD saves its place and size.
--
-- ns.char.loose[key] says which are out:
--   nil      joined
--   true     you dragged it out. If the cooldown manager lies over it later, it goes back in (P.Tidy)
--   "wait"   out for good. Without a place yet, Move.lua parks it under the cooldown manager
--   "kept"   P.SeparateAll left it in place. The plan still keeps its room free, so nothing else moves into it
--
-- Edit Mode draws the parts and their list from P.set, which Move.lua puts on the cooldown manager's handle
-- (HUD.SetPart in ShyCore/HUD.lua).

local ADDON, ns = ...
local T = ns.T
local UI, HUD, Theme = Shy.UI, Shy.HUD, Shy.Theme
local abs, floor, min = math.abs, math.floor, math.min
local C = UI.colors

local P = {}
ns.Pieces = P

local SNAP_SEAT = 24   -- dropped this close to its place, a part goes back in
local STILL = 4        -- dropped this close to where it was picked up, it counts as not moved
-- Parts that aren't game frames: key -> HUD box id.
local OWN = { swing = "shydock-swing", blades = "shyrogue-combo" }
local TITLES = { swing = "Swing timer", blades = "Combo points" }
-- A part's rect in the plan's `rects`, where the name isn't its key. The tracked bars' includes their panel.
local RECT = { essential = "gems", bars = "barsWing" }
-- A part's field in the plan's `present`, where the name isn't its key.
local PRESENT = { essential = "gems" }
-- The parts from top to bottom, as Edit Mode lists them. SWAPPED: with the utility cooldowns on top (T.db.rowOrder).
local ORDER = { "essential", "blades", "buffs", "display", "cast", "swing", "utility", "stances", "totems", "bars" }
local SWAPPED = { essential = "utility", utility = "essential" }

local tracking       -- the part being dragged: { box, key, from = { left, bottom }, was = its state at pickup }
local plan           -- the last plan from Move.Sync. nil while our cooldown manager is off
local would = {}     -- key -> { from = plan, c = that plan with this part joined }
local keyOf = setmetatable({}, { __mode = "k" })   -- box -> key
local listed = {}    -- the boxes in the Parts list, in order

-- Calls fn(key, box, title) for every part.
local function Each(fn)
	for _, piece in ipairs(ns.Move.pieces) do fn(piece.key, piece.box, piece.title) end
	for key, id in pairs(OWN) do
		local box = HUD.Find(id)
		if box then fn(key, box, TITLES[key]) end
	end
end

-- Undo, Redo and Revert in Edit Mode
--
-- Shy.HUD restores each part's place. What's out is in ns.char, so each part has a keeper for it (Shy.HUD.Undo), with the
-- id of its box: a drag's undo step only includes keepers with a noted id.

P.BARS_AT = "barsAt"   -- stands for ns.char.barsAt here. The other keys are those of ns.char.loose
local undo = {
	restored = {},    -- key -> the state set by Undo or Revert, until undo.Finish runs
	due = false,      -- undo.Finish runs next frame
	differs = false,  -- a state changed since it last ran
}

local function State(key)
	if key == P.BARS_AT then return ns.char.barsAt end
	return ns.char.loose[key]
end

-- value: a state from the header for a part, a position for P.BARS_AT. nil or false: joined, or the default position.
local function SetState(key, value)
	value = value or nil
	local was = State(key)
	if was == value then return end
	if type(was) == "table" and type(value) == "table" and was[1] == value[1] and was[2] == value[2] and was[3] == value[3] then return end
	undo.differs = true
	if type(value) == "table" then value = Shy.CopyTable(value) end
	if key == P.BARS_AT then ns.char.barsAt = value else ns.char.loose[key] = value end
end

-- Places everything after an undo, once every keeper is done. It sets the states again first, because undoing a picked
-- layout replaces ns.char (L.Unpreview), before or after these keepers.
function undo.Finish()
	undo.due = false
	for key, value in pairs(undo.restored) do
		SetState(key, value)
		undo.restored[key] = nil
	end
	if not undo.differs then return end
	undo.differs = false
	ns.Move.Now()
	ns.Arrange.Soon("pieces")
	T:Apply()
end

local function Restore(key, value)
	undo.restored[key] = value or false
	SetState(key, value)
	if undo.due then return end
	undo.due = true
	C_Timer.After(0, undo.Finish)
end

-- Adds a part to Edit Mode's undo. key: in ns.char.loose, or P.BARS_AT. id: its box's id. Two game frames can share a key
-- (`stead` in Layout.ROWS). Each has a keeper then, and `like` makes a change count once.
function P.Undoes(key, id, title)
	if not HUD.Undo then return end
	HUD.Undo.Keeper({ id = id, title = title, like = "shydock " .. key,
		-- Always a table, because Editor.lua skips a keeper that returns nil.
		take = function() return { out = State(key) or false } end,
		put = function(kept) Restore(key, type(kept) == "table" and kept.out or nil) end,
		home = function() Restore(key, nil) end })
end

-- Records a change to a part as an undo step and lights Edit Mode's Save button. Does nothing while Edit Mode is closed.
-- box: nil for all of them. what: "separated" or "put back". nil: worked out from how its place changed.
function P.Noted(box, what)
	if not HUD.Undo then return end
	HUD.Undo.Note(box, what)
	if HUD.Editor and HUD.Editor.Light then HUD.Editor.Light() end
end

-- What there is, and where it goes

local function KeyOf(box)
	local key = keyOf[box]
	if key then return key end
	Each(function(each, other) keyOf[other] = each end)
	return keyOf[box]
end

local function IsUp(name)
	local frame = _G[name]
	local shown = frame ~= nil and frame:IsShown()
	return not issecretvalue(shown) and shown == true
end

-- The box of a part, or nil. The possess bar has the stance bar's key and replaces it while it shows.
local function BoxOf(key)
	if OWN[key] then return HUD.Find(OWN[key]) end
	local first
	for _, piece in ipairs(ns.Move.pieces) do
		if piece.key == key then
			if not first then first = piece elseif IsUp(piece.name) and not IsUp(first.name) then first = piece end
		end
	end
	return first and first.box
end

-- Returns left, bottom, width and height in UIParent units, or nil when the box has no position or it's secret.
local function Rect(box)
	local l, b, w, h = box:GetLeft(), box:GetBottom(), box:GetWidth(), box:GetHeight()
	if l == nil or b == nil or w == nil or h == nil then return nil end
	if issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h) then return nil end
	local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * s, b * s, w * s, h * s
end

-- Whether the tracked bars have a separate place, beside the cooldown manager or by your frames. They have a handle of
-- their kind then (M.bars in Move.lua) and aren't a part.
local function BarsApart()
	local L = ns.Layout
	return not T.db.joined or (L.IsActive() and ns.Console.ROLES[L.Style()] ~= nil)
end

-- Whether this character has that part at all, switched on or not.
local function Has(key)
	if ns.Move.Unused(key) then return false end
	if key == "cast" then return ns.Layout.WasSeated("cast") or ns.char.loose.cast ~= nil end
	if key == "blades" then return UnitClassBase("player") == "ROGUE" and T.db.arrange and T.db.blades and true or false end
	if key == "bars" then return ns.char.loose.bars ~= nil or not BarsApart() end
	return true
end

-- Whether plan `c` has room for a part: it's switched on, and joined or "kept".
local function Planned(key, c)
	if key == "totems" then return not ns.Move.Unused("totems") end
	if key == "blades" then return c.rects.blades ~= nil end
	-- With no cooldowns shown the stance bar sits on the action bars, still placed by the plan.
	if key == "stances" and c.stancesOff then return c.rects.stances ~= nil end
	return c.present[PRESENT[key] or key] and true or false
end

local function Joined(key, c)
	return not ns.char.loose[key] and Has(key) and Planned(key, c)
end

-- Whether every part that shows is out. The handle is only a small named place then.
function P.AllOut()
	if not plan then return false end
	local out = false
	for _, key in ipairs(ORDER) do
		if ns.char.loose[key] then
			out = out or Has(key)
		elseif not (key == "stances" and plan.stancesOff) and Joined(key, plan) then
			return false
		end
	end
	return out
end

-- The current plan with a part joined, to show where one that's out would go. The cast bar's and the swing timer's row is
-- open in it. nil without a plan.
local function With(key)
	local state = ns.char.loose[key]
	if not plan or (state == "kept" and ns.Layout.KEEPS[key]) then return plan end
	-- The swing timer's row can be closed while it's joined, and has no rect then.
	if not state and (key ~= "swing" or plan.rects.swing or not plan.present.swing) then return plan end
	local kept = would[key]
	if kept and kept.from == plan then return kept.c end
	local L = ns.Layout
	local _, now = L.Plan()
	local view, present = L.Shown(now), L.Present(now, {})
	present[PRESENT[key] or key] = true
	present.tiles = present.utility or present.stances
	view.present = present
	if key == "cast" then view.casting = true end
	if key == "swing" then view.casting, view.swinging = false, true end
	if key == "blades" then view.blades = true end
	would[key] = { from = plan, c = L.Cockpit(view) }
	return would[key].c
end

-- Where a part's bottom left corner goes in plan `c`, in UIParent units. nil if it has no place in it.
local function SeatOf(key, box, c)
	local point, x, y = ns.Layout.Seat(key, c)
	if not point then return nil end
	local _, _, w = Rect(box)
	if not w then return nil end
	local left = UIParent:GetWidth() / 2 + x
	if point == "BOTTOMRIGHT" then left = left - w elseif point == "BOTTOM" then left = left - w / 2 end
	return left, y
end

local function Near(box, key)
	local c = With(key)
	if not (c and Planned(key, c)) then return false end
	local l, b = Rect(box)
	local sl, sb = SeatOf(key, box, c)
	if not (l and sl) then return false end
	return abs(l - sl) <= SNAP_SEAT and abs(b - sb) <= SNAP_SEAT
end

-- Is the box's center over the cooldown manager? plan.low includes the cast bar's row, open or not.
local function Over(box)
	local l, b, w, h = Rect(box)
	local r = plan and plan.rects.box
	if not (l and r) then return false end
	local x, y = l + w / 2 - UIParent:GetWidth() / 2, b + h / 2
	return x >= r[1] and x <= r[3] and y >= min(r[2], plan.low or r[2]) and y <= r[4]
end

local function OnHandle(box)
	local l, b, w, h = Rect(box)
	local hl, hb, hw, hh = Rect(ns.Move.handle)
	if not (l and hl) then return false end
	local x, y = l + w / 2, b + h / 2
	return x >= hl and x <= hl + hw and y >= hb and y <= hb + hh
end

-- Taking out and putting back

-- Updates what Edit Mode reads from the box. Call it after a change to ns.char.loose. A joined cast bar can always be
-- dragged, the other joined parts only while the cooldown manager is picked.
local function Tell(key, box)
	local out = ns.char.loose[key] ~= nil
	HUD.SetStill(box, not out and key ~= "cast")
	HUD.SetPart(box, Has(key) and BoxOf(key) == box and ns.Move.handle or nil, out)
end

local function Changed()
	ns.Move.Touch()
	ns.Arrange.Soon("pieces")
	T:Apply()
end

-- Takes a part out, parked under the cooldown manager, or puts it back. Only changes its state. Changed places it.
local function Set(key, out)
	ns.char.loose[key] = out and "wait" or nil
	Each(function(each, box)
		if each ~= key then return end
		if out and box.foreign then box.given, box.placed = nil, nil end
		HUD.Forget(box, true)
		Tell(key, box)
	end)
end

function P.SetLoose(key, loose)
	Set(key, loose)
	local box = BoxOf(key)
	if box then P.Noted(box, loose and "separated" or "put back") end
	Changed()
end

local function AllBack()
	for _, key in ipairs(ORDER) do
		if ns.char.loose[key] then Set(key, false) end
	end
	Changed()
end

function P.PutAll()
	AllBack()
	P.Noted(nil, "put all pieces back")
end

function P.AnyLoose()
	for _, key in ipairs(ORDER) do
		if ns.char.loose[key] then return true end
	end
	return false
end

-- Takes every part out where it is, so nothing moves. The cast bar is placed in its row under health and power, with the
-- rows below it where they are during a cast. The swing timer shares that row, so it's parked under everything. Parts that
-- are switched off are parked there too, for when you switch them on. Not in combat: returns false.
function P.SeparateAll()
	if InCombatLockdown() or not ns.Layout.Plated() then return false end
	local L = ns.Layout
	local _, now = L.Plan()
	local view = L.Shown(now)
	view.casting, view.swinging = true, false
	local c = L.Cockpit(view)
	local spots = {}
	local loose = ns.char.loose
	for _, key in ipairs(ORDER) do
		local box = BoxOf(key)
		if box and Has(key) and not loose[key] then
			local left, bottom = SeatOf(key, box, c)
			if left and Planned(key, c) and key ~= "swing" then
				local scale = (box.foreign and box.homeScale or 1) * (c.scales[key] or c.scale or 1)
				if key == "cast" then left = UIParent:GetWidth() / 2 + (c.rects.cast[1] + c.rects.cast[3]) / 2 end
				spots[key] = { x = left / scale, y = bottom / scale, scale = scale }
				loose[key] = ns.Layout.KEEPS[key] and "kept" or "wait"
			else
				loose[key] = "wait"
			end
		end
	end
	Each(function(key, box)
		if not loose[key] then return end
		local spot = spots[key]
		if spot and key ~= "cast" and box == BoxOf(key) then HUD.SetSpot(box, spot) end
		Tell(key, box)
	end)
	-- Out of the cooldown manager the cast bar gets the game's size back. Then it can be centered in its row.
	ns.Move.Now()
	local cast, spot = BoxOf("cast"), spots.cast
	if cast and spot then
		local wide = cast:GetWidth()
		if not issecretvalue(wide) then spot.x = spot.x - wide / 2 end
		HUD.SetSpot(cast, spot)
	end
	P.Noted(nil, "separated all pieces")
	Changed()
	return true
end

-- The setting "Pieces": "together", "separate", or nil with only some of them out.
function P.Way()
	if not ns.char then return "together" end
	if P.AllOut() then return "separate" end
	return not P.AnyLoose() and "together" or nil
end

function P.SetWay(way)
	if way == P.Way() then return end
	if way == "separate" then P.SeparateAll() else P.PutAll() end
end

-- The keys of the parts that are out, for a shared setup. nil if there are none.
function P.Out()
	local out
	for _, key in ipairs(ORDER) do
		if ns.char.loose[key] then
			out = out or {}
			out[#out + 1] = key
		end
	end
	return out
end

-- Takes out exactly these. Call it before setting their positions: a joined part has none.
function P.TakeOut(keys)
	local want = {}
	for _, key in ipairs(keys or {}) do want[key] = true end
	for _, key in ipairs(ORDER) do
		if (ns.char.loose[key] ~= nil) ~= (want[key] == true) then Set(key, want[key]) end
	end
	Changed()
end

-- What Edit Mode asks about the parts. HUD.SetPart in ShyCore/HUD.lua documents each function.
local set = {}
P.set = set

function set.list() return listed end

function set.seat(box)
	local key = KeyOf(box)
	if not key or not plan then return nil end
	-- With everything out, a part goes back in by dropping it on the handle.
	if P.AllOut() then return Rect(ns.Move.handle) end
	-- The swing timer and the cast bar share a row. While both are joined only the cast bar can be picked there.
	if key == "swing" and not ns.char.loose.swing and Joined("cast", plan) then return nil end
	local c = With(key)
	if not Planned(key, c) then return nil end
	local r = c.rects[RECT[key] or key]
	if r and r[3] - r[1] > 1 then
		-- The rect of the essential cooldowns includes the margin of the slots behind them.
		local s = key == "essential" and c.m.slot or 0
		return UIParent:GetWidth() / 2 + r[1] + s, r[2] + s, r[3] - r[1] - 2 * s, r[4] - r[2] - 2 * s
	end
	local left, bottom = SeatOf(key, box, c)
	if not left then return nil end
	local _, _, w, h = Rect(box)
	return left, bottom, w, h
end

function set.lands(box)
	local key = KeyOf(box)
	if not key or not plan then return false end
	if P.AllOut() then return OnHandle(box) end
	return Near(box, key) or Over(box)
end

function set.take(box)
	local key = KeyOf(box)
	if not key then return end
	Set(key, true)
	Changed()
end

function set.back(box)
	local key = KeyOf(box)
	if not key then return end
	Set(key, false)
	Changed()
end

function set.all() AllBack() end

-- Only the two cooldown rows have an order.
function set.move(box, step, ask)
	local key = KeyOf(box)
	if not (key and SWAPPED[key] and plan) or not (Joined("essential", plan) and Joined("utility", plan)) then return false end
	local swapped = T.db.rowOrder == "utility"
	local top = swapped and "utility" or "essential"
	if (step > 0) ~= (key == top) then return false end
	if not ask then Shy.Settings.Change("Dock", "rowOrder", swapped and "cooldowns" or "utility") end
	return true
end

-- Move.Sync calls this once every part is placed. c: the plan, or nil while our cooldown manager is off.
function P.Assign(c)
	plan = c
	wipe(listed)
	if not c then
		wipe(would)
		Each(function(_, box) HUD.SetPart(box, nil) end)
		return
	end
	local swapped = T.db.rowOrder == "utility"
	for _, each in ipairs(ORDER) do
		local key = swapped and SWAPPED[each] or each
		local box = Has(key) and BoxOf(key)
		if box then listed[#listed + 1] = box end
	end
	Each(function(key, box)
		local has = false
		for _, other in ipairs(listed) do has = has or other == box end
		HUD.SetPart(box, has and ns.Move.handle or nil, ns.char.loose[key] ~= nil)
	end)
end

-- Dragging

-- Was it only clicked, or dragged a hair? `from` is { left, bottom } at pickup.
local function Unmoved(from, box)
	local l, b = Rect(box)
	return from ~= nil and l ~= nil and abs(l - from[1]) <= STILL and abs(b - from[2]) <= STILL
end

-- was: its state when it was picked up.
local function Dropped(box, key, from, was)
	local loose = ns.char.loose
	-- Moving one of the game's frames in Edit Mode has set it to true by now (`taken` in Move.lua).
	loose[key] = was
	-- Docked to another piece it's out, even over its place.
	local docked = HUD.DockedByHand(box) ~= nil
	if not docked and Unmoved(from, box) then
		if not was then HUD.Forget(box) end
	elseif not docked and set.lands(box) then
		loose[key] = nil
		HUD.Forget(box, true)
	else
		-- In "wait" it stays out, even if the cooldown manager lies over it later. The swing timer's `true` also keeps it
		-- up without our cooldown manager.
		loose[key] = key ~= "swing" and (was == "kept" or was == "wait" or P.AllOut()) and "wait" or true
		if box.foreign then box.given = nil end
	end
	Tell(key, box)
	local out = loose[key] ~= nil
	P.Noted(box, out ~= (was ~= nil) and (out and "separated" or "put back") or nil)
	Changed()
end

local function Lifted(box)
	local key = KeyOf(box)
	if not key or not plan or not Has(key) then return end
	local l, b = Rect(box)
	tracking = { box = box, key = key, from = l and { l, b } or nil, was = ns.char.loose[key] }
end

local function LetGo(box)
	if not (tracking and tracking.box == box) then return end
	local key, from, was = tracking.key, tracking.from, tracking.was
	tracking = nil
	Dropped(box, key, from, was)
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

-- Puts back parts that shouldn't be out: a stance or totem bar this character doesn't have, or one you dragged out that
-- the cooldown manager now lies over. Move.Sync calls it with the plan.
function P.Tidy(c)
	if tracking or InCombatLockdown() then return end
	if c then plan = c end
	local all = P.AllOut()
	for key, how in pairs(ns.char.loose) do
		local box = BoxOf(key)
		if ns.Move.Unused(key) or (box and how == true and not all and not HUD.DockedByHand(box) and Over(box)) then
			ns.char.loose[key] = nil
			if box then HUD.Forget(box, true) end
		end
	end
end

-- The Edit Mode panel of the whole cooldown manager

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
		panel.vessel = v
	end
	Put(v.side, ROW_LABEL + CHIP_H)
	Put(v.size, 38)
end

function P.Start()
	for key, id in pairs(OWN) do P.Undoes(key, id, TITLES[key]) end
	Shy:On("SHY_HUD_LAYOUT", function(on)
		if not on then tracking = nil end
	end)
	Shy:On("SHY_HUD_MOVING", Lifted)
	Shy:On("SHY_HUD_MOVED", LetGo)
	for _, piece in ipairs(ns.Move.pieces) do P.Watch(piece) end
end
