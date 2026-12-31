-- The auction house window, which replaces the game's. AuctionHouseFrame stays the panel the game opens and
-- closes, so its events, warnings and errors keep working. Ours is its child. The game's parts stay put, hidden
-- (Shy.Shop.Veil), since each one asks its parent for the window. A page registers itself:
--   ns.AddPage{ key, label, order, Build = function(page) end, Draw = function(page, width, height) end,
--               Count = function() return n, gold end,   -- optional count after the tab's label (gold: needs you)
--               shown = function() return on end,        -- optional: the tab shows only while true (asked each draw)
--               Steps = { function(page) end, ... },     -- optional, instead of Build: built a step at a time
--               First = function() return control end,   -- optional: where the gamepad starts on it (W.Aim)
--               Edge = function(dir, at) return true end,-- optional: handles gamepad edge pushes (LEFT/RIGHT/UP/DOWN)
--               Reset = function() end,                  -- optional: the auction house closed, let go of what would be
--                                                        -- stale next visit (searches, filters, results)
--               Keep = function() return on end,         -- optional: closed on this page, the next visit opens on it
--                                                        -- again while true (something still going); else on Buy
--               Foot = { Build = function(band, L) end, Draw = function(band, width) end } }
--   Foot: replaces the scan bar, in the same kind of band (Foot.Band). L holds the scan bar's measures.
-- W.Draw() redraws the page in view, W.Stale() next frame. Pages out of view are built in turns once the window is
-- up (W.Waiting() counts what's left). W.Open(key) builds a page whole at once.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local Shop = Shy.Shop

local W = {}
ns.Window = W

local L = {
	w = 940, h = 560,        -- starting size
	least = { 760, 460 },    -- smallest size when resized
	foot = 60,               -- the scan bar's band height
	pad = 10,                -- from the window's edge to its contents
}
W.L = L

local pages, byKey = {}, {}
local box, tabs, kit, wallet
local current
local listed = {}        -- the pages that have a tab now, in order
local quiet = false      -- true while a tab is picked for you, so the page you last picked is kept

function ns.AddPage(def)
	pages[#pages + 1] = def
	byKey[def.key] = def
	table.sort(pages, function(a, b) return a.order < b.order end)
end

-- The page's space: below the header, above the foot.
function W.Top() return UI.HEAD.window.line + UI.LINE + 6 end
function W.Box() return box end
function W.Page() return current end

local function Body()
	local w, h = L.w, L.h
	if box then w, h = UI.BodySize(box) end   -- clear of the look's edge work (UI.Body)
	local width, height = math.floor(w), math.floor(h)
	if issecretvalue(width) or width <= 0 then width = L.w end
	if issecretvalue(height) or height <= 0 then height = L.h end
	return width, height - W.Top() - L.foot
end

-- A failing page goes to the error bag and the rest carries on. Only failing to take the game's window gives it back.
local function Safely(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then geterrorhandler()(err) end
end

-- Another addon's page loses its tab while that addon is off.
local function Shown(def)
	if not def.shown then return true end
	local ok, on = pcall(def.shown)
	if not ok then
		geterrorhandler()(on)
		return true
	end
	return on and true or false
end

local function SkipTabs()
	if not (tabs and UI.PadSkip) then return end
	UI.PadSkip(tabs, true, true)
	for _, t in ipairs(tabs.tabs or {}) do UI.PadSkip(t, true) end
end

-- Rebuilds the tabs when the list of pages with a tab changed. Returns true if it did.
local spare = {}   -- the previous list, reused: two tables take turns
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
	SkipTabs()
	return true
end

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

-- Builds a page whole, or until the turn is spent if stop (a debugprofilestop) is given, at least one step.
-- Returns true once whole.
local function Made(def, stop)
	if def.built then return true end
	Frame(def)
	local steps = StepsOf(def)
	while def.step <= #steps do
		local step = steps[def.step]
		def.step = def.step + 1
		local ok, skipped = pcall(step, def.frame)
		if not ok then geterrorhandler()(skipped) end
		if stop and def.step <= #steps and skipped ~= true and debugprofilestop() >= stop then break end
	end
	def.built = def.step > #steps
	return def.built
end

-- Pages out of view are built ahead in turns (Shy.Turns, last rank, so what you're working in goes first).
-- A tab picked before its page is built shows its frame at once and is built in turns (first rank), then drawn.
local RANK = Shy.Turns.RANK
local ahead
local whole = false   -- set by W.Open: build the page whole now, for whoever reads it next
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
-- True while the next build step waits for its frame. At most one runs per frame.
local aheadTimer = false
local MakeAhead
local function QueueAhead()
	aheadTimer = false
	if box and box:IsVisible() and Unmade() then
		Shy.Turns.Seen(box, MakeAhead, W, RANK.late)
	end
end
MakeAhead = Shy.Clocked("auction: the pages made ahead", function()
	if not (box and box:IsVisible()) then return end
	local def = Unmade()
	if not def then return end
	Made(def, 0)
	if Unmade() and not aheadTimer then
		aheadTimer = true
		C_Timer.After(0, QueueAhead)
	end
end)
-- Run from the window's next frame, not from the click or the opening that found unbuilt pages.
local function Ahead()
	if box and Unmade() and not aheadTimer then Shy.Turns.Seen(box, MakeAhead, W, RANK.late) end
	return false
end

local finishing   -- the page whose fill is drawing it now. That draw leaves its fill to finish.
local MAKE = {
	function(def) return not Made(def, 0) end,
	function(def)
		if def.key ~= current then return end
		finishing = def
		local ok, err = pcall(W.Draw)
		finishing = nil
		if not ok then geterrorhandler()(err) end
	end,
}
local function Fill(def)
	local fill = def.fill
	if not fill then
		fill = UI.PageFill(def.frame)
		def.fill = fill
	end
	if fill.steps and not fill.done then return end
	fill:Run(MAKE, def)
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
-- Select calls back to Show.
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
	local cur = byKey[current]
	-- A page picked before it was built: the scan bar stands in for its foot until it is.
	local later = cur ~= nil and not cur.built and not whole and UI.PageFill ~= nil and not InCombatLockdown()
	for _, def in ipairs(pages) do
		Frame(def)
		local on = def.key == current
		def.frame:SetShown(on)
		if def.band then def.band:SetShown(on and not later) end
		if on and later then
			Fill(def)
		elseif on then
			if def.fill and def ~= finishing then def.fill:Stop() end
			Made(def)
			Safely(def.Draw, def.frame, width, height)
			if def.band then Safely(def.Foot.Draw, def.band, width) end
		elseif def.fill then
			def.fill:Stop()
		end
	end
	local own = cur and cur.band and not later
	if ns.Foot then
		ns.Foot.Shown(not own)
		if not own then Safely(ns.Foot.Draw, width) end
	end
	if ahead and Unmade() then ahead:Wake() end
	DrawWallet()
end

W.Stale = Shop.Later(function() W.Draw() end)

-- Updates only the tab counts, when a page out of view says something changed.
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

-- Shows a page, from its tab (Select calls back here) or from W.Open.
local function Show(key)
	if key ~= current then ns.Note("page", key) end
	current = key
	if not quiet then T.db.page = key end
	W.Draw()
end

function W.IsUp() return box ~= nil and box:IsShown() end

-- Calls fn with the page built whole at once, not in turns, so whoever opened it can read it next.
local function Wholly(fn, ...)
	whole = true
	local ok, err = pcall(fn, ...)
	whole = false
	if not ok then error(err, 0) end
end

-- Returns true if the page has a tab to open.
function W.Open(key)
	if not (byKey[key] and tabs) then return false end
	Listed()
	for i, def in ipairs(listed) do
		if def.key == key then
			if tabs.selected == i then
				if key ~= current then ns.Note("page", key) end
				current = key
				if not quiet then T.db.page = key end
				Wholly(W.Draw)
			else
				Wholly(tabs.Select, tabs, i)
			end
			return true
		end
	end
	Wholly(W.Draw)
	return false
end

-- Gamepad. Ours sits in the game's window, which the game hands over itself (UI.WindowIn). The core adds no key
-- hints under a window inside the game's, so this one hosts them (UI.PadHost).
--   W.Step(to, back)   UI.PadStep in the auction house: moves to `to`, and B then goes back to `back`
--   W.Focus(to)        moves the pad directly to `to` in the auction house
--   W.Aim()            moves the pad to the page's first control (def.First), once it's there
function W.Step(to, back)
	if not (UI.PadOn() and to and back and to:IsVisible() and back:IsVisible() and AuctionHouseFrame) then return false end
	UI.PadStep(AuctionHouseFrame, to, back)
	return true
end

function W.Focus(to)
	if not (UI.PadOn() and to and to:IsVisible() and AuctionHouseFrame) then return false end
	UI.PadAim(AuctionHouseFrame, to)
	if UI.PadFootSoon then UI.PadFootSoon() end
	return true
end

local function First()
	local def = byKey[current]
	local ok, to = true, nil
	if def and def.First then ok, to = pcall(def.First) end
	if not ok then
		geterrorhandler()(to)
		to = nil
	end
	if to and to:IsVisible() then return to end
	return (def and def.frame and UI.PadStart(def.frame)) or UI.PadStart(box)
end
function W.Aim()
	if box and UI.PadOn() then UI.PadAim(AuctionHouseFrame, First) end
end

-- The next tab in that direction that can be opened. Returns its index and the tab.
local function Neighbour(dir)
	local i = tabs and tabs.selected
	if not i then return nil end
	local j = i + dir
	while tabs.tabs[j] do
		local t = tabs.tabs[j]
		if t:IsShown() and not t.locked then return j, t end
		j = j + dir
	end
end
local function Side(dir)
	return {
		pair = "Tabs",
		text = function()
			local _, t = Neighbour(dir)
			return t and t.text and t.text:GetText() or nil
		end,
		run = function()
			local j = Neighbour(dir)
			if not j then return end
			-- Built whole, so the pad lands on its first control.
			Wholly(tabs.Select, tabs, j)
			W.Aim()
		end,
	}
end

local edgeHooked = false
local function OnEdge(direction)
	if not (box and box:IsVisible() and UI.PadOn() and not InCombatLockdown()) then return false end
	if UI.MenuOwner and UI.MenuOwner() then return false end
	if UI.ConfirmOf and UI.ConfirmOf() then return false end
	local at = UI.PadAt()
	if not (at and at:IsVisible()) then return false end
	local up = at
	while up and up ~= box do up = up:GetParent() end
	if up ~= box then return false end
	local def = byKey[current]
	if def and def.Edge then
		local ok, handled = pcall(def.Edge, direction, at)
		if not ok then
			geterrorhandler()(handled)
			return false
		end
		if handled then return true end
	end
	return false
end

local function PadKeys()
	-- Where the pad lands when the game returns to its window with the pad on nothing of ours, as after closing bags.
	UI.PadFirst(box, First)
	UI.PadHost(box, {})
	UI.PadAction(box, "A", { text = function() return ACTION_LABEL_SELECT end })
	UI.PadAction(box, "B", { text = function(at)
		if UI.PadStepOf and UI.PadStepOf(at) then return BACK end
		return CLOSE
	end })
	UI.PadAction(box, "LB", Side(-1))
	UI.PadAction(box, "RB", Side(1))
	UI.PadAction(box, "BACK", {
		text = function() return ns.Foot and ns.Foot.PadText and ns.Foot.PadText() or nil end,
		run = function() if ns.Foot and ns.Foot.PadRun then ns.Foot.PadRun() end end,
	})
	if not edgeHooked and UI.PadEdge then
		edgeHooked = true
		UI.PadEdge(OnEdge)
	end
end

local function Build()
	Listed()
	local labels = {}
	for i, def in ipairs(listed) do labels[i] = def.label end
	box = UI.Window({
		id = "shyauction", portrait = "Interface\\Icons\\INV_Misc_Coin_02", is = "auction", title = "Auction house", width = L.w, height = L.h,
		point = { "TOPLEFT", "TOPLEFT", 16, -116 },
		shown = function() return T.db.window == true end,
		-- The × presses the game's close button securely, so the auction house closes its usual way. That covers
		-- its events, its warnings and the gamepad's B. Closing it from our code would run the game's closing as ours.
		head = { size = "window", title = "Auction House", icon = T.mark,
			close = { press = function() return AuctionHouseFrame.CloseButton end, name = "ShyAuctionClose" },
			tabs = { labels, function(i) if listed[i] then Show(listed[i].key) end end } },
		grip = { flow = function() W.Stale() end, min = { L.least[1], L.least[2] } },
	})
	UI.WindowIn(box, AuctionHouseFrame)
	tabs = box.head.tabs
	SkipTabs()
	wallet = Shop.Text(box.head, UI.NameFont(UI.TYPE.note), UI.colors.text)
	wallet:SetJustifyH("RIGHT")
	wallet:SetPoint("RIGHT", box.head.close, "LEFT", -10, 0)
	wallet.shyHeadPiece = true
	DrawWallet()
	ahead = Shy.Driver(CreateFrame("Frame", nil, box), "auction: pages ahead asked", Ahead)
	if Shy.Work then Shy.Work.Driver("ahead", ahead, "auction pages") end
	box:HookScript("OnHide", function()
		for _, def in ipairs(pages) do
			if def.fill then def.fill:Stop() end
		end
	end)
	for _, def in ipairs(pages) do Frame(def) end
	if ns.Foot then ns.Foot.Build(UI.Body(box), L.foot) end
	current = byKey[T.db.page] and T.db.page or pages[1].key
	PadKeys()
end

-- Makes the window at least its smallest size. Its secure × makes it protected, so in combat it can't be sized or
-- moved.
local function Least()
	if InCombatLockdown() and box:IsProtected() then return end
	local bw, bh = box:GetWidth(), box:GetHeight()
	if type(bw) == "number" and not issecretvalue(bw) and type(bh) == "number" and not issecretvalue(bh)
		and (bw < L.least[1] or bh < L.least[2]) then
		box:SetSize(math.max(bw, L.least[1]), math.max(bh, L.least[2]))
	end
end

-- Empties the game's window for ours. It's given back when the setting is off.
local function Take()
	if not T.db.window then return end
	if not box then Build() end
	kit = kit or Shy.Skin.NewKit()
	Shy.HUD.Update(box)
	Least()
	Shop.Veil(kit, AuctionHouseFrame, box)
	UI.WindowPortrait(box, "npc")   -- (the auctioneer before you now, in a look whose portrait shows them)
	SkipTabs()
	-- Laid out a frame later, so nothing a page draws can undo the swap.
	C_Timer.After(0, function()
		W.Open(current)
		W.Aim()
	end)
end

local function GiveBack()
	if not box then return end
	Shop.Unveil(AuctionHouseFrame)
	if kit then kit:Restore() end
	Shy.HUD.Update(box)
	Least()
end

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
	-- An item right-clicked in your bags goes to the game's sell frame, hidden under ours. Sell picks it up too.
	hooksecurefunc(AuctionHouseFrame, "SetPostItem", function(_, location)
		if W.IsUp() and ns.SellItem then Safely(ns.SellItem, location) end
	end)
	if AuctionHouseFrame:IsShown() then Shop.Try(W, Take, function(text) T:Print(text) end) end
end

-- The auction house closed: every page lets go of what would be stale next visit (its Reset), and the next visit
-- opens on Buy, unless the page you left still has something going (its Keep).
local function Closed()
	for _, def in ipairs(pages) do
		if def.Reset then Safely(def.Reset) end
	end
	local def = byKey[current]
	local keep = false
	if def and def.Keep then
		local ok, on = pcall(def.Keep)
		if not ok then geterrorhandler()(on) end
		keep = ok and on and true or false
	end
	if not keep and byKey.buy then
		current = "buy"
		T.db.page = "buy"
	end
end
W.Closed = Closed

-- The game's auction house loads when first opened.
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:SetScript("OnEvent", function(_, event, name)
	if event == "AUCTION_HOUSE_CLOSED" then
		Closed()
	elseif name == "Blizzard_AuctionHouseUI" then
		Hook()
	end
end)
local function StaleIfUp()
	if W.IsUp() then W.Stale() end
end
function W.Start()
	if C_AddOns.IsAddOnLoaded("Blizzard_AuctionHouseUI") then Hook() end
	Shy:On("SHY_AUCTION", StaleIfUp)
	-- An addon turned off or on, or gear or talents changed. Tabs and marks follow.
	Shy:On("SHY_SLEPT", StaleIfUp)
	Shy:On("SHY_JOINED", StaleIfUp)
	Shy:On("SHY_GEAR", StaleIfUp)
	Shy:On("SHY_BUILD", StaleIfUp)
	Shy:On("SHY_MONEY", DrawWallet)
end

-- Shop.Try's module. After an error it's off for the session and the game's window comes back.
W.title = "The auction house window"
function W.IsOn() return T.db.window end
function W:Refresh() if not self:IsOn() then GiveBack() end end
