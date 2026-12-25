-- The window docked at the finder's right, with the details of the row you clicked: a goal (Must.lua), a quest, or
-- any other result. Goals and chain quests show their steps down a "rail". The buttons at the foot follow the chain
-- (Chain.lua), put the thing on your route, or only show its place on the map.
--
-- Fill draws the page. It runs on every route rebuild but does nothing unless Sig changed. The texts, item rows and
-- textures are pooled, so each use must set everything the last one may have changed.
--
--   Detail.Open(result, goal, act)   result: the finder's. goal: a Must.List entry, or nil. act: { show(result),
--                                    go(result) }, what the map and route buttons call
--   Detail.Close()
--   Detail.Is(result, goal)          whether it's showing that
--   Detail.Window()                  nil until first opened
--   Detail.Lines()                   the page's texts, in the order they were drawn
--   Detail.Press(label)              clicks the foot button with that label. false when there is none

local ADDON, ns = ...
local T = ns.T
local D, W, L = ns.Data, ns.World, ns.Log
local UI = Shy.UI
local C = UI.colors

local Detail = {}
ns.Detail = Detail

local P = {
	wide = 330, pad = 14, top = 10,
	title = UI.TYPE.card, text = UI.TYPE.note, caps = UI.TYPE.small, small = UI.TYPE.small,
	gap = 14, after = 4, row = 26, icon = 20,
	sign = 20,                       -- a goal's glyph
	rail = 8, dot = 6, now = 10, tick = 12, link = 1, names = 24,   -- the steps' rail
	button = 24, between = 6,
	story = 1200,                    -- most letters of the description
	-- Lines use this file rather than SetColorTexture, so a pooled texture can be reused as a glyph.
	solid = "Interface\\Buttons\\WHITE8X8",
}

local win
local showing                    -- { result, goal, act }
local texts, items, marks = {}, {}, {}
local used = { texts = 0, items = 0, marks = 0 }

-- Page pieces. Those that take a y return the y below them.

local function Text(parent, size, color, wrap, brand)
	used.texts = used.texts + 1
	local text = texts[used.texts]
	if not text then
		text = UI.Text(parent, "", size)
		text:SetJustifyV("TOP")
		texts[used.texts] = text
	end
	text:SetFontObject(brand and UI.TitleFont and UI.TitleFont(size) or UI.TextFont(size))
	text:SetJustifyH("LEFT")
	text:SetWordWrap(wrap ~= false)
	text:SetSpacing(wrap ~= false and 2 or 0)
	UI.Ink(text, color or C.text)
	text:SetWidth(0)
	text:ClearAllPoints()
	text:Show()
	return text
end

local function Mark(parent, layer)
	used.marks = used.marks + 1
	local mark = marks[used.marks]
	if not mark then
		mark = parent:CreateTexture(nil, layer or "ARTWORK")
		marks[used.marks] = mark
	end
	mark:SetTexCoord(0, 1, 0, 1)
	mark:SetDrawLayer(layer or "ARTWORK")
	mark:ClearAllPoints()
	mark:Show()
	return mark
end

-- Wrapped text from `x` to `wide`, both measured from the page's left edge.
local function Words(parent, y, x, wide, words, size, color, brand)
	local text = Text(parent, size or P.text, color, true, brand)
	text:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
	text:SetWidth(wide - x)
	text:SetText(words)
	return y + math.ceil(text:GetStringHeight())
end

local function Heading(parent, y, wide, words)
	local text = Text(parent, P.caps, C.dim, false)
	text:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
	text:SetText(words:upper())
	local rule = Mark(parent)
	rule:SetTexture(P.solid)
	UI.Paint(rule, C.border, UI.RULE.faint)
	rule:SetHeight(1)
	-- Both ends hang on the page at a whole pixel. Hung on the text and the page, a 1px line can draw 0 or 2 pixels thick.
	local middle = -math.floor(y + P.caps / 2)
	rule:SetPoint("TOPLEFT", parent, "TOPLEFT", math.ceil(text:GetStringWidth()) + 6, middle)
	rule:SetPoint("TOPRIGHT", parent, "TOPLEFT", wide, middle)
	return y + P.caps + 8
