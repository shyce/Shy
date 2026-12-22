-- The bank, in its own window that docks beside the bags window (Shy.HUD's `dock`). It shows the bank of the
-- character the bags window shows: live at a banker (the game's own item buttons), remembered elsewhere.
-- The bank's bag slots are made like the bag column's (BagBar.NewSlot). The next slot to buy is the game's own
-- purchase button (BankPanelPurchaseButtonScriptTemplate, Bank.Arm). A bank never opened offers its free first tab.
-- At a banker, jobs other addons register (T:RegisterBankJob) sit under the footer.
--   BankWindow.Toggle()        open or close the remembered bank (away from a banker)
--   BankWindow.IsShown()       BankWindow.Owns(button)   BankWindow.BuyButtons()   BankWindow.Refresh()
--   BankWindow.Grid()          the grid it shows
--   BankWindow.Paint(only)     paint the live slots again (only: those keys, bag * 1000 + slot)

local ADDON, ns = ...
local T = ns.T
local UI, Skin = Shy.UI, Shy.Skin
local C, SC = UI.colors, Skin.colors
local Store, Tile, Grid, Takeover, Bank, Window, BagBar = ns.Store, ns.Tile, ns.Grid, ns.Takeover, ns.Bank, ns.Window, ns.BagBar

local BankWindow = {}
ns.BankWindow = BankWindow

T.defaults.bankColumns = 0   -- slots across, set by dragging the bank window's corner; 0 lets the bank size itself

local STEP = Tile.SIZE + Tile.GAP
local TOP, EDGE = 35, 8          -- the slots' top, and the margin around them (the bags window's values)
local FOOT, SEAM = 17, 13        -- the footer's height; the gap between the slots and the bag slots
local SIZE, GAP = BagBar.SIZE, BagBar.GAP
local FRESH_W = 5 * STEP - Tile.GAP
local SOCKETS = Enum.BagIndex.Characterbanktab   -- the container holding the bank's bag slots
local EMPTY_SAY = { empty = "Right-click: empty it into the rest of your bank.", stop = "Right-click: stop emptying it." }
local FIRST = Enum.BagIndex.CharacterBankTab_1   -- the bank's first tab; bag slot n holds tab n
local GOLD = C.alert                             -- the vault's gold, for the slot that buys the next one
local JOB = { tall = 17, gap = 3, pad = 5, pin = 14, seat = 12, between = 2 }   -- a job's line; its pin and its box

local box, win
local P = {}
local jobs = {}        -- from T:RegisterBankJob, in order
local wanted = false   -- opened from the bags window (away from a banker), kept while they're closed
local building = false
local NONE = {}
local WARM_SLOTS, WARM_MS = 8, 2   -- live bank buttons created per turn on first open, so frames stay smooth
local warmDue, syncSlots = false, false
local WarmBank
WarmBank = Shy.Clocked("bags: bank slots ahead", function()
	warmDue = false
	if not (win and P.live and Bank.IsLive()) or InCombatLockdown() then return end
	local done, made = P.live:Ahead(Bank.Tabs(), WARM_SLOTS, debugprofilestop() + WARM_MS)
	if done and (made or 0) == 0 then
		BankWindow.Refresh()
	else
		warmDue = true
		C_Timer.After(0, WarmBank)
	end
end)

local function Coins(copper)
	return UI.Money(copper, false, 11)
end

-- The bank's lists of remembered slots, tab by tab (reused scratch key table).
local listKeys = {}
local function Lists(c)
	local bank = c.bank
	if not bank then return NONE end
	local n = 0
	for key in pairs(bank) do
		if type(key) == "number" then
			n = n + 1
			listKeys[n] = key
		end
	end
	for i = n + 1, #listKeys do listKeys[i] = nil end
	if n == 0 then return NONE end
	table.sort(listKeys)
	local lists = {}
	for index = 1, n do lists[index] = bank[listKeys[index]] end
	return lists
end

-- What the window shows now: "live" (your bank at a banker), "fresh" (yours, never opened), or "stored"
-- (remembered). Also returns whose. Returns nil while it's hidden.
local function Mode()
	if not (Takeover.IsOn() and (Takeover.Visible())) then return nil end
	local c, guid, isMe = Window.Looked()
	if not c then return nil end
	if isMe and Bank.IsLive() then return Bank.Fresh() and "fresh" or "live", c, guid, isMe end
	if not (wanted or Bank.IsLive()) or #Lists(c) == 0 then return nil end
	return "stored", c, guid, isMe
end

function BankWindow.IsShown()
	return box ~= nil and box:IsShown()
end

function BankWindow.Owns(button)
	return P.live ~= nil and type(button) == "table" and Tile.Grid(button) == P.live
end

function BankWindow.Grid()
	return P.shown and P.shown.grid or nil
end

function BankWindow.BuyButtons()
	if not win then return {} end
	return { P.buy.button, P.open }
end

function BankWindow.Paint(only)
	if not (P.live and P.live:IsVisible()) then return end
	if not only then
		P.live:Paint()
		return
	end
	for key in pairs(only) do
		local tile = P.live.where and P.live.where[key]
		if tile then Tile.Paint(tile) end
	end
end

-- The column count the player chose, or nil while the bank sizes itself.
local function Prefer()
	local columns = T.db.bankColumns
	return (columns and columns > 0) and columns or nil
end

-- A plain bag slot: one that's bought (with or without a bag in it), or one locked behind the next to buy.
local function Socket(index)
	local e = P.sockets[index]
	if e then return e end
	e = BagBar.NewSlot(win)
	e.mark = e.button:CreateTexture(nil, "OVERLAY")
	e.mark:SetSize(12, 12)
	e.mark:SetPoint("CENTER")
	UI.Mipped(e.mark, Skin.GLYPH.lock)
	UI.Tint(e.mark, SC.idle)
	e.mark:SetAlpha(0.6)
	local button = e.button
	-- Picks up, puts in or swaps the bag. Out of combat only.
	button:RegisterForDrag("LeftButton")
	local function Take()
		if e.bought and not BagBar.Fight() then Bank.Take(e.index) end
	end
	-- Empties its bag into the rest of the bank (Empty.lua). Called again while it runs, it stops.
	local function Unload()
		if ns.Empty.Bag() == e.bag then
			ns.Empty.Stop()
			return
		end
		local into = {}
		for _, bag in ipairs(Bank.Tabs()) do
			if bag ~= e.bag then into[#into + 1] = bag end
		end
		ns.Empty.Start(e.bag, into)
	end
	button:SetScript("OnClick", function(_, click)
		if click == "RightButton" and not CursorHasItem() and e.icon:IsShown() and Bank.IsLive() then
			Unload()
		else
			Take()
		end
	end)
	button:SetScript("OnDragStart", Take)
	button:SetScript("OnReceiveDrag", Take)
	button:SetScript("OnEnter", function(self)
		if e.icon:IsShown() then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if GameTooltip:SetBagItem(SOCKETS, e.index) then
				if ns.Empty.Bag() == e.bag then
					GameTooltip:AddLine(EMPTY_SAY.stop, C.dim[1], C.dim[2], C.dim[3], true)
				elseif Bank.IsLive() and not CursorHasItem() and ns.Empty.Holds(e.bag) > 0 then
					GameTooltip:AddLine(EMPTY_SAY.empty, C.dim[1], C.dim[2], C.dim[3], true)
				end
				GameTooltip:Show()
			else
				GameTooltip:Hide()
			end
			if P.live:IsShown() then P.live:Focus(e.bag, e.color or C.hot) end
		elseif e.bought then
			UI.Tip(self, "Bag slot", "Drag a bag here to keep it in your bank.", { side = "RIGHT" })
		else
			UI.Tip(self, "Bag slot", "Buy the slot before this one first.", { side = "RIGHT" })
		end
	end)
	button:SetScript("OnLeave", function(self)
		GameTooltip:Hide()
		UI.TipHide(self)
		if P.live:IsShown() then P.live:Focus(nil) end
	end)
	P.sockets[index] = e
	return e
end

local function PaintSocket(e, socket)
	-- index is its position among the bag slots, which is the bank tab it holds.
	e.index, e.bought, e.bag = socket.slot, socket.bought, FIRST + socket.slot - 1
	local filled = socket.icon ~= nil
	e.icon:SetTexture(socket.icon)
	e.icon:SetShown(filled)
	e.icon:SetDesaturated(socket.locked == true)
	e.slot:Empty(not filled)
	e.color = filled and BagBar.KindColor(e.bag) or nil
	e.slot:Steel(e.color)
	e.slot:Quality((filled and not e.color) and socket.quality or nil)
	e.light:SetShown(ns.Empty.Bag() == e.bag)   -- lit while it's being emptied
	-- Locked until the one before it is bought.
	e.mark:SetShown(not socket.bought)
	e.button:SetAlpha(socket.bought and 1 or 0.7)
end

-- The game's purchase button. It opens its own prompt with the price.
local function PaintBuy(bx, by)
	local cost, can = Bank.Next()
	local b = P.buy
	b.button:SetShown(bx ~= nil and cost ~= nil)
	if not (bx and cost) then return end
	b.button:ClearAllPoints()
	b.button:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", bx, -by)
	b.button:SetEnabled(can == true)
	UI.Tint(b.mark, can and GOLD or C.dim)
	b.mark:SetAlpha(can and 1 or 0.6)
	b.slot:Steel(can and GOLD or nil)
end

local function BuyTip(self)
	local cost, can = Bank.Next()
	if not cost then return end
	local rows = { { glyph = "coin", text = "Costs", right = Coins(cost), color = C.dim } }
	if not can then rows[2] = { glyph = "coin", text = "You have", right = Coins(GetMoney()), color = C.dim } end
	UI.Tip(self, "Buy a bag slot", can and "Room for one more bag in your bank." or "You can't afford it yet.", {
		side = "RIGHT", sections = { { rows = rows } }, hints = can and { { "left", "Buy" } } or nil,
	})
end

-- Lays out the column at x: the bag slots bought, the one to buy, then the locked ones. Returns its height (0: none).
local function Sockets(x)
	local list = Bank.Sockets()
	local buyX, buyY
	local y = TOP
	for index, socket in ipairs(list) do
		local e = Socket(index)
		local next = not socket.bought and not buyX
		if next then buyX, buyY = x, y end
		e.button:SetShown(not next)
		if not next then
			PaintSocket(e, socket)
			e.button:ClearAllPoints()
			e.button:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", x, -y)
		end
		y = y + SIZE + GAP
	end
	for index = #list + 1, #P.sockets do P.sockets[index].button:Hide() end
	PaintBuy(buyX, buyY)
	P.rule:SetShown(#list > 0)
	if #list == 0 then return 0 end
	P.rule:ClearAllPoints()
	P.rule:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", x - 7, -TOP)
	P.rule:SetHeight(#list * (SIZE + GAP) - GAP)
	return #list * (SIZE + GAP) - GAP
end

local function HideSockets()
	for _, e in ipairs(P.sockets) do e.button:Hide() end
	P.buy.button:Hide()
	P.rule:Hide()
end

local function Size(W, H)
	-- Its content goes on its body (UI.Body), and the window grows by the body's margin.
	UI.BodyFit(win, W, H)
	Shy.HUD.Resize(box, win:GetWidth(), win:GetHeight())
end

local function Foot(width, tall, free, right)
	P.foot:ClearAllPoints()
	P.foot:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", EDGE, -(TOP + tall))
	P.foot:SetSize(width, FOOT)
	P.free:SetText(Window.Room(free))
	local tone = free == 0 and C.bad or C.text
	if P.freeTone ~= tone then
		P.freeTone = tone
		UI.Ink(P.free, tone)
	end
	P.right:SetText(right or "")
end

local function JobButton(index)
	local b = P.jobs[index]
	if b then return b end
	b = CreateFrame("Button", nil, P.work)
	b:SetHeight(JOB.tall)
	b.fill = b:CreateTexture(nil, "BACKGROUND")
	b.fill:SetAllPoints()
	UI.Paint(b.fill, C.row, 0.95)
	b.fill:Hide()
	-- A pin sits in from a corner, so it gets a box its own size to sit in.
	b.seat = b:CreateTexture(nil, "ARTWORK")
	b.seat:SetSize(JOB.seat, JOB.seat)
	b.seat:SetPoint("LEFT", b, "LEFT", JOB.pad, 0)
	b.pin = Shy.Slot.Pin(b, b.seat, "TOPLEFT", JOB.pin)
	b.text = Window.Rounded(b, 11)
	b:SetScript("OnEnter", function(self)
		self.fill:Show()
		if self.says then Shy.Hover.Show(self, self.says, { at = UI.Beside(win, self, { up = true }), keep = false }) end
	end)
	b:SetScript("OnLeave", function(self)
		self.fill:Hide()
		UI.TipHide(self)
	end)
	b:SetScript("OnClick", function(self)
		UI.TipHide(self, true)
		if self.job then ns.Guard(self.job.run) end
	end)
	P.jobs[index] = b
	return b
end

-- Lays the jobs that have something to do across `width` under `top`, on as many lines as they need.
-- Returns the height they take under the footer (0: none).
local function Work(live, width, top)
	local shown, x, line = 0, 0, 0
	for _, job in ipairs(live and jobs or NONE) do
		local ok, words, says = pcall(job.look)
		if not ok then
			geterrorhandler()(words)
		elseif words then
			shown = shown + 1
			local b = JobButton(shown)
			b.job, b.says = job, says
			b.pin:Set(job.pin)
			b.text:ClearAllPoints()
			b.text:SetPoint("LEFT", b, "LEFT", JOB.pad + (job.pin and JOB.seat + 4 or 0), 0)
			b.text:SetText(words)
			local wide = JOB.pad + (job.pin and JOB.seat + 4 or 0) + b.text:GetStringWidth() + JOB.pad
			if x > 0 and x + wide > width then x, line = 0, line + 1 end
			b:SetWidth(wide)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", P.work, "TOPLEFT", x, -line * JOB.tall)
			b:Show()
			x = x + wide + JOB.between
		end
	end
	for index = shown + 1, #P.jobs do P.jobs[index]:Hide() end
	P.work:SetShown(shown > 0)
	if shown == 0 then return 0 end
	P.work:ClearAllPoints()
	P.work:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", EDGE, -top)
	P.work:SetSize(width, (line + 1) * JOB.tall)
	return JOB.gap + (line + 1) * JOB.tall
end

local function Title(c, isMe)
	local text = "Bank"
	if not isMe then
		local name = Store.Name(c)
		text = name .. (name:sub(-1) == "s" and "'" or "'s") .. " bank"
	end
	P.head.title:SetText(text)
end

local function Lay()
	local mode, c, guid, isMe = Mode()
	P.shown = nil
	if not mode then return end
	Title(c, isMe)
	P.fresh:SetShown(mode == "fresh")
	P.sort:SetShown(mode == "live")
	if mode == "fresh" then
		P.live:Hide()
		P.mem:Hide()
		P.vault:SetShown(false)
		HideSockets()
		local cost = Bank.Next()
		P.open:SetShown(cost ~= nil)
		P.freshText:SetText((cost or 0) > 0 and ("You haven't opened your bank yet.\n\nThe first tab costs " .. Coins(cost) .. ".")
			or "You haven't opened your bank yet.\n\nThe first tab is free.")
		local tall = 4 * STEP
		P.fresh:ClearAllPoints()
		P.fresh:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", EDGE, -TOP)
		P.fresh:SetSize(FRESH_W, tall - Tile.GAP)
		P.foot:Hide()
		Work(false)
		Size(EDGE + FRESH_W + EDGE, TOP + tall + 24)
		P.shown = { mode = mode, guid = guid }
		return
	end

	local live = mode == "live"
	local tabs = live and Bank.Tabs() or nil
	if live and not P.live:IsVisible() and not syncSlots and not InCombatLockdown() then
		if warmDue or not P.live:IsWarm(tabs) then
			if not warmDue then
				warmDue = true
				C_Timer.After(0, WarmBank)
			end
			live = false
		end
	end
	local grid = live and P.live or P.mem
	local prevTest = grid.test
	grid.prefer = Prefer()
	grid.apart = T.db.apart == true   -- special bags' slots separate or mixed in, as in your bags
	grid.test = ns.Views.test
	if live then
		local wasShown = P.live:IsVisible()
		grid:SetBags(tabs)
		P.live:SetShown(true)
		P.mem:SetShown(false)
		if wasShown and prevTest ~= ns.Views.test then grid:Filter(ns.Views.test) end
	else
		P.live:SetShown(false)
		P.mem:SetShown(true)
		grid:SetLists(Lists(c), guid, "bank")
		if prevTest ~= ns.Views.test then grid:Filter(ns.Views.test) end
	end
	local columns, rows = grid:Shape()
	if columns == 0 then columns, rows = 4, 4 end
	local gridH = rows * STEP + grid.gap   -- plus the height of the names over the separate runs
	local gridW = columns * STEP - Tile.GAP
	local colW, colH = 0, 0
	if live then
		colH = Sockets(EDGE + gridW + SEAM)
		if colH > 0 then colW = SEAM + SIZE end
	else
		HideSockets()
	end
	local tall = math.max(gridH, colH + Tile.GAP)
	P.vault:SetShown(true)
	P.vault.plate:ClearAllPoints()
	P.vault.plate:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", EDGE - Window.VAULT_PAD, -(TOP - Window.VAULT_PAD))
	P.vault.plate:SetSize(gridW + 2 * Window.VAULT_PAD, gridH - Tile.GAP + 2 * Window.VAULT_PAD)
	P.foot:Show()
	local free = grid:Room()
	local seen = (not live and c.bank and c.bank.at) and ("seen " .. ns.Ago(c.bank.at)) or nil
	Foot(gridW + colW, tall, free, seen)
	local work = Work(live, gridW + colW, TOP + tall + FOOT + JOB.gap)
	Size(EDGE + gridW + colW + EDGE, TOP + tall + 24 + work)
	P.shown = { mode = mode, guid = guid, grid = grid, columns = columns, rows = rows }
end

-- The look changed the margin around the body (UI.Body). Lay out again so the window grows by it.
Shy:On("SHY_BODY", function(f)
	if f == win then BankWindow.Refresh() end
end)

-- The bank's slots are gold, unless the look gives them its bag finish (its `bankSlot`).
local function Gilded() return UI.LookSays("bankSlot") ~= "bag" end
Shy:On("SHY_THEME", function()
	if not P.live then return end
	P.live:Gild(Gilded())
	P.mem:Gild(Gilded())
end)

function BankWindow.Refresh()
	if not win or building then return end
	building = true
	Shy.HUD.Update(box)
	local ok, err = true, nil
	if box:IsShown() then ok, err = pcall(Lay) end
	building = false
	if not ok then geterrorhandler()(err) end
end

-- Opens or closes the remembered bank. At a banker the bank stays up for the whole visit.
function BankWindow.Toggle()
	if Bank.IsLive() then return end
	wanted = not BankWindow.IsShown()
	BankWindow.Refresh()
	Window.Refresh()
end

-- The ×. At a banker it ends the visit, as walking away does. Elsewhere it puts the remembered bank away.
local function Close()
	-- On a gamepad, B first puts back a held item, or leaves the search box while typing.
	if ns.Pad and ns.Pad.Back() then return end
	if Bank.IsLive() then
		Bank.Close()
		return
	end
	wanted = false
	BankWindow.Refresh()
	Window.Refresh()
end

-- Dragging a corner resizes the slots a column at a time.
local shaping
local function Reshape(wider, taller, phase, point)
	if phase == "start" then
		shaping = nil
		local s = P.shown
		if InCombatLockdown() or not (s and s.grid) then return end
		local _, slots = s.grid:Room()
		if slots == 0 then return end
		shaping = { columns = s.columns, rows = s.rows, slots = slots, hold = Shy.HUD.Hold(box, point) }
		return
	end
	local m = shaping
	if not m then return end
	local columns = m.columns
	-- A corner goes the way it moved most. A side has only one way.
	if wider and (not taller or math.abs(wider) >= math.abs(taller)) then
		columns = m.columns + math.floor(wider / STEP + 0.5)
	elseif taller then
		columns = math.ceil(m.slots / math.max(1, m.rows + math.floor(taller / STEP + 0.5)))
	end
	local least, most = Grid.Columns(m.slots)
	columns = math.max(least, math.min(most, columns))
	if columns ~= Prefer() then
		T.db.bankColumns = columns
		BankWindow.Refresh()
	end
	m.hold(phase == "stop")
	if phase == "stop" then shaping = nil end
end

local function Build()
	box = Shy.HUD.Create({
		id = "shybags.bank",
		title = "ShyBags bank",
		width = EDGE + FRESH_W + EDGE,
		height = TOP + 4 * STEP + 24,
		-- Where it sits once dragged away from the bags with no saved position: the screen's middle.
		point = { "TOP", "CENTER", 0, 200 },
		shown = function() return Mode() ~= nil end,
		window = true,
		hang = true,
		dock = { to = "shybags", side = "LEFT", label = "Beside the bags" },
	})
	win = CreateFrame("Frame", "ShyBagsBank", box)
	win:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
	win:SetSize(box:GetWidth(), box:GetHeight())
	win:SetToplevel(true)
	win:EnableMouse(true)
	P.head = UI.Head(win, { size = "window", title = "Bank", close = Close, panel = { glazed = true } })
	if ns.Pad then ns.Pad.Init(win, { grid = BankWindow.Grid, bank = true }) end
	Shy.HUD.DragHandle(box, win)
	if Shy.HUD.Grip then
		Shy.HUD.Grip(box, {
			over = win, core = 8, shape = Reshape, tip = "Drag to make your bank wider or taller.",
			menu = function(root)
				root:CreateCheckbox("Fit bank automatically", function() return not Prefer() end, function()
					local s = P.shown
					T.db.bankColumns = Prefer() and 0 or (s and s.columns or 0)
					BankWindow.Refresh()
				end)
			end,
		})
	end

	P.vault = Window.Vault(win)
	P.live = Grid.New(win, true)
	P.mem = Grid.New(win, false)
	for _, grid in ipairs({ P.live, P.mem }) do
		grid:SetPoint("TOPLEFT", UI.Body(win), "TOPLEFT", EDGE, -TOP)
		grid:Gild(Gilded())
		grid.onChange = function()
			if not building then BankWindow.Refresh() end
		end
	end

	P.sockets = {}
	P.rule = win:CreateTexture(nil, "ARTWORK")
	P.rule:SetWidth(1)
	UI.Paint(P.rule, C.border, UI.RULE.line)
	P.rule:Hide()
	P.buy = BagBar.NewSlot(win, nil, Bank.PURCHASE)
	Bank.Arm(P.buy.button)
	P.buy.slot:Empty(true)
	P.buy.mark = P.buy.button:CreateTexture(nil, "OVERLAY")
	P.buy.mark:SetSize(12, 12)
	P.buy.mark:SetPoint("CENTER")
	UI.Mipped(P.buy.mark, Skin.GLYPH.plus)
	P.buy.button:SetMotionScriptsWhileDisabled(true)
	P.buy.button:SetScript("OnEnter", BuyTip)
	P.buy.button:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	P.buy.button:Hide()

	P.fresh = CreateFrame("Frame", nil, win)
	P.fresh:Hide()
	P.freshText = UI.Text(P.fresh, "", UI.TYPE.note, false, C.dim)
	P.freshText:SetPoint("BOTTOM", P.fresh, "CENTER", 0, 6)
	P.freshText:SetWidth(FRESH_W - 16)
	P.freshText:SetJustifyH("CENTER")
	P.freshText:SetSpacing(2)
	P.open = CreateFrame("Button", nil, P.fresh, Bank.PURCHASE)
	Bank.Arm(P.open)
	P.open:SetSize(150, 24)
	P.open:SetPoint("TOP", P.fresh, "CENTER", 0, -8)
	UI.ButtonFace(P.open, "Open your bank")
	if P.open.SetPrimary then P.open:SetPrimary(true) end

	P.foot = Window.Plate(win)
	P.free = Window.Rounded(P.foot, 11)
	P.free:SetPoint("LEFT", P.foot, "LEFT", 6, 0)
	P.right = Window.Rounded(P.foot, 10.5, C.dim)
	P.right:SetPoint("RIGHT", P.foot, "RIGHT", -6, 0)
	P.sort = CreateFrame("Button", nil, P.foot)
	P.sort:SetSize(28, 15)
	P.sort:SetPoint("RIGHT", -1, 0)
	for i, width in ipairs({ 14, 10, 6 }) do
		local bar = P.sort:CreateTexture(nil, "ARTWORK")
		bar:SetSize(width, 2)
		bar:SetPoint("TOPLEFT", P.sort, "CENTER", -7, 8 - i * 4)
		UI.Paint(bar, SC.glyph)
	end
	P.sort:SetScript("OnClick", function(self)
		UI.TipHide(self, true)
		PlaySound(SOUNDKIT.UI_BAG_SORTING_01)
		C_Container.SortBank(Enum.BankType.Character)
	end)
	P.sort:SetScript("OnEnter", function(self)
		UI.Tip(self, "Clean up bank", nil, { side = "TOP", hints = { { "left", "Clean up" } } })
	end)
	P.sort:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	P.sort:Hide()

	P.work = Window.Plate(win)
	P.work:Hide()
	P.jobs = {}
end

-- For other addons: a job the bank window offers at a banker.
--   def = { id, order, pin = a Shy.Slot pin's kind (or none), look = function() return words, says end,
--           run = function() end }
--   look returns the job's words now ("Take out 3"), or nil while it has nothing to do. says is its hover's
--   content (Shy.Hover's), or nil. It's called whenever the bank or the bags change during a visit, on
--   T:RefreshMarks, and on T:RefreshBank. run is called on a click.
function T:RegisterBankJob(def)
	assert(type(def) == "table" and def.id and def.look and def.run, "a bank job needs an id, a look and a run")
	for index, other in ipairs(jobs) do
		if other.id == def.id then
			table.remove(jobs, index)
			break
		end
	end
	jobs[#jobs + 1] = def
	table.sort(jobs, function(a, b)
		if (a.order or 99) ~= (b.order or 99) then return (a.order or 99) < (b.order or 99) end
		return tostring(a.id) < tostring(b.id)
	end)
	BankWindow.Refresh()
end

function T:RefreshBank()
	if Bank.IsLive() then BankWindow.Refresh() end
end

local function Made()
	-- Made at a banker, it may be asked to lay out while still being built. It lays out once, at the end.
	building = true
	local ok, err = pcall(Build)
	building = false
	if not ok then
		win = nil
		T:Print("the bank window failed to load. See your error log.")
		geterrorhandler()(err)
		return
	end
	-- The remembered bank goes with your bags and comes back with them. Only its × puts it away.
	-- When bags open, Window.Refresh already refreshes the bank window; only refresh directly on close.
	Takeover.OnChange(function(visible)
		if not visible then BankWindow.Refresh() end
	end)
	Bank.OnChange(function(isLive, justOpened)
		if not (isLive and justOpened) then BankWindow.Refresh() end
	end)
	Bank.OnSlots(function(tabsChanged)
		if tabsChanged then
			syncSlots = true
			BankWindow.Refresh()
			syncSlots = false
		else
			BankWindow.Refresh()
		end
	end)
	ns.Empty.OnChange(BankWindow.Refresh)
	-- The marks changed, so the jobs' work may have too.
	ns.Marks.OnRefresh(function()
		if Bank.IsLive() then BankWindow.Refresh() end
	end)
	BankWindow.Refresh()
end

-- Made in the turns after login (Window.Ahead). It only shows at a banker, with the bags open.
function BankWindow.Init()
	-- Made after the bags window, and not at all if that failed to build.
	Window.Ahead(function()
		if Window.Looked and Shy.HUD.Find("shybags") then Made() end
	end)
end
