-- Hides the game's main bar and bars 2 to 8 while ours are on. The stance, pet, possess, vehicle and gamepad bars are
-- left alone.
--
-- Each bar stops listening to its events and moves into a hidden frame. Its buttons also come off
-- ActionBarButtonEventsFrame.frames, the list the game sends button events to. Left on it, a slot change would make the
-- bar show and hide its buttons, a protected call that the game blocks in combat once the bar is tainted. That list is
-- the only game table changed here. No scripts are set on the game's bars and none of their functions are called.
--
-- The game can still lay a hidden bar out in Edit Mode and turn it on or off. You just don't see it.
--
-- Showing a bar again isn't safe. The game's OnShow would run from our code and taint button state it reads in combat.
-- So the bars only come back with a reload. (Hiding runs OnHide the same way, but that changes nothing used in combat.)
--
--   Retire.Hold()        hides the game's bars, now or after combat, and drops any request to reload
--   Retire.Back()        asks for the reload that brings them back, if any are hidden
--   Retire.Held(frame)   whether a game bar is hidden
--   Retire.Any()         whether any are
--   Retire.frame         the hidden frame they're in

local ADDON, ns = ...
local T = ns.T

local Retire = {}
ns.Retire = Retire

local K = { key = "shybars.retired", why = "The game's action bars come back after a reload." }

local hidden = CreateFrame("Frame", "ShyBarsRetired", UIParent)
hidden:Hide()
Retire.frame = hidden

local held = {}   -- frame -> true

-- Hides one bar and adds its buttons to `deaf`.
local function Away(bar, deaf)
	local frame = bar.frame
	-- Measure it first: once hidden, a new layout can leave it with no real position.
	ns.Import.Note(bar.id)
	frame:UnregisterAllEvents()
	frame:SetParent(hidden)
	held[frame] = true
	local buttons = frame.actionButtons
	if type(buttons) == "table" then
		for _, button in pairs(buttons) do deaf[button] = true end
	end
end

-- Takes the buttons off the game's event list. The game only loops over it with pairs, so gaps are fine.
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

local asked = false   -- a reload was asked for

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
