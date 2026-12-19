-- A bar's pages: which action slots its buttons hold, chosen in restricted code so it turns in a fight too.
--
-- Each bar's frame has a state driver whose value names the page. In order, the first that holds wins:
--   what you control (a vehicle, an override, a temporary form, a possess): the page the game gives it, told by
--     the one controller in Override.lua, on a bar that follows it
--   a modifier held: the page picked for it (Shift, Ctrl, Alt)
--   the game's page switch ([bar:N]): page N, on a bar that follows it
--   a stance or form the game gives a bar ([bonusbar:N]): the game's own bonus page (GetBonusBarIndex)
--   else the bar's own page
-- This is the game's own order for its main bar (ActionBarController_UpdateAll), with the modifiers added: the game
-- pages to a bonus bar only while its page switch stands at 1, and a page switch beats a form here the same way.
-- The client gives a page to the warrior's three stances, the druid's cat and bear and the rogue's stealth
-- (SpellShapeshiftForm's bonus bar). Shadowform, moonkin, travel and the rest have none: the game doesn't page
-- them, so neither does a bar by default.
--
-- A page turn sets `action` only on the buttons whose slot changes. Each button hears it (OnAttributeChanged) and
-- is drawn by the hub; the family's list of bars hears it the next frame (Shy.Bars.Touch).
--
-- A right-click can cast a helpful spell on you, a bar at a time: the click's restricted code turns a right-click
-- on anything but a harmful spell or item into the "self" button, whose unit is you. The game's own self cast,
-- focus cast and mouseover cast keys work on every button as they do on the game's (Button.lua's checks).
--
--   Paging.Attach(bar)       made with the bar (out of a fight): its buttons known to its restricted code
--   Paging.Apply(bar)        the bar's driver and click as its settings say (out of a fight; Bar.lua's Lay)
--   Paging.Rule(set, home)   the driver a bar's settings give, nil for none
--   Paging.Page(bar)         the page its first button stands on now
--   Paging.FORMS             classes whose forms the game pages: the "Pages by form" row shows for them
--   Paging.Name(page)        a page named by the bar that shows it ("Page 3 · Bar 4"), or as spare

local ADDON, ns = ...
local T = ns.T
local floor = math.floor

local Paging = {}
ns.Paging = Paging

-- bonusMost: the bonus bars a driver listens for (forms and stances use 1 to 4, a possess 5).
-- mods: the modifiers a bar may page on, in the order they win.
local K = {
	bonusMost = 5,
	mods = { "shift", "ctrl", "alt" },
	self = "player",
}

Paging.FORMS = { WARRIOR = true, DRUID = true, ROGUE = true }

-- Each page's name, by the bar whose own page it is. One no bar shows is spare.
local NAMES = {}
for page = 1, NUM_ACTIONBAR_PAGES do
	local owner = "Spare"
	for _, slot in ipairs(ns.Slots.List()) do
		if slot.page == page then owner = slot.title end
	end
	NAMES[page] = ("Page %d · %s"):format(page, owner)
end

function Paging.Name(page) return NAMES[page] end

-- The page as the driver and the controller say it, then every button's slot on it. Run as the driver turns
-- (state-page), as the controller tells (state-special), and by Apply once the settings change.
local TURN = [[
	local page = self:GetAttribute("state-special")
	if not (page and page > 0 and self:GetAttribute("shy-override")) then
		local state = self:GetAttribute("state-page")
		page = tonumber(state)
		if not page and state and strmatch(state, "^bonus") and HasBonusActionBar() then page = GetBonusBarIndex() end
		page = page or self:GetAttribute("shy-home")
	end
	local stride = self:GetAttribute("shy-stride")
	local base = (page - 1) * stride
	for i = 1, stride do
		local button = self:GetFrameRef("button" .. i)
		if button and button:GetAttribute("action") ~= base + i then button:SetAttribute("action", base + i) end
	end
]]

---------------------------------------------------------------------------
-- The driver
---------------------------------------------------------------------------

local parts = {}
function Paging.Rule(set, home)
	wipe(parts)
	for _, mod in ipairs(K.mods) do
		local page = set[mod]
		if type(page) == "number" and page > 0 then parts[#parts + 1] = ("[mod:%s] %d"):format(mod, page) end
	end
	if set.switch then
		for page = 2, NUM_ACTIONBAR_PAGES do parts[#parts + 1] = ("[bar:%d] %d"):format(page, page) end
	end
	if set.forms then
		for n = 1, K.bonusMost do parts[#parts + 1] = ("[bonusbar:%d] bonus%d"):format(n, n) end
	end
	if #parts == 0 then return nil end
	parts[#parts + 1] = tostring(home)
	return table.concat(parts, "; ")
end

function Paging.Page(bar)
	local action = bar.cells[1] and bar.cells[1].button:GetAttribute("action")
	if type(action) ~= "number" then return nil end
	return floor((action - 1) / NUM_ACTIONBAR_BUTTONS) + 1
end

function Paging.Attach(bar)
	local frame = bar.frame
	local slot = ns.Slots.Get(bar.id)
	frame:SetAttribute("shy-home", slot.page)
	frame:SetAttribute("shy-stride", NUM_ACTIONBAR_BUTTONS)
	frame:SetAttribute("state-special", 0)
	for i, cell in ipairs(bar.cells) do frame:SetFrameRef("button" .. i, cell.button) end
	frame:SetAttribute("_onstate-page", TURN)
	frame:SetAttribute("_onstate-special", TURN)
	if ns.Override then ns.Override.Add(bar) end
end

-- What a bar was last given: its rule, whether it follows what you control, whether a right-click casts on you.
local given = {}

local function Clicks(bar, on)
	local flag = on and true or nil
	local unit = on and K.self or nil
	for _, cell in ipairs(bar.cells) do
		local button = cell.button
		if button:GetAttribute("shy-self") ~= flag then button:SetAttribute("shy-self", flag) end
		if button:GetAttribute("*unit-self") ~= unit then button:SetAttribute("*unit-self", unit) end
	end
end

function Paging.Apply(bar)
	local set = T.db.bars[bar.id]
	local up = ns.Up() and set.on == true
	local frame = bar.frame
	local rule = up and Paging.Rule(set, frame:GetAttribute("shy-home")) or nil
	local follows = set.override == true
	local mine = set.selfcast == true
	local was = given[bar]
	if not was then
		was = {}
		given[bar] = was
	end
	if was.rule == rule and was.follows == follows and was.mine == mine and was.made then return end
	local first = not was.made
	was.made = true
	local ruleChanged = was.rule ~= rule
	if ruleChanged then
		was.rule = rule
		if rule then
			RegisterStateDriver(frame, "page", rule)
		else
			UnregisterStateDriver(frame, "page")
			frame:SetAttribute("state-page", nil)
		end
	end
	local mineChanged = was.mine ~= mine
	was.follows, was.mine = follows, mine
	if frame:GetAttribute("shy-override") ~= (follows or nil) then frame:SetAttribute("shy-override", follows or nil) end
	if mineChanged or (not first) then
		if mine or not first then Clicks(bar, mine) end
	end
	-- On first apply, buttons already hold their home page slots; only run TURN if paging or override is active.
	if not first or rule ~= nil or follows then SecureHandlerExecute(frame, TURN) end
end
