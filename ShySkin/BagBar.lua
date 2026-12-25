-- The game's bag bar: the backpack, bag slots and key ring.
-- Blizzard resets a button's art in UpdateTextures, so we repaint it after that. ShyBags dresses the bar itself while
-- it's on.

local ADDON, ns = ...
local C = Shy.Skin.colors

local CROP = 0.08   -- cuts off the icon's dark rim

-- The backpack and key ring always count as filled.
local function Filled(button)
	local name = button:GetName()
	if not (type(name) == "string" and name:find("^Character%a*Bag%d+Slot$") and button.HasBagEquipped) then return true end
	return button:HasBagEquipped() and true or false
end

local function PaintButton(kit, button)
	kit:Hide(button:GetNormalTexture())
	kit:Hide(button:GetHighlightTexture())
	kit:Unmask(button.icon, button.SquareMask)
	kit:Crop(button.icon, CROP, 1 - CROP, CROP, 1 - CROP)
	local filled = Filled(button)
	kit:Tile(button, { icon = button.icon }):Empty(not filled)
	kit:Fade(button.icon, filled and 1 or 0)
	ns.Lit(kit, button:GetPushedTexture(), button, C.lit)
	ns.Lit(kit, button.SlotHighlightTexture, button, C.on)   -- shown while that bag is open
	ns.Number(kit, button.Count)
	ns.Number(kit, button.FreeSlots)   -- only on the backpack
end

local function BagsOn() return Shy.addons.Bags ~= nil end

local m = ns.Module({
	id = "bagbar",
	title = "Bag bar",
	desc = "Your bag buttons match your theme and light up while their bag is open.",
	group = "screen",
	words = "backpack key ring",
	keepsGameArt = true,   -- Silver.lua tints the buttons there
	shown = function() return not BagsOn() end,
	yields = BagsOn,

	Hook = function(m)
		for _, button in MainMenuBarBagManager:EnumerateBagButtons() do
			hooksecurefunc(button, "UpdateTextures", function(self)
				if m.on then PaintButton(m.kit, self) end
			end)
		end
		hooksecurefunc(BagsBar, "UpdateDividers", function(self)
			if m.on then ns.HideDividers(m.kit, self) end
		end)
	end,

	Paint = function(m, kit)
		kit:Hide(BagsBar.BorderArt)
		for _, button in MainMenuBarBagManager:EnumerateBagButtons() do PaintButton(kit, button) end
		kit:Button(BagBarExpandToggle, C.glyph, C.glyph, C.hover)
		ns.HideDividers(kit, BagsBar)
	end,
})

-- ShyBags went off or came on.
local function Follow() if not ns.T.asleep then m:Refresh() end end
Shy:On("SHY_SLEPT", function(a) if a ~= ns.T then Follow() end end)
Shy:On("SHY_JOINED", Follow)
