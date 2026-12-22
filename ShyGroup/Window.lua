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

Win.WIDTH, Win.HEIGHT = 820, 600  -- (the least it flows to: every page whole over its foot)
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
	if box and UI.PadOn() then Win.Aim() end
end

-- look: this comes from the player's own click or key, so the Group Finder may
-- be asked for its listings now (a search needs a hardware event).
local Build
function Win.SetOpen(open, tab, look)
	ns.char.open = open
	-- (Made as it is first opened: closed, it was never needed.)
	if not box then
		if not open then return ns.Changed() end
		Build()
	end
	if tab then tabs:Select(tab) end
	Shy.HUD.Update(box)
	Refresh()
	if open and look then ns.Search.Auto() end
	if open and box and UI.PadOn() then Win.Aim() end
	ns.Changed()   -- the status box is shown only while the window is closed
end

function Win.Box() return box end

function Win.Focus(to)
	if not (box and UI.PadOn() and to and to:IsVisible()) then return false end
	UI.PadAim(box, to)
	if UI.PadFootSoon then UI.PadFootSoon() end
	return true
end

function Win.Step(to, back)
	if not (box and UI.PadOn() and to and back and to:IsVisible() and back:IsVisible()) then return false end
	UI.PadStep(box, to, back)
	return true
end

local function First()
	local page = pages[ns.char.tab]
	local to = page and page.First and page:First()
	if to and to:IsVisible() then return to end
	return (page and UI.PadStart(page)) or UI.PadStart(box)
end

function Win.Aim()
	if box and UI.PadOn() then UI.PadAim(box, First) end
end

-- What a page stands on the foot: on its middle, `side` "LEFT" or "RIGHT" of it, `x` in from that side. The region is
-- the page's own (it shows and hides with the page).
function Win.OnFoot(region, side, x)
	region:SetPoint(side, Win.foot, side, side == "LEFT" and (x or Win.PAD) or -(x or Win.PAD), 0)
end

function Win.ShowThread(name)
	if not box then Build() end
	ns.Replies.Select(name)
	Win.SetOpen(true, Win.REPLIES)
end

-- The window is made the first time it opens; one left open last session is made at login.
function Win.Init()
	if ns.char.open then Build() end
end

function Build()
	box = UI.Window({
		id = "shygroup", portrait = "Interface\\Icons\\INV_Misc_GroupNeedMore", is = "group",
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
	if UI.PadSkip then
		UI.PadSkip(tabs, true)
		for _, t in ipairs(tabs.tabs or {}) do UI.PadSkip(t, true) end
	end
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
	local foot = UI.FootBand(CreateFrame("Frame", nil, body))
	UI.PlaceFoot(foot, box)   -- (inside the look's frame, meeting it alike on three sides: UI.BodyFlush)
	foot:SetHeight(Win.FOOT)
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
	-- Ages and countdowns keep themselves current (W.Clock), each at the moment it changes. Shut, nothing waits; open,
	-- the page says everything anew.
	box:HookScript("OnShow", Refresh)
	box:HookScript("OnHide", W.ClockClear)
	-- How near people are was measured again (you moved on): what's up says it once.
	Shy:On("SHY_ZONE_NEAR", function()
		if box:IsShown() then ns.Changed() end
	end)
	-- A level up moves the levels Browse follows (yours, and a few either side).
	local leveled = CreateFrame("Frame")
	leveled:RegisterEvent("PLAYER_LEVEL_UP")
	leveled:SetScript("OnEvent", function()
		if box:IsShown() then ns.Changed() end
	end)

	-- Gamepad: LB/RB switch tabs, A/B prompts, and D-pad edges delegate to the active page.
	local function Neighbour(dir)
		local i = tabs and tabs.selected
		if not i then return nil end
		local j = i + dir
		while tabs.tabs[j] do
			local t = tabs.tabs[j]
			if t:IsShown() and not t.locked then return j, t end
			j = j + dir
		end
	end
	local function Side(dir)
		return {
			pair = "Tabs",
			text = function()
				local _, t = Neighbour(dir)
				return t and t.text and t.text:GetText() or nil
			end,
			run = function()
				local j = Neighbour(dir)
				if not j then return end
				tabs:Select(j)
				ns.Search.Auto()
			end,
		}
	end
	UI.PadFirst(box, First)
	UI.PadAction(box, "A", { text = function() return ACTION_LABEL_SELECT end })
	UI.PadAction(box, "B", { text = function(at)
		if UI.PadStepOf and UI.PadStepOf(at) then return BACK end
		return CLOSE
	end })
	UI.PadAction(box, "LB", Side(-1))
	UI.PadAction(box, "RB", Side(1))
	if UI.PadEdge then
		UI.PadEdge(function(direction)
			if not (box and box:IsVisible() and UI.PadOn() and not InCombatLockdown()) then return false end
			if UI.MenuOwner and UI.MenuOwner() then return false end
			if UI.ConfirmOf and UI.ConfirmOf() then return false end
			local at = UI.PadAt()
			if not (at and at:IsVisible()) then return false end
			local up = at
			while up and up ~= box do up = up:GetParent() end
			if up ~= box then return false end
			local page = pages[ns.char.tab]
			if page and page.Edge then return page:Edge(direction, at) == true end
			return false
		end)
	end
end
Win.pages = pages
