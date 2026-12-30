-- The damage your DoTs still have to deal (from ShyDots), on the health bars of your target, focus, target's target and
-- bosses (ns.Doom). ShyCore draws the marks (Skin.DotMarks), the same as on nameplates. This file decides when a frame shows
-- them and where the check mark goes: the bar's right end, clear of a portrait ring there, level with the health number.
-- When the number is at that end, the check mark is left of it, as on nameplates.

local ADDON, ns = ...
local Skin = Shy.Skin
local Secret = ns.Units.Secret

local ENEMIES = { target = true, focus = true, targettarget = true, boss = true }

local function Build(self)
	local health = self.bars.health   -- already clips its children for incoming heals
	self.doom = Skin.DotMarks(health, {
		level = self.owner:GetFrameLevel() + ns.Plate.LEVELS.doom,   -- over the incoming heals, under the marks
		over = self.overlay,
		dress = function(...) ns.Plate.Over(health, ...) end,
	})
	self.doom.rows, self.doom.count = {}, 0
end

-- Puts the check mark at the bar's right end, or left of the number when that is there. A right-aligned number is a
-- chain of font strings growing left from segs[1]. A split number with its main part on the left has healthSplit on the
-- right (AnchorSegs and EnsureSplit in Plate.lua).
local function PlaceCheck(self)
	local segs, side, size = self.healthSegs, self.healthSide, self.healthPoints
	if not (segs and side and size) then return end
	local number
	if side == "right" then number = segs[#segs] elseif self.splitOn then number = self.healthSplit end
	if number then
		self.doom:Place(size, number, "LEFT", 0, -self.healthUnder)
	else
		self.doom:Place(size, self.bars.health, "RIGHT", -self.healthRight, self.healthRise - self.healthUnder)
	end
end

-- Caches what ShyDots last returned, which changes only on SHY_DOTS. Reads it again for a new GUID or while doom.dirty
-- is set. Returns doom.rows (doom.count of them) and the total, or nil when there's none or the GUID is secret.
local function Coming(doom, unit, dots)
	local guid = UnitGUID(unit)
	if guid == nil or Secret(guid) then
		doom.guid, doom.total = nil, nil
		return nil
	end
	if guid ~= doom.guid or doom.dirty then
		doom.guid, doom.dirty = guid, nil
		local list, total = dots:BreakdownOn(unit)
		local rows, n = doom.rows, list and #list or 0
		for i = 1, n do
			local row = rows[i]
			if not row then
				row = {}
				rows[i] = row
			end
			row.school, row.coming = list[i].school, list[i].coming
		end
		doom.count, doom.total = n, list and total or nil
	end
	if not doom.total then return nil end
	return doom.rows, doom.total
end

-- Runs on every health change.
local function UpdateDoom(self)
	local doom = self.doom
	if not doom then return end
	local unit, dots = self.unit, Shy.addons.Dots
	local list, total
	if unit and ns.T.db.doom and dots and dots:IsOn() and UnitCanAttack("player", unit) then
		list, total = Coming(doom, unit, dots)
	else
		doom.guid = nil   -- read again once the unit can have marks
	end
	if list then doom:Draw(unit, list, doom.count, total) else doom:Clear() end
end

local woven = false
local function Weave(class)
	if woven then return end
	woven = true
	local fitted, hangWords, updateHealth = class.Fitted, class.HangWords, class.UpdateHealth
	class.UpdateDoom = UpdateDoom
	function class:Fitted()
		fitted(self)
		if self.doom then self.doom:Fit(self.rects.health[3]) end
	end
	function class:HangWords(mirrored)
		hangWords(self, mirrored)
		if self.doom then PlaceCheck(self) end
	end
	function class:UpdateHealth()
		updateHealth(self)
		UpdateDoom(self)
	end
end

local create = ns.Plate.Create
function ns.Plate.Create(owner, kind, defer)
	local self = create(owner, kind, defer)
	Weave(getmetatable(self))
	if ENEMIES[kind] then
		Build(self)
		-- `create` can lay the frame out, before the marks exist.
		if self.rects then self.doom:Fit(self.rects.health[3]) end
		PlaceCheck(self)
	end
	return self
end

-- Marks the frames showing that mob dirty, or all of them for a secret GUID. They redraw once on the next frame.
local due = false
local function Each(fn)
	for _, frame in ipairs(ns.Frames.list) do
		local plate = rawget(frame, "plate")   -- rawget skips plates not built yet
		if plate and plate.doom and plate.unit then fn(plate) end
	end
end
local function Asked(plate)
	if plate.doom.dirty then UpdateDoom(plate) end
end
local Pass = Shy.Clocked("frames: damage to come", function()
	due = false
	Each(Asked)
end)
local function Told(guid)
	local all = guid == nil or Secret(guid)
	for _, frame in ipairs(ns.Frames.list) do
		local plate = rawget(frame, "plate")
		local doom = plate and plate.doom
		if doom and (all or doom.guid == guid) then doom.dirty = true end
	end
	if due then return end
	due = true
	C_Timer.After(0, Pass)
end
Shy:On("SHY_DOTS", Told)

-- Call when the setting changes. Every frame redraws now.
local function Again(plate)
	plate.doom.dirty = true
	UpdateDoom(plate)
end
function ns.Doom()
	Each(Again)
end
