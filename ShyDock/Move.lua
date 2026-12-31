-- Edit Mode for our layout: dragging the cooldown manager, and picking the layout and its size.
--
-- Our cooldown manager (the "cockpit") is a panel, its plate, with the game's frames placed on it: cooldown rows, health
-- and power, stance bar, cast bar. Each frame is a HUD box with no mover, placed by Layout.Seat. One invisible box, the
-- handle, covers the room the whole group can fill (Layout.FullRoom) and is what you drag. Its place is saved in
-- T.db.cockpit (height, percent of the screen) and T.db.cockpitX, not in Edit Mode.
--
-- Tracked bars off the plate have a second handle, and ns.char.barsAt once you drag it.
--
-- A piece you take out (Pieces.lua) or move in Edit Mode is loose: ns.char.loose[key] is set. It's an ordinary HUD box
-- until you put it back, reset it in Edit Mode or set up again.
--
-- The game's frames are adopted with `plain`, so moving them never runs Edit Mode code. The stance bar is protected and
-- waits for combat to end.

local ADDON, ns = ...
local T = ns.T
local UI, HUD, Console = Shy.UI, Shy.HUD, ns.Console
local max, min = math.max, math.min

local M = {}
ns.Move = M

local ID = "shydock-cockpit"
local MARGIN = 40          -- least gap between the plate's top and the screen's
-- The layout picker, a tab in Edit Mode's Layout window (M.ConsoleTab).
--   ROW: height of the top and bottom rows. NAME: font size of "Size". BACK: width of the bottom button.
--   CARD: least card width. BAR: room for the scroll bar. ROWS: rows of cards it asks room for.
--   LEAST: the picker's least width. DIM: the cards' opacity in combat.
--   SEARCH, SEARCH_MOST: least and most search box width beside the sizes. With less room it goes under them.
--   WAIT, TRIES: seconds between checks, and how many, while a layout is still being put on.
--   KEEPER: its id in Edit Mode's undo list.
local TAB = { ROW = 26, GAP = 8, NAME = 11, BACK = 104, CARD = 150, BAR = 14, SEARCH = 150, SEARCH_MOST = 240, LEAST = 240,
	ROWS = 2, WAIT = 0.1, TRIES = 20, DIM = 0.4, KEEPER = "shydock-console" }
local SETTLE = 0.3
local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "ADDON_LOADED" }
-- The only piece that isn't in Layout.ROWS.
local TOTEMS = { key = "totems", frame = "MultiCastActionBarFrame", group = "special" }

-- How far under the cooldown manager Waiting looks for pieces left there.
local KEPT_REACH = 60

