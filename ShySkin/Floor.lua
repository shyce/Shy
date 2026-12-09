-- The minimap's foot: the floor you're on, wherever ShyWay knows the ground. Ground, Underground or Upper level.
-- Plain ground is said quietly; under ground and a level up are said plainly. Where floors stand over each other (a
-- hill over a cave, a hall under a mountain) the words are dim with a "?" while it's a guess, and gold while it's
-- yours. A small dropdown: just the words until the mouse is on it. A click lists the floors there (where there
-- is more than one), why it's that floor under the one you're on, then how your ways keep to the roads (Shy.Way.Paths).
-- A floor picked holds until you leave where floors overlap, and the way starts from it.
-- Before your floor is known, the foot says the paths. The game's coordinates stand down for either; they show
-- only where this world's ground isn't installed.
-- It doesn't change while the mouse is on it or its list is open: it catches up after.
-- Read when the floor or the paths change (SHY_TERRAIN "floor", "roads"), never by the frame.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors

local F = {
	words = { [0] = "Ground", "Underground", "Upper level" },
	auto = "Let Shy pick",     -- after you picked one: back to Shy working out which
	pathsHead = "Paths",
	pad = 12,           -- the shade's reach past the words
	shade = 0.9,        -- the soft dark behind the words, so they read on snow too
	inset = 3,          -- from the map's bottom edge (the zoom's and the eye's)
	above = Shy.MINIMAP_LEVEL.over,   -- frame levels over the map: above its pins
	fade = 0.35,        -- seconds it takes to fade in or out
	on = false,         -- the skin is on: the foot is ours
	kinds = nil,        -- what the list was made for, so it is made again only on a change
	shown = nil,        -- the foot while it is up (it may still be fading in)
	held = false,       -- a read came while it was in use: done once it's let go
}
ns.Floor = F
local label

-- Why it's that floor: under the one you're on, in its list.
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

-- The words at the foot. Your floor where it's known: dim with a "?" while a guess, gold while yours, plain ground
-- quiet where it's the only floor. Else the paths, dim.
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

-- In use: the mouse on it or its list open. A read waits for it.
local function Busy()
	if not (label and label:IsShown()) then return false end
	return UI.MenuOwner() == label.button or label.button:IsMouseOver()
end

-- Fades the foot in or out, hidden once out. Only while it fades.
local fader = CreateFrame("Frame")
fader:Hide()
fader:SetScript("OnUpdate", function(self, elapsed)
	local goal = F.shown and 1 or 0
	local alpha = label:GetAlpha()
	local step = elapsed / F.fade
	if alpha < goal then alpha = math.min(goal, alpha + step) elseif alpha > goal then alpha = math.max(goal, alpha - step) end
	label:SetAlpha(alpha)
	-- (Hidden only once it has faded out. Coming in it starts at none, and a first frame can take no time.)
	if alpha == 0 and goal == 0 then label:Hide() end
	if alpha == goal then self:Hide() end
end)
F.fader = fader

-- The game's coordinates share the bottom's middle: they stand down while ours is there, and come back while it
-- isn't (no ShyWay, or no ground here). Ours keeps the foot with the game's option on too. The panel's
-- Coordinates shows them instead.
function F.Coords()
	local coords = MinimapCluster.MinimapContainer.PlayerCoords
	if coords then coords:SetAlpha(F.on and F.shown and 0 or 1) end
end

-- Puts the foot up or takes it down. now: at once, no fade.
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

-- A floor or a path picked from the list.
local function Set(value)
	if value == F.auto then
		Shy.Way.Pick(nil)
	elseif type(value) == "number" then
		Shy.Way.Pick(value)
	else
		Shy.Way.SetPaths(value)
		Shy.Settings.Refresh()
	end
end

local function Make()
	-- (Its list centered on the words: down where there's room, else up over the map.)
	label = UI.Dropdown(Minimap, nil, {}, function() return F.look end, Set, { small = true, bare = true, side = "below",
		align = "CENTER", say = Say,
		-- (nil: the list closed. What waited for it is read now.)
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

-- The list: the floors here where there's more than one (why it's that one under yours), then the paths.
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

-- What it says: your floor, how sure in its ink; the paths until it's known. Nothing without ShyWay (or with it off),
-- nor where its ground for this world isn't installed.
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
	-- (Made again only when what it lists changes: which floors, the hand-back, the floor that wears the why.)
	local kinds = tostring(Shy.Way.PATHS) .. (F.many and ((onGround and 0 or "") .. (under and 1 or "") .. (above and 2 or "")
		.. (how == "yours" and "+" or "") .. tostring(look)) or "")
	if kinds ~= F.kinds then
		F.kinds = kinds
		label:SetItems(Items(has))
	else
		label:Refresh()
	end
	Show(true)
end

-- The skin put on or taken off (Minimap.lua). scale: the map's, from the cluster's, so the words keep their size.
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

-- (Also when ShyWay comes or goes, and when a world's ground comes in or you go where there is none.)
Shy:On("SHY_TERRAIN", function(why)
	if why == "floor" or why == "roads" or why == "way" or why == "ground" then F.Read() end
end)
F.entered = CreateFrame("Frame")
F.entered:RegisterEvent("PLAYER_ENTERING_WORLD")
F.entered:SetScript("OnEvent", function() F.Read() end)
