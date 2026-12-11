-- The auction house window: our own in the game's place. The game's AuctionHouseFrame stays the panel the game opens
-- and closes (its events, its warnings and errors go on working); ours is its child, so it comes and goes with it, and
-- the game's pieces stay where they are, hidden (Shy.Shop.Veil: each asks its parent for the window, so none may be
-- moved). The header names it and holds the pages as tabs; the foot is the
-- scan bar (Foot.lua), or the page's own. A page registers itself:
--   ns.AddPage{ key, label, order, Build = function(page) end, Draw = function(page, width, height) end,
--               Count = function() return n, gold end,   -- an optional count after the tab's words (gold: wants you)
--               shown = function() return on end,        -- optional: its tab only while true (asked at each draw)
--               Steps = { function(page) end, ... },     -- optional, in Build's place: made a step at a time
--                                                         -- (a group of widgets each) while another page is up
--               Foot = { Build = function(band, L) end, Draw = function(band, width) end } }
--   Foot: a foot of its own in the scan bar's place while it is up: a band in the scan bar's make (Foot.Band), L its
--   measures (pad, market, button, buttonHeight) for what stands in it to line up with the scan bar's.
-- W.Draw() lays the page in view again (next frame: W.Stale()). The pages out of view are made in the window's spare
-- frames once it is up, a page a frame (W.Waiting(): how many are still to be made).

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local Shop = Shy.Shop

local W = {}
ns.Window = W

local L = {
	w = 860, h = 540,        -- made at
	least = { 680, 440 },    -- dragged down to at the least
	foot = 60,               -- the scan bar's band
	pad = 10,                -- from the window's edge to what is in it
}
W.L = L

local pages, byKey = {}, {}
local box, tabs, kit, wallet
local current
local listed = {}        -- the pages with a tab now, in their order
local quiet = false      -- (a tab picked for you: the page you last picked is kept)

