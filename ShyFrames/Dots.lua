-- Damage still to come from your damage over time (ShyDots), on the target, focus and target's target bars (ns.Doom).
-- Segments run from the fill's end back toward the bar's start. Once they reach it a check lights on the left edge.
-- The name never moves for the check. Whether it's lit can be secret, so making room would leave a gap.
-- Health is secret in combat, so the game compares. Each segment is a reverse-fill bar of max health and damage.
-- The check rides a long bar of health left and damage, in a clipped window that shows only its last few units.
-- So the check comes into view only when the damage reaches the health.
-- Every piece anchors to the fill's corners in whole units, so nothing lands between pixels.

local ADDON, ns = ...
local L = ns.Layout
local UI, Theme = Shy.UI, Shy.Theme
local Secret = ns.Units.Secret

local SOLID = "Interface\\Buttons\\WHITE8X8"
local CHECK = 10          -- check size
local REACH = 2000        -- width of the long bar the check rides
local SEGS = 4            -- segments per bar. More spells join the last.
local ALPHA = 0.7         -- over the fill
local DEEP = 0.88         -- share of the school color, so the live fill stays brightest
local SEAM = 1            -- width of the dark line at a segment's far end
local ENEMIES = { target = true, focus = true, targettarget = true }
local EDGE = -1           -- check center from the bar's start. On the frame's edge, clear of the name.

local function Build(self)
	local health = self.bars.health   -- already clips its children for incoming heals
	local segs = {}
	for i = 1, SEGS do
		local seg = CreateFrame("StatusBar", nil, health)
		seg:SetStatusBarTexture(SOLID)
		seg:SetReverseFill(true)
		seg:SetFrameLevel(self.owner:GetFrameLevel() + ns.Plate.LEVELS.doom)   -- over the incoming heals, under the marks
		if i == 1 then
			seg:SetPoint("TOPRIGHT", health.fill, "TOPRIGHT", 0, 0)
			seg:SetPoint("BOTTOMRIGHT", health.fill, "BOTTOMRIGHT", 0, 0)
		else
			seg:SetPoint("TOPRIGHT", segs[i - 1].fill, "TOPLEFT", 0, 0)
			seg:SetPoint("BOTTOMRIGHT", segs[i - 1].fill, "BOTTOMLEFT", 0, 0)
		end
		seg:SetMinMaxValues(0, 1)
		seg:SetValue(0)
		seg.fill = seg:GetStatusBarTexture()
		seg.seam = seg:CreateTexture(nil, "OVERLAY")
		seg.seam:SetColorTexture(0, 0, 0, UI.SEAM_DARK)
		seg.seam:SetWidth(SEAM)
		seg.seam:SetPoint("TOPLEFT", seg.fill, "TOPLEFT", 0, 0)
		seg.seam:SetPoint("BOTTOMLEFT", seg.fill, "BOTTOMLEFT", 0, 0)
		ns.Plate.Over(health, seg.fill, seg.seam)
		seg:Hide()
		segs[i] = seg
	end

	local gate = CreateFrame("Frame", nil, self.overlay)
	gate:SetSize(CHECK, CHECK)
	gate:SetPoint("CENTER", health, "LEFT", EDGE, 0)
	gate:SetClipsChildren(true)
	gate:Hide()
	local meter = CreateFrame("StatusBar", nil, gate)
	meter:SetSize(REACH, CHECK)
	meter:SetPoint("RIGHT", gate, "RIGHT", 0, 0)
	meter:SetStatusBarTexture(SOLID)
	meter:SetStatusBarColor(0, 0, 0, 0)
	meter:SetMinMaxValues(0, 1)
	meter:SetValue(0)
	local fill = meter:GetStatusBarTexture()
	local light = meter:CreateTexture(nil, "ARTWORK")
	light:SetTexture(Shy.Brand.GLOW)
	light:SetBlendMode("ADD")
	light:SetSize(CHECK * 2, CHECK * 2)
	light:SetPoint("CENTER", fill, "RIGHT", -CHECK / 2, 0)
	local check = meter:CreateTexture(nil, "OVERLAY")
	UI.Mipped(check, Shy.MEDIA .. "GlyphCheck")
	check:SetSize(CHECK, CHECK)
	check:SetPoint("RIGHT", fill, "RIGHT", 0, 0)
	self.doom = { segs = segs, gate = gate, meter = meter, check = check, light = light, rows = {}, count = 0 }

	local c = UI.colors.good
	check:SetVertexColor(c[1], c[2], c[3])
	light:SetVertexColor(c[1] * 0.5, c[2] * 0.5, c[3] * 0.5)
end

-- Caches what ShyDots last said, which changes only on SHY_DOTS. Asks again for a new GUID or once `doom.dirty`.
-- ShyDots can't read a secret GUID, so that returns nil. Else returns the rows (`doom.count` of them) and the total.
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

-- Shows only on enemies. The bars take health raw, even when secret.
local function UpdateDoom(self)
	local doom = self.doom
	if not doom then return end
	local unit, dots = self.unit, Shy.addons.Dots
	local list, total
	if unit and ns.T.db.doom and dots and dots:IsOn() and UnitCanAttack("player", unit) then
		list, total = Coming(doom, unit, dots)
	else
		doom.guid = nil   -- asks again once it can be marked
	end
	local shown = list ~= nil
	local was = doom.gate:IsShown()
	if shown ~= was then doom.gate:SetShown(shown) end
	local used = 0
	if shown then
		local max, hp = UnitHealthMax(unit), UnitHealth(unit)
		local dead = not Secret(max) and max == 0
		local count = doom.count
		used = math.min(count, SEGS)
		for i = 1, used do
			local coming = list[i].coming
			if i == used then
				for j = used + 1, count do coming = coming + list[j].coming end
			end
			local seg = doom.segs[i]
			local r, g, b = Theme.School(list[i].school)
			seg:SetStatusBarColor(r * DEEP, g * DEEP, b * DEEP, ALPHA)
			if dead then
				seg:SetMinMaxValues(0, 1)
				seg:SetValue(0)
			else
				seg:SetMinMaxValues(0, max)
				seg:SetValue(coming)
			end
		end
		if dead then
			doom.meter:SetMinMaxValues(0, 1)
			doom.meter:SetValue(0)
		else
			doom.meter:SetMinMaxValues(0, hp)
			doom.meter:SetValue(total)
		end
	end
	-- Runs on every health change. Segments show or hide only when the count changes.
	if used ~= doom.used then
		doom.used = used
		for i, seg in ipairs(doom.segs) do seg:SetShown(i <= used) end
	end
end

local woven = false
local function Weave(class)
	if woven then return end
	woven = true
	local fitted, updateHealth = class.Fitted, class.UpdateHealth
	class.UpdateDoom = UpdateDoom
	function class:Fitted()
		fitted(self)
		if self.doom then
			for _, seg in ipairs(self.doom.segs) do seg:SetWidth(self.rects.health[3]) end
		end
	end
	function class:UpdateHealth()
		updateHealth(self)
		UpdateDoom(self)
	end
end

local create = ns.Plate.Create
function ns.Plate.Create(owner, kind)
	local self = create(owner, kind)
	Weave(getmetatable(self))
	if ENEMIES[kind] then Build(self) end
	return self
end

-- Marks the frames showing that mob dirty, or all for a secret GUID. They redraw once on the next frame.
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
