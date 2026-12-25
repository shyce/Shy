-- The main window: a header with the tabs, one page per tab, and a strip along the bottom that the pages share (the
-- "foot").
--
-- The pages are made in Recruit.lua, Replies.lua and BoardTab.lua. A page has:
--   page:Refresh()                    redraws it. Runs after ns.Changed() while the page is open
--   page:Fit(width, height)           optional. Lays it out for a new size
--   page:First()                      optional, for gamepads. Returns the control to start on
--   page:Edge(direction, at)          optional, for gamepads. Handles the D-pad when there's nothing further that way.
--                                     `at` is the current control. Returns true if it did something

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local W = ns.W
local Win = {}
ns.Window = Win

Win.WIDTH, Win.HEIGHT = 820, 600   -- the starting size, and the smallest
Win.HEADER = UI.HEAD.main.line + UI.LINE
Win.FOOT = 38
Win.PAD = 16   -- space at the foot's left and right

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

local Build
-- Opens or closes the window. `tab` picks a tab. Pass `look` only from a click or key: it searches the Group Finder,
-- which the game blocks otherwise. It stays closed while the addon is off, as the key binding still works then.
function Win.SetOpen(open, tab, look)
	if open and T.asleep then return end
	ns.char.open = open
	if not box then
		if not open then return ns.Changed() end
		Build()
	end
	if tab then tabs:Select(tab) end
	Shy.HUD.Update(box)
	Refresh()
	if open and look then ns.Search.Auto() end
	if open and box and UI.PadOn() then Win.Aim() end
	ns.Changed()   -- the run status only shows while the window is closed
end

function Win.Box() return box end

-- Gamepad focus. Focus moves it to a control. Step does too, and makes B go back to `back`. Both return false if they
-- couldn't.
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

-- Returns the control a gamepad starts on for the open page.
local function First()
	local page = pages[ns.char.tab]
	local to = page and page.First and page:First()
	if to and to:IsVisible() then return to end
	return (page and UI.PadStart(page)) or UI.PadStart(box)
end

function Win.Aim()
	if box and UI.PadOn() then UI.PadAim(box, First) end
end

-- Puts part of a page on the foot, `x` in from its "LEFT" or "RIGHT". Make it a child of the page, so it hides with it.
function Win.OnFoot(region, side, x)
	region:SetPoint(side, Win.foot, side, side == "LEFT" and (x or Win.PAD) or -(x or Win.PAD), 0)
end

function Win.ShowThread(name)
	if not box then Build() end
	ns.Replies.Select(name)
	Win.SetOpen(true, Win.REPLIES)
end

-- The window isn't built until it's opened. If it was open at logout, that's now.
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
		grip = { flow = true },   -- dragging a corner resizes it, instead of scaling
		head = {
			brand = T.suffix, icon = T.mark, tabs = { TABS, SelectTab },
			buttons = { { "Settings", 76, function() T:OpenOptions() end }, { "Who", 54, function() ns.Listing.OpenWho() end } },
		},
	})
	tabs = box.head.tabs
	-- Gamepads change tabs with LB and RB, so the D-pad skips them.
	if UI.PadSkip then
		UI.PadSkip(tabs, true)
		for _, t in ipairs(tabs.tabs or {}) do UI.PadSkip(t, true) end
	end
	-- Not in SelectTab, because code can call that without a click.
	for _, t in ipairs(tabs.tabs) do
		t:HookScript("OnClick", function() ns.Search.Auto() end)
	end
	who = box.head.buttons[2]
	W.Tip(who, "Who list", "Opens the Group Finder's Who tab, ready to type a name, guild or level.")

	local body = UI.Body(box)   -- the area inside the theme's border art
	local foot = UI.FootBand(CreateFrame("Frame", nil, body))
	UI.PlaceFoot(foot, box)
	foot:SetHeight(Win.FOOT)
	Win.foot = foot
	for i, create in ipairs({ ns.Recruit.Create, ns.Replies.Create, ns.BoardTab.Create }) do
		local page = CreateFrame("Frame", nil, body)
		page:SetPoint("TOPLEFT", 0, -Win.HEADER)
		page:SetPoint("BOTTOMRIGHT", 0, Win.FOOT)
		page:Hide()
		create(page)
		if page.Fit then
			page:SetScript("OnSizeChanged", function(self, w, h) self:Fit(w, h) end)
			page:Fit(page:GetWidth(), page:GetHeight())
		end
		pages[i] = page
	end
	tabs:Select(ns.char.tab)

	ns.OnChange(Refresh)
	-- W.Clock updates ages and countdowns on a timer. Stop it while the window is closed.
	box:HookScript("OnShow", Refresh)
	box:HookScript("OnHide", W.ClockClear)
	-- You've moved, so how far away people are may have changed.
	Shy:On("SHY_ZONE_NEAR", function()
		if box:IsShown() then ns.Changed() end
	end)
	-- Browse's level range follows your level.
	local leveled = CreateFrame("Frame")
	leveled:RegisterEvent("PLAYER_LEVEL_UP")
	leveled:SetScript("OnEvent", function()
		if box:IsShown() then ns.Changed() end
	end)

	-- Gamepad

	-- Returns the next tab you can open to the left (-1) or right (1): its number and button.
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
