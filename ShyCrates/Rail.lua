-- The crate button on the bags' rail while you hold crates. It opens the crates window and glimmers while one can
-- be filled from your bags.

local ADDON, ns = ...
local T = ns.T

local Rail = {}
ns.Rail = Rail

local function Bags()
	local bags = Shy.addons.Bags
	return bags and bags.RegisterRailButton and bags or nil
end

-- Only this button. ShyBags refreshes the others.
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
	-- Who holds them, once someone besides you does.
	local holders = T:Holders()
	local sections = #holders > 1 and { { title = "By character", rows = ns.PeopleRows(holders) } } or nil
	Shy.UI.Tip(button, "Waylaid Crates", says, { side = "TOP", sections = sections })
end

local added = false
local function Add()
	local bags = not added and Bags()
	if not bags then return end
	added = true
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
		-- Opened from your bags, it closes and reopens with them.
		close = ns.Window.Close, open = ns.Window.Open,
	})
end

function Rail.Start()
	Add()
	Shy:On("SHY_JOINED", Add)   -- ShyBags can be turned on later
	Shy:On("SHY_CRATES", Rail.Refresh)
end
