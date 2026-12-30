-- Lockboxes: a secure button that casts Pick Lock on a lockbox your Lockpicking can open.
-- Pick Pocket: loot totals for this session and all time on this character.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors

local WIDTH, PAD = 290, 10
-- The lockbox row's starting height, its min and max size, and the icon sizes that follow its height.
local ROW = { tall = 60, least = { 200, 44 }, most = { 480, 96 }, icon = 34, room = 26, small = 22, big = 56 }

local box, button, found
local REQUIRES = "^" .. ITEM_MIN_SKILL
	:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
	:gsub("%%%%s", ".-")
	:gsub("%%%%d", "(%%d+)") .. "$"

local function LockpickingSkill()
	for i = 1, C_SkillInfo.GetNumSkillLines() do
		local info = C_SkillInfo.GetSkillLineInfo(i)
		if info and info.skillID == ns.SKILL_LOCKPICKING then return info.rank + info.modifier end
	end
end

-- Items already seen not to be lockboxes. Skips their tooltip scan on later bag updates.
local plainItems = {}

-- Lockboxes in the bags you can open. Returns a list of { bag, slot, itemID, need, skill }.
local function FindLockboxes()
	local list = {}
	if not C_SpellBook.IsSpellKnown(ns.SPELL_PICK_LOCK) then return list end
	local skill = LockpickingSkill()
	for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and not plainItems[info.itemID] then
				local data = C_TooltipInfo.GetBagItem(bag, slot)
				local locked, need = false, nil
				for _, line in ipairs(data and data.lines or {}) do
					local text = line.leftText
					if text == LOCKED then locked = true end
					local n = text and text:match(REQUIRES)
					if n then need = tonumber(n) end
				end
				if locked and (not skill or not need or skill >= need) then
					list[#list + 1] = { bag = bag, slot = slot, itemID = info.itemID, need = need, skill = skill }
				elseif not locked and not need and not info.hasLoot then
					plainItems[info.itemID] = true
				end
			end
		end
	end
	return list
end

local function UpdateLockboxes()
	if InCombatLockdown() or not box then return end
	found = T.db.lockboxes.shown and FindLockboxes() or {}
	local first = found[1]
	if first then
		button:SetAttribute("target-bag", first.bag)
		button:SetAttribute("target-slot", first.slot)
		button.icon:SetTexture(C_Item.GetItemIconByID(first.itemID))
		button.name:SetText(C_Item.GetItemNameByID(first.itemID) or "Lockbox")
		local detail = first.need and ("needs " .. first.need .. (first.skill and ("  \194\183  you have " .. first.skill) or "")) or ""
		if #found > 1 then detail = detail .. ("  \194\183  %d more"):format(#found - 1) end
		button.detail:SetText(detail)
	end
	Shy.HUD.Update(box)
end

-- The text takes the width. The icon scales with the height.
local function LayLockbox(_, _, height)
	if not button then return end
	local side = math.max(ROW.small, math.min(ROW.big, height - ROW.room))
	button.icon:SetSize(side, side)
end

local function SetupLockboxes()
	box = Shy.HUD.Create({
		id = "shyrogue-lockboxes",
		group = "trackers",
		title = "Lockboxes",
		width = WIDTH,
		height = ROW.tall,
		point = { "CENTER", "CENTER", 0, 110 },
		shown = function() return found and #found > 0 end,
		secure = true,
		grip = { flow = LayLockbox, min = ROW.least, max = ROW.most },
	})
	UI.Panel(box, { hud = true })

	button = CreateFrame("Button", nil, box, "SecureActionButtonTemplate")
	button:SetPoint("TOPLEFT", 4, -4)
	button:SetPoint("BOTTOMRIGHT", -4, 4)
	button:RegisterForClicks("AnyUp", "AnyDown")
	button:SetAttribute("type", "spell")
	button:SetAttribute("spell", tostring(ns.SPELL_PICK_LOCK))
	local hl = button:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	UI.Paint(hl, C.hot, UI.HOVER.row)
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetSize(ROW.icon, ROW.icon)
	button.icon:SetPoint("LEFT", 6, 0)
	-- The whole row is the button and has a highlight, so the slot gets none.
	Shy.Slot.New(button, { to = button.icon, icon = button.icon, hover = false })
	local action = UI.Text(button, "Pick lock", UI.TYPE.label, true, C.good)
	action:SetPoint("RIGHT", -8, 0)
	button.name = UI.Text(button, "", UI.TYPE.title, true)
	button.name:SetPoint("BOTTOMLEFT", button.icon, "RIGHT", 10, 1)
	button.name:SetPoint("BOTTOMRIGHT", action, "LEFT", -8, 1)
	button.name:SetJustifyH("LEFT")
	button.name:SetWordWrap(false)
	button.detail = UI.Text(button, "", UI.TYPE.note, false, C.dim)
	button.detail:SetPoint("TOPLEFT", button.icon, "RIGHT", 10, -2)
	button.detail:SetPoint("TOPRIGHT", action, "LEFT", -8, -2)
	button.detail:SetJustifyH("LEFT")
	button.detail:SetWordWrap(false)

	local events = CreateFrame("Frame")
	for _, event in ipairs({ "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED", "PLAYER_REGEN_ENABLED" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", UpdateLockboxes)
	Shy:On("SHY_SPELLS", function() UpdateLockboxes() end)   -- fires once you learn Pick Lock
	table.insert(ns.refreshers, UpdateLockboxes)
	UpdateLockboxes()
end

local session = { money = 0, items = 0, value = 0 }
local pocketUntil = 0      -- window after a Pick Pocket lands
local moneyUntil = 0       -- PLAYER_MONEY from that loot can arrive after LOOT_CLOSED
local looting = false
local lastMoney

local function Add(money, items, value)
	local all = ShyRogueCharDB
	session.money, session.items, session.value = session.money + money, session.items + items, session.value + value
	all.money, all.items, all.value = all.money + money, all.items + items, all.value + value
	if ns.RefreshOptions then ns.RefreshOptions() end   -- the settings show the totals
end

local function OnLootReady()
	if GetTime() > pocketUntil then return end
	pocketUntil = 0   -- LOOT_READY can fire twice per pocket
	looting = true
	local items, value = 0, 0
	for i = 1, GetNumLootItems() do
		if GetLootSlotType(i) == Enum.LootSlotType.Item then
			local _, _, quantity = GetLootSlotInfo(i)
			local link = GetLootSlotLink(i)
			local price = link and select(11, C_Item.GetItemInfo(link)) or 0
			items = items + (quantity or 1)
			value = value + price * (quantity or 1)
		end
	end
	Add(0, items, value)
end

local function OnMoney()
	local now = GetMoney()
	local gained = lastMoney and now - lastMoney or 0
	lastMoney = now
	if gained > 0 and (looting or GetTime() < moneyUntil) then
		Add(gained, 0, 0)
	end
end

function ns.LootLines()
	local all = ShyRogueCharDB
	return {
		{ "This session", ns.Money(session.money) .. ("  |cff999999+ %d items (%s)|r"):format(session.items, ns.Money(session.value)) },
		{ "All time", ns.Money(all.money) .. ("  |cff999999+ %d items (%s)|r"):format(all.items, ns.Money(all.value)) },
	}
end

function ns.ShowLootTooltip(owner)
	local rows = {}
	for _, line in ipairs(ns.LootLines()) do
		rows[#rows + 1] = { glyph = "coin", text = line[1], right = line[2], color = C.dim }
	end
	UI.Tip(owner, "Pick Pocket", nil, { width = 300, sections = { { rows = rows } } })
end

function ns.PrintLoot()
	for _, line in ipairs(ns.LootLines()) do T:Print(line[1] .. ": " .. line[2]) end
end

function ns.ResetLoot()
	session.money, session.items, session.value = 0, 0, 0
	ShyRogueCharDB.money, ShyRogueCharDB.items, ShyRogueCharDB.value = 0, 0, 0
end

local function SetupPickpocket()
	lastMoney = GetMoney()
	local events = CreateFrame("Frame")
	events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	for _, event in ipairs({ "LOOT_READY", "LOOT_CLOSED", "PLAYER_MONEY" }) do events:RegisterEvent(event) end
	events:SetScript("OnEvent", function(_, event, ...)
		if event == "UNIT_SPELLCAST_SUCCEEDED" then
			local spellID = select(3, ...)
			if not issecretvalue(spellID) and spellID == ns.SPELL_PICK_POCKET then pocketUntil = GetTime() + 3 end
		elseif event == "LOOT_READY" then
			OnLootReady()
		elseif event == "LOOT_CLOSED" then
			if looting then moneyUntil = GetTime() + 2 end
			looting = false
		elseif event == "PLAYER_MONEY" then
			OnMoney()
		end
	end)
end

function ns.SetupThief()
	SetupPickpocket()
	if not InCombatLockdown() then return SetupLockboxes() end
	-- The box has a secure button, which can't be set up in combat.
	local wait = CreateFrame("Frame")
	wait:RegisterEvent("PLAYER_REGEN_ENABLED")
	wait:SetScript("OnEvent", function(self)
		self:UnregisterAllEvents()
		SetupLockboxes()
	end)
end