end

local function ItemEnter(self)
	self.light:Show()
	local tip = UI.GameTipAt(self, self.icon)
	if self.spell then tip:SetSpellByID(self.spell) elseif self.item then tip:SetItemByID(self.item) end
	GameTooltip:Show()
end
local function ItemLeave(self)
	self.light:Hide()
	GameTooltip:Hide()
end
local function ItemClick(self)
	local link = self.link or (self.item and select(2, C_Item.GetItemInfo(self.item)))
	if link and IsModifiedClick() then HandleModifiedItemClick(link) end
end

-- One reward. row: from ns.Offer.ItemRow, or Gives' spell row.
local function Item(parent, y, wide, row)
	used.items = used.items + 1
	local item = items[used.items]
	if not item then
		item = CreateFrame("Button", nil, parent)
		item:SetHeight(P.row)
		item.icon = item:CreateTexture(nil, "ARTWORK")
		item.icon:SetSize(P.icon, P.icon)
		item.icon:SetPoint("LEFT", 0, 0)
		item.slot = Shy.Slot.New(item, { to = item.icon, icon = item.icon, hover = false })
		item.name = UI.Text(item, "", P.text)
		item.name:SetPoint("LEFT", item.icon, "RIGHT", 8, 0)
		item.name:SetJustifyH("LEFT")
		item.name:SetWordWrap(false)
		item.right = UI.Text(item, "", P.text, false, C.dim)
		item.right:SetPoint("RIGHT", item, "RIGHT", 0, 0)
		item.right:SetJustifyH("RIGHT")
		item.light = item:CreateTexture(nil, "BACKGROUND")
		item.light:SetAllPoints()
		UI.Paint(item.light, C.hot, UI.HOVER.row)
		item.light:Hide()
		item:SetScript("OnEnter", ItemEnter)
		item:SetScript("OnLeave", ItemLeave)
		item:SetScript("OnClick", ItemClick)
		items[used.items] = item
	end
	item.item, item.spell, item.link = row.item, row.spell, row.link
	item.icon:SetTexture(row.icon)
	item.right:SetText(row.right or "")
	UI.Ink(item.right, row.rightColor or C.dim)
	item.name:SetText(row.text or "")
	local color = row.color or C.text
	item.name:SetTextColor(color[1], color[2], color[3])
	item:ClearAllPoints()
	item:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -y)
	item:SetWidth(wide)
	item.name:SetWidth(math.max(20, wide - P.icon - 8 - item.right:GetStringWidth() - 10))
	item:Show()
	return y + P.row
end

-- Items on the page whose name, color and slot the game hadn't loaded yet.
local unloaded = {}

local function Reward(each)
	local row = ns.Offer.ItemRow(each)
	if not row.link then unloaded[each.item] = true end
	return row
end

