-- Places the game's buffs and debuffs. On a layout with written places (Places.lua) each has a fixed one. Otherwise they
-- go beside ShySkin's minimap panel, the debuffs under the buff rows in use:
--
--     [b][b][b][b][b]|<|  +---- minimap ----
--     [d][d]              |
--
-- `plain` in Shy.HUD.Adopt places them without running Edit Mode code from addon code. If you move one in Edit Mode,
-- ns.char.loose keeps it where you put it until you pick a layout again or reset it there. Only the game's default
-- direction (growing left, wrapping down) is handled.

local ADDON, ns = ...
local HUD = Shy.HUD

local S = {}
ns.Auras = S

local GAP = ns.Console.SEAM
local CELL = 40     -- row height with the duration text (HORIZONTAL_LAYOUT_AURA_HEIGHT in BuffFrame.lua)
local FOLD = 15     -- width of the collapse arrow right of the buffs (BuffFrame.xml)

local buffs, debuffs
local rows = 1      -- buff rows in use
local soon
local layoutWas     -- last seen LAYOUT values, the buffs' then the debuffs'

-- Returns left, bottom, right, top of what the buffs go beside, or nil. In layouts with the minimap elsewhere, that's
-- the top of the column at the top right.
local function Panel()
	local left, bottom, right, top = ns.Arrange.Head()
	if left then return left, bottom, right, top end
	local skin = Shy.addons.Skin
	if not (skin and skin.MinimapPanel) then return nil end
	return skin:MinimapPanel(true)
end

local function Leftward(frame)
	local container = frame.AuraContainer
	return container.isHorizontal == true and not container.addIconsToRight and not container.addIconsToTop
end

-- Returns the buff rows in use. ConsolidatedBuffs takes the first icon's place while it's shown.
local function Rows()
	local shown = BuffFrame.ConsolidatedBuffs:IsShown() and 1 or 0
	for _, button in ipairs(BuffFrame.auraFrames) do
		if button:IsShown() then shown = shown + 1 end
	end
	return math.max(1, math.ceil(shown / BuffFrame.AuraContainer.iconStride))
end

-- Sets the box's default position. No x gives it back to the game. Skips an unchanged position, so no table is made.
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

-- Returns a frame's right and top in UIParent units, or nil when they're secret.
local function Corner(frame)
	local right, top = frame:GetRight(), frame:GetTop()
	if right == nil or issecretvalue(right) or issecretvalue(top) then return nil end
	local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return right * scale, top * scale
end

-- Puts both at the top right corner of their written places (Places.lua). The number of rows changes nothing.
local function Written(set, width, height)
	local bar, bad = set.buffs, set.debuffs
	local fold = FOLD * (BuffFrame.AuraContainer.iconScale or 1)
	if Leftward(BuffFrame) and not ns.char.loose.gameBuffs then Give(buffs, bar[3] - width / 2, bar[4] - height) else Give(buffs) end
	-- The debuffs line up with the icons, past the buffs' collapse arrow.
	if Leftward(DebuffFrame) and not ns.char.loose.debuffs then Give(debuffs, bad[3] - width / 2 - fold, bad[4] - height) else Give(debuffs) end
end

local function Stand()
	if not buffs then return end
	local width, height = UIParent:GetWidth(), UIParent:GetHeight()
	local set = ns.Arrange.On() and ns.Layout.Plan().set
	if set and not set.buffs.dock then return Written(set, width, height) end
	local left, _, _, top = Panel()
	local on = left ~= nil and ns.Arrange.On() and Leftward(BuffFrame)

	if on and not ns.char.loose.gameBuffs then Give(buffs, left - GAP - width, top - height) else Give(buffs) end

	-- From where the buffs really are, since you may have moved them.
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

local function Due()
	soon = nil
	Stand()
end
-- Places both next frame.
function S.Soon()
	if soon then return end
	soon = true
	C_Timer.After(0, Due)
end

-- Returns true when the number of buff rows changed.
local function Count()
	local now = Rows()
	if now == rows then return false end
	rows = now
	return true
end

local LAYOUT = { "addIconsToRight", "iconScale", "iconPadding", "isHorizontal" }
-- Compares field by field because it can run every frame. `at` is where the container's values start in layoutWas.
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

-- Only run this from our frame's OnUpdate. Hooking BuffFrame's UNIT_AURA work taints the cooldown manager.
local function Watch()
	if Count() then S.Soon() end
	if LayoutChanged() then S.Soon() end
end

-- Look is a Shy.Driver function: returning true runs it again next frame. Nothing announces a consolidated buff
-- coming back into the row (BuffFrame has an OnUpdate while one is due) or an Edit Mode slider moving.
local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "WEAPON_ENCHANT_CHANGED", "WEAPON_SLOT_CHANGED" }
local function Look()
	Watch()
	if BuffFrame:GetScript("OnUpdate") then return true end
	local manager = EditModeManagerFrame
	return manager ~= nil and manager.IsEditModeActive ~= nil and manager:IsEditModeActive() == true
end

-- The game's buffs and the cooldown manager's tracked buffs used to share loose.buffs, so moving one took the other out.
-- Characters who had moved either keep both as they are, for the keyboard's and the gamepad's saved places.
function S.Split(char)
	if char.buffsSplit then return end
	char.buffsSplit = true
	for _, side in ipairs({ char, char.away or {} }) do
		if side.loose and side.loose.buffs then side.loose.gameBuffs = true end
	end
end

-- key: where ns.char.loose keeps that you moved it.
local function Adopt(frame, id, key, title, group)
	return HUD.Adopt(frame, {
		id = "shydock-" .. id, title = title, editMode = true, plain = true, group = group,
		seat = false,   -- nothing can dock to it
		-- Moved in Edit Mode. SetHome would place it again mid-drag, so its default position is cleared by hand.
		taken = function(box)
			ns.char.loose[key] = true
			box.given, box.placed = nil, nil
		end,
		-- Edit Mode's "Reset To Default Position".
		reset = function()
			ns.char.loose[key] = nil
			S.Soon()
		end,
	})
end

function S.Start()
	if buffs then return end
	buffs = Adopt(BuffFrame, "buffs", "gameBuffs", "Buffs", "screen")
	debuffs = Adopt(DebuffFrame, "debuffs", "debuffs", "Debuffs", "trackers")
	rows = Rows()
	LayoutChanged()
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
