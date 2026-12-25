-- The game's bag windows: the combined bag and the separate ones.
--
-- Item buttons are pooled and the pool grows, so we paint after every ContainerFrame_GenerateFrame.
-- UpdateSearchBox re-anchors the search box and sort button on every bag update. We move them again after it, and
-- keep Blizzard's anchors to restore.
-- In a look with the game's art (ns.GameArt) only the slots and the free count are ours.
-- GamepadBagBar is hidden outside gamepad mode. Its OnLoad doesn't hide its buttons there, and the backpack button
-- would cover the sort button and take its clicks.

local ADDON, ns = ...
local UI = Shy.UI
local C = Shy.Skin.colors

local TITLE = UI.HEAD.window.line - 2   -- height of the title strip

-- From ContainerFrame.lua: slot size, gap, right inset and the top of the slot grid. COINS is the width we keep free
-- for the gold text.
local SLOT, GAP, INSET, GRID, COINS = 37, 5, 8, 75, 168
local HEAD = TITLE + 4   -- bottom of the title strip and its line
local ROW = 22           -- height of the search box and sort button
local ROW_Y = math.floor(HEAD + (GRID - HEAD - ROW) / 2)
local SEARCH_PAD = { 4, 2 }      -- how far the search box's background reaches past it: x, y
local BARS = { 14, 10, 6 }       -- widths of the sort icon's three bars
local LOW = 3                    -- free slots left when Blizzard warns that your bags are filling up

local tiles = {}    -- item button -> its slot
local hooked = {}
local stood = {}    -- search box or sort button -> Blizzard's anchors and size { points, w, h }
local ours = {}     -- search box or sort button -> true while it's at our anchors

