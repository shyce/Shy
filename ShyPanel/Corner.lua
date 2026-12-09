-- Keeps the game's frame rate label (Ctrl+R, FramerateFrame) from overlapping an info bar.
-- The game anchors the label to the screen's bottom right corner, where an info bar often is. While the label
-- overlaps a bar, it is re-homed next to that bar. If the player has placed the label in Edit Mode, it is left alone.

local HUD = Shy.HUD

local K = { gap = 5 }   -- space between the bar and the label

-- A frame's rect in UIParent units: left, bottom, right, top. Nil if it can't be read.
local function Rect(frame)
	local l, b, w, h = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
	if not (l and b and w and h) then return nil end
	if issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h) then return nil end
	local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * s, b * s, (l + w) * s, (b + h) * s
end

-- The first visible info bar that overlaps the given rect.
local function Under(l, b, r, t)
	local found
	HUD.Each(function(box)
		if found or type(box.id) ~= "string" or not box.id:find("^shypanel") or not box:IsVisible() then return end
		local bl, bb, br, bt = Rect(box)
		if bl and l < br and r > bl and b < bt and t > bb then found = box end
	end)
	return found
end

local seating = false
local function Seat()
	local words = FramerateFrame
	local box = HUD.Adopted(words)
	if not box or seating then return end
	seating = true
	-- Clear our home first, so the overlap test below uses the game's own position.
	if HUD.Seated(box) then HUD.SetHome(box, nil) end
	if words:IsShown() and not HUD.IsPlaced(box) then
		local l, b, r, t = Rect(words)
		local bar = l and Under(l, b, r, t)
		local bl, bb, br = nil, nil, nil
		if bar then bl, bb, br = Rect(bar) end
		if bl then
			-- Put the label on the bar's side that faces the screen's centre, if it fits there.
			local right = (bl + br) / 2 >= UIParent:GetWidth() / 2
			if right and bl - K.gap - (r - l) >= 0 then
				HUD.SetHome(box, { "BOTTOMRIGHT", "BOTTOMLEFT", bl - K.gap, bb })
			else
				HUD.SetHome(box, { "BOTTOMLEFT", "BOTTOMLEFT", br + K.gap, bb })
			end
		end
	end
	seating = false
end

-- The label's width changes with the number it shows, so check again on every size change.
for _, script in ipairs({ "OnShow", "OnHide", "OnSizeChanged" }) do FramerateFrame:HookScript(script, Seat) end

-- Check again when an info bar is shown, hidden, moved or resized.
local function Ours(box)
	if type(box) == "table" and type(box.id) == "string" and box.id:find("^shypanel") and FramerateFrame:IsShown() then Seat() end
end
Shy:On("SHY_HUD_MOVED", Ours)
Shy:On("SHY_HUD_RESIZED", Ours)
Shy:On("SHY_PANEL_PLACE", Seat)
