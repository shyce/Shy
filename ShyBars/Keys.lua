-- Our buttons answer the game's own binding commands. Every key bound to a command a shown button of ours holds
-- (ACTIONBUTTON3, MULTIACTIONBAR1BUTTON5...) clicks that button instead, by an override the game keeps for us. The
-- binds themselves stay the game's: the Key Bindings window, the keys a class addon lays out and a saved setup all
-- work unchanged, and with our bars off the keys go back to the game's bars.
--
-- An override bar, a possess or a temporary form turns our main bar to its page (Override.lua), so our keys press
-- those abilities on our buttons. Only a vehicle with its own interface, or a pet battle, puts up a bar of the
-- game's that ours can't stand in for: a state driver tells the restricted code on a secure owner, it clears the
-- overrides, even in a fight, and the game's binds press that bar's buttons. It sets them again as that ends. Lua
-- changes the set only out of a fight: a change in one waits for its end. The set is always written whole, and only
-- when it differs from the one in place.
--
--   Keys.Start()    hear the game's binds change
--   Keys.Bind()     the overrides as the bars and binds stand now (cleared while our bars are off or put aside)
--   Keys.Bound()    key -> the button's name, as written now. Read it, don't keep it
--   Keys.owner      the frame the overrides are kept on

local ADDON, ns = ...
local T = ns.T
local min = math.min

local Keys = {}
ns.Keys = Keys

-- AWAY: when the keys belong to a bar the game puts up in place of ours (Bar.HIDE's).
-- BIND: the set in the owner's attributes (count, key<i>, name<i>), cleared while the state is "away".
local K = {
	AWAY = "[vehicleui][petbattle] away; here",
	BIND = [[
		self:ClearBindings()
		if self:GetAttribute("state-keys") == "away" then return end
		local click = self:GetAttribute("click")
		for i = 1, self:GetAttribute("count") or 0 do
			self:SetBindingClick(false, self:GetAttribute("key" .. i), self:GetAttribute("name" .. i), click)
		end
	]],
}

local owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
owner:SetAttribute("click", ns.Button.KEY_CLICK)
owner:SetAttribute("_onstate-keys", K.BIND)
Keys.owner = owner
local bound, want = {}, {}
local driven = false
local names = setmetatable({}, { __mode = "k" })   -- button -> its global name, read once

local function Add(name, ...)
	for i = 1, select("#", ...) do
		local key = select(i, ...)
		if key and key ~= "" and want[key] == nil then want[key] = name end
	end
end

-- Every key the shown buttons' commands are bound to, and the button it clicks.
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

-- (The game says UPDATE_BINDINGS many times in a row as binds load or change: set once, the next frame.)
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
