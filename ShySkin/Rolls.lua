-- Our loot roll cards. Each one is a child of one of Blizzard's roll frames (GroupLootFrame1 to 4), whose own art is
-- hidden. Blizzard still shows, hides and places those frames, and ShyCore's Frames.lua can move them.
-- Each card also shows ShyGear's opinion of the item and what others rolled, from the loot history.
--
--   ns.TimeLine(card, inset)   the line along the bottom that shows the time left. line:Set(left, whole) updates it
--   ns.NameList(names, all)    the names in one line. If all is more than #names, it ends with "and N more"

local ADDON, ns = ...
local UI, Slot = Shy.UI, Shy.Slot
local C = UI.colors
local Shop = ns.Shop

local M
local L = { w = 277, h = 67, pad = 9, slot = 40, key = 26, gap = 3, text = 58, line = 2 }
local FRAMES = 4      -- how many roll frames Blizzard has
local SOON = 10       -- the line turns gold at this many seconds left
local MOST = 8        -- names per kind of roll in the tooltip
local SAY = {
	upgrade = "Upgrade", later = "Upgrade at level %d", worse = "Worse than yours", same = "About the same as yours",
	cant = "You can't use it", need = "%d need", greed = "%d greed", pass = "%d pass", left = "%d to go",
	rolled = "You rolled %d", sofar = "Rolls so far", more = "and %d more",
}
-- id: the number RollOnLoot takes. name: a global string. can, why: indexes into the `can` table in Fill.
local KEYS = {
	{ id = 1, atlas = "lootroll-toast-icon-need-up", name = "NEED", can = 1, why = 4 },
	{ id = 2, atlas = "lootroll-toast-icon-greed-up", name = "GREED", can = 2, why = 5 },
	{ id = 4, atlas = "lootroll-toast-icon-transmog-up", name = "TRANSMOGRIFICATION", can = 3 },
	{ id = 0, atlas = "lootroll-toast-icon-pass-up", name = "PASS" },
}
local cards = {}
local drops = {}      -- item id -> its loot history info. Cleared when the last card hides

-- Returns nil for a secret value.
local function Open(v)
	if v == nil or issecretvalue(v) then return nil end
	return v
end

local function ItemOf(link)
	link = Open(link)
	if type(link) ~= "string" then return nil end
	return tonumber(link:match("item:(%d+)"))
end

function ns.TimeLine(card, inset)
	local line = card:CreateTexture(nil, "OVERLAY")
	line:SetHeight(L.line)
	line:SetPoint("BOTTOMLEFT", inset, inset - 3)
	local shown, gold
	function line:Set(left, whole)
		local full = card:GetWidth() - 2 * inset
		local wide = 0
		if whole and whole > 0 then wide = math.floor(math.max(0, math.min(1, left / whole)) * full + 0.5) end
		local soon = left <= SOON
		if wide ~= shown then
			shown = wide
			self:SetWidth(math.max(wide, 0.01))
			self:SetShown(wide > 0)
		end
		if soon ~= gold then
			gold = soon
			UI.Paint(self, soon and C.alert or Shy.Theme.Accent)
		end
	end
	return line
end

function ns.NameList(names, all)
	local text = table.concat(names, ", ")
	if all > #names then text = text .. (text ~= "" and ", " or "") .. SAY.more:format(all - #names) end
	return text
end

-- ShyGear's opinion of the item. Returns a text and its color, or nil.
local function Verdict(link)
	local gear = Shy.addons.Gear
	if not (gear and gear.Judge and gear.Words) or type(Open(link)) ~= "string" then return nil end
	local v = gear:Judge(link)
	if not v then return nil end
	local words = gear:Words(v)
	local said = (words and words ~= "") and (": " .. words) or ""
	if v.kind == "upgrade" then return SAY.upgrade .. said, C.good end
	if v.kind == "later" and v.later then return SAY.later:format(v.later), C.alert end
	if v.kind == "worse" then return SAY.worse .. said, C.dim end
	if v.kind == "same" then return SAY.same, C.dim end
	if v.kind == "cant" then return SAY.cant, C.dim end
	return nil
end

