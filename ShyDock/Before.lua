-- Characters that used a layout before places were written (Places.lua). PL.old is true while such a character is on the
-- rules from before, which work the places out. Picking a layout ends that. Picking the player's version of a layout
-- that was made on those rules turns them on again.
--
-- ns.char.placesRead: true for a character on the written places, nil on the old rules.

local ADDON, ns = ...
local PL = ns.Places

-- Runs as ns.char loads, before anything is planned, and when cancelling a tried layout has restored ns.char. PL.old can
-- still be true then, from the layout that was tried.
function PL.Load()
	local char = ns.char
	PL.old = nil
	if char.placesRead then return end
	if next(ns.Layout.Designs.Used(char)) == nil then
		char.placesRead = true
	else
		PL.old = true
	end
end

-- Calls fn(...) with the old rules on or off just for that call, and returns its results.
-- PL.asked: true during such a call.
local function Back(old, asked, ok, ...)
	PL.old, PL.asked = old, asked
	PL.Forget()
	if not ok then error((...), 0) end
	return ...
end
function PL.As(old, fn, ...)
	local was, asked = PL.old, PL.asked
	PL.old, PL.asked = old or nil, true
	PL.Forget()
	return Back(was, asked, pcall(fn, ...))
end

-- Call it when a layout is picked. Ends the use of the old rules.
-- yours: the player's version of the layout, when that is what was picked (L.Yours). One without written places (`set`)
-- was made on the old rules and looks the same only on them, so it turns them on again.
function PL.Before(yours)
	local old = yours ~= nil and yours.set == nil or nil
	if PL.old == old then return end
	PL.old = old
	ns.char.placesRead = not old or nil
	PL.Forget()
end
