-- ShyCrates: Waylaid Crates, filled in one click. A crate's tooltip lists the bundles that fill it and what each costs.
-- At the auction house a page of its window says what every crate you hold still needs and buys it; what you buy comes
-- by mail. Then the crate on the bags' rail glimmers, and its window (/shy crates) fills them, a click a crate.
--
-- API (Shy.addons.Crates):
--   :Bundles(crate)   the bundles that fill a labelled crate, the one to use first (Plan.lua has their fields), or nil
--   :Held()           the crates in your bags (Plan.Held)
--   :Count()          how many crates your characters hold, wherever ShyBags reads (your bags alone without it)
--   :Holders()        who holds them: { { name, class, n } }, the most first (you alone without ShyBags)
--   :FavorBy()        Merchant's Favor: the game's info on it, your characters' total, and who holds it as Holders
--   :Favor()          the currency a filled crate is handed in for (Merchant's Favor), as the game numbers it
--   :Icon()           a Waylaid Crate's picture
--   :Open()           the auction house's Crates page while you stand at one, else the window that fills them
-- Bus: SHY_CRATES () when what you hold or a price changes.

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Crates",
	category = "items",
	rest = { tooltip = false },   -- off with no reload (OnSleep: its window and its button in your bags)
	icon = "Interface\\AddOns\\ShyCrates\\Media\\ShyCrates",
	smallIcon = "Interface\\AddOns\\ShyCrates\\Media\\ShyCratesSmall",
	savedVariables = "ShyCratesDB",
	share = { settings = "tooltip" },   -- what a code of your setup carries
	defaults = {
		tooltip = true,   -- a crate's bundles on its card
	},
})
ns.T = T

-- Its files are all in and its parts started: only then can it answer for what you hold.
local started = false

function T:OnLogin()
	ns.Plan.Start()
	ns.Cast.Start()
	ns.Tooltip.Start()
	ns.Rail.Start()
	started = true
	-- (The info bar asked the moment it was told of, before there was an answer.)
	if Shy.Panel then Shy.Panel.Changed("crates") end
end

function T:Bundles(crate)
	return ns.Plan.Of(crate)
end

function T:Held()
	return ns.Plan.Held()
end

-- Every crate, labelled or not to be read yet: the set ShyBags counts.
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

-- Turned off with no reload: its window shut and its button gone from your bags. Back as it was when turned on.
function T:OnSleep()
	ns.Window.Close()
	ns.Rail.Refresh()
end

function T:OnWake() ns.Rail.Refresh() end

T:Command("", "open your Waylaid Crates", function() T:Open() end)

-- Who holds crates, the most first: { { name, class, n } }. Every character ShyBags reads, wherever it keeps them;
-- without ShyBags, you alone.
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

-- Your Merchant's Favor, then who holds it, the most first ({ { name, class, n } }): every character ShyBags reads, or
-- you alone. Nil when the game doesn't know the currency.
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

-- A hover's rows for people: each name in its class's color, how many at the right.
function ns.PeopleRows(list)
	local C, rows = Shy.UI.colors, {}
	for _, row in ipairs(list) do
		local class = row.class and C_ClassColor.GetClassColor(row.class)
		rows[#rows + 1] = { text = row.name or "?", color = class and { class.r, class.g, class.b } or C.text,
			right = BreakUpLargeNumbers(row.n), rightColor = C.text }
	end
	return rows
end

-- On ShyPanel's info bars: the crates you hold and your Merchant's Favor, each in the family's own glyph (a crate,
-- a coin). Its hover lists what you hold, then crates and favor by character.
-- (Told as this file loads, so the bar keeps its place for it. A bar already up asks at once, with the data and the
-- plan still to load: it says nothing until it has started.)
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
	-- (The bar says how many you hold and whether one is ready: told again only when either moved.)
	local saidCount, saidReady
	Shy:On("SHY_CRATES", function()
		local count, ready = T:Count() or 0, ns.Plan.Ready() > 0
		if count == saidCount and ready == saidReady then return end
		saidCount, saidReady = count, ready
		Shy.Panel.Changed("crates")
	end)
end
