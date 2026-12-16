-- The first time our bars come on, each takes over the game's bar of its number as it stands on the screen: its
-- place, button size, spacing, rows and columns, which way it fills, how many buttons, whether it shows, and
-- whether its empty buttons do. The
-- buttons themselves are measured, so ours land on the game's at any UI scale and any Edit Mode icon size. A
-- "when it shows" rule the game's bar wore with us goes over to ours. All of it is read: the game's layout, its
-- bars and its switches are left as they are.
--
-- A bar parked by Edit Mode isn't measured. Applying a layout, Edit Mode puts a bottom or side bar in its default
-- place at the screen's top left corner first, then moves the shown ones into place (EditModeSystemMixin:
-- ApplySystemAnchor, UpdateBottomActionBarPositions). A bar it doesn't move stays parked there, so its buttons
-- there say nothing of where the layout has it. Nor do those of a bar that is on but hidden, by another bar addon or
-- before the game first shows it: the game lays out only bars that show. Such a bar keeps the size and place it was
-- last measured with this session. Never measured, ours keeps its own, and the bars are taken again once the game's
-- can be read (T.db.unread, "hidden").
-- What is taken while setup isn't finished is taken again if setup is closed and started anew (T.db.unread, "setup").
--
--   Import.Read(id) -> what the game's bar is now, as our settings say it (nil: the game has no such bar), whether it
--                      shows only in a fight, and whether its place couldn't be read
--   Import.Note(id) its size and place noted while it stands laid out (Retire, before it puts the bar away)
--   Import.Run()    every bar takes the game's, once (T.db.imported)
--   Import.Again()  bars that couldn't be read are taken now, if they can be (once the loading screen is down)
--   Import.Mend()   as you log in: bars that are on, taken at one exact spot, were read off parked bars, and are taken
--                   again. So are those of a setup never finished
--   T:Import()      every bar takes the game's again, as the layout in use lays it now (a layout of the game's put
--                   on). Out of a fight; in one, as it ends. True when it ran now
--   T:Snapshot()    the bars' settings and their "when it shows" rules, a copy to put back (a layout tried)
--   T:Restore(s)    the bars exactly as a snapshot had them: settings, rules and homes, live (queued in a fight)

local ADDON, ns = ...
local T = ns.T
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs

local Import = {}
ns.Import = Import

-- exact: sizes kept to a hundredth of a unit, so a measured float doesn't carry noise into the settings.
local K = { exact = 100 }

local function Exact(v) return floor(v * K.exact + 0.5) / K.exact end

local function Number(v)
	if type(v) ~= "number" or issecretvalue(v) then return nil end
	return v
end

-- The game's Edit Mode settings of a bar, by setting, while the core has it as a piece.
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

-- Each of the first n buttons as it stands: { left, bottom, right, top }, in UIParent units. Nil when one can't be
-- read (no place yet, or secret).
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

-- The gap between two buttons a line apart or a place apart, whichever way they stand.
local function Gap(a, b, size)
	local step = max(abs(b[1] - a[1]), abs(b[2] - a[2]))
	return max(0, step - size)
end

-- How the game fills a bar (ActionBar.lua, UpdateGridLayout): along a row (across) or down a column, then the next
-- line. Ours say it as one word: the way along a line, then the way lines go.
local function Grow(across, right, up)
	local x, y = right and "right" or "left", up and "up" or "down"
	if across then return x .. y end
	return y .. x
end

-- Each game bar's size, spacing and place as last measured this session, by id.
local seen = {}

-- Parked: its one point the screen's top left corner, as Edit Mode sets it before laying the bar out.
local function Parked(frame)
	if frame:GetNumPoints() ~= 1 then return false end
	local point, to, relative, x, y = frame:GetPoint(1)
	if issecretvalue(point) or issecretvalue(x) or issecretvalue(y) then return true end
	return point == "TOPLEFT" and relative == "TOPLEFT" and (to == nil or to == UIParent) and x == 0 and y == 0
end

-- Hidden: a bar that should show doesn't, so the game hasn't laid it out. (One put away by us is still shown in our
-- hidden frame, and the game lays it out there.)
local function Hidden(frame)
	local shown
	if ns.Retire.Held(frame) then shown = frame:IsShown() else shown = frame:IsVisible() end
	return not issecretvalue(shown) and shown ~= true
end

-- (The size, spacing and place of the first n buttons, measured. Nil when one can't be read.)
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
	-- (The game's lines are rows across, columns down a side bar. Ours count columns either way.)
	local stride = ceil(n / lines)
	local columns = across and stride or ceil(n / stride)
	-- (Edit Mode's Bar Visible: its setting while the core has the bar as a piece, else the word the bar keeps.)
	local shows = Number(kept[A.VisibleSetting]) or SHOW[frame.visibility]
	local read = {
		on = Shy.Bars.GameOn(id) ~= false and shows ~= SHOW.Hidden,
		buttons = n,
		columns = columns,
		padding = 0,
		stagger = 0,
		grow = Grow(across, right, up),
	}
	-- (Edit Mode's Always Show Buttons, where the core can read it.)
	local all = Number(kept[A.AlwaysShowButtons])
	if all then read.empty = all == 0 and "hide" or "show" end
	-- (Always on the screen: not off, nor only in or out of a fight.)
	local always = read.on and (shows == nil or shows == SHOW.Always)
	local measured = not Parked(frame) and not (always and Hidden(frame)) and Measure(game, n)
	if measured then seen[id] = measured end
	local place = measured or seen[id]
	if place then
		local p = place.point
		read.size, read.spacing, read.point = place.size, place.spacing, { p[1], p[2], p[3], p[4] }
	end
	return read, shows == SHOW.InCombat, always and not place
end

function Import.Note(id)
	Import.Read(id)
end

-- A rule the game's bar wore with us is the player's: it goes over. Else Edit Mode's "in combat" says it.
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

-- Whether this character's setup was finished.
local function Finished()
	local setup = Shy.Setup
	return not (setup and setup.Done) or setup.Done() == true
end

function Import.Run()
	local db, hidden = T.db, false
	for _, id in ipairs(ns.IDS) do
		local read, fight, unread = Import.Read(id)
		hidden = hidden or unread == true
		if read then
			local set = db.bars[id]
			for key, value in pairs(read) do set[key] = value end
			Rule(id, fight)
			-- (A bar made before: its home is the game's place now.)
			local bar = ns.Bar.Get(id)
			if bar and read.point then Shy.HUD.SetHome(bar.box, set.point) end
		end
	end
	db.imported = true
	db.unread = (hidden and "hidden") or (not Finished() and "setup") or false
end

-- Taken again only once every bar can be read: till then what you have stays. Not while a layout of ours is in use,
-- which places the bars itself.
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

-- (The game showed a bar, or another addon let one go: what couldn't be read may be read now.)
Shy:On("SHY_BARS", function()
	if T.db and T.db.unread == "hidden" then Import.Again() end
end)

-- Two bars taken at one spot can't both be the game's: that reading came off bars Edit Mode had parked, before
-- parked ones were skipped. They are taken from the game again.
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
				db.imported = false
				return
			end
			at[key] = true
		end
	end
end

-- (The settings room and the bars told once a whole set changed.)
local function Told()
	T:Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function T:Import()
	if not self:IsOn() then return false end
	return ns.Safe(Import, function()
		Import.Run()
		Told()
	end)
end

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
	-- (Each made bar's home as its piece has it, the scale a layout gave it too.)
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
		-- (Each bar's table kept, its keys as they were: whatever holds it sees the same table.)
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
