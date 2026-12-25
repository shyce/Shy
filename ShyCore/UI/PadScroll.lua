-- Part of Shy.UI: moves the gamepad's focus through scrolling lists. UI.lua lists all the parts.

local _, ns = ...
local P = ns.ui
local UI = Shy.UI
local PAD = P.PAD

-- The game's navigation only stops on controls in view, so past the last visible row it leaves the list. It also scrolls
-- the control it's on to the middle. In an area registered here, Up and Down go through every row instead, and the list
-- scrolls only as far as needed.
--
-- This uses the game's jump overrides: functions on the control the pad is on that name the next one. In combat an
-- addon's override is a blocked action, so it's taken off just before a fight and put back after.
--
--   UI.PadArea(frame, area)   registers a scrolling area. UI.ScrollArea and UI.List do it themselves.
--       frame                 holds the controls and clips them
--       area:At()             the current offset from the top
--       area:PadGo(offset)    scrolls there at once, within range, and creates the rows that come into view
--       area:Was()            optional: the offset before it moved this frame
--   UI.PadNext(from, dir)     scrolls to the control after `from` ("UP" or "DOWN") and returns it, or nil if there's none
local AREA = {
	areas = setmetatable({}, { __mode = "k" }),
	LINE = 4,   -- controls whose centers are this close in height count as one row
	stops = {},
	KEYS = { UP = "smartNavigationOverride-up", DOWN = "smartNavigationOverride-down" },
}

function UI.PadArea(frame, area)
	AREA.areas[frame] = area
	AREA.Listen()
end

-- Returns the frame and area of the innermost area f is in.
function AREA.Of(f)
	while f do
		local area = AREA.areas[f]
		if area then return f, area end
		f = f:GetParent()
	end
end

local function Within(f, frame)
	while f do
		if f == frame then return true end
		f = f:GetParent()
	end
	return false
end

-- Returns the next control up or down, in view or not. It has to overlap `from` horizontally. The nearest row wins, then the
-- control in it that's closest horizontally.
function AREA.Next(frame, from, dir)
	local fl, fb, fr, ft = UI.ScreenRect(from)
	if not fl then return nil end
	local fx, fy = (fl + fr) / 2, (fb + ft) / 2
	local down = dir == "DOWN"
	local stops = AREA.stops
	wipe(stops)
	PAD.Stops(frame, stops)
	local near
	for i = 1, #stops do
		local each = stops[i]
		local l, b, r, t = UI.ScreenRect(each)
		local y = l and (b + t) / 2
		if y and l < fr and r > fl and (down and y < fb + 1 or not down and y > ft - 1) and not Within(each, from) then
			local gap = down and fy - y or y - fy
			if not near or gap < near then near = gap end
		end
	end
	if not near then return nil end
	local best, across
	for i = 1, #stops do
		local each = stops[i]
		local l, b, r, t = UI.ScreenRect(each)
		local y = l and (b + t) / 2
		if y and l < fr and r > fl and math.abs((down and fy - y or y - fy) - near) <= AREA.LINE and not Within(each, from) then
			local dx = math.abs((l + r) / 2 - fx)
			if not across or dx < across then best, across = each, dx end
		end
	end
	return best
end

-- UIParent units per area unit, or nil.
function AREA.Scale(frame)
	local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if issecretvalue(k) or not k or k <= 0 then return nil end
	return k
end

-- Scrolls just enough to show all of `stop`, or its top if it's taller than the view. `from`: the offset to start from, when
-- the game has already scrolled the area. Returns whether it moved.
function AREA.Reveal(frame, area, stop, from)
	local at = area:At()
	if type(at) ~= "number" or issecretvalue(at) then return false end
	from = from or at
	local _, cb, _, ct = UI.ScreenRect(frame)
	local _, sb, _, st = UI.ScreenRect(stop)
	local k = AREA.Scale(frame)
	if not (cb and sb and k) then return false end
	-- Where the control would be with the area at `from`.
	local shift = (at - from) * k
	sb, st = sb - shift, st - shift
	local to = from
	if st > ct + 0.5 then
		to = from - (st - ct) / k
	elseif sb < cb - 0.5 then
		to = from + (cb - sb) / k
	end
	to = math.max(0, to)
	if math.abs(to - at) < 0.5 then return false end
	area:PadGo(to)
	return true
end

-- Some lists only create the rows in view. Scrolls by one row to make the next one exist, and looks again. Scrolls back if
-- there's still none.
function AREA.Nudge(frame, area, from, dir)
	local at = area:At()
	local _, fb, _, ft = UI.ScreenRect(from)
	local k = AREA.Scale(frame)
	if type(at) ~= "number" or issecretvalue(at) or not (fb and k) then return nil end
	local step = (ft - fb) / k
	area:PadGo(math.max(0, at + (dir == "DOWN" and step or -step)))
	local now = area:At()
	if type(now) ~= "number" or issecretvalue(now) or math.abs(now - at) < 0.5 then return nil end
	local to = AREA.Next(frame, from, dir)
	if not to then area:PadGo(at) end
	return to
