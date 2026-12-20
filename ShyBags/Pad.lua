-- Your bags on a gamepad, in the game's gamepad mode. Each window (bags, bank) is a core window. The game's own
-- navigation moves over its slots, which are the game's own item buttons. The core's footer says what each key does:
--   A   the navigation's own press: the slot's left click (Move, Place, Stack, Swap, Apply, Repair).
--   X   the slot's right-click, pressed securely (UI.PadAction's secure button) so click-only actions work.
--       With an item held: Put away. Typing a search: Clear.
--   Y   More: the item's menu and the bags'. On an empty slot: Manage Bag.
--   LB/RB  the character before and after the one shown.
--   View   the search box. Pressed again, it searches as Enter does.
--   B   puts back a held item, or leaves the search box. Else Close.
-- The bag column has its own keys. None of it binds in combat. A and B, the navigation's own keys, still work there.
--   Pad.Init(win, opts)   a window: opts.grid() returns the grid it shows, opts.bank marks the bank's
--   Pad.Column(band)      the bag column
--   Pad.Back()            B, which a window's close checks first. True when it put an item back or left the box
--   Pad.Searched()        a search changed, so move the pad to the first item found
--   Pad.Does(tile), Pad.Press(tile), Pad.More(tile)   X's, A's and Y's words on a slot (nil: not now)
--   Pad.Menu(tile, win)   Y's menu, as UI.Menu's rows

local ADDON, ns = ...
local UI = Shy.UI
local Tile = ns.Tile

local Pad = {}
ns.Pad = Pad

local KEYS = Enum.BagIndex.Keyring
local FEED_PET = 6991   -- the hunter's Feed Pet (the spell the game's own gamepad bags feed with)
local WORDS = {
	attach = "Attach", swap = "Swap", away = "Put away", characters = "Characters",
	find = "Find everywhere", unfind = "Clear search", kept = "Kept searches", bags = "Bags", bank = "Bank",
	many = "How many", take = "Pick them up", sure = "Sure? %s is gone for good.",
	empty = "Empty this bag", stop = "Stop emptying", cleanBank = "Clean up bank",
	showKeys = "Show keys", hideKeys = "Hide keys", shared = "Shared", unshare = "Don't share",
	favorite = "Favorite", unfavorite = "Remove favorite",
}

local grids = setmetatable({}, { __mode = "k" })    -- window -> function() -> the grid it shows
local banks = setmetatable({}, { __mode = "k" })    -- window -> true: the bank's
local firsts = setmetatable({}, { __mode = "k" })   -- window -> where the pad starts on it (UI.PadFirst)

local function Shown(f)
	return type(f) == "table" and type(f.IsShown) == "function" and f:IsShown() == true
end

-- What a slot holds, or nil (empty, or not readable now).
local function Info(bag, slot)
	local info = C_Container.GetContainerItemInfo(bag, slot)
	if issecretvalue(info) or not info or info.itemID == nil or issecretvalue(info.itemID) then return nil end
	return info
end

-- For a live slot of ours, returns its bag and slot. Nil for a stored slot, or a button that isn't ours.
local function Slot(tile)
	if not (tile and Tile.Grid(tile)) then return nil end
	return Tile.At(tile)
end

-- A spell waiting for an item target (an enchant, a lockpick). A click on a slot casts it.
local function Targeting()
	return SpellIsTargeting() and (SpellCanTargetItem() or SpellCanTargetItemID()) and true or false
end

local function Worn(bag, slot)
	local now, most = C_Container.GetContainerItemDurability(bag, slot)
	return now ~= nil and most ~= nil and now < most
end

local function HeldFrom()
	local at = C_Cursor.GetCursorItem()
	if at and at:IsBagAndSlot() then return at:GetBagAndSlot() end
end

