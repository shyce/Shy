-- Our layouts with ShyBars on: turns ShyBars on, sizes, places and docks its bars to match the layout, and puts back
-- what it changed when you leave. Without ShyBars, Layout.lua places the game's bars in Edit Mode instead.
--
-- `g` is the layout's plan from Console.Build. A "rack" is the housing behind a side bar (Rack.lua).
--
--   B.Ours()         true while ShyBars provides the action bars
--   B.Take()         turns ShyBars on. What it was like before is saved in ns.char.barsTook.
--   B.Give()         restores ShyBars from that, turning it off if it was off
--   B.Place(g)       sizes, places and docks the bars
--   B.Docked(g)      returns the docks for a plan (see there)
--   B.Hold()         returns ShyBars' current state, while you try a layout. B.Back(held) restores it.
--   B.Game()         for the game's layouts: ShyBars on, with its bars where that layout has the game's
--   B.Mend()         fixes bars left docked in one of the game's layouts

local ADDON, ns = ...
local HUD = Shy.HUD
local Console = ns.Console

local B = {}
ns.Bars = B

B.SUFFIX, B.NAME = "Bars", "ShyBars"   -- its key in Shy.addons, its folder
B.ROWS = { bar1 = "main", bar2 = "bar2", bar3 = "bar3" }   -- bar id -> row in the plan
-- side: 1 right, -1 left. key: its name in g.rack.
B.RACKS = { { side = 1, id = "bar4", key = "right" }, { side = -1, id = "bar5", key = "left" } }
B.UNDER = { bar2 = "bar1", bar3 = "bar2" }   -- the row docks in HUD.Docks.PLAN
-- ShyBars settings every bar gets. `percent` isn't one: it's the bar's scale, where the layout's size goes.
B.LAID = { size = Console.BUTTON, spacing = Console.SPACING, padding = 0, stagger = 0, grow = "rightdown",
	percent = 100 }

local function Bars() return Shy.addons[B.SUFFIX] end

function B.Ours()
	return Shy.Bars.Provided() ~= nil
end

local function Took()
	local took = ns.char and ns.char.barsTook
	return type(took) == "table" and took or nil
end

-- Returns ns.char.barsTook, creating it the first time:
--   loaded, on   how ShyBars was before
--   settings     setting path -> its old value
--   homes        bar id -> its old default position, or false
--   laid         the Signature last applied
local function Record()
	if not ns.char then return nil end
	if not Took() then
		local bars = Bars()
		local loaded = bars ~= nil and not Shy.Asleep(bars)
		ns.char.barsTook = { loaded = loaded, on = loaded and bars:IsOn() or false, settings = {}, homes = {} }
	end
	return Took()
end

function B.Take()
	if not Record() then return false end
	local bars = Bars()
	if not bars or Shy.Asleep(bars) then Shy.Bring(B.NAME) end
	if Bars() then Shy.Settings.Change(B.SUFFIX, "on", true) end
	return B.Ours()
end

-- Changes a ShyBars setting and saves the value it had first. Every setting laid here has a default, so none is nil.
local function Lay(path, value)
	local took = Took()
	if not took then return end
	local now = Shy.Settings.Value(B.SUFFIX, path)
	if now == value then return end
	if took.settings[path] == nil then took.settings[path] = now end
	Shy.Settings.Change(B.SUFFIX, path, value)
end

local function LayBar(id, columns, buttons)
	local path = "bars." .. id .. "."
	Lay(path .. "buttons", buttons)
	Lay(path .. "columns", columns)
	for _, key in ipairs({ "size", "spacing", "padding", "stagger", "grow" }) do Lay(path .. key, B.LAID[key]) end
end

-- The settings are only applied again when this changes, so your own changes in ShyBars' settings last until you pick
-- another layout or size. Returns the signature, then the same in the form up to version 6.3.0, which had the columns of
-- one row at most. nil if the plan has something that form didn't include. A new field needs the same care: a saved
-- signature that no longer matches overwrites the player's bar settings at the next login.
local function Signature(g)
	local rack = g.rack
	local left = Console.RackShape(rack, -1)
	local two, three = g.aparts and g.aparts.bar2, g.aparts and g.aparts.bar3
	local base = table.concat({ g.style, g.scale, rack.kind or "", rack.lines or 0, rack.icons or 0, rack.percent or 0,
		rack.flat and "flat" or "", g.edge or "" }, ":")
	local now = table.concat({ base, two and two.columns or "", three and three.columns or "", g.columns or "",
		rack.shapes and left.lines .. (left.flat and "flat" or "") or nil }, ":")
	if two and three or g.columns or rack.shapes then return now, nil end
	local apart = two or three
	return now, base .. ":" .. (apart and apart.columns or "")
