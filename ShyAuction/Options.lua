-- Settings: the auction window, prices on tooltips and scanning.

local ADDON, ns = ...
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

local function Standing()
	if ns.Scan.State() then return "scanning" end
	local count = ns.Book.Count()
	if count == 0 then return "none yet" end
	local at = ns.Book.ScannedAt()
	return ("%s items, %s"):format(BreakUpLargeNumbers(count), at and Shy.UI.Ago(at) or "from searches")
end

local function CanScan() return ns.Scan.CAN end

-- Sets the Space key and its hint on the Post button.
local function Keys()
	ns.SellKeys()
	ns.Window.Stale()
end

T:Settings({
	reset = function()
		T:ResetDB()
		ns.Window.Apply()
		Keys()
	end,
	{ key = "window", label = "Auction window", words = "auction house ah buy sell default replace",
		apply = function() ns.Window.Apply() end,
		desc = "One window to buy, sell, watch your auctions and find farms. Turn it off to get the game's back." },
	{ key = "spacePosts", label = "Space posts", sub = true, words = "spacebar key sell stack skip",
		enabled = function() return T.db.window end, apply = Keys,
		desc = "On the Sell tab, Space posts your next stack. It skips stacks a vendor pays more for." },
	{ key = "floor", label = "Lowest undercut", sub = true, min = 50, max = 90, step = 5, words = "floor minimum undercut price sell market",
		enabled = function() return T.db.window end, apply = function() ns.Window.Stale() end,
		format = function(v) return ("%d%% of market"):format(v) end,
		desc = "Sell won't undercut below this. When the cheapest is lower, you post at market." },
	{ key = "undercut", label = "Undercut by", sub = true, min = 0, max = 10, step = 1, words = "undercut price sell cheapest",
		enabled = function() return T.db.window end, apply = function() ns.Window.Stale() end,
		format = function(v) return v == 0 and "a coin" or ("%d%%"):format(v) end,
		desc = "How far under the cheapest price you post. The least is one coin." },
	{ key = "duration", label = "Post for", sub = true, words = "duration length hours time sell",
		enabled = function() return T.db.window end, apply = function() ns.Window.Stale() end,
		items = { { value = 1, text = AUCTION_DURATION_ONE }, { value = 2, text = AUCTION_DURATION_TWO },
			{ value = 3, text = AUCTION_DURATION_THREE } },
		desc = "How long your auctions stay up. Picking one on the Sell tab changes it too." },
	{ key = "deals", label = "Deals at", sub = true, min = 5, max = 50, step = 5, words = "deal cheap bargain under market buy",
		enabled = function() return T.db.window end, apply = function() ns.Window.Stale() end,
		format = function(v) return ("%d%% under market"):format(v) end,
		desc = "Buy lists something as a deal once it's this far under market." },
	{ note = "The auction window hit an error. You have the default one until you reload.", alert = true,
		shown = function() return ns.Window.failed end },

	{ section = "Prices" },
	{ key = "tooltip", label = "Prices on tooltips", words = "item worth market value stack",
		desc = "An item's tooltip shows its market price and what your stack is worth." },
	{ key = "autoScan", label = "Scan when it opens", shown = CanScan, words = "auto automatic",
		desc = "Opening the auction house reads every price there, as often as the server allows." },
	{ id = "scan", label = "Market prices", button = "Scan now", shown = CanScan, says = Standing, words = "scan refresh update",
		enabled = function() return ns.Scan.IsOpen() and not ns.Scan.State() end,
		run = function()
			local ok, why = ns.Scan.Full()
			if not ok then T:Print(why) end
		end,
		desc = ("Reads every price at the auction house. It has to be open, and the server allows one scan every %d minutes.")
			:format(ns.Scan.K.EVERY / 60) },
})

-- When a scan starts or ends, or the auction house opens or closes, the scan row refreshes.
local REFRESH_ON = { scan = true, scanning = true, shown = true, closed = true, stopped = true, refused = true }
Shy:On("SHY_AUCTION", function(why)
	if REFRESH_ON[why] then Shy.Settings.Refresh() end
end)
