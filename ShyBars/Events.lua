-- One frame listens to the game for every button, so eight bars don't each register the same events.
--
-- Events only mark what changed. Pass redraws it once on the next frame: whole buttons (`dirty`), or one part of
-- every button (`news`). Hidden buttons are skipped and redrawn when they show (`stale`). Range, usability, glows,
-- power and casts update at once instead.
--
--   Events.Add(button)            starts updating a button
--   Events.Remove(button)         stops
--   Events.Refresh(button)        redraws it on the next frame, or every button if nil
--   Events.Part(part)             redraws one part of every button on the next frame (see PARTS)
--   Events.All()                  every button, as a set. Read only.
--   Events.Moved(button)          its action slot changed
--   Events.Wants(button)          turns its range check on or off to match its settings
--   Events.Flashing(button, on)   starts or stops its blink (auto-attack, auto-shot)
--   Events.Grid()                 true while empty slots should show: dragging something, or in Quick Keybind mode
--   Events.Binding(on)            Quick Keybind mode turned on or off
--   Events.S[button]              its state: action, checks (range checked), seen, flashing. Read only.
--   Events.glows                  spell IDs the game is highlighting, as a set. Read only.
--   Events.Pass(elapsed)          one frame's redraw. Returns true while a button blinks.

local ADDON, ns = ...

local Events = {}
ns.Events = Events

-- Seconds lit, then as long dark.
local FLASH = { half = Shy.Skin.BUTTON.blink }

local S = {}
Events.S = S
-- bySlot: action slot -> its buttons. checking: action slot -> how many of our buttons need its range.
local all, bySlot, checking = {}, {}, {}
local dirty, stale, flashing = {}, {}, {}
local news = {}
local glows = {}
Events.glows = glows
local grid = false
local binding = false   -- Quick Keybind mode is on
local clock = 0
local driver

local hub = CreateFrame("Frame")

local function Wake()
	if driver then driver:Wake() end
end

local function Has(action)
	if action == nil then return false end
	local has = C_ActionBar.HasAction(action)
	if issecretvalue(has) then return true end
	return has == true
end

---------------------------------------------------------------------------
-- Buttons by slot
---------------------------------------------------------------------------

local function Index(button, action)
	local st = S[button]
	if st.action ~= nil and bySlot[st.action] then bySlot[st.action][button] = nil end
	st.action = action
	if action ~= nil then
		local set = bySlot[action]
		if not set then
			set = {}
			bySlot[action] = set
		end
		set[button] = true
	end
end

-- The range check is per slot, so it stays on until the last button using it stops.
local function Check(slot, on)
	local n = (checking[slot] or 0) + (on and 1 or -1)
	if n <= 0 then
		checking[slot] = nil
		if not on then C_ActionBar.EnableActionRangeCheck(slot, false) end
		return
	end
	checking[slot] = n
	if on and n == 1 then C_ActionBar.EnableActionRangeCheck(slot, true) end
end

local function SetChecks(button, on)
	local st = S[button]
	if st.checks == on then return end
	if st.checks then Check(st.checkSlot, false) end
	st.checks = on
	st.checkSlot = on and st.action or nil
	if on then Check(st.action, true) end
end

function Events.Wants(button)
	local st = S[button]
	if not st then return end
	local wants = st.seen and st.action ~= nil and ns.Button.Ranged(button) and Has(st.action)
	-- The slot changed, so stop checking the old one first.
	if st.checks and st.checkSlot ~= st.action then SetChecks(button, false) end
	SetChecks(button, wants and true or false)
end

---------------------------------------------------------------------------
-- Redrawing
---------------------------------------------------------------------------

local fresh = {}       -- fully redrawn this pass, so its parts can be skipped

local function Draw(button)
	dirty[button] = nil
	if not S[button].seen then
		stale[button] = true
		return
	end
	stale[button] = nil
	fresh[button] = true
	ns.Button.Draw(button)
	Events.Wants(button)
end

-- "lost" is loss of control, "fit" the heal strip.
local PARTS = { "icon", "cooldown", "lost", "state", "count", "usable", "keys", "equipped", "fit" }

local function Parts()
	local any = false
	for _, part in ipairs(PARTS) do
		if news[part] then any = true end
	end
	if not any then return end
	for button in pairs(all) do
		local st = S[button]
		if not st.seen then
			stale[button] = true
		elseif not fresh[button] then
			for _, part in ipairs(PARTS) do
				if news[part] then ns.Button.Part(button, part) end
			end
		end
	end
	for _, part in ipairs(PARTS) do news[part] = nil end
