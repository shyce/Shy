-- Which floor you're on, at the minimap's foot. It shows only where floors stand over each other: a hill
-- over a cave, a hall under a mountain. The game's coordinates stand down for it (Minimap.lua).
-- A small dropdown: just the words until the mouse is on it. They're dim with a "?" while it's a guess,
-- and gold while it's yours. A click opens the floors there, why it's that sure under them. A pick holds
-- until you leave where floors overlap, and the way starts from it. Read when the floor changes
-- (SHY_TERRAIN "floor"), never by the frame.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors

local F = {
	words = { [0] = "On the ground", "Underground", "Up a level" },
	auto = "Work it out for me",   -- after you picked one: back to Shy working out which
	pad = 12,           -- the shade's reach past the words
	shade = 0.9,        -- the soft dark behind the words, so they read on snow too
	inset = 3,          -- from the map's bottom edge (the zoom's and the eye's)
	above = 10,         -- frame levels over the map
	on = false,         -- the skin is on: the foot is ours
	kinds = nil,        -- the floors listed (and whether "Work it out for me" is), so the list is made again only on a change
}
ns.Floor = F
local label

-- Why it's that sure, under the floors.
local function Why()
	local how, by = F.how, F.by
	if how == "yours" then return "You picked this one" end
	if how == "seen" then return (by or "A creature") .. " near you stands on it" end
	if how == "walked" then return "You walked onto it" end
	if how == "flight" then return "You landed by the flight master" end
	if how == "game" then return IsIndoors() and "The game says you're indoors" or "The game says you're outdoors" end
	return "A guess. Point at a creature nearby to be sure"
end

-- The words for the pick: the floor, with a "?" and dim while a guess, gold while yours.
local function Say(look)
	local guess = F.how == "guess" or look == nil
	local words = look and F.words[look] or "Which floor"
	if guess then return words .. "?", C.dim end
	if F.how == "yours" then return words, C.alert end
	return words, nil
end

local function Make()
	label = UI.Dropdown(Minimap, nil, {}, function() return F.look end, function(value)
		if value == F.auto then Shy.Way.Pick(nil) else Shy.Way.Pick(value) end
	end, { small = true, bare = true, side = "above", foot = Why, say = Say })
	local level = Minimap:GetFrameLevel() + F.above
	label:SetFrameLevel(level)
	label.button:SetFrameLevel(level + 1)
	label.text = label.button.text
	label.shade = label:CreateTexture(nil, "BACKGROUND")
	label.shade:SetTexture(Shy.MEDIA .. "Glow")
	label.shade:SetPoint("TOPLEFT", -F.pad, F.pad / 2)
	label.shade:SetPoint("BOTTOMRIGHT", F.pad, -F.pad / 2)
	label.shade:SetVertexColor(0, 0, 0, F.shade)
	label:Hide()
	F.label = label
end

-- What it says: the floor, how sure in its ink. Hidden where there's one floor.
function F.Read()
	if not label then return end
	local look, how, by, onGround, under, above = Shy.Way.Floor()
	F.look, F.how, F.by = look, how, by
	local on = F.on and how ~= nil
	label:SetShown(on)
	if not on then return end
	local has = { [0] = onGround, under, above }
	local kinds = ""
	for level = 0, 2 do
		if has[level] then kinds = kinds .. level end
	end
	if how == "yours" then kinds = kinds .. "+" end
	if kinds == F.kinds then
		label:Refresh()
		return
	end
	F.kinds = kinds
	local items = {}
	for level = 0, 2 do
		if has[level] then items[#items + 1] = { value = level, text = F.words[level] } end
	end
	if how == "yours" then items[#items + 1] = { value = F.auto, text = F.auto } end
	label:SetItems(items)
end

-- The skin put on or taken off (Minimap.lua). scale: the map's container's, so the words keep their size.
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

Shy:On("SHY_TERRAIN", function(why)
	if why == "floor" then F.Read() end
end)
