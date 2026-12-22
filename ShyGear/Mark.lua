-- The corner mark on an icon: upgrade, later upgrade, other-spec upgrade or best seller.
-- It's a slot pin (Shy.Slot.Pin), a texture and never a frame. Bag slots are protected, and regions are safe in combat.

local ADDON, ns = ...
local Slot = Shy.Slot

ns.MARK_SIZE = Slot.PIN

-- A pin on the top left of `anchor` (the host by default). `low` puts it bottom left, for the coin.
-- Set it with mark:Set(kind): "upgrade", "later", "spec", "sell", or nil for none.
function ns.CreateMark(host, anchor, size, low)
	return Slot.Pin(host, anchor, low and "BOTTOMLEFT" or "TOPLEFT", size)
end

-- Returns "upgrade", "later" (only when the level is near), "spec" or nil. "spec" needs `link` and means an upgrade
-- for your other talent group only. The spec you play wins.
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
