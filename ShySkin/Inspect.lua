-- The inspect window, dressed as your own character window is: the theme's frame, its pages as slots down the
-- right edge, the other player's gear in slots rimmed in each item's quality.
-- Regions only, but for the side tabs' size (ns.SideTabs). What each page shows stays where the game lays it.

local ADDON, ns = ...
local UI = Shy.UI
local C = Shy.Skin.colors

local BORDERS = { "TopLeft", "TopRight", "BottomLeft", "BottomRight", "Left", "Right", "Top", "Bottom", "Bottom2" }
local GUILD_STONE = "InspectGuildFrameBG"

local M
local weak = { __mode = "k" }
local tiles = setmetatable({}, weak)   -- gear slot -> its slot

local function Global(name)
	local found = rawget(_G, name)
	if type(found) == "table" then return found end
end

local function Frame() return Global("InspectFrame") end

-- A slot after the game has drawn it. An emptied slot is told no quality by the game: it is cleared here.
local function Show(slot)
	local tile = tiles[slot]
	if not tile then return end
	local held = slot.hasItem ~= nil
	tile:Empty(not held)
	if not held then ns.ItemQuality(slot) end
end

local function Slots(kit)
	for _, name in pairs(Global("INSPECTPAPERDOLLFRAME_SLOTS") or {}) do
		local slot = Global(name)
		if slot then
			kit:Hide(slot.BorderFrame)
			tiles[slot] = ns.ItemSlot(kit, slot)
			local unit = Frame().unit
			if unit and slot.hasItem then ns.ItemQuality(slot, GetInventoryItemQuality(unit, slot:GetID())) end
			Show(slot)
		end
	end
end

-- The model's gold border away, a hairline round it; the race's backdrop stays the game's.
local function Model(kit)
	local model = Global("InspectModelFrame")
	if not model then return end
	for _, part in ipairs(BORDERS) do kit:Hide(Global("InspectModelFrameBorder" .. part)) end
	local rim = ns.Own(kit, model, "rim", function(o)
		local t = o:CreateTexture(nil, "OVERLAY")
		UI.Mipped(t, UI.EDGE)
		t:SetTextureSliceMargins(UI.EDGE_SLICE, UI.EDGE_SLICE, UI.EDGE_SLICE, UI.EDGE_SLICE)
		t:SetPoint("TOPLEFT", o, "TOPLEFT", -1, 1)
		t:SetPoint("BOTTOMRIGHT", o, "BOTTOMRIGHT", 1, -1)
		return t
	end)
	rim:SetVertexColor(C.metal[1], C.metal[2], C.metal[3], 0.7)
end

M = ns.Module({
	id = "inspect",
	title = "Inspect",
	desc = "Inspecting someone looks like your own character window: dark, with their gear in quality-colored slots.",
	group = "window",
	words = "inspect player gear other character",
	Ready = function() return Frame() ~= nil end,
	opens = Frame,
	Hook = function(m)
		hooksecurefunc("InspectPaperDollItemSlotButton_Update", function(slot)
			if m.on and not m.native then Show(slot) end
		end)
	end,
	Paint = function(m, kit)
		local frame = Frame()
		local set = ns.Window(kit, frame, { game = true })
		m.native = set.native == true
		if m.native then return end
		ns.Inset(kit, frame.Inset)
		local tabs = frame.ModeTabs and frame.ModeTabs.Tabs
		if tabs then ns.SideTabs(kit, frame, tabs, { faces = { true } }) end
		Model(kit)
		Slots(kit)
		local doll = Global("InspectPaperDollFrame")
		if doll and doll.ViewButton then ns.Button(kit, doll.ViewButton) end
		kit:Hide(Global(GUILD_STONE))
	end,
})
