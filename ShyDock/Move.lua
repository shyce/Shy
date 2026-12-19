-- Edit Mode for the console: dragging the cockpit, and picking the console and its size.
--
-- The cockpit is made of Blizzard frames (personal resource display, cooldown
-- viewers, stance bar, cast bar). Each is adopted into Shy.HUD, held still while
-- seated (no mover of its own) and given its seat (Layout.Seat) as a home at the
-- vessel's scale; one stand-in box drags them all. The stand-in covers the whole
-- group as it shows (the box, the gems half out of its top, the tiles half out of
-- its foot, the tracked buffs and their wing, the Shift strip docked at its end), so
-- in the editor it reads as one piece; `hold` is where the cockpit's box lies within
-- it, for turning the stand-in's place back into the cockpit's. The position is saved
-- in T.db.cockpit / cockpitX, the size in T.db.cockpitScale (the wheel on the stand-in),
-- not in Edit Mode. The tracked bars have a home of their own, not in the cockpit (beside the plate in a
-- classic layout, L.Beside; by your frames in one by role, P.BarsHome), unless "Bars and pings on it" joins
-- them to it, and a stand-in of their own over it ("Tracked bars"): dragged, the home moves (ns.char.barsAt,
-- until the next setup or "Back to its place"). The pings and markers are ShyTip's own box (Arrange.lua).
-- Pieces are placed with plain SetPoint (HUD's `plain`) so no Edit Mode code
-- runs from addon code: the stance bar is protected, and waits for combat to end.
-- A piece taken out (Pieces.lua) or moved in Edit Mode is loose: its own HUD box, placed and sized by
-- the player, until it is put back or the next setup (ns.char.loose), or until Edit Mode's "Reset To
-- Default Position" seats it again. In the layout editor the seated pieces have no highlight of their
-- own (ShySkin): the stand-in is the one piece; taken apart (Pieces.lua), every piece has its own.

local ADDON, ns = ...
local T = ns.T
local UI, HUD, Console = Shy.UI, Shy.HUD, ns.Console
local max, min = math.max, math.min

local M = {}
ns.Move = M

local ID = "shydock-cockpit"
local MARGIN = 40          -- minimum gap between the cockpit's top and the screen's
-- The console's picker, a tab of Edit Mode's Layout window (M.ConsoleTab).
-- ROW: its head row (the sizes, the search) and its foot (Put it back); GAP: between its rows and along one;
-- NAME: the row's name's size; BACK: Put it back's width; CARD: a card's least width; BAR: the cards' scroll bar;
-- SEARCH: the search's least width beside the sizes (under them when there is less) and its most; LEAST: the
-- narrowest it lays out; ROWS: the rows of cards it asks room for; WAIT, TRIES: a pick still going on is waited for.
-- KEEPER: its name to Edit Mode's Save, Revert and Undo.
local TAB = { ROW = 26, GAP = 8, NAME = 11, BACK = 104, CARD = 150, BAR = 14, SEARCH = 150, SEARCH_MOST = 240, LEAST = 240,
	ROWS = 2, WAIT = 0.1, TRIES = 20, DIM = 0.4, KEEPER = "shydock-console" }
local SETTLE = 0.3
local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "ADDON_LOADED" }
-- The totem bar is the one piece that isn't in Layout.ROWS.
local TOTEMS = { key = "totems", frame = "MultiCastActionBarFrame", group = "special" }

local handle
-- The tracked bars' stand-in in a layout by role (their home is apart from the cockpit), and that home now.
local BARS_ID = "shydock-bars"
local bars, barsHome
local pieces, adopted = {}, {}
M.pieces = pieces
-- Pieces with a handle of their own even while seated: dragged out of the cooldown manager, or back in.
local FREE = { cast = true }
M.FREE = FREE
-- The cockpit's box within the stand-in: offsets, the stand-in's size, and the box's own size.
local hold = { dx = 0, dy = 0, w = 0, h = 0, bw = 300, bh = 79 }
-- Boxes of ShyDock's own seated like the game's frames (the swing row): key -> HUD box id.
local OWN = { swing = "shydock-swing" }
-- The picker's state. aim: the pick being worn; held: what stood before the first pick still held (Layout's Hold);
-- laid: how often the console was put back as it is; owed: a step to put back once the fight is over.
local pick = { laid = 0, now = {} }
local pending
-- A stand-in in your hand (by), where it was taken from (l, b), and the pieces that hang on it.
local carry = {}
-- The last plan seated was bare: the stance bar stands on the bars' block, not with the plate.
local lipped = false

-- Pieces and seats

