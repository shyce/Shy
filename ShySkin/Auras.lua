-- The game's buff and debuff icons: your own rows (Blizzard_BuffFrame) and the ones under the target and focus frames
-- (Blizzard_AuraContainer). Debuff colors come from Shy.Theme.HARM.
--
-- Your rows: auras can be secret, so we read a debuff's type from its border's atlas, which Blizzard sets in the
-- button's Update. Edit Mode's example auras don't go through Update. We repaint after UpdateAuraButtons for those.
-- Target and focus: we can't hook the container or read its auras. We look for new buttons after AnchorAuraContainer,
-- and Blizzard colors the dispel border.

local ADDON, ns = ...
local UI, Skin, Theme = Shy.UI, Shy.Skin, Shy.Theme
local C = Skin.colors

local MARK = 13            -- size of the dispel type icon, on a 30 px aura
local HARM_LIGHT = 0.9     -- alpha of the glow inside a debuff's frame
local FOLD = { 5, 0, 0, 0 }   -- insets of our button on the 15 x 30 collapse button: { left, top, right, bottom }

-- Your own auras
local hooked = {}
local tiles = {}        -- button -> its slot
local marks = {}        -- button -> its dispel type icon
local lights = {}       -- button -> its debuff glow
local borders           -- border atlas, lower case -> { kind = "Magic", icon = dispel type atlas or nil }
local arrow             -- our button on the collapse button, from kit:Key

-- The target's and focus's
local dressed = {}      -- button -> true once painted, until Clear
local refused = setmetatable({}, { __mode = "k" })   -- buttons that errored; not tried again
local apart = setmetatable({}, { __mode = "k" })     -- debuff button -> its slot
local bared = setmetatable({}, { __mode = "k" })     -- debuff button -> the `finish` its slot is up to date with
local finish = 0                                     -- goes up by one on every change of slot style
local told = false

-- The game can refuse calls on the aura container's buttons, and its source doesn't show when. We report the first.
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
			-- The game draws private auras itself.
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

-- NameFont because the time has a localized letter ("5 m").
local function TimeFont(fontString)
	local _, size = fontString:GetFont()
	return UI.NameFont(math.floor(size + 0.5), "OUTLINE")
end

-- Returns an entry of `borders`, or nil when the atlas is secret or unknown. Then Blizzard's border stays.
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
	local r, g, b   -- nil for a buff, which gets the plain frame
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
	-- The button also covers the duration under its icon.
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

-- At rotation 0 Blizzard's arrow points right and ours points down.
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

-- The buttons are 17 or 21 px. A debuff's dispel border gets our slot art and keeps Blizzard's color. In most slot
-- styles that art is a frame, so the slot's plain frame is hidden (Shy.Slot.MarkApart is false).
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

-- After a change of slot style, a debuff's slot may need to show or hide its plain frame. Visible buttons are updated
-- right away. The others wait for a new target or focus, or for the next AnchorAuraContainer.
local stale = false   -- true while some buttons wait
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
	desc = "The game's buff and debuff icons get your icon frames. A debuff's frame is the color of its type.",
	group = "screen",
	words = "auras target focus",
	shown = function() return ns.Theirs(BuffFrame, DebuffFrame, TargetFrame, FocusFrame) end,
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
		-- Edit Mode's examples also reset the duration font.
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
		local taken = CreateFrame("Frame")
		taken:RegisterEvent("PLAYER_TARGET_CHANGED")
		taken:RegisterEvent("PLAYER_FOCUS_CHANGED")
		taken:SetScript("OnEvent", Shy.Clocked("skin: a target's auras take the slots' finish", function()
			if m.on and stale then Catch(false) end
		end))
	end,

	-- The slots, dispel borders and collapse button update by themselves.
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

	-- Clear undid the target and focus buttons too, so paint them again next time.
	Clear = function()
		wipe(dressed)
	end,
})
