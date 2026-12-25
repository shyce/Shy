-- Moves the game's frame rate label (Ctrl+R) beside an info bar when the two overlap.
-- The game puts it in the bottom right corner of the screen, where a bar often is. If you moved the label yourself
-- in Edit Mode, it's left alone.

local HUD = Shy.HUD

local K = { gap = 5 }   -- space between the bar and the label

-- Returns left, bottom, right and top in UIParent units, or nil if they can't be read.
local function Rect(frame)
	local l, b, w, h = frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
	if not (l and b and w and h) then return nil end
	if issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h) then return nil end
	local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * s, b * s, (l + w) * s, (b + h) * s
end

-- Returns a visible info bar that overlaps the rect.
local function Under(l, b, r, t)
	local found
	HUD.Each(function(box)
		if found or type(box.id) ~= "string" or not box.id:find("^shypanel") or not box:IsVisible() then return end
		local bl, bb, br, bt = Rect(box)
		if bl and l < br and r > bl and b < bt and t > bb then found = box end
	end)
	return found
end

local seating = false   -- stops the hooks below from running Seat inside itself
local function Seat()
	local words = FramerateFrame
	local box = HUD.Adopted(words)
	if not box or seating then return end
	seating = true
	-- Put it back where the game had it, then check for an overlap there.
	if HUD.Seated(box) then HUD.SetHome(box, nil) end
	if words:IsShown() and not HUD.IsPlaced(box) then
		local l, b, r, t = Rect(words)
		local bar = l and Under(l, b, r, t)
		local bl, bb, br = nil, nil, nil
		if bar then bl, bb, br = Rect(bar) end
		if bl then
			-- Use the side nearer the middle of the screen, if it fits.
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

-- Its width changes with the number it shows.
for _, script in ipairs({ "OnShow", "OnHide", "OnSizeChanged" }) do FramerateFrame:HookScript(script, Seat) end

local function Ours(box)
	if type(box) == "table" and type(box.id) == "string" and box.id:find("^shypanel") and FramerateFrame:IsShown() then Seat() end
end
Shy:On("SHY_HUD_MOVED", Ours)
Shy:On("SHY_HUD_RESIZED", Ours)
Shy:On("SHY_PANEL_PLACE", Seat)
