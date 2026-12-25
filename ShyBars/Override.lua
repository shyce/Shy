-- Two things for when you control something else (a vehicle, a possessed unit) or take a flight.
--
-- The controller: one secure frame that works out which page the game uses for it, in the game's order, and passes
-- it to every bar. Bars with "Vehicle abilities" on switch to that page (TURN in Paging.lua). It works in combat.
-- When the game shows its vehicle or override bar, our bars hide (Bar.lua) and our key binds clear (Keys.lua).
-- [vehicleui] covers most vehicles, and Override.Follow the rest.
--
-- The leave button: gets you out of a vehicle, or asks to land early on a flight. ShyDock says where it goes
-- (Shy.Console.Exit): above your character in its layouts, above bar 2 in the game's. If ShyDock has no place for it, it
-- docks above the main bar. It matches the size of the main bar's buttons on screen.
--
--   Override.Add(bar)    adds a new bar to the controller. Out of combat only.
--   Override.Follow(f)   keeps state-gamebar on a secure state frame: "shown" while the game's bar is up, else
--                        "hidden". Out of combat only.
--   Override.Apply()     applies the settings, now or after combat
--   Override.frame       the controller
--   Override.leave       the leave button, nil until it's needed. Override.box is its movable piece.

local ADDON, ns = ...
local T = ns.T
local HUD, UI, Slot = Shy.HUD, Shy.UI, Shy.Slot

local Override = {}
ns.Override = Override

local K = {
	SPECIAL = "[vehicleui] vehicle; [overridebar] override; [shapeshift] temp; [possessbar] possess; none",
	LEAVE = "[vehicleui][petbattle] hide; [canexitvehicle] show; hide",
	exit = "Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up",
	crop = { 0.140625, 0.859375 },
}

-- Finds the page and sets it on every bar as state-special, 0 for none. The Has...() calls come first because one state
-- can mean several things: a vehicle without a vehicle UI is also a [possessbar]. If the game hasn't set its bar
-- up yet, they're all false, so the state decides.
local TELL = [[
	local page = 0
	local state = self:GetAttribute("state-special")
	if state and state ~= "none" then
		if HasVehicleActionBar() then
			page = GetVehicleBarIndex()
		elseif HasOverrideActionBar() then
			page = GetOverrideBarIndex()
		elseif HasTempShapeshiftActionBar() then
			page = GetTempShapeshiftBarIndex()
		elseif HasBonusActionBar() then
			page = GetBonusBarIndex()
		elseif state == "vehicle" then
			page = GetVehicleBarIndex()
		elseif state == "override" then
			page = GetOverrideBarIndex()
		elseif state == "temp" then
			page = GetTempShapeshiftBarIndex()
		end
	end
	for i = 1, self:GetAttribute("count") or 0 do
		local bar = self:GetFrameRef("bar" .. i)
		if bar and bar:GetAttribute("state-special") ~= page then bar:SetAttribute("state-special", page) end
	end
]]

local LEAVE = [[
	local button = self:GetFrameRef("button")
	if self:GetAttribute("state-leave") == "show" and self:GetAttribute("state-gamebar") ~= "shown" then
		button:Show()
	else
		button:Hide()
	end
]]

local controller = CreateFrame("Frame", "ShyBarsOverride", UIParent, "SecureHandlerStateTemplate")
controller:SetAttribute("count", 0)
controller:SetAttribute("_onstate-special", TELL)
Override.frame = controller

local driven = false   -- the state driver is on
local told = {}   -- bar frame -> its number on the controller

-- The game uses OverrideActionBar only for override bars that have a skin, and no macro condition or secure function
-- says which do. A child of that bar shows and hides with it, so its secure scripts can tell our frames, in combat too.
local SAY = [[
	for i = 1, self:GetAttribute("count") do
		self:GetFrameRef("follower" .. i):SetAttribute("state-gamebar", "%s")
	end
]]
local gamebar = CreateFrame("Frame", "ShyBarsGameBar", OverrideActionBar, "SecureHandlerShowHideTemplate")
gamebar:SetAttribute("count", 0)
gamebar:SetAttribute("_onshow", SAY:format("shown"))
gamebar:SetAttribute("_onhide", SAY:format("hidden"))

