-- The Crates page of the auction house's window: every crate you hold and what it still needs, and the shopping list in
-- the scan bar's place. What you buy comes by mail, so nothing is filled here. Its tab counts the crates ready to fill.

local ADDON, ns = ...
local T = ns.T

local Page = {}
ns.Page = Page

local list, foot, added
local INSET = { left = 10, right = 12, top = 4, bottom = 6 }   -- as the other pages stand in the window

-- (Put in the window once the auction addon is there: at load, or as it comes on. Its tab only while this is on.)
local function Add()
	local auction = Shy.addons.Auction
	if added or not (auction and auction.AddPage) then return end
	added = true
	auction:AddPage({
		key = "crates", label = "Crates", order = 5,
		shown = function() return not T.asleep end,
		Build = function(frame)
			local inner = CreateFrame("Frame", nil, frame)
			inner:SetPoint("TOPLEFT", INSET.left, -INSET.top)
			inner:SetPoint("BOTTOMRIGHT", -INSET.right, INSET.bottom)
			list = ns.List.New(inner)
		end,
		Draw = function(_, width, height)
			list:Draw(width - INSET.left - INSET.right, height - INSET.top - INSET.bottom)
		end,
		Count = function()
			return ns.Plan.Ready(), false
		end,
		Foot = {
			Build = function(band, L) foot = ns.Wares.New(band, L, "buy") end,
			Draw = function(_, width) foot:Draw(width) end,
		},
	})
end
Add()
Shy:On("SHY_JOINED", Add)

-- (The page drawn again while it is in view; out of view, only its tab's count.)
Shy:On("SHY_CRATES", function()
	local auction = Shy.addons.Auction
	if added and auction and auction.Redraw and auction:IsOpen() then auction:Redraw("crates") end
end)
Page.List = function() return list end
Page.Foot = function() return foot end
