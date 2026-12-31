-- One slot: Shy.Slot art plus the marks from Marks.lua.
-- A live slot is a ContainerFrameItemButtonTemplate, so every click goes through Blizzard's secure handler. Its
-- bag (SetBagID) and slot (its ID) are set once, out of combat (Grid.lua seats a button per slot for good). Setting
-- either in combat taints the click, and the slot then refuses to pick up or use anything. A holder per bag only
-- sets where the button is drawn. Blizzard's painters (Initialize, SetItemButtonCount, SetItemButtonQuality) write
-- other fields the click reads, so they're never called. Everything is set on the regions directly.
-- A stored slot (another character, or a bank away from a banker) is a plain frame, drawn flat.
--   Tile.Paint(tile)                             a live slot from the game; true when filled
--   Tile.Show(tile, slotString, guid, source)    a stored slot
--   Tile.Grid(tile)                              the grid it was made for; nil for a button that isn't ours
--   Tile.Item(tile), Tile.Dimmed(tile)           what it shows; whether a search dims it

local ADDON, ns = ...
local Skin, Slot, UI = Shy.Skin, Shy.Slot, Shy.UI
local C = Skin.colors
local Store, Marks = ns.Store, ns.Marks
local FAVORITE_ART = ns.MEDIA .. "MarkFavorite"

local Tile = {}
ns.Tile = Tile

Tile.SIZE = Slot.SIZE
Tile.GAP = Slot.GAP

local tiles = setmetatable({}, { __mode = "k" })     -- tile -> its state
local holders = setmetatable({}, { __mode = "k" })   -- grid -> { [bag] = its holder }

-- The bank's slots are gold in every look (Tile.Gild).
local GOLD = { frame = Shy.UI.colors.alert, well = { 0.20, 0.14, 0.05 }, finish = "band" }
Tile.GOLD = GOLD

-- One table for every slot, since Set doesn't keep it. `bag` gives slots the game's bag art in looks that use the
-- game's art.
local dress = { glazed = true, bag = true }
local function FillDress(s)
	dress.icon, dress.flat, dress.hover = s.icon, not s.live and not s.gold, s.live
	dress.style = s.gold and GOLD.finish or nil
	dress.color = s.steel or (s.gold and GOLD.frame or nil)
	dress.fill = s.well or (s.gold and GOLD.well or nil)
	return dress
end
local function Dress(s)
	s.slot:Set(FillDress(s))
end

-- A count set while its slot is being made is laid out before the slot has a position. The game redraws it only
-- when its text changes. So a slot made now gets its count set again on the next frame.
local unlaid = {}   -- the slots made this frame
local function LayCounts()
	local list = unlaid
	unlaid = {}
	for _, s in ipairs(list) do
		local text = s.count:GetText()
		if text and text ~= "" then
			s.count:SetText("")
			s.count:SetText(text)
		end
	end
end

local function Make(tile, grid, live, icon, count)
	local s = { grid = grid, live = live, icon = icon, count = count, marks = {}, gold = grid.gold == true, unlaid = true }
	tiles[tile] = s
	s.slot = Slot.New(tile, FillDress(s))
	s.slot:Count(count)
	return s
end

-- A frame over the grid for one bag, so its slots share a parent. The click doesn't read this frame's ID.
local function Holder(grid, bag)
	local set = holders[grid]
	if not set then
		set = {}
		holders[grid] = set
	end
	local holder = set[bag]
	if not holder then
		holder = CreateFrame("Frame", nil, grid)
		holder:SetAllPoints(grid)
		holder:SetID(bag)
		set[bag] = holder
	end
	return holder
end

local function NoItemContext()
	local result = ItemButtonUtil and ItemButtonUtil.ItemContextMatchResult
	return result and result.DoesNotApply
end

local function PlainEnter(self)
	local item = tiles[self].item
	if not item then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink(Store.Link(item.item))
	GameTooltip:Show()
end

local function PlainLeave()
	GameTooltip:Hide()
end

local function AltFavorite(tile, button)
	if button ~= "RightButton" or not IsAltKeyDown() or IsShiftKeyDown() or IsControlKeyDown() then return false end
	if CursorHasItem() then return false end
	local s = tiles[tile]
	local id = s and s.item and s.item.id
	if type(id) ~= "number" or issecretvalue(id) then return false end
	local on = Store.ToggleFavorite(id)
	PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
	return true
end

local function LiveClick(self, button)
	AltFavorite(self, button)
end

local function PlainMouseUp(self, button)
	if AltFavorite(self, button) then return end
	local item = tiles[self].item
	if not (item and IsModifiedClick("CHATLINK")) then return end
	local _, link = C_Item.GetItemInfo(Store.Link(item.item))
	if link then ChatFrameUtil.InsertLink(link) end
