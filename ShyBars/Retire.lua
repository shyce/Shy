-- The game's keyboard bars while ours are on: the main bar and bars 2 to 8 are put away, out of a fight only. Each
-- bar stops hearing its own events, then goes into a hidden frame of ours. Its buttons are fed by the game's shared
-- event frames, which we leave alone: a hidden button still does its small part there, the game's own cost. Nothing
-- is written into a game frame's table, no script is set on one, and none of the game's bar code is called by us.
-- The stance, pet and possess bars, the gamepad's bars and the vehicle's own bar stay the game's.
--
-- Put away, a bar is still the game's to use. Edit Mode lays it out, its settings switch it on and off, a vehicle
-- turns its page and its keys press its buttons: all of it happens inside our hidden frame, where none of it shows.
--
-- Putting a bar away hides its buttons, so the game's own OnHide runs for each from our call. It drops the button's
-- range and usable checks and its quick keybind callbacks, nothing the game reads in a fight. Bringing one back
-- would run the game's OnShow the same way, and that writes the button's state and the bar's list of shown buttons
-- as ours, which the game does read in a fight. So the game's bars come back by a reload (Shy.Reload), clean.
-- Turned on again before it, the reload isn't needed any more. Until that reload, ours stay on the screen in their
-- place (ns.Up): you're never left with no bars.
--
-- Each bar's size and place is noted as it goes (Import.Note): a layout applied later may leave it parked.
--
--   Retire.Hold()          the game's bars put away now, or at the fight's end
--   Retire.Back()          ours went off: the reload that brings the game's bars back is asked for (none put away:
--                          nothing is asked)
--   Retire.Held(frame)     whether a game bar is put away
--   Retire.Any()           whether any is
--   Retire.frame           the hidden frame that holds them

local ADDON, ns = ...
local T = ns.T

local Retire = {}
ns.Retire = Retire

local K = { key = "shybars.retired", why = "Your game's own action bars come back after a reload." }

local hidden = CreateFrame("Frame", "ShyBarsRetired", UIParent)
hidden:Hide()
Retire.frame = hidden

local held = {}   -- frame -> true

-- (Read off the core's list of the game's bars: their frames and buttons, never a name of ours.)
local function Away(bar)
	local frame = bar.frame
	ns.Import.Note(bar.id)
	frame:UnregisterAllEvents()
	frame:SetParent(hidden)
	held[frame] = true
end

local function Hold()
	if not T:IsOn() then return end
	for _, bar in ipairs(Shy.Bars.Game()) do
		if bar.kind == "action" and bar.frame and not held[bar.frame] then Away(bar) end
	end
end

local asked = false

function Retire.Hold()
	if asked and Shy.Unreload then Shy.Unreload(K.key) end
	asked = false
	ns.Safe(Retire, Hold)
end

function Retire.Back()
	if asked or not next(held) or not Shy.Reload then return end
	asked = true
	Shy.Reload(K.why, false, K.key)
end

function Retire.Held(frame) return held[frame] == true end
function Retire.Any() return next(held) ~= nil end