end

local function Settle(g)
	local took = Took()
	if not took then return end
	local sig, before = Signature(g)
	if took.laid == sig then return end
	local same = took.laid ~= nil and took.laid == before
	took.laid = sig
	if same then return end
	Shy.Settings.Batch(function()
		-- g.edge is a row that stands at the screen's right edge, so it's a single column.
		-- g.aparts are rows placed away from the others, each with a number of columns of its layout's.
		for id, row in pairs(B.ROWS) do
			local apart = g.aparts and g.aparts[row]
			local columns = B.PART[g.edge or ""] == id and 1 or apart and apart.columns or row == "main" and g.columns
				or Console.BUTTONS
			LayBar(id, columns, Console.BUTTONS)
		end
		Lay("bars.bar1.on", true)
		local rack = g.rack
		if rack.icons and rack.lines then
			for _, def in ipairs(B.RACKS) do
				-- `lines` counts columns in an upright bar and rows in a flat one.
				local shape = Console.RackShape(rack, def.side)
				LayBar(def.id, shape.flat and math.ceil(shape.icons / shape.lines) or shape.lines, shape.icons)
			end
		end
	end)
end

-- Sets a bar's default position and saves its first one.
local function Home(id, point, scale)
	local box = HUD.Find("shybars." .. id)
	if not box then return end
	local took = Took()
	if took and took.homes[id] == nil then
		local was = box.defaultPoint
		took.homes[id] = was and { point = { was[1], was[2], was[3], was[4] }, scale = box.givenScale } or false
	end
	local was = box.defaultPoint
	if was and was[1] == point[1] and was[2] == point[2] and math.abs(was[3] - point[3]) < Console.SAME
		and math.abs(was[4] - point[4]) < Console.SAME and box.givenScale == scale then
		return
	end
	HUD.SetHome(box, point, scale)
end

B.PART = { main = "bar1", bar2 = "bar2", bar3 = "bar3", right = "bar4", left = "bar5" }   -- row in the plan -> bar id
local SIDE = { [1] = "RIGHT", [-1] = "LEFT" }

-- Whether two written places are above each other, close enough to dock: the same middle, and at most NEAR units between
-- them.
local NEAR = 20
local function Meet(a, b)
	if math.abs((a[1] + a[3]) - (b[1] + b[3])) > 2 * Console.SAME then return false end
	return math.max(a[2] - b[4], b[2] - a[4]) <= NEAR
end

