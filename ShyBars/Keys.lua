-- Makes the game's key binds press our buttons. A key bound to, say, ACTIONBUTTON3 gets an override binding that clicks
-- our button for that command. Your binds aren't changed, so with our bars off they press the game's bars again.
--
-- When the game shows another bar (vehicles, pet battles), a secure snippet clears the overrides so your keys reach
-- that bar, then sets them again after. That works in combat. Other changes wait for combat to end.
--
--   Keys.Start(alreadyBound)   starts following key bind changes. alreadyBound: Bind just ran, so skip it.
--   Keys.Bind()                sets the overrides, or clears them if our bars aren't up
--   Keys.Bound()               key -> button name. Read only.
--   Keys.owner                 the frame that owns the overrides

local ADDON, ns = ...
local T = ns.T
local min = math.min

local Keys = {}
ns.Keys = Keys

-- AWAY has the same conditions as Bar.HIDE. BIND reads the keys from the frame attributes count, key1, name1, ...
local K = {
	AWAY = "[vehicleui][petbattle] away; here",
	BIND = [[
		self:ClearBindings()
		if self:GetAttribute("state-keys") == "away" or self:GetAttribute("state-gamebar") == "shown" then return end
		local click = self:GetAttribute("click")
		for i = 1, self:GetAttribute("count") or 0 do
			self:SetBindingClick(false, self:GetAttribute("key" .. i), self:GetAttribute("name" .. i), click)
		end
	]],
}

local owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
owner:SetAttribute("click", ns.Button.KEY_CLICK)
owner:SetAttribute("_onstate-keys", K.BIND)
owner:SetAttribute("_onstate-gamebar", K.BIND)
ns.Override.Follow(owner)
Keys.owner = owner
local bound, want = {}, {}
local driven = false
local names = setmetatable({}, { __mode = "k" })   -- button -> its global name

-- `...` is every key bound to the button's command. A key already taken by an earlier button stays there.
local function Add(name, ...)
	for i = 1, select("#", ...) do
		local key = select(i, ...)
		if key and key ~= "" and want[key] == nil then want[key] = name end
	end
end

-- Returns key -> button name, as it should be now.
local function Wanted()
	wipe(want)
	if not ns.Up() then return want end
	for _, bar in ipairs(ns.Bar.List()) do
		local set = T.db.bars[bar.id]
		if set.on then
			for i = 1, min(set.buttons, #bar.cells) do
				local button = bar.cells[i].button
				local name = names[button]
				if not name then
					name = button:GetName()
					names[button] = name
				end
				Add(name, GetBindingKey(bar.cells[i].command))
			end
		end
	end
	return want
end

local function Same()
	for key, name in pairs(want) do
		if bound[key] ~= name then return false end
	end
	for key in pairs(bound) do
		if want[key] == nil then return false end
	end
	return true
end

local function Set()
	if not driven then
		driven = true
		RegisterStateDriver(owner, "keys", K.AWAY)
	end
	Wanted()
	if Same() then return end
	wipe(bound)
	local count = 0
	for key, name in pairs(want) do
		count = count + 1
		owner:SetAttribute("key" .. count, key)
		owner:SetAttribute("name" .. count, name)
		bound[key] = name
	end
	owner:SetAttribute("count", count)
	SecureHandlerExecute(owner, K.BIND)
end

function Keys.Bind()
	ns.Safe(Keys, Set)
end

function Keys.Bound() return bound end

-- UPDATE_BINDINGS fires many times in a row, so wait and do it once on the next frame.
local due = false
local Due = Shy.Clocked("ShyBars: keys", function()
	due = false
	Keys.Bind()
end)

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function()
	if due then return end
	due = true
	C_Timer.After(0, Due)
end)

function Keys.Start(alreadyBound)
	events:RegisterEvent("UPDATE_BINDINGS")
	if not alreadyBound then Keys.Bind() end
end
