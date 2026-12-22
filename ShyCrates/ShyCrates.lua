-- ShyCrates: Waylaid Crates, filled in one click. Tooltips price the bundles that fill a crate.
-- The auction house's Crates page buys what they need, and the window (/shy crates) fills them.
--
-- API (Shy.addons.Crates):
--   :Bundles(crate)   the bundles that fill a labelled crate, best first (fields in Plan.lua), or nil
--   :Held()           the crates in your bags (Plan.Held)
--   :Count()          how many crates your characters hold, wherever ShyBags reads. Your bags alone without it.
--   :Holders()        who holds them, most first: { { name, class, n } }. You alone without ShyBags.
--   :FavorBy()        Merchant's Favor: the game's info, your characters' total, and who holds it as in Holders
--   :Favor()          the currency ID a filled crate is handed in for (Merchant's Favor)
--   :Icon()           a Waylaid Crate's icon
--   :Open()           the auction house's Crates page while it's open, else the window that fills them
-- Bus: SHY_CRATES () when what you hold or a price changes.

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Crates",
	category = "items",
	rest = { tooltip = false },   -- off without a reload. OnSleep closes the window and the bag button.
	icon = "Interface\\AddOns\\ShyCrates\\Media\\ShyCrates",
	smallIcon = "Interface\\AddOns\\ShyCrates\\Media\\ShyCratesSmall",
	savedVariables = "ShyCratesDB",
	share = { settings = "tooltip" },
	defaults = {
		tooltip = true,
	},
})
ns.T = T

-- Set once every part has started. Before that it can't answer for what you hold.
local started = false

function T:OnLogin()
	ns.Plan.Start()
	ns.Cast.Start()
	ns.Tooltip.Start()
	ns.Rail.Start()
	started = true
	-- The info bar asked when it was added, before there was an answer.
	if Shy.Panel then Shy.Panel.Changed("crates") end
end

function T:Bundles(crate)
	return ns.Plan.Of(crate)
end

function T:Held()
	return ns.Plan.Held()
end

-- Every crate, labelled or still to open. The set ShyBags counts.
local every
local function Every()
	if not every then
		every = {}
		for crate in pairs(ns.crates) do every[crate] = true end
		for crate in pairs(ns.unread) do every[crate] = true end
	end
	return every
end

function T:Count()
	local bags = Shy.addons.Bags
	if bags and bags.Total then return bags:Total(Every()) end
	local held, n = ns.Plan.Held(), 0
	for _, count in pairs(held.counts) do n = n + count end
	return n + (held.unread and held.unread.count or 0)
end

function T:Favor()
	return ns.favor
end

function T:Icon()
	return C_Item.GetItemIconByID((next(ns.unread)))
end

function T:Open()
	local auction = Shy.addons.Auction
	if auction and auction.IsOpen and auction:IsOpen() and auction:Show("crates") then return end
	ns.Window.Open()
end

function T:Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function T:OnSleep()
	ns.Window.Close()
	ns.Rail.Refresh()
end

function T:OnWake() ns.Rail.Refresh() end

T:Command("", "open your Waylaid Crates", function() T:Open() end)

