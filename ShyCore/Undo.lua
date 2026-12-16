-- Shy.HUD.Undo: what you did while arranging the screen, taken back a step at a time.
--
-- A step is one thing you did to a piece: a move, a size, a dock, a pull off its host, a dock's kind, a group's
-- housing or backgrounds, a match, a typed number, a lock, a reset, its On; and Reset and Revert, each one step for the whole
-- screen. Each piece's place, size and dock record (host, side, level, kind, housing, backgrounds) is its entry in
-- ShyCoreDB.hud, so a step is those entries as they stood before and after, for the pieces it touched: the one
-- snapshot every step, Reset and Revert go through. Taking one back puts the entries back and places the pieces
-- again; the housings are laid again from them. Nothing is read while nothing changes: a piece says it changed (the
-- bus's SHY_HUD_MOVED, or Undo.Note), and the step is made on the next frame, once whoever tidies up after a move has.
--
-- The history is the session's alone. It starts as the movers open (layout mode, or Edit Mode with our pieces
-- beside it), holds the last LIMIT steps and is gone as they close. Another layout's table, or every place
-- written at once by an addon (a console layout picked), starts it again: a step from before would put pieces
-- back into a screen that is no longer there.
--
--   Undo.Back() / Undo.Again()     one step back, one step forward again. False with none to take
--   Undo.Says() -> back, again     what each would do, in a few words ("moved Buffs"); nil with none
--   Undo.Reset() -> ok             the layout you're on as its plan starts it: every piece's entry dropped (a window
--                                  keeps where it stands), the plan's docks written again (Shy.HUD.Docks.Reset), each
--                                  keeper with a `home` put there. One step. False in a fight
--   Undo.Note(box, what, run)      a piece changed (nil: any of them may have). what: the words for it ("matched"),
--                                  else read from what changed. run: it carries on from the last step of the same
--                                  kind on the same piece (a key held down: one step, not forty)
--   Undo.Whole(words, fn)          fn changes the whole screen at once (Revert): one step by these words
--   Undo.Keeper{ id, title, take, put, home }   a piece whose place or size is kept somewhere else joins in: take()
--                                  -> what it keeps now (a value or a table), put(kept) puts that back and lays it
--                                  out; home() (optional) puts it where it starts, for Reset
--   Undo.Restart()                 the history begins again from the screen as it stands
-- Bus: "SHY_HUD_UNDO" whenever what Says() would answer may have changed.

local Shy = Shy
local HUD = Shy.HUD
local core = Shy.core
local Act = HUD.Act

local U = { LIMIT = 50, RUN = 1.2, steps = {}, at = 0, keepers = {}, noted = {} }
HUD.Undo = U
-- A step's words for a change of what a dock or its group wears, by the value it took (false: the plan's again).
U.KIND = { attached = "attached", flyout = "made a flyout of", [false] = "put back the dock of" }
U.HOUSED = { [true] = "housed", [false] = "took the housing off", plan = "put back the housing of" }
U.GROUPS = { joined = "joined the backgrounds of", separate = "split the backgrounds of",
	[false] = "put back the backgrounds of" }
U.WORDS = { reset = "reset the layout", reverted = "reverted" }

-- A piece's entry with nothing in it is no entry.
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

-- Windows are never arranged here: a window you moved meanwhile stays where you put it.
local function Arranged(id)
	local box = HUD.Find(id)
	return not (box and box.window)
end

-- What a step holds of the screen: the pieces' entries, what each keeper keeps, and each switch (a piece's On, kept
-- by its own addon).
U.KINDS = { "hud", "kept", "switched" }

-- The screen as it stands: every piece's entry, what each keeper keeps, and whether each piece with a switch is on.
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

-- What differs between two screens, for the pieces in `only` (nil: all of them): the entries either side
-- ({ [id] = entry or false }), or nil where nothing does.
local function Differs(from, to, only)
	local step
	local function Look(kind, id)
		if only and not only[id] then return end
		-- (A switch is a step only for the piece switched by hand: a whole layout's step leaves the switches to it.)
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

-- What happened to one piece, from its entry before and after.
local function Read(id, a, b)
	a, b = a or {}, b or {}
	-- (A piece made to dock is docked with no entry at all: free is what its entry says.)
	local box = HUD.Find(id)
	local made = box ~= nil and box.dock ~= nil and box.dock.to ~= nil
	local docked = function(e) return e.dock ~= false and (made or e.dockTo ~= nil or e.dock ~= nil) end
	if docked(b) and not (docked(a) and a.dockTo == b.dockTo and a.dock == b.dock) then return "docked" end
	if docked(a) and not docked(b) then return "freed" end
	-- (What its dock and its group wear: Housings.lua's kind, housed and groups.)
	if a.kind ~= b.kind then return U.KIND[b.kind or false] or "changed" end
	if a.housed ~= b.housed then return U.HOUSED[b.housed == nil and "plan" or b.housed] or "changed" end
	if a.groups ~= b.groups then return U.GROUPS[b.groups or false] or "changed" end
	-- (A piece's first move keeps the scale it already has: no size of yours. Ours stand at the scale their addon
	-- gave them, the game's at their home's.)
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

-- The words for a step: what was done, and to which piece (the one that said it changed, where one did).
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

-- The steps noted since the last frame become one step of the history. Only the pieces that said they changed are
-- read: what an addon moved by itself meanwhile is the screen's, not yours to take back.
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
	-- (A key held down, nudge after nudge: the step it began carries on.)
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

-- One side of a step put on the screen: the entries, then each piece placed again and told.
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

-- fn changes the whole screen at once, and that is one step by these words. Every place put back at once starts the
-- history again (Act.ApplyAll); on the same layout's table the history is kept and the change joins it.
function U.Whole(words, fn)
	if not U.open then
		fn()
		return
	end
	-- (A step noted before it stays a step of its own.)
	U.Take()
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
	-- (A step put back that lays every piece again, a console's keeper, keeps the history: Put reads the screen after.)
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

-- A piece let go of, sized, docked, sent home.
Shy:On("SHY_HUD_MOVED", function(box)
	if type(box) == "table" and box.id then U.Note(box) end
end)
-- (A piece switched on or off by its panel's On is noted there: a layout that switches pieces as it goes on is no
-- step of yours.)

-- Ctrl+Z takes a step back; Ctrl+Shift+Z or Ctrl+Y takes it again.
local Keys = HUD.KeyDown
function HUD.KeyDown(key)
	if IsControlKeyDown() and (key == "Z" or key == "Y") then
		if key == "Y" or IsShiftKeyDown() then U.Again() else U.Back() end
		return true
	end
	return Keys ~= nil and Keys(key) or false
end