end

local function Blink(elapsed)
	if next(flashing) == nil then
		clock = 0
		return false
	end
	clock = (clock + elapsed) % (2 * FLASH.half)
	local lit = clock < FLASH.half
	for button in pairs(flashing) do ns.Button.Blink(button, lit) end
	return true
end

local function Pass(elapsed)
	-- Not a pairs loop: drawing a button can mark others.
	local button = next(dirty)
	while button do
		Draw(button)
		button = next(dirty)
	end
	Parts()
	if next(fresh) then wipe(fresh) end
	return Blink(elapsed or 0)
end
Events.Pass = Pass

driver = Shy.Driver(hub, "ShyBars: buttons", Pass)

---------------------------------------------------------------------------
-- Game events
---------------------------------------------------------------------------

local function Slot(slot)
	local set = bySlot[slot]
	if not set then return end
	for button in pairs(set) do dirty[button] = true end
	Wake()
end

local function Every()
	for button in pairs(all) do dirty[button] = true end
	Wake()
end

local function Part(part)
	news[part] = true
	Wake()
end
Events.Part = Part

-- A macro changed. Redraws buttons that hold one, or whose action isn't known yet.
local function Macros()
	for button in pairs(all) do
		local p = ns.Button.Parts(button)
		if not p or p.has == nil or p.kind == "macro" or (p.has and p.kind == nil) then dirty[button] = true end
	end
	Wake()
end

local function Lost(unit)
	if unit ~= "player" then return end
	Part("cooldown")
	Part("lost")
end

local function Ranges(slot, inRange, checksRange)
	local set = bySlot[slot]
	if not set then return end
	for button in pairs(set) do
		if S[button].seen then ns.Button.Range(button, inRange, checksRange) end
	end
end

local function Usables(changes)
	if type(changes) ~= "table" then return end
	for _, change in ipairs(changes) do
		local set = bySlot[change.slot]
		if set then
			for button in pairs(set) do
				if S[button].seen then ns.Button.Usable(button, change.usable, change.noMana) end
			end
		end
	end
end

local function Glow(spell, on)
	if spell == nil or issecretvalue(spell) then return end
	glows[spell] = on or nil
	for button in pairs(all) do
		if S[button].seen and ns.Button.Holds(button, spell) then ns.Button.Glow(button, on) end
	end
end

local ON = {
	PLAYER_ENTERING_WORLD = Every,
	-- Buttons whose slot changes with the form are redrawn by Events.Moved. The rest only need these two.
	UPDATE_SHAPESHIFT_FORM = function()
		Part("icon")
		Part("state")
	end,
	SPELL_UPDATE_ICON = Every,
	UPDATE_MACROS = Macros,
	ACTIONBAR_SLOT_CHANGED = function(slot)
		if slot == 0 or slot == nil then Every() else Slot(slot) end
	end,
	ACTIONBAR_UPDATE_COOLDOWN = function() Part("cooldown") end,
	LOSS_OF_CONTROL_ADDED = Lost,
	LOSS_OF_CONTROL_UPDATE = Lost,
	SPELL_UPDATE_CHARGES = function()
		Part("count")
		Part("cooldown")
	end,
	ACTIONBAR_UPDATE_STATE = function() Part("state") end,
	TRADE_SKILL_SHOW = function() Part("state") end,
	TRADE_SKILL_CLOSE = function() Part("state") end,
	PLAYER_ENTER_COMBAT = function() Part("state") end,
	PLAYER_LEAVE_COMBAT = function() Part("state") end,
	START_AUTOREPEAT_SPELL = function() Part("state") end,
	STOP_AUTOREPEAT_SPELL = function() Part("state") end,
	COMPANION_UPDATE = function() Part("state") end,
	PLAYER_MOUNT_DISPLAY_CHANGED = function() Part("usable") end,
	UNIT_INVENTORY_CHANGED = function(unit)
		if unit ~= "player" then return end
		Part("count")
		Part("equipped")
	end,
	BAG_UPDATE_DELAYED = function() Part("count") end,
	PLAYER_EQUIPMENT_CHANGED = function() Part("equipped") end,
	UPDATE_BINDINGS = function() Part("keys") end,
	ACTION_RANGE_CHECK_UPDATE = Ranges,
	ACTION_USABLE_CHANGED = Usables,
	SPELL_ACTIVATION_OVERLAY_GLOW_SHOW = function(spell) Glow(spell, true) end,
	SPELL_ACTIVATION_OVERLAY_GLOW_HIDE = function(spell) Glow(spell, false) end,
	ACTIONBAR_SHOWGRID = function()
		grid = true
		Part("usable")
	end,
	ACTIONBAR_HIDEGRID = function()
		grid = false
		Part("usable")
	end,
	CVAR_UPDATE = function(name)
		if name == "ActionButtonUseKeyDown" then ns.Button.KeyDown() end
	end,
	SPELL_FLYOUT_UPDATE = function() ns.Button.Flyouts() end,
}

