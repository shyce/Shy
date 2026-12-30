-- Shy.Bars: every action bar in one list, and the switches that turn them on.
--
-- Other files read action bars here, not from the game's frames. The list holds the game's bars until a bar addon
-- replaces it (Provide). Reading a game bar never calls its Lua or writes to its table: both would taint it.
--
-- A bar:
--   id        "bar1" (the main bar) to "bar8" as the game numbers them, then "stance", "pet", "possess"
--   kind      "action", "stance", "pet" or "possess"
--   title     name for a list ("Main bar", "Bar 2", "Stance bar")
--   name      the frame's global name
--   rule      id of the bar's "when it shows" rule in Shy.Visible: "game.<name>" for a game bar
--   command   its buttons' binding command without the number ("MULTIACTIONBAR1BUTTON"); nil for the possess bar
--   toggle    index in GetActionBarToggles (bars 2 to 8); nil for the rest
--   frame     nil if the client has none
--   cells     its buttons in order, each { button, index, command, slot }. `slot` is the action slot at the last
--             look; Shy.Bars.Slot reads the current one. The table is refilled in place, so you can keep it.
--   bar:Shown()    IsShown; nil if unknown or secret
--   bar:Visible()  IsVisible; nil if unknown or secret
--   bar:Grid()     across (rows, else columns), number of rows or columns, buttons shown (nil if unknown),
--                  grows right, grows up
--   bar:Hides()    true if Edit Mode's Bar Visible isn't set to Always
--   bar:Extras()   a list of its other clickable buttons (the main bar's page arrows)
--
--   Shy.Bars.List()               every bar, in the order above
--   Shy.Bars.Get(id)              one bar, or nil
--   Shy.Bars.Each(kind, fn)       fn(bar) for every bar of that kind that has a frame; kind nil means all
--   Shy.Bars.ByCommand(command)   bar, n, cell for a binding command ("MULTIACTIONBAR1BUTTON3"), or nil
--   Shy.Bars.ButtonFor(slot)      button, bar, cell holding that action slot, a visible one if there is one; or nil
--   Shy.Bars.Slot(cell)           the cell's current action slot
--   Shy.Bars.On(id)               whether a bar is turned on. Counts a switch the server hasn't confirmed yet.
--                                 Always true for a bar with no switch.
--   Shy.Bars.Stands(id)           whether to leave room for it: turned on, and not in gamepad mode, which has no
--                                 keyboard bars. True for a bar hidden for a moment, as in a vehicle.
--   Shy.Bars.GameOn(id)           On for the game's bar, even while a bar addon provides the list
--   Shy.Bars.Switches()           { bar2 = on, ..., bar8 = on }, a new table
--   Shy.Bars.FromSwitches(list)   the same table made from { GetActionBarToggles() }
--   Shy.Bars.Want(set, opts)      turns bars on or off: set = { bar2 = true, bar4 = false }. Bars left out don't
--                                 change. opts.by: a name for who asks, passed on in SHY_BARS. opts.done(ok): called
--                                 when the switch is through; ok is false if the server never confirmed it.
--                                 Returns false if it has to wait for combat to end, else true.
--   Shy.Bars.Switch(set, opts)    Want for the game's bars, even while a bar addon provides the list. When opts.done
--                                 runs, the game has shown the bars and given them their places.
--   Shy.Bars.Touch()              checks for changes next frame
--   Shy.Bars.Flush()              runs that check now, if one is due
--   Shy.Bars.Provide(impl)        replaces the list: impl.List() returns the bars. Optional: impl.Slot(cell),
--                                 impl.On(id), impl.Want(set, opts). Slot and On return nil for one of the game's
--                                 bars, which is then read from the game. Provide(nil) goes back to the game's bars.
--   Shy.Bars.Provided()           the current impl, or nil
--   Shy.Bars.Game()               the game's bars, even while a bar addon provides the list
--   Shy.Bars.Standing(fn)         set by a bar addon: fn(id) returns the frame now shown in place of that game bar, or
--                                 nil. Separate from Provide: turned off, its bars stay up until the next reload.
--   Shy.Bars.StandIn(id)          that frame, or nil
--
-- Fires "SHY_BARS" (what) at most once a frame when something changed: what.list (the list), what.shown, what.grid,
-- what.slots (a page turned), what.switched ({ [by] = true }). The table is reused, so don't keep it.

local Shy = Shy

local Bars = {}
Shy.Bars = Bars

-- The server confirms a switch: checked every `wait` seconds, up to `tries` times, then the bars are shown anyway.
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

local impl              -- see Provide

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

-- Finds a bar's frame, and lists its buttons again if the frame is new.
local function Resolve(bar)
	local frame = rawget(_G, bar.name)
	if frame == bar.frame then return end
	bar.frame = frame
	local cells, extras = bar.cells, bar.extras
	wipe(cells)
	wipe(extras)
	local buttons = type(frame) == "table" and frame.actionButtons
	if type(buttons) == "table" then
		-- Stance, pet and possess buttons have no action slot. Their index is used instead (GameSlot).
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
-- Finding what changed
---------------------------------------------------------------------------

local what, switched = {}, {}
local seen = setmetatable({}, { __mode = "k" })   -- bar -> its state at the last look
local due = false

local Touch

local function Mark(key, quiet)
	if not quiet then what[key] = true end
end

-- Compares every bar with the last look. `quiet` records without reporting, for the first one.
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

-- Swapped with `what` and `switched` before firing, so what a listener changes goes into the next SHY_BARS.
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

-- The timer still runs next frame and finds nothing to report.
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

local pending   -- sent, not confirmed yet: { on = all seven switches, tries, by = { [by] = true }, done = { fn } }
local queued    -- asked for in combat: { set, by, done }
local owed = false   -- call Show after combat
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

-- False while the minimap's bottom edge is below the menu bar's top edge, which can happen for a moment while a layout
-- changes. Blizzard scales the side bars to the height between the two (UpdateRightActionBarPositions), and SetScale
-- errors at 0 or less. An edge is nil while its frame has no position.
local function SideRoom()
	local top = EditModeManagerFrame:GetRightActionBarTopLimit()
	local foot = EditModeManagerFrame:GetRightActionBarBottomLimit()
	if type(top) ~= "number" or type(foot) ~= "number" or issecretvalue(top) or issecretvalue(foot) then return true end
	return top > foot
end

-- Makes the game show the bars that are turned on. Calling MultiActionBar_Update from an addon would taint the bars'
-- fields (snappedToFrame, isShownExternal), and the game then can't move its bars in combat. ActionBarController calls
-- it untainted on ACTIONBAR_PAGE_CHANGED, so this turns the page and turns it back. The event is synchronous: the bars
-- have their places when this returns. In gamepad mode the controller does nothing until the keyboard bars return.
local function TurnPage()
	local page = C_ActionBar.GetActionBarPage()
	C_ActionBar.SetActionBarPage(page == 1 and 2 or 1)
	C_ActionBar.SetActionBarPage(page)
end

-- SetActionBarToggles doesn't show the bars. In combat this waits for the end of the fight, and without room for the
-- side bars it tries again every K.wait seconds, up to K.tries times.
local waits = 0
local function Show()
	if InCombatLockdown() then
		owed = true
		fight:RegisterEvent("PLAYER_REGEN_ENABLED")
	elseif waits < K.tries and not SideRoom() then
		waits = waits + 1
		C_Timer.After(K.wait, Show)
	else
		waits = 0
		Call(TurnPage)
	end
end

local function Finish(ok)
	local p = pending
	pending = nil
	Show()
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

-- set: { [id] = on }, by: { [name] = true }, done: a list of functions.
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
	if impl and impl.Want then
		switched[opts.by or K.by] = true
		Touch()
		return impl.Want(set, opts)
	end
	return Bars.Switch(set, opts)
end

function Bars.Switch(set, opts)
	opts = opts or NONE
	local by = opts.by or K.by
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
-- When to look
---------------------------------------------------------------------------

-- Events only, no scripts on the game's bars: the game can't show or hide a protected frame in combat while it has
-- an addon's script. The combat events are for Edit Mode's Bar Visible. A slot's contents changing isn't a change.
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
	"UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_POSSESS_BAR", "UPDATE_SHAPESHIFT_FORMS",
	"PET_BAR_UPDATE", "EDIT_MODE_LAYOUTS_UPDATED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
	events:RegisterEvent(event)
end
events:SetScript("OnEvent", function() Touch() end)
-- A bar turned on in the game's settings.
hooksecurefunc("MultiActionBar_Update", function() Touch() end)

Look(true)
