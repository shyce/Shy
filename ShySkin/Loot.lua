-- Restyles the game's loot window (LootFrame).
-- It can open in combat, so only change textures and text here. The slots stay Blizzard's buttons.

local ADDON, ns = ...
local UI = Shy.UI
local C = Shy.Skin.colors

local WASH = { hover = 0.14, held = 0.24 }   -- the row under the mouse, and pressed

local M

local function Frame() return rawget(_G, "LootFrame") end

-- Runs once per row Blizzard sets up. When a row's item changes later, only the quality color has to follow, and
-- ns.ItemSlot hooks that.
local function Row(kit, row)
	local item = row.Item
	if not item then return end
	kit:Hide(row.NameFrame)
	kit:Hide(row.BorderFrame)
	kit:Hide(row.QualityStripe)
	local hover = C.hover
	local r, g, b = Shy.Theme.Accent()
	-- Blizzard shows and hides these two.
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
	desc = "The loot window matches your theme, with items in quality-colored slots.",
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
		-- `read` keeps the background solid enough to read, even with a low Background setting.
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
