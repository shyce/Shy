-- Our trainer window, in place of Blizzard's ClassTrainerFrame (load-on-demand Blizzard_TrainerUI).
--
-- It's a "desk" (Shop.Desk): Blizzard's window still opens and closes as usual, but its contents are in a hidden frame
-- and ours is its child. The "band" is the strip with the trainer's face, the "plan" is the list on the left, and the
-- "stage" is the picked lesson on the right.
--
-- The game only accepts a purchase during a click, so Train all buys everything in one.
--
-- The game refuses a pet lesson (Beast Training) that addon code picked or bought. So each pet row you can learn has a
-- secure button on it (a "press") that clicks Blizzard's hidden row, and Blizzard's Train button sits unseen over Learn
-- (Shop.Theirs). The presses come off our rows before combat, where they couldn't be moved. Pets have no Train all.
--
-- While on, the module claims "trainAll", and ShyTweaks hides its Train all button.

local ADDON, ns = ...
local UI = Shy.UI
local Theme = Shy.Theme
local Skin = Shy.Skin
local Slot = Shy.Slot
local C = UI.colors
local Shop = ns.Shop
local Talk = Shy.Talk
local WIN = Talk and Talk.WIN

local L = {
	w = 760, h = 560, least = { 600, 440 },
	top = 8,                               -- under the band
	list = 300,                            -- plan width
	gap = 18,                              -- between the plan and the stage
	right = 14,                            -- the stage's right margin
	head = 28, fold = 20, row = 30, rowGap = 2, groupTop = 3, groupFoot = 4, between = 4,
	rail = 17, branch = 26, indent = 28,   -- x of a group's line, of its branches' ends, and of its rows
	icon = Slot.SIZES.button,
	chip = 24,                             -- height of a requirement
	pills = -44,                           -- y in the band
	key = 22,                              -- button height
	patience = 2,                          -- seconds Train all waits for the game's answer
}
local DOT = " \194\183 "
local RANK = { available = true, unavailable = true }   -- lessons we list, so not the ones you know ("used")
local SHOWN = { "available", "unavailable" }            -- filters that must be on
local ICON = Shop.ICON

local WORDS = {
	title = "Trainer", ready = "Ready now", later = "Not yet", full = "Needs a free profession",
	atLevel = "Level %d", after = "After %s", level = "Level %d",
	readyPill = "%d ready", short = "%s short", next = "Next at level %d", nextSkill = "Next at %s", skill = "Your skill: %d / %d",
	caught = "Nothing new for you", none = "Nothing to learn here",
	learn = "Learn", trainAll = "Train all %d", trainSome = "Train %d of %d", training = "Training",
	needs = "Needs", does = "What it does", leaves = "leaves you %s", lack = "%s short",
	noGold = "Not enough gold", noPoints = "Not enough training points", confirm = "You'll be asked to confirm a new profession.",
	cantAny = "You can't afford any of it.", reach = "Can't pick this one yet",
	choose = "Pick a lesson to learn it",
	newProfession = "Learn %s? It takes one of your two professions.",
	pick = "Choose", trainKey = "Train all",   -- gamepad hints
}

local M
local desk
local own = { heads = {}, rows = {}, chips = {}, presses = {} }   -- our frames
local visit = {}     -- this visit's cache for desk:Meet
local services = {}  -- the lessons, as last read
local groups = {}    -- the same in plan order: { key, name, order, list, cost }
local opened = {}    -- group key -> open or folded, once you've clicked it
local picked         -- the picked lesson's Key
local run            -- Train all in progress: { asked = { [Key] = true }, at = GetTime() }
local pet = false    -- showing pet lessons
local seen           -- index Blizzard's list had picked at the last draw (pets only)
local Refresh, Stale, Draw

local function Text(parent, font, color)
	return Shop.Text(parent, font, color)
end

-- Reading the trainer

-- The API only lists what Blizzard's filter lets through, and its menu is hidden, so turn on what we need.
local function LetThrough()
	for _, kind in ipairs(SHOWN) do
		if not GetTrainerServiceTypeFilter(kind) then SetTrainerServiceTypeFilter(kind, true) end
	end
end

local function IsPet()
	return C_Trainer.GetTrainerType() == Enum.TrainerType.Pet
end

-- Your copper, or your pet's unspent training points.
local function Budget()
	if not pet then return GetMoney() end
	local total, used = C_PetInfo.GetPetTrainingPoints()
	return math.max((total or 0) - (used or 0), 0)
end

local function Price(cost)
	return pet and TRAINING_POINTS_ABBREV:format(cost) or Shop.Money(cost)
end

-- Returns the index of the lesson Blizzard's Train button would teach, or nil. selectedService is its place in
-- Blizzard's list, which differs when that list is grouped.
local function Chosen()
	local f = ClassTrainerFrame
	local shown = f.selectedService
	if not shown then return nil end
	return (f.displayIndexToSkillIndex and f.displayIndexToSkillIndex[shown]) or shown
