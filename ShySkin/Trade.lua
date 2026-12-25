-- Restyles the trade window: quality colors on the items, and a green wash over a side that has accepted.
-- Only textures and text change, so it's safe when a trade opens in combat.
-- The box you type gold in is forbidden to addons, so it isn't styled.

local ADDON, ns = ...
local UI = Shy.UI
local C = Shy.Skin.colors

local SIDES = { "TradePlayerItem", "TradeRecipientItem" }
local INSETS = { "TradeRecipientItemsInset", "TradeRecipientEnchantInset", "TradePlayerItemsInset", "TradePlayerEnchantInset",
	"TradePlayerInputMoneyInset", "TradeRecipientMoneyInset" }
local LIT = { "TradeHighlightPlayer", "TradeHighlightRecipient", "TradeHighlightPlayerEnchant", "TradeHighlightRecipientEnchant" }
local HALF = 172      -- width of their half, from the window's right edge
local NAME = { left = 14, w = 130 }
local GLOW = 0.16     -- opacity of the accepted wash

local weak = { __mode = "k" }
local tiles = setmetatable({}, weak)   -- item button -> our slot

local function Global(name)
	local found = rawget(_G, name)
	if type(found) == "table" then return found end
end

local function Row(kit, name)
	local row, button = Global(name), Global(name .. "ItemButton")
	if not (row and button) then return end
	kit:Hide(row.SlotTexture)
	kit:Hide(Global(name .. "NameFrame"))
	tiles[button] = ns.ItemSlot(kit, button)
end

-- Updates a slot after the game has. `texture` is nil for an empty one, and `usable` false marks it red.
local function Show(name, texture, quality, usable)
	local button = Global(name .. "ItemButton")
	local tile = button and tiles[button]
	if not tile then return end
	-- Not button.hasItem: the game only sets that on your side.
	local held = issecretvalue(texture) or texture ~= nil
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
	local _, texture, _, quality = GetTradePlayerItemInfo(id)
	Show(SIDES[1] .. id, texture, quality)
end

local function ShowTheirs(id)
	local _, texture, _, quality, usable = GetTradeTargetItemInfo(id)
	Show(SIDES[2] .. id, texture, quality, issecretvalue(usable) or usable == true or usable == 1)
end

-- The wash and edges for a side that has accepted. The game shows and hides `name`, the frame they're drawn on.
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

ns.Module({
	id = "trade",
	title = "Trade",
	desc = "The trade window matches your theme. Items show their quality color, and a side lights up once it accepts.",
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
		-- A thin line between the sides, in place of the metal bar.
		kit:Hide(Global("TradeRecipientBG"))
		kit:Hide(Global("TradeRecipientBotLeftCorner"))
		kit:Hide(Global("TradeRecipientLeftBorder"))
		kit:Hide(frame.RecipientOverlay)
		local rule = ns.Hairline(kit, frame, "halves", "ARTWORK")
		rule:ClearAllPoints()
		rule:SetPoint("TOP", frame, "TOPRIGHT", -HALF, -(ns.WINDOW.head + 4))
		rule:SetPoint("BOTTOM", frame, "BOTTOMRIGHT", -HALF, 6)
		rule:SetWidth(1)
		-- The portraits are hidden, so each name starts at the edge of its side.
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

		local gold = Global("TradeRecipientMoneyBg")
		if gold then
			kit:HideRegions(gold)
			kit:Plate(gold, { fill = UI.colors.bg })
		end
		ns.Button(kit, Global("TradeFrameTradeButton"), nil, nil, true)
		ns.Button(kit, Global("TradeFrameCancelButton"))
	end,
})