-- The cooldown viewers load on demand, so this is retried.
local function Adopt(key, name, group)
	local frame = name and _G[name]
	if not frame or adopted[name] then return end
	adopted[name] = true
	local piece = { key = key, name = name }
	-- Edit Mode's own name for the frame ("Essential Cooldowns"), in plain words always.
	piece.title = HUD.Frames and HUD.Frames.Title(frame) or name
	piece.box = HUD.Adopt(frame, {
		id = "shydock-" .. name, title = piece.title, editMode = true, plain = true, scale = true, group = group,
		-- A handle in layout mode whether the game shows the frame or not (the cooldowns show only in a fight,
		-- the cast bar only while you cast): taken apart, every piece can be picked up.
		ghost = true,
		-- Moved in Edit Mode: drop its home without re-placing it mid-drag.
		taken = function(box)
			ns.char.loose[key] = true
			box.given, box.placed = nil, nil
		end,
		-- Reset to its default position in Edit Mode: its default is its seat.
		reset = function()
			ns.char.loose[key] = nil
			M.Touch()
		end,
	})
	-- Seated, a piece is still: the stand-in moves it. Taken apart or loose, it has its own mover.
	HUD.SetStill(piece.box, true)
	piece.box.menu = function(root)
		if ns.Pieces then ns.Pieces.Menu(root, piece) end
	end
	pieces[#pieces + 1] = piece
	if ns.Pieces then ns.Pieces.Watch(piece) end
end

local function AdoptAll()
	for _, def in ipairs(ns.Layout.ROWS) do
		Adopt(def.key, def.frame, def.group)
		Adopt(def.key, def.stead, def.group)
	end
	Adopt(TOTEMS.key, TOTEMS.frame, TOTEMS.group)
end

local function Same(a, b)
	if a == nil or b == nil then return a == b end
	return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end

local function SamePoint(a, point, to, x, y)
	return a ~= nil and a[1] == point and a[2] == to and a[3] == x and a[4] == y
end

local Union

-- A bar this character has nothing in (no stances or forms, no totems): kept in the vessel with no handle of its
-- own, even taken apart; there is nothing of it to place.
local function Unused(key)
	if key == "stances" then return GetNumShapeshiftForms() == 0 end
	if key == "totems" then return not HasMultiCastActionBar() end
	return false
end

M.Unused = Unused


-- A piece taken out from a menu (ns.char.loose[key] == "wait") and not placed since: it waits centred under the
-- cooldown manager's group, `clear` under it (and under the one waiting before it), where it can be seen and
-- picked up; never on the plate. (Dragged, or moved in Edit Mode, it is where it was left.) `below`: the foot of
-- what waits so far, nil for the group's. Returns its home and the new `below`.
local function Waiting(box, key, c, below)
	if not below then
		local _, bottom = Union(c)
		below = bottom
	end
	local h = box:GetHeight() * (c.scales[key] or c.scale or 1)
	local foot = below - ns.Layout.UNITS.CLEAR - h
	return { "BOTTOM", "BOTTOM", c.x, foot }, foot
end

-- Seat every piece from cockpit plan `c`; nil returns them to Blizzard's anchors. A seated piece is
-- still (the stand-in moves it) unless the vessel is taken apart, or it is free (the cast bar: dragged out of
-- its row, or back in, any time); a loose one has its own mover.
local function Seat(c)
	local apart = ns.Pieces ~= nil and ns.Pieces.Apart()
	local moved = false   -- returned: some piece was given another home or scale
	local below           -- the foot of what waits under the group so far
	lipped = c ~= nil and c.bare == true
	for _, piece in ipairs(pieces) do
		local home, loose = nil, ns.char.loose[piece.key]
		local pt, px, py
		if c and not loose and ns.Layout.WasSeated(piece.key) then
			pt, px, py = ns.Layout.Seat(piece.key, c)
		elseif c and loose == "wait" and not ns.Placed(piece.box) then
			home, below = Waiting(piece.box, piece.key, c, below)
		end
		local hasHome = pt ~= nil or home ~= nil
		HUD.SetStill(piece.box, hasHome and (not apart or Unused(piece.key)) and not FREE[piece.key])
		-- Each piece at the scale that puts its own measures on whole pixels (the plan's grid).
		local scale = hasHome and (c.scales[piece.key] or c.scale) or nil
		local same = pt ~= nil and SamePoint(piece.box.given, pt, "BOTTOM", px, py) or (pt == nil and Same(piece.box.given, home))
		if not same or (hasHome and piece.box.givenScale ~= scale) then
			HUD.SetHome(piece.box, pt and { pt, "BOTTOM", px, py } or home, scale)
			moved = true
		end
	end
	for key, id in pairs(OWN) do
		local box = HUD.Find(id)
		if box then
			local point, x, y = nil, nil, nil
			if c and not ns.char.loose[key] then point, x, y = ns.Layout.Seat(key, c) end
			if point then
				-- The swing timer shares the cast bar's row: while the cast bar is in it, they are one piece there.
				HUD.SetStill(box, not apart or (key == "swing" and not ns.char.loose.cast))
				local scale = c.scales[key] or c.scale
				if not SamePoint(box.defaultPoint, point, "BOTTOM", x, y) or box.givenScale ~= scale then
					HUD.SetHome(box, { point, "BOTTOM", x, y }, scale)
					moved = true
				end
			else
				HUD.SetStill(box, false)
				if c and ns.char.loose[key] == "wait" and not ns.Placed(box) then
					local home
					home, below = Waiting(box, key, c, below)
					local scale = c.scales[key] or c.scale
					if not Same(box.defaultPoint, home) or box.givenScale ~= scale then
						HUD.SetHome(box, home, scale)
						moved = true
					end
				end
			end
		end
	end
	return moved
end

-- Which of the plan's rects each row stands in (the rest share their row's key).
local RECT = { essential = "gems", cast = "cast" }

-- l, b, r, t grown round one more rect (none: as they were).
local function Spread(l, b, r, t, x1, y1, x2, y2)
	if not x1 then return l, b, r, t end
	return min(l, x1), min(b, y1), max(r, x2), max(t, y2)
end
local function Add(l, b, r, t, rect)
	if not rect then return l, b, r, t end
	return Spread(l, b, r, t, rect[1], rect[2], rect[3], rect[4])
end

-- The group's rectangle: the box and every piece showing around it, in the plan's units.
function Union(c)
	local box = c.rects.box
	local l, b, r, t = box[1], box[2], box[3], box[4]
	for _, def in ipairs(ns.Layout.ROWS) do
		local key = def.key
		-- Tracked bars with a home of their own are no part of it: they have their own stand-in (BarsHome). Nor is the
		-- stance bar on the bars' block (a bare plan: Layout.lua's Bare).
		if not ns.char.loose[key] and not (key == "bars" and c.barsApart) and not (key == "stances" and c.bare) then
			-- The cast bar and the display are the cockpit's while it holds them, shown or not;
			-- the rest only while something of theirs is on screen.
			local held = (key == "cast" or key == "display") and T:CockpitHolds(key) or ns.Layout.RowRect(def) ~= nil
			if held then l, b, r, t = Add(l, b, r, t, c.rects[RECT[key] or key]) end
		end
	end
	l, b, r, t = Add(l, b, r, t, c.rects.blades)
	-- The plate as a cast or a swing has it: grown down round the hand row.
	if (T:CockpitHolds("cast") or c.rects.swing) and c.low then l, b, r, t = Spread(l, b, r, t, box[1], c.low, box[3], box[4]) end
	-- The tracked bars' wing, while a bar is up and they are joined to the plate.
	if c.rects.barsWing and not c.barsApart then
		for _, def in ipairs(ns.Layout.ROWS) do
			if def.key == "bars" and ns.Layout.RowRect(def) ~= nil then l, b, r, t = Add(l, b, r, t, c.rects.barsWing) end
		end
	end
	-- The Shift strip (ShyTip) docked at the box's end: a Shy box, in screen units.
	local strip = HUD.Find("shytip-strip")
	if strip and strip.docked and strip:IsShown() then
		local left, bottom = strip:GetLeft(), strip:GetBottom()
		if left and bottom and not issecretvalue(left) and not issecretvalue(bottom) then
			local s, middle = strip:GetScale(), UIParent:GetWidth() / 2
			l, b, r, t = Spread(l, b, r, t, left * s - middle, bottom * s, (left + strip:GetWidth()) * s - middle,
				(bottom + strip:GetHeight()) * s)
		end
	end
	return l, b, r, t
