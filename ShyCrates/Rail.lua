-- The crate on the bags' rail, above the bag slots' switch, while you hold crates: it opens the crates window, and
-- glimmers while one can be filled from your bags (what you bought, taken from the mail). Every answer it gives is the
-- plan's, kept until your bags or a price change.

local ADDON, ns = ...
local T = ns.T

local Rail = {}
ns.Rail = Rail

local function Bags()
	local bags = Shy.addons.Bags
	return bags and bags.RegisterRailButton and bags or nil
end

-- (Only this button: the bags' own rail is theirs to check.)
function Rail.Refresh()
	local bags = Bags()
	if bags then bags:RefreshRail("crates") end
end

local function Tip(button)
	local held, ready = ns.Plan.Held(), ns.Plan.Ready()
	local says
	if ready > 0 then
		says = ready == 1 and "1 crate is ready to fill." or ("%d crates are ready to fill."):format(ready)
	elseif held.unread then
		says = held.unread.count == 1 and "1 crate to open." or ("%d crates to open."):format(held.unread.count)
	else
		says = "Nothing to fill yet."
	end
	-- (Who holds them, once more than you do.)
	local holders = T:Holders()
	local sections = #holders > 1 and { { title = "By character", rows = ns.PeopleRows(holders) } } or nil
	Shy.UI.Tip(button, "Waylaid Crates", says, { side = "TOP", sections = sections,
		hints = { { "left", ns.Window.Up() and "Close" or "Open" } } })
end

function Rail.Start()
	local bags = Bags()
	if not bags then return end
	bags:RegisterRailButton({
		id = "crates", order = 10, icon = T.mark,
		shown = function()
			if T.asleep then return false end
			local held = ns.Plan.Held()
			return held.labels[1] ~= nil or held.unread ~= nil
		end,
		lit = function() return ns.Window.Up() end,
		glimmer = function() return ns.Plan.Ready() > 0 end,
		tip = Tip,
		click = function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			ns.Window.Toggle()
		end,
		-- Opened from your bags, it closes with them and comes back when they open.
		close = ns.Window.Close, open = ns.Window.Open,
	})
	Shy:On("SHY_CRATES", Rail.Refresh)
end
