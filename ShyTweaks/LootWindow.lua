-- The loot record's window: what you got, who got the rest and what each stay was worth. Stays stand newest
-- first, each under its place with when it was and what yours fetched. A row is the item in its quality's
-- color, how many, who won it or what it came off, and what it fetches now. It flows down to what it shows needs:
-- every sum whole and each name's first word (Least).
-- Opened from the chest on the bags' rail, a loot notice's menu, /shy tweaks loot or the settings. Clear all in
-- its header forgets the lot, asked twice.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors
local Loot = ns.Loot

local Window = {}

-- Pinned, it stays open when the bags close.
function Window.Pinned() return T.db.lootPinned == true end
ns.LootWindow = Window

local L = { w = 380, h = 340, pad = 10, band = 24, foot = 24, row = 26, stay = 26, gap = 8,
	icon = 18, said = 170, bar = 14, pick = 190, find = 170, between = 8,
	saidLeast = 80, findLeast = 124, compact = 346, full = 460 }   -- (the widths where it shows more: Density)
-- The least its body can be, which its grip reads: what it shows needs (Least measures it).
local least = { 0, 0 }
local worthW = 0   -- the worth column: as wide as the most a row fetches
local FILTERS = { "all", "mine", "group" }
local WORDS = { "All", "Yours", "Group" }

local box, list, pick, search, foot, empty
local open = false
local filter, typed = "all", ""
local free = { row = {}, stay = {} }   -- rows not in use, by kind
local used = {}                        -- item -> its row
local items = {}

local function Top() return UI.HEAD.window.line + UI.LINE + 6 end

-- How wide `text` is in a font string's font.
local function Wide(fs, text)
	local was = fs:GetText()
	fs:SetText(text or "")
	local w = fs:GetUnboundedStringWidth()
	fs:SetText(was)
	return (w and not issecretvalue(w)) and math.ceil(w) or 0
end

local function Width()
	local w = UI.BodySize(box)
	if issecretvalue(w) then return L.w end
	return math.floor(w) - L.pad * 2 - L.bar
end

-- How much it shows follows how wide it is, so it scales from a small tracker to the whole record, with no setting:
--   mini     (under 346)  the filters, then each item: its picture, name, count and worth. No search, no who or when.
--   compact  (to 460)     the search too, and when each stay was.
--   full                  who got each item, and how.
local dense = "full"
local function Density(w)
	if issecretvalue(w) then return "full" end
	return w < L.compact and "mini" or w < L.full and "compact" or "full"
end

-- When a stay was and how long it ran.
local function When(stay)
	local words = UI.Ago(stay.last) or ""
	local minutes = math.floor((stay.last - stay.first) / 60)
	if minutes >= 1 then
		words = words .. "  \194\183  " .. (minutes >= 120 and ("%d h"):format(math.floor(minutes / 60)) or ("%d min"):format(minutes))
	end
	return words
end

local function QualityColor(quality)
	if not quality then return C.text end
	local r, g, b = C_Item.GetItemQualityColor(quality)
	if not r then return C.text end
	return { r, g, b }
end

local function ClassInk(class, name)
	local tone = class and Shy.ClassColor(class)
	if not tone then return name end
	local r, g, b = tone:GetRGB()
	return ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), name)
end

-- Who won it and how, or what it came off.
local function Said(row)
	local how = Loot.How(row)
	if row.k == "group" then return ClassInk(row.class, row.who) .. (how and ("  " .. how) or "") end
	if how then return "You  " .. how end
	return row.from or ""
end