end

function Tile.Live(parent)
	local tile = CreateFrame("ItemButton", nil, parent, "ContainerFrameItemButtonTemplate")
	tile:GetNormalTexture():SetAlpha(0)
	tile:GetHighlightTexture():SetAlpha(0)
	-- The template shows this glow by default, and only UpdateNewItem hides it. That's never called here.
	tile.BattlepayItemTexture:Hide()
	-- Shown again whenever the button is shown, by the game's item context check. A mismatch paints a black cover over
	-- the whole slot, and that check runs as combat starts. Nothing here picks an item for a trade, so the slot never
	-- takes part.
	local cover = rawget(tile, "ItemContextOverlay")
	if cover then cover:Hide() end
	tile.GetItemContextMatchResult = NoItemContext
	local s = Make(tile, parent, true, tile.icon, tile.Count)
	s.lift = tile:GetFrameLevel() - parent:GetFrameLevel()   -- how far above the grid the template draws it
	s.slot:Light(tile:GetPushedTexture(), C.lit)
	Slot.Swipe(tile.Cooldown)
	tile:HookScript("OnClick", LiveClick)
	return tile
end

function Tile.Plain(parent)
	local tile = CreateFrame("Frame", nil, parent)
	tile:SetSize(Tile.SIZE, Tile.SIZE)
	local icon = tile:CreateTexture(nil, "BORDER")
	icon:SetAllPoints(tile)
	local count = tile:CreateFontString(nil, "ARTWORK")
	-- A live tile's icon has the template's mask. This one needs the look's.
	Make(tile, parent, false, icon, count).slot:Icon(icon)
	tile:EnableMouse(true)
	tile:SetScript("OnEnter", PlainEnter)
	tile:SetScript("OnLeave", PlainLeave)
	-- The click handler: shift puts the item's link in the chat you're typing, as a live slot's does. It also makes the
	-- slot a stop for the game's gamepad navigation, so you can look over a remembered bag on a pad.
	tile:SetScript("OnMouseUp", PlainMouseUp)
	return tile
end

-- Seats a button on this bag and slot, for good. Returns true when it's seated, false in combat when it isn't.
function Tile.Assign(tile, bag, slot)
	local s = tiles[tile]
	local held = tile:GetAttribute("bagid") == bag and tile:GetID() == slot
	if held then s.bag, s.index = bag, slot end
	if InCombatLockdown() then return held end
	local holder = Holder(s.grid, bag)
	if tile:GetParent() ~= holder then
		tile:SetParent(holder)
		-- A new parent can change the slot's frame level. Put it back where the template drew it above the grid.
		tile:SetFrameLevel(math.max(0, s.grid:GetFrameLevel() + s.lift))
	end
	if tile:GetAttribute("bagid") ~= bag then tile:SetBagID(bag) end
	if tile:GetID() ~= slot then tile:SetID(slot) end
	s.bag, s.index = bag, slot
	if not held then s.paintedEmpty = nil end   -- another slot, so paint it again
	return true
end

-- The bag and slot this button was given. Kept here so combat reads a plain number, not the button's bag field
-- (that one is for the click). Returns nothing for a stored slot, since a plain frame has no bag.
function Tile.At(tile)
	local s = tiles[tile]
	if s and s.bag ~= nil then return s.bag, s.index end
	if s and not s.live then return nil end
	return tile:GetBagID(), tile:GetID()
end

function Tile.Grid(tile)
	local s = tiles[tile]
	return s and s.grid
end

-- Corner marks are the slot's pins (Shy.Slot.PINS). A mark's id is its pin's kind, and its channel is the corner.
local CORNER = { tr = "TOPRIGHT", bl = "BOTTOMLEFT" }
local DIMMED = 0.22   -- a mark on a slot that doesn't match the search
local CUSTOM = { "tl", "top", "tint" }   -- the channels whose marks have custom art (def.make)

-- The quality mark skips white items (its test passes them by), but the slot's frame doesn't. With the mark on, a
-- white item's quality goes to the slot too, so its border is a white item's in every look.
local qualityMark
local function Quality(item, found)
	if found.border then return found.border.kind end
	if not item or item.quality ~= Enum.ItemQuality.Common then return nil end
	if not qualityMark then
		for _, def in ipairs(Marks.List()) do
			if def.id == "quality" then qualityMark = def end
		end
	end
	return qualityMark and Marks.IsOn(qualityMark) and item.quality or nil
end

-- A bag's icon in an empty slot, as the game's bags show it (ContainerFrameItemButtonMixin:GetBagIcon). Your own
-- bags only, since another character's aren't worn here.
local BAG_ICONS = { [Enum.BagIndex.Backpack] = "Interface\\Icons\\ui-hud-actionbar-bag",
	[Enum.BagIndex.Keyring] = "Interface\\ICONS\\ui-hud-actionbar-keyring" }