function ns.AddPage(def)
	pages[#pages + 1] = def
	byKey[def.key] = def
	table.sort(pages, function(a, b) return a.order < b.order end)
end

-- The page's room: under the header, over the foot.
function W.Top() return UI.HEAD.window.line + UI.LINE + 6 end
function W.Box() return box end
function W.Page() return current end

local function Body()
	local w, h = L.w, L.h
	if box then w, h = UI.BodySize(box) end   -- (its body's: clear of its look's work round the edge, UI.Body)
	local width, height = math.floor(w), math.floor(h)
	if issecretvalue(width) or width <= 0 then width = L.w end
	if issecretvalue(height) or height <= 0 then height = L.h end
	return width, height - W.Top() - L.foot
end

-- (A page that fails is reported to the error bag and the rest goes on: the window stays ours. Only failing to stand
-- in the game's window's place gives that back, Take below.)
local function Safely(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then geterrorhandler()(err) end
end

-- Whether a page has a tab now (one of another addon's goes while that addon is off).
local function Shown(def)
	if not def.shown then return true end
	local ok, on = pcall(def.shown)
	if not ok then
		geterrorhandler()(on)
		return true
	end
	return on and true or false
end

-- The pages with a tab; the tabs made again when that changed. True if they were.
local spare = {}   -- (the list before, read into next: two tables by turns)
local function Listed()
	local now = spare
	wipe(now)
	for _, def in ipairs(pages) do
		if Shown(def) then now[#now + 1] = def end
	end
	local same = #now == #listed
	for i = 1, #now do
		if now[i] ~= listed[i] then same = false end
	end
	spare, listed = listed, now
	if same or not tabs then return false end
	local labels = {}
	for i, def in ipairs(now) do labels[i] = def.label end
	tabs:SetLabels(labels)
	tabs:Restand()
	return true
end

-- A page's frame on the window's body (and its own foot's band), made once.
local function Frame(def)
	if def.frame then return end
	local body = UI.Body(box)
	local frame = CreateFrame("Frame", nil, body)
	frame:SetPoint("TOPLEFT", 0, -W.Top())
	frame:SetPoint("BOTTOMRIGHT", 0, L.foot)
	frame:Hide()
	def.frame = frame
	if def.Foot then
		def.band = ns.Foot.Band(body, L.foot)
		def.band:Hide()
	end
end

-- A page's making, a step at a time: its Steps (or its Build as one), then its foot's.
local function StepsOf(def)
	local steps = def.steps
	if steps then return steps end
	steps = {}
	if def.Steps then
		for i, step in ipairs(def.Steps) do steps[i] = step end
	elseif def.Build then
		steps[1] = def.Build
	end
	if def.band then steps[#steps + 1] = function() def.Foot.Build(def.band, ns.Foot.L) end end
	def.steps, def.step = steps, 1
	return steps
end

-- A page made on: whole, or (stop: a debugprofilestop) until the turn is spent, a step at least. True once whole.
local function Made(def, stop)
	if def.built then return true end
	Frame(def)
	local steps = StepsOf(def)
	while def.step <= #steps do
		local step = steps[def.step]
		def.step = def.step + 1
		Safely(step, def.frame)
		if stop and def.step <= #steps and debugprofilestop() >= stop then break end
	end
	def.built = def.step > #steps
	return def.built
end

-- The pages out of view, made ahead in the window's spare frames once it is up: a turn a frame, a step at a time, in
-- the tabs' order. A tab first picked then only draws its page; one picked still being made is finished then. (The
-- page in view is made whole as it is drawn, before anything else.)
local TURN = 3   -- ms of a frame the pages made ahead may take
local ahead
local function Unmade()
	for _, def in ipairs(listed) do
		if not def.built then return def end
	end
end
function W.Waiting()
	local n = 0
	for _, def in ipairs(listed) do
		if not def.built then n = n + 1 end
	end
	return n
end
local function Ahead()
	if not (box and box:IsVisible()) then return false end
	local stop = debugprofilestop() + TURN
	local def = Unmade()
	while def and Made(def, stop) and debugprofilestop() < stop do
		def = Unmade()
	end
	return Unmade() ~= nil
end

local function DrawWallet()
	if not wallet then return end
	local copper = (Shy.Money and Shy.Money()) or (GetMoney and GetMoney()) or 0
	if issecretvalue(copper) or type(copper) ~= "number" then
		wallet:SetText("")
		return
	end
	wallet:SetText(UI.Money(copper, true, 12, wallet))
end
-- The tab of a page shown, picked: its page drawn (Select calls back to Show).
local function Pick(i)
	quiet = true
	tabs:Select(i)
	quiet = false
end

function W.Draw()
	if not (box and box:IsVisible()) then return end
	local moved = Listed()
	local at
	for i, def in ipairs(listed) do
		if def.key == current then at = i end
	end
	-- (The page in view went: the first stands in for it.)
	if not at and listed[1] then return Pick(1) end
	if moved and at then return Pick(at) end
	local width, height = Body()
	for i, def in ipairs(listed) do
		local n, gold = nil, false
		if def.Count then
			local ok, a, b = pcall(def.Count)
			if ok then n, gold = a, b end
		end
		tabs:SetBadge(i, gold and n or 0)
		tabs:SetCount(i, (not gold and n and n > 0) and n or nil)
	end
	for _, def in ipairs(pages) do
		Frame(def)
		def.frame:SetShown(def.key == current)
		if def.band then def.band:SetShown(def.key == current) end
		if def.key == current then
			Made(def)
			Safely(def.Draw, def.frame, width, height)
			if def.band then Safely(def.Foot.Draw, def.band, width) end
		end
	end
	local own = byKey[current] and byKey[current].band
	if ns.Foot then
		ns.Foot.Shown(not own)
		if not own then Safely(ns.Foot.Draw, width) end
	end
	if ahead and Unmade() then ahead:Wake() end
	DrawWallet()
end

W.Stale = Shop.Later(function() W.Draw() end)

-- Only the tabs' counts, again: what a page out of view said changed.
function W.Recount()
	if not (box and box:IsVisible() and tabs) then return end
	for i, def in ipairs(listed) do
		if def.Count then
			local ok, n, gold = pcall(def.Count)
			if ok then
				tabs:SetBadge(i, gold and n or 0)
				tabs:SetCount(i, (not gold and n and n > 0) and n or nil)
			end
		end
	end
end
W.Restale = Shop.Later(function() W.Recount() end)

-- A page in view: from its tab (Select calls back here) or from W.Open.
local function Show(key)
	if key ~= current then ns.Note("page", key) end
	current = key
	if not quiet then T.db.page = key end
	W.Draw()
end

-- Our window is up (the auction house open, the setting on).
function W.IsUp() return box ~= nil and box:IsShown() end

-- True if the page has a tab to open.
function W.Open(key)
	if not (byKey[key] and tabs) then return false end
	Listed()
	for i, def in ipairs(listed) do
		if def.key == key then
			tabs:Select(i)
			return true
		end
	end
	W.Draw()
	return false
end

local function Build()
	Listed()
	local labels = {}
	for i, def in ipairs(listed) do labels[i] = def.label end
	box = UI.Window({
		id = "shyauction", portrait = "Interface\\Icons\\INV_Misc_Coin_02", title = "Auction house", width = L.w, height = L.h,
		point = { "TOPLEFT", "TOPLEFT", 16, -116 },
		shown = function() return T.db.window == true end,
		head = { size = "window", title = "Auction House", icon = T.mark,
			tabs = { labels, function(i) if listed[i] then Show(listed[i].key) end end } },
		grip = { flow = function() W.Stale() end, min = { L.least[1], L.least[2] } },
		-- (Closed by its ×: the auction house closes, as the game's own window does it.)
		close = function() C_AuctionHouse.CloseAuctionHouse() end,
	})
	box:SetParent(AuctionHouseFrame)
	tabs = box.head.tabs
	wallet = Shop.Text(box.head, UI.NameFont(UI.TYPE.note), UI.colors.text)
	wallet:SetJustifyH("RIGHT")
	if box.head.close then
		wallet:SetPoint("RIGHT", box.head.close, "LEFT", -10, 0)
	else
		wallet:SetPoint("RIGHT", -34, 0)
	end
	wallet.shyHeadPiece = true
	DrawWallet()
	ahead = Shy.Driver(CreateFrame("Frame", nil, box), "auction: the pages made ahead", Ahead)
	-- Its pages and foot stand on its body: clear of its look's work round the edge (UI.Body).
	for _, def in ipairs(pages) do Frame(def) end
	if ns.Foot then ns.Foot.Build(UI.Body(box), L.foot) end
	current = byKey[T.db.page] and T.db.page or pages[1].key
end

-- The game's window emptied for ours (and given back when the setting is off).
local function Take()
	if not T.db.window then return end
	if not box then Build() end
	kit = kit or Shy.Skin.NewKit()
	Shy.HUD.Update(box)
	Shop.Veil(kit, AuctionHouseFrame, box)
	-- (Laid out the frame after: what a page draws can't undo the stand-in.)
	C_Timer.After(0, function() W.Open(current) end)
end

local function GiveBack()
	if not box then return end
	Shop.Unveil(AuctionHouseFrame)
	if kit then kit:Restore() end
	Shy.HUD.Update(box)
end

-- The setting changed: ours, or the game's own, from the next opening (and now, if it is open).
function W.Apply()
	if not AuctionHouseFrame then return end
	if T.db.window then
		if AuctionHouseFrame:IsShown() then Take() end
	else
		GiveBack()
	end
end

local hooked = false
local function Hook()
	if hooked or not AuctionHouseFrame then return end
	hooked = true
	AuctionHouseFrame:HookScript("OnShow", function()
		Shop.Try(W, Take, function(text) T:Print(text) end)
	end)
	-- An item right-clicked in your bags goes to the game's sell frame, hidden under ours: Sell takes it too.
	hooksecurefunc(AuctionHouseFrame, "SetPostItem", function(_, location)
		if W.IsUp() and ns.SellItem then Safely(ns.SellItem, location) end
	end)
	if AuctionHouseFrame:IsShown() then Shop.Try(W, Take, function(text) T:Print(text) end) end
end

-- (The game's auction house is loaded when first opened.)
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, _, name)
	if name == "Blizzard_AuctionHouseUI" then Hook() end
end)
function W.Start()
	if C_AddOns.IsAddOnLoaded("Blizzard_AuctionHouseUI") then Hook() end
	Shy:On("SHY_AUCTION", function() W.Stale() end)
	-- (A part turned off or on, or gear/talents changed: tabs and marks follow.)
	Shy:On("SHY_SLEPT", function() W.Stale() end)
	Shy:On("SHY_JOINED", function() W.Stale() end)
	Shy:On("SHY_GEAR", function() W.Stale() end)
	Shy:On("SHY_BUILD", function() W.Stale() end)
	Shy:On("SHY_MONEY", DrawWallet)
end

-- Shop.Try's module: off for the session after an error, the game's window back.
W.title = "The auction house window"
function W.IsOn() return T.db.window end
function W:Refresh() if not self:IsOn() then GiveBack() end end
