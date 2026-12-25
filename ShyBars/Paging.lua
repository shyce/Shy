-- Which page of action slots a bar shows. A state driver and a secure snippet (TURN) switch pages, so it works in
-- combat.
--
-- The first of these that applies wins. Each is a setting, except the last:
--   1. a vehicle, possessed unit or temporary form: the game's page for it (Override.lua)
--   2. holding Shift, Ctrl or Alt: the page picked for it
--   3. the game's page keys, when not on page 1
--   4. a stance or form that has a page in the game: warrior stances, cat, bear and stealth
--   5. the bar's default page
-- The game's main bar uses the same order, without the modifiers.
--
-- Right-click self-cast is set up here too. The click snippet in Button.lua turns the right-click into a "self" click,
-- and its unit is the player.
--
--   Paging.Attach(bar)       connects a new bar's buttons to its snippet. Out of combat only.
--   Paging.Apply(bar)        applies its page settings. Out of combat only.
--   Paging.Rule(set, home)   the state driver text for a bar's settings, or nil if it never changes page.
--                            home: the bar's default page
--   Paging.Page(bar)         the page it shows now
--   Paging.FORMS             classes whose stances or forms have a page
--   Paging.Name(page)        "Page 3 · Bar 4", or "Page 2 · Spare" if no bar uses it

local ADDON, ns = ...
local T = ns.T
local floor = math.floor

local Paging = {}
ns.Paging = Paging

local K = {
	bonusMost = 5,   -- bonus bars 1 to 4 are stances and forms, 5 is possess
	mods = { "shift", "ctrl", "alt" },   -- the first one held wins
	self = "player",
}

Paging.FORMS = { WARRIOR = true, DRUID = true, ROGUE = true }

local NAMES = {}
for page = 1, NUM_ACTIONBAR_PAGES do
	local owner = "Spare"
	for _, slot in ipairs(ns.Slots.List()) do
		if slot.page == page then owner = slot.title end
	end
	NAMES[page] = ("Page %d · %s"):format(page, owner)
end

function Paging.Name(page) return NAMES[page] end

-- Works out the page and points each button at its slot there.
--   state-special   the vehicle or possess page from Override.lua, 0 for none
--   state-page      the result of the state driver: a page number, or "bonus1" to "bonus5"
--   shy-home        the bar's default page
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
-- Setting it up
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

-- What Apply last set on each bar, to skip work when nothing changed: rule, follows (vehicle abilities), mine
-- (right-click self-cast), made (applied once).
local given = {}

-- Turns right-click self-cast on or off.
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
	-- New buttons are already on the bar's default page, so the first time this only matters if the page can change.
	if not first or rule ~= nil or follows then SecureHandlerExecute(frame, TURN) end
end
