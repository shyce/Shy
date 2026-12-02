-- The main window: the core's UI.Window. The header drags it and holds the emblem, tabs and
-- buttons; one page per tab, over a foot every tab shares (what the page says of itself at the left, its main
-- buttons at the right). It flows: a corner dragged makes it wider or taller, and each page lays itself out again for
-- the room it has (page:Fit). Esc closes.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local W = ns.W
local Win = {}
ns.Window = Win

Win.WIDTH, Win.HEIGHT = 820, 698   -- (the least it flows to: every page whole over its foot)
Win.HEADER = UI.HEAD.main.line + UI.LINE   -- the header, down to its line's foot
Win.FOOT = 38   -- the foot band, under every page
Win.PAD = 16    -- what stands on the foot keeps this far from its sides

local TABS = { "Run", "Replies", "Browse" }
Win.RUN, Win.REPLIES, Win.BROWSE = 1, 2, 3
local box, tabs, who
local pages = {}

local function Refresh()
	if not box or not box:IsShown() then return end
	tabs:SetBadge(Win.REPLIES, ns.People.Unread())
	who:SetShown(ns.Listing.Available())
	pages[ns.char.tab]:Refresh()
end

local function SelectTab(i)
	ns.char.tab = i
	for j, page in ipairs(pages) do page:SetShown(j == i) end
	Refresh()
end

-- look: this comes from the player's own click or key, so the Group Finder may
-- be asked for its listings now (a search needs a hardware event).
function Win.SetOpen(open, tab, look)
	ns.char.open = open
	if tab then tabs:Select(tab) end
	Shy.HUD.Update(box)
	Refresh()
	if open and look then ns.Search.Auto() end
	ns.Changed()   -- the status box is shown only while the window is closed
end

-- What a page stands on the foot: on its middle, `side` "LEFT" or "RIGHT" of it, `x` in from that side. The region is
-- the page's own (it shows and hides with the page).
function Win.OnFoot(region, side, x)
	region:SetPoint(side, Win.foot, side, side == "LEFT" and (x or Win.PAD) or -(x or Win.PAD), 0)
end

function Win.ShowThread(name)
	ns.Replies.Select(name)
	Win.SetOpen(true, Win.REPLIES)
end

function Win.Init()
	box = UI.Window({
		id = "shygroup", portrait = "Interface\\Icons\\INV_Misc_GroupNeedMore",
		name = "ShyGroupWindow",
		title = "ShyGroup window",
		width = Win.WIDTH,
		height = Win.HEIGHT,
		point = { "CENTER", "CENTER", 0, 30 },
		shown = function() return ns.char.open end,
		onClose = function()
			if not ns.char.open then return end
			ns.char.open = false
			ns.Changed()
		end,
		close = function() Win.SetOpen(false) end,
		-- (It flows from the size it was made at: its pages hang from its edges and lay themselves out again.)
		grip = { flow = true },
		head = {
			brand = T.suffix, icon = T.mark, tabs = { TABS, SelectTab },
			-- The Who list stays the game's own.
			buttons = { { "Settings", 76, function() T:OpenOptions() end }, { "Who", 54, function() ns.Listing.OpenWho() end } },
		},
	})
	tabs = box.head.tabs
	-- A tab clicked by hand is a hardware event: the Group Finder can be asked.
	for _, t in ipairs(tabs.tabs) do
		t:HookScript("OnClick", function() ns.Search.Auto() end)
	end
	who = box.head.buttons[2]
	W.Tip(who, "Who list", "Opens the Group Finder's Who tab, ready to type a name, guild or level.")

	-- The pages stand on the window's body: clear of its look's work round the edge (UI.Body).
	local body = UI.Body(box)
	-- The foot: a band across the window's bottom under a rule, in the look's own colors (the game's frame in its own
	-- look). What a page puts there is its own, and goes with it (Win.OnFoot).
	local foot = CreateFrame("Frame", nil, body)
	UI.PlaceFoot(foot, box, 2)   -- (inside the look's border: a border inside the window's edge stays in sight)
	foot:SetHeight(Win.FOOT)
	foot.fill = foot:CreateTexture(nil, "BACKGROUND")
	foot.fill:SetAllPoints()
	foot.rule = foot:CreateTexture(nil, "ARTWORK")
	foot.rule:SetHeight(1)
	foot.rule:SetPoint("TOPLEFT")
	foot.rule:SetPoint("TOPRIGHT")
	local function Dye() UI.PaintFoot(foot.fill, foot.rule) end
	Dye()
	Shy:On("SHY_THEME", Dye)
	Win.foot = foot
	for i, create in ipairs({ ns.Recruit.Create, ns.Replies.Create, ns.BoardTab.Create }) do
		local page = CreateFrame("Frame", nil, body)
		page:SetPoint("TOPLEFT", 0, -Win.HEADER)
		page:SetPoint("BOTTOMRIGHT", 0, Win.FOOT)
		page:Hide()
		create(page)
		-- (Laid out again for every size it is given: the window flows.)
		if page.Fit then
			page:SetScript("OnSizeChanged", function(self, w, h) self:Fit(w, h) end)
			page:Fit(page:GetWidth(), page:GetHeight())
		end
		pages[i] = page
	end
	tabs:Select(ns.char.tab)

	ns.OnChange(Refresh)
	-- Keeps "2m" ages and countdowns current, while the window is up: closed, nothing ticks.
	local ticker
	box:HookScript("OnShow", function()
		if not ticker then ticker = C_Timer.NewTicker(1, Refresh) end
	end)
	box:HookScript("OnHide", function()
		if ticker then
			ticker:Cancel()
			ticker = nil
		end
	end)
	if box:IsShown() then ticker = C_Timer.NewTicker(1, Refresh) end
end