-- What others rolled. Returns the line for the card and the names for its tooltip, or nil if nobody has rolled yet.
-- In the names, false is a secret name.
local STATE = Enum.EncounterLootDropRollState
local function Tally(item)
	local drop = item and drops[item]
	if not drop or type(drop.rollInfos) ~= "table" then return nil end
	local need, greed, pass, left = {}, {}, {}, {}
	for _, r in ipairs(drop.rollInfos) do
		local state = Open(r.state)
		local list = left
		if state == STATE.NeedMainSpec or state == STATE.NeedOffSpec then list = need
		elseif state == STATE.Greed or state == STATE.Transmog then list = greed
		elseif state == STATE.Pass then list = pass end
		list[#list + 1] = Open(r.playerName) or false
	end
	local parts = {}
	if #need > 0 then parts[#parts + 1] = SAY.need:format(#need) end
	if #greed > 0 then parts[#parts + 1] = SAY.greed:format(#greed) end
	if #pass > 0 then parts[#parts + 1] = SAY.pass:format(#pass) end
	if #left > 0 then parts[#parts + 1] = SAY.left:format(#left) end
	if #need + #greed + #pass == 0 then return nil end
	return table.concat(parts, "  \194\183  "), { { NEED, need }, { GREED, greed }, { PASS, pass } }
end

local function Names(list)
	local names = {}
	for i = 1, math.min(MOST, #list) do
		if list[i] then names[#names + 1] = list[i] end
	end
	return ns.NameList(names, #list)
end

-- Makes a roll button. def is an entry of KEYS.
local function Key(card, def)
	local b = CreateFrame("Button", nil, card)
	b:SetSize(L.key, L.key)
	b.def = def
	b.art = b:CreateTexture(nil, "ARTWORK")
	b.art:SetAtlas(def.atlas)
	b.art:SetSize(L.key - 6, L.key - 6)
	b.art:SetPoint("CENTER")
	UI.KeyPress(b, { sink = { b.art } })
	b:SetScript("OnClick", function(self)
		if self.off or not card.rollID then return end
		RollOnLoot(card.rollID, self.def.id)
	end)
	b:HookScript("OnEnter", function(self) UI.Tip(self, _G[self.def.name], self.off and self.why or nil, { side = "TOP" }) end)
	b:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	function b:SetOff(off, why)
		self.off, self.why = off and true or false, why
		self.art:SetDesaturated(self.off)
		self:SetAlpha(self.off and 0.35 or 1)
	end
	return b
end

local function Seat(card, keys)
	local last
	for i = #keys, 1, -1 do
		local b = keys[i]
		b:ClearAllPoints()
		if b:IsShown() then
			if last then b:SetPoint("RIGHT", last, "LEFT", -L.gap, 0) else b:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -L.pad, L.pad + 1) end
			last = b
		end
	end
end

-- Updates what can change during a roll: ShyGear's opinion, the others' rolls and yours.
local function Said(card)
	local text, color = Verdict(card.link)
	if not text and card.bound then text, color = ITEM_BIND_ON_PICKUP, C.dim end
	card.verdict:SetText(text or "")
	UI.Ink(card.verdict, color or C.dim)
	local tally, who = Tally(card.itemID)
	card.tally.text:SetText(tally or "")
	card.tally.who = who
	card.tally:SetWidth(math.max(1, math.ceil(card.tally.text:GetStringWidth())))
	local mine = card.mine
	card.rolled:SetShown(mine ~= nil)
	if mine then
		card.rolled:SetText(SAY.rolled:format(mine.roll))
		UI.Ink(card.rolled, mine.winning and C.good or C.bad)
	end
	for _, b in ipairs(card.keys) do b:SetShown(mine == nil and b.offered == true) end
	Seat(card, card.keys)
end

local function Fill(card)
	local id = card.frame.rollID
	card.rollID, card.mine, card.second = id, nil, nil
	if not id then return end
	local texture, name, count, quality, bound, canNeed, canGreed, _, whyNeed, whyGreed, _, _, canTransmog = GetLootRollItemInfo(id)
	if name == nil then return end   -- Blizzard hides the frame in this case
	card.icon:SetTexture(texture)
	card.name:SetText(name)
	quality = Open(quality)
	local color = quality and ColorManager.GetColorDataForItemQuality(quality)
	if color then card.name:SetTextColor(color.r, color.g, color.b) else UI.Ink(card.name, C.text) end
	card.slot:Quality(quality)
	count = Open(count)
	card.count:SetText((count or 0) > 1 and count or "")
	card.link = Open(GetLootRollItemLink(id))
	card.itemID = ItemOf(card.link)
	card.bound = Open(bound) == true
	local can = { Open(canNeed) == true, Open(canGreed) == true, Open(canTransmog) == true, whyNeed, whyGreed }
	for _, b in ipairs(card.keys) do
		local def = b.def
		-- Like Blizzard's frame, Transmogrification replaces Greed when it's available.
		if def.id == 4 then b.offered = can[3]
		elseif def.id == 2 then b.offered = not can[3]
		else b.offered = true end
		local off = def.can ~= nil and def.id ~= 4 and not can[def.can]
		local reason = off and def.why and Open(can[def.why])
		b:SetOff(off, reason and _G["LOOT_ROLL_INELIGIBLE_REASON" .. reason] or nil)
	end
	Said(card)
end

local Tick = Shy.Clocked("ShySkin rolls", function(card)
	local id = card.rollID
	if not id then return end
	local left = Open(GetLootRollTimeLeft(id))
	local whole = Open(card.frame.rollTime)
	if not left or not whole then return end
	if left < 0 or left > whole then left = 0 end   -- the roll is over. GroupLootFrame_OnUpdate does this too
	card.line:Set(left / 1000, whole / 1000)
	local second = math.ceil(left / 1000)
	if second ~= card.second then
		card.second = second
		card.time:SetText(second > 0 and second or "")
	end
end)

local function Card(frame)
	local card = CreateFrame("Frame", nil, frame)
	card.frame = frame
	card:SetSize(L.w, L.h)
	card:SetPoint("CENTER")
	card:SetFrameLevel(frame:GetFrameLevel() + 2)
	card:EnableMouse(true)
	UI.Panel(card, { hud = true, read = true })   -- read: solid enough to read, even with a low Background
	card.icon = card:CreateTexture(nil, "ARTWORK")
	card.icon:SetSize(L.slot, L.slot)
	card.icon:SetPoint("LEFT", L.pad, 1)
	card.icon:SetTexCoord(unpack(Shop.ICON))
	card.slot = Slot.New(card, { to = card.icon, icon = card.icon, hover = false })
	card.count = card:CreateFontString(nil, "OVERLAY")
	card.count:SetFontObject(NumberFontNormal)
	card.count:SetPoint("BOTTOMRIGHT", card.icon, "BOTTOMRIGHT", 1, 0)
	card.slot:Count(card.count)
	card.item = CreateFrame("Button", nil, card)
	card.item:SetAllPoints(card.icon)
	card.item:SetScript("OnEnter", function()
		if not card.rollID then return end
		GameTooltip:SetOwner(card, "ANCHOR_RIGHT")
		GameTooltip:SetLootRollItem(card.rollID)
	end)
	card.item:SetScript("OnLeave", function() GameTooltip:Hide() end)
	card.item:SetScript("OnClick", function()
		if card.link then HandleModifiedItemClick(card.link) end
	end)
	card.time = Shop.Text(card, UI.TextFont(UI.TYPE.note), C.dim)
	card.time:SetPoint("TOPRIGHT", -L.pad, -L.pad + 1)
	card.time:SetJustifyH("RIGHT")
	card.name = Shop.Text(card, UI.TextFont(UI.TYPE.label), C.text)
	card.name:SetPoint("TOPLEFT", L.text, -L.pad + 2)
	card.name:SetPoint("RIGHT", card, "RIGHT", -L.pad - 22, 0)
	card.name:SetJustifyH("LEFT")
	card.verdict = Shop.Text(card, UI.TextFont(UI.TYPE.note), C.dim)
	card.verdict:SetPoint("TOPLEFT", L.text, -L.pad - 15)
	card.verdict:SetPoint("RIGHT", card, "RIGHT", -L.pad - 3 * (L.key + L.gap), 0)
	card.verdict:SetJustifyH("LEFT")
	card.tally = CreateFrame("Frame", nil, card)
	card.tally:SetSize(1, 12)
	card.tally:SetPoint("TOPLEFT", L.text, -L.pad - 29)
	card.tally:EnableMouseMotion(true)
	card.tally.text = Shop.Text(card.tally, UI.TextFont(UI.TYPE.small), C.dim)
	card.tally.text:SetPoint("LEFT")
	card.tally:SetScript("OnEnter", function(self)
		if not self.who then return end
		local lines = {}
		for _, kind in ipairs(self.who) do
			local names = Names(kind[2])
			if names ~= "" then lines[#lines + 1] = kind[1] .. ": " .. names end
		end
		if #lines > 0 then UI.Tip(self, SAY.sofar, table.concat(lines, "\n"), { side = "TOP" }) end
	end)
	card.tally:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	card.rolled = Shop.Text(card, UI.TextFont(UI.TYPE.label), C.good)
	card.rolled:SetPoint("BOTTOMRIGHT", -L.pad, L.pad + 5)
	card.rolled:Hide()
	card.keys = {}
	for i, def in ipairs(KEYS) do card.keys[i] = Key(card, def) end
	card.line = ns.TimeLine(card, L.pad)
	-- Blizzard sets frame.rollID before it shows the frame.
	frame:HookScript("OnShow", function()
		if M and M.on then Fill(card) end
	end)
	card:SetScript("OnHide", function()
		for _, other in ipairs(cards) do
			if other:IsVisible() then return end
		end
		wipe(drops)
	end)
	card:SetScript("OnUpdate", Tick)
	return card
end

local function Each(fn)
	for _, card in ipairs(cards) do
		if card:IsVisible() and card.rollID then fn(card) end
	end
end

local function Hook()
	local watch = CreateFrame("Frame")
	for _, event in ipairs({ "MAIN_SPEC_NEED_ROLL", "LOOT_HISTORY_UPDATE_DROP" }) do
		if not pcall(watch.RegisterEvent, watch, event) then geterrorhandler()("rolls: no event " .. event) end
	end
	watch:SetScript("OnEvent", function(_, event, a, b, c)
		if not M.on then return end
		if event == "MAIN_SPEC_NEED_ROLL" then
			local roll = Open(b)
			if not roll then return end
			Each(function(card)
				if card.rollID == a then
					card.mine = { roll = roll, winning = Open(c) == true }
					Said(card)
				end
			end)
		else
			local drop = C_LootHistory.GetSortedInfoForDrop(a, b)
			local item = drop and ItemOf(drop.itemHyperlink)
			if not item then return end
			drops[item] = drop
			Each(function(card)
				if card.itemID == item then Said(card) end
			end)
		end
	end)
	-- ShyGear may not have an answer until the item's data loads. It fires this when its answers can change.
	Shy:On("SHY_GEAR", function()
		if M.on then Each(Said) end
	end)
end

local function Paint(m, kit)
	Shop.Try(m, function()
		for i = 1, FRAMES do
			local frame = _G["GroupLootFrame" .. i]
			if frame then
				local card = cards[i]
				if not card then
					card = Card(frame)
					cards[i] = card
				end
				Shop.Empty(kit, frame, card)
				card:Show()
				if frame:IsShown() then Fill(card) end
			end
		end
	end)
end

local function Frames()
	return GroupLootFrame1, GroupLootFrame2, GroupLootFrame3, GroupLootFrame4
end

local function Clear(m)
	if m.on then return end   -- only a refresh
	for i = 1, FRAMES do
		local frame = _G["GroupLootFrame" .. i]
		if cards[i] then cards[i]:Hide() end
		if frame then Shop.Refill(frame) end
	end
end

M = ns.Module({
	id = "rolls",
	title = "Loot rolls",
	desc = "A loot roll says if the item beats what you wear, who has rolled and how long is left.",
	group = "screen",
	made = true,
	words = "need greed pass roll group loot dice upgrade",
	Ready = function() return GroupLootFrame1 ~= nil end,
	opens = Frames,
	Hook = Hook,
	Paint = Paint,
	Clear = Clear,
	cards = cards,   -- only for tests
})
