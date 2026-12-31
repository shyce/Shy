-- The stack of bars over the main bar in the game's Modern and Classic layouts.
--
-- The game stacks its bottom bars in EditModeManagerFrame:UpdateBottomActionBarPositions: the main bar, the experience and
-- reputation bars, bars 2 and 3, then the stance and pet bar. A bar only takes up room while it shows, so everything over
-- the experience bar moves when it comes or goes. Our bars are copied once and stay where they are. This file uses one
-- fixed height for the experience bar and for the row of bars 2 and 3, so our bars and the game's stance and pet bar
-- never overlap it.
--
--   Stack.Room()       the height the experience bar needs, in the main bar's units: for one bar, or for two if you also
--                      watch a faction. 0 if you moved it out of the stack, nil if the game has no stack (gamepad mode)
--   Stack.Missing(frame)  how much higher a game bar 2 or 3 has to be to leave T.db.room free, in UIParent units. nil if
--                      it isn't in the stack
--   Stack.Apply()      moves the game's stance, pet and other small bars to their fixed places over ours, and to the
--                      right of the chat. They are protected, so in combat it runs once the fight is over
--
-- T.db.room is set when the bars are copied (Import.Run). If you watch a faction later, it grows by the reputation bar,
-- and the copied bars 2 and 3 go up with it once. It never gets smaller. nil: an earlier version copied the bars, and
-- nothing moves until they are copied again.

local ADDON, ns = ...
local T = ns.T
local max = math.max

local Stack = {}
ns.Stack = Stack

local raised = false   -- Apply has moved the game's bars, so they have to be stacked the game's way when ShyBars turns off

-- The row of bars 2 and 3. Blizzard's frames of these bars are hidden while ours are in use, so they aren't moved.
local function InRow(bar) return bar == MultiBarBottomLeft or bar == MultiBarBottomRight end
-- Where the stance and pet bar start, from the left edge of the screen, in UIParent units. In Modern and Classic the chat
-- ends at 465, its panel at 480. Without the experience bar this row is as low as the chat's bottom edge.
local CHAT = 488

local function Number(v)
	if issecretvalue(v) or type(v) ~= "number" then return nil end
	return v
end

-- Returns the main bar and the list of bars in the stack. nil in the gamepad layouts and before the game has a layout.
local function Bars()
	local manager = EditModeManagerFrame
	if not (EditModeUtil and EditModeUtil.GetBottomActionBars and manager and manager.GetDefaultAnchor) then return nil end
	if manager.IsInitialized and not manager:IsInitialized() then return nil end
	local list = EditModeUtil:GetBottomActionBars()
	if not list[1] then return nil end
	return list[1], list
end

-- The height of the main bar with the gap over it.
local function Over(base)
	local height = Number(base:GetHeight())
	return height and height + BOTTOM_ACTION_BARS_SPACER_Y or nil
end

-- False for a bar that was moved in Edit Mode.
local function InStack(bar)
	return bar.IsInDefaultPosition ~= nil and bar:IsInDefaultPosition() and not bar.skipAutomaticPositioning
end

-- True if the game has both an experience and a reputation bar for you. As you log in it may not show the second one yet.
local function Both()
	if not GameRulesUtil.CanShowExperienceBar() then return false end
	local faction = C_Reputation.GetWatchedFactionData()
	return faction ~= nil and faction.name ~= ""
end

-- The height of the experience and reputation bar with the gap over them. always: what they need, whether they show now
-- or not.
local function Tracking(always)
	local first, second = MainStatusTrackingBarContainer, SecondaryStatusTrackingBarContainer
	local one = first and InStack(first) and (always or first:IsShown())
	-- The game puts a single bar in the first one.
	local two = second and InStack(second)
	if two and always then two = Both() elseif two then two = second:IsShown() end
	local height = 0
	if one then height = height + (Number(first:GetHeight()) or 0) + BOTTOM_ACTION_BARS_SPACER_Y end
	if two then
		height = height + (Number(second:GetHeight()) or 0)
			+ (one and PRIMARY_AND_SECONDARY_STATUS_TRACKING_BAR_SPACER_Y or BOTTOM_ACTION_BARS_SPACER_Y)
	end
	return height
end

