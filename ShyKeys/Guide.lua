-- The How to play guide: which keys to press, in order, at a given level. Pullout.lua has the small version that
-- stays on screen.

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local C, Drawn, ICON, Theme = ns.C, ns.Drawn, ns.ICON, ns.Theme

-- Sizes. `apart` is the gap between the two columns, `most` the steps a column shows.
local PLAY = { row = 32, plate = 22, slot = 22, apart = 24, most = 10, number = 24, pin = 20, glyph = 16 }

-- "SHIFT-BUTTON4" becomes "Shift Mouse 4".
local function Plate(key)
	return (key:gsub("^SHIFT%-", "Shift "):gsub("BUTTON(%d)", "Mouse %1"))
end

local function StepEnter(self)
	if not self.spell then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetSpellByID(self.spell)
	GameTooltip:Show()
end
local function StepLeave() GameTooltip:Hide() end
local function StepSet(self, i, step)
	local spell = step.job and step.spell or nil
	local alert = step.alert and true or false
	local untrained = step.untrained and true or false
	if self.lastI == i and self.lastKey == step.key and self.lastName == step.name and self.lastWhen == step.when
		and self.lastIcon == step.icon and self.lastAlert == alert and self.lastUntrained == untrained
		and self.lastSpell == spell then
		return
	end
	self.lastI, self.lastKey, self.lastName, self.lastWhen = i, step.key, step.name, step.when
	self.lastIcon, self.lastAlert, self.lastUntrained, self.lastSpell = step.icon, alert, untrained, spell
	self.number:Set(i, i == 1)
	-- A gamepad button shows its glyphs instead of a key plate.
	local pad = Keys.IsPad(step.key) and ns.PadPlate ~= nil
	if pad and not self.pad then
		self.pad = ns.PadPlate(self, PLAY.glyph)
		self.pad:SetPoint("LEFT", PLAY.number, 0)
	end
	if self.pad then self.pad:SetShown(pad) end
	self.plate:SetShown(not pad)
	if pad then self.pad:Set(step.key) end
	if self.padded ~= pad then
		self.padded = pad
		self.well:ClearAllPoints()
		self.well:SetPoint("LEFT", pad and self.pad or self.plate, "RIGHT", 8, 0)
	end
	self.key:SetText(step.key and not pad and Plate(step.key) or "-")   -- no key: not trained yet
	self:SetAlpha(untrained and 0.6 or 1)
	self.plate:SetWidth(math.max(PLAY.plate, math.ceil(self.key:GetStringWidth()) + 12))
	self.icon:SetTexture(step.icon or ICON)
	self.name:SetText(step.name)
	self.when:SetText(step.when or "")
	Theme.Ink(self.when, alert and C.alert or C.dim)
	self.name:ClearAllPoints()
	self.name:SetPoint(step.when and "TOPLEFT" or "LEFT", self.well, step.when and "TOPRIGHT" or "RIGHT", 8, step.when and 2 or 0)
	self.name:SetPoint("RIGHT")
	self.spell = spell
end

-- One row: number, key, icon, ability name, and when to press it.
local function Step(parent, width)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(width, PLAY.row)
	row:EnableMouse(true)
	row.number = UI.NumberMark(row, PLAY.pin)
	row.number:SetPoint("CENTER", row, "LEFT", PLAY.number / 2, 0)
	row.plate = CreateFrame("Button", nil, row)
	row.plate:SetHeight(PLAY.plate)
	row.plate:SetPoint("LEFT", PLAY.number, 0)
	UI.KeyPlate(row.plate)
	row.key = UI.Text(row.plate, "", UI.TYPE.note, true, C.head)
	row.key:SetPoint("CENTER")
	row.well = CreateFrame("Frame", nil, row)
	row.well:SetSize(PLAY.slot, PLAY.slot)
	row.well:SetPoint("LEFT", row.plate, "RIGHT", 8, 0)
	row.icon = row.well:CreateTexture(nil, "ARTWORK")
	row.icon:SetAllPoints()
	row.slot = Shy.Slot.New(row.well, { icon = row.icon, size = PLAY.slot, hover = false })
	row.name = UI.Text(row, "", UI.TYPE.label)
	row.name:SetPoint("TOPLEFT", row.well, "TOPRIGHT", 8, 2)
	row.name:SetPoint("RIGHT")
	row.when = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.when:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
	row.when:SetPoint("RIGHT")
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.when:SetJustifyH("LEFT")
	row.when:SetWordWrap(false)
	row:SetScript("OnEnter", StepEnter)
	row:SetScript("OnLeave", StepLeave)
	row.Set = StepSet
	return row
