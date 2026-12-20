-- ShyBags: your bags, bank, mail, auctions and gold across every character, in one window.
-- Parts are optional at run time. Check ns.<Part> before calling into a file that loads later.
--
-- For other addons, through Shy.addons.Bags:
--   .owns[piece]    true while ShyBags handles that piece (SHY_BAGS_OWNS when it changes): "window" while
--                   its window replaces the default bags, "bagbar" while the default bag bar is hidden
--   :BagButtons()   "window" (beside the items) or "screen" (the default bar); :SetBagButtons(where) changes it
--   :BagsKey()      the key that opens the bags, as the game writes it, or nil with none bound
--   :Count(itemID)  total on the account, and who has them where (each character's name and record with it)
--   :Gold()         { hand, mail, sold, chars } in copper: carried, in mailboxes, from auctions sold
--   :GoldGlance()   for a hover: { today, week, waiting, others } in copper; :OpenGold() opens the window on the gold
--   :Ledger([guid]) opens the Gold Ledger window (all characters, or filtered to `guid`)
--   :Currency(id)   how many of a currency your characters hold
--   :CurrencyBy(id) total, { { name, class, n } }, the most first
--   :Total(ids)     how many of these items your characters hold anywhere (ids: { [itemID] = true })
--                   Gold, Currency and Total are cached until ShyBags reads something again, so they're cheap
--   :RegisterKeyword({ word, help, test })   a search keyword
--   :Room()         free, total ordinary slots (no key ring, quiver, soul bag or profession bag)
--   :Cheapest(n)    up to n items that can be dropped or sold, cheapest first; each
--                   { bag, slot, id, link, name, count, value = stack price in copper, junk }
--   :Sellable()     whether any of those sells for something (nothing is copied, so it's cheap to ask often)
--   :MakeRoom(opts) opens the window with the cheapest lit and returns them. opts = { need = slots (1), why = text }.
--                   Ends once `need` slots are free or the window closes; :MakeRoom(false) ends it.
--   :Alts()         other characters you can mail (this server and side): { name, full, class, level }, highest
--                   level first. full is the name a letter is addressed to
--   :Sort(order, reversed)   order: "type", "worth", "age" or "bags". reversed: the other direction.
--                   A sorted order also opens the window
--   :Keep(test)     test(itemID, bag, slot) true: never offered by Cheapest
--   :Leftover(test) test(itemID, bag, slot) true: a quest item whose quest is done or abandoned; treated as junk.
--                   :RefreshMarks() re-evaluates after a quest changes.
--   :Needed(test)   test(itemID, bag, slot) returns "now" or "later" when a quest needs it, even if the game
--                   doesn't call it a quest item. Optional second return: how soon its quest comes (lower is sooner)
--   :Holds(test)    test(place) true while your "bank" or "mail" holds something a quest needs with you
--   :Mailed()       item -> count in this character's mailbox when last read (don't keep or change it)
--   :Banked()       the same for its bank
--   :RegisterBankJob(def)   a job the bank window offers at a banker: def = { id, order, pin,
--                   look = function() return words, says end, run = function() end } (BankWindow.lua).
--                   :RefreshBank() asks the jobs again.
--   :SaleList(), :SaleCheck(id, on, kind), :Sell(rows), :Selling()   what to sell at a vendor (Sellout.lua)
--   :IsFavorite(id), :SetFavorite(id, on), :ToggleFavorite(id)       account-wide favorite items (Store.lua)
-- Bus: SHY_BAGS_SCANNED(guid, source), SHY_BAGS_ROOM(free, total) once per burst of bag updates,
-- SHY_BAGS_SOLD(copper), SHY_BAGS_REPAIRED(copper, byGuild), SHY_BAGS_SALE("progress" done of | "done"),
-- SHY_BAGS_FAVORITES(id, on).

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyBags\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Bags",
	category = "items",
	icon = MEDIA .. "ShyBags",
	smallIcon = MEDIA .. "ShyBagsSmall",
	savedVariables = "ShyBagsDB",
	-- What a code of your setup carries. `mine` stays yours: what fits your bags, what you keep, your guild's gold.
	share = { settings = "apart backward bagRow bagbar bar costly keys latest marks oldest order pins repair repairReport sellJunk sellReport tooltip",
		mine = "columns bankColumns keptFromSale repairGuild searches",
		items = { order = { "bags", "type", "worth", "age" }, latest = { "type", "worth", "age" } } },
	defaults = {},   -- each file adds its own (T.defaults.x = ...)
	-- Applied while turned off without a reload (OnSleep).
	rest = { bagbar = false, sellJunk = false, repair = false, tooltip = false },
	-- One-time migration flags. These are account facts that a reset must not clear.
	keep = { adoptedVendor = true, adoptedBagbar = true, adoptedGear = true },
})
ns.T = T
ns.MEDIA = MEDIA

T.owns = {}

function ns.Own(piece, on)
	on = on and true or nil
	if T.owns[piece] == on then return end
	T.owns[piece] = on
	Shy:Fire("SHY_BAGS_OWNS", piece, on == true)
end

function ns.Now()
	return time()
end

local function Count(n, one)
	return n .. " " .. one .. (n == 1 and "" or "s") .. " ago"
end

function ns.Ago(t)
	local s = math.max(0, ns.Now() - t)
	if s < 90 then return "just now" end
	if s < 3600 then return Count(math.floor(s / 60 + 0.5), "minute") end
	if s < 86400 then return Count(math.floor(s / 3600 + 0.5), "hour") end
	return Count(math.floor(s / 86400 + 0.5), "day")
end

-- Isolates a part's errors from the others.
function ns.Guard(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then geterrorhandler()(err) end
	return ok
end

local PARTS = { "Scan", "Mail", "Auctions", "Ledger", "Index", "Search", "Marks", "Room", "Fresh", "Sets", "Order", "Takeover",
	"Window", "Professions", "Bank", "Vendor", "BagBar", "BankWindow", "AuctionWindow", "LedgerWindow", "Sellout", "Gear", "Tooltip", "Check" }

function T:OnLoad()
	self.db.shape = nil   -- ShyBags once had its own slot shape setting
	ns.Store.Open()
end

-- Turned off without a reload. The game's bags and bag bar come back and `rest` applies. Window.Apply lets the
-- window go. Turned on again, all is as it was.
function T:OnSleep()
	if ns.LedgerWindow and ns.LedgerWindow.Close then ns.LedgerWindow.Close() end
	ns.Takeover.Close()
	ns.Window.Apply()
	ns.BagBar.Apply()
	ns.Marks.Refresh()
end

function T:OnWake()
	ns.Window.Apply()
	ns.BagBar.Apply()
	ns.Marks.Refresh()
end

function T:OnLogin()
	ns.Store.Login()
	for _, name in ipairs(PARTS) do
		local part = ns[name]
		if part and part.Init then ns.Guard(part.Init) end
	end
end
