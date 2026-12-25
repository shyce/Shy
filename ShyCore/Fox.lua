-- The fox that lives on your UI: a hidden extra, off until the player finds it. The fox itself is ShyPet, which loads only
-- while it's on. This file has the way to find it, its settings and what is saved.
--
-- To find it, click the fox in the /shy window's title bar five times, quickly. From then on it has settings, and /shy
-- fox turns it on and off.
--
--   Shy.Fox.Saved()        ShyCoreDB.fox: { found, on, stay, size, coat, color, x, y }, for the whole account. See ShyPet.lua
--                          for x and y
--   Shy.Fox.SIZE           the default size, its height in units
--   Shy.Fox.Set(on[, x, y])   turns it on or off. It drops in from x, y (UIParent units)
--   Shy.Fox.Door(box)      makes the clicks on a window's title bar count (Hub.lua calls it)
--   Shy.Fox.COATS          its colors: { value, text, low, high }. low, high: r, g, b at the feet and at the ears
--   Shy.Fox.Coat()         low, high of the color it has now, or nil when it follows the theme's accent

local Shy = Shy
local UI = Shy.UI
local core = Shy.core
local max, min = math.max, math.min

local Fox = { SIZE = 44 }
Shy.Fox = Fox

local ADDON = "ShyPet"
-- CLICKS: how many, within WITHIN seconds. LATER: seconds after login until it comes. PALE: an accent with less saturation
-- than this (0 grey, 1 pure) is white or grey, and the fox is red instead of following it.
local F = { CLICKS = 5, WITHIN = 2.5, LATER = 4, PALE = 0.25 }

Fox.COATS = {
	{ value = "match", text = "Match my theme" },
	{ value = "red", text = "Red", low = { 0.84, 0.33, 0.09 }, high = { 0.98, 0.58, 0.25 } },
	{ value = "sand", text = "Sand", low = { 0.80, 0.60, 0.36 }, high = { 0.97, 0.84, 0.62 } },
	{ value = "brown", text = "Brown", low = { 0.34, 0.20, 0.12 }, high = { 0.60, 0.40, 0.26 } },
	{ value = "white", text = "White", low = { 0.80, 0.84, 0.90 }, high = { 1, 1, 1 } },
	{ value = "silver", text = "Silver", low = { 0.44, 0.48, 0.55 }, high = { 0.70, 0.74, 0.80 } },
	{ value = "night", text = "Midnight", low = { 0.13, 0.15, 0.26 }, high = { 0.30, 0.35, 0.56 } },
	{ value = "blue", text = "Blue", low = { 0.20, 0.47, 0.94 }, high = { 0.38, 0.69, 1.00 } },
	{ value = "mint", text = "Mint", low = { 0.24, 0.66, 0.52 }, high = { 0.58, 0.92, 0.76 } },
	{ value = "violet", text = "Violet", low = { 0.46, 0.30, 0.80 }, high = { 0.74, 0.62, 1.00 } },
	{ value = "pink", text = "Pink", low = { 0.90, 0.42, 0.60 }, high = { 1.00, 0.72, 0.82 } },
	{ value = "own", text = "My color" },
}
local coats = {}
for _, coat in ipairs(Fox.COATS) do coats[coat.value] = coat end

function Fox.Saved()
	local db = core.db
	db.fox = db.fox or {}
	return db.fox
end

local function Found() return Fox.Saved().found == true end
local function On() return Fox.Saved().on == true end

local mine = { low = {}, high = {} }   -- made from the player's color. Reused

function Fox.Coat()
	local saved = Fox.Saved()
	local coat = coats[saved.coat] or coats.match
	if coat.value == "own" then
		local color = saved.color or coats.red.low
		for i = 1, 3 do
			mine.low[i], mine.high[i] = color[i] * 0.96, color[i] + (1 - color[i]) * 0.22
		end
		return mine.low, mine.high
	elseif coat.value == "match" then
		local r, g, b = Shy.Theme.Accent()
		local most = max(r, g, b)
		if most > 0 and (most - min(r, g, b)) / most >= F.PALE then return nil end
		coat = coats.red
	end
	return coat.low, coat.high
end

-- The addon's object. nil if it isn't installed or doesn't load.
local function Pet()
	if not C_AddOns.IsAddOnLoaded(ADDON) then
		if not C_AddOns.DoesAddOnExist(ADDON) then return nil end
		C_AddOns.EnableAddOn(ADDON, UnitGUID("player"))
		C_AddOns.LoadAddOn(ADDON)
	end
	return Shy.addons.Pet
