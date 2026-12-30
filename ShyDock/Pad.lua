-- Keeps our screen in use as the game's gamepad mode turns on and off.
--
-- The game switches Edit Mode layouts with the mode: a gamepad one going in, Modern going out. If our layout is in use
-- in one mode, this file puts ours on in the other too, with no prompt and no reload. In gamepad mode that's only our
-- cooldown manager, above the gamepad's buttons, saved in a second layout (L.PAD_NAME).
--
-- ns.char holds the saved state of the mode in use, and L.Away() the other mode's. Here a "side" is one of the two.
--   char.elsewhere   you picked another layout on this side. It's left alone until you pick ours again.
--   char.padNo       you turned our cooldown manager off, or said Not now. It isn't added to a side without it.
--   char.padTake     you said yes on the card that switches to the gamepad, so it's added once the mode is on
-- With ours on neither side, the change card offers it (P.JOB).
--
-- Never runs in combat, in Edit Mode or while setup is open. It waits for them to end.

local ADDON, ns = ...
local T = ns.T

local P = {}
ns.Pad = P

P.WAIT = { login = 2, turned = 0.5 }   -- seconds before Follow runs after login, and after the mode changes

-- turning: the mode changed and Follow hasn't run yet. The game switches layouts then, so a change isn't your pick.
-- onOurs: whether our layout was in use on this side at the last check, or nil before the first check.
local editing, pending, turning, onOurs

-- Whether one side's saved state has ours: only the cooldown manager (plate) or a whole layout (built).
local function Ours(record)
	return record ~= nil and (record.plate == true or record.built ~= nil)
end

-- Whether you picked another layout over ours on this side.
function P.Elsewhere()
	local char = ns.char
	return char ~= nil and char.elsewhere == true and Ours(char)
end

-- Returns "write" (create our layout on this side), "return" (switch back to the one it has) or nil for nothing to do.
function P.Want()
	local L = ns.Layout
	local char = ns.char
	if not (char and ns.Left and not ns.Left()) then return nil end
	if L.Plated() then return nil end
	if Ours(char) then
		if char.elsewhere then return nil end
		if L.Exists() then return "return" end
		-- The gamepad layout was deleted, so write it again. The keyboard one stays deleted.
		return L.Pad() and not char.padNo and "write" or nil
	end
	if Ours(L.Away()) and not char.padNo then return "write" end
	return nil
end

-- Runs after the layout in use may have changed, and sets char.elsewhere if you left ours for another one. Only a
-- change from ours counts: starting out on another layout doesn't. Skipped while the mode changes and while you're
-- trying a layout.
function P.Seen()
	local L = ns.Layout
	local char = ns.char
	if not char or (ns.Left and ns.Left()) then return end
	if turning or L.Previewing() then return end
	L.Side()
	local on = L.Plated()
	if on then
		char.elsewhere = nil
	elseif onOurs and Ours(char) then
		char.elsewhere = true
		P.Hide()
	end
	onOurs = on
end

local function Busy()
	return InCombatLockdown() or editing or Shy.HUD.IsUnlocked() or (Shy.Setup and Shy.Setup.IsOpen())
end

-- Puts our layout on for this side if P.Want says so. Returns true, or false and why.
function P.Follow()
	pending = nil
	if Busy() then
		if InCombatLockdown() then P.owed = true end
		P.Hide()
		return false, "busy"
	end
	local L = ns.Layout
	L.Side()
	local ok, why = P.Followed()
	-- The layout that stays, if Switch.lua had it skipped.
	if Shy.HUD.Editor then Shy.HUD.Editor.Follow() end
	-- From here a layout change is your pick.
	turning = nil
	onOurs = L.Plated()
	if onOurs and ns.char then ns.char.elsewhere = nil end
	return ok, why
end

function P.Followed()
	local L = ns.Layout
	local want = P.Want()
	if want == "return" then
		local ok, why = L.Return({ live = true })
		if ok then L.PadCurrent() end
		return ok, why
	end
	if want == "write" then
		local ok, why = L.PlateUp({ live = true })
		-- PlateUp only tries it. Keep makes it stay.
		if ok then L.Keep(true) end
		return ok, why
	end
	-- Already on, for example after a reload. Bring a layout saved by an older version up to date.
	if L.Pad() and L.Plated() then
		ns.char.padTake = nil
		L.PadCurrent()
		P.Hide()
		return true
	end
	if L.Pad() and ns.char and ns.char.padTake and not ns.char.padNo then return L.Report(P.Bring()) end
	P.Ask()
	return false, "none"
end

function P.Soon(wait)
	if pending then return end
	pending = true
	C_Timer.After(wait or P.WAIT.turned, P.Follow)
end

