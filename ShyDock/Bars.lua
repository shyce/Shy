-- The console on bars of ours (ShyBars, read through Shy.Bars): it brings them on as it is set up, lays each bar as
-- the layout in use plans it (its buttons, size and home), docks the rows under the main bar and the side bars
-- beside it (Shy.HUD.Docks) and gives back what it changed as it goes. The housing, the racks and the drawers wrap
-- whatever bars Shy.Bars lists.
-- Without ShyBars the console keeps the game's own bars, placed in its Edit Mode layout (Layout.lua).
--
--   B.Ours()         the bars are ours now: ShyBars fills Shy.Bars
--   B.Take()         ShyBars on for the console; what stood before is kept once (ns.char.barsTook)
--   B.Give()         ShyBars, its settings and its bars' homes back as they were before the console took them.
--                    ShyBars going off asks for its own reload (the game's bars come back with it)
--   B.Place(g)       each bar laid and homed as the plan has it, the rows docked (Arrange's pass)
--   B.Hold() / B.Back(held)   ShyBars and its bars as they stand, and put back exactly (a layout tried, let go)
--   B.Game()         a layout of the game's put on: ShyBars on, its bars taking the game's places again
--   B.Mend()         on one of the game's own layouts, bars of ours left docked there take the game's places again
--   B.Docked(g)      what docks: each row under the one over it in the plan, and a side bar in a rack beside the row it
--                    is level with. Away from the rows (Console.STANDS) it docks under your frame or your target's,
--                    or to the other side bar. By chat or the meter (Bookends, Porch) and at the screen's edges it
--                    docks to nothing and stands at its home. part -> true (the plan's usual dock), the host part of
--                    another dock the plan has for it (bar 4 under bar 5 with the map in the middle), or a dock of
--                    the console's own { host, side, level } (Shy.HUD.Docks.Console)

local ADDON, ns = ...
local HUD = Shy.HUD
local Console = ns.Console

local B = {}
ns.Bars = B

-- ShyBars as the core lists it, and its name in the game's list.
B.SUFFIX, B.NAME = "Bars", "ShyBars"
-- The plan's rows by bar id; the racks' bars by side (1 right, -1 left) and their key in the plan.
B.ROWS = { bar1 = "main", bar2 = "bar2", bar3 = "bar3" }
B.RACKS = { { side = 1, id = "bar4", key = "right" }, { side = -1, id = "bar5", key = "left" } }
-- What docks under what, as Docks.lua's plan has it.
B.UNDER = { bar2 = "bar1", bar3 = "bar2" }
-- A bar as the plan lays it: the game's own button and gap, scaled by its home (HUD.SetHome's scale).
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

-- What stood before the console took the bars, kept once: whether ShyBars was loaded and on, so it goes back so.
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

-- A ShyBars setting set as the plan wants, what it held first kept.
local function Lay(path, value)
	local took = Took()
	if not took then return end
	local now = Shy.Settings.Value(B.SUFFIX, path)
	if now == value then return end
	if took.settings[path] == nil then took.settings[path] = now == nil and false or now end
	Shy.Settings.Change(B.SUFFIX, path, value)
end

local function LayBar(id, columns, buttons)
	local path = "bars." .. id .. "."
	Lay(path .. "buttons", buttons)
	Lay(path .. "columns", columns)
	for _, key in ipairs({ "size", "spacing", "padding", "stagger", "grow" }) do Lay(path .. key, B.LAID[key]) end
end

-- What the plan's bars are laid for: a new layout or size lays them again, and nothing else does, so a change you
-- make to them in ShyBars' settings since stands.
local function Signature(g)
	local rack = g.rack
	-- (The row stood at the screen's edge too: a row added there is a column, taken off it is a row again.)
	return table.concat({ g.style, g.scale, rack.kind or "", rack.lines or 0, rack.icons or 0, rack.percent or 0,
		rack.flat and "flat" or "", g.edge or "" }, ":")
end

local function Settle(g)
	local took = Took()
	if not took then return end
	local sig = Signature(g)
	if took.laid == sig then return end
	took.laid = sig
	Shy.Settings.Batch(function()
		-- (A row stood at the screen's edge is one column.)
		for id in pairs(B.ROWS) do LayBar(id, B.PART[g.edge or ""] == id and 1 or Console.BUTTONS, Console.BUTTONS) end
		Lay("bars.bar1.on", true)
		local rack = g.rack
		if rack.icons and rack.lines then
			-- (Upright, a rack's lines are its columns; flat, its rows.)
			local columns = rack.flat and math.ceil(rack.icons / rack.lines) or rack.lines
			for _, def in ipairs(B.RACKS) do LayBar(def.id, columns, rack.icons) end
		end
	end)
end

-- A home as the plan has it, the one it had before kept once to give back.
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

-- The plan's rows by their name in the plan: the bar each one is.
B.PART = { main = "bar1", bar2 = "bar2", bar3 = "bar3", right = "bar4", left = "bar5" }
local SIDE = { [1] = "RIGHT", [-1] = "LEFT" }

function B.Docked(g)
	local out, stacked = {}, g.stacked or {}
	local rack = g.rack or {}
	local slots = rack.slots or {}
	-- (Each row docks under the row over it. The main bar leads and docks to nothing; the rows of bars dock as the dock
	-- plan has them; side bars that are rows of the housing (the stack) dock the same way, a dock of the console's own.)
	-- (Rows over a main bar that has rows under it too, the stack's side bars, stand on the row under them: docked to
	-- its top. Over a main bar on the floor, the reveal's, they are a block of their own, docked as above.)
	-- (The main bar on the floor itself, as the minimal and zen layouts have it: every row over it is over the main bar.)
	local over = B.PART[stacked[1] or ""] == "bar1"
	for i = 2, #stacked do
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
	-- (The experience bar under the lowest row, where that is the main bar or a row docked to it, and the pet bar under
	-- it: they flow with the bars, inside their housing.)
	local floor = B.PART[stacked[1] or ""]
	if floor == "bar3" and out.bar3 then
		out.xp, out.pet = true, true
	elseif floor == "bar1" or floor == "bar2" and out.bar2 then
		out.xp, out.pet = floor, true
	elseif floor and out[floor] then
		out.xp, out.pet = { host = floor, side = "BOTTOM" }, true
	end
	-- (The map in the middle: the side bars are a block of their own right of the map, the housing's twin. Both on,
	-- bar 4 docks under bar 5 there; neither docks beside the main bar, across the map. The experience bar docks to
	-- neither block: it runs the console's whole foot, under both and the map (the room under the floor).)
	if g.x then
		out.xp, out.pet = nil, nil
		if rack.joined and slots[1] and slots[-1] then out.bar4 = "bar5" end
		return out
	end
	-- (The stack's side bars are rows, docked above.)
	if rack.kind == "row" then return out end
	-- (Away from the rows, Console.STANDS. Under your frames each docks to the frame over it, and goes with it. Two
	-- columns at the right: the inner one beside the outer. On the windows' roofs and at the two edges they stand at
	-- their homes: a bar can't dock to chat or the meter, which the game doesn't guard in a fight.)
	if rack.by then
		if rack.by == "hung" then
			out.bar5, out.bar4 = { host = "player", side = "BOTTOM" }, { host = "target", side = "BOTTOM" }
		elseif rack.by == "right" then
			out.bar5 = { host = "bar4", side = "LEFT", level = "TOP" }
		end
		return out
	end
	-- (A side bar docks to what stands next to it in the plan. In Bookends that is its wing (chat, the meter): the bar
	-- takes no dock and stands at its home past the wing's outer end (B.Place), following the wing wherever it goes.
	-- Beside the rows (any other layout, or no wing on its side) it docks beside the row it is level with: on the
	-- floor's row, feet level, where the plan stands the rack on the floor (Open Floor's shelves, and a rack as tall as
	-- the rows); else beside the top row, tops level. By role the bars hang from their top, and the racks with them. A
	-- console rack beside the rows hangs from the top row, tops level: it is taller than the rows.)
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

-- The part a dock as B.Docked says it hangs from (true: the plan's own dock for the part; a part: the plan's named
-- dock to it; a table: the console's own dock), nil for none.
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
-- Whether a dock of `part` to the piece `hostId` is one some layout lays (the plan's entries).
local function Shaped(part, hostId)
	for _, entry in ipairs(HUD.Docks.PLAN) do
		if entry.part == part and "shybars." .. entry.host == hostId then return true end
	end
	return false
end
-- The side a dock as B.Docked says it is hangs on (as the plan or the console writes it), nil for none.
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
-- Whether the dock is the console's own, to the planned host, but on another side than the plan has now (a row over
-- the main bar in one layout, under it in the next).
local function Turned(box, part, want)
	local saved = HUD.Entry(box)
	local side = PlannedSide(part, want)
	return saved ~= nil and side ~= nil and saved.dock ~= nil and saved.dock ~= side
end
local MENDED = { "bar2", "bar3", "bar4", "bar5", "xp" }

-- A side bar's home: where its rack docks now.
local function Side(g, def)
	local rack = g.rack
	if not (rack.slots and rack.slots[def.side]) then return end
	local dock = ns.Rack.Dock(g, def.side)
	local point = def.side > 0 and "BOTTOMLEFT" or "BOTTOMRIGHT"
	Home(def.id, { point, "BOTTOM", dock.inner, dock.bottom }, (rack.percent or B.LAID.percent) / 100)
	-- (By chat or the meter it goes with that window: the window doesn't dock to its own bar.)
	local box = HUD.Find("shybars." .. def.id)
	if box then HUD.GoesWith(box, dock.wing and HUD.Adopted(ns.Rack.Wing(def.side)) or nil) end
end

function B.Place(g)
	if not (g and B.Ours() and ns.Layout.IsActive()) or InCombatLockdown() then return end
	-- (Bars you had on before the console's layout: kept on as it goes.)
	if not Record() then return end
	Settle(g)
	local edge = B.PART[g.edge or ""]
	for id, row in pairs(B.ROWS) do
		local y = g.rows[row]
		if id == edge then
			-- (A column at the screen's right side, in its middle, as the game's own layouts stand their right bar: a seam
			-- left of the column the map and your quests stand in at the edge, never over them.)
			Home(id, { "RIGHT", "RIGHT", -(Console.CORNER + Console.DECK + Console.SEAM), 0 }, g.scale)
		elseif y then
			Home(id, { "BOTTOM", "BOTTOM", g.x or 0, y }, g.scale)
		end
	end
	local docked = B.Docked(g)
	-- (A side bar or the experience bar the console docked to a bar of ours, where this plan has no such dock, is let
	-- go, so the plan's dock is written again: a docked piece isn't free, and Docks.Console only writes the docks it is
	-- given. Read off the docks as they stand each time, never off a record: a layout tried and let go of puts the
	-- records back, and whatever it docked would stay. A dock you made yourself stays: only the console's are marked.)
	local took = Took()
	local old = took ~= nil and not took.marked   -- (a save from before docks were marked: the plan's shapes count)
	if took then took.sides, took.docked, took.marked = nil, nil, true end   -- (records of earlier builds)
	for _, id in ipairs(MENDED) do
		local box = HUD.Docks.Piece(id)
		local host = box and HUD.HostOf(box)
		if host then
			if old and type(host.id) == "string" and Shaped(id, host.id) then HUD.Docks.MarkPlanned(box) end
			local want = Planned(id, docked[id])
			if HUD.Docks.Planned(box) and (not want or host ~= HUD.Docks.Piece(want) or Turned(box, id, docked[id])) then HUD.Forget(box) end
		elseif box and not host and HUD.Docks.Planned(box) and Planned(id, docked[id]) then
			-- (A console dock whose record a try put back while the piece hangs from nothing: let go, so the plan's
			-- dock is written again. One you moved off yourself keeps its own place: its record says no dock.)
			local saved = HUD.Entry(box)
			if saved and saved.dockTo then HUD.Forget(box) end
		end
	end
	for _, def in ipairs(B.RACKS) do Side(g, def) end
	HUD.Docks.Console(docked)
end

-- `frame`, chat or the meter, is in your hand: the side bar that stands by it goes with it (Bookends' tall one past
-- it, Porch's along its roof).
function B.Beside(g, frame)
	if not (g and g.rack.kind == "rack" and B.Ours() and Took()) or InCombatLockdown() then return end
	local side = ns.Rack.WingSide(frame)
	for _, def in ipairs(B.RACKS) do
		if def.side == side then Side(g, def) end
	end
end

-- What ShyBars stands as now, for a layout tried to put back (Layout.lua's Hold and Unpreview): whether it is here
-- and its bars' snapshot (ShyBars' T:Snapshot).
function B.Hold()
	local bars = Bars()
	local here = bars ~= nil and not Shy.Asleep(bars)
	return { here = here, snap = here and bars.Snapshot and bars:Snapshot() or nil }
end

-- ShyBars exactly as B.Hold found it: brought back with its bars as they were, or put to sleep again.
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

-- A layout of the game's put on (Modern, Classic, the one from before): ShyBars on, each bar taking the game bar of
-- its number as that layout lays it. The console's record of laying them is let go, so a console picked after lays
-- them again.
function B.Game()
	local bars = Bars()
	if not bars or Shy.Asleep(bars) then Shy.Bring(B.NAME) end
	bars = Bars()
	if not bars then return false end
	if Shy.Settings.Value(B.SUFFIX, "on") ~= true then Shy.Settings.Change(B.SUFFIX, "on", true) end
	local took = Took()
	if took then took.laid, took.docked = nil, nil end
	if not bars.Import then return false end
	-- (Our bars stand at their homes, as the game's layout lays its own: what a layout before left in this one's places
	-- (its docks, a place) let go, and the dock plan leaves them so.)
	local parts = {}
	for i = 1, 8 do
		local box = HUD.Find("shybars.bar" .. i)
		if box then HUD.Forget(box) end
		parts[i] = "bar" .. i
	end
	-- (The experience bar docked under a bar of ours goes back to its own place too.)
	local xp = HUD.Docks and HUD.Docks.Piece("xp")
	local host = xp and HUD.HostOf(xp)
	if host and type(host.id) == "string" and host.id:find("^shybars%.bar%d$") then HUD.Forget(xp) end
	parts[#parts + 1] = "xp"
	if HUD.Docks and HUD.Docks.Leave then HUD.Docks.Leave(parts, true) end
	-- (Read again a frame on: the game may finish laying a bar's buttons after its layout is applied.)
	local key = ns.Layout.Key()
	C_Timer.After(0, function()
		local now = Bars()
		if now and not Shy.Asleep(now) and ns.Layout.Key() == key then now:Import() end
	end)
	return bars:Import()
end

-- On one of the game's own layouts, looked at once a layout per character: bars of ours and the experience bar, as an
-- earlier build docked them there, take the game's places again. B.MENDS is raised to have every layout looked at once
-- more; a bar you docked yourself since the first look stays, unless it stands in a dock of the plan's.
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
	if wrong then B.Game() end
end

-- Everything as it stood before the console took the bars: settings, homes, then ShyBars itself.
function B.Give()
	local took = Took()
	if not took then return end
	ns.char.barsTook = nil
	if Bars() and not Shy.Asleep(Bars()) then
		Shy.Settings.Batch(function()
			for path, was in pairs(took.settings) do
				if was ~= false then Shy.Settings.Change(B.SUFFIX, path, was) end
			end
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
