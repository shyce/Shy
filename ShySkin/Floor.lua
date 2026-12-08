-- The minimap's foot: which floor you're on where floors stand over each other (a hill over a cave, a hall
-- under a mountain), else the game's coordinates if you have them switched on, else how your ways keep to the roads.
-- Each is a small dropdown: just the words until the mouse is on it. The floor's are dim with a "?" while it's a
-- guess, and gold while it's yours. A click opens the floors there, why it's that sure under them. A pick holds
-- until you leave where floors overlap, and the way starts from it. The paths are the setting itself (Shy.Way.Paths),
-- each with what it does under its name.
-- One fades into the other. Neither changes while the mouse is on it or its list is open: it catches up after.
-- Read when the floor or the paths change (SHY_TERRAIN "floor", "roads"), never by the frame.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors

local F = {
	words = { [0] = "Ground", "Underground", "Upper level" },
	auto = "Let Shy pick",     -- after you picked one: back to Shy working out which
	pad = 12,           -- the shade's reach past the words
	shade = 0.9,        -- the soft dark behind the words, so they read on snow too
	inset = 3,          -- from the map's bottom edge (the zoom's and the eye's)
	above = Shy.MINIMAP_LEVEL.over,   -- frame levels over the map: above its pins
	fade = 0.35,        -- seconds one takes to fade into the other
	on = false,         -- the skin is on: the foot is ours
	kinds = nil,        -- the floors listed (and whether "Let Shy pick" is), so the list is made again only on a change
	shown = nil,        -- the one at the foot now (it may still be fading in)
	held = false,       -- a read came while one was in use: done once it's let go
}
ns.Floor = F
local label, paths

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

-- The paths' words, in the dim ink: a setting, quieter than where you are.
local function SayPaths(_, item)
	return item and item.text or "Paths", C.dim
end

-- In use: the mouse on it or its list open. A read waits for it.
local function Busy(drop)
	if not (drop and drop:IsShown()) then return false end
	return UI.MenuOwner() == drop.button or drop.button:IsMouseOver()
end

-- Fades the one at the foot in and the other out, each its own alpha, the gone one hidden. Only while it fades.
local fader = CreateFrame("Frame")
fader:Hide()
fader:SetScript("OnUpdate", function(self, elapsed)
	local step, going = elapsed / F.fade, false
	for _, drop in ipairs(F.both) do
		local goal = drop == F.shown and 1 or 0
		local alpha = drop:GetAlpha()
		if alpha < goal then alpha = math.min(goal, alpha + step) elseif alpha > goal then alpha = math.max(goal, alpha - step) end
		drop:SetAlpha(alpha)
		-- (Hidden only once it has faded out. One coming in starts at none too, and a first frame can take no time.)
		if alpha == 0 and goal == 0 then drop:Hide() end
		going = going or alpha ~= goal
	end
	if not going then self:Hide() end
end)
F.fader = fader

-- The game's coordinates share the bottom's middle: they stand down while one of ours is there, and come
-- back while neither is. Switched on in the game's options, they have the foot before the paths: you asked
-- for them, and the paths are in the settings too. Where floors overlap, the floor still has it.
function F.Numbered()
	return GetCVarBool("minimapShowPlayerCoords") == true
end

function F.Coords()
	local coords = MinimapCluster.MinimapContainer.PlayerCoords
	if coords then coords:SetAlpha(F.on and F.shown and 0 or 1) end
end

-- Puts one at the foot (nil: neither). The one coming in stands over the one going, so it takes the mouse.
local function Show(drop, now)
	if F.shown == drop and not now then
		F.Coords()
		return
	end
	F.shown = drop
	F.Coords()
	local level = Minimap:GetFrameLevel() + F.above
	for _, each in ipairs(F.both) do
		local top = each == drop and 2 or 0
		each:SetFrameLevel(level + top)
		each.button:SetFrameLevel(level + top + 1)
		if now then
			each:SetAlpha(each == drop and 1 or 0)
			each:SetShown(each == drop)
		end
	end
	if now then
		fader:Hide()
		return
	end
	if drop and not drop:IsShown() then
		drop:SetAlpha(0)
		drop:Show()
	end
	fader:Show()