end

function Fox.Set(on, x, y)
	Fox.Saved().on = on and true or false
	if on then
		local pet = Pet()
		if pet then pet:Appear(x, y) end
	elseif Shy.addons.Pet then
		Shy.addons.Pet:Vanish()
	end
	Shy.Settings.Refresh()
end

local function Find(x, y)
	local saved = Fox.Saved()
	local first = not saved.found
	saved.found = true
	Fox.Set(true, x, y)
	if first then core:Print("A fox moved in. Click to pet it, drag to carry it, right-click for more.") end
end

function Fox.Door(box)
	local head = box.head
	if not head or not head.icon or not C_AddOns.DoesAddOnExist(ADDON) then return end
	local door = CreateFrame("Button", nil, box)
	local clicks, since = 0, 0
	-- Over the icon. Some looks have a portrait in its place.
	local function Place()
		local portrait = box.shyLook and box.shyLook.nativePortrait
		local at = portrait and portrait:IsShown() and portrait or head.icon
		door:SetAllPoints(at)
		door:SetFrameLevel(head:GetFrameLevel() + 10)
		-- The title bar below still gets the click, so the window can be dragged from here. Not allowed in combat, where
		-- the button is left out.
		if not door.passes and not InCombatLockdown() then
			door:SetPropagateMouseClicks(true)
			door.passes = true
		end
		door:EnableMouse(door.passes == true)
	end
	door:SetScript("OnClick", function()
		if Shy.Bare() or On() then return end
		local now = GetTime()
		if now - since > F.WITHIN then clicks, since = 0, now end
		clicks = clicks + 1
		if clicks < F.CLICKS then return end
		clicks = 0
		local left, bottom, right, top = UI.ScreenRect(door)
		if left then Find((left + right) / 2, (bottom + top) / 2) else Find() end
	end)
	box:HookScript("OnShow", Place)
	Shy:On("SHY_THEME", function()
		if box:IsShown() then C_Timer.After(0, Place) end
	end)
	Place()
	box.foxDoor = door
end

local function Recolor()
	if Shy.addons.Pet then Shy.addons.Pet:Recolor() end
end

core:Settings({
	{ section = "Fox", shown = Found },
	{ id = "fox", label = "The fox", default = true, words = "pet animal secret cute companion dismiss", shown = Found,
		get = On, set = function(v) Fox.Set(v) end,
		desc = "It lives on top of your bars and windows. Click to pet it, right-click for more." },
	{ id = "foxCoat", label = "Fox color", sub = true, items = Fox.COATS, default = "match", words = "pet fur tint accent white red",
		shown = Found, enabled = On,
		get = function() return Fox.Saved().coat or "match" end,
		set = function(v)
			Fox.Saved().coat = v ~= "match" and v or nil
			Recolor()
		end,
		desc = "Matching your theme, it's a red fox when your accent is white or gray." },
	{ id = "foxColor", label = "My fox color", sub = true, color = true, default = coats.red.low, words = "pet fur tint",
		shown = function() return Found() and Fox.Saved().coat == "own" end, enabled = On,
		get = function()
			local c = Fox.Saved().color or coats.red.low
			return c[1], c[2], c[3]
		end,
		set = function(r, g, b)
			Fox.Saved().color = { r, g, b }
			Recolor()
		end },
	{ id = "foxStay", label = "Stay in one place", sub = true, default = false, words = "pet wander walk still sit",
		shown = Found, enabled = On,
		get = function() return Fox.Saved().stay == true end,
		set = function(v)
			Fox.Saved().stay = v or nil
			if On() and Shy.addons.Pet then Shy.addons.Pet:Stay() end
		end,
		desc = "It stays wherever you put it. Taking out a toy lets it run again." },
	{ id = "foxSize", label = "Fox size", sub = true, min = 28, max = 72, step = 4, default = Fox.SIZE, settle = true, words = "pet scale",
		shown = Found, enabled = On,
		get = function() return Fox.Saved().size or Fox.SIZE end,
		set = function(v)
			Fox.Saved().size = v
			if Shy.addons.Pet then Shy.addons.Pet:Resize() end
		end,
		desc = "How tall it stands." },
})

-- Not listed anywhere. Before the fox is found, it's a search like any other word.
Shy.Command("fox", nil, function()
	if not Found() then return Shy.Hub.Find("fox") end
	Fox.Set(not On())
end)

Shy.OnStarted(function()
	if not (Found() and On()) then return end
	C_Timer.After(F.LATER, function()
		if On() then Fox.Set(true) end
	end)
end)