end

-- Rows are slow to build, so Keys.AheadSteps builds spares over several frames while the /shy window is open.
local spare, away = {}, CreateFrame("Frame")
away:Hide()
local function TakeStep(parent, width)
	local row = spare[#spare]
	if not row then return Step(parent, width) end
	spare[#spare] = nil
	row:SetParent(parent)
	row:SetWidth(width)
	return row
end
-- Builds spares for one full guide: two lists and the stance row. Stops at `deadline` (debugprofilestop time) and
-- returns true when there are enough.
function Keys.AheadSteps(deadline)
	while #spare < 2 * PLAY.most + 1 do
		if debugprofilestop() > deadline then return false end
		spare[#spare + 1] = Step(away, 1)
	end
	return true
end

-- Builds the guide. f:Show(level) redraws it. It follows the level slider in Board.lua (SHY_KEYS_LEVEL).
-- `cut` is for the /shy window, which builds its rooms over several frames: Shy.HubTurn ends a turn, and nothing
-- is drawn until the room first calls Show.
function Keys.Guide(parent, width, cut)
	local f = CreateFrame("Frame", nil, parent)
	local column = math.floor((width - PLAY.apart) / 2)
	f.title = UI.Text(f, "", UI.TYPE.card, true, C.head)
	f.title:SetPoint("TOPLEFT")
	f.pull = UI.Button(f, "", 170, function() Keys.ShowGuide(not Keys.GuideShown()) end)
	f.pull:SetPoint("TOPRIGHT", 0, 3)
	local function Pulled() f.pull:SetLabel(Keys.GuideShown() and "Put the guide away" or "Pull out the guide") end
	Pulled()
	Shy:On("SHY_KEYS_GUIDE", Pulled)
	if cut and Shy.HubTurn then Shy.HubTurn() end
	-- What to buy at your trainer. Only shown at your own level.
	f.train = CreateFrame("Frame", nil, f)
	f.train:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -6)
	f.train:SetSize(width, 1)
	f.train.words = UI.Text(f.train, "", UI.TYPE.label, false, C.alert)
	f.train.words:SetPoint("TOPLEFT")
	f.train.words:SetWidth(width)
	f.train.words:SetJustifyH("LEFT")
	f.train:SetScript("OnEnter", function(self) if self.list then Keys.TrainingHover(self, self.list) end end)
	f.train:SetScript("OnLeave", function(self) Shy.Hover.Hide(self) end)
	f.tip = UI.Text(f, "", UI.TYPE.label)
	f.tip:SetPoint("TOPLEFT", f.train, "BOTTOMLEFT", 0, -6)
	f.tip:SetWidth(width)
	f.tip:SetJustifyH("LEFT")
	if cut and Shy.HubTurn then Shy.HubTurn() end
	-- The aura, stance or form your build keeps on. Its row, f.keep, is built when first needed.
	f.keepCaption = UI.Text(f, "", UI.TYPE.note, true, C.dim)
	f.keepCaption:SetPoint("TOPLEFT", f.tip, "BOTTOMLEFT", 0, -14)
	f.lists = {}
	for i, kind in ipairs({ "single", "cleave" }) do
		local list = { kind = kind, rows = {} }
		list.caption = UI.Text(f, i == 1 and "ONE ENEMY" or "SEVERAL ENEMIES", UI.TYPE.note, true, C.dim)
		list.caption:SetPoint("TOPLEFT", f.tip, "BOTTOMLEFT", (i - 1) * (column + PLAY.apart), -14)
		f.lists[i] = list
		if cut and Shy.HubTurn then Shy.HubTurn() end
	end
	local function Row(list, n)
		local row = TakeStep(f, column)
		row:SetPoint("TOPLEFT", list.caption, "BOTTOMLEFT", 0, -6 - (n - 1) * PLAY.row)
		list.rows[n] = row
		return row
	end
	local top = GetMaxLevelForPlayerExpansion()
	local function Yours() return math.max(1, math.min(top, UnitLevel("player"))) end
	-- f.level is the level to show, nil for your own. Your own is never stored as a number, or the guide would stay on
	-- the old level when you level up.
	local function Keep(level) f.level = level ~= Yours() and level or nil end
	-- `level` nil means your own. `kept` skips the redraw if nothing changed (Drawn in Board.lua). `mayCut` allows
	-- ending the /shy window's turn partway, so pass it only from the room's build or refresh code.
	function f:Show(level, kept, mayCut)
		local mine = Keys.Mine()
		level = level or Yours()
		Keep(level)
		if Drawn(self, level, kept) then return end
		if mayCut and Shy.HubTurn then Shy.HubTurn() end
		local play = mine and Keys.Play(mine.jobs, mine.opts, level, mine.addon, Keys.Viewing())
		if mayCut and Shy.HubTurn then Shy.HubTurn() end
		if not play then
			self.title:SetText(mine and "No guide for this class yet" or (Keys.NoneSaid():gsub("%.$", "")))
			self.tip:SetText("")
			for _, list in ipairs(self.lists) do
				list.caption:Hide()
				for _, row in ipairs(list.rows) do row:Hide() end
			end
			self:SetSize(width, 24)
			return
		end
		-- These steps apply until the next level where the guide changes.
		local upto = top
		for at in pairs(Keys.PlayLevels(mine.opts)) do
			if at > play.from and at - 1 < upto then upto = at - 1 end
		end
		local build
		if mine.opts.build then build = select(2, mine.opts.build()) end
		local span = upto > play.from and ("Levels %d to %d"):format(play.from, upto) or ("Level %d"):format(play.from)
		self.title:SetText(span .. (build and (", " .. build) or ""))
		local said
		if level == Yours() then
			if mayCut and Shy.HubTurn then Shy.HubTurn() end
			local list, sum = Keys.Training(play)
			said = Keys.TrainingSays(list, sum)
			self.train.list = list
			if mayCut and Shy.HubTurn then Shy.HubTurn() end
		else
			self.train.list = nil
		end
		self.train.words:SetText(said or "")
		self.train:SetHeight(said and math.ceil(self.train.words:GetStringHeight()) or 1)
		self.train:EnableMouse(said ~= nil)
		self.tip:SetText(play.tip or "")
		local keep = play.keep
		self.keepCaption:SetShown(keep ~= nil)
		if keep and not self.keep then
			if mayCut and Shy.HubTurn then Shy.HubTurn() end
			self.keep = TakeStep(self, column)
			self.keep:SetPoint("TOPLEFT", self.keepCaption, "BOTTOMLEFT", 0, -6)
			if mayCut and Shy.HubTurn then Shy.HubTurn() end
		end
		if self.keep then self.keep:SetShown(keep ~= nil) end
		if keep then
			self.keepCaption:SetText(("YOUR %s"):format(keep.word:upper()))
			self.keep:Set("", keep)
			if mayCut and Shy.HubTurn then Shy.HubTurn() end
		end
		local most = 0
		for i, list in ipairs(self.lists) do
			local steps = play[list.kind]
			list.caption:ClearAllPoints()
			list.caption:SetPoint("TOPLEFT", keep and self.keep or self.tip, "BOTTOMLEFT", (i - 1) * (column + PLAY.apart), keep and -8 or -14)
			list.caption:Show()
			local shown = math.min(#steps, PLAY.most)
			for n = 1, math.max(shown, #list.rows) do
				local step = n <= shown and steps[n] or nil
				if step and not list.rows[n] and mayCut and Shy.HubTurn then Shy.HubTurn() end
				local row = list.rows[n] or (step and Row(list, n))
				if row then
					row:SetShown(step ~= nil)
					if step then row:Set(n, step) end
					if mayCut and Shy.HubTurn then Shy.HubTurn() end
				end
			end
			most = math.max(most, shown)
		end
		local kept = keep and (14 + 14 + 6 + PLAY.row - 6) or 0
		self:SetSize(width, 24 + 6 + self.train:GetHeight() + 6 + math.ceil(self.tip:GetStringHeight()) + kept + 14 + 14 + 6 + most * PLAY.row)
	end
	-- Several guides can exist at once. A hidden one only stores the level and draws when it's shown.
	Shy:On("SHY_KEYS_LEVEL", function(level)
		if f:IsVisible() and (not cut or f.drawn) then f:Show(level, true) else Keep(level) end
	end)
	Shy:On("SHY_KEYS_STANCE", function()
		if f:IsVisible() and (not cut or f.drawn) then f:Show(f.level) end
	end)
	Shy:On("SHY_KEYS_SCHEME", function()
		if f:IsVisible() and (not cut or f.drawn) then f:Show(f.level, true) end
	end)
	-- Your gold decides what the training line says, so the next Show has to redraw. Keep f.drawn itself: the handlers
	-- above read it to know if the guide has been drawn yet.
	Shy:On("SHY_MONEY", function()
		if f.drawn then f.drawn.what = nil end
	end)
	f:SetScript("OnShow", function(self)
		if not cut or self.drawn then self:Show(self.level, true) end
	end)
	if not cut then f:Show() else f:SetSize(width, 24) end
	return f
end

-- Used by later files.
ns.Plate = Plate