end

-- The tracked bars' home of their own (a layout by role) while the plan has one, else nil.
local function BarsHome(c)
	return c and c.barsApart and not ns.char.loose.bars and c.rects.barsWing or nil
end

-- Put the stand-in over the cockpit's group, and the tracked bars' over their home.
local function Home(c)
	local box = c.rects.box
	local l, b, r, t = Union(c)
	hold.dx, hold.dy, hold.w, hold.h = box[1] - l, box[2] - b, r - l, t - b
	hold.bw, hold.bh = box[3] - box[1], box[4] - box[2]
	-- The plan's origin (the height setting) stands this far over the plate's top edge: the top row rides it.
	hold.dt = c.top - box[4]
	if math.abs(handle:GetWidth() - hold.w) > 0.01 or math.abs(handle:GetHeight() - hold.h) > 0.01 then
		handle:SetSize(hold.w, hold.h)
	end
	if not SamePoint(handle.defaultPoint, "BOTTOMLEFT", "BOTTOM", l, b) then
		HUD.SetHome(handle, { "BOTTOMLEFT", "BOTTOM", l, b })
	end
	local hadBars = barsHome ~= nil
	local home = BarsHome(c)
	barsHome = home
	if home then
		local bw, bh = home[3] - home[1], home[4] - home[2]
		if math.abs(bars:GetWidth() - bw) > 0.01 or math.abs(bars:GetHeight() - bh) > 0.01 then
			bars:SetSize(bw, bh)
		end
		if not SamePoint(bars.defaultPoint, "BOTTOMLEFT", "BOTTOM", home[1], home[2]) then
			HUD.SetHome(bars, { "BOTTOMLEFT", "BOTTOM", home[1], home[2] })
		end
		if not hadBars then HUD.Update(bars) end
	elseif hadBars or bars:IsShown() then
		HUD.Update(bars)
	end
end

