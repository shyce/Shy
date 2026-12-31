-- Action bars that replace the game's. Bar N uses the same slots and key binds as the game's bar N.
--
-- The buttons are secure, so addon code can't move, size, show or bind them in combat. Such changes go through
-- ns.Safe, which waits for combat to end. What has to change in combat (pages, vehicles, flyouts) runs in secure
-- snippets.
--
-- The game's bars are hidden (Retire.lua), and only a reload brings them back. Turn ours off and they stay up until
-- that reload, so you're never without bars.
--
--   T:IsOn()          whether the addon is on
--   ns.Stand()        on, or off but waiting for the reload
--   ns.Up()           the same, and not in gamepad mode
--   ns.Safe(key, fn)  runs fn now, or after combat. A second call with the same key replaces the first. Returns true
--                     if it ran now.
--   ns.Waiting(key)   whether that key is waiting for combat to end
--
-- Files:
--   Slots.lua      the action slots and binding command of each bar
--   Events.lua     listens to the game and tells buttons what to redraw
--   Button.lua     one button: its look, clicks, drags and flyouts
--   Bar.lua        a bar and its grid, and the list other addons read (Shy.Bars)
--   Paging.lua     which page a bar shows, and right-click self-cast
--   Override.lua   vehicle and possess pages, and the leave button
--   Pager.lua      the main bar's page arrows
--   Retire.lua     hides the game's bars
--   Keys.lua       points the game's key binds at our buttons
--   Stack.lua      keeps room for the game's experience bar between the main bar and what is over it
--   Import.lua     copies the game's bars the first time
--   Follow.lua     keeps the same bars on as the game's settings
--   Options.lua    settings

local ADDON, ns = ...

-- foot: gap under the main bar. side: gap beside the right-hand bars.
local K = { size = Shy.Slot.SIZES.button, spacing = 2, foot = 16, side = 4 }
ns.K = K

local IDS = { "bar1", "bar2", "bar3", "bar4", "bar5", "bar6", "bar7", "bar8" }
ns.IDS = IDS

-- Used when the game's bars can't be imported: 1 to 3 in rows at the bottom, the rest off. Bars 4 and 5 are columns
-- on the right.
local function Defaults()
	local bars = {}
	local step = K.size + K.spacing
	for i, id in ipairs(IDS) do
		local column = i == 4 or i == 5
		local point
		if column then
			point = { "RIGHT", "RIGHT", -(K.side + (i - 4) * step), 0 }
		else
			local row = i <= 3 and i - 1 or i - 3
			point = { "BOTTOM", "BOTTOM", 0, K.foot + row * step }
		end
		bars[id] = {
			on = i <= 3,
			buttons = NUM_ACTIONBAR_BUTTONS,
			columns = column and 1 or NUM_ACTIONBAR_BUTTONS,
			size = K.size,
			padding = 0,
			spacing = K.spacing,
			grow = "rightdown",
			stagger = 0,
			through = false,
			point = point,   -- box point, screen point, x, y
			-- As in the game, only the main bar changes page. shift, ctrl and alt are page numbers, 0 for none.
			forms = i == 1,
			switch = i == 1,
			override = i == 1,
			shift = 0,
			ctrl = 0,
			alt = 0,
			selfcast = false,
			empty = "show",
		}
		if i == 1 then bars[id].pager = true end
	end
	return bars
end

