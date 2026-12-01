-- Move the bags: an open bag's title bar drags them all. (The game's windows move and size with ShySkin: Move.lua.)

local ADDON, ns = ...
local T = ns.T

local hookedBags = {}
local titleHandles = {}  -- bag -> drag handle over its title bar
local bagsOn

-- Bags

-- Separate bags are children of ContainerFrameContainer, which Blizzard never
-- re-anchors: offsetting it moves them all. The combined bag is a child of
-- UIParent and anchors to its parent, so it is reparented into the holder.

-- ShyBags has replaced the default bags: leave them alone.
local function BagsTaken()
	local bags = Shy.addons.Bags
	return bags ~= nil and bags.owns.window == true
end

function ns.BagsMoved()
	local o = T.db.bagOffset
	return o.x ~= 0 or o.y ~= 0
end

local function HomeCombinedBag()
	local bag = ContainerFrameCombinedBags
	if BagsTaken() then return end
	ns.OutOfCombat("combinedBag", function()
		local parent = bagsOn and ContainerFrameContainer or UIParent
		local old = bag:GetParent()
		if old == parent then return end
		FrameUtil.SetParentMaintainRenderLayering(bag, parent)
		-- An open bag is still anchored to its old parent; carry the anchor over.
		local point, relativeTo, relativePoint, x, y = bag:GetPoint(1)
		if relativeTo == old then
			bag:ClearAllPoints()
			bag:SetPoint(point, parent, relativePoint, x, y)
		end
	end)
end

function ns.ApplyBags()
	local holder = ContainerFrameContainer
	HomeCombinedBag()
	for _, handle in pairs(titleHandles) do handle:EnableMouse(bagsOn == true) end
	ns.OutOfCombat(holder, function()
		local o = bagsOn and T.db.bagOffset or { x = 0, y = 0 }
		holder:ClearAllPoints()
		holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", o.x, o.y)
		holder:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", o.x, o.y)
	end)
end

Shy:On("SHY_BAGS_OWNS", function(piece)
	if piece == "window" and bagsOn ~= nil then ns.ApplyBags() end
end)

local bagDrag

local function BagDragUpdate()
	local x, y = GetCursorPosition()
	local scale = UIParent:GetEffectiveScale()
	T.db.bagOffset = {
		x = Shy.HUD.GridStep(bagDrag.x + (x - bagDrag.cx) / scale),
		y = Shy.HUD.GridStep(bagDrag.y + (y - bagDrag.cy) / scale),
	}
	ns.ApplyBags()
end

local dragDriver = CreateFrame("Frame")

local function BagDragStart()
	if not bagsOn or InCombatLockdown() then return end
	local x, y = GetCursorPosition()
	bagDrag = { cx = x, cy = y, x = T.db.bagOffset.x, y = T.db.bagOffset.y }
	dragDriver:SetScript("OnUpdate", BagDragUpdate)
end

local function BagDragStop()
	if not bagDrag then return end
	bagDrag = nil
	dragDriver:SetScript("OnUpdate", nil)
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function ns.ResetBags()
	T.db.bagOffset = { x = 0, y = 0 }
	if bagsOn ~= nil then ns.ApplyBags() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- An unnamed Blizzard button over the bag's title (the bag menu) swallows drags; this handle goes above it.
local function TitleHandle(bag)
	local title = bag.TitleContainer
	local handle = CreateFrame("Frame", nil, bag)
	handle:SetAllPoints(title)
	local level = title:GetFrameLevel()
	for _, child in ipairs({ bag:GetChildren() }) do
		if child.routeToSibling then level = math.max(level, child:GetFrameLevel()) end
	end
	handle:SetFrameLevel(level + 1)
	handle:RegisterForDrag("LeftButton")
	handle:SetScript("OnDragStart", BagDragStart)
	handle:SetScript("OnDragStop", BagDragStop)
	titleHandles[bag] = handle
end

local function HookBags()
	local bags = { ContainerFrameCombinedBags }
	for _, frame in ipairs(ContainerFrameContainer.ContainerFrames) do bags[#bags + 1] = frame end
	for _, frame in ipairs(bags) do
		if not hookedBags[frame] then
			hookedBags[frame] = true
			frame:RegisterForDrag("LeftButton")
			frame:HookScript("OnDragStart", BagDragStart)
			frame:HookScript("OnDragStop", BagDragStop)
			frame:HookScript("OnHide", BagDragStop)
			TitleHandle(frame)
		end
	end
end

-- Features

-- (Left out while ShyBags' window stands in for the game's bags: there is nothing of the game's to move.)
ns.Feature({
	id = "moveBags",
	category = "Windows",
	title = "Move bags",
	desc = "Drag an open bag by its title bar to move all your bags. Hold Shift to place them off the grid.",
	keywords = "bags bag inventory backpack container position drag move",
	default = true,
	yields = BagsTaken,
	events = {
		GLOBAL_MOUSE_UP = function() BagDragStop() end,
	},
	options = {
		{ kind = "button", label = "Moved bags", button = "Put back", shown = ns.BagsMoved,
			desc = "Your bags go back to where the game opens them.",
			run = function() ns.ResetBags() end },
	},
	Enable = function()
		bagsOn = true
		HookBags()
		ns.ApplyBags()
	end,
	Disable = function()
		bagsOn = false
		BagDragStop()
		ns.ApplyBags()
	end,
})