-- The game put a new spell on a bar, or on a flyout there.
local function Pushed(spell, slot)
	ns.Button.Pushed(spell, slot)
	if slot ~= nil and not issecretvalue(slot) then Slot(slot) end
end
ON.SPELL_PUSHED_TO_ACTIONBAR = Pushed
ON.SPELL_PUSHED_TO_FLYOUT_ON_ACTIONBAR = Pushed

-- Unit events registered for the player only.
local MINE = { UNIT_POWER_FREQUENT = true }

ON.UNIT_POWER_FREQUENT = function()
	if ns.Button.Shorts() then ns.Button.Power() end
end

for event, what in pairs({
	UNIT_SPELLCAST_START = "start", UNIT_SPELLCAST_CHANNEL_START = "channel",
	UNIT_SPELLCAST_STOP = "stop", UNIT_SPELLCAST_SUCCEEDED = "stop",
	UNIT_SPELLCAST_CHANNEL_STOP = "channelStop", UNIT_SPELLCAST_INTERRUPTED = "cut",
}) do
	MINE[event] = true
	ON[event] = function(_, _, spell) ns.Button.Cast(what, spell) end
end

for event in pairs(ON) do
	if MINE[event] then hub:RegisterUnitEvent(event, "player") else hub:RegisterEvent(event) end
end
hub:SetScript("OnEvent", Shy.Clocked("ShyBars: button events", function(_, event, ...)
	ON[event](...)
end))
Shy.Entered(hub)
-- You learned or lost a spell. Costs can change too, so redraw everything.
Shy:On("SHY_SPELLS", Shy.Clocked("ShyBars: spells changed", function()
	ns.Button.Flyouts()
	Every()
end))

---------------------------------------------------------------------------
-- Adding and removing buttons
---------------------------------------------------------------------------

local function Shown(button)
	local st = S[button]
	if not st or st.seen then return end
	st.seen = true
	if stale[button] then
		dirty[button] = true
		Wake()
	end
	Events.Wants(button)
end

local function Hidden(button)
	local st = S[button]
	if not st or not st.seen then return end
	st.seen = false
	SetChecks(button, false)
	flashing[button], st.flashing = nil, false
	stale[button] = true
end

function Events.Add(button)
	if S[button] then return end
	local visible = button:IsVisible()
	S[button] = { seen = not issecretvalue(visible) and visible == true }
	all[button] = true
	button:HookScript("OnShow", Shown)
	button:HookScript("OnHide", Hidden)
	local action = button:GetAttribute("action")
	if action ~= nil then Index(button, action) end
	dirty[button] = true
	Wake()
end

function Events.Remove(button)
	local st = S[button]
	if not st then return end
	SetChecks(button, false)
	ns.Button.Release(button)
	Index(button, nil)
	all[button], dirty[button], stale[button], flashing[button] = nil, nil, nil, nil
	S[button] = nil
end

function Events.Moved(button)
	local st = S[button]
	if not st then return end
	local action = button:GetAttribute("action")
	if action == st.action then return end
	Index(button, action)
	Events.Wants(button)
	dirty[button] = true
	Wake()
end

function Events.Refresh(button)
	if button == nil then return Every() end
	local st = S[button]
	if not st then return end
	if not st.seen then
		stale[button] = true
		return
	end
	dirty[button] = true
	Wake()
end

function Events.All() return all end

function Events.Flashing(button, on)
	local st = S[button]
	if not st then return end
	on = on and st.seen or false
	st.flashing = on
	if on then
		if not flashing[button] then
			flashing[button] = true
			Wake()
		end
	elseif flashing[button] then
		flashing[button] = nil
	end
end

function Events.Grid() return grid or binding end

function Events.Binding(on)
	on = on and true or false
	if binding == on then return end
	binding = on
	Events.Part("usable")
end

function Events.Glows(spell) return glows[spell] == true end
