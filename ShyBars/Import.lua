-- Copies the game's bars the first time ours turn on: position, size, spacing, rows, button count, whether each is on
-- and when it shows. Nothing of the game's is changed.
--
-- Positions come from measuring the buttons on screen, so they're right at any UI scale. Three cases can't be measured:
--   unlaid   Edit Mode hasn't applied its layout yet. That's so at login, when a new profile makes us copy again
--   parked   Edit Mode puts a bar at the top left corner of the screen before placing it, and leaves a bar that's off
--            there
--   hidden   a bar that should show but doesn't, for example because of another addon. The game never laid it out.
-- Those use the last measurement from this session. If there's none, our bar keeps its default position and
-- T.db.unread is set to "hidden", so everything is copied again later.
--
-- T.db.unread is "setup" if setup wasn't finished yet. If it still isn't at the next login, the bars are copied again.
--
--   Import.Read(id)   returns the settings for one bar (nil if the game doesn't have it), whether it only shows in
--                     combat, and whether its position couldn't be read
--   Import.Note(id)   remembers a bar's measurements before it's hidden
--   Import.Run(again) copies every bar. again: ours were in use already, so bars you have buttons on stay on
--   Import.again      true when Mend found bars to copy again: what T:Apply passes to Run
--   Import.Again()    copies them again if one couldn't be read before and now all can
--   Import.Mend()     at login, decides whether to copy them again
--   T:Import()        copies them again. Returns true if it ran now, not after combat.
--   T:Snapshot()      returns a copy of all bar settings, rules and positions
--   T:Restore(snap)   puts a snapshot back, now or after combat

local ADDON, ns = ...
local T = ns.T
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs

local Import = {}
ns.Import = Import

local K = { exact = 100 }

-- Rounds to a hundredth, so float noise doesn't end up in the settings.
local function Exact(v) return floor(v * K.exact + 0.5) / K.exact end

local function Number(v)
	if type(v) ~= "number" or issecretvalue(v) then return nil end
	return v
end

-- Returns a game bar's Edit Mode settings by Enum.EditModeActionBarSetting. Empty if Shy.HUD hasn't adopted the frame.
local function Settings(frame)
	local HUD = Shy.HUD
	local theirs = HUD.Theirs
	local box = HUD.Adopted and HUD.Adopted(frame)
	if not (theirs and theirs.Rows and box) then return {} end
	local out = {}
	for _, row in ipairs(theirs.Rows(box)) do
		local ok, value = pcall(row.get)
		if ok then out[row.key] = value end
	end
	return out
end

-- Returns { left, bottom, right, top } for the first n buttons, in UIParent units. Nil if one has no position yet or
-- it's secret.
local function Rects(cells, n)
	local out = {}
	for i = 1, n do
		local cell = cells[i]
		local button = cell and cell.button
		if not button then return nil end
		local l, b, r, t = Shy.UI.ScreenRect(button, true)
		if not l then return nil end
		out[i] = { l, b, r, t }
	end
	return out
end

-- The gap between two neighboring buttons, side by side or stacked.
local function Gap(a, b, size)
	local step = max(abs(b[1] - a[1]), abs(b[2] - a[2]))
	return max(0, step - size)
end

-- Returns our name for a fill direction (Bar.GROW), such as "rightdown" for rows and "downright" for columns.
local function Grow(across, right, up)
	local x, y = right and "right" or "left", up and "up" or "down"
	if across then return x .. y end
	return y .. x
end

-- The last measurement of each bar this session, by id.
local seen = {}

local function Parked(frame)
	if frame:GetNumPoints() ~= 1 then return false end
	local point, to, relative, x, y = frame:GetPoint(1)
	if issecretvalue(point) or issecretvalue(x) or issecretvalue(y) then return true end
	return point == "TOPLEFT" and relative == "TOPLEFT" and (to == nil or to == UIParent) and x == 0 and y == 0
end

-- A frame with an Edit Mode `system` gets `systemInfo` when Edit Mode first applies its layout, some time after login.
-- Before that, its buttons are in the order and place of the template.
local function Unlaid(frame)
	return frame.system ~= nil and frame.systemInfo == nil
end

-- A bar we hid ourselves still counts as shown, since the game keeps laying it out inside our hidden frame.
local function Hidden(frame)
	local shown
	if ns.Retire.Held(frame) then shown = frame:IsShown() else shown = frame:IsVisible() end
	return not issecretvalue(shown) and shown ~= true
end

-- Returns the size, spacing and position of the first n buttons, or nil if one can't be read.
local function Measure(game, n)
	local rects = Rects(game.cells, n)
	if not rects then return nil end
	local first = rects[1]
	local size = first[3] - first[1]
	local gap
	if n > 1 then gap = Gap(first, rects[2], size) end
	local left, bottom = first[1], first[2]
	for _, r in ipairs(rects) do
		left, bottom = min(left, r[1]), min(bottom, r[2])
	end
	return { size = Exact(size), spacing = Exact(gap or 0), point = { "BOTTOMLEFT", "BOTTOMLEFT", Exact(left), Exact(bottom) } }
end

function Import.Read(id)
	local game
	for _, bar in ipairs(Shy.Bars.Game()) do
		if bar.id == id then game = bar end
	end
	local frame = game and game.frame
	if not frame then return nil end
	local A, SHOW = Enum.EditModeActionBarSetting, Enum.ActionBarVisibleSetting
	local kept = Settings(frame)
	local across, lines, showable, right, up = game:Grid()
	local n = max(1, min(NUM_ACTIONBAR_BUTTONS, Number(showable) or Number(kept[A.NumIcons]) or NUM_ACTIONBAR_BUTTONS))
	lines = max(1, Number(lines) or 1)
	-- `lines` is rows, or columns on a side bar. Our setting is always columns.
	local stride = ceil(n / lines)
	local columns = across and stride or ceil(n / stride)
	-- Edit Mode's "Bar Visible". frame.visibility is the same setting as a word.
	local shows = Number(kept[A.VisibleSetting]) or SHOW[frame.visibility]
	local read = {
		on = Shy.Bars.GameOn(id) ~= false and shows ~= SHOW.Hidden,
		buttons = n,
		columns = columns,
		padding = 0,
		stagger = 0,
		grow = Grow(across, right, up),
	}
	local all = Number(kept[A.AlwaysShowButtons])
	if all then read.empty = all == 0 and "hide" or "show" end
	-- Only a bar that should always show tells us something is wrong when it's hidden.
	local always = read.on and (shows == nil or shows == SHOW.Always)
	local measured = not Unlaid(frame) and not Parked(frame) and not (always and Hidden(frame)) and Measure(game, n)
	if measured then seen[id] = measured end
	local place = measured or seen[id]
	if place then
		local p = place.point
		read.size, read.spacing, read.point = place.size, place.spacing, { p[1], p[2], p[3], p[4] }
	end
	return read, shows == SHOW.InCombat, always and not place
end

-- Read saves the measurement in `seen`.
function Import.Note(id)
	Import.Read(id)
end

-- Copies the "when it shows" rule you set on the game's bar. Without one, `fight` sets ours to show only in combat.
local function Rule(id, fight)
	local V = Shy.Visible
	if not V then return end
	local game = Shy.Bars.Game()
	for _, bar in ipairs(game) do
		local saved = bar.id == id and V.Saved(bar.rule)
		if saved then
			V.SetRule("shybars." .. id, Shy.CopyTable(saved))
			return
		end
	end
	if fight then V.SetChoice("shybars." .. id, "fight") end
end

-- Whether this character finished setup.
local function Finished()
	local setup = Shy.Setup
	return not (setup and setup.Done) or setup.Done() == true
end

-- Whether any of a bar's buttons has something on it.
local function Filled(id)
	for i = 1, NUM_ACTIONBAR_BUTTONS do
		local has = C_ActionBar.HasAction(ns.Slots.Slot(id, i))
		if not issecretvalue(has) and has then return true end
	end
	return false
end

-- Places a bar the game has turned off, which can't be measured. It gets the main bar's button size and spacing. Bars 2
-- and 3 go above the rows over the main bar, 4 and 5 are columns at the right edge. Bars 6 to 8 stay where they are.
-- lost: id -> true for the bars that still have to be placed.
local ROWS, COLUMNS = { "bar2", "bar3" }, { bar4 = "bar5", bar5 = "bar4" }
local function Place(id, lost)
	local bars = T.db.bars
	local set, main = bars[id], bars.bar1
	local size, spacing, at = main.size, main.spacing, main.point
	if COLUMNS[id] then
		local other = COLUMNS[id]
		local p = bars[other].on and not lost[other] and bars[other].point
		set.columns, set.grow = 1, "rightdown"
		-- Left of the other column if that one has its place already.
		set.point = p and { p[1], p[2], p[3] - spacing - size, p[4] } or { "RIGHT", "RIGHT", -ns.K.side, 0 }
	elseif id == "bar2" or id == "bar3" then
		local function Tall(bar)
			local lines = ceil(bar.buttons / bar.columns)
			return lines * bar.size + (lines - 1) * bar.spacing
		end
		local top = at[4] + Tall(main)
		for _, other in ipairs(ROWS) do
			local bar = bars[other]
			local p = bar.point
			if other ~= id and bar.on and not lost[other] and p[1] == at[1] and abs(p[3] - at[3]) < size then
				top = max(top, p[4] + Tall(bar))
			end
		end
		set.columns, set.grow = main.columns, main.grow
		set.point = { at[1], at[2], at[3], top + spacing }
	else
		return
	end
	set.size, set.spacing, set.buttons = size, spacing, NUM_ACTIONBAR_BUTTONS
	local bar = ns.Bar.Get(id)
	if bar then Shy.HUD.SetHome(bar.box, set.point) end
end

-- again: our bars were in use already, so the ones that are on and have buttons on them stay on. The game's switches
-- don't follow ours, and can still have those bars off.
function Import.Run(again)
	local db, hidden, lost = T.db, false, {}
	for _, id in ipairs(ns.IDS) do
		local read, fight, unread = Import.Read(id)
		hidden = hidden or unread == true
		if read then
			local set = db.bars[id]
			local stays = again and not read.on and set.on == true and Filled(id)
			for key, value in pairs(read) do set[key] = value end
			if stays then
				set.on = true
				lost[id] = read.point == nil or nil
			end
			Rule(id, fight)
			local bar = ns.Bar.Get(id)
			if bar and read.point then Shy.HUD.SetHome(bar.box, set.point) end
		end
	end
	for _, id in ipairs(ns.IDS) do
		if lost[id] then
			Place(id, lost)
			lost[id] = nil   -- the next one can be placed against it
		end
	end
	db.imported, Import.again = true, nil
	db.unread = (hidden and "hidden") or (not Finished() and "setup") or false
end

-- Not while one of our layouts is in use, since that places the bars.
function Import.Again()
	if not (T:IsOn() and T.db.unread == "hidden") then return end
	local console = Shy.Console
	if console and console.Active and console.Active() then return end
	for _, id in ipairs(ns.IDS) do
		local _, _, unread = Import.Read(id)
		if unread then return end
	end
	T:Import()
end

-- A bar may be readable now.
Shy:On("SHY_BARS", function()
	if T.db and T.db.unread == "hidden" then Import.Again() end
end)

-- Clears T.db.imported if setup was never finished, or if two bars share the exact same spot. Older versions measured
-- parked bars, which all sit in one corner.
function Import.Mend()
	local db = T.db
	if not db.imported then return end
	if db.unread == "setup" then
		db.unread = false
		if not Finished() then
			db.imported = false
			return
		end
	end
	local at = {}
	for _, id in ipairs(ns.IDS) do
		local set = db.bars[id]
		local p = set and set.on and set.point
		if type(p) == "table" then
			local key = table.concat({ tostring(p[1]), tostring(p[2]), tostring(p[3]), tostring(p[4]) }, " ")
			if at[key] then
				db.imported, Import.again = false, true
				return
			end
			at[key] = true
		end
	end
end

local function Told()
	T:Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function T:Import()
	if not self:IsOn() then return false end
	return ns.Safe(Import, function()
		Import.Run(true)
		Told()
	end)
end

-- Returns a copy of each bar's "when it shows" rule, false for none.
local function Rules()
	local V, out = Shy.Visible, {}
	for _, id in ipairs(ns.IDS) do
		local saved = V and V.Saved("shybars." .. id)
		out[id] = saved and Shy.CopyTable(saved) or false
	end
	return out
end

function T:Snapshot()
	local db = self.db
	if not db then return nil end
	-- Default positions, with the scale a layout gave them.
	local homes = {}
	for _, id in ipairs(ns.IDS) do
		local bar = ns.Bar.Get(id)
		local home = bar and bar.box.defaultPoint
		if home then homes[id] = { point = { home[1], home[2], home[3], home[4] }, scale = bar.box.givenScale } end
	end
	return { on = db.on, imported = db.imported, unread = db.unread, bars = Shy.CopyTable(db.bars), rules = Rules(), homes = homes }
end

function T:Restore(snap)
	if not (snap and self.db) then return false end
	return ns.Safe(Import, function()
		local db = self.db
		db.on, db.imported, db.unread = snap.on, snap.imported, snap.unread or false
		-- Refill each table instead of replacing it, in case something still holds a reference.
		for id, was in pairs(snap.bars) do
			local set = db.bars[id]
			if set then
				wipe(set)
				for key, value in pairs(Shy.CopyTable(was)) do set[key] = value end
			else
				db.bars[id] = Shy.CopyTable(was)
			end
		end
		local V = Shy.Visible
		if V then
			for id, saved in pairs(snap.rules) do
				local rule = "shybars." .. id
				local now = V.Saved(rule)
				if saved or now then V.SetRule(rule, saved and Shy.CopyTable(saved) or nil) end
			end
		end
		Told()
		for _, id in ipairs(ns.IDS) do
			local bar, home = ns.Bar.Get(id), snap.homes and snap.homes[id]
			if bar and home then Shy.HUD.SetHome(bar.box, home.point, home.scale) end
		end
	end)
end