-- The bags you carry: the backpack and the bags in its row (not the key ring, nor the bank's).
local function Carried(bag)
	return bag ~= nil and bag >= Enum.BagIndex.Backpack and bag <= NUM_BAG_SLOTS
end

-- Whether the auction house takes it, as the game's slot checks (ContainerFrameItemButton_OnClick).
local function Auctionable(bag, slot)
	if AuctionHouseFrame:IsListingAuctions() then return true end
	return C_AuctionHouse.IsSellItemValid(ItemLocation:CreateFromBagAndSlot(bag, slot), false) == true
end

-- A letter being written: the game's send page, or ShySkin's mailbox replacing it. There the game's page is
-- hidden but still marked open, so the right-click attaches.
local function Writing()
	if Shown(SendMailFrame) then return true end
	local skin = Shy.addons.Skin
	return skin ~= nil and skin.Writing ~= nil and skin:Writing() == true
end

function Pad.Does(tile)
	local bag, slot = Slot(tile)
	if bag == nil or CursorHasItem() or InRepairMode() then return nil end
	local info = Info(bag, slot)
	if not info or info.isLocked then return nil end
	if Targeting() then return CONTEXT_ACTION_LABEL_APPLY end
	if Shown(MerchantFrame) then
		-- The buyback page sells nothing, so the game's slot does nothing there.
		return MerchantFrame.selectedTab == 1 and CONTEXT_ACTION_LABEL_SELL or nil
	end
	if Shown(AuctionHouseFrame) and Auctionable(bag, slot) then return CONTEXT_ACTION_LABEL_SELL end
	if Shown(TradeFrame) then return not info.isBound and TRADE or nil end
	if Writing() then return not info.isBound and WORDS.attach or nil end
	if Shown(BankFrame) then return ns.Window.IsBank(tile) and WITHDRAW or DEPOSIT end
	if info.isReadable then return CONTEXT_ACTION_LABEL_READ end
	if info.hasLoot then return CONTEXT_ACTION_LABEL_OPEN end
	if C_Item.IsUsableItem(info.itemID) then return CONTEXT_ACTION_LABEL_USE end
	if C_Item.IsEquippableItem(info.itemID) then return CONTEXT_ACTION_LABEL_EQUIP end
end

-- False where A does nothing, so no A in the footer. Nil off our slots, for the footer's own Select.
function Pad.Press(tile)
	if not (tile and Tile.Grid(tile)) then return nil end
	local bag, slot = Tile.At(tile)
	if bag == nil then return false end
	local info = Info(bag, slot)
	if InRepairMode() then return (info ~= nil and Worn(bag, slot)) and CONTEXT_ACTION_LABEL_REPAIR or false end
	if Targeting() then return info and CONTEXT_ACTION_LABEL_APPLY or false end
	if CursorHasItem() then
		local fromBag, fromSlot = HeldFrom()
		if not info or (fromBag == bag and fromSlot == slot) then return CONTEXT_ACTION_LABEL_PLACE end
		if info.isLocked then return false end
		local kind, id = GetCursorInfo()
		if kind == "item" and id == info.itemID and info.stackCount < (C_Item.GetItemMaxStackSizeByID(id) or 1) then
			return FRAME_ACTION_STACK
		end
		return WORDS.swap
	end
	if not info or info.isLocked then return false end
	return CONTEXT_ACTION_LABEL_MOVE
end

-- Nothing while an item is held, or with the repair cursor.
function Pad.More(tile)
	if CursorHasItem() or InRepairMode() or not (tile and Tile.Grid(tile)) then return nil end
	local bag, slot = Tile.At(tile)
	if bag == nil then return Tile.Item(tile) and CONTEXT_ACTION_LABEL_MORE_ACTIONS or nil end
	if Info(bag, slot) or not Carried(bag) then return CONTEXT_ACTION_LABEL_MORE_ACTIONS end
	return CONTEXT_ACTION_LABEL_MANAGE_BAG
end

-- The first empty slot of a grid that takes the item `id`, in layout order, starting after `after` and wrapping
-- round. Never the key ring's. A bag for one kind of item only takes its kind.
local function Room(grid, after, id)
	if not (grid and grid.live and grid:IsVisible()) then return nil end
	local count, tiles = grid.count or 0, grid.tiles
	local start = 0
	for i = 1, after and count or 0 do
		if tiles[i] == after then start = i end
	end
	local family = id and C_Item.GetItemFamily(id) or 0
	local kinds = {}
	for n = 1, count do
		local tile = tiles[(start + n - 1) % count + 1]
		local bag, slot = Tile.At(tile)
		if bag ~= nil and bag ~= KEYS and tile:IsVisible() and C_Container.GetContainerItemInfo(bag, slot) == nil then
			if kinds[bag] == nil then kinds[bag] = select(2, C_Container.GetContainerNumFreeSlots(bag)) or 0 end
			if kinds[bag] == 0 or bit.band(kinds[bag], family or 0) ~= 0 then return tile, bag, slot end
		end
	end
end
Pad.Room = Room

local function Held()
	local kind, id = GetCursorInfo()
	return kind == "item" and id or nil
end

-- Returns whether you're typing in the search box, and what's typed.
local function Typing()
	if not ns.Window then return false, "" end
	return ns.Window.Typing()
end

-- X: the slot's right-click, pressed securely. On ours it clears the search while you type, or puts the held item
-- away.
Pad.X = {
	text = function(at, win)
		local typing, typed = Typing()
		if typing then return typed ~= "" and NARRATION_OBJECT_CLEAR_BUTTON or nil end
		local does = Pad.Does(at)
		if does then return does end
		if CursorHasItem() and grids[win] and Room(grids[win](), nil, Held()) then return WORDS.away end
	end,
	secure = function(at)
		if not Typing() and Pad.Does(at) then return { type = "click", clickbutton = at } end
	end,
	run = function(_, win)
		if Typing() then return ns.Window.Erase() end
		if not CursorHasItem() or InCombatLockdown() or not grids[win] then return end
		local _, bag, slot = Room(grids[win](), nil, Held())
		if bag then C_Container.PickupContainerItem(bag, slot) end
	end,
	button = "RightButton",
}

local split = { n = 1 }

-- Splits a stack. The part taken is held, and the pad moves to the first empty slot after it, where A puts it down.
local function Split(win, tile, bag, slot, id)
	if InCombatLockdown() or C_Container.GetContainerItemID(bag, slot) ~= id then return end
	C_Container.SplitContainerItem(bag, slot, split.n)
	local to = grids[win] and Room(grids[win](), tile, id)
	if to then UI.PadAim(win, to) end
end

-- Destroys the item after you confirm: twice for rare or better, as the game does. Never in combat.
local function Destroy(tile, bag, slot, id, link, quality)
	local function Go()
		if InCombatLockdown() or C_Container.GetContainerItemID(bag, slot) ~= id then return end
		ClearCursor()
		C_Container.PickupContainerItem(bag, slot)
		if Held() == id then DeleteCursorItem() else ClearCursor() end
	end
	UI.Confirm(tile, DELETE_ITEM:format(link), CONTEXT_ACTION_LABEL_DESTROY_ITEM, function()
		if (quality or 0) < Enum.ItemQuality.Rare then return Go() end
		UI.Confirm(tile, WORDS.sure:format(link), CONTEXT_ACTION_LABEL_DESTROY_ITEM, Go)
	end)
end

-- Feeds it to your pet: the game's Feed Pet cast on the item, by a macro on a secure row (using an item is secure).
local function Feed(bag, slot, id)
	if UnitClassBase("player") ~= "HUNTER" or not C_Spell.IsSpellUsable(FEED_PET) then return nil end
	local name = C_Spell.GetSpellName(FEED_PET)
	if not (name and C_PetInfo.CanPetEatItem(id)) then return nil end
	return { text = CONTEXT_ACTION_LABEL_FEED_TO_PET, secure = { type = "macro",
		macrotext = "/cast " .. name .. "\n/use " .. bag .. " " .. slot } }
end

-- Returns the first item the window shows (the first that matches a search), else its first slot.
local function First(grid)
	if not (grid and grid:IsVisible()) then return nil end
	local fallback
	for i = 1, grid.count or 0 do
		local tile = grid.tiles[i]
		if tile:IsVisible() then
			fallback = fallback or tile
			if Tile.Item(tile) and not Tile.Dimmed(tile) then return tile end
		end
	end
	return fallback
end
Pad.First = First

-- Share in chat: ShyChat keeps the link for when you next open chat. Chat is never opened from here, because the
-- game's chat box focused by our code runs its gamepad state as ours.
local function Chat()
	local chat = Shy.addons.Chat
	return (chat and chat.Hold and chat.Held and chat.Drop) and chat or nil
end
local function Share(Add, link)
	local chat = Chat()
	if not chat or issecretvalue(link) or type(link) ~= "string" or link == "" then return end
	if chat:Held() == link then
		Add({ text = WORDS.unshare, detail = WORDS.shared, click = function() chat:Drop() end })
	else
		Add({ text = SHARE_IN_CHAT, click = function() chat:Hold(link) end })
	end
end

-- The menu's rows for a slot: the item's (when it has one), then the bags'.
function Pad.Menu(tile, win)
	local Window = ns.Window
	local bag, slot = Tile.At(tile)
	local live = bag ~= nil
	local info = live and Info(bag, slot) or nil
	local stored = not live and Tile.Item(tile) or nil
	local id = info and info.itemID or (stored and stored.id) or nil
	local name = info and info.itemName or (id and C_Item.GetItemNameByID(id)) or (stored and stored.name) or nil
	local items = {}
	local function Add(row) items[#items + 1] = row end
	if id then
		local c = stored and Window.Looked()
		Add({ heading = name or ("item " .. id), icon = C_Item.GetItemIconByID(id), context = c and ns.Store.Name(c) or nil })
		local locked = info and info.isLocked
		local count = info and info.stackCount or 0
		if info and not locked and count > 1 then
			split.n = math.max(1, math.floor(count / 2))
			Add({ text = CONTEXT_ACTION_LABEL_SPLIT_ITEM_STACK, detail = tostring(count), items = {
				{ text = WORDS.many, keep = true, info = true, slider = { min = 1, max = count - 1, step = 1,
					get = function() return split.n end, set = function(value) split.n = value end,
					format = function(value) return tostring(value) end } },
				{ text = WORDS.take, click = function() Split(win, tile, bag, slot, id) end },
			} })
		end
		local feed = info and not locked and Feed(bag, slot, id)
		if feed then Add(feed) end
		local fav = ns.Store.IsFavorite(id)
		Add({ text = fav and WORDS.unfavorite or WORDS.favorite, detail = fav and WORDS.favorite or nil,
			click = function() ns.Store.SetFavorite(id, not fav) end })
		if name then Add({ text = WORDS.find, click = function() Window.Seek(name) end }) end
		Share(Add, live and C_Container.GetContainerItemLink(bag, slot)
			or (stored and stored.item and select(2, C_Item.GetItemInfo(ns.Store.Link(stored.item)))) or nil)
		Add({ text = FRAME_ACTION_TOGGLE_ITEM_COMPARE, keep = true,
			on = function() return C_CVar.GetCVarBool("alwaysCompareItems") == true end,
			click = function()
				C_CVar.SetCVar("alwaysCompareItems", C_CVar.GetCVarBool("alwaysCompareItems") and "0" or "1")
			end })
		if info and not locked then
			local link, quality = info.hyperlink or name, info.quality
			if count > 1 then link = link .. " \195\151" .. count end
			Add({ divider = true })
			Add({ text = CONTEXT_ACTION_LABEL_DESTROY_ITEM, color = UI.colors.bad, danger = true,
				click = function() Destroy(tile, bag, slot, id, link, quality) end })
		end
		Add({ divider = true })
	else
		Add({ heading = (live and Carried(bag) and C_Container.GetBagName(bag)) or (banks[win] and WORDS.bank) or WORDS.bags })
	end
	if live and not banks[win] then
		local vendor = ns.Vendor
		local junk = vendor and Shown(MerchantFrame) and MerchantFrame.selectedTab == 1 and vendor.Junk() or 0
		if junk > 0 then Add({ text = SELL_ALL_JUNK_ITEMS, detail = UI.Money(junk, false, 11), click = vendor.SellJunk }) end
		Add({ text = BAG_CLEANUP_BAGS, click = function()
			PlaySound(SOUNDKIT.UI_BAG_SORTING_01)
			C_Container.SortBags()
		end })
		if Carried(bag) then
			Add({ text = CONTEXT_ACTION_LABEL_MANAGE_BAG, detail = C_Container.GetBagName(bag), items = Window.BagRows(bag) })
		end
	elseif live then
		Add({ text = WORDS.cleanBank, click = function()
			PlaySound(SOUNDKIT.UI_BAG_SORTING_01)
			C_Container.SortBank(Enum.BankType.Character)
		end })
	end
	local query = Window.Query()
	if query ~= "" then Add({ text = WORDS.unfind, detail = query, click = function() Window.Unfind() end }) end
	Add({ text = WORDS.kept, items = Window.Kept() })
	return items
end

Pad.Y = {
	text = function(at) return not Typing() and Pad.More(at) or nil end,
	run = function(at, win)
		if Typing() or not Pad.More(at) then return end
		UI.Menu(at, Pad.Menu(at, win), { side = "right", width = 200 })
	end,
}

-- LB and RB: the character before and after the one shown, wrapping round the list (the rail's order).
local function Neighbour(dir)
	if CursorHasItem() or Typing() or (ns.Window and ns.Window.Locked and ns.Window.Locked()) then return nil end
	local list = ns.Store.List()
	if #list < 2 then return nil end
	local _, guid = ns.Window.Looked()
	local at = 1
	for i, entry in ipairs(list) do
		if entry.guid == guid then at = i end
	end
	return list[(at - 1 + dir) % #list + 1]
end
local function Step(dir, win)
	local entry = Neighbour(dir)
	if not entry then return end
	ns.Window.Look(entry.guid)
	-- UI.PadFirst is called again so the pad moves to their first item now.
	if firsts[win] then UI.PadFirst(win, firsts[win]) end
end
local function Shoulder(dir)
	return {
		text = function()
			local entry = Neighbour(dir)
			return entry and ns.Store.Name(entry.char) or nil
		end,
		run = function(_, win) Step(dir, win) end,
		pair = WORDS.characters,
	}
end
Pad.LB, Pad.RB = Shoulder(-1), Shoulder(1)

Pad.A = { text = function(at) return Pad.Press(at) end }
Pad.B = { text = function() return (CursorHasItem() or Typing()) and FRAME_ACTION_BACK or nil end }

Pad.BACK = {
	text = function() return SEARCH end,
	run = function()
		if Typing() then ns.Window.Submit() else ns.Window.OpenSearch() end
	end,
}

-- Gamepad mode only. The mouse's × closes as it always did.
function Pad.Back()
	if not UI.PadOn() then return false end
	if CursorHasItem() then
		ClearCursor()
		return true
	end
	if Typing() then
		ns.Window.Leave()
		return true
	end
	return false
end

function Pad.Searched()
	if not UI.PadOn() then return end
	for win, first in pairs(firsts) do UI.PadFirst(win, first) end
end

function Pad.Init(win, opts)
	opts = opts or {}
	grids[win], banks[win] = opts.grid, opts.bank or nil
	if not UI.PadAction then return end
	for _, key in ipairs({ "A", "B", "X", "Y", "LB", "RB", "BACK" }) do UI.PadAction(win, key, Pad[key]) end
	if opts.grid then
		firsts[win] = function() return First(opts.grid()) end
		UI.PadFirst(win, firsts[win])
	end
end

-- The keys' words change as a slot locks or a bag changes, so the footer checks again next frame. The core already
-- hears an item picked up or put down.
do
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "ITEM_LOCK_CHANGED", "BAG_UPDATE_DELAYED" }) do events:RegisterEvent(event) end
	events:SetScript("OnEvent", function()
		if UI.PadOn() then UI.PadFootSoon() end
	end)
end

-- The bag column. X moves a worn bag, Y opens its settings, A puts in what's held or shows the keys.
local function Entry(at)
	local BagBar = ns.BagBar
	return BagBar and BagBar.Of(at)
end

local function ColumnMenu(at, e)
	local Window = ns.Window
	local items = { { heading = C_Container.GetBagName(e.bag) or WORDS.bags, context = WORDS.bags } }
	for _, row in ipairs(Window.BagRows(e.bag)) do items[#items + 1] = row end
	items[#items + 1] = { divider = true }
	local emptying = ns.Empty.Bag() == e.bag
	items[#items + 1] = { text = emptying and WORDS.stop or WORDS.empty,
		disabled = not emptying and ns.Empty.Holds(e.bag) == 0 or nil,
		click = function() ns.BagBar.Unload(e) end }
	items[#items + 1] = { text = BAG_CLEANUP_BAGS, click = function()
		PlaySound(SOUNDKIT.UI_BAG_SORTING_01)
		C_Container.SortBags()
	end }
	UI.Menu(at, items, { side = "right", width = 200 })
end

local function WornBag(at)
	local e = Entry(at)
	return (e and e.kind == "bag" and e.filled and not CursorHasItem()) and e or nil
end

function Pad.Column(band)
	if not UI.PadAction then return end
	UI.PadAction(band, "A", { text = function(at)
		local e = Entry(at)
		if not e then return nil end
		if CursorHasItem() then return CONTEXT_ACTION_LABEL_PLACE end
		if e.kind == "keys" then return ns.BagBar.KeysShown() and WORDS.hideKeys or WORDS.showKeys end
		return false   -- a bag's slot does nothing on a press: X moves it
	end })
	UI.PadAction(band, "X", {
		text = function(at) return WornBag(at) and CONTEXT_ACTION_LABEL_MOVE or nil end,
		run = function(at)
			local e = WornBag(at)
			if e then ns.BagBar.Pick(e) end
		end,
	})
	UI.PadAction(band, "Y", {
		text = function(at) return WornBag(at) and CONTEXT_ACTION_LABEL_MANAGE_BAG or nil end,
		run = function(at)
			local e = WornBag(at)
			if e then ColumnMenu(at, e) end
		end,
	})
end
