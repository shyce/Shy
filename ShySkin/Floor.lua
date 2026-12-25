-- The label at the bottom of the minimap: which floor you're on, from ShyWay. If your floor isn't known, it shows the
-- Paths setting instead. Without ShyWay's ground for this world it's hidden, and the game's coordinates show there.
--
-- Click it for a list: the floors here if there's more than one, then the Paths choices. A floor you pick lasts until
-- you reach a spot with only one.
--
-- F.Read updates it. It waits while the mouse is on the label or its list is open, so nothing changes under your mouse.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors

local F = {
	words = { [0] = "Ground", "Underground", "Upper level" },
	auto = "Automatic",    -- undoes your pick
	pathsHead = "Paths",
	pad = 12,           -- how far the shade extends past the words
	shade = 0.9,        -- shade opacity, so the words are readable over snow
	inset = 3,          -- from the map's bottom edge. Minimap.lua's Place sets it
	above = Shy.MINIMAP_LEVEL.over,   -- frame levels over the map, above its pins
	fade = 0.35,        -- seconds
	on = false,         -- the minimap is restyled
	kinds = nil,        -- identifies the current list, to rebuild it only when it changes
	shown = nil,        -- true while shown or fading in
	held = false,       -- an update is waiting
	quiet = false,      -- true: if there's only one floor, the label is hidden while the mouse isn't over the map. Set by
	                    -- Minimap.lua for the default minimap, where PlayerCoords is below the map and stays visible
	over = false,       -- the mouse is over the map (F.Point)
}
ns.Floor = F
local label

-- How we know your floor. Shown under it in the list. The `how` values come from Shy.Way.Floor.
local function Why()
	local how, by = F.how, F.by
	if how == "yours" then return "You picked this one" end
	if how == "seen" then return (by or "A creature") .. " near you stands on it" end
	if how == "walked" then return "You walked onto it" end
	if how == "flight" then return "You landed by the flight master" end
	if how == "kept" then return "You were on it before" end
	if how == "game" then return IsIndoors() and "The game says you're indoors" or "The game says you're outdoors" end
	return "A guess. Point at a creature nearby to be sure"
end

-- Returns the label's text and color: dim with a "?" for a guess, gold for your pick, dim for ground if it's the only
-- floor. A nil color is the dropdown's default.
local function Say()
	local look = F.look
	if look == nil and F.many then return "Which floor?", C.dim end
	if look == nil then
		local mode = Shy.Way.Paths()
		for _, item in ipairs(Shy.Way.PATHS) do
			if item.value == mode then return item.text, C.dim end
		end
		return F.pathsHead, C.dim
	end
	local words = F.words[look]
	if F.how == "guess" then return words .. "?", C.dim end
	if F.how == "yours" then return words, C.alert end
	if look == 0 and not F.many then return words, C.dim end
	return words, nil
end

local function Busy()
	if not (label and label:IsShown()) then return false end
	return UI.MenuOwner() == label.button or label.button:IsMouseOver()
end

-- Runs only during a fade.
local fader = CreateFrame("Frame")
fader:Hide()
fader:SetScript("OnUpdate", function(self, elapsed)
	local goal = F.shown and 1 or 0
	local alpha = label:GetAlpha()
	local step = elapsed / F.fade
	if alpha < goal then alpha = math.min(goal, alpha + step) elseif alpha > goal then alpha = math.max(goal, alpha - step) end
	label:SetAlpha(alpha)
	-- Check goal too: a fade in can still be at 0 after its first frame, when elapsed is 0.
	if alpha == 0 and goal == 0 then label:Hide() end
	if alpha == goal then self:Hide() end
end)
F.fader = fader

-- The game's coordinates are in the same spot, so they're hidden while the label shows, even if the player turned them
-- on. Our Coordinates option shows them elsewhere.
function F.Coords()
	local coords = MinimapCluster.MinimapContainer.PlayerCoords
	if coords then coords:SetAlpha(F.on and F.shown and not F.quiet and 0 or 1) end
end

