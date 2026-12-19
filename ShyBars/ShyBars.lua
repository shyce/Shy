-- ShyBars: action bars of our own. Secure bars of secure buttons, each a piece of the screen (Shy.HUD) that wears
-- the family's "when it shows" rules (Shy.Visible), in the game's numbering so binds, the keys and saved setups match.
-- Registration, defaults, the fight's queue and the switch.
--
--   T:IsOn()          true while our bars are on
--   ns.Stand()        true while ours stand for the game's: on, or off while the game's are still put away (they
--                     come back only by a reload, Retire.lua)
--   ns.Up()           true while they are on the screen: standing, and not in the gamepad's mode
--   ns.Safe(key, fn)  fn() now, or once the fight ends when the game guards protected frames. One fn a key: asked
--                     again in a fight, the last one runs. Returns true when it ran now
--   ns.Waiting(key)   whether a fn waits for the fight's end under that key
--
-- Files: Slots.lua (the address map), Events.lua and Button.lua (a button and the one hub that feeds them), Bar.lua
-- (a bar as a piece, and the family's list of bars), Paging.lua (a bar's pages: forms, modifiers, the page switch,
-- and whom a right-click casts on), Override.lua (vehicles, overrides and possesses, and the leave button),
-- Pager.lua (the main bar's page arrows and number), Retire.lua (the game's bars put away), Keys.lua (the game's
-- binding commands on our buttons), Import.lua (each bar takes the game bar's place the first time), Options.lua
-- (settings).

local ADDON, ns = ...

-- size: the game's own button at 100%. spacing: the game's least icon padding. foot: the main bar's room off the
-- screen's foot. side: a side bar's room off the screen's edge.
local K = { size = Shy.Slot.SIZES.button, spacing = 2, foot = 16, side = 4 }
ns.K = K

local IDS = { "bar1", "bar2", "bar3", "bar4", "bar5", "bar6", "bar7", "bar8" }
ns.IDS = IDS

-- Where each bar stands with nothing imported: three rows over the foot's middle, two columns by the right edge,
-- the rest off. A point is box point, screen point, x, y.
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
			point = point,
			-- Paging as the game's: the main bar turns with forms, the page switch and what you control; the
			-- rest keep their page. A modifier's page is 0 while it has none.
			forms = i == 1,
			switch = i == 1,
			override = i == 1,
			shift = 0,
			ctrl = 0,
			alt = 0,
			selfcast = false,
			empty = "show",
		}
		-- The page arrows and number at the main bar's end, as the game has them.
		if i == 1 then bars[id].pager = true end
	end
	return bars
end

