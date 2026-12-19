-- The bank at a banker, shown in the ShyBags window while BankFrame is reparented out of sight.
-- BankFrame stays shown during a visit: GetActiveBankType reads IsShown to make a right-click a deposit.
-- Reparented, it runs no OnShow/OnHide, so the visit is opened and closed (C_Bank.CloseBankFrame) here.
-- Its UIPanel area is removed while hidden. Blizzard's bag layout still reads its right edge, so it is
-- anchored left of the screen and the bags give it no room.
-- Tabs are bought only through BankPanelPurchaseButtonScriptTemplate, which shows the game's own prompt.
--   Bank.OnSlots(fn)   during a visit: a bag slot was bought, a bag moved, or your gold changed

local ADDON, ns = ...

local Bank = {}
ns.Bank = Bank

local CHARACTER = Enum.BankType.Character
local SOCKETS = Enum.BagIndex.Characterbanktab   -- the container holding the bank's bag slots

local away = false     -- BankFrame is reparented
local home, area       -- its parent and panel area, to restore
local open = false     -- at a banker
local live = false     -- and our window shows the visit
local opened = false   -- we opened the window for the visit
local listeners = {}
local watchers = {}    -- Bank.OnSlots

-- Only runs between visits.
local function Apply()
	local should = ns.Takeover.IsOn()
	if should == away or open or BankFrame:IsShown() then return end
	if should then
		home = BankFrame:GetParent()
		area = UIPanelWindows.BankFrame and UIPanelWindows.BankFrame.area
		SetUIPanelAttribute(BankFrame, "area", nil)
		local attic = ns.Takeover.Attic()
		BankFrame:SetParent(attic)
		BankFrame:ClearAllPoints()
		BankFrame:SetPoint("TOPRIGHT", attic, "TOPLEFT")
	else
		FrameUtil.SetParentMaintainRenderLayering(BankFrame, home)
		SetUIPanelAttribute(BankFrame, "area", area)
	end
	away = should
end

local function Tell(justOpened)
	for _, fn in ipairs(listeners) do ns.Guard(fn, live, justOpened) end
end

function Bank.IsLive() return live end
function Bank.IsAway() return away end
function Bank.OnChange(fn) listeners[#listeners + 1] = fn end
function Bank.OnSlots(fn) watchers[#watchers + 1] = fn end

local NONE = {}
local socketList, socketPool = {}, {}

function Bank.Tabs()
	return C_Bank.FetchPurchasedBankTabIDs(CHARACTER) or NONE
end

function Bank.Fresh()
	return live and C_Bank.FetchNumPurchasedBankTabs(CHARACTER) == 0
end

-- Returns { slot, bought, icon, quality, locked } for each bag slot (reused scratch records).
function Bank.Sockets()
	local n = 0
	local bought = C_Bank.FetchNumPurchasedBankTabs(CHARACTER)
	-- Tab 1 is the bank itself; bag slots start at 2.
	for slot = 2, C_Bank.FetchMaxNumBankTabs(CHARACTER) do
		local info = slot <= bought and C_Container.GetContainerItemInfo(SOCKETS, slot) or nil
		n = n + 1
		local rec = socketPool[n]
		if not rec then
			rec = {}
			socketPool[n] = rec
		end
		rec.slot = slot
		rec.bought = slot <= bought
		rec.icon = info and info.iconFileID or nil
		rec.quality = info and info.quality or nil
		rec.locked = info and info.isLocked or nil
		socketList[n] = rec
	end
	for i = n + 1, #socketList do socketList[i] = nil end
	return socketList
end

-- One call for a bag slot. It picks its bag up, puts the bag you hold in, or swaps the two.
function Bank.Take(slot)
	C_Container.PickupContainerItem(SOCKETS, slot)
end

function Bank.Next()
	if not C_Bank.CanPurchaseBankTab(CHARACTER) then return nil end
	local data = C_Bank.FetchNextPurchasableBankTabData(CHARACTER)
	if not data then return nil end
	return data.tabCost, data.canAfford
end

-- Its click shows the game's own price prompt for the tab its attribute names. Never give it an OnClick of ours.
Bank.PURCHASE = "BankPanelPurchaseButtonScriptTemplate"

function Bank.Arm(button)
	button:SetAttribute("overrideBankType", CHARACTER)
	button:RegisterForClicks("LeftButtonUp")
	return button
end

function Bank.Close()
	if open then C_Bank.CloseBankFrame() end
end

local function Opened()
	open = true
	if not away then return end   -- the default bank window is handling it
	live = true
	local justOpened = false
	if not ns.Takeover.Visible() then
		opened, justOpened = true, true
		ns.Takeover.Open()
	end
	Tell(justOpened)
end

local function Closed()
	open = false
	if live then
		live = false
		Tell()
		if opened then
			opened = false
			ns.Takeover.Close()
		end
	end
	-- Blizzard hides BankFrame shortly after BANKFRAME_CLOSED.
	C_Timer.After(0.5, Apply)
end

local VISIT_EVENTS = { "BANK_TABS_CHANGED", "PLAYERBANKSLOTS_CHANGED", "BAG_CONTAINER_UPDATE", "PLAYER_MONEY" }

function Bank.Init()
	local events = CreateFrame("Frame")
	events:RegisterEvent("BANKFRAME_OPENED")
	events:RegisterEvent("BANKFRAME_CLOSED")
	-- Burst slot, bag, and money events during a visit coalesce into one refresh next frame.
	local TellSlots = Shy.Shop.Later(Shy.Clocked("bags: bank slots", function()
		if not live then return end
		for _, fn in ipairs(watchers) do ns.Guard(fn) end
	end))
	local function WatchVisit(on)
		for _, ev in ipairs(VISIT_EVENTS) do
			if on then events:RegisterEvent(ev) else events:UnregisterEvent(ev) end
		end
	end
	events:SetScript("OnEvent", Shy.Clocked("bags: bank events", function(_, event, kind)
		if event == "BANKFRAME_OPENED" then
			WatchVisit(true)
			Opened()
		elseif event == "BANKFRAME_CLOSED" then
			WatchVisit(false)
			Closed()
		elseif live and event == "BANK_TABS_CHANGED" then
			if kind == CHARACTER then
				for _, fn in ipairs(watchers) do ns.Guard(fn, true) end
			end
		elseif live then
			TellSlots()
		end
	end))
	ns.Takeover.OnChange(function(visible)
		if live and not visible then
			opened = false
			Bank.Close()
		end
	end)
	ns.Takeover.OnSwitch(Apply)
	Apply()
end
