-- Shy.HUD.Undo: undo and redo in Edit Mode.
--
-- A piece's position, size and docking are its entry in ShyCoreDB.hud. A step keeps the entries of the pieces it
-- changed, from before and after, and undoing one writes them back. A step isn't made until something says it changed
-- (SHY_HUD_MOVED or Undo.Note), and then on the next frame, after others have reacted to the move.
--
-- The history lasts while Edit Mode is open. Switching layouts clears it, since its steps don't fit the new one.
--
--   Undo.Back() / Undo.Again()     undo, redo. false if there's nothing to do
--   Undo.Says() -> back, again     what each would change, such as "moved Buffs", or nil
--   Undo.Reset() -> ok             puts the whole layout back to how it started, as one step. Windows stay where they
--                                  are. false in combat
--   Undo.Note(box, what, run)      records a change to box, or to any piece if nil. what: words for it ("matched").
--                                  Without it, they're worked out from what changed. run: joins the last step if that
--                                  was the same thing to the same piece, as when you hold down a key
--   Undo.Whole(words, fn)          runs fn, and records whatever it changes on the screen as one step
--   Undo.Keeper{ id, title, take, put, home }   includes something that isn't saved in ShyCoreDB.hud. take() returns
--                                  its state (a value or a table), put(kept) restores it, home() (optional) resets it.
--                                  With the id of a piece it's part of that piece's steps. like (optional): the same
--                                  text for keepers of one state, so that Editor.Waiting counts it once
--   Undo.Restart()                 clears the history
-- Bus: "SHY_HUD_UNDO" when Says() may have changed.

local Shy = Shy
local HUD = Shy.HUD
local core = Shy.core
local Act = HUD.Act

-- LIMIT: steps kept. RUN: seconds within which a `run` note joins the last step.
-- at: the last step that's applied. noted: ids of the pieces that changed since. table: the ShyCoreDB.hud it's for.
-- base: the screen after the last step.
local U = { LIMIT = 50, RUN = 1.2, steps = {}, at = 0, keepers = {}, noted = {} }
HUD.Undo = U
-- The words for a new kind, housing or backgrounds, by value. false and "plan" mean back to the layout's default.
U.KIND = { attached = "attached", flyout = "made a flyout of", [false] = "put back the dock of" }
U.HOUSED = { [true] = "housed", [false] = "took the housing off", plan = "put back the housing of" }
U.GROUPS = { joined = "joined the backgrounds of", separate = "split the backgrounds of",
	[false] = "put back the backgrounds of" }
U.WORDS = { reset = "reset the layout", reverted = "reverted" }

-- A copy of a saved entry. An empty one counts as none.
local function Entry(saved)
	if type(saved) ~= "table" or next(saved) == nil then return nil end
	return Shy.CopyTable(saved)
end

local function Same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 0.001 end
		return a == b
	end
	for key, value in pairs(a) do
		if not Same(value, b[key]) then return false end
	end
	for key in pairs(b) do
		if a[key] == nil then return false end
	end
	return true
end

-- Windows are left out, so undo doesn't move one you've dragged.
local function Arranged(id)
	local box = HUD.Find(id)
	return not (box and box.window)
end

-- The three parts of a snapshot: saved entries, keepers, and pieces with an on/off switch.
U.KINDS = { "hud", "kept", "switched" }

-- A snapshot of everything, each part keyed by id.
local function Screen()
	local now = { hud = {}, kept = {}, switched = {} }
	for id, saved in pairs(core.db.hud) do
		if Arranged(id) then now.hud[id] = Entry(saved) end
	end
	for id, keeper in pairs(U.keepers) do
		local kept = keeper.take()
		if type(kept) == "table" then kept = Shy.CopyTable(kept) end
		now.kept[id] = kept
	end
	HUD.Each(function(box)
		if box.switch and box.id and Arranged(box.id) then now.switched[box.id] = box.switch.get() == true end
	end)
	return now
end