-- A stay's worth, at its head's right.
local function StayWorth(stay)
	local parts = {}
	if stay.worth > 0 then parts[#parts + 1] = UI.Money(stay.worth, true, 10) end
	if stay.coin > 0 then parts[#parts + 1] = UI.Wrap(C.dim, "coin") .. " " .. UI.Money(stay.coin, true, 10) end
	return table.concat(parts, "   ")
end

local function Place(stay) return stay.place ~= "" and stay.place or "Somewhere" end

-- Rows

local function Tip(row)
	local data = row.data
	if not (data and data.link) then return end
	UI.GameTipAt(row):SetHyperlink(data.link)
	GameTooltip:Show()
end

local function MakeRow(parent)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(L.row)
	row.light = UI.RowLight(row)
	row.rule = row:CreateTexture(nil, "ARTWORK")
	row.rule:SetHeight(1)
	row.rule:SetPoint("BOTTOMLEFT", UI.ROW_INSET, 0)
	row.rule:SetPoint("BOTTOMRIGHT")
	UI.Paint(row.rule, C.border, UI.RULE.row)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(L.icon, L.icon)
	row.icon:SetPoint("LEFT", UI.ROW_INSET + 2, 0)
	row.slot = Shy.Slot.New(row, { to = row.icon, icon = row.icon, hover = false })
	row.name = UI.Text(row, "", UI.TYPE.body, false, C.text)
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.name.shortens = true
	row.count = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.count:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
	row.worth = UI.Text(row, "", UI.TYPE.small, false, C.text)
	row.worth:SetPoint("RIGHT", -4, 0)
	row.worth:SetWidth(worthW)
	row.worth:SetJustifyH("RIGHT")
	row.said = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.said:SetPoint("RIGHT", row.worth, "LEFT", -10, 0)
	row.said:SetJustifyH("RIGHT")
	row.said:SetWordWrap(false)
	row.said.shortens = true
	row:SetScript("OnEnter", function(self)
		self.light:Set(true)
		Tip(self)
	end)
	row:SetScript("OnLeave", function(self)
		self.light:Set(false)
		GameTooltip:Hide()
	end)
	-- A held key links it in chat or tries it on, as the game's own item buttons do.
	row:SetScript("OnClick", function(self)
		if not (self.data and IsModifiedClick()) then return end
		local _, link = C_Item.GetItemInfo(self.data.link)
		if link then HandleModifiedItemClick(link) end
	end)
	return row
end

local function FillRow(row, data, width)
	row.data = data
	row:SetWidth(width)
	row.icon:SetTexture(C_Item.GetItemIconByID(data.id))
	row.slot:Quality(data.q)
	local yours = data.k ~= "group"
	UI.Ink(row.name, QualityColor(data.q))
	row.name:SetText(data.name or "")
	row.count:SetText(data.n > 1 and ("x" .. data.n) or "")
	local worth = Loot.Worth(data)
	row.worth:SetText(worth and worth > 0 and UI.Money(worth, true, 10) or "")
	row.worth:SetWidth(worthW)
	row.worth:SetAlpha(yours and 1 or 0.5)
	row.said:SetText(dense == "full" and Said(data) or "")
	-- The name has what the rest leaves, and never less than its first word: who and the worth are said whole.
	local said = dense == "full" and math.min(L.said, math.ceil(row.said:GetUnboundedStringWidth()) + 2) or 0
	row.said:SetShown(said > 0)
	row.said:SetWidth(math.max(1, said))
	local count = data.n > 1 and math.ceil(row.count:GetUnboundedStringWidth()) + 6 or 0
	local room = width - (UI.ROW_INSET + 2 + L.icon + 8) - count - said - (said > 0 and 10 or 6) - worthW - 4 - 8
	local lead = Wide(row.name, ((data.name or ""):match("%S+") or "") .. "...")
	row.name:SetWidth(math.max(lead, math.min(room, math.ceil(row.name:GetUnboundedStringWidth()) + 2)))
end

-- A stay's heading: the place over a hairline, when it was, and what yours fetched.
local function MakeStay(parent)
	local head = CreateFrame("Frame", nil, parent)
	head:SetHeight(L.stay)
	head.kicker = Shy.Shop.Kicker(head)
	head.kicker:SetPoint("BOTTOMLEFT", 0, 2)
	head.kicker:SetPoint("BOTTOMRIGHT", 0, 2)
	head.worth = UI.Text(head, "", UI.TYPE.small, false, C.text)
	head.worth:SetPoint("BOTTOMRIGHT", -4, 9)
	head.worth:SetJustifyH("RIGHT")
	return head
end

local function FillStay(head, stay, width)
	head:SetWidth(width)
	head.kicker:Say(Place(stay), dense == "mini" and "" or When(stay))
	head.worth:SetText(StayWorth(stay))
end

local MAKE = { row = MakeRow, stay = MakeStay }

local function Draw(item, may)
	local frame = used[item]
	if frame then return frame end
	local pool = free[item.kind]
	local made = false
	frame = table.remove(pool)
	if not frame then
		if not may then return nil end
		frame = MAKE[item.kind](list.view)
		frame.kind = item.kind
		made = true
	end
	used[item] = frame
	local width = Width()
	if item.kind == "row" then FillRow(frame, item.row, width) else FillStay(frame, item.stay, width) end
	return frame, made
end

-- Rows out of sight go back to be used again.
local function Placed()
	for item, frame in pairs(used) do
		if frame.listRound ~= list.round then
			used[item] = nil
			frame.data = nil
			frame:Hide()
			table.insert(free[frame.kind], frame)
		end
	end
end

local function Release()
	for item, frame in pairs(used) do
		used[item] = nil
		frame.data = nil
		frame:Hide()
		table.insert(free[frame.kind], frame)
	end
end

-- The foot's words: how many of yours are shown, and what they fetch.
local function Summed(stays)
	local n, worth, coin = 0, 0, 0
	for _, stay in ipairs(stays) do
		n, worth, coin = n + stay.items, worth + stay.worth, coin + stay.coin
	end
	if n == 0 and coin == 0 then return "", "", "" end
	local parts = {}
	if worth > 0 then parts[#parts + 1] = UI.Money(worth, true, 11) end
	if coin > 0 then parts[#parts + 1] = UI.Wrap(C.dim, "coin") .. " " .. UI.Money(coin, true, 11) end
	local short = n == 1 and "1 item" or ("%d items"):format(n)
	local long = n == 1 and "1 item of yours" or ("%d items of yours"):format(n)
	return dense == "mini" and short or long, table.concat(parts, "   "), short
end

local function EmptyWords()
	return typed ~= "" and "Nothing fits that." or (filter == "group" and "No rolls kept yet. What your group wins shows up here."
		or "Nothing looted yet. What you loot shows up here as you play.")
end

-- The least its body can be for what it shows, measured in its own fonts: the head's title and button, the filters
-- and the search side by side, every row's worth and who whole with its name's first word, every stay's place,
-- when and worth, the foot's sums, the empty words. The worth column takes the most a row fetches.
local R   -- hidden font strings in the rows' and heads' fonts, to measure what isn't drawn
local function Least(stays, text, sum, short)
	-- (Measured as the smallest it can be, the mini one: it can always be made that small.)
	worthW = 0
	local row, stayNeed = 0, 0
	for _, stay in ipairs(stays) do
		for _, data in ipairs(stay.rows) do
			local worth = Loot.Worth(data)
			worthW = math.max(worthW, worth and worth > 0 and Wide(R.worth, UI.Money(worth, true, 10)) or 0)
		end
	end
	for _, stay in ipairs(stays) do
		stayNeed = math.max(stayNeed, Wide(R.kicker.text, Shy.Shop.Upper(Place(stay))) + 10 + Wide(R.worth, StayWorth(stay)) + 4)
		for _, data in ipairs(stay.rows) do
			local count = data.n > 1 and Wide(R.count, "x" .. data.n) + 6 or 0
			local lead = Wide(R.name, ((data.name or ""):match("%S+") or "") .. "...")
			row = math.max(row, UI.ROW_INSET + 2 + L.icon + 8 + lead + count + 6 + worthW + 4 + 8)
		end
	end
	local inner = math.max(row, stayNeed) + L.bar
	local head = box.head
	local named = (head.x or 0) + Wide(head.title, head.title:GetText()) + 10 + (head.right or 0)
	local l, _, r = UI.BodyIn(box)
	local need = math.max(
		inner + 2 * L.pad,
		2 * L.pad + L.pick,
		2 * L.pad + 2 + Wide(foot.text, short) + (sum ~= "" and (10 + Wide(foot.sum, sum)) or 0) + 2,
		named - l - r)
	least[1] = need
	local _, size = empty:GetFont()
	-- (The empty words stand 60 under the band's top, 52 down the list: a stay's head and a row, or them.)
	least[2] = Top() + L.band + 8 + math.max(L.stay + L.row, 52 + math.ceil(size or 12) + 4) + 4 + L.foot
end

local function Redraw()
	if not (box and open) then return end
	local w, h = UI.BodySize(box)
	if issecretvalue(w) or issecretvalue(h) then return end
	dense = Density(w)
	local stays = Loot.Stays(filter, typed)
	local text, sum, short = Summed(stays)
	Least(stays, text, sum, short)
	-- (What it shows came to need more than it has: it grows to that, and lays out again.)
	if w < least[1] - 0.5 or h < least[2] - 0.5 then
		Shy.HUD.Made(box, L.w, L.h)
		w, h = UI.BodySize(box)
		if issecretvalue(w) or issecretvalue(h) then return end
	end
	-- (Sized while it still holds what it held: the list places its rows as it is sized.)
	local wide, tall = math.floor(w) - L.pad * 2, math.max(40, math.floor(h) - Top() - L.band - 8 - L.foot - 4)
	-- The search box gives way to the segments as the window narrows, and goes when only they fit.
	if dense == "mini" and typed ~= "" then
		typed = ""
		search:SetText("")
		stays = Loot.Stays(filter, typed)
	end
	search:SetShown(dense ~= "mini")
	search:SetWidth(math.max(L.findLeast, math.min(L.find, wide - L.pick - L.between)))
	if wide ~= list.wide or tall ~= list.height then
		list.wide = wide
		list:Resize(wide, tall)
	end
	Release()
	items = {}
	for i, stay in ipairs(stays) do
		if i > 1 then items[#items + 1] = { h = L.gap, blank = true } end
		items[#items + 1] = { h = L.stay, kind = "stay", stay = stay }
		for _, row in ipairs(stay.rows) do items[#items + 1] = { h = L.row, kind = "row", row = row } end
	end
	list:SetItems(items)
	empty:SetShown(#items == 0)
	empty:SetText(EmptyWords())
	foot.text:SetText(text)
	foot.sum:SetText(sum)
	box.head.buttons[1]:SetUsable(#Loot.Rows() > 0)
	pick:Refresh()
end
local Stale = Shy.Shop.Later(Redraw)

local function Build()
	box = UI.Window({
		id = "shytweaks.loot", portrait = "Interface\\Icons\\INV_Misc_Bag_08", name = "ShyTweaksLootWindow", title = "Loot record",
		width = L.w, height = L.h,
		point = { "CENTER", "CENTER", 0, 40 },
		shown = function() return open end,
		onClose = function()
			open = false
			if ns.LootRail then ns.LootRail() end
		end,
		head = { size = "window", title = "Loot record", icon = Shy.Skin.GLYPH.unpinned,
			buttons = { { "Clear all", 84, function() end } } },
		grip = { flow = function() Stale() end, min = least },
	})
	local pin
	pin = UI.PinHead(box.head, Window.Pinned, function()
		T.db.lootPinned = not Window.Pinned() or nil
		pin.Paint()
		if ns.LootRail then ns.LootRail() end
	end, "Keeps it open when your bags close. Dock it anywhere on the HUD.")
	UI.Twice(box.head.buttons[1], function()
		Loot.Clear()
		if ns.LootRail then ns.LootRail() end   -- (the chest goes with the last of it)
	end)
	local body = UI.Body(box)
	pick = UI.Segmented(body, WORDS, function()
		for i, name in ipairs(FILTERS) do
			if name == filter then return i end
		end
	end, function(i)
		filter = FILTERS[i]
		Redraw()
	end, { width = L.pick, height = 22 })
	pick:SetPoint("TOPLEFT", L.pad, -Top())
	-- (The longest hint whole in the box: the shorter one where the longer is cut.)
	search = UI.SearchBox(body, L.find, { placeholder = { "An item or a name", "Item or name" }, height = 22, onChange = function(text)
		typed = text or ""
		Stale()
	end })
	search:SetPoint("TOPRIGHT", -L.pad, -Top())
	list = UI.List(body, L.w - L.pad * 2, 200, { draw = Draw, onPlace = Placed })
	list.scroll:SetPoint("TOPLEFT", L.pad, -(Top() + L.band + 8))
	empty = UI.Text(body, "", UI.TYPE.body, false, C.dim)
	-- (Centred in the room between the filters and the foot, so at any height it clears the foot's hairline.)
	empty:SetPoint("TOPLEFT", body, "TOPLEFT", L.pad + 10, -(Top() + L.band + 8))
	empty:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -(L.pad + 10), L.foot + 8)
	empty:SetJustifyV("MIDDLE")
	empty:SetWordWrap(true)
	empty:SetJustifyH("CENTER")
	foot = CreateFrame("Frame", nil, body)
	UI.PlaceFoot(foot, box, L.pad, L.foot)
	foot.rule = Shy.Shop.Rule(foot)
	foot.rule:SetPoint("TOPLEFT")
	foot.rule:SetPoint("TOPRIGHT")
	foot.text = UI.Text(foot, "", UI.TYPE.note, false, C.dim)
	foot.text:SetPoint("LEFT", 2, -1)
	foot.sum = UI.Text(foot, "", UI.TYPE.note, false, C.text)
	foot.sum:SetPoint("RIGHT", -2, -1)
	R = { name = UI.Text(body, "", UI.TYPE.body), count = UI.Text(body, "", UI.TYPE.note), said = UI.Text(body, "", UI.TYPE.note),
		worth = UI.Text(body, "", UI.TYPE.small), kicker = Shy.Shop.Kicker(body) }
	for _, fs in pairs(R) do fs:Hide() end
	box:HookScript("OnShow", Stale)
	Shy:On("SHY_LOOT_RECORD", function() if open then Stale() end end)
	-- (An item the game had not loaded when it was drawn: its picture and price come a moment later.)
	local events = CreateFrame("Frame")
	events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	events:SetScript("OnEvent", function() if open then Stale() end end)
end

function Window.Open()
	if not Loot.On() then return end
	if not box then Build() end
	open = true
	Shy.HUD.Update(box)
	box:Raise()
	Redraw()
	if ns.LootRail then ns.LootRail() end
end

function Window.Close()
	if not (box and open) then return end
	open = false
	Shy.HUD.Update(box)
	if ns.LootRail then ns.LootRail() end
end

function Window.Toggle()
	if open then Window.Close() else Window.Open() end
end

function Window.Shown() return box ~= nil and open end

-- For tests: the window, its list and what the list holds.
function Window.Parts() return box, list, items, foot, pick end
function Window.Pick(name, words)
	filter, typed = name or filter, words or ""
	Redraw()
end

-- The chest on the bags' rail: there while the record holds anything.
local railed = false
function ns.LootRail()
	local bags = Shy.addons.Bags
	if not (bags and bags.RegisterRailButton) then return end
	if not railed then
		railed = true
		bags:RegisterRailButton({
			id = "loot", order = 20, glyph = "object",
			shown = function() return not T.asleep and Loot.On() end,
			lit = Window.Shown,
			tip = function(button)
				UI.Tip(button, "Loot record", "What you looted lately, and what it's worth.", { side = "TOP" })
			end,
			click = function()
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				Window.Toggle()
			end,
			-- Opened from your bags, it closes with them and comes back when they open.
			close = Window.Close, open = Window.Open, pinned = Window.Pinned,
		})
	end
	bags:RefreshRail("loot")
end
Shy:On("SHY_JOINED", function() if Loot.On() then ns.LootRail() end end)
