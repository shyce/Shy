-- Lets you drag the info bar out of the row under the action bars.
--
-- That row belongs to ShyXP's bars, so it can't be dragged. An invisible HUD piece, "shypanel.row", covers it and
-- takes the drag. When you start dragging, the first bar ("shypanel.right") appears there and you carry that
-- instead. The row comes back if you drop the bar where it was, reset it, or pick "Under your action bars" again.

local ADDON, ns = ...
local T, B = ns.T, ns.Bars
local HUD = Shy.HUD

local R = { NEAR = 1 }   -- dropped this close to the row, the bar goes back into it (UIParent units)
ns.Row = R

local row, line   -- "shypanel.row", and the frame in ShyXP's row
local from        -- left and bottom of the row when the bar was dragged off

local function Lines() return true end   -- lets the dragged bar snap to things

-- Returns left, bottom, width and height in UIParent units.
local function Rect(frame)
	local l, b, w, h = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
	if not (l and b) then return nil end
	local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * s, b * s, w * s, h * s
end

-- Replaces the row with the first bar, at the same position and width. Returns the bar's HUD piece.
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

-- Runs as "shypanel.row" is dragged, and hands the drag over to the bar. dx, dy: how far the mouse has moved.
-- how: true when released, "nudge" for an arrow key. px, py: where you pressed, in UIParent units.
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

-- Puts "shypanel.row" over the frame ShyXP just made.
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

function R.Stand()
	if row then HUD.Update(row) end
end

function R.Start()
	-- Checks whether the bar was dropped back on the row. A reset or undo can also change the place.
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
