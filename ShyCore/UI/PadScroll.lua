-- Shy.UI and the gamepad in what scrolls: Up and Down step through a whole list, and the list moves only as far as
-- it takes to show the stop the pad is on.
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI = Shy.UI
local PAD = P.PAD

-- The game's navigation keeps its target in the middle of a scroll frame, and it only stops on what is in view. Past
-- the last row in view it leaves the list for the nearest thing outside it (the tabs). In an area registered here,
-- Up and Down go to the next stop of the area itself, in view or not, and the area moves just enough to show it
-- whole. That step is the game's own hook for it: a jump override (its navigation utility), put on the stop the pad
-- is on and taken off as the pad leaves. The game counts an addon's override in a fight as a blocked action, so the
-- one in place is taken off just before a fight starts and put back after it.
-- A list that lays only the rows in view has no row past its edge: the area is nudged that way by the stop's own
-- height, which lays the next row, and looked through again.
-- When the game's own search moved the pad (left or right into a list), the area goes back to where it stood before
-- the game centred it, then moves just enough. The right stick's own scrolling is left as it is.
--   UI.PadArea(frame, area)   frame holds the area's stops (a scroll frame, or the clipped frame a list lays its rows
--                             on), and its edges are the view. area: the scroll area or list, with
--                             area:At() -> how far down it stands; area:PadGo(offset): there now, kept within its range,
--                             laying what came into view; area:Was() -> where it stood before it moved this frame
--                             (optional). UI.ScrollArea and UI.List register themselves.
--   UI.PadNext(from, dir)     the stop after `from` in its area that way ("UP", "DOWN"), brought into view, or nil
local AREA = {
	areas = setmetatable({}, { __mode = "k" }),
	LINE = 4,   -- stops whose middles are this close up and down stand on one line
	stops = {},
	KEYS = { UP = "smartNavigationOverride-up", DOWN = "smartNavigationOverride-down" },
}

function UI.PadArea(frame, area)
	AREA.areas[frame] = area
	AREA.Listen()
end

-- The innermost area `f` stands in: its frame, and it.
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

-- The nearest stop that way in the area, in view or not. It must overlap `from` across. The nearest line wins, then
-- the stop on it closest across.
function AREA.Next(frame, from, dir)
	local fl, fb, fr, ft = UI.ScreenRect(from)
	if not fl then return nil end
	local fx, fy = (fl + fr) / 2, (fb + ft) / 2
	local down = dir == "DOWN"
	-- (What the pad passes over, UI.PadSkip, is never among the stops.)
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

-- The area moved just enough to show `stop` whole, reckoned from where it stood at `from` (where it is now: nil).
-- A stop taller than the view shows its top.
-- (Area units to UIParent's.)
function AREA.Scale(frame)
	local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if issecretvalue(k) or not k or k <= 0 then return nil end
	return k
end

function AREA.Reveal(frame, area, stop, from)
	local at = area:At()
	if type(at) ~= "number" or issecretvalue(at) then return false end
	from = from or at
	local _, cb, _, ct = UI.ScreenRect(frame)
	local _, sb, _, st = UI.ScreenRect(stop)
	local k = AREA.Scale(frame)
	if not (cb and sb and k) then return false end
	-- (Where the stop would stand with the area at `from`: the content rises as the area scrolls down.)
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

-- Nothing laid past the edge: the area moved that way by the height of `from`, so the next row is laid, and looked
-- through again. Back where it stood if there is none.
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
	-- (The game takes an answer only from a stop whose place is worked out: asking works it out for one just laid.)
	to:GetRect()
	return to
end

-- The overrides: the game asks them with nothing, as the pad is pushed off the stop it is on. Nil leaves the push to
-- the game's own search.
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
	-- (A stop with an answer of its own keeps it.)
	if button[AREA.KEYS.UP] ~= nil or button[AREA.KEYS.DOWN] ~= nil then return end
	SmartNavigation_AddJumpNavigationOverride(button, SMART_NAV_INPUT_DIRECTION.UP, AREA.ask.UP)
	SmartNavigation_AddJumpNavigationOverride(button, SMART_NAV_INPUT_DIRECTION.DOWN, AREA.ask.DOWN)
	AREA.wired = button
end

-- The pad landed somewhere. In an area: its overrides on it, and the area put back from the game's centring.
function AREA.Selected()
	local at = UI.PadAt()
	local ok, err = pcall(AREA.Wire, at)
	if not ok then geterrorhandler()(err) end
	if not at then return end
	local frame, area = AREA.Of(at)
	if not frame then return end
	-- (The right stick scrolls the area itself and picks the stop nearest: that is where you put it.)
	local nav = SmartNavigation
	if nav.rightStickScrolling and nav.scrollSpeed ~= 0 then return end
	AREA.Reveal(frame, area, at, area.Was and area:Was() or nil)
end

-- Heard from the first area made with the navigation there (or at login, for areas made before it).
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
		-- (While this is told, the fight's restriction isn't on yet: the override can still be taken off.)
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

-- Pushed past the last stop in view with no override in place (one the game read no answer from): the same step,
-- and the pad aimed there.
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
