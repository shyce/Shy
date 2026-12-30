-- Healing still to come from your heals over time (ShyHots), on a friend's health bar (ns.Mend).
-- Segments sit on the health's end, before incoming heals, so their pale bar never reads as a gap (Plate:HangHeals).
-- Each segment is a plate heal bar (Plate:NewHeal). What doesn't fit past the health's end folds back over it.
-- Health is secret in combat, so the game measures. Max is the unit's max health and value is ShyHots' plain count.

local ADDON, ns = ...
local Theme = Shy.Theme
local Secret = ns.Units.Secret

local SOLID = "Interface\\Buttons\\WHITE8X8"
local SEGS = 3            -- segments per bar. More spells join the last.
local ALPHA = 0.78        -- over missing health or the fill
local DEEP = 0.92         -- share of the school color
local SEAM = 1            -- width of the dark line at a segment's start
local HOLY, NATURE = 2, 8
local SAMPLE_SCHOOL = { DRUID = NATURE, SHAMAN = NATURE }   -- test party: your class's healing school, else holy

local function Build(self)
	local segs = {}
	for i = 1, SEGS do
		local seg = self:NewHeal(SOLID)
		for _, bar in ipairs({ seg, seg.back }) do
			-- Left edge of the fill. That's the end toward the health, or the leading end when folded back.
			local seam = bar:CreateTexture(nil, "OVERLAY")
			seam:SetColorTexture(0, 0, 0, Shy.UI.SEAM_DARK)
			seam:SetWidth(SEAM)
			seam:SetPoint("TOPLEFT", bar.fill, "TOPLEFT", 0, 0)
			seam:SetPoint("BOTTOMLEFT", bar.fill, "BOTTOMLEFT", 0, 0)
			ns.Plate.Over(self.bars.health, seam)
		end
		segs[i] = seg
	end
	self.mend = { segs = segs, used = 0 }
	return self.mend
end

-- `list`: { { school, coming }, ... } oldest first, or nil. `max`: the unit's max health as the game gives it.
local function Draw(self, list, max)
	local mend = self.mend
	local used = list and math.min(#list, SEGS) or 0
	if not Secret(max) and (max == nil or max <= 0) then used = 0 end
	if used == 0 and not mend then return end
	mend = mend or Build(self)
	local after
	-- Only a segment that was showing eases to its new length. One left from the frame's last unit snaps.
	local known = self.memory.mend == true
	for i = 1, used do
		local seg = mend.segs[i]
		local coming = list[i].coming
		if i == used then
			for j = used + 1, #list do coming = coming + list[j].coming end
		end
		self:HangHeal(seg, after)
		local school = list[i].school
		if seg.school ~= school then
			seg.school = school
			local r, g, b = Theme.School(school)
			self:ToneHeal(seg, r * DEEP, g * DEEP, b * DEEP, ALPHA)
		end
		self:FillHeal(seg, coming, max, known and i <= mend.used)
		after = seg
	end
	for i = used + 1, mend.used do self:DropHeal(mend.segs[i]) end
	mend.used = used
	if self.healStart ~= after then
		self.healStart = after
		self:HangHeals()
	end
	self.memory.mend = true
end

-- Test party: a sample member's `hots` are amounts, colored as your own healing.
local sampled = {}
local function SampleList(s)
	if not s.hots then return nil end
	local school = SAMPLE_SCHOOL[UnitClassBase("player")] or HOLY
	for i, coming in ipairs(s.hots) do
		local entry = sampled[i] or {}
		sampled[i] = entry
		entry.school, entry.coming = school, coming
	end
	for i = #s.hots + 1, #sampled do sampled[i] = nil end
	return sampled
end

-- Draws only on friends. The bars take max health raw, even when secret.
local function UpdateMend(self)
	local unit = self.unit
	if not self.heals then return end
	local on = ns.T.db.mend
	local s = self.sample
	-- An empty raid cell has no unit, but its sample still shows them.
	if s and not (unit and UnitExists(unit)) then return Draw(self, on and SampleList(s) or nil, s.max) end
	if not unit then return end
	local heals = Shy.Heals
	local list
	if on and heals.IsOn() and not UnitCanAttack("player", unit) then list = heals.BreakdownOn(unit) end
	if not list and not (self.mend and self.mend.used > 0) then return end
	Draw(self, list, UnitHealthMax(unit))
end

local woven = false
local function Weave(class)
	if woven then return end
	woven = true
	local fitted, updateHeals, sample = class.Fitted, class.UpdateHeals, class.Sample
	class.UpdateMend = UpdateMend
	-- Builds segments ahead for a sampled plate, since the first layout builds none. Frames.lua calls it.
	function class:MendAhead()
		if self.heals and not self.mend and ns.T.db.mend then Build(self) end
	end
	function class:Fitted()
		fitted(self)
		if self.mend then
			for _, seg in ipairs(self.mend.segs) do self:SizeHeal(seg, self.rects.health) end
		end
	end
	function class:UpdateHeals()
		updateHeals(self)
		UpdateMend(self)
	end
	function class:Sample(s)
		sample(self, s)
		UpdateMend(self)
	end
end

local create = ns.Plate.Create
function ns.Plate.Create(owner, kind, defer)
	local self = create(owner, kind, defer)
	Weave(getmetatable(self))
	return self
end

-- Redraws only the frames showing that friend, or any whose GUID is secret.
local function TellAmong(list, guid, all)
	for i = 1, #list do
		local plate = rawget(list[i], "plate")   -- rawget skips plates not built yet. They draw when built.
		-- A plate with no rects isn't laid out yet. It draws when it shows.
		if plate and plate.heals and plate.unit and plate.rects then
			if all then
				UpdateMend(plate)
			else
				local shows = UnitGUID(plate.unit)
				if Secret(shows) or shows == guid then UpdateMend(plate) end
			end
		end
	end
end

local function Told(guid)
	local all = guid == nil or Secret(guid)
	TellAmong(ns.Frames.list, guid, all)
	if ns.Raid then TellAmong(ns.Raid.cells, guid, all) end
end
Shy:On("SHY_HOTS", Told)

-- Call when the setting changes. Every frame redraws.
function ns.Mend()
	Told()
end