local T = Shy:NewAddon(ADDON, {
	suffix = "Bars",
	category = "interface",
	rest = { on = false },   -- off with no reload: the game's bars as they were
	icon = "Interface\\AddOns\\ShyBars\\Media\\ShyBars",
	smallIcon = "Interface\\AddOns\\ShyBars\\Media\\ShyBarsSmall",
	savedVariables = "ShyBarsDB",
	share = { settings = "on keys macros counts numbers range leave gloss frames active afford affordColor fit casts tips bars",
		mine = "imported unread" },
	defaults = {
		on = true,
		imported = false,   -- each bar took the game bar's place, once
		unread = false,     -- why they are taken again: "hidden" (a game bar couldn't be read), "setup" (not finished yet)
		leave = true,       -- the leave button, while you can get out of what you ride
		keys = true,
		macros = true,
		counts = true,
		numbers = true,
		range = "icon",     -- icon: the picture and the key red; key: the key alone; off
		gloss = true,
		frames = "auto",    -- the slot's frames: slim but in the console (auto), slim, full
		active = "gold",    -- queued, casting or on repeat: the gold frame, or your light and the red blink
		afford = "fill",    -- short of power: the picture fills, a bar under it, or the game's blue (off)
		affordColor = "theme",
		fit = true,         -- the heal fit, while your heals' sizes are known
		casts = true,       -- the button you cast from fills as the cast goes
		tips = "always",    -- tooltips: always, out of a fight (calm), never
		bars = Defaults(),
	},
})
ns.T = T

function T:IsOn()
	return self.db ~= nil and self.db.on == true and not self.asleep
end

-- Turned off with the game's bars put away, ours stay where they are, keys and all, until the reload brings the
-- game's back. Else you would have no bars at all.
function ns.Stand()
	return T:IsOn() or (T.db ~= nil and ns.Retire.Any())
end

-- Our bars on the screen: standing, and not in the game's gamepad mode, where the game shows its gamepad bars and
-- no keyboard bar (MainActionBar_InitializeGamepad). Ours stand down there, keys and all.
function ns.Up()
	return ns.Stand() and not InputUtil.IsGamepadUIEnabled()
end

---------------------------------------------------------------------------
-- What waits for a fight's end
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
-- The switch
---------------------------------------------------------------------------

-- Every bar as its settings say, the game's put away, the family told, and the keys on ours. Off: the reload that
-- brings the game's bars back asked for (Retire.lua). Ours stay up till then (ns.Stand); none put away, they go now
-- and the keys go back with the game's bars.
function T:Apply()
	if not self.db then return end
	if self:IsOn() then
		if not self.db.imported then ns.Import.Run() end
		ns.Retire.Hold()
		ns.Bar.Build()
	else
		ns.Retire.Back()
	end
	ns.Bar.Provide()
	ns.Bar.ApplyAll()
	ns.Override.Apply()
	local main = ns.Bar.Get("bar1")
	if ns.Pager and not (main and not main.pending) then ns.Pager.Apply() end
	ns.Keys.Bind()
end

-- Settings kept by an older build: empty buttons were one choice for every bar, and the pickup key our own. Each bar
-- has its own now, and the pickup key is the game's.
local function Migrate(db)
	db.lock = nil
	if db.empty == "hide" then
		for _, set in pairs(db.bars) do set.empty = "hide" end
	end
	db.empty, db.pickup = nil, nil
	-- (A test build kept the page arrows as a word: on unless it said never.)
	local main = db.bars.bar1
	if main and type(main.pager) == "string" then main.pager = main.pager ~= "never" end
end

function T:OnLogin()
	Migrate(self.db)
	ns.Import.Mend()
	local on = self:IsOn()
	if on then self:Apply() end
	ns.Keys.Start(on)
	-- (The game's bars are laid out by the time the loading screen comes down.)
	Shy.AfterLoading(ns.Import.Again)
end

function T:OnSleep()
	self:Apply()
end

function T:OnWake()
	self:Apply()
end

-- Going back to the game's UI (Shy.Leave): the bars forget they took the game's. Set up again, they take the game's
-- bars as they stand then.
if Shy.Leave then
	Shy.Leave.Part({ id = "bars", order = 11, title = Shy.Leave.PLACES,
		has = function() return T.db ~= nil and T.db.imported == true end,
		back = function() T.db.imported = false end })
end

-- (Into or out of the gamepad's mode: our bars and keys stand down or come back.)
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
-- The game's own switches for bars 2 to 8
---------------------------------------------------------------------------

-- A bar switched on or off in the game's own Action Bars settings: ours follows. (Its proxy setting says so through
-- the game's settings callbacks, which run each in a protected call.)
local TOGGLES = { "PROXY_SHOW_ACTIONBAR_2", "PROXY_SHOW_ACTIONBAR_3", "PROXY_SHOW_ACTIONBAR_4", "PROXY_SHOW_ACTIONBAR_5",
	"PROXY_SHOW_ACTIONBAR_6", "PROXY_SHOW_ACTIONBAR_7", "PROXY_SHOW_ACTIONBAR_8" }
for i, variable in ipairs(TOGGLES) do
	local id = IDS[i + 1]
	Settings.SetOnValueChangedCallback(variable, Shy.Clocked("ShyBars: the game's bar switch", function(_, _, value)
		if not (T:IsOn() and type(value) == "boolean") then return end
		Shy.Settings.Change("Bars", "bars." .. id .. ".on", value)
	end))
end
