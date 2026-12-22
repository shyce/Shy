-- A crate's tooltip section (Shy.Tips): the bundles that fill it, best first, each with its icon and cost.
-- Bundles you hold enough of are lit. Last, where to fill it. Rebuilt when the plan's stamp moves.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI

local Tooltip = {}
ns.Tooltip = Tooltip

local HERE, AWAY = "What it needs is on the Crates tab", "Fill it with /shy crates"

local function Where()
	local auction = Shy.addons.Auction
	return auction and auction.IsOpen and auction:IsOpen() and HERE or AWAY
end

local function Name(item)
	local name = C_Item.GetItemNameByID(item)
	if not name then C_Item.RequestLoadItemDataByID(item) end
	return name
end

function Tooltip.Build(about, out)
	local id = about.id
	if type(id) ~= "number" then return end
	local kind = ns.Plan.Is(id)
	if not kind then return end
	local C = UI.colors
	if kind == "label" then
		-- Wait until every bundle's name has loaded.
		local bundles = ns.Plan.Of(id)
		for _, b in ipairs(bundles) do
			if not Name(b.item) then return end
		end
		out:Section("Any of these fills it")
		for _, b in ipairs(bundles) do
			local name = Name(b.item)
			out:Row({
				icon = C_Item.GetItemIconByID(b.item),
				text = (b.have > 0 and not b.ready) and ("%d of %d %s"):format(b.have, b.need, name) or ("%d %s"):format(b.need, name),
				color = b.ready and C.good or C.text,
				right = b.cost and UI.Money(math.floor(b.cost + 0.5), true) or "No price",
				rightColor = b.cost and C.text or C.dim,
			})
		end
	end
	out:Text(kind == "unread" and "Open it with /shy crates" or Where(), C.dim)
end

function Tooltip.Start()
	Shy.Tips.Add({ id = "crate bundles", order = 40, on = function() return T.db.tooltip == true end,
		stamp = function() return ns.Plan.Stamp() end, build = Tooltip.Build })
end
