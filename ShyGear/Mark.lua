-- The corner mark on an icon: arrow (upgrade), outlined arrow (upgrade at a later level), two arrows (upgrade for
-- your other spec), coin (sells for most).
-- Each is one of the slot's pins (Shy.Slot.Pin): a texture on the host, never a frame, as bag slots are protected
-- buttons and regions are safe on them in combat.

local ADDON, ns = ...
local Slot = Shy.Slot

ns.MARK_SIZE = Slot.PIN

-- A pin on `anchor`'s top left corner (the host's own); `low` puts it on the bottom left (the coin).
-- mark:Set(kind): "upgrade", "later", "sell", or nil for none.
function ns.CreateMark(host, anchor, size, low)
	return Slot.Pin(host, anchor, low and "BOTTOMLEFT" or "TOPLEFT", size)
end

-- "upgrade", "later" (only when the level is near), "spec" (two arrows: with link given, an upgrade for your other
-- talent group only, dual spec) or nil. The spec you play comes first: its arrow wins.
function ns.MarkFor(verdict, link)
	if verdict then
		if verdict.kind == "upgrade" then return "upgrade" end
		if verdict.kind == "later" and verdict.soon then return "later" end
	end
	if type(link) ~= "string" then return end
	local other = ns.OtherSpec()
	local v = other and ns.Judge(link, other.target)
	if v and v.kind == "upgrade" then return "spec" end
end