-- A step { before, after, n } from the differences between two snapshots, or nil if there are none. false in it means
-- no entry. only: just these ids. nil: all, except switches, which layouts change by themselves.
local function Differs(from, to, only)
	local step
	local function Look(kind, id)
		if only and not only[id] then return end
		if kind == "switched" and not only then return end
		local a, b = from[kind][id], to[kind][id]
		if Same(a, b) then return end
		step = step or { before = { hud = {}, kept = {}, switched = {} }, after = { hud = {}, kept = {}, switched = {} }, n = 0 }
		if step.before[kind][id] == nil then step.n = step.n + 1 end
		if a == nil then a = false end
		if b == nil then b = false end
		step.before[kind][id], step.after[kind][id] = a, b
	end
	for _, kind in ipairs(U.KINDS) do
		for id in pairs(from[kind]) do Look(kind, id) end
		for id in pairs(to[kind]) do
			if from[kind][id] == nil then Look(kind, id) end
		end
	end
	return step
end

local function Told()
	Shy:Fire("SHY_HUD_UNDO")
end

-- A word for what happened to a piece, from its entries before and after.
local function Read(id, a, b)
	a, b = a or {}, b or {}
	-- A piece with a default dock (box.dock.to) is docked even without an entry. `dock = false` means you took it off.
	local box = HUD.Find(id)
	local made = box ~= nil and box.dock ~= nil and box.dock.to ~= nil
	local docked = function(e) return e.dock ~= false and (made or e.dockTo ~= nil or e.dock ~= nil) end
	if docked(b) and not (docked(a) and a.dockTo == b.dockTo and a.dock == b.dock) then return "docked" end
	if docked(a) and not docked(b) then return "freed" end
	if a.kind ~= b.kind then return U.KIND[b.kind or false] or "changed" end
	if a.housed ~= b.housed then return U.HOUSED[b.housed == nil and "plan" or b.housed] or "changed" end
	if a.groups ~= b.groups then return U.GROUPS[b.groups or false] or "changed" end
	-- A first move also saves the scale the piece already had. That isn't a resize.
	local base = box and (box.foreign and Act.Base(box) or box.givenScale) or 1
	if not Same(a.w, b.w) or not Same(a.h, b.h) or not Same(a.scale or base, b.scale or base) then return "sized" end
	if a.x ~= nil and b.x == nil then return "reset" end
	if not Same(a.x, b.x) or not Same(a.y, b.y) or not Same(a.top, b.top) then return "moved" end
	return "changed"
end

local function Named(id)
	local keeper = U.keepers[id]
	local box = HUD.Find(id)
	return (keeper and keeper.title) or (box and box.title) or "a piece"
end

-- Returns the text for a step ("moved Buffs"), its verb, and the piece's id.
local function Words(step, note)
	if note.what and (note.all or not note.box) then return note.what end
	local id = note.box and note.box.id
	local before = step.before
	if not (id and (before.hud[id] ~= nil or before.kept[id] ~= nil or before.switched[id] ~= nil)) then
		id = next(before.hud) or next(before.kept) or next(before.switched)
	end
	local what = note.what
	if not what then
		if before.switched[id] ~= nil then
			what = step.after.switched[id] and "switched on" or "switched off"
		elseif step.before.hud[id] ~= nil then
			what = Read(id, step.before.hud[id] or nil, step.after.hud[id] or nil)
		else
			what = "moved"
		end
	end
	local words = what .. " " .. Named(id)
	if step.n > 1 and not note.box then words = words .. " and " .. (step.n - 1) .. " more" end
	return words, what, id
end

