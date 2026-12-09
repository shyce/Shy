-- The loot window in the theme's frame: each drop on a plain row, in a slot rimmed in its quality's color.
-- Regions only. The window can come up in a fight, and every slot stays the game's own button.

local ADDON, ns = ...
local UI = Shy.UI
local C = Shy.Skin.colors

local WASH = { hover = 0.14, held = 0.24 }   -- the row under the mouse, and pressed

local M

local function Frame() return rawget(_G, "LootFrame") end

-- A row is pooled and drawn again whenever its drop changes: only what the game leaves alone is set here, and
-- the quality comes through the slot's own hook after that.
local function Row(kit, row)
	local item = row.Item
	if not item then return end
	kit:Hide(row.NameFrame)
	kit:Hide(row.BorderFrame)
	kit:Hide(row.QualityStripe)
	local hover = C.hover
	local r, g, b = Shy.Theme.Accent()
	-- The game shows and hides these two itself.
	kit:Art(row.HighlightNameFrame, { hover[1], hover[2], hover[3], WASH.hover }, { blend = "BLEND" })
	kit:Art(row.PushedNameFrame, { r, g, b, WASH.held }, { blend = "BLEND" })
	local rule = ns.Hairline(kit, row, "rule", "BACKGROUND")
	rule:ClearAllPoints()
	rule:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
	rule:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
	ns.ItemSlot(kit, item)
	ns.ItemQuality(item, row:GetQuality())
	kit:Text(row.QualityText, UI.colors.dim)
end

M = ns.Module({
	id = "loot",
	title = "Loot",
	desc = "The loot window goes dark, and each drop stands in a slot rimmed in its quality's color.",
	group = "window",
	words = "drops corpse chest items quality",
	Ready = function() return Frame() ~= nil end,
	opens = Frame,
	Hook = function(m)
		Frame().ScrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, function(_, row)
			if m.on and not m.native then Row(m.kit, row) end
		end, m)
	end,
	Paint = function(m, kit)
		local frame = Frame()
		-- (Read at a glance over the world: its ground never as clear as a low Background.)
		local set = ns.Window(kit, frame, { portrait = false, game = true, x = frame.ClosePanelButton, read = true })
		m.native = set.native == true
		if m.native then return end
		ns.ScrollBar(kit, frame.ScrollBar)
		local list = frame.ScrollBox
		if list:HasView() then
			list:ForEachFrame(function(row) Row(kit, row) end)
		end
	end,
})
