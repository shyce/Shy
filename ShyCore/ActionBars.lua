-- Shy.Bars: the one list of the action bars, and the one owner of which of them are on.
--
-- The family reads action bars here, never the game's bars by name. Until a bar addon of ours fills the list
-- (Provide), it is read off the game's own bars: their fields and read-only calls only. Nothing here calls a bar's
-- Lua or writes into a game frame's table.
--
-- A bar:
--   id        "bar1" (the main bar) to "bar8" in the game's numbering, then "stance", "pet", "possess"
--   kind      "action", "stance", "pet" or "possess"
--   title     its name in a list ("Main bar", "Bar 2", "Stance bar")
--   name      its frame's global name
--   rule      the id of the "when it shows" rule it wears (Shy.Visible): "game.<name>" for a game bar. What is kept
--             for a bar elsewhere is keyed by its id, or by this
--   command   the binding command of its buttons without the number ("MULTIACTIONBAR1BUTTON"); nil for the possess bar
--   toggle    its place in the game's seven switches (bars 2 to 8); nil for the rest
--   frame     its frame; nil while the client has none
--   cells     its buttons in order, each { button, index, command, slot }; slot is the action slot it held when last
--             looked at (Shy.Bars.Slot reads it now). Kept as one table: a list taken from a bar stays its own.
--   bar:Shown()    whether it shows (IsShown); nil while unknown or secret
--   bar:Visible()  whether it is on the screen (IsVisible); nil while unknown or secret
--   bar:Grid()     across, lines, showable, right, up: rows across (else columns down), how many, the buttons it
--                  shows (nil: unknown), and whether it grows to the right and up
--   bar:Hides()    true when Edit Mode's own Bar Visible hides it at times
--   bar:Extras()   other buttons of it that take the mouse (the main bar's page arrows), a list
--
--   Shy.Bars.List()               every bar, in the order above
--   Shy.Bars.Get(id)              one bar
--   Shy.Bars.Each(kind, fn)       fn(bar) for every bar of a kind (nil: any) the client has a frame for
--   Shy.Bars.ByCommand(command)   bar, n, cell for a binding command ("MULTIACTIONBAR1BUTTON3"); nil for none
--   Shy.Bars.ButtonFor(slot)      button, bar, cell showing action slot `slot` now (one on the screen first)
--   Shy.Bars.Slot(cell)           the action slot a cell holds now
--   Shy.Bars.On(id)               whether a bar's switch is on; one asked for counts before the game says so. A bar
--                                 with no switch is always on.
--   Shy.Bars.Stands(id)           whether others make room for it: on, and not in gamepad mode, where the game shows no
--                                 keyboard bar. One hidden for a moment (a vehicle) still counts.
--   Shy.Bars.GameOn(id)           the same for the game's own switch, whoever fills the list
--   Shy.Bars.Switches()           { bar2 = on, ..., bar8 = on }, a new table
--   Shy.Bars.FromSwitches(list)   the same from the game's seven switches in order ({ GetActionBarToggles() })
--   Shy.Bars.Want(set, opts)      switches bars: set = { bar2 = true, bar4 = false, ... }, the rest as they are.
--                                 opts.by: who asks (SHY_BARS says it); opts.done(ok): runs once the game shows them
--                                 (ok false: it never said so, and they were shown anyway). In a fight it waits for
--                                 the fight's end.  -> true, or false while it waits
--   Shy.Bars.Touch()              something changed: look again next frame
--   Shy.Bars.Flush()              a look due next frame taken now (SHY_BARS said in this call)
--   Shy.Bars.Provide(impl)        a bar addon fills the list: impl.List() -> bars, and optionally impl.Slot(cell),
--                                 impl.On(id), impl.Want(set, opts). Slot and On give nil for a bar or cell not
--                                 theirs (the game's stance bar): it is read as the game's then. nil: the game's
--                                 bars again
--   Shy.Bars.Provided()           the bar addon's impl while one fills the list, else nil
--   Shy.Bars.Game()               the game's own bars, whoever fills the list (read the same way)
--   Shy.Bars.Standing(fn)         a bar addon whose bars stand in for the game's, on or off (off, they stay up until
--                                 the reload brings the game's back): fn(id) -> the frame of its bar `id` while that
--                                 is up, else nil. nil lets go
--   Shy.Bars.StandIn(id)          that frame now; nil for none
--
-- Bus: "SHY_BARS" (what), once a frame at most, when the list changed. what.list: bars came or went; shown; grid;
-- slots: a page turned; switched: who switched bars, { [by] = true }. The table is reused: read it in the call.

local Shy = Shy

local Bars = {}
Shy.Bars = Bars

-- wait: seconds between looks while the game's switches come back from the server; tries: looks before the bars
-- are shown anyway.
local K = { wait = 0.1, tries = 15, by = "shy" }
local NONE = {}

local DEFS = {
	{ id = "bar1", kind = "action", title = "Main bar", name = "MainActionBar", command = "ACTIONBUTTON" },
	{ id = "bar2", kind = "action", title = "Bar 2", name = "MultiBarBottomLeft", command = "MULTIACTIONBAR1BUTTON", toggle = 1 },
	{ id = "bar3", kind = "action", title = "Bar 3", name = "MultiBarBottomRight", command = "MULTIACTIONBAR2BUTTON", toggle = 2 },
	{ id = "bar4", kind = "action", title = "Bar 4", name = "MultiBarRight", command = "MULTIACTIONBAR3BUTTON", toggle = 3 },
	{ id = "bar5", kind = "action", title = "Bar 5", name = "MultiBarLeft", command = "MULTIACTIONBAR4BUTTON", toggle = 4 },
	{ id = "bar6", kind = "action", title = "Bar 6", name = "MultiBar5", command = "MULTIACTIONBAR5BUTTON", toggle = 5 },
	{ id = "bar7", kind = "action", title = "Bar 7", name = "MultiBar6", command = "MULTIACTIONBAR6BUTTON", toggle = 6 },
	{ id = "bar8", kind = "action", title = "Bar 8", name = "MultiBar7", command = "MULTIACTIONBAR7BUTTON", toggle = 7 },
	{ id = "stance", kind = "stance", title = "Stance bar", name = "StanceBar", command = "SHAPESHIFTBUTTON" },
	{ id = "pet", kind = "pet", title = "Pet bar", name = "PetActionBar", command = "BONUSACTIONBUTTON" },
	{ id = "possess", kind = "possess", title = "Possess bar", name = "PossessActionBar" },
}
local SWITCHES = 7
local BY_ID = {}
for _, def in ipairs(DEFS) do BY_ID[def.id] = def end

local impl              -- a bar addon's list, while one fills it

local function Known(v)
	if v == nil or issecretvalue(v) then return nil end
	return v
end

---------------------------------------------------------------------------
-- The game's bars, read
---------------------------------------------------------------------------

local Bar = {}
Bar.__index = Bar
for _, def in ipairs(DEFS) do
	def.cells, def.extras, def.rule = {}, {}, "game." .. def.name
	setmetatable(def, Bar)
end

function Bar:Shown()
	local frame = self.frame
	if not (frame and frame.IsShown) then return nil end
	return Known(frame:IsShown())
end
function Bar:Visible()
	local frame = self.frame
	if not (frame and frame.IsVisible) then return nil end
	return Known(frame:IsVisible())
end
function Bar:Grid()
	local frame = self.frame or NONE
	local lines = type(frame.numRows) == "number" and math.max(1, frame.numRows) or 1
	local showable = type(frame.numButtonsShowable) == "number" and frame.numButtonsShowable or nil
	return frame.isHorizontal == true, lines, showable, frame.addButtonsToRight == true, frame.addButtonsToTop == true
end
function Bar:Hides()
	local visibility = self.frame and self.frame.visibility
	return visibility ~= nil and visibility ~= "Always"
end
function Bar:Extras() return self.extras end

-- A bar's frame as the client has it now, and its buttons. A frame that came or changed is looked at anew.
local function Resolve(bar)
	local frame = rawget(_G, bar.name)
	if frame == bar.frame then return end
	bar.frame = frame
	local cells, extras = bar.cells, bar.extras
	wipe(cells)
	wipe(extras)
	local buttons = type(frame) == "table" and frame.actionButtons
	if type(buttons) == "table" then
		-- (A stance, pet or possess button holds its own place: no action slot of the bars'.)
		local fixed = bar.kind ~= "action"
		for i, button in ipairs(buttons) do
			cells[i] = { button = button, index = i, command = bar.command and bar.command .. i, fixed = fixed }
		end
	end
	local page = type(frame) == "table" and frame.ActionBarPageNumber
	if type(page) == "table" then
		extras[#extras + 1] = page.UpButton
		extras[#extras + 1] = page.DownButton
	end
end

local function Game()
	for _, bar in ipairs(DEFS) do Resolve(bar) end
	return DEFS
end

local function GameSlot(cell)
	if cell.fixed then return cell.index end
	local button = cell.button
	if not button then return nil end
	local action = button.action
	if action == nil or issecretvalue(action) or type(action) ~= "number" then return nil end
	return action
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

function Bars.List()
	if impl then return impl.List() end
	return Game()
end

Bars.Game = Game

function Bars.Provided() return impl end

function Bars.Get(id)
	for _, bar in ipairs(Bars.List()) do
		if bar.id == id then return bar end
	end
	return nil
end

function Bars.Each(kind, fn)
	for _, bar in ipairs(Bars.List()) do
		if bar.frame and (kind == nil or bar.kind == kind) then fn(bar) end
	end
end

function Bars.Slot(cell)
	if impl and impl.Slot then
		local slot = impl.Slot(cell)
		if slot ~= nil then return slot end
	end
	return GameSlot(cell)
end

function Bars.ByCommand(command)
	if type(command) ~= "string" then return nil end
	local prefix, n = command:match("^(.-)(%d+)$")
	if not prefix then return nil end
	n = tonumber(n)
	for _, bar in ipairs(Bars.List()) do
		if bar.command == prefix then return bar, n, bar.cells[n] end
	end
	return nil
end

function Bars.ButtonFor(slot)
	if slot == nil then return nil end
	local first, firstBar, firstCell
	for _, bar in ipairs(Bars.List()) do
		if bar.kind == "action" and bar.frame then
			for _, cell in ipairs(bar.cells) do
				if Bars.Slot(cell) == slot then
					local button = cell.button
					local up = button.IsVisible and button:IsVisible()
					if up and not issecretvalue(up) then return button, bar, cell end
					if not first then first, firstBar, firstCell = button, bar, cell end
				end
			end
		end
	end
	return first, firstBar, firstCell
end

---------------------------------------------------------------------------
-- What changed: looked at once a frame at most
---------------------------------------------------------------------------

local what, switched = {}, {}
local seen = setmetatable({}, { __mode = "k" })   -- bar -> what it was when last looked at
local due = false

local Touch

local function Mark(key, quiet)
	if not quiet then what[key] = true end
end

-- Each bar as it stands, against the last look. quiet: only noted (the first look, as the file loads).
local function Look(quiet)
	for _, bar in ipairs(Bars.List()) do
		local was = seen[bar]
		if not was then
			was = { slots = {} }
			seen[bar] = was
			Mark("list", quiet)
		end
		local shown = bar:Shown()
		if shown ~= nil and shown ~= was.shown then
			was.shown = shown
			Mark("shown", quiet)
		end
		local across, lines, showable, right, up = bar:Grid()
		if across ~= was.across or lines ~= was.lines or showable ~= was.showable or right ~= was.right or up ~= was.up then
			was.across, was.lines, was.showable, was.right, was.up = across, lines, showable, right, up
			Mark("grid", quiet)
		end
		local slots = was.slots
		for i, cell in ipairs(bar.cells) do
			local slot = Bars.Slot(cell)
			cell.slot = slot
			if slot ~= slots[i] then
				slots[i] = slot
				Mark("slots", quiet)
			end
		end
	end
end

-- (What a listener changes as it hears this is said next frame: it goes in the spare tables.)
local spare, spareBy = {}, {}
local function Run()
	due = false
	Look(false)
	if next(switched) then what.switched = switched end
	if not next(what) then return end
	local said, by = what, switched
	what, switched = spare, spareBy
	Shy:Fire("SHY_BARS", said)
	spare, spareBy = wipe(said), wipe(by)
end
local RunClocked = Shy.Clocked("ShyCore bars: a look", Run)

function Touch()
	if due then return end
	due = true
	C_Timer.After(0, RunClocked)
end
Bars.Touch = Touch

-- (The timer still runs next frame and finds nothing left to say.)
function Bars.Flush()
	if due then RunClocked() end
end

function Bars.Provide(given)
	if impl == given then return end
	impl = given
	what.list = true
	Touch()
end

local standing
function Bars.Standing(fn) standing = fn end
function Bars.StandIn(id)
	return standing and standing(id) or nil
end

---------------------------------------------------------------------------
-- Which bars are on
---------------------------------------------------------------------------

local read = {}
local function Read()
	read[1], read[2], read[3], read[4], read[5], read[6], read[7] = GetActionBarToggles()
	for i = 1, SWITCHES do read[i] = read[i] and true or false end
	return read
end

local pending   -- switches sent, until the game has them: { on = the seven, tries, by = { [by] = true }, done = { fn } }
local queued    -- asked for in a fight: { set, by, done }
local owed = false   -- the bars wait for a fight's end to be shown
local ticking = false
local fight = CreateFrame("Frame")

local function Call(fn, ok)
	local fine, err = pcall(fn, ok)
	if not fine then geterrorhandler()(err) end
end

local function Agree(on)
	local now = Read()
	for i = 1, SWITCHES do
		if now[i] ~= on[i] then return false end
	end
	return true
end

-- SetActionBarToggles alone shows no bar: the game shows them from its settings' callback. This goes once ShyBars
-- owns the bars.
local function Show() MultiActionBar_Update() end

local function Finish(ok)
	local p = pending
	pending = nil
	if InCombatLockdown() then
		owed = true
		fight:RegisterEvent("PLAYER_REGEN_ENABLED")
	else
		Show()
	end
	for by in pairs(p.by) do switched[by] = true end
	Touch()
	for _, fn in ipairs(p.done) do Call(fn, ok) end
end

local Check
local function Again()
	ticking = false
	Check()
end
function Check()
	local p = pending
	if not p then return end
	if Agree(p.on) then return Finish(true) end
	if p.tries >= K.tries then return Finish(false) end
	if not ticking then
		ticking = true
		p.tries = p.tries + 1
		C_Timer.After(K.wait, Again)
	end
end

-- set: id -> on; by: a set of who asks; done: a list of fns.
local function Send(set, by, done)
	local base = pending and pending.on or Read()
	local on, differ = {}, false
	for i = 1, SWITCHES do on[i] = base[i] end
	for id, want in pairs(set) do
		local def = BY_ID[id]
		if def and def.toggle then on[def.toggle] = want and true or false end
	end
	for i = 1, SWITCHES do
		if on[i] ~= base[i] then differ = true end
	end
	if not differ then
		if pending then
			for _, fn in ipairs(done) do pending.done[#pending.done + 1] = fn end
		else
			for _, fn in ipairs(done) do Call(fn, true) end
		end
		return true
	end
	SetActionBarToggles(on[1], on[2], on[3], on[4], on[5], on[6], on[7])
	pending = pending or { by = {}, done = {} }
	pending.on, pending.tries = on, 0
	for name in pairs(by) do pending.by[name] = true end
	for _, fn in ipairs(done) do pending.done[#pending.done + 1] = fn end
	Check()
	return true
end

fight:SetScript("OnEvent", Shy.Clocked("ShyCore bars: after a fight", function(self)
	self:UnregisterEvent("PLAYER_REGEN_ENABLED")
	if owed then
		owed = false
		Show()
		Touch()
	end
	local q = queued
	queued = nil
	if q then Send(q.set, q.by, q.done) end
end))

function Bars.Want(set, opts)
	opts = opts or NONE
	local by = opts.by or K.by
	if impl and impl.Want then
		switched[by] = true
		Touch()
		return impl.Want(set, opts)
	end
	if InCombatLockdown() then
		queued = queued or { set = {}, by = {}, done = {} }
		for id, on in pairs(set) do queued.set[id] = on end
		queued.by[by] = true
		if opts.done then queued.done[#queued.done + 1] = opts.done end
		fight:RegisterEvent("PLAYER_REGEN_ENABLED")
		return false
	end
	return Send(set, { [by] = true }, { opts.done })
end

function Bars.GameOn(id)
	local def = BY_ID[id]
	if not (def and def.toggle) then return true end
	if pending then return pending.on[def.toggle] end
	return Read()[def.toggle]
end

function Bars.On(id)
	if impl and impl.On then
		local on = impl.On(id)
		if on ~= nil then return on end
	end
	return Bars.GameOn(id)
end

function Bars.Stands(id)
	return not InputUtil.IsGamepadUIEnabled() and Bars.On(id) == true
end

function Bars.Switches()
	local out = {}
	for _, def in ipairs(DEFS) do
		if def.toggle then out[def.id] = Bars.On(def.id) end
	end
	return out
end

function Bars.FromSwitches(list)
	local out = {}
	for _, def in ipairs(DEFS) do
		if def.toggle then out[def.id] = list[def.toggle] and true or false end
	end
	return out
end

---------------------------------------------------------------------------
-- What tells us
---------------------------------------------------------------------------

-- Pages turn, forms and pets come and go, a vehicle or a possess takes the main bar, Edit Mode lays the bars anew,
-- and a fight starts or ends (Edit Mode's Bar Visible). (Slot contents changing is no change of the list.)
-- No script of ours goes on a game bar: the game refuses to show or hide a protected frame in a fight while it
-- carries one.
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
	"UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_POSSESS_BAR", "UPDATE_SHAPESHIFT_FORMS",
	"PET_BAR_UPDATE", "EDIT_MODE_LAYOUTS_UPDATED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
	events:RegisterEvent(event)
end
events:SetScript("OnEvent", function() Touch() end)
-- (A switch flipped in the game's own settings shows its bar through this.)
hooksecurefunc("MultiActionBar_Update", function() Touch() end)

Look(true)