function Stack.Room()
	if not Bars() then return nil end
	return Tracking(true)
end

-- The same for the cards of the game's layouts (ShyDock). nil while ShyBars is off.
function T:StackRoom()
	return self:IsOn() and Stack.Room() or nil
end

-- Reads the bar's anchor and not whether the experience bar shows, because ShyXP can hide that without the game stacking
-- its bars again.
function Stack.Missing(frame)
	local room, base = T.db.room, Bars()
	local over = room and base and Over(base)
	if not (over and InStack(frame)) then return nil end
	local point, to, relative, _, y = frame:GetPoint(1)
	if issecretvalue(point) or point ~= "BOTTOMLEFT" or to ~= base or relative ~= "BOTTOMLEFT" or not Number(y) then return nil end
	return (over + room - y) * frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

local function Active()
	return T:IsOn() and T.db.room ~= nil and not ns.Import.Laid()
end

-- How far right of the main bar's left edge a small bar starts, in the main bar's units. offset: the game's. On a wide
-- screen that is past the chat already. A main bar you moved takes the row with it, as in the game.
local function Start(base, offset)
	local left = InStack(base) and Number(base:GetLeft())
	if not left then return offset end
	return max(offset, CHAT * UIParent:GetEffectiveScale() / base:GetEffectiveScale() - left)
end

-- Raises the copied bars 2 and 3 if the tracking bars need more room than when they were copied.
local function Grow(base)
	local more = Tracking(true) - T.db.room
	if more <= 0 then return end
	T.db.room = T.db.room + more
	ns.Import.Raise(more * base:GetEffectiveScale() / UIParent:GetEffectiveScale())
end

-- The steps of the game's function. While active, the experience bar and the row of bars 2 and 3 count whether they show
-- or not, so turning one of them on or off moves nothing.
local function Lay()
	local base, list = Bars()
	local over = base and Over(base)
	if not over then return end
	local active = Active()
	if not (active or raised) then return end
	raised = active
	if active then Grow(base) end
	local y = over + (active and T.db.room or Tracking(false))
	for _, bar in ipairs(list) do
		local row = InRow(bar)
		local tracking = bar == MainStatusTrackingBarContainer or bar == SecondaryStatusTrackingBarContainer
		if bar ~= base and not tracking and InStack(bar) and (bar:IsShown() or (active and row)) then
			local anchor = EditModeManagerFrame:GetDefaultAnchor(bar)
			if not row then
				local x = anchor and anchor.bottomBarOffsetX or 0
				Shy.HUD.AnchorGame(bar, "BOTTOMLEFT", base, "BOTTOMLEFT", active and Start(base, x) or x, y)
			end
			if not (anchor and anchor.bottomBarExcludeFromStackIncrement) then
				y = y + bar:GetHeight() + BOTTOM_ACTION_BARS_SPACER_Y
			end
		end
	end
end

-- Returns where the stance and pet bar start, in UIParent units from the left edge of the screen. nil while they are in
-- the game's place. ShyDock's leave button is beside them.
function T:StanceStart()
	local base = self.db and Active() and Bars()
	local left = base and Number(base:GetLeft())
	if not left then return nil end
	return (left + Start(base, BOTTOM_ACTION_BAR_DEFAULT_OFFSET_X)) * base:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

function Stack.Apply()
	if Active() or raised then ns.Safe("stack", Lay) end
end

-- For ShyXP, after it stacked the game's bars the game's way.
function T:Restack()
	if self.db then Stack.Apply() end
end

-- The game fires several of these at once, so they are checked together a frame later.
local due = false
local watch = CreateFrame("Frame")
watch:RegisterEvent("UPDATE_FACTION")
watch:SetScript("OnEvent", Shy.Clocked("ShyBars: a faction", function()
	if due or not (T.db and Active()) then return end
	due = true
	C_Timer.After(0, function()
		due = false
		if Active() and Bars() and Tracking(true) > T.db.room then Stack.Apply() end
	end)
end))

if EditModeManagerFrame and EditModeManagerFrame.UpdateBottomActionBarPositions then
	hooksecurefunc(EditModeManagerFrame, "UpdateBottomActionBarPositions", Shy.Clocked("ShyBars: the game's stack", function()
		if T.db then Stack.Apply() end
	end))
end