end

function UI.PadNext(from, dir)
	if not from then return nil end
	local frame, area = AREA.Of(from)
	if not frame then return nil end
	local to = AREA.Next(frame, from, dir) or AREA.Nudge(frame, area, from, dir)
	if not to then return nil end
	AREA.Reveal(frame, area, to)
	-- The game ignores a control with no computed position. Asking for it computes it on a new row.
	to:GetRect()
	return to
end

-- The jump overrides. The game calls them without arguments. Nil makes it use the default search.
local function Ask(dir)
	local ok, to = pcall(UI.PadNext, UI.PadAt(), dir)
	if not ok then
		geterrorhandler()(to)
		return nil
	end
	return to
end
AREA.ask = { UP = function() return Ask("UP") end, DOWN = function() return Ask("DOWN") end }

function AREA.Fighting()
	return C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType.Combat)
end
function AREA.Unwire()
	local button = AREA.wired
	if not button or AREA.Fighting() then return end
	AREA.wired = nil
	SmartNavigation_ClearJumpNavigationOverridesInDirection(button, SMART_NAV_INPUT_DIRECTION.UP)
	SmartNavigation_ClearJumpNavigationOverridesInDirection(button, SMART_NAV_INPUT_DIRECTION.DOWN)
end
function AREA.Wire(button)
	if AREA.wired == button then return end
	AREA.Unwire()
	if AREA.wired or not button or not AREA.Of(button) or AREA.Fighting() then return end
	-- Leaves a control that has overrides already.
	if button[AREA.KEYS.UP] ~= nil or button[AREA.KEYS.DOWN] ~= nil then return end
	SmartNavigation_AddJumpNavigationOverride(button, SMART_NAV_INPUT_DIRECTION.UP, AREA.ask.UP)
	SmartNavigation_AddJumpNavigationOverride(button, SMART_NAV_INPUT_DIRECTION.DOWN, AREA.ask.DOWN)
	AREA.wired = button
end

-- Runs when the pad moves to another control. In an area, also undoes the game's scrolling it to the middle.
function AREA.Selected()
	local at = UI.PadAt()
	local ok, err = pcall(AREA.Wire, at)
	if not ok then geterrorhandler()(err) end
	if not at then return end
	local frame, area = AREA.Of(at)
	if not frame then return end
	-- While the right stick scrolls, the player decides where the area is.
	local nav = SmartNavigation
	if nav.rightStickScrolling and nav.scrollSpeed ~= 0 then return end
	AREA.Reveal(frame, area, at, area.Was and area:Was() or nil)
end

-- Runs with every new area until the navigation exists, and once at login.
function AREA.Listen()
	if AREA.heard or not (SmartNavigation and SmartNavigation.RegisterCallback and SmartNavigation_AddJumpNavigationOverride) then
		return
	end
	AREA.heard = true
	SmartNavigation:RegisterCallback("SelectedButtonUpdated", AREA.Selected, AREA)
	AREA.fight = CreateFrame("Frame")
	AREA.fight:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
	AREA.fight:SetScript("OnEvent", function(_, _, kind, state)
		if kind ~= Enum.AddOnRestrictionType.Combat then return end
		-- During "Activating" the restriction isn't on yet, so the overrides can still come off.
		if state == Enum.AddOnRestrictionState.Activating then
			AREA.Unwire()
		elseif state == Enum.AddOnRestrictionState.Inactive and UI.PadOn() then
			AREA.Wire(UI.PadAt())
		end
	end)
end
AREA.login = CreateFrame("Frame")
AREA.login:RegisterEvent("PLAYER_LOGIN")
AREA.login:SetScript("OnEvent", function(self)
	self:UnregisterAllEvents()
	if next(AREA.areas) then AREA.Listen() end
end)

-- The fallback when the game didn't use an override and hit the edge.
UI.PadEdge(function(direction)
	if (direction ~= "UP" and direction ~= "DOWN") or InCombatLockdown() then return end
	local from = UI.PadAt()
	if not (from and AREA.Of(from)) then return end
	local panel = SmartNavigation.GetActiveFrame and SmartNavigation:GetActiveFrame()
	if not panel then return end
	local to = UI.PadNext(from, direction)
	if not to then return end
	UI.PadAim(panel, to)
	if UI.PadFootSoon then UI.PadFootSoon() end
	return true
end)