-- Makes one step out of everything noted since the last one. Pieces that weren't noted are left out, since an addon
-- moved them and not you.
function U.Take()
	U.waiter:Hide()
	local note = U.note
	U.note = nil
	if not U.open or not note then return end
	if core.db.hud ~= U.table then
		U.Restart()
		return
	end
	local now = Screen()
	local only = not note.all and U.noted or nil
	local step = Differs(U.base, now, only)
	U.noted = {}
	U.base = now
	if not step then return end
	local words, what, id = Words(step, note)
	local last = U.steps[U.at]
	if note.run and last and last.run and last.what == what and last.id == id and U.at == #U.steps
		and GetTime() - last.time < U.RUN then
		for _, kind in ipairs(U.KINDS) do
			for key, value in pairs(step.after[kind]) do
				if last.before[kind][key] == nil then
					last.before[kind][key] = step.before[kind][key]
					last.n = last.n + 1
				end
				last.after[kind][key] = value
			end
		end
		last.time = GetTime()
		Told()
		return
	end
	for i = #U.steps, U.at + 1, -1 do U.steps[i] = nil end
	step.words, step.what, step.id, step.run, step.time = words, what, id, note.run, GetTime()
	U.steps[#U.steps + 1] = step
	if #U.steps > U.LIMIT then table.remove(U.steps, 1) end
	U.at = #U.steps
	Told()
end

U.waiter = CreateFrame("Frame")
U.waiter:Hide()
U.waiter:SetScript("OnUpdate", Shy.Clocked("hud: a layout step noted", U.Take))

function U.Note(box, what, run)
	if not U.open or U.putting then return end
	local note = U.note or {}
	U.note = note
	if box then
		U.noted[box.id] = true
		note.box = note.box or box
	else
		note.all = true
	end
	if what then note.what, note.run = what, run end
	U.waiter:Show()
end

-- Applies a step's `before` or `after`.
local function Put(side)
	U.putting = true
	local hud = core.db.hud
	for id, saved in pairs(side.hud) do hud[id] = saved and Shy.CopyTable(saved) or nil end
	HUD.Each(function(box)
		if side.hud[box.id] == nil then return end
		HUD.Apply(box)
		Act.Look(box)
		Act.Moved(box)
	end)
	for id, kept in pairs(side.kept) do
		local keeper = U.keepers[id]
		if keeper then
			if type(kept) == "table" then kept = Shy.CopyTable(kept) end
			keeper.put(kept or nil)
		end
	end
	for id, on in pairs(side.switched or {}) do
		local box = HUD.Find(id)
		if box and box.switch and (box.switch.get() == true) ~= on then
			box.switch.set(on)
			HUD.Switched(box)
		end
	end
	U.putting = false
	U.noted, U.note = {}, nil
	U.waiter:Hide()
	U.base = Screen()
	if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
	Told()
end

-- Finishes a step that's still waiting for its frame.
local function Ready()
	if not U.open then return false end
	U.Take()
	return U.open and core.db.hud == U.table
end

function U.Back()
	if not Ready() then return false end
	local step = U.steps[U.at]
	if not step then return false end
	U.at = U.at - 1
	Put(step.before)
	return true
end

function U.Again()
	if not Ready() then return false end
	local step = U.steps[U.at + 1]
	if not step then return false end
	U.at = U.at + 1
	Put(step.after)
	return true
end

function U.Says()
	local back, again = U.steps[U.at], U.steps[U.at + 1]
	return back and back.words or nil, again and again.words or nil
end

-- fn usually clears the history, through Act.ApplyAll. If you're still on the same layout, it's put back.
function U.Whole(words, fn)
	if not U.open then
		fn()
		return
	end
	U.Take()   -- so an earlier change stays a separate step
	local steps, at, base, kept = U.steps, U.at, U.base, U.table
	fn()
	if core.db.hud ~= kept then return end
	U.steps, U.at, U.base, U.table = steps, at, base, kept
	U.noted, U.note = {}, nil
	U.Note(nil, words)
end

function U.Reset()
	if InCombatLockdown() then return false end
	U.Whole(U.WORDS.reset, function()
		HUD.ResetAll()
		local docks = HUD.Docks
		if docks and docks.Reset then docks.Reset() end
		for _, keeper in pairs(U.keepers) do
			if keeper.home then keeper.home() end
		end
	end)
	return true
end

function U.Restart()
	-- A keeper's put() can get here during an undo. Put takes a new snapshot when it's done.
	if U.putting and U.open and core.db.hud == U.table then return end
	U.steps, U.at, U.noted, U.note = {}, 0, {}, nil
	U.waiter:Hide()
	if U.open then
		U.table = core.db.hud
		U.base = Screen()
	else
		U.table, U.base = nil, nil
	end
	Told()
end

function U.Keeper(keeper)
	U.keepers[keeper.id] = keeper
	if U.open then U.Restart() end
end

Shy:On("SHY_HUD_LAYOUT", function(on)
	U.open = on and true or false
	U.Restart()
end)

Shy:On("SHY_HUD_MOVED", function(box)
	if type(box) == "table" and box.id then U.Note(box) end
end)

-- Ctrl+Z undoes. Ctrl+Shift+Z and Ctrl+Y redo.
local Keys = HUD.KeyDown
function HUD.KeyDown(key)
	if IsControlKeyDown() and (key == "Z" or key == "Y") then
		if key == "Y" or IsShiftKeyDown() then U.Again() else U.Back() end
		return true
	end
	return Keys ~= nil and Keys(key) or false
end