-- Returns { { name, class, n } }, most first. Every character ShyBags reads; you alone without it.
function T:Holders()
	local bags, by, out = Shy.addons.Bags, {}, {}
	if bags and bags.Count then
		for crate in pairs(Every()) do
			local _, places = bags:Count(crate)
			for _, p in ipairs(places or {}) do
				local row = by[p.guid]
				if not row then
					row = { name = p.name, class = p.char and p.char.class, n = 0 }
					by[p.guid] = row
					out[#out + 1] = row
				end
				row.n = row.n + p.bags + p.keys + p.bank + p.mail + p.auction
			end
		end
	else
		local n = T:Count()
		if n > 0 then out[1] = { name = UnitName("player"), class = select(2, UnitClass("player")), n = n } end
	end
	table.sort(out, function(a, b) return a.n > b.n end)
	return out
end

-- Returns the currency info, your total and who holds it (as Holders). Every character ShyBags reads, or you alone.
-- Nil when the game doesn't know the currency.
function T:FavorBy()
	local info = ns.favor and C_CurrencyInfo.GetCurrencyInfo(ns.favor)
	if not info then return nil end
	local bags = Shy.addons.Bags
	if bags and bags.CurrencyBy then
		local total, rows = bags:CurrencyBy(ns.favor)
		return info, total, rows
	end
	local n = info.quantity or 0
	return info, n, n > 0 and { { name = UnitName("player"), class = select(2, UnitClass("player")), n = n } } or {}
end

function ns.PeopleRows(list)
	local C, rows = Shy.UI.colors, {}
	for _, row in ipairs(list) do
		local class = row.class and Shy.ClassColor(row.class)
		rows[#rows + 1] = { text = row.name or "?", color = class and { class.r, class.g, class.b } or C.text,
			right = BreakUpLargeNumbers(row.n), rightColor = C.text }
	end
	return rows
end

-- The info bar's crates and Merchant's Favor. Added as this file loads so the bar keeps its place.
-- A bar already up asks at once, before the data has loaded, so it says nothing until started.
local function Awake() return started and Shy.addons.Crates == T and not T.asleep end

if Shy.Panel then Shy.Panel.Add({ id = "crates", group = "goods", priority = 45, order = 64, bar = "left", at = "mid", side = "mid", glyph = "trade",
	label = "Waylaid Crates", desc = "The crates you hold and your Merchant's Favor. Click it to fill them.",
	hint = "Fill your crates",
	events = { "CURRENCY_DISPLAY_UPDATE" },
	click = function() if Awake() then T:Open() end end,
	say = function()
		if not Awake() then return nil end
		local C = Shy.UI.colors
		local n = T:Count() or 0
		local info = ns.favor and C_CurrencyInfo.GetCurrencyInfo(ns.favor)
		local favor = info and info.quantity or 0
		if n == 0 and favor == 0 then return nil end
		local words = tostring(n)
		if favor > 0 then
			words = words .. "  " .. Shy.Hover.GlyphText("coin", C.alert, 10) .. " " .. Shy.Theme.Wrap(C.alert, BreakUpLargeNumbers(favor))
		end
		return words, ns.Plan.Ready() > 0 and C.good or C.text
	end,
	tip = function(owner)
		if not Awake() then return end
		local C = Shy.UI.colors
		local held, ready, sections = ns.Plan.Held(), ns.Plan.Ready(), {}
		local mine = {}
		for _, at in ipairs(held.labels) do
			mine[#mine + 1] = { text = C_Item.GetItemNameByID(at.crate) or "Waylaid Crate", color = C.text, wrap = false,
				right = tostring(at.count), rightColor = C.dim }
		end
		if held.unread then
			mine[#mine + 1] = { text = "To open", color = C.dim, right = tostring(held.unread.count), rightColor = C.alert }
		end
		if #mine > 0 then sections[#sections + 1] = { title = "In your bags", rows = mine } end
		local holders = T:Holders()
		if #holders > 0 then sections[#sections + 1] = { title = "By character", rows = ns.PeopleRows(holders) } end
		local info, favor, favored = T:FavorBy()
		if info and favor > 0 then
			sections[#sections + 1] = { title = info.name or "Merchant's Favor", rows = ns.PeopleRows(favored) }
		end
		local note = ready > 0 and (ready == 1 and "1 crate is ready to fill" or (ready .. " crates are ready to fill"))
			or ("%d in all"):format(T:Count() or 0)
		Shy.UI.Tip(owner, "Waylaid Crates", nil, { side = "TOP", note = note, sections = sections,
			hints = { { "left", "Fill your crates" } } })
	end })
	-- Tell the bar only when the count or the ready state moved.
	local saidCount, saidReady
	Shy:On("SHY_CRATES", function()
		local count, ready = T:Count() or 0, ns.Plan.Ready() > 0
		if count == saidCount and ready == saidReady then return end
		saidCount, saidReady = count, ready
		Shy.Panel.Changed("crates")
	end)
end