-- Returns part -> dock for a plan. A part is a bar id, "xp" or "pet". A dock is one of:
--   true                    the part's usual one in HUD.Docks.PLAN
--   a part                  the PLAN entry with that host
--   { host, side, level, kind }   one that isn't in PLAN. `level` is the edge the two line up on. `kind`: "attached"
--                           puts both in one housing. nil is the usual kind for that side (HUD.Docks.PLAN).
-- g.stacked lists the rows from the bottom up. With written places (g.set) all rows count, on or off: a bar that's off
-- keeps its room, and what is docked to it keeps its seat (HUD.Docks.Keeps).
function B.Docked(g)
	local out, stacked = {}, g.set and g.order or g.stacked or {}
	local rack = g.rack or {}
	local slots = rack.slots or {}
	-- Everything docks toward the main bar, which docks to nothing: rows above it to the top of the row below them,
	-- rows below it to the bottom of the row above them.
	local over = B.PART[stacked[1] or ""] == "bar1"
	for i = 2, g.crown and 1 or #stacked do   -- with the experience bar on the main bar, no row docks there
		local part, host = B.PART[stacked[i]], B.PART[stacked[i - 1]]
		if over and part and host then out[part] = { host = host, side = "TOP" } end
		if part == "bar1" then over = true end
	end
	for i = 1, #stacked - 1 do
		local part, host = B.PART[stacked[i]], B.PART[stacked[i + 1]]
		if part and host and part ~= "bar1" and out[part] == nil then
			if B.UNDER[part] == host then
				out[part] = true
			elseif not (B.ROWS[part] and B.ROWS[host]) then
				out[part] = { host = host, side = "BOTTOM" }
			end
		end
	end
	-- The experience bar docks under the lowest row, and the pet bar under that.
	local floor = B.PART[stacked[1] or ""]
	if g.crown then
		out.xp, out.pet = { host = "bar1", side = "TOP" }, floor
	elseif floor == "bar3" and out.bar3 then
		out.xp, out.pet = true, true
	elseif floor == "bar1" or floor == "bar2" and out.bar2 then
		out.xp, out.pet = floor, true
	elseif floor and out[floor] then
		out.xp, out.pet = { host = floor, side = "BOTTOM" }, true
	end
	-- A layout can have the experience bar or the pet bar beside the rows. There it docks to nothing.
	if g.set then
		local set, low = g.set, g.set[g.order[1]]
		if out.xp and not Meet(set.xp, g.crown and set.main or low) then out.xp = nil end
		if out.pet and not Meet(set.pet, g.crown and low or set.xp) then out.pet = nil end
	end
	-- g.decks: a block at each side of the minimap or the main bar. The experience bar is between them and docks to none.
	if g.decks == 2 then
		local two = g.aparts.bar2
		out.xp, out.bar3 = nil, { host = "bar1", side = "BOTTOM" }
		out.pet = Meet(g.set.pet, g.set.xp) or nil
		if two and two.on and slots[-1] and rack.left then out.bar5 = { host = "bar2", side = "BOTTOM" } end
		return out
	end
	if g.decks then
		local two, three = g.aparts.bar2, g.aparts.bar3
		out.xp = nil
		if two and two.on and slots[-1] and rack.left then out.bar5 = { host = "bar2", side = "TOP" } end
		if three and three.on and slots[1] and rack.right then out.bar4 = { host = "bar3", side = "TOP" } end
		return out
	end
	-- g.x: the minimap is in the middle, with the rows left of it and the side bars right of it. The experience bar runs
	-- under all of it, so it docks to neither.
	if g.x then
		out.xp, out.pet = nil, nil
		if rack.joined and slots[1] and slots[-1] then out.bar4 = "bar5" end
		return out
	end
	-- Here the side bars are rows, docked above.
	if rack.kind == "row" then return out end
	-- rack.by: the side bars are away from the rows (Console.STANDS). "hung" is under your frame and your target's,
	-- "right" is one block at the right edge, with the left bar above the right one or beside it. The rest dock to nothing: a secure bar can't be anchored to chat or
	-- the meter, which aren't protected.
	if rack.by then
		if rack.by == "hung" then
			-- (A dock centers the bar under the frame. A written place has the rack level with the frame's inner edge.)
			if g.set then return out end
			out.bar5, out.bar4 = { host = "player", side = "BOTTOM" }, { host = "target", side = "BOTTOM" }
		elseif rack.by == "right" and slots[1] and slots[-1] and slots[-1][2] > slots[1][2] + Console.SAME then
			out.bar4 = "bar5"
		elseif rack.by == "right" then
			out.bar5 = { host = "bar4", side = "LEFT", level = "TOP", kind = "attached" }
		end
		return out
	end
	-- Beside the rows: docked to the bottom row with their bottoms level when the rack stands there, else to the top row
	-- with their tops level. A rack beside a wing (chat or the meter) docks to nothing.
	local base = rack.kind ~= "rack" and not (g.role and g.role.bars) and g.rows and g.rows[stacked[1] or ""]
	for _, def in ipairs(B.RACKS) do
		local dock = slots[def.side] and rack[def.key] and ns.Rack.Dock(g, def.side)
		if dock and not dock.wing then
			if base and math.abs(dock.bottom - base) < Console.SAME then
				out[def.id] = { host = floor, side = SIDE[def.side], level = "BOTTOM" }
			else
				out[def.id] = { host = B.PART[stacked[#stacked]] or "bar1", side = SIDE[def.side], level = "TOP" }
			end
		end
	end
	return out
end

-- Returns the host part of a dock from B.Docked, or nil.
local function Planned(part, want)
	if type(want) == "table" then return want.host end
	if not want then return nil end
	for _, entry in ipairs(HUD.Docks.PLAN) do
		if entry.part == part then
			if want == true and not entry.named then return entry.host end
			if entry.named and entry.host == want then return entry.host end
		end
	end
	return nil
end
-- Whether HUD.Docks.PLAN has any dock between `part` and the piece with id `hostId`.
local function Shaped(part, hostId)
	for _, entry in ipairs(HUD.Docks.PLAN) do
		if entry.part == part and "shybars." .. entry.host == hostId then return true end
	end
	return false
end
-- Returns the side of the host a dock from B.Docked is on, or nil.
local function PlannedSide(part, want)
	if type(want) == "table" then return want.side or "BOTTOM" end
	if not want then return nil end
	for _, entry in ipairs(HUD.Docks.PLAN) do
		if entry.part == part and ((want == true and not entry.named) or (entry.named and entry.host == want)) then
			return entry.side
		end
	end
	return nil
end
-- Whether the box is docked on a different side than this plan wants.
local function Turned(box, part, want)
	local saved = HUD.Entry(box)
	local side = PlannedSide(part, want)
	return saved ~= nil and side ~= nil and saved.dock ~= nil and saved.dock ~= side
end
local MENDED = { "bar2", "bar3", "bar4", "bar5", "xp" }

-- Places a side bar where its rack is.
local function Side(g, def)
	local rack = g.rack
	if not (rack.slots and rack.slots[def.side]) then return end
	local dock = ns.Rack.Dock(g, def.side)
	local point = def.side > 0 and "BOTTOMLEFT" or "BOTTOMRIGHT"
	Home(def.id, { point, "BOTTOM", dock.inner, dock.bottom }, (Console.RackShape(rack, def.side).percent or B.LAID.percent) / 100)
	-- Stops chat or the meter from docking to the bar that follows it.
	local box = HUD.Find("shybars." .. def.id)
	if box then HUD.GoesWith(box, dock.wing and HUD.Adopted(ns.Rack.Wing(def.side)) or nil) end
end

function B.Place(g)
	if not (g and B.Ours() and ns.Layout.IsActive()) or InCombatLockdown() then return end
	-- B.Take may not have run, if ShyBars was already on.
	if not Record() then return end
	Settle(g)
	local edge = B.PART[g.edge or ""]
	for id, row in pairs(B.ROWS) do
		local y, apart = g.rows[row], g.aparts and g.aparts[row]
		if id == edge then
			-- Left of the minimap and quests at the right edge.
			Home(id, { "RIGHT", "RIGHT", -(Console.CORNER + Console.DECK + Console.SEAM), 0 }, g.scale)
		elseif apart then
			Home(id, { "BOTTOM", "BOTTOM", apart.x, apart.y }, g.scale)
		elseif y then
			Home(id, { "BOTTOM", "BOTTOM", g.x or 0, y }, g.scale)
		end
	end
	local docked = B.Docked(g)
	-- Undoes docks an earlier layout made that this one doesn't want, because Docks.Console only adds docks. Docks you
	-- made yourself aren't marked (HUD.Docks.Planned), so they stay. This reads the docks themselves and not a saved
	-- list: trying a layout and going back restores the saved data but not the docks.
	local took = Took()
	local old = took ~= nil and not took.marked   -- saved before docks were marked
	if took then took.sides, took.docked, took.marked = nil, nil, true end   -- old saved fields
	for _, id in ipairs(MENDED) do
		local box = HUD.Docks.Piece(id)
		local host = box and HUD.HostOf(box)
		if host then
			if old and type(host.id) == "string" and Shaped(id, host.id) then HUD.Docks.MarkPlanned(box) end
			local want = Planned(id, docked[id])
			local other
			if want and g.set then other = not HUD.Docks.Is(want, host)   -- also right while the host is off
			else other = not want or host ~= HUD.Docks.Piece(want) end
			if HUD.Docks.Planned(box) and (other or Turned(box, id, docked[id])) then HUD.Forget(box) end
		elseif box and not host and HUD.Docks.Planned(box) and Planned(id, docked[id]) then
			-- Saved as docked but docked to nothing, after going back from a layout you tried. One you moved off
			-- yourself has no dockTo.
			local saved = HUD.Entry(box)
			if saved and saved.dockTo then HUD.Forget(box) end
		end
	end
	for _, def in ipairs(B.RACKS) do Side(g, def) end
	HUD.Docks.Console(docked)
end

-- Moves the side bar beside `frame` (chat or the meter) along with it, while you drag it.
function B.Beside(g, frame)
	if not (g and g.rack.kind == "rack" and B.Ours() and Took()) or InCombatLockdown() then return end
	local side = ns.Rack.WingSide(frame)
	for _, def in ipairs(B.RACKS) do
		if def.side == side then Side(g, def) end
	end
end

-- Used by Layout.lua's Hold and Unpreview.
function B.Hold()
	local bars = Bars()
	local here = bars ~= nil and not Shy.Asleep(bars)
	return { here = here, snap = here and bars.Snapshot and bars:Snapshot() or nil }
end

function B.Back(held)
	if not held then return end
	local bars = Bars()
	if held.here then
		if not bars or Shy.Asleep(bars) then
			Shy.Bring(B.NAME)
			bars = Bars()
		end
		if bars and held.snap and bars.Restore then bars:Restore(held.snap) end
	elseif bars and not Shy.Asleep(bars) then
		Shy.Drop(B.NAME)
	end
end

-- For a layout that isn't ours (Modern, Classic, your old one). Returns whether the bars were imported.
function B.Game()
	local bars = Bars()
	if not bars or Shy.Asleep(bars) then Shy.Bring(B.NAME) end
	bars = Bars()
	if not bars then return false end
	if Shy.Settings.Value(B.SUFFIX, "on") ~= true then Shy.Settings.Change(B.SUFFIX, "on", true) end
	local took = Took()
	if took then took.laid, took.docked = nil, nil end
	if not bars.Import then return false end
	-- Clears docks and positions left over from an earlier layout.
	local parts = {}
	for i = 1, 8 do
		local box = HUD.Find("shybars.bar" .. i)
		if box then HUD.Forget(box) end
		parts[i] = "bar" .. i
	end
	-- The experience bar too, if it's docked to one of ours.
	local xp = HUD.Docks and HUD.Docks.Piece("xp")
	local host = xp and HUD.HostOf(xp)
	if host and type(host.id) == "string" and host.id:find("^shybars%.bar%d$") then HUD.Forget(xp) end
	parts[#parts + 1] = "xp"
	if HUD.Docks and HUD.Docks.Leave then HUD.Docks.Leave(parts, true) end
	-- Again next frame, because the game may still be laying out its buttons now.
	local key = ns.Layout.Key()
	C_Timer.After(0, function()
		local now = Bars()
		if now and not Shy.Asleep(now) and ns.Layout.Key() == key then now:Import() end
	end)
	return bars:Import()
end

-- Older versions docked bars in the game's layouts too. Runs once for each layout on each character, and once more
-- when B.MENDS goes up. After the first time, only docks in HUD.Docks.PLAN count, so your own stay.
B.MENDS = 2
function B.Mend()
	if not (ns.char and B.Ours() and ns.Layout.OnGame()) or InCombatLockdown() then return end
	local key = ns.Layout.Key()
	local mended = ns.char.gameMended
	if type(mended) ~= "table" then
		mended = {}
		ns.char.gameMended = mended
	end
	local before = mended[key]
	if before == B.MENDS then return end
	mended[key] = B.MENDS
	local function Wrong(box)
		return box ~= nil and HUD.HostOf(box) ~= nil and (not before or HUD.Docks.Kind(box) ~= nil)
	end
	local wrong = Wrong(HUD.Docks.Piece("xp"))
	for i = 1, 8 do wrong = wrong or Wrong(HUD.Find("shybars.bar" .. i)) end
	if not wrong then return end
	B.Game()
	-- Makes the experience bar find its place again.
	Shy:Fire("SHY_CONSOLE")
end

function B.Give()
	local took = Took()
	if not took then return end
	ns.char.barsTook = nil
	if Bars() and not Shy.Asleep(Bars()) then
		Shy.Settings.Batch(function()
			for path, was in pairs(took.settings) do Shy.Settings.Change(B.SUFFIX, path, was) end
		end)
		for id, home in pairs(took.homes) do
			local box = HUD.Find("shybars." .. id)
			if box and home then HUD.SetHome(box, home.point, home.scale) end
		end
	end
	if not took.loaded then
		Shy.Drop(B.NAME)
	elseif not took.on then
		Shy.Settings.Change(B.SUFFIX, "on", false)
	end
end