local T = Shy:NewAddon(ADDON, {
	suffix = "Bars",
	category = "interface",
	rest = { on = false },   -- set when the addon is turned off
	icon = "Interface\\AddOns\\ShyBars\\Media\\ShyBars",
	smallIcon = "Interface\\AddOns\\ShyBars\\Media\\ShyBarsSmall",
	savedVariables = "ShyBarsDB",
	share = { settings = "on keys macros counts numbers range leave gloss frames active afford affordColor fit casts tips bars",
		mine = "imported unread followed room" },
	defaults = {
		on = true,
		imported = false,   -- the game's bars were copied
		unread = false,     -- why to copy them again: "hidden" (one couldn't be read) or "setup" (setup wasn't finished)
		followed = {},      -- [character's GUID] = true: the game's bar settings match ours (Follow.lua)
		leave = true,       -- the leave vehicle button
		keys = true,
		macros = true,
		counts = true,
		numbers = true,
		range = "icon",     -- turns red out of range: "icon" (and the key), "key" or "off"
		gloss = true,
		frames = "auto",    -- "slim", "full" or "auto": full with one of our layouts, else slim
		active = "gold",    -- queued, casting or repeating: "gold" or "light"
		afford = "fill",    -- not enough power: "fill" (the icon), "bar" (under it) or "off" (the game's blue)
		affordColor = "theme",
		fit = true,         -- shows how much of a heal would be wasted
		casts = true,       -- the button fills as you cast
		tips = "always",    -- tooltips: "always", "calm" (out of combat) or "never"
		bars = Defaults(),
	},
})
ns.T = T

function T:IsOn()
	return self.db ~= nil and self.db.on == true and not self.asleep
end

function ns.Stand()
	return T:IsOn() or (T.db ~= nil and ns.Retire.Any())
end

-- In gamepad mode the game shows its gamepad bars instead.
function ns.Up()
	return ns.Stand() and not InputUtil.IsGamepadUIEnabled()
end

---------------------------------------------------------------------------
-- Waiting for combat to end
---------------------------------------------------------------------------

local queued, order = {}, {}
local fight = CreateFrame("Frame")

function ns.Safe(key, fn)
	if not InCombatLockdown() then
		if queued[key] then queued[key] = nil end
		fn()
		return true
	end
	if not queued[key] then order[#order + 1] = key end
	queued[key] = fn
	fight:RegisterEvent("PLAYER_REGEN_ENABLED")
	return false
end

function ns.Waiting(key)
	return queued[key] ~= nil
end

fight:SetScript("OnEvent", Shy.Clocked("ShyBars: after a fight", function(self)
	self:UnregisterEvent("PLAYER_REGEN_ENABLED")
	local keys = order
	order = {}
	for _, key in ipairs(keys) do
		local fn = queued[key]
		queued[key] = nil
		if fn then
			local ok, err = pcall(fn)
			if not ok then geterrorhandler()(err) end
		end
	end
end))

---------------------------------------------------------------------------
-- On and off
---------------------------------------------------------------------------

-- Applies every setting. Turning off asks for the reload if the game's bars are hidden.
function T:Apply()
	if not self.db then return end
	if self:IsOn() then
		if not self.db.imported then ns.Import.Run(ns.Import.again) end
		ns.Retire.Hold()
		ns.Follow.Send()
		ns.Bar.Build()
	else
		ns.Retire.Back()
	end
	ns.Bar.Provide()
	ns.Bar.ApplyAll()
	ns.Stack.Apply()
	ns.Override.Apply()
	local main = ns.Bar.Get("bar1")
	-- Laying out the main bar already applied its arrows, unless that's waiting for combat to end.
	if ns.Pager and not (main and not main.pending) then ns.Pager.Apply() end
	ns.Keys.Bind()
end

-- Converts older settings. "Empty buttons" was one choice for every bar, and the lock and pickup key were ours, not
-- the game's.
local function Migrate(db)
	db.lock = nil
	if db.empty == "hide" then
		for _, set in pairs(db.bars) do set.empty = "hide" end
	end
	db.empty, db.pickup = nil, nil
	-- The page arrows were once a word instead of true or false.
	local main = db.bars.bar1
	if main and type(main.pager) == "string" then main.pager = main.pager ~= "never" end
end

function T:OnLogin()
	Migrate(self.db)
	ns.Import.Mend()
	local on = self:IsOn()
	if on then self:Apply() end
	ns.Keys.Start(on)
	-- The game's bars aren't laid out until the loading screen ends.
	Shy.AfterLoading(ns.Import.Again)
	Shy.AfterLoading(ns.Follow.Start)
end

function T:OnSleep()
	self:Apply()
end

-- The game's bar settings may have changed since.
function T:OnWake()
	ns.Follow.Start()
end

-- After going back to the game's UI, the next setup copies the game's bars again.
if Shy.Leave then
	Shy.Leave.Part({ id = "bars", order = 11, title = Shy.Leave.PLACES,
		has = function() return T.db ~= nil and T.db.imported == true end,
		back = function() T.db.imported = false end })
end

-- Fires when gamepad mode turns on or off.
local pad = CreateFrame("Frame")
pad:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
pad:SetScript("OnEvent", Shy.Clocked("ShyBars: gamepad mode", function()
	if not T.db then return end
	ns.Bar.ApplyAll()
	ns.Override.Apply()
	if ns.Pager then ns.Pager.Apply() end
	ns.Keys.Bind()
end))

---------------------------------------------------------------------------
-- The game's switches for bars 2 to 8
---------------------------------------------------------------------------

-- Turning a bar on or off in the game's Action Bars options does the same to ours.
local TOGGLES = { "PROXY_SHOW_ACTIONBAR_2", "PROXY_SHOW_ACTIONBAR_3", "PROXY_SHOW_ACTIONBAR_4", "PROXY_SHOW_ACTIONBAR_5",
	"PROXY_SHOW_ACTIONBAR_6", "PROXY_SHOW_ACTIONBAR_7", "PROXY_SHOW_ACTIONBAR_8" }
for i, variable in ipairs(TOGGLES) do
	local id = IDS[i + 1]
	Settings.SetOnValueChangedCallback(variable, Shy.Clocked("ShyBars: the game's bar switch", function(_, _, value)
		if not (T:IsOn() and type(value) == "boolean") then return end
		Shy.Settings.Change("Bars", "bars." .. id .. ".on", value)
	end))
end
