-- The info bar in the row under the action bars, taken off with the mouse.
-- There the bar is the last row of ShyXP's piece. "shypanel.row" is a piece over that row with nothing drawn in it: it
-- gives the row its outline in Edit Mode, and a press on the row's background something to drag. As the drag starts
-- the first bar ("shypanel.right") comes up where the row was and is what you carry. It is a bar like any other then.
-- Reset, let go where the row was, or "Under your action bars" picked again: the row is back.

local ADDON, ns = ...
local T, B = ns.T, ns.Bars
local HUD = Shy.HUD

local R = { NEAR = 1 }   -- NEAR: let go this close to where the row was, it goes back (UIParent units)
ns.Row = R

local row, line   -- the piece, and ShyXP's line under it
local from        -- where the row stood as it was taken off: left, bottom

local function Lines() return true end

-- A frame's left, bottom, width and height in UIParent units.
local function Rect(frame)
	local l, b, w, h = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
	if not (l and b) then return nil end
	local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * s, b * s, w * s, h * s
end

-- Takes the row off: the first bar, as wide, where the row stands. Returns its piece.
function R.Off()
	local bar = HUD.Find("shypanel.right")
	if not (bar and line and B.Under()) then return nil end
	local l, b, w = Rect(line)
	if not l then return nil end
	HUD.Forget(bar, true)
	B.Mine().loose = true
	HUD.SetSpot(bar, { x = l, y = b })
	HUD.SizeTo(bar, w)
	from = { l, b }
	ns.Apply()
	return bar
end

-- The first step of the drag: the bar goes in hand by the point pressed. px, py: that point, UIParent units.
local function Carry(_, dx, dy, how, px, py)
	if how == true or (dx == 0 and dy == 0) then return end
	local bar = R.Off()
	if not bar then return end
	if how == "nudge" then
		local l, b = from[1] + dx, from[2] + dy
		from = nil
		HUD.SetSpot(bar, { x = l, y = b })
		return
	end
	local ui = UIParent:GetEffectiveScale()
	if not HUD.TakeUp(bar, px * ui, py * ui, Lines) then from = nil end
end

-- ShyXP has made its line: the piece over it.
function R.Over(made)
	line = made
	if row then
		HUD.Apply(row)
	else
		row = HUD.Create({
			id = "shypanel.row", group = "screen", addon = ADDON, title = "Info bar",
			width = B.K.half, height = B.K.tall, point = { "BOTTOM", "BOTTOM", 0, 0 },
			shown = B.Under, away = function() return not B.Under() end,
			place = function(box)
				box:ClearAllPoints()
				box:SetAllPoints(line)
			end,
			carry = Carry, nodock = true, seat = false,
		})
		row.panel = B.EditPanel(row)
	end
	row.line = line
	HUD.Manage(row, line, false)
end

-- The bars' place changed.
function R.Stand()
	if row then HUD.Update(row) end
end

function R.Start()
	-- Let go where the row was: the row again. Reset or undone: the bar has no place of its own any more.
	local was = B.Place()
	local function Look(box)
		if from and box and box.id == "shypanel.right" and not HUD.IsDragging(box) then
			local l, b = Rect(box)
			if l and not HUD.HostOf(box) and math.abs(l - from[1]) <= R.NEAR and math.abs(b - from[2]) <= R.NEAR then B.Rehome() end
			from = nil
		end
		local now = B.Place()
		if now == was then return end
		was = now
		ns.Apply()
	end
	Shy:On("SHY_HUD_MOVED", Look)
	Shy:On("SHY_HUD_RESET", Look)
	Shy:On("SHY_HUD_PLACES", function() Look() end)
	Shy:On("SHY_HUD_LAYOUT", function() Look() end)
	Shy:On("SHY_PANEL_PLACE", function() was = B.Place() end)
end