local function BagIcon(s)
	if not s.live or s.bag == nil then return nil end
	return BAG_ICONS[s.bag] or GetInventoryItemTexture("player", C_Container.ContainerIDToInventoryID(s.bag))
end

local FAVORITE_OFFSET = { TOPLEFT = { 1, -1 }, BOTTOMRIGHT = { -1, 1 } }
local function PlaceFavorite(tile, pin, corner)
	if pin.at == corner then return end
	pin.at = corner
	local off = FAVORITE_OFFSET[corner]
	pin.texture:ClearAllPoints()
	pin.texture:SetPoint("CENTER", tile, corner, off[1] * Slot.PIN_SEAT, off[2] * Slot.PIN_SEAT)
end

local function Draw(tile, s, item)
	local found = item and Marks.For(item) or {}

	local slot = s.slot
	slot:Empty(item == nil)
	slot:BagIcon(item == nil and BagIcon(s) or nil)
	slot:Quality(Quality(item, found))
	slot:Fresh(found.glow ~= nil)

	for channel, corner in pairs(CORNER) do
		local hit, pin = found[channel], s.marks[channel]
		local kind = hit and Slot.PINS[hit.id] and hit.id or nil
		if kind and not pin then
			pin = Slot.Pin(tile, nil, corner)
			s.marks[channel] = pin
		end
		if pin then pin:Set(kind) end
	end

	-- Favorite star: sits top-left normally, or bottom-right when an upgrade arrow holds top-left (gear never stacks).
	local fav = found.favorite ~= nil
	local favPin = s.marks.favorite
	if fav and not favPin then
		local tex = tile:CreateTexture(nil, "OVERLAY", nil, 6)
		tex:SetSize(Slot.PIN, Slot.PIN)
		UI.Mipped(tex, FAVORITE_ART)
		favPin = { texture = tex }
		s.marks.favorite = favPin
	end
	if favPin then
		if fav then PlaceFavorite(tile, favPin, found.tl and "BOTTOMRIGHT" or "TOPLEFT") end
		favPin.texture:SetShown(fav)
	end

	-- Custom art is created on first use.
	for _, channel in ipairs(CUSTOM) do
		local hit = found[channel]
		local def = hit and hit.def
		local key = "x" .. channel
		if def and def.make and not s[key] then
			s[key] = { def = def, mark = def.make(tile) }
		end
		local other = s[key]
		if other then other.def.show(other.mark, (def == other.def) and hit.kind or nil) end
	end
end

local function Settle(s)
	local item = s.item
	local alpha = s.dim and 0.26 or ((item and item.locked) and 0.7 or 1)
	s.icon:SetDesaturated(s.dim or (item ~= nil and item.locked == true))
	s.icon:SetVertexColor(alpha, alpha, alpha)
	s.count:SetAlpha(s.dim and 0.22 or 1)
	s.slot:Dim(s.dim == true)
	local mark = s.dim and DIMMED or 1
	for _, pin in pairs(s.marks) do pin.texture:SetAlpha(mark) end
	for _, channel in ipairs(CUSTOM) do
		local custom = s["x" .. channel]
		if custom and custom.def.dim then custom.def.dim(custom.mark, mark) end
	end
end

