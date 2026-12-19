-- The alert list, in the /shy window's Play room: every spell of yours that can tell you something, by what
-- you'd look for (what procs, your rotation, your defensives, your cooldowns), found as you type. A row is the
-- spell's picture, its name and what it tells you now. A click opens its choices: when, and with what. Pointing
-- at a row lights the spell's own icon on your screen, so you see where the light will be.
--
--   Shy.Alerts.Section(parent, width, at) -> frame   frame:Refresh() (read again), frame:Fresh() (only if the rules
--                                                 changed). at: made in turns in a room of the /shy window
--   /shy alerts

local Shy = Shy
local UI, A = Shy.UI, Shy.Alerts
local C = UI.colors

-- A spell's row, a group's name, the rows held for the list before it is read, and the least it stands (room for
-- what it says when nothing is found). The list is whole, as part of the page.
local ROW, HEAD, ROWS, LEAST = 26, 20, 12, 3
local ICON, PIP = 18, 5
local WORDS, SEARCH, GAP = 18, 28, 6
local FIND = 240                     -- the search box's width
local CROP = 0.08                    -- a spell picture's own border, cut away

local function Sound(key)
	for _, sound in ipairs(A.SOUNDS) do
		if sound.key == key then return sound.text end
	end
	return "None"
end

-- Whether the Spell alerts setting is on.
local function Switched()
	return Shy.Settings.Value("Core", "alerts") == true
end

local WORDS_ON = "Click a spell to pick what tells you. Point at one to see where it lights."
local WORDS_OFF = "Spell alerts are off. Pick what tells you for a spell and they switch on."

