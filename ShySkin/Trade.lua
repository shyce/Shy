-- The trade window in the theme's frame: your name over your side and theirs over theirs, every item in a slot
-- rimmed in its quality's color, a side lit in the "yes" color once it has accepted.
-- Regions only. A trade can open in a fight, and every slot stays the game's own button.
-- The gold you type is a frame the game keeps to itself: it stays as it ships.

local ADDON, ns = ...
local UI = Shy.UI
local C = Shy.Skin.colors

local SIDES = { "TradePlayerItem", "TradeRecipientItem" }
local INSETS = { "TradeRecipientItemsInset", "TradeRecipientEnchantInset", "TradePlayerItemsInset", "TradePlayerEnchantInset",
	"TradePlayerInputMoneyInset", "TradeRecipientMoneyInset" }
local LIT = { "TradeHighlightPlayer", "TradeHighlightRecipient", "TradeHighlightPlayerEnchant", "TradeHighlightRecipientEnchant" }
local HALF = 172      -- their half starts this far in from the window's right edge
local NAME = { left = 14, w = 130 }   -- a name over its side: in from the side's edge as its rows are, and its room
local GLOW = 0.16     -- the wash of a side that has accepted

local M
local weak = { __mode = "k" }
local tiles = setmetatable({}, weak)   -- item button -> its slot

local function Global(name)
	local found = rawget(_G, name)
	if type(found) == "table" then return found end
end

-- A row: the game's empty-slot art and name plate away, the item in a slot.
local function Row(kit, name)
	local row, button = Global(name), Global(name .. "ItemButton")
	if not (row and button) then return end
	kit:Hide(row.SlotTexture)
	kit:Hide(Global(name .. "NameFrame"))
	tiles[button] = ns.ItemSlot(kit, button)
end

-- What a slot holds, after the game has drawn it: empty, its quality, and an item they offer that you can't use.
local function Show(name, quality, usable)
	local button = Global(name .. "ItemButton")
	local tile = button and tiles[button]
	if not tile then return end
	local held = button.hasItem ~= nil
	tile:Empty(not held)
	ns.ItemQuality(button, quality)
	if held and usable == false then
		local bad = UI.colors.bad
		tile:Mark(bad[1], bad[2], bad[3])
	else
		tile:Mark()
	end
end

local function ShowMine(id)
	local _, _, _, quality = GetTradePlayerItemInfo(id)
	Show(SIDES[1] .. id, quality)
end

local function ShowTheirs(id)
	local name, _, _, quality, usable = GetTradeTargetItemInfo(id)
	if issecretvalue(name) or issecretvalue(usable) then return Show(SIDES[2] .. id, quality) end
	Show(SIDES[2] .. id, quality, name == nil or usable == true or usable == 1)
end

-- A side that has accepted: the game shows and hides the frame, so the light stands on it.
local function Lit(kit, name)
	local frame = Global(name)
	if not frame then return end
	for _, part in ipairs({ "Top", "Middle", "Bottom" }) do kit:Hide(Global(name .. part)) end
	local good = UI.colors.good
	local wash = ns.Own(kit, frame, "wash", function(o)
		local t = o:CreateTexture(nil, "BACKGROUND")
		t:SetAllPoints(o)
		return t
	end)
	wash:SetColorTexture(1, 1, 1, 1)
	wash:SetGradient("VERTICAL", CreateColor(good[1], good[2], good[3], 0), CreateColor(good[1], good[2], good[3], GLOW))
	for i, edge in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local line = ns.Own(kit, frame, "edge" .. i, function(o)
			local t = o:CreateTexture(nil, "BORDER")
			t:SetPoint(edge[1], o, edge[1])
			t:SetPoint(edge[2], o, edge[2])
			t:SetSize(1, 1)
			return t
		end)
		line:SetColorTexture(good[1], good[2], good[3], 0.8)
	end
end

local function Name(kit, text, frame, x, y, corner)
	if not text then return end
	kit:Title(text, UI.HEAD.window.text)
	kit:Text(text, C.text)
	kit:Justify(text, "LEFT")
	kit:Place(text, NAME.w, nil, { "LEFT", frame, corner or "TOPLEFT", x, y })
end

M = ns.Module({
	id = "trade",
	title = "Trade",
	desc = "The trade window goes dark, with each item in a quality-colored slot and a side lit once it has accepted.",
	group = "window",
	words = "trading items gold accept offer",
	Ready = function() return Global("TradeFrame") ~= nil end,
	opens = function() return Global("TradeFrame") end,
	Hook = function(m)
		hooksecurefunc("TradeFrame_UpdatePlayerItem", function(id)
			if m.on and not m.native then ShowMine(id) end
		end)
		hooksecurefunc("TradeFrame_UpdateTargetItem", function(id)
			if m.on and not m.native then ShowTheirs(id) end
		end)
	end,
	Paint = function(m, kit)
		local frame = Global("TradeFrame")
		local set = ns.Window(kit, frame, { portrait = false, game = true })
		m.native = set.native == true
		if m.native then return end
		ns.Inset(kit, frame.Inset)
		for _, name in ipairs(INSETS) do ns.Inset(kit, Global(name)) end
		-- Their half: the game's wash, corner and metal bar away, a hairline between the two sides.
		kit:Hide(Global("TradeRecipientBG"))
		kit:Hide(Global("TradeRecipientBotLeftCorner"))
		kit:Hide(Global("TradeRecipientLeftBorder"))
		kit:Hide(frame.RecipientOverlay)
		local rule = ns.Hairline(kit, frame, "halves", "ARTWORK")
		rule:ClearAllPoints()
		rule:SetPoint("TOP", frame, "TOPRIGHT", -HALF, -(ns.WINDOW.head + 4))
		rule:SetPoint("BOTTOM", frame, "BOTTOMRIGHT", -HALF, 6)
		rule:SetWidth(1)
		-- Two names where the game has two portraits: each over its side, in the title's face.
		local mid = UI.HeadStripMid(set)
		Name(kit, Global("TradeFramePlayerNameText"), frame, NAME.left, mid)
		Name(kit, Global("TradeFrameRecipientNameText"), frame, -HALF + 10, mid, "TOPRIGHT")
		kit:Text(Global("TradeFramePlayerEnchantText"), UI.colors.dim)
		kit:Text(Global("TradeFrameRecipientEnchantText"), UI.colors.dim)

		for _, side in ipairs(SIDES) do
			for id = 1, MAX_TRADE_ITEMS do Row(kit, side .. id) end
		end
		for id = 1, MAX_TRADE_ITEMS do
			ShowMine(id)
			ShowTheirs(id)
		end
		for _, name in ipairs(LIT) do Lit(kit, name) end

		-- Their gold's edge away: the coins stand on a plain well.
		local gold = Global("TradeRecipientMoneyBg")
		if gold then
			kit:HideRegions(gold)
			kit:Plate(gold, { fill = UI.colors.bg })
		end
		ns.Button(kit, Global("TradeFrameTradeButton"), nil, nil, true)
		ns.Button(kit, Global("TradeFrameCancelButton"))
	end,
})