-- Shows or hides the label. now: without a fade.
local function Show(up, now)
	up = up and true or nil
	if F.shown == up and not now then
		F.Coords()
		return
	end
	F.shown = up
	F.Coords()
	local level = Minimap:GetFrameLevel() + F.above
	label:SetFrameLevel(level)
	label.button:SetFrameLevel(level + 1)
	if now then
		fader:Hide()
		label:SetAlpha(up and 1 or 0)
		label:SetShown(up == true)
		return
	end
	if up and not label:IsShown() then
		label:SetAlpha(0)
		label:Show()
	end
	fader:Show()
end

-- value: a floor (number), F.auto, or a Paths choice.
local function Set(value)
	if value == F.auto then
		Shy.Way.Pick(nil)
	elseif type(value) == "number" then
		Shy.Way.Pick(value)
	else
		Shy.Settings.Change("Way", "paths", value)
	end
end

local function Make()
	-- The list opens upward if there's no room below.
	label = UI.Dropdown(Minimap, nil, {}, function() return F.look end, Set, { small = true, bare = true, side = "below",
		align = "CENTER", say = Say,
		-- nil means the list closed.
		preview = function(value) if value == nil and F.held then F.Read() end end })
	label.text = label.button.text
	label.shade = label:CreateTexture(nil, "BACKGROUND")
	label.shade:SetTexture(Shy.MEDIA .. "Glow")
	label.shade:SetPoint("TOPLEFT", -F.pad, F.pad / 2)
	label.shade:SetPoint("BOTTOMRIGHT", F.pad, -F.pad / 2)
	label.shade:SetVertexColor(0, 0, 0, F.shade)
	label.button:HookScript("OnLeave", function() if F.held then F.Read() end end)
	label:Hide()
	F.label = label
end

-- has[level]: whether there's a floor on that level here.
local function Items(has)
	local items = {}
	if F.many then
		for level = 0, 2 do
			if has[level] then
				items[#items + 1] = { value = level, text = F.words[level], sub = level == F.look and Why or nil }
			end
		end
		if F.how == "yours" then items[#items + 1] = { value = F.auto, text = F.auto } end
	end
	items[#items + 1] = { heading = F.pathsHead }
	for _, path in ipairs(Shy.Way.PATHS) do
		local value = path.value
		items[#items + 1] = { value = value, text = path.text, sub = path.sub, on = function() return Shy.Way.Paths() == value end }
	end
	return items
end

-- Updates the label and its list from ShyWay.
function F.Read()
	if not label then return end
	if Busy() then
		F.held = true
		return
	end
	F.held = false
	if not F.on or not Shy.Way.Has(select(8, GetInstanceInfo())) then
		F.look, F.how, F.by, F.many = nil, nil, nil, false
		Show(nil, not F.on)
		return
	end
	local look, how, by, onGround, under, above = Shy.Way.Floor()
	F.many = how ~= nil
	if not F.many then look, how = Shy.Way.Level() end
	F.look, F.how, F.by = look, how, by
	local has = { [0] = onGround, under, above }
	-- Everything that changes which rows are in the list.
	local kinds = tostring(Shy.Way.PATHS) .. (F.many and ((onGround and 0 or "") .. (under and 1 or "") .. (above and 2 or "")
		.. (how == "yours" and "+" or "") .. tostring(look)) or "")
	if kinds ~= F.kinds then
		F.kinds = kinds
		label:SetItems(Items(has))
	else
		label:Refresh()
	end
	Show(F.many or F.over or not F.quiet)
end

-- Called by Minimap.lua when the mouse enters or leaves the map.
function F.Point(on)
	if F.over == on then return end
	F.over = on
	if F.quiet then F.Read() end
end

-- Minimap.lua calls this when the minimap is restyled or restored. scale: the map's scale, which the label cancels out
-- to keep its size.
function F.Seat(on, scale)
	F.on = on
	if on and not label then Make() end
	if not label then return end
	if on then
		label:SetScale(1 / (scale or 1))
		label:ClearAllPoints()
		label:SetPoint("BOTTOM", Minimap, "BOTTOM", 0, F.inset)
	end
	F.Read()
end

-- "way": ShyWay was turned on or off. "ground": a world's ground loaded.
Shy:On("SHY_TERRAIN", function(why)
	if why == "floor" or why == "roads" or why == "way" or why == "ground" then F.Read() end
end)
F.entered = CreateFrame("Frame")
F.entered:RegisterEvent("PLAYER_ENTERING_WORLD")
F.entered:SetScript("OnEvent", function() F.Read() end)
