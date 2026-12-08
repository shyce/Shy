-- Buffs and debuffs aligned to ShySkin's minimap panel.
--
--     [b][b][b][b][b]|<|  +---- minimap ----
--     [d][d]              |
--
-- Buffs: top on the panel's top line, right end one seam left of the panel.
-- Debuffs: under the buff rows in use, in the buffs' columns. One row is always
-- counted, so they only move when the buffs wrap.
--
-- Both are Edit Mode frames, adopted into Shy.HUD and placed with plain
-- SetPoint so no Edit Mode code runs from addon code. One moved in Edit Mode
-- stays the player's until the next setup (ns.char.loose). Only rows growing
-- left and wrapping down (the default) are handled; others are left alone.
-- Registers itself with Arrange.lua (A.Also), which never calls this file directly.

local ADDON, ns = ...
local HUD = Shy.HUD

local S = {}
ns.Auras = S

local GAP = ns.Console.SEAM
local CELL = 40     -- row height: icon plus duration (BuffFrame.lua, HORIZONTAL_LAYOUT_AURA_HEIGHT)
local FOLD = 15     -- width of the collapse arrow at the row's right end (BuffFrame.xml)

local buffs, debuffs
local rows = 1      -- buff rows in use
local soon
local layoutWas     -- BuffFrame and DebuffFrame container layout last seen

-- ShySkin's minimap panel as left, bottom, right, top; nil without one. With the map low (a layout's own), the
-- head of its column at the top right instead (Arrange.lua's A.Head).
local function Panel()
	local left, bottom, right, top = ns.Arrange.Head()
	if left then return left, bottom, right, top end
	local skin = Shy.addons.Skin
	if not (skin and skin.MinimapPanel) then return nil end
	return skin:MinimapPanel(true)
end

-- The default orientation: icons growing left, wrapping down.
local function Leftward(frame)
	local container = frame.AuraContainer
	return container.isHorizontal == true and not container.addIconsToRight and not container.addIconsToTop
end

-- Buff rows in use. ConsolidatedBuffs is laid out as the first icon while shown (BuffFrameMixin:UpdateGridLayout).
local function Rows()
	local shown = BuffFrame.ConsolidatedBuffs:IsShown() and 1 or 0
	for _, button in ipairs(BuffFrame.auraFrames) do
		if button:IsShown() then shown = shown + 1 end
	end
	return math.max(1, math.ceil(shown / BuffFrame.AuraContainer.iconStride))
end

-- A home by its values, TOPRIGHT to TOPRIGHT (x nil: none). A new table only once it differs from what the box has.
local function Give(box, x, y)
	local was = box.given
	if x == nil then
		if was ~= nil then HUD.SetHome(box, nil) end
		return
	end
	if was and was[1] == "TOPRIGHT" and was[2] == "TOPRIGHT" and math.abs(was[3] - x) < 0.05 and math.abs(was[4] - y) < 0.05 then
		return
	end
	HUD.SetHome(box, { "TOPRIGHT", "TOPRIGHT", x, y })
end

-- A frame's right and top in screen units; nil when secret.
local function Corner(frame)
	local right, top = frame:GetRight(), frame:GetTop()
	if right == nil or issecretvalue(right) or issecretvalue(top) then return nil end
	local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return right * scale, top * scale
end

local function Stand()
	if not buffs then return end
	local width, height = UIParent:GetWidth(), UIParent:GetHeight()
	local left, _, _, top = Panel()
	local on = left ~= nil and ns.Arrange.On() and Leftward(BuffFrame)

	if on and not ns.char.loose.buffs then Give(buffs, left - GAP - width, top - height) else Give(buffs) end

	-- Debuffs follow the buffs' actual position: the player may have moved them.
	local x, y
	if on and not ns.char.loose.debuffs and Leftward(DebuffFrame) then
		local right, roof = Corner(BuffFrame)
		if right then
			local container = BuffFrame.AuraContainer
			local scale = container.iconScale or 1
			x, y = right - FOLD * scale - width, roof - rows * (CELL + container.iconPadding) * scale - height
		end
	end
	Give(debuffs, x, y)
end

-- Next frame, once. Never post-hook BuffFrame from UNIT_AURA: that taints the cooldown manager's aura map.
local function Due()
	soon = nil
	Stand()
end
function S.Soon()
	if soon then return end
	soon = true
	C_Timer.After(0, Due)
end

local function Count()
	local now = Rows()
	if now == rows then return false end
	rows = now
	return true
end

-- The two containers' layout as last seen, compared field by field (it is looked at every frame: no text is
-- made for it). Returns true when it changed.
local LAYOUT = { "addIconsToRight", "iconScale", "iconPadding", "isHorizontal" }
local function Differs(container, at)
	local changed = false
	for i, key in ipairs(LAYOUT) do
		local v = container[key]
		if layoutWas[at + i] ~= v then
			layoutWas[at + i] = v
			changed = true
		end
	end
	return changed