-- Edit Mode shows the cast bar and the cooldown rows only while its own settings for them are on ("Cast Bar",
-- "Cooldown Viewer"): while the console is in use they are on, so its pieces show there to be moved; what they
-- were is kept (T.db.editShownWas) and given back once the console isn't in use.
local SHOWN = { Enum.EditModeAccountSetting.ShowCastBar, Enum.EditModeAccountSetting.ShowCooldownViewer }
local showing   -- the console's settings are on (nil: not looked at yet)
local function EditShown(on)
	if on == showing or InCombatLockdown() then return end
	showing = on
	local was = T.db.editShownWas
	if on then
		local now = {}
		for _, info in ipairs(C_EditMode.GetAccountSettings()) do now[info.setting] = info.value end
		was = was or {}
		for _, setting in ipairs(SHOWN) do
			if was[setting] == nil then was[setting] = now[setting] or 0 end
			if now[setting] ~= 1 then C_EditMode.SetAccountSetting(setting, 1) end
		end
		T.db.editShownWas = was
	elseif was then
		for _, setting in ipairs(SHOWN) do
			if was[setting] ~= nil then C_EditMode.SetAccountSetting(setting, was[setting]) end
		end
		T.db.editShownWas = nil
	end
end

function M.Sync()
	if not handle then return end   -- (not started yet: it syncs as it starts)
	-- In your hand: let go, it is seated from where it lies. (A carry never let go is let go now.)
	if carry.by then
		if HUD.InHand() then return end
		carry.Off(carry.by)
	end
	AdoptAll()
	EditShown(ns.Layout.Plated())
	if not ns.Layout.Plated() then
		Seat(nil)
		barsHome = nil
		HUD.Update(bars)
		return
	end
	local _, now = ns.Layout.Plan()
	local c = ns.Layout.Cockpit(now)
	if ns.Pieces and ns.Pieces.Tidy then ns.Pieces.Tidy(c) end
	local moved = Seat(c)
	if HUD.IsUnlocked() and not HUD.IsDragging(handle) and not HUD.IsDragging(bars) then Home(c) end
	-- Nothing moved: the plate is drawn from the plan just made, not planned from the screen again.
	if moved or not ns.Cockpit.MeasureFrom then ns.Cockpit.Measure() else ns.Cockpit.MeasureFrom(now, c) end
	if ns.Pieces then ns.Pieces.Refresh(c) end
end

-- Sync next frame, and again once row widths have settled. Returns true while a sync is due next frame (the
-- cockpit is measured then too), false when only the settle's is still to come.
local due = false
local function First()
	due = false
	M.Sync()
end
local function Settled()
	pending = nil
	M.Sync()
end
function M.Touch()
	if pending then return due end
	pending, due = true, true
	C_Timer.After(0, First)
	C_Timer.After(SETTLE, Settled)
	return true
end

-- Dragging the stand-in

-- Save the cockpit's position from the stand-in's rectangle (screen units), clamped
-- to the screen. The stand-in sized with the wheel (a scale other than 1) sizes the
-- vessel instead, about its top edge's middle, between the smallest and largest sizes.
local function Take(left, bottom, scale)
	local L = ns.Layout
	if math.abs(scale - 1) > 0.001 then
		T.db.cockpitScale = L.ClampScale((T.db.cockpitScale or 1) * scale)
		return
	end
	local w, h = UIParent:GetWidth(), UIParent:GetHeight()
	local bw, bh = hold.bw, hold.bh
	local cx, cy = left + hold.w / 2, bottom + hold.h / 2
	local x = cx + hold.dx + bw / 2 - hold.w / 2 - w / 2
	local top = cy + hold.dy + bh - hold.h / 2 + (hold.dt or 0)
	local reach = (w - bw) / 2
	T.db.cockpitX = max(-reach, min(reach, x))
	T.db.cockpit = max(bh + (hold.dt or 0), min(h - MARGIN, top)) / h * 100
end

-- The tracked bars' home taken from its stand-in's rectangle (screen units): its left edge from the screen's
-- middle, its top edge and its foot, per character. Layout.Moved keeps the edge the bars grow from, on screen.
local function TakeBars(left, bottom)
	ns.char.barsAt = { left - UIParent:GetWidth() / 2, bottom + bars:GetHeight(), bottom }
end

