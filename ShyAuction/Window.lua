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
--               First = function() return control end,   -- optional: where the gamepad starts on it (W.Aim)
--               Foot = { Build = function(band, L) end, Draw = function(band, width) end } }
--   Foot: a foot of its own in the scan bar's place while it is up: a band in the scan bar's make (Foot.Band), L its
--   measures (pad, market, button, buttonHeight) for what stands in it to line up with the scan bar's.
-- W.Draw() lays the page in view again (next frame: W.Stale()). The pages out of view are made in turns once the
-- window is up (W.Waiting(): how many are still to be made). W.Open(key) shows a page made whole at once.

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

-- The pages out of view, made ahead once the window is up: jobs in turns (Shy.Turns, last rank, so what you work in
-- goes first), a step at a time, in the tabs' order. A tab first picked then only draws its page. One picked before
-- it is made shows its frame at once and is made in turns (first rank), then drawn. W.Open makes it whole at once.
local RANK = Shy.Turns.RANK
local ahead
local whole = false   -- (W.Open: the page made whole now, for whoever reads it next)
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
local MakeAhead
MakeAhead = Shy.Clocked("auction: the pages made ahead", function()
	if not (box and box:IsVisible()) then return end
	local def = Unmade()
	while def do
		if Made(def, 0) then def = Unmade() end
		if def and not Shy.Turns.Room() then
			Shy.Turns.Seen(box, MakeAhead, W, RANK.late)
			return
		end
	end
end)
-- (Asked from the window's next frame, not from the click or the opening that found pages unmade.)
local function Ahead()
	if box and Unmade() then Shy.Turns.Seen(box, MakeAhead, W, RANK.late) end
	return false
end

-- A page picked before it was made: made a step a call in turns, then drawn.
local finishing   -- the page whose fill draws it now: that draw leaves its fill to end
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
	local cur = byKey[current]
	-- (Picked before it was made: its frame now, the rest in turns, the scan bar in its foot's place till then.)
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

-- Calls fn with its page made whole at once, not in turns: whoever opened it may read it next.
local function Wholly(fn, ...)
	whole = true
	local ok, err = pcall(fn, ...)
	whole = false
	if not ok then error(err, 0) end
end

-- True if the page has a tab to open.
function W.Open(key)
	if not (byKey[key] and tabs) then return false end
	Listed()
	for i, def in ipairs(listed) do
		if def.key == key then
			Wholly(tabs.Select, tabs, i)
			return true
		end
	end
	Wholly(W.Draw)
	return false
end

-- Gamepad. Ours stands in the game's window, which the game hands over itself (UI.WindowIn): the pad is put on the
-- page's first thing as the window opens and as LB or RB picks the page before or after; B closes, or goes back where
-- a step ends. The footer says them under the window (UI.PadHost: the core lays none under one inside the game's).
-- A page says where the pad starts on it (def.First) and steps on with W.Step; its own keys stand on its frame.
--   W.Step(to, back)   UI.PadStep in the auction house: on to `to`, B back to `back` (and says so) once
--   W.Aim()            the pad onto the page's first thing, once it stands
local step = {}
function W.Step(to, back)
	if not UI.PadOn() then return end
	step.to, step.back = to, back
	UI.PadStep(AuctionHouseFrame, to, back)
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

-- The tab that way that can be opened: its place and the tab.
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
		text = function()
			local _, t = Neighbour(dir)
			return t and t.text and t.text:GetText() or nil
		end,
		run = function()
			local j = Neighbour(dir)
			if not j then return end
			-- (Made whole: the pad lands on its first thing.)
			Wholly(tabs.Select, tabs, j)
			W.Aim()
		end,
	}
end

local function PadKeys()
	-- (Where the pad lands as the game comes back to its window with it on nothing of ours: the bags closed.)
	UI.PadFirst(box, First)
	UI.PadHost(box, {})
	UI.PadAction(box, "A", { text = function() return ACTION_LABEL_SELECT end })
	UI.PadAction(box, "B", { text = function(at)
		if at == step.to then return BACK end
		if at == step.back then step.to, step.back = nil, nil end
		return CLOSE
	end })
	UI.PadAction(box, "LB", Side(-1))
	UI.PadAction(box, "RB", Side(1))
end

local function Build()
	Listed()
	local labels = {}
	for i, def in ipairs(listed) do labels[i] = def.label end
	box = UI.Window({
		id = "shyauction", portrait = "Interface\\Icons\\INV_Misc_Coin_02", title = "Auction house", width = L.w, height = L.h,
		point = { "TOPLEFT", "TOPLEFT", 16, -116 },
		shown = function() return T.db.window == true end,
		-- The ×: the game's own close of its window, pressed securely, so the auction house closes its own way (its
		-- events, its warnings, the gamepad's B alike). Closed from our code instead, the game's closing would run as ours.
		head = { size = "window", title = "Auction House", icon = T.mark,
			close = { press = function() return AuctionHouseFrame.CloseButton end, name = "ShyAuctionClose" },
			tabs = { labels, function(i) if listed[i] then Show(listed[i].key) end end } },
		grip = { flow = function() W.Stale() end, min = { L.least[1], L.least[2] } },
	})
	UI.WindowIn(box, AuctionHouseFrame)
	tabs = box.head.tabs
	wallet = Shop.Text(box.head, UI.NameFont(UI.TYPE.note), UI.colors.text)
	wallet:SetJustifyH("RIGHT")
	wallet:SetPoint("RIGHT", x, "LEFT", -10, 0)
	wallet.shyHeadPiece = true
	DrawWallet()
	ahead = Shy.Driver(CreateFrame("Frame", nil, box), "auction: pages ahead asked", Ahead)
	-- (Closed: a page still being made waits for the next opening.)
	box:HookScript("OnHide", function()
		for _, def in ipairs(pages) do
			if def.fill then def.fill:Stop() end
		end
	end)
	-- Its pages and foot stand on its body: clear of its look's work round the edge (UI.Body).
	for _, def in ipairs(pages) do Frame(def) end
	if ns.Foot then ns.Foot.Build(UI.Body(box), L.foot) end
	current = byKey[T.db.page] and T.db.page or pages[1].key
	PadKeys()
end

-- The game's window emptied for ours (and given back when the setting is off).
local function Take()
	if not T.db.window then return end
	if not box then Build() end
	kit = kit or Shy.Skin.NewKit()
	Shy.HUD.Update(box)
	Shop.Veil(kit, AuctionHouseFrame, box)
	-- (Laid out the frame after: what a page draws can't undo the stand-in. The pad then starts on the page.)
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
