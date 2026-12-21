-- The gamepad's screen. The game puts a gamepad layout on as its gamepad mode turns on, and its Modern one as it turns
-- off. Our screen follows you across with nothing asked and no reload: with ours in use on one side (the console, or
-- the cooldown manager as ours), the other gets ours too. On the gamepad that is our cooldown manager over the
-- gamepad's bars, written the first time into a layout of its own (Layout.lua's L.PAD_NAME) and put on again each
-- time the mode turns on. Back on keys and mouse, our layout there goes on again. The cooldown manager turned off
-- by your hand (ns.char.padNo) is never written onto the other side until it is turned on again; a side that has
-- ours keeps it. Never in a fight (after it), in Edit Mode or while setup is open (as they end). The pieces gamepad
-- mode puts away are Shy.PadScreen's: the bar ends' frames are given to it here.
-- Where neither side has ours, the switch on Shy's change card brings it along; switched in the game's options
-- instead, the change card offers it on the gamepad (below). Either way it goes on live: the game's own reload into gamepad mode is the only one.
-- The gamepad's layout gone since is written again, and one from an older release is brought current as it comes up
-- (L.PadCurrent): no card, what you moved kept.
-- Each mode keeps the layout you chose in it. Ours comes back on a side only while ours is what you had there. Once
-- you pick another layout on a side yourself (Edit Mode, the Layout window, the game's own layout in the Screen
-- room), that side's record says so (ns.char.elsewhere, kept for each mode like the rest: L.SIDED). From then on
-- nothing here switches that side, offers ours on it or writes ours onto it again, until you pick ours there.

local ADDON, ns = ...
local T = ns.T

local P = {}
ns.Pad = P

P.WAIT = { login = 2, turned = 0.5 }   -- seconds after logging in, and after the mode turned, before it follows

-- turning: the mode turned in this session and ours hasn't followed yet. A layout the game puts on meanwhile is the
-- game's doing, not a pick of yours. onOurs: whether this side stood on ours when last looked at (nil: not looked
-- at yet in this mode).
local editing, pending, turning, onOurs

-- Whether a side's record (ns.char, or the one put aside: L.Away) holds ours.
local function Ours(record)
	return record ~= nil and (record.plate == true or record.built ~= nil)
end

-- You picked another layout than ours on the side in use. (Only a side whose record holds ours can say so.)
function P.Elsewhere()
	local char = ns.char
	return char ~= nil and char.elsewhere == true and Ours(char)
end

-- What to do now: "write" (ours onto this side for the first time), "return" (our layout on this side back on) or nil.
function P.Want()
	local L = ns.Layout
	local char = ns.char
	if not (char and ns.Left and not ns.Left()) then return nil end
	if L.Plated() then return nil end
	if Ours(char) then
		-- (You went to another layout here yourself: it is yours to keep.)
		if char.elsewhere then return nil end
		if L.Exists() then return "return" end
		-- (The gamepad's layout gone since: written again, as it went with you here.)
		return L.Pad() and not char.padNo and "write" or nil
	end
	if Ours(L.Away()) and not char.padNo then return "write" end
	return nil
end

-- The game's layouts changed, or a layout tried was kept or let go of: whether this side stands on ours is read
-- again. On ours, the side's record says nothing. Gone from ours to another layout since the last look, with ours
-- on record: you went there yourself. Not read while the mode is turning (the game puts its own layout on) or while
-- a layout is only tried (L.Previewing: Keep or Go back says which it is). A side that came up on another layout
-- says nothing either: only a change seen here is a pick.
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

-- Ours on the side in use, at once. Returns true, or false and why.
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
	-- (Followed: how this side stands now is what a later change is told from. A layout that changes after this is
	-- your pick.)
	turning = nil
	onOurs = L.Plated()
	if onOurs and ns.char then ns.char.elsewhere = nil end
	return ok, why
end

-- Follow's work, once nothing is in its way.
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
		-- (Nothing to take back: kept as it stands.)
		if ok then L.Keep(true) end
		return ok, why
	end
	-- (Ours up already, as after a reload in gamepad mode: brought current where it stands.)
	if L.Pad() and L.Plated() then
		ns.char.padTake = nil
		L.PadCurrent()
		P.Hide()
		return true
	end
	-- (Taken as you switched to the gamepad: on now. Else offered, where it isn't there.)
	if L.Pad() and ns.char and ns.char.padTake and not ns.char.padNo then return L.Report(P.Bring()) end
	P.Ask()
	return false, "none"
end

function P.Soon(wait)
	if pending then return end
	pending = true
	C_Timer.After(wait or P.WAIT.turned, P.Follow)
end

-- The cooldown manager turned on or off by your hand (ShyDock.lua's T:Plate): off on one side keeps the other's
-- from following onto it.
function P.Picked(on)
	if ns.char then ns.char.padNo = (not on) or nil end
	if not on then P.Hide() end
end

-- Ours put on the gamepad's screen now, live: no reload past the one the game made to switch. True, or false and why.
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
	-- (Asked for: ours is your pick on the gamepad again.)
	if ok then P.Seen() end
	return ok, why
end

-- The offer, a job on the family's change card (Shy.Changes). In gamepad mode with the game's cooldown manager among
-- the gamepad's buttons, ours is offered (the game's piece is never switched unasked). Its words say whether you use
-- ours with keys and mouse. "Not now" is kept (ns.char.padNo): /shy dock pad still does it. Taken on the way in (the
-- switch to the gamepad: ns.char.padTake), it goes on with nothing asked.
P.OFFERS = {
	stay = { yes = "Add to gamepad", label = "Add your cooldown manager",
		words = "Your cooldown manager isn't on the gamepad screen yet. Add it above the gamepad's buttons?" },
	try = { yes = "Use ours", label = "Use our cooldown manager",
		words = "The game's cooldown manager sits on the gamepad's buttons. Ours can sit above them instead." },
}
P.TITLE = "Cooldown manager"

-- What to offer now: "stay", "try" or nil.
function P.Offer()
	local L = ns.Layout
	if not (ns.char and ns.Left and not ns.Left()) or not L.Pad() then return nil end
	if ns.char.padNo or ns.char.padTake or L.Plated() or P.Want() then return nil end
	-- (You took another gamepad layout over ours yourself: nothing to ask.)
	if P.Elsewhere() then return nil end
	return L.KeysOurs() and "stay" or "try"
end

-- The card asked again: the offer as it stands now, on or off it.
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
		-- The mode turned: the record of the mode now in use, then ours on it.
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
	-- You on another layout, or back on ours: read a frame after the game says its layouts changed (a layout only
	-- passed through inside one call is gone by then), and as a layout tried is kept or let go of.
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
	-- (How this side stands as the session begins: a change from here is told by it.)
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

-- Switching to the gamepad from Shy's card (Shy.PadScreen): ours comes along, in the game's own reload, where the
-- gamepad side doesn't have it yet and you haven't said no to it.
if Shy.PadScreen and Shy.PadScreen.Along then
	Shy.PadScreen.Along("cooldowns", {
		says = function()
			local char = ns.char
			if not char or char.padNo or (ns.Left and ns.Left()) then return nil end
			if Ours(ns.Layout.Pad() and char or ns.Layout.Away()) then return nil end
			return "Shy's cooldown manager goes above the gamepad's buttons."
		end,
		take = function() if ns.char then ns.char.padTake = true end end,
	})
end
