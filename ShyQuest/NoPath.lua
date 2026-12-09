-- No path found to the stop that leads. Route.lua keeps Shy.Way.NoWay's best guess at why as stop.noWay. The
-- head says "No path found", or "You're stuck" where you're shut in (Arrow.lua). The card says why and the
-- best ways on, best first, a line each (ns.cardNotes):
--   shut in        a locked gate, or no way out on foot. Then your hearthstone (ready, or in how long),
--                  someone opening the gate, and Character Unstuck on Blizzard's support site (the game
--                  has no unstuck of its own here).
--   a gate shut    what opens it: its key, Lockpicking, a lever on the far side.
--   else           no way on foot is known, and the arrow points straight at it.
-- Nothing is done for you.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors
local Hearth = ns.Hearth

-- The lines, best first: { text, color }.
local function Lines(why)
	local out = {}
	local door = why.door
	if why.shut then
		out[#out + 1] = { text = door and "A locked gate shuts you in" or "Nothing leads out of here on foot", color = C.alert }
		if C_Item.GetItemCount(Hearth.STONE) > 0 then
			local left, home = Hearth.Cooling(), GetBindLocation()
			if left then
				out[#out + 1] = { text = ("Your hearthstone is ready in %s"):format(Hearth.Minutes(left)), color = C.text }
			elseif home and home ~= "" then
				out[#out + 1] = { text = ("Hearth to %s"):format(home), color = C.good }
			else
				out[#out + 1] = { text = "Use your hearthstone", color = C.good }
			end
		end
		if door then out[#out + 1] = { text = "Or wait for someone to open the gate", color = C.text } end
		out[#out + 1] = { text = "Or use Character Unstuck on Blizzard's support site", color = C.dim }
	elseif door then
		out[#out + 1] = { text = "A locked gate stands in the way", color = C.alert }
		local name = C_Item.GetItemNameByID(door.key)
		local opens = name and ("%s opens it"):format(name) or "A key opens it"
		if door.pick > 0 then opens = opens .. (", or Lockpicking %d"):format(door.pick) end
		out[#out + 1] = { text = opens, color = C.text }
		if door.lever then out[#out + 1] = { text = "A lever opens it from the other side", color = C.dim } end
	else
		out[#out + 1] = { text = "No way on foot is known there", color = C.alert }
		out[#out + 1] = { text = "The arrow points straight at it", color = C.dim }
	end
	return out
end

ns.cardNotes = ns.cardNotes or {}
for line = 1, 4 do
	table.insert(ns.cardNotes, function(stop)
		local why = stop.noWay
		if not why then return nil end
		local entry = Lines(why)[line]
		return entry and { text = entry.text, color = entry.color } or nil
	end)
end