local handle
-- The tracked bars' handle, and their rect while they're off the plate (nil while they're on it).
local BARS_ID = "shydock-bars"
local bars, barsHome
local pieces, adopted = {}, {}
M.pieces = pieces
-- Pieces you can always drag, even while they're in the cooldown manager.
local FREE = { cast = true }
M.FREE = FREE
-- Where the plate is inside the handle (dx, dy), the handle's size (w, h) and the plate's (bw, bh).
local hold = { dx = 0, dy = 0, w = 0, h = 0, bw = 300, bh = 79 }
-- The example cooldowns in Edit Mode (DrawExample).
--   on: whether HUD wants the example. frame: holds the icons, a child of the handle.
--   c, now, left, bottom: what it was last drawn from (nil: not drawn yet). drawnOn: `on` at that time.
--   icons: the icons made so far. ROWS: the rows that get one, with their name in V.Pictures.
local example = { on = false, icons = {}, ROWS = { { key = "essential", pictures = "gems" },
	{ key = "utility", pictures = "utility" }, { key = "buffs", pictures = "buffs" } } }
-- The boxes on the plate that ShyDock creates: key -> HUD box id.
local OWN = { swing = "shydock-swing" }
-- The handle while every piece is out: its width and height. It's just above the cooldown manager's place then.
local EMPTY = { w = 170, h = 26 }
-- The picker's state.
--   aim: the pick being put on. held: what was on before the first unsaved pick. owed: an undo to run after combat.
--   laid: counts "Put it back", so undo sees it as a change even though the layout and size are the same.
local pick = { laid = 0, now = {} }
local pending
-- by: the handle being dragged. l, b: where the drag started. The list part: the boxes attached to it.
local carry = {}
-- Whether the last plan was `bare`: the stance bar is by the action bars, not on the plate.
local lipped = false

-- Placing the pieces

-- An on/off switch for Edit Mode, for a setting of ours.
local function Switch(setting)
	return {
		get = function() return T.db[setting] and true or false end,
		set = function(on) Shy.Settings.Change("Dock", setting, on and true or false) end,
	}
end

-- Runs on every Sync, because the cooldown rows load on demand.
local function Adopt(key, name, group)
	local frame = name and _G[name]
	if not frame or adopted[name] then return end
	adopted[name] = true
	local piece = { key = key, name = name }
	piece.title = HUD.Frames and HUD.Frames.Title(frame) or name
	piece.box = HUD.Adopt(frame, {
		id = "shydock-" .. name, title = piece.title, editMode = true, plain = true, scale = true, group = group,
		-- Gives it a mover even while the game hides the frame, like the cast bar when you aren't casting.
		ghost = true,
		-- You moved it in Edit Mode. SetHome here would move it during the drag.
		taken = function(box)
			ns.char.loose[key] = true
			box.given, box.placed = nil, nil
		end,
		-- Reset in Edit Mode puts it back in the cooldown manager.
		reset = function()
			ns.char.loose[key] = nil
			M.Touch()
		end,
	})
	-- No mover until Seat gives it one.
	HUD.SetStill(piece.box, true)
	local setting = key == "display" and "display" or ns.Layout.ROW_ON[key]
	piece.box.switch = setting and Switch(setting) or nil
	local writes = ns.Layout.WRITES[key]
	local viewer = Enum.EditModeCooldownViewerSetting
	local limit = key == "buffs" and viewer and viewer.IconLimit or nil
	piece.box.hidesRow = writes and function(row)
		return writes[row] == true or (limit ~= nil and row == limit and not ns.char.loose[key])
	end or nil
	pieces[#pieces + 1] = piece
	if ns.Pieces then
		ns.Pieces.Watch(piece)
		ns.Pieces.Undoes(key, piece.box.id, piece.title)
	end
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

-- Whether this character has nothing in that bar. It never gets a mover then.
local function Unused(key)
	if key == "stances" then return GetNumShapeshiftForms() == 0 end
	if key == "totems" then return not HasMultiCastActionBar() end
	return false
end

M.Unused = Unused

-- The place for a piece you took out from a menu and haven't moved yet: centred under the cooldown manager and the pieces
-- left there ("kept" in Pieces.lua), or under the last piece waiting there. `below` is the bottom of that piece, or nil
-- for the first. Returns the anchor and the new `below`.
local function Waiting(box, key, c, below)
	if not below then
		local _, bottom = Union(c)
		below = bottom
		-- After P.SeparateAll the cast bar is the lowest piece without health and power, the bottom row with them.
		for _, piece in ipairs(pieces) do
			local how = ns.char.loose[piece.key]
			-- A parked piece isn't placed. Measuring one here would move it further down on each pass.
			if (how == "kept" or (how and piece.key == "cast")) and ns.Placed(piece.box) then
				local l, b, w = HUD.Act.Rect(piece.box)
				-- Only over the same ground.
				local middle = UIParent:GetWidth() / 2 + c.x
				if l and b < below and b > below - KEPT_REACH and l < middle + EMPTY.w and l + w > middle - EMPTY.w then below = b end
			end
		end
	end
	local h = box:GetHeight() * (c.scales[key] or c.scale or 1)
	local foot = below - ns.Layout.UNITS.CLEAR - h
	return { "BOTTOM", "BOTTOM", c.x, foot }, foot
end

-- Places every piece from the plan `c`, or gives them back to the game's anchors with nil. Pieces on the plate are still:
-- Edit Mode shows their movers only while the cooldown manager is picked (HUD.SetPart). Returns true if any piece's place
-- or scale changed.
local function Seat(c)
	local moved = false
	local below   -- see Waiting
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
		HUD.SetStill(piece.box, pt ~= nil and not FREE[piece.key])
		-- c.scales has a scale per piece that keeps its size on whole pixels.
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
				HUD.SetStill(box, true)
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

-- Rows whose rect in c.rects has another key.
local RECT = { essential = "gems", cast = "cast" }

-- Grows l, b, r, t to cover another rect. Returns them unchanged if there's none.
local function Spread(l, b, r, t, x1, y1, x2, y2)
	if not x1 then return l, b, r, t end
	return min(l, x1), min(b, y1), max(r, x2), max(t, y2)
end
local function Add(l, b, r, t, rect)
	if not rect then return l, b, r, t end
	return Spread(l, b, r, t, rect[1], rect[2], rect[3], rect[4])
end

-- Returns the rect around the plate and every piece showing on it: x from the screen's middle, y from its bottom.
function Union(c)
	local box = c.rects.box
	local l, b, r, t = box[1], box[2], box[3], box[4]
	for _, def in ipairs(ns.Layout.ROWS) do
		local key = def.key
		-- Skips pieces that aren't on the plate: tracked bars placed apart, and the stance bar where a plan has it elsewhere.
		if not ns.char.loose[key] and not (key == "bars" and c.barsApart) and not (key == "stances" and c.stancesOff) then
			-- The cast bar and the health and power bars count even while hidden, the rest only while they show.
			local held = (key == "cast" or key == "display") and T:CockpitHolds(key) or ns.Layout.RowRect(def) ~= nil
			if held then l, b, r, t = Add(l, b, r, t, c.rects[RECT[key] or key]) end
		end
	end
	l, b, r, t = Add(l, b, r, t, c.rects.blades)
	-- The plate grows down to c.low during a cast or a swing.
	if (T:CockpitHolds("cast") or c.rects.swing) and c.low then l, b, r, t = Spread(l, b, r, t, box[1], c.low, box[3], box[4]) end
	-- The panel for tracked bars on the plate's side, while a bar shows.
	if c.rects.barsWing and not c.barsApart then
		for _, def in ipairs(ns.Layout.ROWS) do
			if def.key == "bars" and ns.Layout.RowRect(def) ~= nil then l, b, r, t = Add(l, b, r, t, c.rects.barsWing) end
		end
	end
	-- ShyTip's strip of markers and pings while it's attached to the plate.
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

-- The tracked bars' rect while they're off the plate, else nil.
local function BarsHome(c)
	return c and c.barsApart and not ns.char.loose.bars and c.rects.barsWing or nil
end

-- Shows icon `i` of the example at x, y (its bottom left, from the handle's), and creates it the first time.
function example.Put(i, texture, x, y, size)
	local tile = example.icons[i]
	if not tile then
		tile = CreateFrame("Frame", nil, example.frame)
		tile.icon = tile:CreateTexture(nil, "ARTWORK")
		tile.icon:SetAllPoints()
		example.icons[i] = tile
	end
	tile:SetSize(size, size)
	tile:ClearAllPoints()
	tile:SetPoint("BOTTOMLEFT", handle, "BOTTOMLEFT", x, y)
	tile.icon:SetTexture(texture)
	if tile.slot then
		tile.slot:Set({ to = tile.icon, size = size, hover = false })
	else
		tile.slot = Shy.Slot.New(tile, { to = tile.icon, size = size, hover = false })
		tile.slot:Icon(tile.icon)
	end
	tile:Show()
end

-- Draws the cooldowns and tracked buffs you have where they'll be, for joined rows that are switched on but hidden now
-- (hidden out of combat, or no buff up). left, bottom: the handle's corner, in the plan's coordinates.
local function DrawExample(c, now, left, bottom)
	if example.c == c and example.now == now and example.left == left and example.bottom == bottom
		and example.drawnOn == example.on then return end
	example.c, example.now, example.left, example.bottom, example.drawnOn = c, now, left, bottom, example.on
	local frame, used = example.frame, 0
	local on = example.on and not c.bare and not (ns.Pieces and ns.Pieces.AllOut())
	if on and not frame then
		frame = CreateFrame("Frame", nil, handle)
		frame:SetAllPoints()
		example.frame = frame
	end
	if not frame then return end
	frame:SetShown(on)
	if not on then return end
	local m, present, across = c.m, c.present, ns.Layout.VIEWER.across
	for _, row in ipairs(example.ROWS) do
		local key = row.key
		local n = key == "buffs" and now.tracked or now.count[key] or 0
		if present[row.pictures] and not ns.char.loose[key] and not now.shown[key] and n > 0 then
			local pictures = ns.Vessel.Pictures(row.pictures, n)
			for i = 1, min(n, #pictures) do
				local x, y, size
				if key == "essential" then
					x, y, size = c.gemsLeft + (i - 1) * (m.gem + m.gemGap), c.gems, m.gem
				elseif key == "utility" then
					local line = math.floor((i - 1) / across)
					x, size = c.utilityLeft + (i - 1) % across * (m.tile + m.tileGap), m.tile
					y = c.rects.utility[4] - size - line * (m.tile + m.tileGap)
				else
					x, y, size = c.buffsRight - i * (m.buff + m.buffGap) + m.buffGap, c.buffs, m.buff
				end
				used = used + 1
				example.Put(used, pictures[i], x - left, y - bottom, size)
			end
		end
	end
	for i = used + 1, #example.icons do example.icons[i]:Hide() end
end

-- Moves both handles over what they drag. Only runs in Edit Mode. now: what the plan `c` was made from.
local function Home(c, now)
	local box = c.rects.box
	local l, b, r, t = Union(c)
	do
		-- Kept on the screen, because the handle is clamped to it and would no longer be where the pieces are.
		local x1, y1, x2, y2 = ns.Layout.FullRoom(now, c)
		local half = UIParent:GetWidth() / 2
		l, b, r, t = Spread(l, b, r, t, max(-half, x1), max(0, y1), min(half, x2), min(UIParent:GetHeight(), y2))
	end
	if ns.Pieces and ns.Pieces.AllOut() then
		local x = c.lipX or c.x
		l, b, r, t = x - EMPTY.w / 2, c.above, x + EMPTY.w / 2, c.above + EMPTY.h
	end
	hold.dx, hold.dy, hold.w, hold.h = box[1] - l, box[2] - b, r - l, t - b
	hold.bw, hold.bh = box[3] - box[1], box[4] - box[2]
	-- T.db.cockpit is the height of c.top, which is above the plate's top edge.
	hold.dt = c.top - box[4]
	if math.abs(handle:GetWidth() - hold.w) > 0.01 or math.abs(handle:GetHeight() - hold.h) > 0.01 then
		handle:SetSize(hold.w, hold.h)
	end
	if not SamePoint(handle.defaultPoint, "BOTTOMLEFT", "BOTTOM", l, b) then
		HUD.SetHome(handle, { "BOTTOMLEFT", "BOTTOM", l, b })
	end
	DrawExample(c, now, l, b)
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

-- Turns on Edit Mode's Cast Bar and Cooldown Viewer checkboxes while our cooldown manager is in use. Without them those
-- frames don't show in Edit Mode. T.db.editShownWas holds your own settings, given back afterwards.
local SHOWN = { Enum.EditModeAccountSetting.ShowCastBar, Enum.EditModeAccountSetting.ShowCooldownViewer }
local showing   -- the last value set, or nil before the first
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
	if not handle then return end   -- M.Start calls it again
	-- Never during a drag. If the drag ended without a drop, detach the pieces first.
	if carry.by then
		if HUD.InHand() then return end
		carry.Off(carry.by)
	end
	AdoptAll()
	EditShown(ns.Layout.Plated())
	if not ns.Layout.Plated() then
		Seat(nil)
		if ns.Pieces then ns.Pieces.Assign(nil) end
		barsHome = nil
		HUD.Update(bars)
		return
	end
	local _, now = ns.Layout.Plan()
	local c = ns.Layout.Cockpit(now)
	if ns.Pieces and ns.Pieces.Tidy then ns.Pieces.Tidy(c) end
	local moved = Seat(c)
	if ns.Pieces then ns.Pieces.Assign(c) end
	if HUD.IsUnlocked() and not HUD.IsDragging(handle) and not HUD.IsDragging(bars) then Home(c, now) end
	-- If nothing moved, this plan is still right and the plate is drawn from it. Measure makes a new one.
	if moved or not ns.Cockpit.MeasureFrom then ns.Cockpit.Measure() else ns.Cockpit.MeasureFrom(now, c) end
end

-- Runs Sync next frame, and again after SETTLE seconds, once the rows have their final width. Returns true if a Sync is
-- due next frame, or false if only the later one is.
local due = false
local function First()
	due = false
	M.Sync()
end
local function Settled()
	pending = nil
	M.Sync()
end
-- Runs Sync now instead of next frame, and again after SETTLE seconds.
function M.Now()
	M.Sync()
	if pending then return end
	pending = true
	C_Timer.After(SETTLE, Settled)
end
function M.Touch()
	if pending then return due end
	pending, due = true, true
	C_Timer.After(0, First)
	C_Timer.After(SETTLE, Settled)
	return true
end

-- Dragging the handles

-- Saves the plate's place from the handle's left and bottom (UIParent units), kept on the screen. If the handle was
-- scaled, saves the new size and leaves the place alone.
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

-- Saves the tracked bars' place: left from the screen's middle, then top and bottom. Layout.lua uses whichever of the
-- two the bars grow from.
local function TakeBars(left, bottom)
	ns.char.barsAt = { left - UIParent:GetWidth() / 2, bottom + bars:GetHeight(), bottom }
end

-- During a drag every piece is anchored to the handle, so the game moves them together and nothing runs per frame. The
-- drop saves the place and Sync restores each piece's anchor.
local function HangOn(box, to)
	if not (box and box:IsShown()) or ns.Placed(box) then return end
	local l, b = HUD.Act.Rect(box)
	if not l then return end
	local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	HUD.Attach(box, to, "BOTTOMLEFT", "BOTTOMLEFT", (l - carry.l) / s, (b - carry.b) / s)
	carry[#carry + 1] = box
end
-- Puts the pieces back on their anchors from before the drag. The plate stays where you dropped it and glides from
-- there.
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
	if carry.by then Unhang(carry.by) end   -- Edit Mode closed during the last drag
	carry.l, carry.b = HUD.Act.Rect(box)
	if not carry.l then return end
	carry.by = box
	-- The tracked bars' handle moves only them.
	local alone = box == bars
	for _, piece in ipairs(pieces) do
		local theirs = piece.key == "bars" and barsHome ~= nil
		-- In a bare plan these are by the action bars and stay there.
		local onBlock = lipped and (piece.key == "stances" or piece.key == "totems")
		if piece.box.given and theirs == alone and not onBlock then HangOn(piece.box, box) end
	end
	if not alone then
		for _, id in pairs(OWN) do HangOn(HUD.Find(id), box) end
		ns.Arrange.Hang(box, carry.l, carry.b)
	end
	ns.Cockpit.Hang(box, carry.l, carry.b, alone and "flap" or barsHome and "plate" or nil)
end

-- The tracked bars' handle was dropped. It can't be scaled.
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
	Shy.Settings.Refresh()   -- the Center button turns on and off with the place
end

-- Runs when a HUD box was dropped or scaled. A drop has already snapped.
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
	-- The handle never keeps a saved place. Home puts it over the plate.
	HUD.Forget(handle, true)
	if sized then
		T:Apply()
	else
		M.Sync()
	end
	ns.Arrange.Soon("cockpit placed")
	Shy.Settings.Refresh()
end

function M.Reset()
	T.db.cockpitX, T.db.cockpit = T.defaults.cockpitX, T.defaults.cockpit
	ns.char.barsAt = nil
	M.Sync()
	ns.Arrange.Soon("cockpit placed")
	Shy.Settings.Refresh()
end

-- The handle's right-click menu. The section heading needs a row above it, or it runs into the menu's title.
local function Menu(root)
	if ns.Pieces then
		local out = ns.Pieces.AllOut()
		root:CreateButton(out and "Put together" or "Separate pieces", function()
			ns.Pieces.SetWay(out and "together" or "separate")
			Shy.Settings.Refresh()
		end)
	end
	local headed = false
	for _, piece in ipairs(pieces) do
		local frame = _G[piece.name]
		-- Tracked bars off the plate aren't part of it.
		if frame and ns.Layout.WasSeated(piece.key) and not (piece.key == "bars" and barsHome) and not Unused(piece.key) then
			if not headed and ns.Pieces then root:CreateSection("In the cooldown manager") end
			headed = true
			root:CreateCheckbox(piece.title,
				function() return not ns.char.loose[piece.key] end,
				function() ns.Pieces.SetLoose(piece.key, not ns.char.loose[piece.key]) end)
		end
	end
end

-- The layout picker
--
-- A click puts the layout or size on at once (Layout.Wear), without a reload and without changing your bars. In Edit
-- Mode it's saved, reverted and undone like any move, through Shy.HUD.Undo.Keeper.

-- Returns the layout and size in use, as the undo list keeps them. It reuses one table, so copy it to keep it.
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

-- Adds an undo step to Edit Mode and lights its Save button.
local function Noted(what)
	local undo, editor = HUD.Undo, HUD.Editor
	if undo and undo.Note then undo.Note(nil, what) end
	if editor and editor.Light then editor.Light() end
end

-- Keeps what's on screen, so Revert no longer goes past it. With `tries`, waits for a pick that's still being put on.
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

-- Puts on `want` ({ on, style, size, laid }) and calls `done` when it's finished. The first unsaved one also remembers
-- what was on before, for Revert.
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

-- field: "style" (the layout) or "size".
function M.Pick(field, value)
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	local now = pick.aim or Worn()
	local want = { on = true, style = now.style, size = now.size, laid = pick.laid }
	want[field] = value
	if now.on and want.style == now.style and want.size == now.size then
		-- The layout you're on, picked again: as designed. The way you had it is kept as your own version. L.Changed()
		-- doesn't count chat tabs you docked or took out, so an unchanged layout is set up again too, once for each try.
		if field == "style" and not pick.aim and (L.Changed() or not L.Previewing()) then return M.PutBack() end
		return Paint()
	end
	local name = field == "style" and ns.Preview.STYLES[value] or ns.Preview.NAMES[value]
	local ok, why = Wear(want, { picked = field == "style" }, function()
		if HUD.IsUnlocked() then Noted("picked " .. tostring(name)) else Keep() end
	end)
	if not ok then L.Report(ok, why) end
	Paint()
	return ok
end

-- Puts every piece back in its place and size by putting the same layout on again.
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

-- Puts your own version of a layout on. key: from Layout.Yours.
function M.PickYours(key)
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	local yours = L.Yours()[key]
	if not (yours and yours.style) then return end
	local ok, why = Wear({ on = true, style = yours.style, size = yours.size or L.Size(), laid = pick.laid + 1 },
		{ yours = yours, design = yours.design, grow = yours.grow }, function()
			if HUD.IsUnlocked() then
				Noted("picked your " .. tostring(ns.Preview.STYLES[yours.style]))
			else
				Keep()
			end
		end)
	if not ok then L.Report(ok, why) end
	Paint()
	return ok
end

-- Goes back to the layout you had before the first pick.
function M.PickBack()
	local L = ns.Layout
	if InCombatLockdown() then return L.Report(false, "combat") end
	if not (pick.held and L.Previewing()) then return Paint() end
	pick.laid = pick.held.laid or 0
	pick.held, pick.aim = nil, nil
	L.Unpreview()
	T:Apply()
	ns.Preview.Refresh()
	if HUD.IsUnlocked() then Noted("put your layout back") end
	Paint()
	return true
end

-- Runs on Revert, Undo and Redo, with the layout from that step (see Worn). Edit Mode has already put the pieces back
-- itself. In combat it waits.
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
		-- Back before the first pick. Unpreview also restores the game's frames and your bars.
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

-- `pending` is false once Edit Mode has nothing left to save.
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
			pick.aim = nil   -- Layout.Wear drops a pick when combat starts
			-- InCombatLockdown() is still false in this event, so the stance bar can leave its resting place now. Next
			-- frame is too late.
			ns.Layout.Fight(true)
			local plan = ns.Cockpit.Plan()
			if plan and plan.rest and not plan.bare then M.Sync() end
		else
			ns.Layout.Fight(false)
			if ns.Layout.Plated() then M.Touch() end
			if pick.owed then Put(pick.owed) end
		end
		Paint()
	end)
end

-- Makes the picker for Edit Mode's Layout window: size buttons, a search box, a card per layout and "Put it back".
--   f:Lay(width, height)   lays it out. It also runs when the frame's size changes, after a pause if the width did.
--   f:Needs(width)         returns the height it needs at that width
--   f:Least()              returns the narrowest it can be
--   f:Refresh()            shows the layout and size in use
--   f.sizes, f.back, f.gallery (the cards in use), f.search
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
	-- The first cards: the layout you're on, then your versions of our other layouts. The game's layouts are in the
	-- window's list, left of the tabs.
	local first = { title = P.YOURS.group, P.NowRow(function() return pick.held ~= nil and L.Previewing() end) }
	local versions = P.YoursRows(first, true)
	local function Picked(id)
		if id == P.YOURS.id then return M.PickBack() end
		if versions[id] then return M.PickYours(versions[id].key) end
		return M.Pick("style", id)
	end
	function f:Least()
		return max(TAB.LEAST, math.ceil(name:GetStringWidth() + TAB.GAP + sizes:GetWidth()))
	end
	-- Returns the height of the top part, the search box's width, and whether it fits beside the sizes.
	local function Head(width)
		local beside = width - (name:GetStringWidth() + TAB.GAP + sizes:GetWidth()) - TAB.GAP
		if beside >= TAB.SEARCH then return TAB.ROW, min(TAB.SEARCH_MOST, beside), true end
		return 2 * TAB.ROW + TAB.GAP, width, false
	end
	-- Returns the cards for a width. Keeps the ones on screen and the newest, and drops the rest.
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
		g = P.Gallery(f, width, 1, { head = false, perRow = across, search = "Search",
			none = "No layout has all of that.", keep = { first }, pick = Picked })
		g:Hide()
		g.search:Hide()
		made[key] = g
		return g
	end

	function f:Refresh()
		local now = pick.aim or Worn()
		sizes:Refresh()
		back:SetShown(L.IsActive())
		if not gallery then return end
		local held = L.Previewing() or pick.aim ~= nil
		if not held and not L.Wearing() then
			P.OnNow()
			self.live = P.Blocks.Live(self.live)
		end
		if self.live then gallery:Live(self.live, UIParent:GetWidth(), UIParent:GetHeight()) end
		gallery:Check()
		gallery:Again(P.YOURS.id)
		gallery:Set(held and now.on and now.style or P.YOURS.id, P.YOURS.id)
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

	local Settle = Shy.Clocked("ShyDock: layout picker", function(self)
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
	M.Touch()   -- the plan leaves room for the cast bar while Edit Mode is open
	if ns.Layout.Plated() then
		local _, now = ns.Layout.Plan()
		Home(ns.Layout.Cockpit(now), now)
	else
		handle:Hide()
		barsHome = nil
		HUD.Update(bars)
	end
end

local function Leave()
	M.Touch()
	-- An unsaved pick stays, like an unsaved move.
	Keep(0)
end

function M.Start()
	local box = ns.Layout.BOX
	handle = HUD.Create({
		id = ID, title = "Cooldown manager", group = "screen",
		width = box.w, height = box.h,
		point = { "BOTTOMLEFT", "BOTTOM", -box.w / 2, 300 },   -- placeholder until Home
		shown = function() return false end,                    -- only in Edit Mode
		sample = function(on)
			example.on = on == true
			if example.c then DrawExample(example.c, example.now, example.left, example.bottom) end
		end,
	})
	M.handle = handle
	M.example = example
	handle.menu = Menu
	if ns.Pieces then handle.partSet = ns.Pieces.set end
	-- Logging out during a drag can leave a saved place.
	HUD.Forget(handle, true)
	bars = HUD.Create({
		id = BARS_ID, title = "Tracked bars", group = "trackers",
		width = 240, height = 40,
		point = { "BOTTOMLEFT", "BOTTOM", -120, 300 },   -- placeholder until Home
		shown = function() return false end,              -- only in Edit Mode
		away = function() return barsHome == nil end,
		switch = Switch("trackedBars"),
	})
	M.bars = bars
	if ns.Pieces then ns.Pieces.Undoes(ns.Pieces.BARS_AT, BARS_ID, "Tracked bars") end
	HUD.Forget(bars, true)
	bars.ownSize = true
	bars.menu = function(root)
		local back = root:CreateButton("Back to its place", function()
			ns.char.barsAt = nil
			if ns.Pieces then ns.Pieces.Noted(bars, "put back") end
			M.Sync()
			Shy.Settings.Refresh()
		end)
		back:SetDanger()
		back:SetConfirm("Put it back?")
		if not ns.char.barsAt then
			back:SetEnabled(false)
			back:SetTooltip("It's in its place.")
		end
	end
	handle.ownSize = true   -- Pieces.Panel adds a Size slider
	handle.panel = function(panel, Put, group, width)
		if ns.Pieces then ns.Pieces.Panel(panel, Put, group, width) end
	end
	Shy:On("SHY_HUD_LAYOUT", function(on)
		if on then Enter() else Leave() end
	end)
	-- SHY_HUD_SAMPLES fires for every example shown or hidden in Edit Mode. `mode`: whether examples are on. Returns true
	-- only if that or an example on the plate changed.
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
	SampleChanged(false)   -- remembers how things are now, so the first message is compared with it
	Shy:On("SHY_HUD_SAMPLES", function(mode)
		if not SampleChanged(mode) then return end
		M.Touch()
	end)
	Shy:On("SHY_HUD_MOVING", Moving)
	Shy:On("SHY_HUD_MOVED", function(box)
		-- With only our cooldown manager in use, the tracked bars are beside your player frame and follow it.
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