-- Taken, a stand-in carries what it stands for: each piece hangs on it where it stands (a SetPoint each), so the game
-- moves them as one and nothing is planned until you let go. Let go, the place is taken from where it lies, planned
-- once, and each piece seated again from there.
local function HangOn(box, to)
	if not (box and box:IsShown()) or ns.Placed(box) then return end
	local l, b = HUD.Act.Rect(box)
	if not l then return end
	local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	HUD.Attach(box, to, "BOTTOMLEFT", "BOTTOMLEFT", (l - carry.l) / s, (b - carry.b) / s)
	carry[#carry + 1] = box
end
-- Each where it stood before it was taken, the plate where the carry left it.
local function Unhang(box)
	if not box or carry.by ~= box then return end
	carry.by = nil
	local l, b = HUD.Act.Rect(box)
	ns.Cockpit.Unhang(l and l - carry.l or 0, l and b - carry.b or 0)
	for i = #carry, 1, -1 do
		local piece = carry[i]
		carry[i] = nil
		HUD.Apply(piece)
	end
end
carry.Off = Unhang
local function Moving(box)
	if (box ~= handle and box ~= bars) or not ns.Layout.Plated() then return end
	if carry.by then Unhang(carry.by) end   -- (a carry never let go: Edit Mode shut in your hand)
	carry.l, carry.b = HUD.Act.Rect(box)
	if not carry.l then return end
	carry.by = box
	-- The tracked bars' stand-in carries them alone; the cockpit's, everything but bars with a home of their own.
	local alone = box == bars
	for _, piece in ipairs(pieces) do
		local theirs = piece.key == "bars" and barsHome ~= nil
		-- (On the bars' block in a bare plan, the stance bar and the totems stay there.)
		local onBlock = lipped and (piece.key == "stances" or piece.key == "totems")
		if piece.box.given and theirs == alone and not onBlock then HangOn(piece.box, box) end
	end
	if not alone then
		for _, id in pairs(OWN) do HangOn(HUD.Find(id), box) end
		ns.Arrange.Hang(box, carry.l, carry.b)
	end
	ns.Cockpit.Hang(box, carry.l, carry.b, alone and "flap" or barsHome and "plate" or nil)
end

-- The tracked bars' stand-in dropped: their home is where it lies (the wheel doesn't size them).
local function MovedBars()
	Unhang(bars)
	local saved = HUD.Spot(bars)
	if saved and ns.Layout.Plated() then
		local scale = saved.scale or 1
		TakeBars(saved.x * scale, saved.y * scale)
	end
	HUD.Forget(bars, true)
	bars:SetScale(1)
	M.Sync()
end

-- Dropped (already snapped) or scaled with the wheel.
local function Moved(box)
	if box == bars then return MovedBars() end
	if box ~= handle then return end
	Unhang(handle)
	local saved = HUD.Spot(handle)
	local sized = false
	if saved and ns.Layout.Plated() then
		local scale = saved.scale or 1
		sized = math.abs(scale - 1) > 0.001
		Take(saved.x * scale, saved.y * scale, scale)
	end
	-- The stand-in keeps no position of its own: its home is the cockpit.
	HUD.Forget(handle, true)
	if sized then
		T:Apply()   -- the size is a setting: every drawing of the vessel follows
	else
		M.Sync()
	end
	ns.Arrange.Soon("cockpit placed")
end

function M.Reset()
	T.db.cockpitX, T.db.cockpit = T.defaults.cockpitX, T.defaults.cockpit
	ns.char.barsAt = nil
	M.Sync()
	ns.Arrange.Soon("cockpit placed")
end

-- Let a piece go loose (its own box from then on) or seat it again.
function M.SetLoose(piece, loose)
	if ns.Pieces then return ns.Pieces.SetLoose(piece.key, loose) end
	ns.char.loose[piece.key] = loose or nil
	if loose then
		piece.box.given, piece.box.placed = nil, nil
		HUD.SetHome(piece.box, nil)
	end
	M.Touch()
end

-- The stand-in's menu: take the vessel apart, then each piece of it, ticked while it is seated. The ticks stand under
-- their own heading, and only after a row (a heading straight under the menu's title would join it).
local function Menu(root)
	if ns.Pieces then
		root:CreateButton(ns.Pieces.Apart() and "Put together" or "Take apart", function() ns.Pieces.Toggle() end)
	end
	local headed = false
	for _, piece in ipairs(pieces) do
		local frame = _G[piece.name]
		-- Tracked bars with a home of their own are no piece of the cooldown manager's.
		if frame and ns.Layout.WasSeated(piece.key) and not (piece.key == "bars" and barsHome) and not Unused(piece.key) then
			if not headed and ns.Pieces then root:CreateSection("In the cooldown manager") end
			headed = true
			root:CreateCheckbox(piece.title,
				function() return not ns.char.loose[piece.key] end,
				function() M.SetLoose(piece, not ns.char.loose[piece.key]) end)
		end
	end
end

-- The console's picker
--
-- A console or a size clicked goes on the screen at once (Layout.Wear), with no reload, your bars as they are. In
-- Edit Mode it waits like any move: Save keeps it, Revert and Undo put back what stood (Shy.HUD.Undo.Keeper).

-- What the console wears now, as Edit Mode keeps it. One table, filled again at each asking.
local function Worn()
	local L, now = ns.Layout, pick.now
	now.on, now.style, now.size, now.laid = L.IsActive() and true or false, L.Style(), L.Size(), pick.laid
	return now
end

local function Alike(a, b)
	return a.on == b.on and a.style == b.style and a.size == b.size and (a.laid or 0) == (b.laid or 0)
end

local function Paint()
	if M.tab and M.tab:IsVisible() then M.tab:Refresh() end
end

-- Told to Edit Mode: a step to take back, and Save's light.
local function Noted(what)
	local undo, editor = HUD.Undo, HUD.Editor
	if undo and undo.Note then undo.Note(nil, what) end
	if editor and editor.Light then editor.Light() end
end

-- What is on the screen is the answer: nothing comes back from here on. `tries`: a pick still going on is waited for.
local function Keep(tries)
	local L = ns.Layout
	if tries and L.Wearing() and tries < TAB.TRIES then
		C_Timer.After(TAB.WAIT, function() Keep(tries + 1) end)
		return
	end
	if not pick.held then return end
	pick.held, pick.aim = nil, nil
	if L.Previewing() then L.Keep(true) end
	ns.Preview.Refresh()
	Paint()
end

-- Wears `want` ({ on, style, size, laid }) now. What stood before the first is held (Layout's Hold), so Revert has
-- it back exactly. done: once it is laid out.
local function Wear(want, opts, done)
	local L = ns.Layout
	local stood = not L.Previewing() and Shy.CopyTable(Worn()) or nil
	pick.aim = want
	local ok, why = L.Wear(want.size, want.style, opts, function()
		if pick.aim == want then pick.aim = nil end
		pick.laid = want.laid
		T:Apply()
		ns.Preview.Refresh()
		Paint()
		if done then done() end
	end)
	if not ok then
		if pick.aim == want then pick.aim = nil end
		return ok, why
	end
	if stood then pick.held = stood end
	return true
end

-- A console or a size clicked.   M.Pick(field, value)   field: "style" or "size"
function M.Pick(field, value)
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	local now = pick.aim or Worn()
	local want = { on = true, style = now.style, size = now.size, laid = pick.laid }
	want[field] = value
	-- (The one on the screen: nothing to do.)
	if now.on and want.style == now.style and want.size == now.size then return Paint() end
	local name = field == "style" and ns.Preview.STYLES[value] or ns.Preview.NAMES[value]
	local ok, why = Wear(want, { picked = field == "style" }, function()
		if HUD.IsUnlocked() then Noted("picked " .. tostring(name)) else Keep() end
	end)
	if not ok then L.Report(ok, why) end
	Paint()
	return ok
end

-- Every piece back in its place and at its size, in one press: the console laid out again as it is.
function M.PutBack()
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	if not L.IsActive() then return false end
	local now = pick.aim or Worn()
	local ok, why = Wear({ on = true, style = now.style, size = now.size, laid = pick.laid + 1 }, {}, function()
		if HUD.IsUnlocked() then Noted("put our layout back") else Keep() end
	end)
	if not ok then L.Report(ok, why) end
	Paint()
	return ok
end

-- A step of Edit Mode's put back (Revert, Undo, Redo): the console as it was then. Your pieces are Edit Mode's to
-- put back, and it has by now: nothing here takes them in. In a fight, once it is over.
local function Put(kept)
	local L = ns.Layout
	if type(kept) ~= "table" then return end
	if InCombatLockdown() then
		pick.owed = kept
		return
	end
	pick.owed = nil
	local now = Worn()
	if pick.held and L.Previewing() and Alike(kept, pick.held) then
		-- What stood before the first pick: exactly, the game's own pieces and your bars too.
		pick.held, pick.aim = nil, nil
		pick.laid = kept.laid or 0
		L.Unpreview(false)
		ns.Preview.Refresh()
	elseif kept.on and Console.STYLES[kept.style] and Console.SIZES[kept.size] and not (Alike(kept, now) and not pick.aim) then
		Wear({ on = true, style = kept.style, size = kept.size, laid = kept.laid or 0 }, { fit = true, picked = kept.style ~= now.style })
	end
	Paint()
end

if HUD.Undo and HUD.Undo.Keeper then
	HUD.Undo.Keeper({ id = TAB.KEEPER, title = "our layout", take = function() return pick.aim or Worn() end, put = Put })
end

-- Saved, or nothing of it waits any longer: what is on the screen is kept.
Shy:On("SHY_HUD_PENDING", function(pending)
	if pending or ns.Layout.Wearing() then return end
	Keep()
end)

do
	local fights = CreateFrame("Frame")
	fights:RegisterEvent("PLAYER_REGEN_DISABLED")
	fights:RegisterEvent("PLAYER_REGEN_ENABLED")
	fights:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			pick.aim = nil   -- (a pick still being worn is dropped: Layout.Wear waits for no fight)
		elseif pick.owed then
			Put(pick.owed)
		end
		Paint()
	end)
end

-- The picker as one frame, for a tab of Edit Mode's Layout window: the sizes in one control, the search, every
-- console as a card (Preview.lua's gallery), and Put it back at its foot. It lays itself out in the room it is
-- given, and again when that changes (a new width once it is let go).
--   M.ConsoleTab(parent) -> f     f:Lay(width, height)   f:Needs(width) -> the height it asks for   f:Refresh()
--   f:Least() -> the narrowest it lays out
--   f.sizes, f.back, f.gallery (the cards laid out now), f.search
function M.ConsoleTab(parent)
	local P, L = ns.Preview, ns.Layout
	local f = CreateFrame("Frame", nil, parent)
	local name = UI.Text(f, "Size", TAB.NAME, true, UI.colors.head)
	name:SetPoint("LEFT", f, "TOPLEFT", 0, -TAB.ROW / 2)
	local names = {}
	for i, key in ipairs(Console.SIZE_ORDER) do names[i] = P.NAMES[key] end
	local sizes = UI.Segmented(f, names, function()
		local now = pick.aim or Worn()
		for i, key in ipairs(Console.SIZE_ORDER) do
			if now.on and key == now.size then return i end
		end
		return false
	end, function(i) M.Pick("size", Console.SIZE_ORDER[i]) end, { width = UI.SegmentedNeeds(names), height = TAB.ROW })
	sizes:SetPoint("LEFT", name, "RIGHT", TAB.GAP, 0)
	local back = UI.Button(f, "Put it back", TAB.BACK, function() M.PutBack() end)
	back:SetHeight(TAB.ROW)
	back:SetPoint("BOTTOMRIGHT")
	UI.Help(back, "Put it back", "Every piece goes back to its place and size in this layout.")
	f.name, f.sizes, f.back = name, sizes, back

	local made, gallery, wide, tall = {}, nil, 0, 0
	-- The narrowest it lays out: the sizes after their name are never cut.
	function f:Least()
		return max(TAB.LEAST, math.ceil(name:GetStringWidth() + TAB.GAP + sizes:GetWidth()))
	end
	-- The head: one row with the search beside the sizes, or two with it under them. Its height, the search's width.
	local function Head(width)
		local beside = width - (name:GetStringWidth() + TAB.GAP + sizes:GetWidth()) - TAB.GAP
		if beside >= TAB.SEARCH then return TAB.ROW, min(TAB.SEARCH_MOST, beside), true end
		return 2 * TAB.ROW + TAB.GAP, width, false
	end
	-- The cards for a width: made once for it, the one before kept in case it comes back.
	local function Cards(width)
		local key = math.floor(width + 0.5)
		local g = made[key]
		if g then return g end
		for was, old in pairs(made) do
			if old ~= gallery then
				old.search:SetParent(old)
				old:SetParent(nil)
				made[was] = nil
			end
		end
		local across = max(1, math.floor((width - TAB.BAR + TAB.GAP) / (TAB.CARD + TAB.GAP)))
		g = P.Gallery(f, width, 1, { head = false, legend = false, perRow = across, search = "Search",
			none = "No layout has all of that.", pick = function(id) M.Pick("style", id) end })
		g:Hide()
		g.search:Hide()
		made[key] = g
		return g
	end

	function f:Refresh()
		local now = pick.aim or Worn()
		sizes:Refresh()
		-- (Nothing to put back while the console isn't in use.)
		back:SetShown(L.IsActive())
		if not gallery then return end
		-- The one on the screen is lit and badged. A pick leaves your bars as they are.
		local lit = now.on and now.style or nil
		gallery:Set(lit, lit, L.Custom())
		gallery:Draw(now.size, false, P.From())
		gallery:SetAlpha(InCombatLockdown() and TAB.DIM or 1)
	end

	function f:Lay(width, height)
		width, height = max(self:Least(), width or self:GetWidth()), height or self:GetHeight()
		self.due = nil
		local g = Cards(width)
		if g ~= gallery then
			local typed = gallery and gallery.search:GetText() or ""
			if gallery then
				gallery.search:Hide()
				gallery:Hide()
			end
			gallery = g
			self.gallery, self.search = g, g.search
			g.search:SetParent(self)
			g.search:Show()
			g:Show()
			if typed ~= "" then g:Type(typed) end
		end
		local head, room, beside = Head(width)
		local search = g.search
		search:ClearAllPoints()
		search:SetWidth(room)
		if beside then
			search:SetPoint("RIGHT", self, "TOPLEFT", width, -TAB.ROW / 2)
		else
			search:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(TAB.ROW + TAB.GAP))
		end
		g:ClearAllPoints()
		g:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(head + TAB.GAP))
		g:Fit(max(1, height - head - 2 * TAB.GAP - TAB.ROW))
		wide, tall = width, height
		self:Refresh()
	end

	function f:Needs(width)
		width = max(self:Least(), width or wide)
		return Head(width) + TAB.GAP + Cards(width):Needs(TAB.ROWS) + TAB.GAP + TAB.ROW
	end

	local Settle = Shy.Clocked("ShyDock: the console's picker laid out", function(self)
		if GetTime() < (self.due or 0) then return end
		self:SetScript("OnUpdate", nil)
		self:Lay()
	end)
	f:SetScript("OnSizeChanged", function(self, w, h)
		if not w or not h or w < 2 or h < 2 then return end
		if not gallery then return self:Lay(w, h) end
		if math.abs(max(self:Least(), w) - wide) < 0.5 then
			if math.abs(h - tall) >= 0.5 then self:Lay(w, h) end
			return
		end
		self.due = GetTime() + SETTLE
		self:SetScript("OnUpdate", Settle)
	end)
	f:SetScript("OnShow", function(self)
		if self.due then self:Lay() else self:Refresh() end
	end)
	M.tab = f
	return f
end

local function Enter()
	M.Touch()   -- the cast bar's row stands open in Edit Mode (Layout.Casting)
	if ns.Layout.Plated() then
		local _, now = ns.Layout.Plan()
		Home(ns.Layout.Cockpit(now))
	else
		handle:Hide()
		barsHome = nil
		HUD.Update(bars)
	end
end

local function Leave()
	M.Touch()
	-- (A pick that still waited stays as it stands, like a move.)
	Keep(0)
end

function M.Start()
	local box = ns.Layout.BOX
	handle = HUD.Create({
		id = ID, title = "Cooldown manager", group = "screen",
		width = box.w, height = box.h,
		point = { "BOTTOMLEFT", "BOTTOM", -box.w / 2, 300 },   -- placeholder until Home
		shown = function() return false end,                    -- visible in layout mode only
		-- Taken apart, the pieces stand for themselves.
		away = function() return ns.Pieces ~= nil and ns.Pieces.Apart() end,
	})
	M.handle = handle
	handle.menu = Menu
	-- (A place left by a logout mid-drag let go of.)
	HUD.Forget(handle, true)
	-- The tracked bars' own stand-in, over their home in a layout by role; dragged, their home moves.
	bars = HUD.Create({
		id = BARS_ID, title = "Tracked bars", group = "trackers",
		width = 240, height = 40,
		point = { "BOTTOMLEFT", "BOTTOM", -120, 300 },   -- placeholder until Home
		shown = function() return false end,              -- visible in layout mode only
		away = function() return barsHome == nil or (ns.Pieces ~= nil and ns.Pieces.Apart()) end,
	})
	M.bars = bars
	HUD.Forget(bars, true)
	bars.ownSize = true
	-- (Their place as dragged is let go, as the core's reset is: marked and asked twice. Greyed while they stand
	-- where they belong.)
	bars.menu = function(root)
		local back = root:CreateButton("Back to its place", function()
			ns.char.barsAt = nil
			M.Sync()
		end)
		back:SetDanger()
		back:SetConfirm("Put it back?")
		if not ns.char.barsAt then
			back:SetEnabled(false)
			back:SetTooltip("It's in its place.")
		end
	end
	handle.ownSize = true   -- the wheel sizes the vessel (Take); its panel has the Size control
	handle.panel = function(panel, Put, group, width)
		if ns.Pieces then ns.Pieces.Panel(panel, Put, group, width) end
	end
	Shy:On("SHY_HUD_LAYOUT", function(on)
		if on then Enter() else Leave() end
	end)
	-- Only react to SHY_HUD_SAMPLES when the cockpit's own sampled pieces or global sample mode changed.
	-- Coalesce via M.Touch so multiple sample toggles in one frame plan and seat once on the next frame.
	local samplesWas = {}
	local function SampleChanged(mode)
		local bar = _G.PlayerCastingBarFrame
		local castBox = bar and HUD.Adopted(bar)
		local castOn = castBox ~= nil and HUD.Sampling ~= nil and HUD.Sampling(castBox) == true
		local swingBox = HUD.Find("shydock-swing")
		local swingOn = swingBox ~= nil and HUD.Sampling ~= nil and HUD.Sampling(swingBox) == true
		local strip = HUD.Find("shytip-strip")
		local stripOn = strip ~= nil and strip.docked == true and strip:IsShown() == true
		local m = mode == true
		if samplesWas.set and samplesWas.mode == m and samplesWas.cast == castOn
			and samplesWas.swing == swingOn and samplesWas.strip == stripOn then
			return false
		end
		samplesWas.set, samplesWas.mode, samplesWas.cast, samplesWas.swing, samplesWas.strip = true, m, castOn, swingOn, stripOn
		return true
	end
	SampleChanged(HUD.Samples and HUD.Samples() == true)
	Shy:On("SHY_HUD_SAMPLES", function(mode)
		if not SampleChanged(mode) then return end
		M.Touch()
	end)
	Shy:On("SHY_HUD_MOVING", Moving)
	Shy:On("SHY_HUD_MOVED", function(box)
		-- (Over the game's own layout the tracked bars stand beside your frame: moved, they follow it.)
		if box and (box.id == "shyframes-player" or box.id == "game.PlayerFrame") and ns.char.plate then M.Touch() end
		return Moved(box)
	end)
	Shy:On("SHY_PAD_HOMES", M.Touch)

	local driver = CreateFrame("Frame")
	for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
	Shy.Entered(driver)
	driver:SetScript("OnEvent", M.Touch)
	EventRegistry:RegisterCallback("EditMode.Exit", M.Touch, M)
	M.Sync()
	if Shy.Layouts and Shy.Layouts.Tab then Shy.Layouts.Tab("console", "Our layouts", M.ConsoleTab) end
end
