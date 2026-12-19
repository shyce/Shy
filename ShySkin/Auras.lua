-- Buffs and debuffs: the player's rows (Blizzard_BuffFrame) and the ones under target and focus
-- (Blizzard_AuraContainer), each in a slot (kit:Tile). Debuff frames use Shy.Theme.HARM by type.
-- The debuff type is read from the border's atlas, which Blizzard sets in the button's Update, never from the aura.
-- Edit Mode fills rows with samples without Update, so rows are repainted after UpdateAuraButtons while it is open.
-- Target/focus: the container's methods can't be hooked and its auras can't be read. New buttons are found
-- after AnchorAuraContainer; Blizzard colors the dispel border itself (AuraUtil.SetAuraBorderColor).
-- Nothing is drawn on the rows themselves: they measure their buttons to lay out.

local ADDON, ns = ...
local UI, Skin, Theme = Shy.UI, Shy.Skin, Shy.Theme
local C = Skin.colors

local MARK = 13            -- dispel type icon size on a 30 px aura
local HARM_LIGHT = 0.9     -- alpha of the glow inside a debuff's frame
local FOLD = { 5, 0, 0, 0 }   -- plate inset on the 15 x 30 collapse button: { left, top, right, bottom }

local hooked = {}       -- buttons with an Update hook
local tiles = {}        -- player aura button -> its slot
local marks = {}        -- ... -> its dispel type icon
local lights = {}       -- ... -> its debuff glow
local borders           -- border atlas -> { kind =, icon = }
local arrow             -- our keyed plate on the collapse button (kit:Key's set: :Turn turns its glyph)
local dressed = {}      -- target and focus buttons skinned since the last restore
local refused = setmetatable({}, { __mode = "k" })   -- ... and those that errored
local apart = setmetatable({}, { __mode = "k" })     -- ... those whose dispel border is the slot's mark -> the slot
local bared = setmetatable({}, { __mode = "k" })     -- ... -> the finish their slot was last bared for
local finish = 0                                     -- the slots' finishes so far
local told = false

-- The aura container's refusals can't be predicted from its source: catch them, report once.
local function Try(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok and not told then
		told = true
		geterrorhandler()(err)
	end
	return ok
end

-- The player's rows

local function Buttons()
	local list = {}
	local function Add(frames)
		for _, frame in ipairs(frames) do
			-- Private aura anchors are drawn by the game.
			if not frame.isAuraAnchor then list[#list + 1] = frame end
		end
	end
	local folded = BuffFrame.ConsolidatedBuffs
	Add(BuffFrame.auraFrames)
	Add(DebuffFrame.auraFrames)
	Add(ExternalDefensivesFrame.auraFrames)
	Add({ folded, DeadlyDebuffFrame.Debuff })
	Add(folded.Tooltip.Auras.auraFrames)
	return list
end

-- Durations carry a localized letter ("5 m"), so they need a font family.
local function TimeFont(fontString)
	local _, size = fontString:GetFont()
	return UI.NameFont(math.floor(size + 0.5), "OUTLINE")
end

local function Reading(border)
	local atlas = border:GetAtlas()
	if issecretvalue(atlas) or type(atlas) ~= "string" then return nil end
	return borders[atlas:lower()]
end

local function ShowMark(kit, button, atlas)
	local mark = marks[button]
	if not atlas then
		if mark then mark:Hide() end
		return
	end
	mark = ns.Own(kit, button, "dispel", function(owner)
		local t = owner:CreateTexture(nil, "OVERLAY", nil, 2)
		t:SetSize(MARK, MARK)
		t:SetPoint("CENTER", owner.Icon, "BOTTOMLEFT", 3, 3)
		return t
	end)
	marks[button] = mark
	mark:SetAtlas(atlas)
end

local function ShowLight(kit, button, r, g, b)
	local light = lights[button]
	if not r then
		if light then light:Hide() end
		return
	end
	light = ns.Own(kit, button, "harm", function(owner)
		local t = owner:CreateTexture(nil, "ARTWORK", nil, 6)
		Shy.Slot.Follow(t, "glow", owner.Icon)
		t:SetAlpha(HARM_LIGHT)
		return t
	end)
	lights[button] = light
	light:SetVertexColor(r, g, b)
end

local function ShowKind(kit, button)
	local tile = tiles[button]
	if not tile then return end
	local kind = button.auraType
	local known, mark, harm = true, nil, false
	local r, g, b   -- nil for a buff: plain steel
	if kind == "TempEnchant" then
		r, g, b = C.on[1], C.on[2], C.on[3]
	elseif kind == "Debuff" or kind == "DeadlyDebuff" then
		local says = Reading(button.DebuffBorder)
		if says then
			r, g, b = Theme.Harm(says.kind)
			mark, harm = says.icon, true
		else
			known = false
		end
	end
	kit:Fade(button.DebuffBorder, known and 0 or 1)
	tile:Bare(not known)
	tile:Mark(r, g, b)
	if harm then ShowLight(kit, button, r, g, b) else ShowLight(kit, button) end
	ShowMark(kit, button, mark)
end

local function PaintButton(m, kit, button)
	Shy.Scriptless(button)
	if not hooked[button] then
		hooked[button] = true
		hooksecurefunc(button, "Update", function(self)
			if m.on then ShowKind(m.kit, self) end
		end)
	end
	-- The button is taller than its icon: the duration is under it.
	tiles[button] = kit:Tile(button, { to = button.Icon, icon = button.Icon })
	kit:Hide(button.TempEnchantBorder)
	ns.Number(kit, button.Count)
	-- In Traditional Chinese Blizzard resets the duration font every frame (BuffFrame.lua OnUpdate): leave it.
	if not SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD then
		kit:FontObject(button.Duration, TimeFont(button.Duration))
	end
	kit:Text(button.Duration, UI.colors.text)
	ShowKind(kit, button)
end

-- Blizzard's arrow points right at rotation 0; our caret points down.
local function TurnArrow(button)
	local turned = button:GetNormalTexture():GetRotation()
	if arrow and not issecretvalue(turned) then arrow:Turn(turned + math.pi / 2) end
end

local function PaintArrow(kit, button)
	kit:Hide(button:GetNormalTexture())
	kit:Hide(button:GetPushedTexture())
	kit:Hide(button:GetHighlightTexture())
	arrow = kit:Key(button, { inset = FOLD, icon = Skin.GLYPH.caret, iconSize = 9 })
	TurnArrow(button)
end

-- Under the target and focus

local function Allowed(button)
	if issecretvalue(button) or dressed[button] or refused[button] then return false end
	local forbidden = button:IsForbidden()
	if issecretvalue(forbidden) or forbidden then return false end
	return button.GetCount ~= nil   -- only aura buttons
end

-- 17 or 21 px buttons. A debuff's dispel border, which Blizzard colors, becomes the slot's colored
-- piece; where that piece is the frame itself, the slot's steel frame is hidden.
local function DressUnitAura(kit, button)
	Shy.Scriptless(button)
	local cd = button:GetCooldown()
	if cd then Shy.Scriptless(cd) end
	ns.Number(kit, button:GetCount())
	local tile = kit:Tile(button, { x = -1, y = -1, well = false, hover = false, icon = button:GetIcon() })
	if button.GetDispelBorder then
		kit:Piece(button:GetDispelBorder(), "mark")
		tile:Bare(not Shy.Slot.MarkApart())
		apart[button], bared[button] = tile, finish
	end
	kit:Swipe(cd)
end

-- A new finish: a dispel border's slot goes bare or not, as the finish says (Shy.Slot.MarkApart). Those in sight now;
-- the rest as a target or focus is taken, or their row is laid out again, whichever is first.
local stale = false   -- some wait for the finish
local function Bare(button)
	local tile = apart[button]
	bared[button] = finish
	Try(tile.Bare, tile, not Shy.Slot.MarkApart())
end

local function Catch(seenOnly)
	stale = false
	for button in pairs(apart) do
		if dressed[button] and bared[button] ~= finish then
			local seen = true
			if seenOnly then
				seen = button:IsVisible()
				seen = issecretvalue(seen) or seen
			end
			if seen then Bare(button) else stale = true end
		end
	end
end

local function Refinished()
	finish = finish + 1
	Catch(true)
end

local function DressUnitAuras(kit, frame)
	for _, button in ipairs({ frame:GetAuraContainer():GetChildren() }) do
		if not issecretvalue(button) and dressed[button] and apart[button] and bared[button] ~= finish then Bare(button) end
		if Allowed(button) then
			if Try(DressUnitAura, kit, button) then
				dressed[button] = true
			else
				refused[button] = true
			end
		end
	end
end

local function PaintUnitAuras(kit, frame)
	Try(DressUnitAuras, kit, frame)
end

ns.Module({
	id = "auras",
	title = "Buffs and debuffs",
	desc = "The game's buff and debuff icons wear your icon frames. A debuff's frame is the color of its type.",
	group = "screen",
	words = "auras target focus",
	shown = function() return ns.Theirs(BuffFrame, DebuffFrame, TargetFrame, FocusFrame) end,
	-- (A debuff's frame under the target goes bare or not by the finish, Shy.Slot.MarkApart: the rest of each slot
	-- dresses itself.)
	slotStyle = Refinished,

	Hook = function(m)
		for _, frame in ipairs({ BuffFrame, DebuffFrame, ExternalDefensivesFrame, DeadlyDebuffFrame, BuffFrame.CollapseAndExpandButton }) do
			if frame then Shy.Scriptless(frame) end
		end
		borders = {}
		for kind, info in pairs(AuraUtil.GetDebuffDisplayInfoTable()) do
			borders[info.basicAtlas:lower()] = { kind = kind }
			if info.dispelAtlas then
				borders[info.dispelAtlas:lower()] = { kind = kind, icon = info.dispelIconAtlas }
			end
		end
		-- Edit Mode's samples skip Update and reset the duration font.
		for _, frame in ipairs({ BuffFrame, DebuffFrame, ExternalDefensivesFrame }) do
			hooksecurefunc(frame, "UpdateAuraButtons", function(self)
				if not (m.on and self.hasInitializedForEditMode) then return end
				for _, button in ipairs(self.auraFrames) do
					if not button.isAuraAnchor then PaintButton(m, m.kit, button) end
				end
			end)
		end
		hooksecurefunc(BuffFrame.CollapseAndExpandButton, "UpdateOrientation", function(self)
			if m.on then TurnArrow(self) end
		end)
		for _, frame in ipairs({ TargetFrame, FocusFrame }) do
			hooksecurefunc(frame, "AnchorAuraContainer", function(self)
				if m.on then PaintUnitAuras(m.kit, self) end
			end)
		end
		-- A target or focus taken: debuffs that missed a new finish out of sight take it now, before the frame is drawn.
		local taken = CreateFrame("Frame")
		taken:RegisterEvent("PLAYER_TARGET_CHANGED")
		taken:RegisterEvent("PLAYER_FOCUS_CHANGED")
		taken:SetScript("OnEvent", Shy.Clocked("skin: a target's auras take the slots' finish", function()
			if m.on and stale then Catch(false) end
		end))
	end,

	-- A new theme: a buff's and debuff's colors and the time's face and ink. The slots, the dispel borders and the
	-- fold's key follow it on their own.
	Recolor = function(_, kit)
		for button in pairs(tiles) do
			ShowKind(kit, button)
			if not SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD then
				kit:FontObject(button.Duration, TimeFont(button.Duration))
			end
			kit:Text(button.Duration, UI.colors.text)
		end
	end,

	Paint = function(m, kit)
		for _, button in ipairs(Buttons()) do PaintButton(m, kit, button) end
		PaintArrow(kit, BuffFrame.CollapseAndExpandButton)
		PaintUnitAuras(kit, TargetFrame)
		PaintUnitAuras(kit, FocusFrame)
	end,

	-- After a restore the target and focus buttons need skinning again.
	Clear = function()
		wipe(dressed)
	end,
})