-- A row's choices. Each is read again as the menu fills, so a tick follows the click that set it.
local function Choices(name)
	local function Now() return (A.Rule(name)) end
	-- The rule as it is (or the first one a spell gets), with one thing changed.
	local function Change(change)
		local rule = Now() or { when = "ready" }
		local new = { when = rule.when, light = rule.light, sound = rule.sound, edge = rule.edge }
		change(new)
		A.Set(name, new)
		-- (Picking one is asking for them.)
		if not Switched() then Shy.Settings.Change("Core", "alerts", true) end
	end
	-- (Titled by the spell. When is one row whose flyout holds the choices, the one picked at its right. What
	-- tells you are ticks under their own heading.)
	return function()
		local rule, own = A.Rule(name)
		local whens, picked = {}, "Off"
		for _, when in ipairs(A.WHEN) do
			local on = rule ~= nil and rule.when == when.key
			if on then picked = when.text end
			whens[#whens + 1] = { text = when.text, on = on,
				click = function()
					Change(function(new)
						new.when = when.key
						if not (new.light or new.sound or new.edge) then new.light = true end
					end)
				end }
		end
		local items = { { heading = name }, { text = "Tell me", value = picked, items = whens } }
		items[#items + 1] = { heading = "With", section = true }
		items[#items + 1] = { text = "A light on its icon", keep = true, on = rule ~= nil and rule.light == true,
			click = function() Change(function(new) new.light = not new.light end) end }
		local sounds = { { text = "None", on = not (rule and rule.sound), click = function() Change(function(new) new.sound = nil end) end } }
		for _, sound in ipairs(A.SOUNDS) do
			sounds[#sounds + 1] = { text = sound.text, on = rule ~= nil and rule.sound == sound.key,
				click = function()
					Change(function(new) new.sound = sound.key end)
					A.Play(sound.key)
				end }
		end
		items[#items + 1] = { text = "A sound", value = Sound(rule and rule.sound), items = sounds }
		items[#items + 1] = { text = "Your screen's edge", keep = true, on = rule ~= nil and rule.edge == true,
			click = function() Change(function(new) new.edge = not new.edge end) end }
		items[#items + 1] = { divider = true }
		local cant = (rule == nil and "Pick when it tells you first.") or (not A.On() and "Spell alerts are off.") or nil
		items[#items + 1] = { text = "Try it", keep = true, disabled = cant ~= nil, tip = cant, click = function() A.Try(name) end }
		if rule then items[#items + 1] = { text = "Off", click = function() A.Set(name, false) end } end
		if own then items[#items + 1] = { text = "As it came", click = function() A.Set(name, nil) end } end
		return items
	end
end

-- Every list made: the one in sight follows the rules. One out of sight reads them again as it shows, only once they
-- changed (stamp: goes up as they do, as a setting or a setup changes, or the theme or the font).
local sections = setmetatable({}, { __mode = "k" })
local read = { stamp = 1 }
Shy:On("SHY_ALERTS", function()
	read.stamp = read.stamp + 1
	for section in pairs(sections) do
		if section:IsVisible() then section:Refresh() end
	end
end)
for _, word in ipairs({ "SHY_SETTING", "SHY_SHARE", "SHY_THEME", "SHY_FONT" }) do
	Shy:On(word, function() read.stamp = read.stamp + 1 end)
end

-- at: made in turns in a room of the /shy window (UI.InTurns): its words and field, then the list.
function A.Section(parent, width, at)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, WORDS + SEARCH + GAP + ROWS * ROW)

	local words, count, none
	local rowsOf, headsOf = {}, {}
	local items, entries, found = {}, {}, nil
	local index, list, box
	local ranges = {}

	local function Head(title)
		local head = headsOf[title]
		if head then return head end
		head = CreateFrame("Frame", nil, list.view)
		head:SetSize(width, HEAD)
		local text = UI.Text(head, title:upper(), UI.TYPE.note, true, C.dim)
		text:SetPoint("BOTTOMLEFT", UI.ROW_INSET, 3)
		headsOf[title] = head
		return head
	end

	local function Row(name)
		local row = rowsOf[name]
		if row then return row, false end
		row = CreateFrame("Button", nil, list.view)
		row:SetSize(width - 14, ROW)
		row.light = UI.RowLight(row)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(ICON, ICON)
		row.icon:SetPoint("LEFT", UI.ROW_INSET, 0)
		row.icon:SetTexCoord(CROP, 1 - CROP, CROP, 1 - CROP)
		row.name = UI.Text(row, "", UI.TYPE.body, false, C.head)
		row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
		row.name:SetWordWrap(false)
		row.marks = UI.Marks(row.name)
		row.says = UI.Text(row, "", UI.TYPE.note, false, C.dim)
		row.says:SetPoint("RIGHT", -8, 0)
		row.pip = row:CreateTexture(nil, "ARTWORK")
		row.pip:SetSize(PIP, PIP)
		row.pip:SetPoint("RIGHT", row.says, "LEFT", -6, 0)
		row.pip:SetColorTexture(1, 1, 1)
		UI.Paint(row.pip, C.hot)
		local line = row:CreateTexture(nil, "BACKGROUND")
		line:SetHeight(1)
		line:SetPoint("BOTTOMLEFT")
		line:SetPoint("BOTTOMRIGHT")
		line:SetColorTexture(1, 1, 1)
		UI.Paint(line, C.border, UI.RULE.row)
		local choices = Choices(name)
		row:SetScript("OnEnter", function(self)
			self.light:Set(true, UI.MenuOwner() == self)
			A.Show(name, true)
		end)
		row:SetScript("OnLeave", function(self)
			self.light:Set(false, UI.MenuOwner() == self)
			A.Show(name, false)
		end)
		row:SetScript("OnClick", function(self)
			UI.Menu(self, choices, { row = self, width = 190,
				onHide = function(owner) owner.light:Set(owner:IsMouseOver(), false) end })
			self.light:Set(true, UI.MenuOwner() == self)
		end)
		rowsOf[name] = row
		return row, true
	end

	local function Fill(row, entry)
		row.icon:SetTexture(entry.icon)
		local on = entry.rule ~= nil
		row.marks:Set(entry.name, found and index:Ranges(entry.name, 1, ranges, true) or nil)
		row.says:SetText(A.Says(entry.rule))
		UI.Ink(row.says, on and C.head or C.dim)
		row.pip:SetShown(on)
	end

	local function Draw(item, may)
		if item.head then return Head(item.head), false end
		local name = item.entry.name
		if not rowsOf[name] and not may then return nil end
		local row, made = Row(name)
		Fill(row, item.entry)
		return row, made
	end

	local titles = {}
	for _, group in ipairs(A.GROUPS) do titles[group.key] = group.title end

	local function Lay()
		local at, group, on = 0, nil, 0
		for _, entry in ipairs(entries) do
			if entry.rule then on = on + 1 end
			if not found or found[entry.name] then
				if entry.group ~= group then
					group = entry.group
					at = at + 1
					items[at] = { head = titles[group], h = HEAD }
				end
				at = at + 1
				items[at] = { entry = entry, h = ROW }
			end
		end
		for i = #items, at + 1, -1 do items[i] = nil end
		for _, row in pairs(rowsOf) do row:Hide() end
		for _, head in pairs(headsOf) do head:Hide() end
		local switched = Switched()
		words:SetText(switched and WORDS_ON or WORDS_OFF)
		count:SetText(not switched and "Off" or on == 1 and "1 alert" or (on .. " alerts"))
		none:SetText(#entries == 0 and "Your spells with a cooldown show here once you have some." or "No spell of yours by that name.")
		none:SetShown(at == 0)
		list:SetItems(items)
		-- Whole, as part of the page: the page alone scrolls (a list scrolling in a page holds the wheel).
		local tall = math.max(list.tall, LEAST * ROW)
		if list.height ~= tall then
			list:Resize(width, tall)
			f:SetHeight(WORDS + SEARCH + GAP + tall)
			if Shy.Hub and Shy.Hub.Grew then Shy.Hub.Grew() end
		end
	end

	local function Find(text)
		if not (list and index) then return end
		found = nil
		if text and text:find("%S") then
			found = {}
			local ids, n = index:Find(text)
			for i = 1, n do found[ids[i]] = true end
		end
		Lay()
		list:Go(0, true)
	end

	-- (Read again whatever the stamp says; nothing to read until the list is made.)
	function f:Refresh()
		self.readAt = read.stamp
		if not list then return end
		entries = A.List()
		index = Shy.Search.New()
		for _, entry in ipairs(entries) do
			index:Add(entry.name, { { entry.name, 3 }, { titles[entry.group], 1 }, { A.Says(entry.rule), 1 } })
		end
		local text = box:GetText()
		found = nil
		if text and text:find("%S") then
			found = {}
			local ids, n = index:Find(text)
			for i = 1, n do found[ids[i]] = true end
		end
		Lay()
	end
	-- Read again as it shows, only once the rules changed.
	function f:Fresh()
		if self.readAt ~= read.stamp then self:Refresh() end
	end
	-- (For the tests: a spell's row once drawn, and its choices.)
	function f:RowOf(name) return rowsOf[name] end
	f.Choices = Choices

	-- What it says, and the field to find a spell in; then the list, read as it is made.
	local pieces = {
		{ h = WORDS + SEARCH + GAP, make = function()
			words = UI.Text(f, WORDS_ON, UI.TYPE.body, false, C.dim)
			words:SetPoint("TOPLEFT")
			words:SetWidth(width)
			words:SetJustifyH("LEFT")
			words:SetWordWrap(false)
			count = UI.Text(f, "", UI.TYPE.note, false, C.dim)
			count:SetPoint("RIGHT", f, "TOPRIGHT", -2, -(WORDS + SEARCH / 2))
			box = UI.SearchBox(f, math.min(FIND, width - 80), { placeholder = "Find a spell", onChange = Find })
			box:SetPoint("TOPLEFT", 0, -WORDS)
			f.box = box
		end },
		{ h = ROWS * ROW, make = function(_, later)
			list = UI.List(f, width, ROWS * ROW, { draw = Draw })
			list.scroll:SetPoint("TOPLEFT", 0, -(WORDS + SEARCH + GAP))
			none = UI.Text(f, "", UI.TYPE.note, false, C.dim)
			none:SetPoint("TOP", list.scroll, "TOP", 0, -24)
			f.list = list
			if later and f.readAt then f:Refresh() end
			-- (Its height as it stands: the turns set the section to it, so the list read whole isn't cut back.)
			return list.height
		end },
	}

	sections[f] = true
	f:SetScript("OnShow", function(self) self:Fresh() end)
	f:SetScript("OnHide", function() A.Show(nil, false) end)
	f.turns = UI.InTurns(f, pieces, at, Shy.Hub and Shy.Hub.Grew)
	if not at then f:Refresh() end
	return f
end

-- In the room, folded under its head (the core's fold): the head says how many alerts are on, with the spells' own
-- pictures at its right end. Open, the list stands under it.
local MARKS = 8   -- the most spells the folded head shows
Shy.HubSection("play", function(page, top)
	local head, holder, section
	-- (The head, and the room under it, stand between it and what is above.)
	local function Ensure()
		if section then return section end
		section = A.Section(holder, page.width,
			{ page = page, gap = (top == page.origin and 2 or 18) + head:GetHeight() + UI.FOLD_HEAD.under })
		head:Hold(section)
		return section
	end
	head, holder = Shy.HubFold(page, top, "Alerts", {
		onFold = function(open)
			if open then Ensure():Fresh() end
		end,
	})
	local saidAt
	-- The head's count and the pictures of what is on, read again only once the rules changed.
	local function Say()
		if saidAt == read.stamp then return end
		saidAt = read.stamp
		local on, n = 0, 0
		for _, entry in ipairs(A.List()) do
			if entry.rule then
				on = on + 1
				if n < MARKS then
					n = n + 1
					local t = head:Mark(n)
					t:SetTexture(entry.icon)
					t:SetTexCoord(CROP, 1 - CROP, CROP, 1 - CROP)
				end
			end
		end
		head:Lay(head.open, not Switched() and "Off" or on == 1 and "1 alert" or (on .. " alerts"), n)
		for i = 1, n do head:Light(i, true) end
	end
	if head.open then Ensure() end
	-- (A rule changed while the room shows: the head says so at once.)
	Shy:On("SHY_ALERTS", function() if head:IsVisible() then Say() end end)
	Say()
	return holder, function()
		Say()
		if head.open then Ensure():Fresh() end
	end
end, 20)

Shy.Command("alerts", "Pick what tells you a spell is ready", function()
	Shy.Hub.OpenAt("play", "Alerts")
	-- (The room glides down to it at once, and the window's turns wait for a glide: what it passes is made now.)
	for section in pairs(sections) do
		if section:IsVisible() then
			for _, turns in ipairs(section:GetParent().shyTurns or {}) do turns:Rest() end
		end
	end
end)