end

-- Returns Blizzard's row for a lesson, or nil. Its list only makes rows for what's scrolled into view.
local function TheirRow(index)
	return ClassTrainerFrame.ScrollBox:FindFrameByPredicate(function(_, data)
		data = data and (data.data or data)
		return data ~= nil and data.skillIndex == index
	end)
end

-- Identifies a lesson across updates, which can change its index.
local function Key(s)
	return s.name .. "\n" .. (s.rank or "")
end

-- Returns a lesson's requirements: { text, met, skill = rank needed, ability = true }.
local function Needs(s, level)
	local needs = {}
	if s.level > 1 then needs[#needs + 1] = { WORDS.level:format(s.level), level >= s.level } end
	local skill, rank, has = GetTrainerServiceSkillReq(s.index)
	if skill then needs[#needs + 1] = { skill .. " " .. rank, has and true or false, skill = rank } end
	for i = 1, GetTrainerServiceNumAbilityReq(s.index) do
		local ability, known = GetTrainerServiceAbilityReq(s.index, i)
		if ability then needs[#needs + 1] = { ability, known and true or false, ability = true } end
	end
	return needs
end

-- Returns a lesson's group: key, name and sort order (0 ready, below 1000 a level, 1000 and up a skill rank, 50000 and
-- up the rest).
local function Place(s)
	if s.new then return "ready", WORDS.ready, 0 end
	if s.kind == "available" then return "full", WORDS.full, 90000 end   -- it would be a third profession
	for _, need in ipairs(s.needs) do
		if not need[2] then
			if need.skill then return "skill" .. need.skill, need[1], 1000 + need.skill end
			if need.ability then return "after" .. need[1], WORDS.after:format(need[1]), 50000 end
			return "level" .. s.level, WORDS.atLevel:format(s.level), s.level
		end
	end
	return "later", WORDS.later, 80000
end

-- Returns { [spell name] = highest rank } from the pet's spellbook. No rank counts as 1.
local function PetKnows()
	local known = {}
	for i = 1, C_SpellBook.HasPetSpells() or 0 do
		local name, sub = C_SpellBook.GetSpellBookItemName(i, Enum.SpellBookSpellBank.Pet)
		if type(name) == "string" and not issecretvalue(name) then
			local rank = type(sub) == "string" and not issecretvalue(sub) and tonumber(sub:match("%d+")) or 1
			known[name] = math.max(known[name] or 0, rank)
		end
	end
	return known
end

local function Read()
	wipe(services)
	wipe(groups)
	local level = UnitLevel(pet and "pet" or "player")
	local full = select(2, GetProfessions()) ~= nil   -- both profession slots used
	-- The game can list every pet lesson as "available", so check the pet's spells and level ourselves.
	local knows = pet and PetKnows()
	local by = {}
	for index = 1, GetNumTrainerServices() do
		local name, kind, texture, reqLevel, rank, category = GetTrainerServiceInfo(index)
		if knows and name and kind == "available" then
			if (knows[name] or 0) >= (tonumber(rank and rank:match("%d+")) or 1) then
				kind = "used"
			elseif (reqLevel or 0) > level then
				kind = "unavailable"
			end
		end
		if name and RANK[kind] then
			local cost, profession = GetTrainerServiceCost(index)
			local s = { index = index, name = name, kind = kind, texture = texture, level = reqLevel or 0,
				rank = (rank and rank ~= "") and rank or nil, category = (category and category ~= "") and category or nil,
				cost = cost or 0, profession = profession and true or false }
			-- `new`: you could learn it now, if you can pay.
			s.new = kind == "available" and not (s.profession and full)
			s.needs = Needs(s, level)
			services[#services + 1] = s
			local key, title, order = Place(s)
			local group = by[key]
			if not group then
				group = { key = key, name = title, order = order, list = {}, cost = 0 }
				by[key] = group
				groups[#groups + 1] = group
			end
			group.list[#group.list + 1] = s
			group.cost = group.cost + s.cost
		end
	end
	table.sort(groups, function(a, b)
		if a.order ~= b.order then return a.order < b.order end
		return a.key < b.key
	end)
end

local function Find(key)
	if not key then return nil end
	for _, s in ipairs(services) do
		if Key(s) == key then return s end
	end
end

-- True for a new profession, which needs a confirmation first.
local function Asks(s)
	return s.profession and IsTradeskillTrainer()
end

-- Returns what Train all would buy and its cost, then the count and cost of everything ready.
local function PlanAll(budget)
	local plan, total, all, sum = {}, 0, 0, 0
	if pet then return plan, total, all, sum end
	for _, s in ipairs(services) do
		if s.new and not Asks(s) then
			all, sum = all + 1, sum + s.cost
			if s.cost <= budget - total then
				plan[#plan + 1] = s
				total = total + s.cost
			end
		end
	end
	return plan, total, all, sum
end

-- Learning

local function Learn(s)
	if Asks(s) then
		-- In gamepad mode, opening Blizzard's popup or changing its selection from addon code taints its navigation.
		if UI.PadOn() then
			local key = Key(s)
			UI.Confirm(own.learn, WORDS.newProfession:format(s.name or ""), WORDS.learn, function()
				local now = Find(key)   -- its index may have changed since
				if now then BuyTrainerService(now.index) end
			end)
			return
		end
		-- The popup trains whatever is selected in Blizzard's window.
		local shown = ClassTrainerFrame.skillIndexToDisplayIndex
		ClassTrainer_SetSelection(shown and shown[s.index] or s.index)
		UI.GamePopupShow("CONFIRM_PROFESSION")
	else
		BuyTrainerService(s.index)
	end
end

local function Stop()
	run = nil
end

-- Ends Train all once nothing it bought is still listed as ready, or after L.patience.
local function Settle()
	if not run then return end
	if GetTime() - run.at > L.patience then return Stop() end
	for _, s in ipairs(services) do
		if s.new and run.asked[Key(s)] then return end
	end
	Stop()
end

-- Buys from the bottom up, so a lesson leaving the list doesn't shift the index of one still to buy.
local function TrainAll()
	if run then return end
	local plan = PlanAll(GetMoney())
	if #plan == 0 then return end
	run = { asked = {}, at = GetTime() }
	table.sort(plan, function(a, b) return a.index > b.index end)
	for _, s in ipairs(plan) do
		run.asked[Key(s)] = true
		BuyTrainerService(s.index)
	end
	C_Timer.After(L.patience + 0.1, function() Stale() end)   -- frees the button if the game never answers
	Refresh()
end

local function LearnPicked()
	local s = Find(picked)
	-- For pets, Blizzard's button over ours does the buying.
	if run or pet or not s or not s.new or s.cost > GetMoney() then return end
	Learn(s)
end

local function Pick(s)
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	picked = Key(s)
	Refresh()
end

-- Building

local function Row(i)
	local row = own.rows[i]
	if row then return row end
	row = CreateFrame("Button", nil, own.stock)
	row:SetHeight(L.row)
	row:RegisterForClicks("LeftButtonUp")
	-- lit and edge show on the picked row, hot under the mouse.
	row.lit = row:CreateTexture(nil, "BACKGROUND")
	row.lit:SetAllPoints()
	row.lit:SetColorTexture(1, 1, 1, 1)
	row.lit:Hide()
	row.edge = row:CreateTexture(nil, "BACKGROUND", nil, 2)
	row.edge:SetPoint("TOPLEFT")
	row.edge:SetPoint("BOTTOMLEFT")
	row.edge:SetWidth(2)
	UI.Paint(row.edge, Theme.Accent)
	row.edge:Hide()
	row.hot = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.hot:SetAllPoints()
	UI.Paint(row.hot, C.hot, UI.HOVER.row)
	row.hot:Hide()
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(Slot.SIZES.small, Slot.SIZES.small)
	row.icon:SetPoint("LEFT", 4, 0)
	row.icon:SetTexCoord(unpack(ICON))
	row.slot = Slot.New(row, { to = row.icon, icon = row.icon, size = Slot.SIZES.small, hover = false })
	row.cost = Text(row, UI.NameFont(UI.TYPE.small), C.dim)
	row.cost:SetPoint("RIGHT", -6, 0)
	row.cost:SetJustifyH("RIGHT")
	row.name = Text(row, UI.NameFont(UI.TYPE.body), C.text)
	row.name:SetPoint("LEFT", 36, 0)
	row:SetScript("OnClick", function(self)
		if not self.service then return end
		Pick(self.service)
		-- On a gamepad, move on to Learn. B comes back here.
		if desk and not pet and own.learn:IsShown() and not own.learn.off then Shop.Step(own.box, desk.def.frame(), own.learn, self) end
	end)
	row:SetScript("OnEnter", function(self)
		self.hot:Show()
		if not self.service then return end
		UI.GameTipAt(self, self.icon)
		GameTooltip:SetTrainerService(self.service.index)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function(self)
		self.hot:Hide()
		GameTooltip:Hide()
	end)
	own.rows[i] = row
	return row
end

-- The secure button on row i (see the header). It takes the mouse, so it passes hovers on to the row.
local function Press(i)
	local press = own.presses[i]
	if press then return press end
	local row = own.rows[i]
	press = CreateFrame("Button", nil, row, "SecureActionButtonTemplate")
	press:RegisterForClicks("AnyUp", "AnyDown")
	press:SetAttribute("type", "click")
	press:SetScript("OnEnter", function()
		local enter = row:GetScript("OnEnter")
		if enter then enter(row) end
	end)
	press:SetScript("OnLeave", function()
		local leave = row:GetScript("OnLeave")
		if leave then leave(row) end
	end)
	press:SetScript("PostClick", function(_, _, down)
		if not down and row.service then Pick(row.service) end
	end)
	press:Hide()
	own.presses[i] = press
	return press
end

-- Takes the presses off our rows before combat. A row with a secure child couldn't be moved or hidden in it.
local function Unpress()
	for _, press in pairs(own.presses) do
		press:Hide()
		press:ClearAllPoints()
		press:SetParent(UIParent)
	end
end

-- Puts a press on each pet row you can learn, if Blizzard has a row for it to click.
local function Presses()
	if InCombatLockdown() then return end
	for i, row in ipairs(own.rows) do
		local s = pet and row:IsShown() and row.service
		local theirs = s and s.new and TheirRow(s.index) or nil
		local press = theirs and Press(i) or own.presses[i]
		if press and theirs then
			if press:GetParent() ~= row then press:SetParent(row) end
			press:ClearAllPoints()
			press:SetAllPoints(row)
			press:SetFrameLevel(row:GetFrameLevel() + 2)
			press:SetAttribute("clickbutton", theirs)
			press:Show()
		elseif press then
			press:Hide()
		end
	end
end

local function Head(i)
	local h = own.heads[i]
	if h then return h end
	h = UI.GroupHead(own.stock, { height = L.head, rail = L.rail, gutter = 34, right = 6, foldSize = L.fold,
		branches = L.branch, line = true,
		click = function(self, button)
			if button ~= "LeftButton" or not self.key then return end
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			opened[self.key] = not self.open
			Refresh()
		end })
	own.heads[i] = h
	return h
end

-- One requirement, with a tick or a cross.
local function Chip(i)
	local chip = own.chips[i]
	if chip then return chip end
	chip = UI.KeyPlate(CreateFrame("Button", nil, own.stage))
	chip:SetHeight(L.chip)
	chip.glyph = chip:CreateTexture(nil, "OVERLAY")
	UI.GlyphFit(chip.glyph, 10)
	chip.glyph:SetPoint("LEFT", 9, 0)
	chip.text = Text(chip, UI.NameFont(UI.TYPE.body), C.text)
	chip.text:SetPoint("LEFT", 25, 0)
	own.chips[i] = chip
	return chip
end

local function Build()
	desk = Shop.Desk({
		id = "shyskin.trainer", title = WORDS.title, portrait = "Interface\\Icons\\INV_Misc_Book_11", glyph = "trainer",
		is = "trainer",
		width = L.w, height = L.h, least = L.least,
		frame = function() return ClassTrainerFrame end,
		on = function() return M ~= nil and M.on == true end,
		try = function(fn) Shop.Try(M, fn) end,
		flow = function() if Stale then Stale() end end,
		close = function() CloseTrainer() end,
	})
	ns.Worn("trainer", desk.box)   -- uses your theme or the game's look, as set in Settings
	local box, shell = desk.box, desk.shell
	own.box, own.shell, own.driver = box, shell, desk.driver
	local left = WIN.pad - 2

	-- The plan
	local list = UI.ScrollArea(box, L.list, L.h, { smooth = true, shades = C.hud })
	list:ClearAllPoints()
	list:SetPoint("TOPLEFT", shell.band, "BOTTOMLEFT", left, -L.top)
	list:SetPoint("BOTTOMLEFT", shell.foot, "TOPLEFT", left, 2)
	list:SetWidth(L.list)
	list:SetFrameLevel(box:GetFrameLevel() + 3)
	own.list = list
	own.stock = CreateFrame("Frame", nil, list.content)
	own.stock:SetPoint("TOPLEFT")
	own.stock:SetSize(L.list, 1)
	own.divide = box:CreateTexture(nil, "ARTWORK")
	own.divide:SetWidth(1)
	own.divide:SetPoint("TOP", shell.band, "BOTTOM", 0, 0)
	own.divide:SetPoint("BOTTOM", shell.foot, "TOP", 0, 0)
	own.divide:SetPoint("LEFT", UI.Body(box), "LEFT", 2 + left + L.list + L.gap / 2, 0)
	UI.Paint(own.divide, C.border, UI.RULE.line)

	-- The stage
	local stage = CreateFrame("Frame", nil, box)
	stage:SetFrameLevel(box:GetFrameLevel() + 3)
	own.stage = stage
	own.stageX = left + L.list + L.gap
	own.item = CreateFrame("Frame", nil, stage)
	own.item:SetSize(L.icon, L.icon)
	own.item:SetPoint("TOPLEFT", 0, 0)
	own.icon = own.item:CreateTexture(nil, "ARTWORK")
	own.icon:SetAllPoints()
	own.icon:SetTexCoord(unpack(ICON))
	own.slot = Slot.New(own.item, { to = own.icon, icon = own.icon, size = L.icon, hover = false })
	own.learn = Shop.Button(stage, "go", LearnPicked)
	own.learn:SetHeight(L.key)
	own.learn:SetPoint("TOPRIGHT", 0, -2)
	own.left = Text(stage, UI.NameFont(UI.TYPE.small), C.dim)
	own.left:SetPoint("TOPRIGHT", 0, -(L.key + 8))
	own.left:SetJustifyH("RIGHT")
	own.name = Text(stage, UI.TitleFont(UI.TYPE.heading), C.head)
	own.name:SetPoint("TOPLEFT", L.icon + 12, -3)
	own.sub = Text(stage, UI.NameFont(UI.TYPE.note), C.dim)
	own.sub:SetPoint("TOPLEFT", L.icon + 12, -27)
	own.needKick = Shop.Kicker(stage)
	own.needKick:SetPoint("LEFT")
	own.needKick:SetPoint("RIGHT")
	own.doesKick = Shop.Kicker(stage)
	own.doesKick:SetPoint("LEFT")
	own.doesKick:SetPoint("RIGHT")
	own.plate = UI.KeyPlate(CreateFrame("Button", nil, stage))
	own.lines = Shop.Lines(own.plate, { font = 12, pad = 10 })
	own.none = Text(stage, UI.TextFont(UI.TYPE.label), C.dim)
	own.none:SetPoint("TOPLEFT", 0, -4)
	own.none:SetText(WORDS.none)

	-- The footer
	own.gold = Text(shell.foot, UI.NameFont(UI.TYPE.body), C.head)
	own.gold:SetPoint("LEFT", WIN.button, 0)
	own.train = UI.Button(shell.foot, "", 96, TrainAll)
	own.train:SetHeight(L.key)
	own.train:SetFrameLevel(shell.foot:GetFrameLevel() + 2)
	own.train.dims = true
	own.train:Hide()

	-- The opening animation (see Shop.Desk). Pieces fade in by their `line`, and Firsts with the first of them. Both run
	-- every frame of it, so they fill the table they're given.
	desk.risers = { { own.stock, list.content }, { stage, shell.band, own.stageX, -(WIN.band + L.top) } }
	desk.Pieces = function(out)
		out[1] = stage
		local n = 1
		for _, piece in ipairs(own.heads) do
			if piece:IsShown() then
				n = n + 1
				out[n] = piece
			end
		end
		for _, piece in ipairs(own.rows) do
			if piece:IsShown() then
				n = n + 1
				out[n] = piece
			end
		end
		return out
	end
	desk.Firsts = function(out)
		out[1], out[2] = own.gold, own.train
		local n = 2
		for _, pill in ipairs(shell.pills) do
			n = n + 1
			out[n] = pill
		end
		return out
	end
	desk.Draw = function() Draw() end
	-- Where the gamepad cursor starts.
	desk.First = function()
		if own.learn:IsShown() and not own.learn.off then return own.learn end
		for _, row in ipairs(own.rows) do
			if row:IsShown() then return row end
		end
	end
	stage.line = 2
	-- Y is Blizzard's binding, so it's only labelled here.
	local function Train() return own.train:IsVisible() and not own.train.dimmed and own.train:IsEnabled() and not run and own.train or nil end
	Shop.Pad(box, {
		A = { text = function(at)
			if at == own.learn then return WORDS.learn end
			if at and at.service and at:GetParent() == own.stock then return WORDS.pick end
			return ACTION_LABEL_SELECT
		end },
		X = { text = function() return Train() and WORDS.trainKey or nil end,
			run = function() local b = Train() if b then b:Click() end end },
		Y = { text = function() return RADIAL_LABEL_SPELLBOOK end, shows = true },
	})
end

-- Drawing

-- `wide` is the band's width. The zone name shows when there are no pills.
local function DrawBand(budget, wide)
	local shell = own.shell
	local role, place = desk:Meet(pet and "pet" or "npc", visit)
	local words = math.max(80, wide - shell.left - WIN.pad)
	shell.role:SetWidth(words)
	local facts = {}
	local ready = groups[1] and groups[1].key == "ready" and groups[1] or nil
	if ready then
		facts[#facts + 1] = { text = WORDS.readyPill:format(#ready.list) .. (ready.cost > 0 and (DOT .. Price(ready.cost)) or ""), tone = "hot" }
		if ready.cost > budget then facts[#facts + 1] = { text = WORDS.short:format(Price(ready.cost - budget)), tone = "bad" } end
	elseif #services > 0 then
		facts[#facts + 1] = { text = WORDS.caught }
	end
	-- The first group waiting on a level (order below 1000) or a skill rank.
	for _, group in ipairs(groups) do
		if group.order > 0 and group.order < 50000 then
			facts[#facts + 1] = { text = group.order < 1000 and WORDS.next:format(group.order) or WORDS.nextSkill:format(group.name) }
			break
		end
	end
	local rank, most = GetTrainerTradeskillRankValues()
	if rank and most and rank > 0 then facts[#facts + 1] = { text = WORDS.skill:format(rank, most) } end
	local shown = shell:Pills(facts, L.pills)
	shell.sub:SetShown(shown == 0)
	shell.sub:SetText(role ~= "" and place or "")
	shell.sub:SetWidth(words)
end

-- Until you click a group, only Ready now and the one after it are open. `gi` is its place in `groups`.
local function Open(group, gi)
	if opened[group.key] ~= nil then return opened[group.key] end
	if group.key == "ready" then return true end
	return group.order < 90000 and (gi == 1 or (gi == 2 and groups[1].key == "ready"))
end

local function DrawRow(row, s, budget)
	row.service = s
	row.icon:SetTexture(s.texture)
	row.icon:SetDesaturated(not s.new)
	row.icon:SetAlpha(s.new and 1 or 0.5)
	row.slot:Empty(not s.new)
	row.name:SetText(s.name .. (s.rank and UI.Wrap(C.dim, "  " .. s.rank) or ""))
	UI.Ink(row.name, s.new and C.text or C.dim)
	row.cost:SetText(s.cost <= 0 and "" or Price(s.cost))
	UI.Ink(row.cost, s.new and (s.cost > budget and C.bad or C.head) or C.dim)
	row.name:SetWidth(math.max(40, row:GetWidth() - 36 - row.cost:GetStringWidth() - 14))
	local on = picked == Key(s)
	if on then
		local r, g, b = Theme.Accent()
		row.lit:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.22), CreateColor(r, g, b, 0.02))
	end
	row.lit:SetShown(on)
	row.edge:SetShown(on)
end

local function DrawList(budget)
	local stock = own.stock
	local y, rowAt, line = 0, 0, 0
	local width = L.list - 8
	for gi, group in ipairs(groups) do
		local h = Head(gi)
		h.key = group.key
		h:ClearAllPoints()
		h:SetPoint("TOPLEFT", stock, "TOPLEFT", 0, -y)
		h:SetWidth(width)
		h:Set(group.name)
		local ready = group.key == "ready"
		local badges = {}
		if group.cost > 0 then
			badges[#badges + 1] = { text = Price(group.cost), color = (ready and group.cost > budget) and C.bad or C.dim }
		end
		badges[#badges + 1] = { text = tostring(#group.list), color = ready and C.hot or C.dim }
		h:SetBadges(badges)
		h:SetAccent(ready and C.hot or nil)
		local open = Open(group, gi)
		h:SetOpen(open)
		h.line = line
		line = line + 1
		h:Show()
		local top = y
		y = y + L.head
		if open then
			y = y + L.groupTop
			local nodes = {}
			for _, s in ipairs(group.list) do
				rowAt = rowAt + 1
				local row = Row(rowAt)
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", stock, "TOPLEFT", L.indent, -y)
				row:SetWidth(width - L.indent)
				DrawRow(row, s, budget)
				row.line = line
				line = line + 1
				row:Show()
				nodes[#nodes + 1] = y - top + L.row / 2
				y = y + L.row + L.rowGap
			end
			y = y + L.groupFoot
			h:Hang(y - top - L.head, nodes)
		else
			h:Hang()
		end
		y = y + L.between
	end
	for i = #groups + 1, #own.heads do own.heads[i]:Hide() end
	for i = rowAt + 1, #own.rows do own.rows[i]:Hide() end
	own.list.content:SetSize(L.list, math.max(1, y))
	stock:SetSize(L.list, math.max(1, y))
	own.list:Update()
end

-- `room` is the stage's height.
local function DrawStage(budget, width, room)
	local stage = own.stage
	stage:SetSize(width, room)
	local s = Find(picked)
	for _, piece in ipairs({ own.item, own.name, own.sub, own.learn, own.left, own.needKick, own.doesKick, own.plate }) do
		piece:SetShown(s ~= nil)
	end
	own.none:SetShown(s == nil)
	if not s then
		own.none:SetText(#services > 0 and WORDS.choose or WORDS.none)
		for _, chip in ipairs(own.chips) do chip:Hide() end
		return
	end
	own.icon:SetTexture(s.texture)
	own.icon:SetDesaturated(s.kind ~= "available")
	own.name:SetText(s.name)
	local said = {}
	if s.rank then said[#said + 1] = s.rank end
	if s.category then said[#said + 1] = s.category end
	own.sub:SetText(table.concat(said, DOT))

	-- For pets, Learn only shows when Blizzard's list has picked the same lesson, since its button does the training.
	local short = s.cost > budget
	local can = s.new and (not pet or Chosen() == s.index)
	own.learn:SetShown(can)
	own.left:SetShown(s.new and (s.cost > 0 or not can))
	if can then
		own.learn:Say(s.cost > 0 and (WORDS.learn .. DOT .. Price(s.cost)) or WORDS.learn)
		own.learn:SetOff(short or run ~= nil)
		own.learn.tip = short and { s.name, (pet and WORDS.noPoints or WORDS.noGold) .. "." } or Asks(s) and { s.name, WORDS.confirm } or nil
		own.left:SetText(short and WORDS.lack:format(Price(s.cost - budget)) or WORDS.leaves:format(Price(budget - s.cost)))
		UI.Ink(own.left, short and C.bad or C.dim)
	elseif s.new then
		own.left:SetText(WORDS.reach)
		UI.Ink(own.left, C.dim)
	end
	-- Room for Learn and the text under it, whichever is wider.
	local aside = s.new and math.max(can and own.learn:GetWidth() or 0, own.left:IsShown() and own.left:GetStringWidth() or 0) + 12 or 0
	local words = math.max(60, width - L.icon - 12 - aside)
	own.name:SetWidth(words)
	own.sub:SetWidth(words)

	local y = L.icon + 14
	own.needKick:SetShown(#s.needs > 0)
	if #s.needs > 0 then
		own.needKick:ClearAllPoints()
		own.needKick:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, -y)
		own.needKick:SetPoint("RIGHT", stage, "RIGHT")
		own.needKick:Say(WORDS.needs)
		y = y + 22
		local x = 0
		for i, need in ipairs(s.needs) do
			local chip = Chip(i)
			chip.text:SetText(need[1])
			UI.Mipped(chip.glyph, need[2] and Skin.GLYPH.tick or UI.CLOSE_GLYPH)
			UI.Tint(chip.glyph, need[2] and C.good or C.bad)
			UI.Ink(chip.text, need[2] and C.text or C.bad)
			chip:SetTone(need[2] and C.good or C.bad)
			chip:SetWidth(math.ceil(chip.text:GetStringWidth()) + 36)
			if x > 0 and x + chip:GetWidth() > width then x, y = 0, y + L.chip + 6 end
			chip:ClearAllPoints()
			chip:SetPoint("TOPLEFT", stage, "TOPLEFT", x, -y)
			chip:Show()
			x = x + chip:GetWidth() + 8
		end
		y = y + L.chip + 14
	end
	for i = #s.needs + 1, #own.chips do own.chips[i]:Hide() end

	-- The game's tooltip text, from line 2 to skip the name.
	own.doesKick:ClearAllPoints()
	own.doesKick:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, -y)
	own.doesKick:SetPoint("RIGHT", stage, "RIGHT")
	own.doesKick:Say(WORDS.does)
	local tall, shown = own.lines:Lay(C_TooltipInfo.GetTrainerService(s.index), 2, width, room - y - 22)
	own.doesKick:SetShown(shown > 0)
	own.plate:SetShown(shown > 0)
	own.plate:ClearAllPoints()
	own.plate:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, -(y + 22))
	own.plate:SetSize(width, math.max(1, tall))
end

local function DrawFoot(budget)
	own.gold:SetText(pet and TRAINING_POINTS:format(budget) or UI.Money(budget, nil, 12))
	local plan, total, all, sum = PlanAll(budget)
	local train = own.train
	train:SetShown(all > 0)
	if all == 0 then return end
	if run then
		train.text:SetText(WORDS.training)
	elseif #plan == all or #plan == 0 then
		train.text:SetText(UI.MoneyFit(WORDS.trainAll:format(all) .. DOT .. Shop.Money(sum), train.text))
	else
		train.text:SetText(UI.MoneyFit(WORDS.trainSome:format(#plan, all) .. DOT .. Shop.Money(total), train.text))
	end
	train:SetUsable(#plan > 0 and not run, #plan == 0 and WORDS.cantAny or nil)
	local gold = own.gold:GetUnboundedStringWidth()
	own.shell:Answers({ train }, ((issecretvalue(gold) or not gold) and 0 or gold) + 16)
end

Draw = function()
	local f = ClassTrainerFrame
	Read()
	Settle()
	local budget = Budget()
	-- For pets, follow a new pick in Blizzard's list. If we don't list that lesson, nothing is picked.
	if pet then
		local chosen = Chosen()
		if chosen ~= seen then
			seen, picked = chosen, nil
			for _, s in ipairs(services) do
				if s.index == chosen then picked = Key(s) end
			end
		end
	end
	-- Otherwise pick the first lesson once yours is gone. Ready ones come first.
	if not Find(picked) and pet then
		picked = nil
	elseif not Find(picked) then
		local first = groups[1] and groups[1].list[1]
		picked = first and Key(first) or nil
	end

	local box = own.box
	local wide, tall = UI.BodySize(box)
	if issecretvalue(wide) or not wide or wide <= 0 then wide = L.w end
	if issecretvalue(tall) or not tall or tall <= 0 then tall = L.h end
	-- Blizzard places its next window beside the hidden one, so widen that to match ours.
	Shop.Size(f, math.min(wide, L.w), f:GetHeight())
	-- How far the theme's frame reaches in at each side.
	local inL, inR = UI.BodyFlush(box)
	local across = wide - inL - inR

	DrawBand(budget, across)
	DrawList(budget)
	Presses()
	local width = math.floor(across - own.stageX - L.right)
	local room = tall - (UI.HEAD.window.line + UI.LINE) - WIN.band - WIN.foot - 6 - 2 * L.top
	DrawStage(budget, width, room)
	DrawFoot(budget)
	desk:Motion()
end

Refresh = function()
	if not (M and M.on and own.box) then return end
	if ClassTrainerFrame:IsShown() then Shop.Try(M, Draw) end
end

Stale = Shop.Later(function() Refresh() end)

local function EndVisit()
	Stop()
	wipe(visit)
	picked, seen = nil, nil
	if not InCombatLockdown() then Unpress() end
	if desk and desk.motion then desk:Rest() end
end

local function PetOpen()
	return ClassTrainerFrame:IsShown() and IsPet()
end

-- Switches between your lessons and a pet's, where Blizzard's Train button goes over Learn.
local function Mode()
	pet = PetOpen()
	if pet then
		Stop()
		Shop.Theirs(own.learn, ClassTrainerFrame.TrainButton)
	else
		Shop.Ours(own.learn)
	end
end

-- The module

local EVENTS = { "TRAINER_UPDATE", "TRAINER_CLOSED", "TRAINER_SERVICE_INFO_NAME_UPDATE", "TRAINER_DESCRIPTION_UPDATE", "PLAYER_MONEY",
	"PLAYER_LEVEL_UP", "UNIT_PET_TRAINING_POINTS", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
	"SPELLS_CHANGED", "SPELL_TEXT_UPDATE", "PET_BAR_UPDATE" }
-- These only matter for pet lessons.
local PETS = { UNIT_PET_TRAINING_POINTS = true, SPELLS_CHANGED = true, SPELL_TEXT_UPDATE = true, PET_BAR_UPDATE = true }

local function Hook()
	hooksecurefunc("ClassTrainerFrame_Update", function()
		if M.on then Stale() end
	end)
	-- For pets: Blizzard's list picked a lesson, or made a row a press can click.
	hooksecurefunc("ClassTrainer_SetSelection", function()
		if M.on and pet then Stale() end
	end)
	hooksecurefunc("ClassTrainerFrame_InitServiceButton", function()
		if M.on and pet then Stale() end
	end)
	ClassTrainerFrame:HookScript("OnShow", function()
		if not (M.on and desk) then return end
		Shy.HUD.Update(own.box)
		Shop.Try(M, function()
			LetThrough()
			Mode()
			own.list:SetVerticalScroll(0)
			desk:Begin(pet and "pet" or "npc")
		end)
		Refresh()
	end)
	ClassTrainerFrame:HookScript("OnHide", EndVisit)
	local watch = CreateFrame("Frame")
	for _, event in ipairs(EVENTS) do watch:RegisterEvent(event) end
	watch:SetScript("OnEvent", function(_, event)
		if event == "TRAINER_CLOSED" then
			EndVisit()
		elseif event == "PLAYER_REGEN_DISABLED" then
			Unpress()   -- secure frames can still be moved during this event
		elseif M.on and (pet or not PETS[event]) and ClassTrainerFrame:IsShown() then
			Stale()
		end
	end)
end

local function Paint(m, kit)
	Shop.Try(m, function()
		if not desk then Build() end
		Shop.Empty(kit, ClassTrainerFrame, own.box)
		if ClassTrainerFrame:IsShown() then LetThrough() end
		Mode()
		Shy.HUD.Update(own.box)
		ns.Claim("trainAll", true)
		Refresh()
	end)
end

local function Clear(m)
	if m.on then return end   -- only a repaint
	pet = false
	Stop()
	if not InCombatLockdown() then Unpress() end
	if desk then desk:Rest() end
	if own.learn then Shop.Ours(own.learn) end
	Shop.Refill(ClassTrainerFrame)
	Shop.Unsize(ClassTrainerFrame)
	ns.Claim("trainAll", false)
	if own.box then Shy.HUD.Update(own.box) end
end

M = ns.Module({
	id = "trainer",
	title = "Trainers",
	desc = "A trainer window you can resize. It shows what you can learn now and later, and has a Train all button.",
	group = "rebuilt",
	words = "learn spells ranks",
	Ready = function() return ClassTrainerFrame ~= nil and Shop ~= nil and WIN ~= nil end,
	Hook = Hook,
	Paint = Paint,
	Clear = Clear,
	own = own,   -- for tests
})
