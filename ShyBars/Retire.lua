-- The game's keyboard bars while ours are on: the main bar and bars 2 to 8 are put away, out of a fight only. Each
-- bar stops hearing its own events, then goes into a hidden frame of ours. Its buttons come off the game's shared
-- list of buttons to tell of events (ActionBarButtonEventsFrame.frames), so a slot that changes or a page that turns
-- no longer reaches them. Left on it, each one would ask its bar to show and hide its buttons again at every such
-- change. That is a protected call, and the game blocks it in a fight whenever addon code has marked what the bar
-- reads on the way. Nothing else is written into a game frame's table, no script is set on one, and none of the
-- game's bar code is called by us. The stance, pet and possess bars, the extra button, the gamepad's bars and the
-- vehicle's own bar stay the game's, on that list too.
--
-- Put away, a bar is still the game's to use. Edit Mode lays it out, its settings switch it on and off, and its keys
-- press its buttons (a press reads the button's slot as it is made): all of it happens inside our hidden frame,
-- where none of it shows.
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
local function Away(bar, deaf)
	local frame = bar.frame
	ns.Import.Note(bar.id)
	frame:UnregisterAllEvents()
	frame:SetParent(hidden)
	held[frame] = true
	local buttons = frame.actionButtons
	if type(buttons) == "table" then
		for _, button in pairs(buttons) do deaf[button] = true end
	end
end

-- The buttons of the bars just put away, struck off the game's list of buttons to tell of events. (The list is read
-- with pairs alone, so a gap in it is skipped.)
local function Deafen(deaf)
	if not next(deaf) then return end
	local list = ActionBarButtonEventsFrame.frames
	for at, button in pairs(list) do
		if deaf[button] then list[at] = nil end
	end
end

local function Hold()
	if not T:IsOn() then return end
	local deaf = {}
	for _, bar in ipairs(Shy.Bars.Game()) do
		if bar.kind == "action" and bar.frame and not held[bar.frame] then Away(bar, deaf) end
	end
	Deafen(deaf)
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