function Override.Follow(frame)
	local n = gamebar:GetAttribute("count") + 1
	gamebar:SetFrameRef("follower" .. n, frame)
	gamebar:SetAttribute("count", n)
	frame:SetAttribute("state-gamebar", gamebar:IsVisible() and "shown" or "hidden")
end

function Override.Add(bar)
	if told[bar.frame] then return end
	Override.Follow(bar.frame)
	local n = controller:GetAttribute("count") + 1
	told[bar.frame] = n
	controller:SetFrameRef("bar" .. n, bar.frame)
	controller:SetAttribute("count", n)
	-- At login Override.Apply runs this once for all bars.
	if driven then SecureHandlerExecute(controller, TELL) end
end

---------------------------------------------------------------------------
-- The leave button
---------------------------------------------------------------------------

local holder, leave, box, look, icon   -- look: the button's Shy.Slot frame
local seat = { on = false }   -- the place ShyDock gives it: { left, bottom, right, top }, on: there is one
local asked = false           -- you asked to land early on this flight
local MADE                    -- its default position otherwise

local function MainBox()
	local main = ns.Bar.Get("bar1")
	return main and main.box
end

-- What the button docks to, if anything.
local function Main()
	if seat.on then return nil end
	return MainBox()
end

-- The button size, converted to the box's scale. A layout can scale the main bar.
local function Size()
	local units = 1 / box:GetEffectiveScale()
	if seat.on then return (seat[3] - seat[1]) * UIParent:GetEffectiveScale() * units end
	local main = MainBox()
	return T.db.bars.bar1.size * (main or UIParent):GetEffectiveScale() * units
end

local function Tip(self)
	UI.GameTipAt(self)
	if UnitOnTaxi("player") then
		local dim = UI.colors.dim
		GameTooltip:SetText(TAXI_CANCEL)
		GameTooltip:AddLine(TAXI_CANCEL_DESCRIPTION, dim[1], dim[2], dim[3], true)
	else
		GameTooltip:SetText(LEAVE_VEHICLE)
	end
	GameTooltip:Show()
end
local function TipOff() GameTooltip:Hide() end

-- On a flight, clear the secure action so PostClick can ask for an early landing instead. The attribute can't change in
-- combat, but you can't start a flight in combat either.
local function PreClick(self)
	if InCombatLockdown() then return end
	self:SetAttribute("type", not UnitOnTaxi("player") and "leavevehicle" or nil)
end
local function PostClick(self)
	if not InCombatLockdown() then self:SetAttribute("type", "leavevehicle") end
	if asked or not UnitOnTaxi("player") then return end
	asked = true
	TaxiRequestEarlyLanding()
	icon:SetDesaturated(true)
end
local function Landed()
	asked = false
	icon:SetDesaturated(false)
end