local function Bags()
	local list = { ContainerFrameCombinedBags }
	for _, frame in ipairs(ContainerFrameContainer.ContainerFrames) do list[#list + 1] = frame end
	return list
end

local function OnGamepad()
	return C_InputInterfaceStyle.GetCurrentStyle() == Enum.InputDeviceInterfaceType.Gamepad
end

-- On an empty slot Blizzard's icon shows slot art, so we fade it out.
local function ShowSlot(kit, button, empty)
	kit:Fade(button.icon, empty and 0 or 1)
	tiles[button]:Empty(empty)
end

local function ShowQuality(kit, button, quality)
	kit:Hide(button.IconBorder)
	tiles[button]:Quality(quality)
end

local function PaintSlots(m, kit, frame)
	-- A look can give these slots its bag slot style, and leave the bag's picture out of the empty ones.
	local bag = UI.LookSays("gameBags") == "bag" or nil
	local bare = bag and UI.LookSays("bagPicture") == false
	for _, button in ipairs(frame.Items) do
		-- Only buttons new to the pool need this.
		if not kit:Has(button.NormalTexture) then
			kit:Hide(button.NormalTexture)
			kit:Hide(button.HighlightTexture)
			if bare and button.EmptyBagIcon then kit:Hide(button.EmptyBagIcon) end
			tiles[button] = kit:Tile(button, { icon = button.icon, bag = bag })
			ns.Lit(kit, button.PushedTexture, button, C.lit)
			kit:Swipe(button.Cooldown)
			ns.Number(kit, button.Count)
			local bag = button:GetBagID()
			local info = bag ~= nil and C_Container.GetContainerItemInfo(bag, button:GetID()) or nil
			ShowSlot(kit, button, bag ~= nil and info == nil)
			ShowQuality(kit, button, info and info.quality)
			if not hooked[button] then
				hooked[button] = true
				hooksecurefunc(button, "SetItemButtonTexture", function(self, texture)
					if m.on then ShowSlot(m.kit, self, texture == nil) end
				end)
				hooksecurefunc(button, "SetItemButtonQuality", function(self, quality)
					if m.on then ShowQuality(m.kit, self, quality) end
				end)
			end
		end
	end
end

-- The search box and the sort button

-- Records Blizzard's anchors and size. `sized`: read the size every time. Blizzard only sets the search box's.
local function Keep(frame, sized)
	local s = stood[frame]
	if not s then
		s = {}
		stood[frame] = s
	end
	if sized or not s.w then s.w, s.h = frame:GetSize() end
	s.points = {}
	for i = 1, frame:GetNumPoints() do s.points[i] = { frame:GetPoint(i) } end
	ours[frame] = false
end

-- Use only a TOPRIGHT point. Blizzard sets the sort button's TOPRIGHT without ClearAllPoints, so any other would stay.
local function Stand(frame, width, height, x, y, bag)
	frame:ClearAllPoints()
	frame:SetPoint("TOPRIGHT", bag, "TOPRIGHT", x, y)
	frame:SetSize(width, height)
	ours[frame] = true
end

local function PutBack(frame)
	local s = stood[frame]
	if not (s and ours[frame]) then return end
	frame:ClearAllPoints()
	for _, point in ipairs(s.points) do frame:SetPoint(unpack(point)) end
	frame:SetSize(s.w, s.h)
	ours[frame] = false
end

-- Lays out the search box and sort button. `placed`: Blizzard has just anchored them.
local function Row(frame, placed)
	local search, sort = BagItemSearchBox, BagItemAutoSortButton
	if search:GetParent() ~= frame then return end
	if OnGamepad() or ns.GameArt() then
		if placed then
			ours[search], ours[sort] = false, false
		else
			PutBack(search)
			PutBack(sort)
		end
		return
	end
	if placed or not ours[search] then Keep(search, true) end
	if placed or not ours[sort] then Keep(sort) end
	if #stood[search].points == 0 then return end   -- no bag has been opened yet
	local wide = frame:GetColumns() * (SLOT + GAP) - GAP
	Stand(sort, SLOT, ROW, -INSET, -ROW_Y, frame)
	Stand(search, wide - SLOT - GAP - 2 * SEARCH_PAD[1], ROW - 2 * SEARCH_PAD[2],
		-(INSET + SLOT + GAP + SEARCH_PAD[1]), -(ROW_Y + SEARCH_PAD[2]), frame)
end

local function PaintTools(kit)
	local search = BagItemSearchBox
	kit:Hide(search.Left)
	kit:Hide(search.Middle)
	kit:Hide(search.Right)
	kit:Plate(search, { x = -SEARCH_PAD[1], y = -SEARCH_PAD[2], fill = UI.colors.bg, hover = true })

	local sort = BagItemAutoSortButton
	kit:Hide(sort:GetNormalTexture())
	kit:Hide(sort:GetHighlightTexture())
	ns.Lit(kit, sort:GetPushedTexture(), sort, C.lit)
	kit:Key(sort)
	for i, width in ipairs(BARS) do
		local bar = ns.Own(kit, sort, "bar" .. i, function(owner)
			local t = owner:CreateTexture(nil, "ARTWORK")
			t:SetSize(width, 2)
			t:SetPoint("TOPLEFT", owner, "CENTER", -BARS[1] / 2, 9 - i * 4)
			return t
		end)
		UI.Paint(bar, C.glyph)
	end
end

-- The gold line and the free slot count

local function CountText(owner)
	return UI.Words(owner, UI.TYPE.note)
end

local counted = {}   -- Count's scratch table: bag id -> true
-- Gold when you're low on slots, red when full.
local function Count(kit, frame)
	local border = frame.MoneyFrame.Border
	local free = ns.Own(kit, border, "free", function(owner)
		local text = CountText(owner)
		text:SetPoint("LEFT", owner, "LEFT", 8, 0)
		return text
	end)
	local of = ns.Own(kit, border, "of", function(owner)
		local text = CountText(owner)
		text:SetPoint("LEFT", free, "RIGHT", 0, 0)
		return text
	end)
	local room, slots = 0, 0
	wipe(counted)
	for _, button in ipairs(frame.Items) do
		local bag = button:GetBagID()
		if bag then
			slots = slots + 1
			if not counted[bag] then
				counted[bag] = true
				room = room + (C_Container.GetContainerNumFreeSlots(bag) or 0)
			end
		end
	end
	if slots == 0 then
		free:SetText("")
	elseif room == 0 then
		free:SetText("Full")
	else
		free:SetFormattedText("%d free", room)
	end
	UI.Ink(free, (room == 0 and UI.colors.bad) or (room <= LOW and UI.colors.alert) or UI.colors.text)
	-- The total doesn't fit in the narrow backpack.
	local wide = frame:GetColumns() * (SLOT + GAP) - GAP
	of:SetText((room > 0 and wide - COINS > 80) and (" of " .. slots) or "")
	UI.Ink(of, UI.colors.dim)
end

local function PaintBag(m, kit, frame)
	local money = frame.MoneyFrame   -- only on the backpack and the combined bag
	if ns.GameArt() then
		ns.Window(kit, frame, { game = true })
		if money then Count(kit, frame) end
		PaintSlots(m, kit, frame)
		return
	end
	kit:Hide(frame.NineSlice)
	kit:Hide(frame.Bg)
	kit:Hide(frame.ItemSlotBackground)
	local portrait = frame.PortraitContainer
	kit:Unmask(portrait.portrait, portrait.CircleMask)
	kit:Hide(frame.PortraitButton.Highlight)
	local set = kit:Head(frame, { text = frame.TitleContainer.TitleText, icon = portrait.portrait })
	set.owner = frame
	if frame.CloseButton then ns.Close(kit, frame.CloseButton) end
	kit:HeadRail(set, { close = frame.CloseButton })
	if money then
		kit:HideRegions(money.Border)
		kit:Plate(money.Border, { fill = UI.colors.bg })
		Count(kit, frame)
		Row(frame)
	end
	PaintSlots(m, kit, frame)
end

local stoodDown = false   -- true while we hide GamepadBagBar

-- Shows the bar again only if we hid it.
local function SettleGamepadBar(m)
	local bar = GamepadBagBar
	local function Settle()
		local away = m:IsOn() and not OnGamepad()
		if away == stoodDown then return end
		stoodDown = away
		bar:SetShown(not away)
	end
	if bar:IsProtected() then ns.AfterCombat("bags:gamepadBar", Settle) else Settle() end
end

ns.Module({
	id = "bags",
	title = "Bags",
	desc = "The game's bags become dark panels with quality-colored slots, and the gold line counts your free slots.",
	group = "window",
	words = "backpack inventory",
	-- ShyBags' window replaces the game's bags.
	shown = function()
		local bags = Shy.addons.Bags
		return not (bags and bags.WindowOn and bags:WindowOn())
	end,

	Hook = function(m)
		hooksecurefunc("ContainerFrame_GenerateFrame", function(frame)
			if m.on then PaintBag(m, m.kit, frame) end
		end)
		for _, frame in ipairs(Bags()) do
			if frame.MoneyFrame then
				hooksecurefunc(frame, "UpdateSearchBox", function(self)
					if m.on then Row(self, true) end
				end)
			end
		end
		local events = CreateFrame("Frame")
		events:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")   -- gamepad mode on or off
		events:RegisterEvent("BAG_UPDATE_DELAYED")
		events:SetScript("OnEvent", function(_, event)
			if event == "INPUT_DEVICE_INTERFACE_TRANSITION" then
				m:Refresh()
			elseif m.on then
				for _, frame in ipairs(Bags()) do
					if frame.MoneyFrame and frame:IsShown() then Count(m.kit, frame) end
				end
			end
		end)
	end,

	opens = function() return unpack(Bags()) end,
	-- Paint waits until a bag opens. This runs at login.
	Switch = function(m) SettleGamepadBar(m) end,

	Clear = function(m)
		if not m.on then
			PutBack(BagItemSearchBox)
			PutBack(BagItemAutoSortButton)
		end
	end,

	Paint = function(m, kit)
		if ns.GameArt() then
			PutBack(BagItemSearchBox)
			PutBack(BagItemAutoSortButton)
		else
			PaintTools(kit)
		end
		for _, frame in ipairs(Bags()) do PaintBag(m, kit, frame) end
	end,
})