end
local function LayoutChanged()
	layoutWas = layoutWas or {}
	local buffsMoved = Differs(BuffFrame.AuraContainer, 0)
	return Differs(DebuffFrame.AuraContainer, #LAYOUT) or buffsMoved
end

-- Runs from our own frame's next update only, never from BuffFrame during UNIT_AURA (that taints the cooldown manager).
local function Watch()
	if Count() then S.Soon() end
	if LayoutChanged() then S.Soon() end
end

-- Looked at the frame after your auras or weapons change, or Edit Mode lays the containers out; and every frame while
-- buffs wait to fall out of the game's fold (its own update runs then: nothing says when) or Edit Mode is open (its
-- sliders lay them out live). Else it rests.
local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "WEAPON_ENCHANT_CHANGED", "WEAPON_SLOT_CHANGED" }
local function Look()
	Watch()
	if BuffFrame:GetScript("OnUpdate") then return true end
	local manager = EditModeManagerFrame
	return manager ~= nil and manager.IsEditModeActive ~= nil and manager:IsEditModeActive() == true
end

local function Adopt(frame, key, title, group)
	return HUD.Adopt(frame, {
		id = "shydock-" .. key, title = title, editMode = true, plain = true, group = group,
		seat = false,   -- nothing docks to them
		-- Moved in Edit Mode: drop its home without re-placing it mid-drag.
		taken = function(box)
			ns.char.loose[key] = true
			box.given, box.placed = nil, nil
		end,
		-- Reset to its default position in Edit Mode: back by the minimap.
		reset = function()
			ns.char.loose[key] = nil
			S.Soon()
		end,
	})
end

function S.Start()
	if buffs then return end
	-- (Your buffs are on the screen as you play; debuffs come and go.)
	buffs = Adopt(BuffFrame, "buffs", "Buffs", "screen")
	debuffs = Adopt(DebuffFrame, "debuffs", "Debuffs", "trackers")
	rows = Rows()
	LayoutChanged()
	-- (Only Stand is scheduled from a look, for the next frame: never SetPoint from it.)
	local looker = CreateFrame("Frame", nil, UIParent)
	local driver = Shy.Driver(looker, "ShyDock buffs: their rows looked at", Look)
	local function Wake() driver:Wake() end
	looker:RegisterUnitEvent("UNIT_AURA", "player", "vehicle")
	for _, event in ipairs(EVENTS) do looker:RegisterEvent(event) end
	looker:SetScript("OnEvent", Wake)
	EventRegistry:RegisterCallback("EditMode.Enter", Wake, S)
	EventRegistry:RegisterCallback("EditMode.Exit", Wake, S)
	Shy:OnFor("SHY_HUD_MOVED", buffs, function() S.Soon() end)
	ns.Arrange.Also(S.Soon)
	S.Soon()
end

Shy:On("SHY_LOGIN", S.Start)