local function Make()
	local size = T.db.bars.bar1.size
	MADE = { "BOTTOM", "BOTTOM", 0, ns.K.foot }
	box = HUD.Create({
		id = "shybars.leave",
		title = LEAVE_VEHICLE,
		width = size,
		height = size,
		point = { MADE[1], MADE[2], MADE[3], MADE[4] },
		dock = { to = Main, side = "TOP" },
		seat = false,   -- nothing can dock to it, or the main bar could end up docked to this button
		over = true,    -- doesn't stretch the frame around the bars
		group = "special",   -- in Edit Mode it shows with the special bars
		secure = true,
		inCombat = true,
		grip = false,
		addon = ADDON,
		shown = function() return ns.Up() and T.db.leave == true end,
		away = function() return InputUtil.IsGamepadUIEnabled() end,
		empty = function() return not (leave and leave:IsShown()) end,
		switch = {
			get = function() return T.db.leave == true end,
			set = function(on) Shy.Settings.Change("Bars", "leave", on and true or false) end,
			hint = "Shows the leave button.",
		},
	})
	box.ownSize = true
	holder = CreateFrame("Frame", "ShyBarsLeave", box, "SecureHandlerStateTemplate")
	holder:SetAllPoints(box)
	leave = CreateFrame("Button", "ShyBarsLeaveButton", holder, "SecureActionButtonTemplate")
	leave:SetAllPoints(holder)
	leave:SetAttribute("type", "leavevehicle")
	leave:RegisterForClicks("AnyUp")
	leave:SetAttribute("useOnKeyDown", false)
	leave:Hide()
	icon = leave:CreateTexture(nil, "BACKGROUND")
	icon:SetAllPoints(leave)
	icon:SetTexture(K.exit)
	icon:SetTexCoord(K.crop[1], K.crop[2], K.crop[1], K.crop[2])
	look = Slot.New(leave, { size = size, kin = true })
	leave:SetScript("OnEnter", Tip)
	leave:SetScript("OnLeave", TipOff)
	leave:SetScript("PreClick", PreClick)
	leave:SetScript("PostClick", PostClick)
	leave:SetScript("OnHide", Landed)
	holder:SetFrameRef("button", leave)
	holder:SetAttribute("_onstate-leave", LEAVE)
	holder:SetAttribute("_onstate-gamebar", LEAVE)
	Override.Follow(holder)
	Override.leave, Override.box, Override.icon = leave, box, icon
end

-- Moves and sizes the button. Out of combat only.
local function Place()
	local l, b, r, t = Shy.Console.Exit()
	local on = l ~= nil
	local moved = on ~= seat.on or (on and (l ~= seat[1] or b ~= seat[2] or r ~= seat[3]))
	seat.on, seat[1], seat[2], seat[3], seat[4] = on, l, b, r, t
	if moved then
		HUD.SetHome(box, on and { "BOTTOM", "BOTTOM", (l + r) / 2 - UIParent:GetWidth() / 2, b }
			or { MADE[1], MADE[2], MADE[3], MADE[4] })
	end
	local size = Size()
	if math.abs(box:GetWidth() - size) > 0.01 then
		HUD.Resize(box, size, size)
		look:Set({ size = size, kin = true })
	end
end

local leaveDriven = false
local function Leave(up)
	if up and not box then Make() end
	if not box then return end
	Place()
	HUD.Update(box)
	local want = up and T.db.leave == true
	if want ~= leaveDriven then
		leaveDriven = want
		if want then
			RegisterStateDriver(holder, "leave", K.LEAVE)
		else
			UnregisterStateDriver(holder, "leave")
			holder:SetAttribute("state-leave", "hide")
		end
	end
	SecureHandlerExecute(holder, LEAVE)
end

---------------------------------------------------------------------------
-- Settings and events
---------------------------------------------------------------------------

function Override.Apply()
	ns.Safe(Override, function()
		local up = ns.Up()
		if up ~= driven then
			driven = up
			if up then
				RegisterStateDriver(controller, "special", K.SPECIAL)
			else
				UnregisterStateDriver(controller, "special")
				controller:SetAttribute("state-special", "none")
			end
		end
		SecureHandlerExecute(controller, TELL)
		Leave(up)
	end)
end

-- The page can change without the state changing. For a possess it's only known after the state is set.
local function Retell()
	if not driven then return end
	ns.Safe("shybars.tell", function() SecureHandlerExecute(controller, TELL) end)
end
local bars = CreateFrame("Frame")
for _, event in ipairs({ "UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_BONUS_ACTIONBAR",
	"UPDATE_POSSESS_BAR" }) do
	bars:RegisterEvent(event)
end
bars:SetScript("OnEvent", Shy.Clocked("ShyBars: the game's special bars", Retell))

-- The layout's place for the button changed, or the main bar's scale did.
local function Again()
	if box then ns.Safe("shybars.leave", Place) end
end
Shy:On("SHY_EXIT", Again)
Shy:On("SHY_HUD_SCALED", function(scaled)
	if box and not seat.on and scaled == MainBox() then Again() end
end)