end

local function Foot(items, get, set, foot, say)
	-- (Its list centered on the words: down where there's room, else up over the map.)
	local drop = UI.Dropdown(Minimap, nil, items, get, set, { small = true, bare = true, side = "below", align = "CENTER", foot = foot, say = say,
		-- (nil: the list closed. What waited for it is read now.)
		preview = function(value) if value == nil and F.held then F.Read() end end })
	drop.text = drop.button.text
	drop.shade = drop:CreateTexture(nil, "BACKGROUND")
	drop.shade:SetTexture(Shy.MEDIA .. "Glow")
	drop.shade:SetPoint("TOPLEFT", -F.pad, F.pad / 2)
	drop.shade:SetPoint("BOTTOMRIGHT", F.pad, -F.pad / 2)
	drop.shade:SetVertexColor(0, 0, 0, F.shade)
	drop.button:HookScript("OnLeave", function() if F.held then F.Read() end end)
	drop:Hide()
	return drop
end

local function Make()
	label = Foot({}, function() return F.look end, function(value)
		if value == F.auto then Shy.Way.Pick(nil) else Shy.Way.Pick(value) end
	end, Why, Say)
	paths = Foot(Shy.Way.PATHS, function() return Shy.Way.Paths() end, function(value)
		Shy.Way.SetPaths(value)
		Shy.Settings.Refresh()
	end, nil, SayPaths)
	F.label, F.paths, F.both, F.choices = label, paths, { label, paths }, Shy.Way.PATHS
end

-- What it says: the floor, how sure in its ink, where there's more than one; else the paths. Neither without ShyWay
-- (or with it off), nor where its ground for this world isn't installed.
function F.Read()
	if not label then return end
	if Busy(label) or Busy(paths) then
		F.held = true
		return
	end
	F.held = false
	local look, how, by, onGround, under, above = Shy.Way.Floor()
	F.look, F.how, F.by = look, how, by
	if not F.on then
		Show(nil, true)
		return
	end
	if how == nil then
		-- (The choices as ShyWay has them, should it have come after this list was made.)
		if F.choices ~= Shy.Way.PATHS then
			F.choices = Shy.Way.PATHS
			paths:SetItems(F.choices)
		end
		paths:Refresh()
		-- (Only where the land here is known: else no way keeps to a road. Not over the coordinates you asked for.)
		Show(not F.Numbered() and Shy.Way.Has(select(8, GetInstanceInfo())) and paths or nil)
		return
	end
	Show(label)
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

-- The skin put on or taken off (Minimap.lua). scale: the map's, from the cluster's, so the words keep their size.
function F.Seat(on, scale)
	F.on = on
	if on and not label then Make() end
	if not label then return end
	if on then
		for _, drop in ipairs(F.both) do
			drop:SetScale(1 / (scale or 1))
			drop:ClearAllPoints()
			drop:SetPoint("BOTTOM", Minimap, "BOTTOM", 0, F.inset)
		end
	end
	F.Read()
end

-- (Also when ShyWay comes or goes, and when a world's ground comes in or you go where there is none.)
Shy:On("SHY_TERRAIN", function(why)
	if why == "floor" or why == "roads" or why == "way" or why == "ground" then F.Read() end
end)
F.entered = CreateFrame("Frame")
F.entered:RegisterEvent("PLAYER_ENTERING_WORLD")
F.entered:RegisterEvent("CVAR_UPDATE")   -- (the game's switch for its coordinates, turned in its options)
F.entered:SetScript("OnEvent", function(_, event, name)
	if event ~= "CVAR_UPDATE" or name == "minimapShowPlayerCoords" then F.Read() end
end)
