-- What you control instead of yourself: a vehicle, an override bar, a temporary form or a possess. One controller
-- in restricted code works out the page the game gives it, exactly as the game does for its main bar
-- (ActionBarController_UpdateAll: vehicle, then override, then temporary form, then the bonus bar), and tells every
-- bar of ours. A bar that follows it (the main bar, unless you say) turns to that page, so our buttons show and
-- cast those abilities, and our keys press them. It all runs in a fight.
--
-- A vehicle with its own interface ([vehicleui]) is the one case left to the game: it puts up its own bar with the
-- vehicle's health, aim and exit, our bars go away (Bar.HIDE) and our keys stand aside for it (Keys.lua).
--
-- The leave button: while you can get out of what you ride and the game shows no bar of its own for it, a button
-- of ours does it. In a vehicle it leaves (the secure template's "leavevehicle"). On a flight it asks to land at the
-- next flight master, as the game's own button does, and goes grey once asked. Edit Mode shows it with the special
-- bars. With a console it stands in the slot over your character the console keeps for it (Shy.Console.Exit), clear
-- of the bars that come and go. Without one it is docked over the main bar's left end and goes where the main bar
-- goes. Either way it is as big as a main bar button as drawn.
--
--   Override.Add(bar)    a bar made: told by the controller from now on (out of a fight)
--   Override.Apply()     the controller and the leave button as the settings say (now, or at the fight's end)
--   Override.frame       the controller
--   Override.leave       the leave button, once made; Override.box its piece; Override.icon its picture

local ADDON, ns = ...
local T = ns.T
local HUD, UI, Slot = Shy.HUD, Shy.UI, Shy.Slot

local Override = {}
ns.Override = Override

-- SPECIAL: what holds, in the order the game weighs it. LEAVE: when the leave button may show.
-- exit: the game's own picture for it, and the part of it the game shows (VehicleLeaveButton.xml).
local K = {
	SPECIAL = "[vehicleui] vehicle; [overridebar] override; [shapeshift] temp; [possessbar] possess; none",
	LEAVE = "[vehicleui][petbattle] hide; [canexitvehicle] show; hide",
	exit = "Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up",
	crop = { 0.140625, 0.859375 },
}

-- The page the game gives what you control, told to every bar (state-special, 0: none). The game's own order picks
-- it (a vehicle with no interface of its own is a [possessbar] too). Where the game hasn't put its bar up yet, the
-- driver's word picks, so the bar isn't left on none. The game's bar events tell it again (Retell).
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

-- The leave button shows while it may.
local LEAVE = [[
	local button = self:GetFrameRef("button")
	if self:GetAttribute("state-leave") == "show" then
		button:Show()
	else
		button:Hide()
	end
]]

local controller = CreateFrame("Frame", "ShyBarsOverride", UIParent, "SecureHandlerStateTemplate")
controller:SetAttribute("count", 0)
controller:SetAttribute("_onstate-special", TELL)
Override.frame = controller

local driven = false
local told = {}   -- bar frame -> its place among the controller's refs

function Override.Add(bar)
	if told[bar.frame] then return end
	local n = controller:GetAttribute("count") + 1
	told[bar.frame] = n
	controller:SetFrameRef("bar" .. n, bar.frame)
	controller:SetAttribute("count", n)
	-- Before Override.Apply registers the driver at login, skip per-bar SecureHandlerExecute; Override.Apply runs TELL once for all bars.
	if driven then SecureHandlerExecute(controller, TELL) end
end

---------------------------------------------------------------------------
-- The leave button
---------------------------------------------------------------------------

local holder, leave, box, look, icon   -- look: the leave button's slot (Shy.Slot)
local seat = { on = false }   -- the console's slot it stands in: on, then left, bottom, right, top
local asked = false           -- an early landing asked for on this flight
local MADE                    -- its home without a console

local function MainBox()
	local main = ns.Bar.Get("bar1")
	return main and main.box
end

-- Where it docks without a console: over the main bar's left end, a part of the main bar's group. It goes wherever
-- the main bar goes. In the console's slot it docks to nothing.
local function Main()
	if seat.on then return nil end
	return MainBox()
end

-- Its size in its own units: the slot's, else a main bar button as the main bar is drawn (a layout scales the bar).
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

-- On a flight the way down is an early landing, never leaving a vehicle: that press asks for it instead. (A flight
-- never starts in a fight. In one the button keeps to leaving.)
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
		-- (Nothing docks to it: it hangs from the main bar, and the main bar must never be seated on it.)
		seat = false,
		-- (It stands over the bars' housing as you ride, and never makes it bigger.)
		over = true,
		-- (Up in Edit Mode with the special bars, or as you ride: empty, it is no piece on its own.)
		group = "special",
		secure = true,
		inCombat = true,
		grip = false,
		addon = ADDON,
		shown = function() return ns.Up() and T.db.leave == true end,
		away = function() return InputUtil.IsGamepadUIEnabled() end,   -- (as the bars: Bar.lua)
		empty = function() return not (leave and leave:IsShown()) end,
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
	Override.leave, Override.box, Override.icon = leave, box, icon
end

-- In the console's slot while there is one, else docked to the main bar; as big as a main bar button as drawn.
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
-- As the settings say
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

-- The game changed one of those bars: told again, in case the word held while the page moved (a possess's bonus
-- page comes after its word). Out of a fight, or at its end.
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

-- The console's slot moved, came or went, or the main bar is drawn at another scale: the button follows.
local function Again()
	if box then ns.Safe("shybars.leave", Place) end
end
Shy:On("SHY_EXIT", Again)
Shy:On("SHY_HUD_SCALED", function(scaled)
	if box and not seat.on and scaled == MainBox() then Again() end
end)
