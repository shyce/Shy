-- The damage your DoTs still have to deal (from ShyDots), drawn on a nameplate's health bar. ShyCore draws the marks
-- (Skin.DotMarks), the same as on unit frames. This file decides when a plate shows them and where the check mark goes:
-- left of the health number, or at the bar's right end while the number is off.

local ADDON, ns = ...
local L = ns.Layout
local Skin = Shy.Skin

local Doom = {}
ns.Doom = Doom

-- plate.doom is created by Make the first time it's needed. Most plates never need it.
function Doom.Build(plate)
	plate.health:SetClipsChildren(true)   -- the segments stop at the bar's start
end

local function Make(plate)
	plate.doom = Skin.DotMarks(plate.health, { level = plate.health:GetFrameLevel() + 1, over = plate.over })
	Doom.Arrange(plate)
	return plate.doom
end

function Doom.Arrange(plate)
	local doom = plate.doom
	if not doom then return end
	doom:Fit(L.Fill(plate.width, plate:Pixel()))
	local size = L.HEALTH_TEXT or L.TEXT
	doom:Place(size, plate.healthText, "LEFT", 0, -plate:Rise(size))
end

-- Runs on every health change, so frames are touched only when something changed.
function Doom.Update(plate)
	local R, unit, doom = plate.read, plate.unit, plate.doom
	local list, total
	if unit and ns.T.db.doom and plate.mode == "full" and R.CanAttack(unit) then list, total = R.Breakdown(unit) end
	if not list then return Doom.Clear(plate) end
	doom = doom or Make(plate)
	local was = doom.shown
	doom:Draw(unit, list, #list, total)
	if not was then plate:NumberMoved() end
end

function Doom.Clear(plate)
	local doom = plate.doom
	if not doom or not doom.shown then return end
	doom:Clear()
	plate:NumberMoved()
end
