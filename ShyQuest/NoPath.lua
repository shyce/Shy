-- Card lines for a first stop with no path to it: why, and what the player can do. The reason is stop.noWay, which
-- Route.lua gets from Shy.Way.NoWay:
--   shut  true if the player can't get out of where they are
--   door  the nearest gate the player can't open, near them if they're shut in and near the stop otherwise. Or nil.
--         key is its key's item ID, pick the Lockpicking it needs (0 if it can't be picked), and lever is true if a
--         lever on the other side opens it
-- Arrow.lua has the banner's text for it. The game has no unstuck command, so the card names Blizzard's support site.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors
local Hearth = ns.Hearth

-- The lines as { text, color }, at most four. The best way on comes first.
local function Lines(why)
	local out = {}
	local door = why.door
	if why.shut then
		out[#out + 1] = { text = door and "You're behind a locked gate" or "You can't walk out of here", color = C.alert }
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
		out[#out + 1] = { text = "A locked gate is in the way", color = C.alert }
		local name = C_Item.GetItemNameByID(door.key)
		local opens = name and ("%s opens it"):format(name) or "A key opens it"
		if door.pick > 0 then opens = opens .. (", or Lockpicking %d"):format(door.pick) end
		out[#out + 1] = { text = opens, color = C.text }
		if door.lever then out[#out + 1] = { text = "A lever opens it from the other side", color = C.dim } end
	else
		out[#out + 1] = { text = "No known path there on foot", color = C.alert }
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
