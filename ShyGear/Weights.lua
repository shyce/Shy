-- Stat weights, in the /shy window's Play room, folded under its head (the core's fold) by default. The head reads
-- as your priority: your best three stats in order, brightest first ("Strength › Crit › Hit"), and at its right
-- a mark for each of your specs, the one you're in lit. Open: tabs for each build of your class and each role: the
-- one gear is weighed for now ticked in the accent, your other talent group's ticked dim. Any of them can be looked
-- at and changed without changing talents. Under them, What matters: the stats that count for you as families,
-- best first, every bar on one scale (worth per room on an item). Every stat: each stat in its group, a slider each,
-- in points of your best main stat. On both, the tick under a groove is what it was worked out to be worth from your
-- character, the knob what counts. Moving a knob makes it yours; the arrow at its end takes it back.

local ADDON, ns = ...
local T = ns.T
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

-- WIDE: a page this wide or more holds two columns; GAP between them. ROW: a stat's row, CAP the line under a
-- capped one's name. GROUP: a group's caption and the air over it. TOOL: the find box and the pill's row. LEAD: air
-- under the tabs and the lead. RESET: its button. FIND, SHOW: the find box and the pill. UNDO: the arrow's button.
-- TICK: the worked-out mark. LEAST: a weight under this (points of your best main stat) is worth nothing.
-- SNAP: a knob let go this near the tick (a share of the slider) goes back to worked out.
-- FIRST: the stats the head's priority names.
local L = {
	WIDE = 720, GAP = 36, ROW = 24, CAP = 12, GROUP = 30, TOOL = 28, LEAD = 10, RESET = 96, FIND = 200, SHOW = 220,
	UNDO = 18, TICK_W = 2, TICK_H = 5, LEAST = 0.02, SNAP = 0.015, NAME_AIR = 12, FOOT = 12, FIRST = 3,
}
-- The two ways to look: the stats that matter, ranked and read as families (a rating and its percent, every kind
-- of attack or spell power), or every stat on its own slider.
local SHOW = { "What matters", "Every stat" }
-- Stats a ranking leaves out: a weapon's damage is weighed in its own units, and the rest is on few items.
local APART = { weapon = true, versus = true, skill = true, resist = true }
-- MATTERS: a family worth less than this share of the best one is left to Every stat.
local MATTERS = 0.05

local function FamilyCmp(a, b)
	if a.worth ~= b.worth then return a.worth > b.worth end
	return a.key < b.key
end

