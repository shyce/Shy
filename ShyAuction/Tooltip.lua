-- Prices in an item's tooltip, as a section of it (Shy.Tips): the market price, its age, and a bag stack's worth.
--   Tooltip.Lines(item, owner)   { { words, copper | text } } or nil: the text of the lines
--   Tooltip.Build(about, out)     adds the section to an item's tooltip (Shy.Tips)

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI

local Tooltip = {}
ns.Tooltip = Tooltip

-- item -> { price = the book's answer the lines came from (false if none), lines (or false) }. Rebuilt when it changes.
local said, saying = {}, 0
local MOST = 500     -- items cached before the whole cache is cleared
if Shy.Memory then
	Shy.Memory.Cache("auction: tooltip lines", function()
		wipe(said)
		saying = 0
	end, function() return saying end)
end

-- Cached until your bags or bank change, since the section asks on every hover. (The bank's own slots say so with
-- an event of their own.)
local stacks = {}    -- bag * 1000 + slot -> stack count, or false
local bags = CreateFrame("Frame")
bags:RegisterEvent("BAG_UPDATE")
bags:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
bags:SetScript("OnEvent", function() wipe(stacks) end)

-- The game's bag buttons and ShyBags' both answer GetBagID and GetID.
local function Stack(owner)
	if type(owner) ~= "table" then return nil end
	local GetBagID, GetID = owner.GetBagID, owner.GetID
	if type(GetBagID) ~= "function" or type(GetID) ~= "function" then return nil end
	local ok, bag = pcall(GetBagID, owner)
	if not ok or type(bag) ~= "number" then return nil end
	local fine, slot = pcall(GetID, owner)
	if not fine or type(slot) ~= "number" then return nil end
	local key = bag * 1000 + slot
	local count = stacks[key]
	if count == nil then
		local info = C_Container.GetContainerItemInfo(bag, slot)
		count = info and info.stackCount
		if issecretvalue(count) then return nil end
		count = type(count) == "number" and count > 1 and count or false
		stacks[key] = count
	end
	return count or nil
end

function Tooltip.Lines(item, owner)
	local price = ns.Book.Price(item) or false
	local kept = said[item]
	if not kept then
		saying = saying + 1
		if saying > MOST then
			wipe(said)
			saying = 1
		end
		kept = {}
		said[item] = kept
	end
	if kept.price ~= price or kept.lines == nil then
		local lines = false
		if price and price.market then
			lines = { { "Market", price.market } }
			if price.at then lines[2] = { "Seen", UI.Ago(price.at) } end
		end
		kept.price, kept.lines = price, lines
	end
	local lines = kept.lines
	if not lines then return nil end
	local stack = Stack(owner)
	if not stack then return lines end
	local out = { unpack(lines) }
	out[#out + 1] = { ("Stack of %d"):format(stack), lines[1][2] * stack }
	return out
end

-- Bounded caches for formatted coin strings and stack labels used in Tooltip.Build.
local moneyText, moneyCount = {}, 0
local stackLabels = {}
local MAX_MONEY = 250
local function ClearMoney()
	wipe(moneyText)
	moneyCount = 0
end
local function MoneyText(copper)
	local c = math.floor(copper + 0.5)
	local s = moneyText[c]
	if s then return s end
	if moneyCount >= MAX_MONEY then ClearMoney() end
	s = UI.Money(c, true)
	moneyText[c] = s
	moneyCount = moneyCount + 1
	return s
end
local function StackLabel(n)
	local s = stackLabels[n]
	if not s then
		s = ("Stack of %d"):format(n)
		if n <= 200 then stackLabels[n] = s end
	end
	return s
end
if Shy.Memory then
	Shy.Memory.Cache("auction: tooltip money", ClearMoney, function() return moneyCount end)
end
Shy:On("SHY_THEME", ClearMoney)
Shy:On("SHY_FONT", ClearMoney)

local tipEval = {}
-- Shy.Tips caches the built section per item stamp and stack count, so Build reads the price book directly
-- without filling Tooltip.Lines's separate cache.
function Tooltip.Build(about, out)
	if type(about.id) ~= "number" then return end
	local price = ns.Book.Price(about.id)
	local tracked = ns.Watchlist and ns.Watchlist.Get(about.id) or nil
	if not (price and price.market) and not tracked then return end
	local dim, text = UI.colors.dim, UI.colors.text
	out:Section("At the auction house")
	if price and price.market then
		out:Row({ text = "Market", color = dim, right = MoneyText(price.market), rightColor = text })
		if price.at then
			out:Row({ text = "Seen", color = dim, right = UI.Ago(price.at), rightColor = text })
		end
		local stack = Stack(about.owner)
		if stack then
			out:Row({ text = StackLabel(stack), color = dim,
				right = MoneyText(price.market * stack), rightColor = text })
		end
	end
	if tracked then
		local ev = ns.Watchlist.Evaluate(about.id, tracked, tipEval)
		local isSell = tracked.mode == "sell"
		local left = isSell and "Tracked to sell" or "Tracked to buy"
		local right
		if tracked.target and tracked.target > 0 then
			right = "target " .. MoneyText(tracked.target)
		else
			right = "no target"
		end
		if ev.hit then
			right = right .. (isSell and "  \194\183  ready" or "  \194\183  deal")
		end
		local rightColor = ev.hit and (ev.tone == "alert" and UI.colors.alert or UI.colors.good) or text
		out:Row({ text = left, color = dim, right = right, rightColor = rightColor })
	end
end

function Tooltip.Init()
	Shy.Tips.Add({ id = "what it sells for", order = 60, on = function() return T.db.tooltip == true end,
		stamp = function(about)
			local bs = ns.Book.ItemStamp(about.id)
			local ws = ns.Watchlist and ns.Watchlist.Stamp(about.id) or 0
			return ws == 0 and bs or -(bs * 4096 + ws)
		end,
		per = function(about) return Stack(about.owner) end,
		build = Tooltip.Build })
end