-- A quest's rewards as rows, choices first, and its D.Offer.
local function Gives(id)
	local offer, rows = D.Offer(id), {}
	if not offer then return rows, offer end
	for _, each in ipairs(offer.choices) do rows[#rows + 1] = Reward(each) end
	for _, each in ipairs(offer.items) do rows[#rows + 1] = Reward(each) end
	if offer.spell then
		rows[#rows + 1] = { icon = C_Spell.GetSpellTexture(offer.spell), text = C_Spell.GetSpellName(offer.spell) or "A spell",
			spell = offer.spell, right = "You learn it", rightColor = C.dim }
	end
	return rows, offer
end

-- The rewards' names in one line, without their color codes. nil when it gives none.
local function GivesWords(id)
	local rows = Gives(id)
	local names = {}
	for _, row in ipairs(rows) do
		if row.text and row.text ~= "" then names[#names + 1] = (row.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	end
	if #names == 0 then return nil end
	if #names > 2 then return ("%s, %s and %d more"):format(names[1], names[2], #names - 2) end
	return table.concat(names, ", ")
end

local function Giver(quest)
	local start = ns.Why and ns.Why.Starts(quest)
	if not start then return nil end
	if start.item then return "From " .. start.name end
	local zone = start.map and W.MapName(start.map)
	local far = start.yards and W.Yards(start.yards)
	return start.name .. (zone and (", " .. zone) or "") .. (far and far ~= "" and ("  \194\183  " .. far) or "")
end

-- The chain's steps, with a tick or a dot each and a line joining them. The step whose id is `lit`, else the first
-- one not done, is highlighted and also shows what the quest asks and who gives it.
local function Steps(parent, y, wide, steps, lit)
	local now
	for i, step in ipairs(steps) do
		if lit and step.id == lit then now = i end
	end
	if not now then
		for i, step in ipairs(steps) do
			if step.state ~= "done" then
				now = i
				break
			end
		end
	end
	local last
	for i, step in ipairs(steps) do
		local done, current = step.state == "done", i == now
		local top = y
		local dot = Mark(parent, "OVERLAY")
		if done then
			Shy.Hover.Glyph(dot, "check", P.tick)
			dot:SetSize(P.tick, P.tick)
			UI.Tint(dot, C.good, 1)
		else
			UI.Mipped(dot, Shy.MEDIA .. "GlyphDot")
			local size = current and P.now or P.dot
			dot:SetSize(size, size)
			UI.Tint(dot, current and C.alert or C.dim, current and 1 or 0.55)
		end
		dot:SetPoint("CENTER", parent, "TOPLEFT", P.rail, -(y + 7))
		if last then
			local link = Mark(parent, "ARTWORK")
			link:SetTexture(P.solid)
			UI.Tint(link, steps[i - 1].state == "done" and C.good or C.dim, steps[i - 1].state == "done" and 0.6 or 0.3)
			link:SetWidth(P.link)
			link:SetPoint("TOP", parent, "TOPLEFT", P.rail, -(last + 14))
			link:SetPoint("BOTTOM", parent, "TOPLEFT", P.rail, -(y + 1))
		end
		last = top
		local level = Text(parent, P.small, C.dim, false)
		level:SetPoint("TOPRIGHT", parent, "TOPLEFT", wide, -(y + 1))
		level:SetJustifyH("RIGHT")
		level:SetText(done and "Done" or step.state == "log" and "In your log" or (step.level and step.level > 0 and ("Level " .. step.level) or ""))
		UI.Ink(level, done and C.good or step.state == "log" and C.text or C.dim)
		local name = Text(parent, current and 12 or P.text, done and C.dim or current and C.alert or C.text, false)
		name:SetPoint("TOPLEFT", parent, "TOPLEFT", P.names, -y)
		name:SetWidth(wide - P.names - level:GetStringWidth() - 8)
		name:SetText(step.name)
		y = y + (current and 16 or 15)
		if current then
			local quest, offer = D.Quest(step.id), D.Offer(step.id)
			if offer and offer.says then y = Words(parent, y + 1, P.names, wide, D.Says(offer.says), P.text, C.text) end
			local from = quest and step.state ~= "log" and Giver(quest)
			if from then y = Words(parent, y + 2, P.names, wide, from, P.small, C.dim) end
			if step.state == "yet" and quest and ns.Why then
				local line = ns.Why.Line(quest)
				y = Words(parent, y + 2, P.names, wide, line:sub(1, 1):upper() .. line:sub(2), P.small, C.hot)
			end
		end
		if not done then
			local gives = GivesWords(step.id)
			if gives then y = Words(parent, y + 2, P.names, wide, "Gives " .. gives, P.small, C.dim) end
		end
		y = y + 8
	end
	return y
end

-- The pages

local function ChainOf(showing)
	local goal, result = showing.goal, showing.result
	if goal then return { words = goal.words, quests = goal.chain, weekly = goal.weekly } end
	if result.kind == "quests" and ns.Chain then
		local ids = ns.Chain.Of(result.ids[1])
		if #ns.Chain.Steps(ids) > 1 then return { words = result.name, quests = ids } end
	end
end

local function GoalPage(body, y, wide, goal, chain)
	local sign = Mark(body, "ARTWORK")
	Shy.Hover.Glyph(sign, goal.sign, P.sign)
	sign:SetSize(P.sign, P.sign)
	UI.Tint(sign, C.alert, 1)
	sign:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
	local title = Text(body, P.title, C.alert, true, true)
	title:SetPoint("TOPLEFT", body, "TOPLEFT", P.sign + 8, -(y + 1))
	title:SetWidth(wide - P.sign - 8)
	title:SetText(goal.words)
	y = y + math.max(P.sign, math.ceil(title:GetStringHeight())) + 6
	if goal.why then y = Words(body, y, 0, wide, goal.why, P.text, C.text) + 4 end
	local steps = ns.Chain and ns.Chain.Steps(chain.quests) or {}
	local says = {}
	if #steps > 1 and not goal.weekly then says[#says + 1] = ("Step %d of %d"):format(goal.step, goal.steps) end
	if goal.state == "yet" then says[#says + 1] = "Opens at level " .. goal.opens end
	if goal.weekly then says[#says + 1] = "One a week" end
	if #says > 0 then y = Words(body, y, 0, wide, table.concat(says, "  \194\183  "), P.small, C.dim) end
	y = Heading(body, y + P.gap, wide, "What you'll do")
	if goal.weekly then
		-- Only this week's quest.
		local only = {}
		for _, step in ipairs(steps) do
			if step.id == goal.id then only[1] = step end
		end
		steps = only
	end
	return Steps(body, y, wide, steps, goal.id)
end

local function QuestPage(body, y, wide, result, chain)
	local id = result.ids[1]
	local quest = D.Quest(id)
	if not quest then return Words(body, y, 0, wide, result.name, P.title, C.text, true) end
	local color = GetQuestDifficultyColor(quest.level > 0 and quest.level or L.Level())
	local title = Text(body, P.title, C.text, true, true)
	title:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
	title:SetWidth(wide)
	title:SetText(quest.name)
	title:SetTextColor(color.r, color.g, color.b)
	y = y + math.ceil(title:GetStringHeight()) + 4
	local says = {}
	if quest.level > 0 then says[#says + 1] = "Level " .. quest.level end
	if ns.Why then
		local line = ns.Why.Line(quest)
		says[#says + 1] = line:sub(1, 1):upper() .. line:sub(2)
	end
	local pays = L.Pays(quest)
	if pays and pays > 0 then says[#says + 1] = BreakUpLargeNumbers(pays) .. " XP" end
	y = Words(body, y, 0, wide, table.concat(says, "  \194\183  "), P.small, C.dim)
	if chain then
		y = Heading(body, y + P.gap, wide, "The chain")
		y = Steps(body, y, wide, ns.Chain.Steps(chain.quests), id) - 8
	else
		local offer = D.Offer(id)
		if offer and offer.says then
			y = Heading(body, y + P.gap, wide, "What it asks")
			y = Words(body, y, 0, wide, D.Says(offer.says), P.text, C.text)
		end
		local from = not L.Has(id) and Giver(quest)
		if from then
			y = Heading(body, y + P.gap, wide, "Starts with")
			y = Words(body, y, 0, wide, from, P.text, C.text)
		end
	end
	local rows, offer = Gives(id)
	local money = offer and offer.money or 0
	if #rows > 0 or money > 0 then
		y = Heading(body, y + P.gap, wide, "Rewards")
		if money > 0 then y = Words(body, y, 0, wide, UI.Money(money, false, P.text), P.text) + P.after end
		if offer and #offer.choices > 1 then y = Words(body, y, 0, wide, "Choose one of the first " .. #offer.choices .. ":", P.small, C.dim) + P.after end
		for _, row in ipairs(rows) do y = Item(body, y, wide, row) end
	end
	local story = D.Story and D.Story(id)
	if story then
		if #story > P.story then story = story:sub(1, P.story):gsub("%s+%S*$", "") .. "\226\128\166" end
		y = Heading(body, y + P.gap, wide, "Description")
		y = Words(body, y, 0, wide, story, P.text, C.dim)
	end
	return y
end

local SOURCE = { v = "Sold by %s", o = "In %s", n = "%s" }
local function ThingPage(body, y, wide, result)
	y = Words(body, y, 0, wide, result.name, P.title, C.text, true) + 4
	if result.detail and result.detail ~= "" then y = Words(body, y, 0, wide, result.detail, P.small, C.dim) end
	local id = result.ids[1]
	if result.kind == "items" then
		local item, n = D.Item(id), 0
		for _, source in ipairs(item and item.sources or {}) do
			local thing = n < 8 and ns.Find.Source(source, id)
			if thing then
				n = n + 1
				if n == 1 then y = Heading(body, y + P.gap, wide, "Where it comes from") end
				local words = (SOURCE[source.kind] or "%s"):format(thing.name) .. (source.chance and ("  \194\183  " .. source.chance .. "%") or "")
				y = Words(body, y, 0, wide, words, P.text, C.text) + 2
			end
		end
	elseif result.kind == "npcs" then
		local npc = D.Npc(id)
		if npc and npc.gives and npc.gives[1] then
			y = Heading(body, y + P.gap, wide, "Gives")
			for i, quest in ipairs(npc.gives) do
				if i <= 10 then y = Words(body, y, 0, wide, D.Name("quests", quest) or "A quest", P.text, C.text) + 2 end
			end
		end
	end
	return y
end

local Fill
local Flow                       -- (width, height): lays everything out for the body's new size. Set in Make

local function Following(chain)
	return chain ~= nil and ns.Chain ~= nil and ns.Chain.Doing() == chain.words
end

local function Make()
	if win then return win end
	win = UI.Window({
		id = "shyquest.find.detail", portrait = "Interface\\Icons\\INV_Misc_Note_01",
		title = "Details",
		width = P.wide, height = 620,
		point = { "CENTER", "CENTER", 600, 20 },
		shown = function()
			local finder = ns.Find and ns.Find.Window and ns.Find.Window()
			return showing ~= nil and finder ~= nil and finder:IsShown()
		end,
		strata = "HIGH",
		grip = { flow = function(_, width, height)
			if Flow then Flow(width, height) end
		end, min = { 260, 300 } },
		head = { size = "window", icon = T.mark, title = "Details" },
		-- tall: takes the finder's height.
		dock = { to = "shyquest.find", side = "RIGHT", label = "Beside the finder", tall = true },
		close = function() Detail.Close() end,
	})
	local body = UI.Body(win)
	local top = UI.HEAD.window.line + UI.HEAD.window.lip + P.top
	-- A gold tint under the head, for a goal or the chain you're following. Fill sets its sides.
	win.wash = body:CreateTexture(nil, "BACKGROUND")
	win.washTop = top - P.top
	win.wash:SetHeight(110)
	win.wash:SetColorTexture(1, 1, 1, 1)
	win.wash:Hide()
	win.scroll = UI.ScrollArea(body, P.wide - P.pad * 2, 300, { smooth = true })
	win.scroll:SetPoint("TOPLEFT", body, "TOPLEFT", P.pad, -top)
	-- The foot's three buttons, made once. Pages change them through Set, only where they differ: hiding and showing
	-- a button under the mouse would restart its highlight.
	local function Foot(act)
		local button = UI.Button(body, "", P.wide - P.pad * 2, act)
		button:SetHeight(P.button)
		button:Hide()
		return button
	end
	win.follow = Foot(function()
		local chain = showing and showing.chain
		if not (chain and ns.Chain) then return end
		if ns.Chain.Doing() == chain.words then ns.Chain.Stop() else ns.Chain.Start(chain) end
	end)
	win.go = Foot(function()
		if showing and showing.act and showing.act.go then showing.act.go(showing.result) end
	end)
	win.map = Foot(function()
		if showing and showing.act and showing.act.show then showing.act.show(showing.result) end
	end)
	win.go:SetLabel("Take me there")
	win.map:SetLabel("Show on the map")
	win.go.says, win.map.says = "Take me there", "Show on the map"
	win.buttons = { win.follow, win.go, win.map }
	-- The gamepad cursor starts on the first button.
	UI.PadFirst(win, function()
		for _, button in ipairs(win.buttons) do
			if button:IsVisible() then return button end
		end
	end)
	-- Stacks the shown buttons from the bottom up and gives the page the rest. Runs only when the window's size or
	-- the number of buttons changes.
	local function Lay()
		local at = 0
		for i = #win.buttons, 1, -1 do
			local button = win.buttons[i]
			if button:IsShown() then
				-- SetLabel fits the text to the width set here, so don't anchor both sides instead.
				button:ClearAllPoints()
				button:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", P.pad, P.pad + at * (P.button + P.between))
				button:SetWidth(math.max(60, win.across - P.pad * 2))
				if button.says then button:SetLabel(button.says) end
				at = at + 1
			end
		end
		local foot = at * (P.button + P.between) + P.pad
		win.scroll:SetSize(math.max(60, win.across - P.pad * 2), math.max(60, win.down - top - foot))
		win.scroll.content:SetWidth(math.max(60, win.across - P.pad * 2 - 14))
		win.scroll:Update()
	end
	win.Lay = Lay
	Flow = function(width, height)
		win.across, win.down = width, height
		Lay()
		if showing then Fill() end
	end
	Flow(UI.BodySize(win))
	ns.OnRoute(function(rebuilt)
		if rebuilt and showing and win:IsShown() then Fill() end
	end)
	Shy:On("SHY_QUEST_CHAIN", function()
		if showing and win:IsShown() then Fill() end
	end)
	Shy:On("SHYQUEST_FINDER", function(open)
		if not open then Detail.Close() end
	end)
	-- Items often load several to a frame, so draw the page again in the next one.
	local again = Shy.Clocked("ShyQuest details: items loaded", Fill)
	local loads = CreateFrame("Frame")
	loads:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	loads:SetScript("OnEvent", function(_, _, item, success)
		if not (success and unloaded[item] and showing) then return end
		unloaded[item] = nil
		showing.sig = nil
		C_Timer.After(0, again)
	end)
	return win
end

-- Updates a foot button. A nil label or primary leaves that alone. Returns `shown`.
local function Set(button, shown, label, primary)
	if label and button.says ~= label then
		button.says = label
		button:SetLabel(label)
	end
	if primary ~= nil and button.primary ~= primary then
		button.primary = primary
		button:SetPrimary(primary)
	end
	if button:IsShown() ~= shown then button:SetShown(shown) end
	return shown
end

-- Everything the page depends on, as one string. Fill skips the work while it's unchanged.
local sigParts = {}
local function Sig(wide)
	local result, goal = showing.result, showing.goal
	sigParts[1], sigParts[2], sigParts[3] = result.kind, tostring(result.ids[1]), goal and goal.words or ""
	sigParts[4], sigParts[5], sigParts[6] = goal and goal.id or 0, L.version, L.stamp
	sigParts[7], sigParts[8], sigParts[9] = L.Level() or 0, ns.Chain and ns.Chain.Doing() or "", wide
	return table.concat(sigParts, ":", 1, 9)
end

-- Must.List makes new entries whenever the log changes. Takes the new one for the goal showing, with its next quest.
local function Renew()
	local goal = showing.goal
	if not goal then return end
	local now, later = ns.Must.List()
	for i = 1, #now + #later do
		local each = now[i] or later[i - #now]
		if each.chain == goal.chain then
			showing.goal = each
			if each.id ~= goal.id then
				showing.result = { kind = "quests", name = D.Name("quests", each.id), ids = { each.id }, browse = true }
				if ns.Find.Picked then ns.Find.Picked() end
			end
			return
		end
	end
end

Fill = function()
	if not (win and showing) then return end
	Renew()
	local wide = math.max(60, win.scroll:GetWidth() - 14)
	local sig = Sig(wide)
	if showing.sig == sig then return end
	showing.sig = sig
	wipe(unloaded)
	local result, goal, act = showing.result, showing.goal, showing.act
	local chain = ChainOf(showing)
	showing.chain = chain
	local body = win.scroll.content
	body:SetWidth(wide)
	used.texts, used.items, used.marks = 0, 0, 0
	local y = 2
	if goal then
		y = GoalPage(body, y, wide, goal, chain)
	elseif result.kind == "quests" then
		y = QuestPage(body, y, wide, result, chain)
	else
		y = ThingPage(body, y, wide, result)
	end
	for i = used.texts + 1, #texts do texts[i]:Hide() end
	for i = used.items + 1, #items do items[i]:Hide() end
	for i = used.marks + 1, #marks do marks[i]:Hide() end
	body:SetHeight(math.max(1, y + P.gap))
	local following = Following(chain)
	local wash = (goal or following) and (following and 0.26 or 0.13) or 0
	if win.washed ~= wash then
		win.washed = wash
		local gold = C.alert
		Shy.Gradient(win.wash, "VERTICAL", gold[1], gold[2], gold[3], 0, gold[1], gold[2], gold[3], wash)
		win.wash:SetShown(wash > 0)
	end
	-- Keep it clear of the look's frame art at the sides. The look can change, so set it every time.
	if wash > 0 then
		local l, r = UI.BodyFlush(win)
		local face = UI.Body(win)
		win.wash:ClearAllPoints()
		win.wash:SetPoint("TOPLEFT", face, "TOPLEFT", math.max(1, l), -win.washTop)
		win.wash:SetPoint("RIGHT", face, "RIGHT", -math.max(1, r), 0)
	end
	-- With a chain, "Follow" is the primary button. Otherwise "Take me there" is.
	local count = 0
	local follows = chain ~= nil and ns.Chain ~= nil
	if Set(win.follow, follows, following and "Back to my guide" or goal and goal.weekly and "Follow this quest" or "Follow this chain",
		not following) then
		count = count + 1
	end
	if Set(win.go, act ~= nil and act.go ~= nil, nil, not follows) then count = count + 1 end
	if Set(win.map, act ~= nil and act.show ~= nil, nil, false) then count = count + 1 end
	if win.footed ~= count then
		win.footed = count
		win.Lay()
	else
		win.scroll:Update()
	end
end

function Detail.Open(result, goal, act)
	showing = { result = result, goal = goal, act = act }
	Make()
	win:Show()
	win:Raise()
	win.scroll:SetVerticalScroll(0)
	Fill()
end

function Detail.Press(label)
	for _, button in ipairs(win and win.buttons or {}) do
		if button:IsShown() and button.says == label then
			button:Click()
			return true
		end
	end
	return false
end

function Detail.Close()
	if not showing then return end
	showing = nil
	if win then win:Hide() end
	if ns.Find and ns.Find.Picked then ns.Find.Picked() end
end

function Detail.Is(result, goal)
	if not (showing and result and win and win:IsShown()) then return false end
	local mine = showing.result
	if (showing.goal and showing.goal.words) ~= (goal and goal.words) then return false end
	return mine.kind == result.kind and mine.ids[1] == result.ids[1]
end

function Detail.Window() return win end

function Detail.Lines()
	local out = {}
	for i = 1, used.texts do out[i] = texts[i]:GetText() or "" end
	return out
end