-- Call when you turn our cooldown manager on or off (T:Plate).
function P.Picked(on)
	if ns.char then ns.char.padNo = (not on) or nil end
	if not on then P.Hide() end
end

-- Adds our cooldown manager to the gamepad screen, without a reload. Returns true, or false and why.
function P.Bring()
	local L = ns.Layout
	if not L.Pad() then return false, "keys" end
	if ns.char then ns.char.padNo, ns.char.padTake = nil, nil end
	if L.Plated() then return true end
	local ok, why
	if L.Exists() then
		ok, why = L.Return({ live = true })
	else
		ok, why = L.PlateUp({ live = true })
		if ok then L.Keep(true) end
	end
	-- Clears char.elsewhere.
	if ok then P.Seen() end
	return ok, why
end

-- What the change card says. "stay" if you use ours with keys and mouse, "try" if you don't.
P.OFFERS = {
	stay = { yes = "Add to gamepad", label = "Add your cooldown manager",
		words = "Your cooldown manager isn't on the gamepad screen yet. Add it above the gamepad's buttons?" },
	try = { yes = "Use ours", label = "Use our cooldown manager",
		words = "The game's cooldown manager sits on the gamepad's buttons. Ours can sit above them instead." },
}
P.TITLE = "Cooldown manager"

-- Returns a key of P.OFFERS, or nil for nothing to offer.
function P.Offer()
	local L = ns.Layout
	if not (ns.char and ns.Left and not ns.Left()) or not L.Pad() then return nil end
	if ns.char.padNo or ns.char.padTake or L.Plated() or P.Want() then return nil end
	if P.Elsewhere() then return nil end
	return L.KeysOurs() and "stay" or "try"
end

-- Check reads P.JOB again, so the same call shows the offer or takes it off the card.
local card = Shy.Changes
function P.Ask()
	if card then card.Check() end
end
P.Hide = P.Ask

P.JOB = {
	id = "cooldowns.pad", order = 40, title = P.TITLE, keep = "Not now",
	yes = function()
		local offer = P.Offer()
		return offer and P.OFFERS[offer].yes or nil
	end,
	rows = function()
		local offer = P.Offer()
		if not offer then return nil end
		local says = P.OFFERS[offer]
		return { { id = offer, main = true, label = says.label, says = says.words } }
	end,
	apply = function() return ns.Layout.Report(P.Bring()) end,
	skip = function()
		if ns.char then ns.char.padNo = true end
	end,
}
if card and card.Add then card.Add(P.JOB) end

local started
function P.Start()
	if started then return end
	started = true
	ns.Layout.Side()
	local events = CreateFrame("Frame")
	events:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_ENABLED" then
			if P.owed then
				P.owed = nil
				P.Soon()
			end
			return
		end
		-- L.Side switches ns.char to the new mode's saved state first. The rest reads it.
		turning, onOurs = true, nil
		ns.Layout.Side()
		ns.Layout.Forget()
		if not InCombatLockdown() then T:Apply() end
		P.Soon()
	end)
	EventRegistry:RegisterCallback("EditMode.Enter", function() editing = true end, P)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		editing = nil
		P.Soon()
	end, P)
	Shy:On("SHY_HUD_LAYOUT", function(on)
		if not on then P.Soon() end
	end)
	-- Waits a frame after the event, so a layout that was only in use during one call isn't seen.
	local due
	local function Look()
		due = nil
		P.Seen()
	end
	local news = CreateFrame("Frame")
	news:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	news:SetScript("OnEvent", function()
		if due then return end
		due = true
		C_Timer.After(0, Look)
	end)
	Shy:On("SHY_TRYING", function(on)
		if not on then P.Seen() end
	end)
	if ns.char and not (ns.Left and ns.Left()) then onOurs = ns.Layout.Plated() end
	if Shy.PadScreen then
		Shy.PadScreen.Frames("ends", function() return ns.Housing and ns.Housing.caps end)
	end
	P.Soon(P.WAIT.login)
end

Shy:On("SHY_LOGIN", function() P.Start() end)

T:Command("pad", "put your cooldown manager on the gamepad's screen, over its buttons", function()
	P.Hide()
	return ns.Layout.Report(P.Bring())
end)

-- Adds a line to the card that switches you to the gamepad. The switch reloads, so take() only saves your answer.
if Shy.PadScreen and Shy.PadScreen.Along then
	Shy.PadScreen.Along("cooldowns", {
		says = function()
			local char = ns.char
			if not char or char.padNo or (ns.Left and ns.Left()) then return nil end
			if Ours(ns.Layout.Pad() and char or ns.Layout.Away()) then return nil end
			return "Your cooldown manager goes above the gamepad's buttons."
		end,
		take = function() if ns.char then ns.char.padTake = true end end,
	})
end
