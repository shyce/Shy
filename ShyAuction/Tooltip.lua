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

-- Cached until your bags change, since the section asks on every hover.
local stacks = {}    -- bag * 1000 + slot -> stack count, or false
local bags = CreateFrame("Frame")
bags:RegisterEvent("BAG_UPDATE")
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

function Tooltip.Build(about, out)
	if type(about.id) ~= "number" then return end
	local lines = Tooltip.Lines(about.id, about.owner)
	if not lines then return end
	local dim, text = UI.colors.dim, UI.colors.text
	out:Section("At the auction house")
	for _, line in ipairs(lines) do
		local right = type(line[2]) == "number" and UI.Money(math.floor(line[2] + 0.5), true) or line[2]
		out:Row({ text = line[1], color = dim, right = right, rightColor = text })
	end
end

function Tooltip.Init()
	Shy.Tips.Add({ id = "what it sells for", order = 60, on = function() return T.db.tooltip == true end,
		stamp = function(about) return ns.Book.ItemStamp(about.id) end, per = function(about) return Stack(about.owner) end,
		build = Tooltip.Build })
end