local function Fill(tile, s, item, texture)
	s.item = item
	s.icon:SetTexture(texture)
	s.icon:SetShown(texture ~= nil)
	local count = item and item.count or 0
	s.count:SetText(count > 1 and count or "")
	s.count:SetShown(count > 1)
	if count > 1 and s.unlaid then
		s.unlaid = nil
		if #unlaid == 0 then C_Timer.After(0, LayCounts) end
		unlaid[#unlaid + 1] = s
	end
	Draw(tile, s, item)
	Settle(s)
end

-- What a live slot was painted from, so a bag update repaints only the slots in it that changed.
local function Same(s, info, new)
	if not info then return s.paintedEmpty == true end
	return s.paintedEmpty == false and s.pID == info.itemID and s.pCount == info.stackCount and s.pLocked == info.isLocked
		and s.pLink == info.hyperlink and s.pQuality == info.quality and s.pBound == info.isBound
		and s.pIcon == info.iconFileID and s.pNew == new
end

local function Painted(s, info, new)
	s.paintedEmpty = info == nil
	if info then
		s.pID, s.pCount, s.pLocked, s.pLink = info.itemID, info.stackCount, info.isLocked, info.hyperlink
		s.pQuality, s.pBound, s.pIcon, s.pNew = info.quality, info.isBound, info.iconFileID, new
	end
end

-- The slot's cooldown swipe, set directly on tile.Cooldown. The game's UpdateCooldown would write fields on the button.
local function Swipe(tile, s, filled)
	local cooldown = tile.Cooldown
	if not filled then
		if s.cooling then
			s.cooling = nil
			cooldown:Hide()
		end
		return
	end
	local bag, slot = Tile.At(tile)
	local start, duration, enable = C_Container.GetContainerItemCooldown(bag, slot)
	if issecretvalue(start) or issecretvalue(duration) or issecretvalue(enable) then return end
	if duration and duration > 0 and enable ~= 0 then
		s.cooling = true
		cooldown:SetCooldown(start, duration)
	elseif s.cooling then
		s.cooling = nil
		cooldown:Hide()
	end
end

-- Sets the two fields the template's hover code reads to pick the cursor: the magnifying glass over a letter or book, and
-- over any item while the dressing room key is held. The click code reads neither. s.filled and s.readable are the values
-- last set.
local function Hinted(tile, s, info)
	local filled, readable = info and true or nil, info and info.isReadable or nil
	if s.filled ~= filled then
		s.filled = filled
		tile:SetHasItem(filled)
	end
	if s.readable ~= readable then
		s.readable = readable
		tile:SetReadable(readable)
	end
end

-- Repaints a live slot only if what it holds changed (a bag update names the bag, not the slot).
-- Returns whether it holds something.
function Tile.Repaint(tile)
	local s = tiles[tile]
	local bag, slot = Tile.At(tile)
	local info = C_Container.GetContainerItemInfo(bag, slot)
	if issecretvalue(info) then return s.item ~= nil end
	local new = info ~= nil and Marks.IsNew(bag, slot) or false
	if Same(s, info, new) then return s.item ~= nil end
	return Tile.Paint(tile, info)
end

function Tile.Paint(tile, info)
	local s = tiles[tile]
	local bag, slot = Tile.At(tile)
	if info == nil then
		local ok, got = pcall(C_Container.GetContainerItemInfo, bag, slot)
		if not ok or issecretvalue(got) then return s.item ~= nil end
		info = got
	end
	if issecretvalue(info) then return s.item ~= nil end
	if info and (issecretvalue(info.itemID) or issecretvalue(info.iconFileID)) then return s.item ~= nil end
	Painted(s, info, info ~= nil and Marks.IsNew(bag, slot) or false)
	Hinted(tile, s, info)
	local texture = info and info.iconFileID
	local item = Marks.Item(bag, slot)
	if item then
		item.item = info.hyperlink and Store.ItemString(info.hyperlink) or tostring(item.id)
		item.name = info.itemName
	end
	Fill(tile, s, item, texture)
	Swipe(tile, s, texture ~= nil)
	return item ~= nil
end

function Tile.Show(tile, slot, guid, source)
	local s = tiles[tile]
	local item = Marks.Remembered(slot, guid, source)
	local texture
	if item then
		local _, _, _, _, icon = C_Item.GetItemInfoInstant(item.id or 0)
		texture = icon
	end
	Fill(tile, s, item, texture)
	return item ~= nil
end

function Tile.Dim(tile, dimmed)
	local s = tiles[tile]
	dimmed = dimmed and true or false
	if s.dim == dimmed then return end
	s.dim = dimmed
	Settle(s)
end

function Tile.Item(tile)
	return tiles[tile].item
end

function Tile.Dimmed(tile)
	return tiles[tile].dim == true
end

-- Sets the frame to a color (a focused bag's), or back to steel (gold on a bank slot).
function Tile.Steel(tile, color)
	local s = tiles[tile]
	if s.steel == color then return end
	s.steel = color
	s.slot:Steel(color or (s.gold and GOLD.frame or nil))
end

-- Sets the well to a color (a special bag's kind, deep), or back to the look's (gold on a bank slot).
function Tile.Well(tile, color)
	local s = tiles[tile]
	if s.well == color then return end
	s.well = color
	Dress(s)
	Settle(s)
end

function Tile.Welled(tile)
	return tiles[tile].well
end

-- Turns a bank slot gold (Tile.GOLD), or back to the bags' look.
function Tile.Gild(tile, on)
	local s = tiles[tile]
	on = on and true or false
	if s.gold == on then return end
	s.gold = on
	Dress(s)
	Settle(s)
end

function Tile.Steeled(tile)
	return tiles[tile].steel
end

function Tile.Filled(tile)
	return tiles[tile].item ~= nil
end

function Tile.Cooldown(tile)
	local s = tiles[tile]
	if s.item then Swipe(tile, s, true) end
end

-- Redraws every slot after the enabled marks change.
function Tile.Restyle()
	for tile, s in pairs(tiles) do
		Draw(tile, s, s.item)
		Settle(s)
	end
end