-- The stats that matter, as families, best first: { key, name, room (of its first stat), auto and worth (per
-- room on an item: worked out, and what counts), own (any of it is yours), members (its rows), cap }.
local function Families(scale)
	local byKey, list = {}, {}
	for _, data in ipairs(scale.rows) do
		local entry = ns.STAT_BY[data.key]
		if not APART[data.group] and data.counted then
			local fam = byKey[entry.family]
			if not fam then
				local head = ns.STAT_BY[entry.family]
				fam = { key = entry.family, name = ns.StatOf(entry.family), room = head.room, auto = 0, worth = 0,
					own = false, members = {} }
				byKey[entry.family] = fam
				list[#list + 1] = fam
			end
			fam.auto = max(fam.auto, data.auto * entry.room)
			fam.worth = max(fam.worth, data.weight * entry.room)
			fam.own = fam.own or data.own ~= nil
			fam.cap = fam.cap or data.cap
			fam.members[#fam.members + 1] = data
		end
	end
	table.sort(list, FamilyCmp)
	local best = list[1] and list[1].worth or 0
	local out = {}
	for _, fam in ipairs(list) do
		if fam.own or (fam.worth > 0 and fam.worth >= best * MATTERS) then out[#out + 1] = fam end
	end
	return out
end

-- A spec's best stats in order, each a step dimmer than the last: "Strength › Crit › Hit".
local priInk = { 0, 0, 0 }
local priOut = {}

local function Priority(scale)
	local n = 0
	for i, fam in ipairs(Families(scale)) do
		local t = (i - 1) / max(1, L.FIRST - 1)
		priInk[1] = C.text[1] + (C.dim[1] - C.text[1]) * t
		priInk[2] = C.text[2] + (C.dim[2] - C.text[2]) * t
		priInk[3] = C.text[3] + (C.dim[3] - C.text[3]) * t
		n = i
		priOut[n] = UI.Wrap(priInk, fam.name)
		if i == L.FIRST then break end
	end
	if n == 0 then return "" end
	return table.concat(priOut, UI.Wrap(C.dim, "  ›  "), 1, n)
end

-- A weight's figure: two digits that mean something (4.7, 0.46, 0.033), whole from ten up.
local function Figure(v)
	if v >= 10 then return ("%.0f"):format(v) end
	if v >= 1 then return ("%.1f"):format(v) end
	return (v < 0.1 and "%.3f" or "%.2f"):format(v)
end
local function Format() return Figure end

local ROUND_STEPS = { 1, 1.5, 2, 3, 5, 7.5, 10 }

-- A round top for a slider: 1, 1.5, 2, 3, 5 or 7.5 times a power of ten, at or over what it must reach.
local function Round(need)
	if need <= 0 then return 1 end
	local ten = 10 ^ floor(math.log(need) / math.log(10))
	for _, k in ipairs(ROUND_STEPS) do
		if k * ten >= need - 1e-9 then return k * ten end
	end
	return need
end

-- The top of a slider: the stat's own, or more where its worth reaches past it. Kept to 1, 2 or 5 times a power
-- of ten, so the ends read plainly. Your own weight never stretches it: a knob dragged to the end stays there
-- (only a saved weight already past the top makes room for itself).
local function Top(entry, auto, own)
	local need = max(entry.top, (auto or 0) * 2, own or 0)
	if need <= entry.top then return entry.top end
	return Round(need)
end

-- The words of a target's lead: whose talents count, and what 1 is.
local function Lead(scale, target)
	local name = scale.name
	local first
	if target.kind == "role" then
		first = ("Weighed for %s."):format(name:lower())
	elseif target.now and target.spec then
		first = ("Weighed for %s, the build you play."):format(name)
	elseif target.spec then
		first = ("%s is your other spec. Its own talents count, so you needn't switch."):format(name)
	else
		first = ("A look at %s with your gear and level. Talents you don't have aren't counted."):format(name)
	end
	local unit = scale.unitName and (" 1 is worth a point of %s."):format(scale.unitName) or ""
	return first .. unit
end

local function Turn()
	if Shy.HubTurn then Shy.HubTurn() end
end

function ns.WeightsSection(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, 1)
	f.byKey = {}
	f.byFamily = {}
	f.captions = {}
	local wide = width >= L.WIDE
	local column = wide and floor((width - L.GAP) / 2) or width
	local nameW, sliderW = 0, column - L.UNDO - 4

	-- Which build or role is open: its target, or nil for what gear is weighed for now.
	f.target = nil
	f.targets = {}

	-- The head it folds under (the room's: Shy.HubFold), told the priority and your specs. Without one (made on its
	-- own) it is always open.
	local function Head(self, asleep)
		local head = self.head
		if not head then return true end
		if asleep then
			head:Lay(head.open, "Gear is off", 0)
			return head.open
		end
		local scale = ns.Scale(nil, true)
		local _, icon = ns.WeighedFor()
		local s1 = icon or 134400   -- (a role has no tree: the game's question mark)
		local other = ns.OtherSpec()
		local s2 = other and (other.icon or 134400) or nil
		local count = s2 and 2 or 1
		for i = 1, count do
			local file = i == 1 and s1 or s2
			local t = head:Mark(i)
			if t.file ~= file then
				t.file = file
				t:SetTexture(file)
				t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			end
		end
		-- (Lay first: marks it lays out are shown, and only then lit or faint.)
		head:Lay(head.open, scale and Priority(scale) or "", count)
		for i = 1, count do head:Light(i, i == 1) end
		return head.open
	end

	-- Body controls are built on first open refresh so a folded section costs no widgets when Play opens.
	local function EnsureBody(self)
		if self.bodyReady then return end
		-- The widest stat name sets the names' column: none is ever cut.
		local ruler = UI.Text(self, "", UI.TYPE.note)
		nameW = 0
		for _, entry in ipairs(ns.STATS) do
			ruler:SetText(ns.StatOf(entry.key))
			nameW = max(nameW, ruler:GetUnboundedStringWidth() or 0)
		end
		ruler:Hide()
		nameW = math.ceil(nameW) + L.NAME_AIR
		sliderW = column - nameW - L.UNDO - 4
		Turn()

		self.tabs = UI.Tabs(self, { "" }, function(i)
			local t = self.targets[i]
			if self.laying then return end   -- (the open tab selected as the tabs are laid)
			if t and t.target ~= self.target then
				self.target = t.target
				self:Refresh()
			end
		end, nil, UI.TYPE.label)
		self.tabs:SetPoint("TOPLEFT")
		self.tabs:SetPoint("RIGHT")
		self.tabs:SetRoom(width)

		self.lead = UI.Text(self, "", UI.TYPE.note, false, C.dim)
		self.lead:SetJustifyH("LEFT")
		self.reset = UI.Button(self, "Reset all", L.RESET, function() ns.ResetScale(self:Target()) end)
		Turn()

		self.find = UI.SearchBox(self, L.FIND, { placeholder = "Find a stat", onChange = function(text)
			self.query = text and text ~= "" and text:lower() or nil
			self:Refresh()
		end })
		self.show = UI.Segmented(self, SHOW, function() return self.every and 2 or 1 end, function(i)
			self.every = i == 2
			self:Refresh()
		end, { width = L.SHOW })
		Turn()

		for _, group in ipairs(ns.STAT_GROUPS) do
			self.captions[group.key] = Shy.Hub.Caption(self, column, group.name)
			Turn()
		end
		self.none = UI.Text(self, "No stat matches.", UI.TYPE.note, false, C.dim)
		self.foot = UI.Text(self, "", UI.TYPE.small, false, C.dim)
		self.foot:SetJustifyH("LEFT")
		self.foot:SetWidth(width)
		self.bodyReady = true
	end

	-- A stat's row, made when first shown and again when its slider needs a longer reach.
	local function Row(entry, top)
		local row = CreateFrame("Frame", nil, f)
		row:SetSize(column, L.ROW)
		row.entry, row.top = entry, top
		row.name = UI.Text(row, ns.StatOf(entry.key), UI.TYPE.note)
		row.name:SetPoint("TOPLEFT", 0, -(L.ROW - 12) / 2)
		row.cap = UI.Text(row, "", UI.TYPE.small, false, C.dim)
		row.cap:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -1)
		row.slider = UI.Slider(row, row.name:GetText(), 0, top, entry.step,
			function() return row.value or 0 end,
			function(v) row.value = v end,
			{ bare = true, format = Format(entry.step), width = sliderW, wheel = false,
				settle = function(v)
					row.value = v
					local data = row.data
					-- Let go on the tick: worked out again.
					local near = data and data.counted and abs(v - data.auto) <= max(entry.step, top * L.SNAP)
					ns.SetScale(f:Target(), entry.key, (not near) and v or nil)
					f:Refresh()
				end })
		row.slider:SetPoint("TOPLEFT", nameW, -(L.ROW - 18) / 2)
		-- What it was worked out to be: a tick just under the groove, like a mark on a ruler.
		row.tick = row:CreateTexture(nil, "ARTWORK")
		row.tick:SetSize(L.TICK_W, L.TICK_H)
		Theme.Paint(row.tick, C.text, 0.75)
		row.undo = UI.GlyphButton(row, Shy.Skin.GLYPH.pageBack, L.UNDO, function()
			ns.SetScale(f:Target(), entry.key, nil)
			f:Refresh()
		end, { tip = { "Worked out", "Back to what this is worth from your character." } })
		row.undo:SetPoint("LEFT", row.slider, "RIGHT", 4, 0)
		return row
	end

	-- Fills a row from the scale's line for its stat.
	local function Fill(row, data)
		row.data = data
		row.value = data.weight
		local own = data.own ~= nil
		local ink = (not data.counted and not own) and C.dim or own and C.head or C.text
		Theme.Ink(row.name, ink)
		row.undo:SetShown(own)
		local cap = data.cap
		if cap then
			local now = ("%.1f"):format(min(cap.now, cap.most)):gsub("%.0$", "")
			row.cap:SetText(("%s%% of the %d%% you need"):format(now, cap.most))
		end
		row.cap:SetShown(cap ~= nil)
		row:SetHeight(L.ROW + (cap and L.CAP or 0))
		row.slider:Refresh()
		local groove = row.slider.slider
		local knob, room = groove:GetHeight() or 0, groove:GetWidth() or 0
		row.tick:ClearAllPoints()
		row.tick:SetShown(data.counted)
		row.tick:SetPoint("TOP", groove, "LEFT", knob / 2 + min(1, max(0, data.auto) / row.top) * (room - knob), -knob / 2 - 1)
	end

	-- A family's row in What matters. Every bar is on one scale (worth per room on an item), so a longer bar is
	-- worth more; the figure is one point's worth. Moving a knob scales every stat of the family alike.
	local function FamilyRow(key, top)
		local row = CreateFrame("Frame", nil, f)
		row:SetSize(column, L.ROW)
		row.top = top
		row.name = UI.Text(row, ns.StatOf(key), UI.TYPE.note)
		row.name:SetPoint("TOPLEFT", 0, -(L.ROW - 12) / 2)
		row.cap = UI.Text(row, "", UI.TYPE.small, false, C.dim)
		row.cap:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -1)
		row.slider = UI.Slider(row, row.name:GetText(), 0, top, top / 200,
			function() return row.value or 0 end,
			function(v) row.value = v end,
			{ bare = true, format = function(v) return Figure(v / (row.fam and row.fam.room or 1)) end,
				width = sliderW, wheel = false,
				settle = function(v)
					row.value = v
					local fam = row.fam
					if not fam then return end
					local set = {}
					-- Let go on the tick: worked out again.
					local back = abs(v - fam.auto) <= top * L.SNAP
					for _, data in ipairs(fam.members) do
						if back then
							set[data.key] = false
						elseif fam.auto > 0 then
							set[data.key] = data.auto > 0 and data.auto * v / fam.auto or false
						elseif data.key == fam.key then
							set[data.key] = v / fam.room
						end
					end
					ns.SetScales(f:Target(), set)
					f:Refresh()
				end })
		row.slider:SetPoint("TOPLEFT", nameW, -(L.ROW - 18) / 2)
		row.tick = row:CreateTexture(nil, "ARTWORK")
		row.tick:SetSize(L.TICK_W, L.TICK_H)
		Theme.Paint(row.tick, C.text, 0.75)
		row.undo = UI.GlyphButton(row, Shy.Skin.GLYPH.pageBack, L.UNDO, function()
			local set = {}
			for _, data in ipairs(row.fam.members) do set[data.key] = false end
			ns.SetScales(f:Target(), set)
			f:Refresh()
		end, { tip = { "Worked out", "Back to what this is worth from your character." } })
		row.undo:SetPoint("LEFT", row.slider, "RIGHT", 4, 0)
		return row
	end

	local function FillFamily(row, fam)
		row.fam = fam
		row.value = min(fam.worth, row.top)
		Theme.Ink(row.name, fam.own and C.head or C.text)
		row.undo:SetShown(fam.own)
		local cap = fam.cap
		if cap then
			local now = ("%.1f"):format(min(cap.now, cap.most)):gsub("%.0$", "")
			row.cap:SetText(("%s%% of the %d%% you need"):format(now, cap.most))
		end
		row.cap:SetShown(cap ~= nil)
		row:SetHeight(L.ROW + (cap and L.CAP or 0))
		row.slider:Refresh()
		local groove = row.slider.slider
		local knob, room = groove:GetHeight() or 0, groove:GetWidth() or 0
		row.tick:ClearAllPoints()
		row.tick:SetShown(fam.auto > 0)
		row.tick:SetPoint("TOP", groove, "LEFT", knob / 2 + min(1, fam.auto / row.top) * (room - knob), -knob / 2 - 1)
	end

	function f:Target() return self.target end

	-- Whether a stat's row shows: it matches what you look for, and is worth something or yours (or every stat
	-- is asked for).
	local function Shows(self, data)
		if self.query then return data.name:lower():find(self.query, 1, true) ~= nil end
		-- (Against a kind of creature is on a rare item or two: there only with every stat asked for, or set.)
		return self.every or data.own ~= nil or (data.counted and data.auto >= L.LEAST and data.group ~= "versus")
	end

	-- The tabs as the targets are now, the open one selected.
	local function Tabs(self)
		local targets = ns.ScaleTargets()
		self.targets = targets
		local labels, open = {}, nil
		for i, t in ipairs(targets) do
			labels[i] = t.name
			if (self.target == nil and t.now) or t.target == self.target then open = i end
		end
		local said = table.concat(labels, "\n")
		if said ~= self.said then
			self.said = said
			self.tabs:SetLabels(#labels > 0 and labels or { ns.FOCUS_NAME.melee })
		end
		local active = C_SpecializationInfo.GetActiveSpecGroup()
		for i, t in ipairs(targets) do
			local mark = t.spec and Shy.Skin.GLYPH.tick or nil
			self.tabs:SetMark(i, mark, t.spec == active and Theme.Accent or C.dim)
			self.tabs:SetCount(i, t.own > 0 and t.own or nil)
		end
		if open and self.tabs.selected ~= open then
			self.laying = true
			self.tabs:Select(open)
			self.laying = false
		end
		return open and targets[open] or { kind = "build", now = true }
	end

	-- Groups laid in one column, or two whose heights are as even as they can be without reordering.
	local function Columns(heights)
		local total = 0
		for _, h in ipairs(heights) do total = total + h end
		if not wide then return #heights end
		local best, split, run = math.huge, #heights, 0
		for i = 0, #heights do
			if i > 0 then run = run + heights[i] end
			local tallest = max(run, total - run)
			if tallest < best then best, split = tallest, i end
		end
		return split
	end

	local function RunRefresh(self)
		local asleep = Shy.Asleep(T)
		-- Folded: the head says it all. (The room hides it then, and shows it as it opens: OnShow reads it again.)
		if not Head(self, asleep) then return end
		EnsureBody(self)
		local scale = not asleep and ns.Scale(self.target, not self.every and not self.query) or nil
		local target = not asleep and Tabs(self) or nil
		self.tabs:SetShown(not asleep)
		local why = asleep and "Gear marks are off. Turn Gear on in Parts to weigh your upgrades."
			or not scale and "Your stats are hidden in this fight. This fills in after it."
		self.lead:SetText(why or Lead(scale, target))
		self.lead:ClearAllPoints()
		self.lead:SetPoint("TOPLEFT", 0, asleep and 0 or -(self.tabs:GetHeight() + L.LEAD))
		self.lead:SetWidth(width - L.RESET - L.GAP)
		self.reset:ClearAllPoints()
		self.reset:SetPoint("TOPRIGHT", 0, asleep and 0 or -(self.tabs:GetHeight() + L.LEAD - 2))
		self.reset:SetShown(scale ~= nil)
		self.reset:SetUsable(scale ~= nil and scale.own > 0, "Every weight here is worked out.")
		local y = (asleep and 0 or self.tabs:GetHeight() + L.LEAD) + max(self.lead:GetStringHeight() or 12, scale and self.reset:GetHeight() or 0) + L.LEAD
		self.find:SetShown(scale ~= nil)
		self.show:SetShown(scale ~= nil)

		for _, row in pairs(self.byKey) do row:Hide() end
		for _, row in pairs(self.byFamily) do row:Hide() end
		for _, caption in pairs(self.captions) do caption:Hide() end
		self.none:Hide()
		self.foot:Hide()
		if scale and not self.every and not self.query then
			self.find:ClearAllPoints()
			self.find:SetPoint("TOPLEFT", 0, -y)
			self.show:ClearAllPoints()
			self.show:SetPoint("LEFT", self.find, "RIGHT", 12, 0)
			self.show:Refresh()
			y = y + L.TOOL + L.LEAD

			-- What matters: families best first, down one column then the next. One top for every bar.
			-- (The best can be pushed half again past what it is worked out to be.)
			local families = Families(scale)
			self.ranked = families
			local need = 0
			for _, fam in ipairs(families) do need = max(need, fam.auto * 1.5, fam.worth) end
			local top = Round(need)
			local split = wide and math.ceil(#families / 2) or #families
			local tops = { y, y }
			for i, fam in ipairs(families) do
				local side = i > split and 2 or 1
				local row = self.byFamily[fam.key]
				if not row or row.top ~= top then
					if row then row:Hide() end
					Turn()
					row = FamilyRow(fam.key, top)
					self.byFamily[fam.key] = row
				end
				FillFamily(row, fam)
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", side == 2 and column + L.GAP or 0, -tops[side])
				row:Show()
				tops[side] = tops[side] + row:GetHeight()
			end
			y = max(tops[1], tops[2])
			self.foot:SetText("Longer bars are worth more, for what an item carries of each. The figure is one point's"
				.. " worth, the tick what it's worth from your character. Every stat sets each one on its own.")
			self.foot:ClearAllPoints()
			self.foot:SetPoint("TOPLEFT", 0, -(y + L.FOOT))
			self.foot:Show()
			y = y + L.FOOT + (self.foot:GetStringHeight() or 12)
		elseif scale then
			self.find:ClearAllPoints()
			self.find:SetPoint("TOPLEFT", 0, -y)
			self.show:ClearAllPoints()
			self.show:SetPoint("LEFT", self.find, "RIGHT", 12, 0)
			self.show:Refresh()
			y = y + L.TOOL + L.LEAD

			-- The rows each group shows, then the groups shared between the columns.
			local groups, heights, dim = {}, {}, false
			local byGroup = {}
			for _, data in ipairs(scale.rows) do
				if Shows(self, data) then
					byGroup[data.group] = byGroup[data.group] or {}
					table.insert(byGroup[data.group], data)
				end
			end
			for _, group in ipairs(ns.STAT_GROUPS) do
				local list = byGroup[group.key]
				if list then
					local h = L.GROUP
					for _, data in ipairs(list) do
						h = h + L.ROW + (data.cap and L.CAP or 0)
						dim = dim or (not data.counted and data.own == nil)
					end
					groups[#groups + 1] = { key = group.key, list = list }
					heights[#heights + 1] = h
				end
			end
			local split = Columns(heights)
			local tops = { y, y }
			for i, group in ipairs(groups) do
				local side = (wide and i > split) and 2 or 1
				local x = side == 2 and column + L.GAP or 0
				local caption = self.captions[group.key]
				caption:ClearAllPoints()
				caption:SetPoint("TOPLEFT", x, -(tops[side] + L.GROUP - 18))
				caption:Show()
				tops[side] = tops[side] + L.GROUP
				for _, data in ipairs(group.list) do
					local entry = ns.STAT_BY[data.key]
					local top = Top(entry, data.auto, data.own)
					local row = self.byKey[data.key]
					if not row or row.top < top then
						if row then row:Hide() end
						Turn()
						row = Row(entry, top)
						self.byKey[data.key] = row
					end
					Fill(row, data)
					row:ClearAllPoints()
					row:SetPoint("TOPLEFT", x, -tops[side])
					row:Show()
					tops[side] = tops[side] + row:GetHeight()
				end
			end
			y = max(tops[1], tops[2])
			if #groups == 0 then
				self.none:ClearAllPoints()
				self.none:SetPoint("TOPLEFT", 0, -y)
				self.none:Show()
				y = y + L.ROW
			end
			self.foot:SetText("The tick under each slider is what that stat is worth from your character. It moves as you level and gear up."
				.. (dim and " Dim stats aren't worked out. They count once you set them." or ""))
			self.foot:ClearAllPoints()
			self.foot:SetPoint("TOPLEFT", 0, -(y + L.FOOT))
			self.foot:Show()
			y = y + L.FOOT + (self.foot:GetStringHeight() or 12)
		end
		if floor(y) ~= floor(self:GetHeight() or 0) then
			self:SetHeight(y)
			if Shy.Hub and Shy.Hub.Grew then Shy.Hub.Grew() end
		end
	end

	function f:Refresh()
		if self.refreshing then
			self.dirty = true
			return
		end
		self.refreshing = true
		repeat
			self.dirty = false
			RunRefresh(self)
		until not self.dirty
		self.refreshing = false
	end

	-- Your stats, gear, talents or what gear is weighed for changed: read again while it (or its head) shows.
	Shy:On("SHY_GEAR", function()
		if f:IsVisible() or (f.head and f.head:IsVisible()) then f:Refresh() end
	end)
	f:SetScript("OnShow", function(self) self:Refresh() end)
	return f
end

-- Opened from elsewhere (the Settings row, the auction house's Upgrades): the room at this section, open (picked on
-- the rail it opens), at a target or what gear is weighed for now.
-- (asked: a target for the section the room makes next, when it isn't made yet.)
function ns.OpenWeights(target)
	local section = ns.weights
	if section then
		section.target = target
		if section.head and section.head.open and section:IsVisible() then section:Refresh() end
	else
		ns.asked = target
	end
	Shy.Hub.OpenAt("play", ns.WEIGHTS_HEAD)
end

Shy.HubSection("play", function(page, top)
	local head, holder = Shy.HubFold(page, top, ns.WEIGHTS_HEAD)
	local section = ns.WeightsSection(holder, page.width)
	section.head = head
	section.target, ns.asked = ns.asked, nil
	head:Hold(section)
	ns.weights = section
	Turn()
	section:Refresh()
	return holder, function() section:Refresh() end
-- (Right under what you play, folded: its head is your priority, its weights open in place.)
end, 6)
