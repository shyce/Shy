-- The game's stance, pet and possess bars, and the extra action button. Its action bars aren't touched: ShyBars has
-- those.
--
-- Never put a script on a button, its container or its bar. The game then refuses to show or hide them in combat.
-- Hidden buttons are painted later, from post-hooks on the game's updates (see Catch).
-- Don't draw on a bar either. Bars size themselves around every region on them.
-- Painting only touches regions, so all of it is safe in combat.
--
-- The key shown is our text (Kit:KeyLabel), because the game's is cut short.

local ADDON, ns = ...
local C = Shy.Skin.colors
local BT = Shy.Skin.BUTTON

local bars
local ours = {}      -- set of every button here, the extra one too
local slim = false   -- thinner slot frames, used on the game's screen layouts

local function Slim() return not Shy.Console.Active() end
local function Rim() return slim and BT.slim or BT.rim end
-- Reused for every button. kit:Tile and ns.Gloss don't keep the table.
-- `row`: with the game's button art, use the art of a bar that has no background.
local TILED, GLOSSED, LOST = { button = true }, { alpha = BT.gloss }, { color = BT.lost }
local function Tiled(button)
	TILED.icon, TILED.slim, TILED.row = button.icon, slim, slim
	return TILED
end
local function Glossed()
	local rim = Rim()
	GLOSSED.x, GLOSSED.y = rim, rim
	return GLOSSED
end

local petButtons   -- pet button -> its pet action slot
local function IsPet(button)
	if not petButtons and PetActionBar then
		petButtons = {}
		for _, b in ipairs(PetActionBar.actionButtons) do petButtons[b] = b:GetID() end
	end
	return petButtons ~= nil and petButtons[button] ~= nil
end

local commands, clicks = {}, {}   -- button -> its binding command, and its click binding's
-- Returns the key bound to the button's command, or else to a click on it.
local function Binding(button)
	local command = button.bindingAction or button.commandName or commands[button]
	if not command and IsPet(button) then
		command = "BONUSACTIONBUTTON" .. button:GetID()
		commands[button] = command
	end
	local key = command and GetBindingKey(command)
	if not key then
		local click = clicks[button]
		if click == nil then
			local name = button:GetName()
			click = name and ("CLICK " .. name .. ":LeftButton") or false
			clicks[button] = click
		end
		if click then key = GetBindingKey(click) end
	end
	return key
end

-- By button:
--   keys     the text of its key label, or nil
--   far      true out of range, false in range, nil when the action has no range
--   labels   the key label
--   bound    the key the label was made from, or false
--   fills    whether its slot had something in it when last painted
--   dressed  true once painted
--   flashes  true once its attack blink is painted
-- waits: bar -> true while it still has hidden buttons to paint
local keys, far, labels, bound, fills = {}, {}, {}, {}, {}
local dressed, flashes, waits = {}, {}, {}

local function KeyInk(label, button)
	if far[button] then return label:SetTextColor(RED_FONT_COLOR:GetRGB()) end
	local c = C.text
	label:SetTextColor(c[1], c[2], c[3])
end

-- With no key bound, shows a dot while the action has a range, as the game does.
local function PaintKey(m, kit, button)
	kit:Hide(button.HotKey)
	local key = m.opt.hotkeys and Binding(button) or nil
	bound[button] = key or false
	local caption = Shy.Skin.KeyCaption(key)
	keys[button] = caption
	local text = caption
	-- U+2022, because the game's RANGE_INDICATOR (U+25CF) is missing from BarlowCondensed-Bold.
	if not caption and m.opt.hotkeys and far[button] ~= nil then text = "\226\128\162" end
	local label = kit:KeyLabel(button, text)
	labels[button] = label
	KeyInk(label, button)
	return label
end

-- True when we can't tell: a secret action, or a stance or possess button (no `action`).
local function Filled(button)
	if IsPet(button) then
		local _, texture = GetPetActionInfo(petButtons[button])
		if issecretvalue(texture) then return true end
		return texture ~= nil
	end
	local action = button.action
	if action == nil or issecretvalue(action) then return true end
	local has = C_ActionBar.HasAction(action)
	if issecretvalue(has) then return true end
	return has and true or false
end

local function PaintFill(m, kit, button)
	local tile = kit:Tile(button, Tiled(button))
	local filled = Filled(button)
	fills[button] = filled
	tile:Empty(not filled)
	-- An empty slot keeps its key, so you know what it would be on.
	PaintKey(m, kit, button):SetAlpha(filled and 1 or BT.keyEmpty)
	return tile
end

-- Gives one of Blizzard's state textures the slot's light. `piece`: "pushed", "checked" or "flash".
local function Light(kit, texture, button, color, piece)
	kit:Piece(texture, piece, button, { color = color, blend = "BLEND" })
end

-- The game's button art has round corners, so it needs a mask on the icon. Our slots are square and have none. The game's
-- mask is made for its bars' sizes, so this one follows the slot. tile: the button's slot, or nil to remove the mask.
local masks, masked, tiles = {}, {}, {}   -- by button: its mask, whether it's on the icon, and its slot
local function Round(button, tile)
	local on = tile ~= nil and tile:GameArt() ~= nil
	if (masked[button] or false) == on then return end
	masked[button] = on
	local mask = masks[button]
	if on and not mask then
		mask = button:CreateMaskTexture()
		masks[button] = mask
		Shy.Slot.Follow(mask, "iconMask", button)
	end
	if on then button.icon:AddMaskTexture(mask) else button.icon:RemoveMaskTexture(mask) end
end

local function PaintButton(m, kit, button)
	kit:Hide(button.NormalTexture)
	kit:Hide(button.SlotBackground)
	kit:Hide(button.SlotArt)
	kit:Hide(button.HighlightTexture)
	kit:Unmask(button.icon, button.IconMask)
	kit:Crop(button.icon, BT.crop, 1 - BT.crop, BT.crop, 1 - BT.crop)
	tiles[button] = PaintFill(m, kit, button)
	Round(button, tiles[button])
	if m.opt.gloss then ns.Gloss(kit, button, Glossed()) end
	kit:Swipe(button.cooldown)
	kit:Swipe(button.lossOfControlCooldown, LOST)
	Light(kit, button.PushedTexture, button, C.lit, "pushed")
	Light(kit, button.CheckedTexture, button, C.on, "checked")
	-- The blink while your pet attacks. Most buttons never blink, so it's painted at the first StartFlash (see Hook).
	if flashes[button] or not button.StartFlash or button.flashing == 1 or button.flashing == true then
		flashes[button] = true
		Light(kit, button.Flash, button, Shy.UI.colors.bad, "flash")
	end
	ns.Number(kit, button.Count)
	dressed[button] = true
end

-- The extra action button, which some fights and quests give you. The big art around it (button.style) isn't ours to
-- touch here.
local function PaintExtra(m, kit)
	local button = ExtraActionButton1
	kit:Hide(button.HighlightTexture)
	kit:Unmask(button.icon, button.IconMask)
	kit:Crop(button.icon, BT.crop, 1 - BT.crop, BT.crop, 1 - BT.crop)
	tiles[button] = kit:Tile(button, Tiled(button))
	Round(button, tiles[button])
	if m.opt.gloss then ns.Gloss(kit, button, Glossed()) end
	kit:Swipe(button.cooldown)
	kit:Swipe(button.lossOfControlCooldown, LOST)
	Light(kit, button.PushedTexture, button, C.lit, "pushed")
	ns.Number(kit, button.Count)
	PaintKey(m, kit, button)
	dressed[button] = true
end

-- The slots and fonts follow a new theme by themselves.
local function RecolorButton(kit, button)
	if not dressed[button] then return end
	Round(button, tiles[button])
	kit:Tint(button.PushedTexture, C.lit, true)
	if button ~= ExtraActionButton1 then kit:Tint(button.CheckedTexture, C.on, true) end
	if flashes[button] then kit:Tint(button.Flash, Shy.UI.colors.bad, true) end
	local label = labels[button]
	if label then KeyInk(label, button) end
end

-- A secret answer counts as visible.
local function Seen(frame)
	local v = frame:IsVisible()
	return issecretvalue(v) or v == true
end

-- The game hides a pet button without an action and has no option to show it. So each empty place gets an empty slot with
-- its key, on a frame in the button's container. It's shown while the button is hidden.
-- Each is made the first time it shows. UpdateShownButtons can run on every hover, so ShowBlanks only does something when
-- `changed` is set.
local blanks = {}      -- pet button -> its frame
local hidden = {}      -- pet button -> true while the game hides it
local changed = true   -- a button was shown or hidden since the last ShowBlanks
local function PaintBlank(m, kit, button)
	local blank = blanks[button]
	kit:Tile(blank, Tiled(blank)):Empty(true)
	if m.opt.gloss then ns.Gloss(kit, blank, Glossed()) end
	local label = kit:KeyLabel(blank, m.opt.hotkeys and Shy.Skin.KeyCaption(Binding(button)) or nil)
	KeyInk(label, blank)
	label:SetAlpha(BT.keyEmpty)
end
local function PaintBlanks(m, kit)
	for button in pairs(blanks) do PaintBlank(m, kit, button) end
end
local function ShowBlanks(m)
	if not changed or (m.on and not Seen(PetActionBar)) then return end
	changed = false
	for _, button in ipairs(PetActionBar.actionButtons) do
		local blank, show = blanks[button], m.on and hidden[button] == true
		if show and not blank then
			blank = CreateFrame("Frame", nil, button.container)
			blank:EnableMouse(false)
			blank:SetPoint("CENTER")
			blank:SetSize(button:GetSize())
			blanks[button] = blank
			PaintBlank(m, m.kit, button)
		end
		if blank then blank:SetShown(show) end
	end
end
-- A post-hook on the button's SetShown.
local function NoteHidden(button, shown)
	if issecretvalue(shown) then return end
	local now = not shown
	if hidden[button] == now then return end
	hidden[button], changed = now, true
end

-- Paints the bar's visible buttons. Hidden ones wait for the game's next UpdateShownButtons, which runs when you learn
-- a form or call a pet.
local function Catch(m, bar)
	local left = false
	for _, button in ipairs(bar.actionButtons) do
		if not dressed[button] then
			if Seen(button) then PaintButton(m, m.kit, button) else left = true end
		end
	end
	waits[bar] = left
end

-- Switches every button between the slim and the full frame, after a change of screen layout.
local function Thin(m)
	if not m.on or Slim() == slim then return end
	slim = not slim
	local kit = m.kit
	for button in pairs(dressed) do
		kit:Tile(button, Tiled(button))
		if m.opt.gloss then ns.Gloss(kit, button, Glossed()) end
	end
	PaintBlanks(m, kit)
end

local function WatchLayout(m)
	local function Later() C_Timer.After(0, function() Thin(m) end) end
	local events = CreateFrame("Frame")
	events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	events:SetScript("OnEvent", Later)
	Shy:On("SHY_CONSOLE", function() Thin(m) end)
	-- Our layouts need ShyDock, which may have been turned on or off.
	Shy:On("SHY_SLEPT", Later)
	Shy:On("SHY_JOINED", Later)
end

ns.Module({
	id = "bars",
	title = "Stance and pet bars",
	desc = "Your stance, pet and possess buttons get your icon frames. Empty ones go dim but keep their key.",
	group = "screen",
	-- No keepsGameArt: the slot has a style that uses the game's button art.
	words = "buttons hotkeys keybinds stance pet possess extra",
	options = {
		{ key = "gloss", label = "Glossy buttons", default = true,
			desc = "A soft highlight runs across the top of each button." },
		{ key = "hotkeys", label = "Key bindings", default = true,
			desc = "Each button shows its key. Without it, the red out-of-range mark goes too." },
	},

	Hook = function(m)
		-- Settings from when this part had the action bars too.
		local saved = ns.T.db.options.bars
		if type(saved) == "table" then saved.endCaps, saved.fit, saved.macros = nil, nil, nil end
		bars = { StanceBar, PetActionBar, PossessActionBar }
		for _, bar in ipairs(bars) do
			for _, button in ipairs(bar.actionButtons) do ours[button] = true end
		end
		ours[ExtraActionButton1] = true
		local binds = CreateFrame("Frame")
		binds:RegisterEvent("UPDATE_BINDINGS")
		binds:SetScript("OnEvent", function()
			if not m.on then return end
			for button in pairs(dressed) do
				local key = m.opt.hotkeys and Binding(button) or false
				if key ~= bound[button] then PaintKey(m, m.kit, button) end
			end
			PaintBlanks(m, m.kit)
		end)
		-- The game colors its hidden key here, so ours has to copy that. It runs for every action button: keep it cheap.
		hooksecurefunc("ActionButton_UpdateRangeIndicator", function(button, checksRange, inRange)
			if not (m.on and ours[button]) or issecretvalue(checksRange) or issecretvalue(inRange) then return end
			local was = far[button]
			if checksRange then far[button] = not inRange else far[button] = nil end
			if far[button] == was or not dressed[button] then return end
			if keys[button] then
				KeyInk(m.kit:KeyLabel(button, keys[button]), button)
			else
				PaintKey(m, m.kit, button)
			end
		end)
		for _, bar in ipairs(bars) do
			-- Edit Mode can turn the bar's art on or off, and Blizzard then sets it on every button.
			for _, button in ipairs(bar.actionButtons) do
				hooksecurefunc(button, "UpdateButtonArt", function(self)
					if m.on and dressed[self] then PaintButton(m, m.kit, self) end
				end)
				-- StartFlash runs before the blink shows.
				if button.StartFlash then
					hooksecurefunc(button, "StartFlash", function(self)
						if flashes[self] or not (m.on and dressed[self]) then return end
						flashes[self] = true
						Light(m.kit, self.Flash, self, Shy.UI.colors.bad, "flash")
					end)
				end
			end
			hooksecurefunc(bar, "UpdateSystemSettingIconSize", function(self)
				if not m.on then return end
				Shy.Skin.Reword()   -- sizes the key text for the new scale
				for _, button in ipairs(self.actionButtons) do
					if dressed[button] then PaintFill(m, m.kit, button) end
				end
				if self == PetActionBar then PaintBlanks(m, m.kit) end
			end)
			if bar == PetActionBar then
				for _, button in ipairs(bar.actionButtons) do
					NoteHidden(button, button:IsShown())
					hooksecurefunc(button, "SetShown", NoteHidden)
				end
			end
			-- This can run on every hover: keep it cheap.
			hooksecurefunc(bar, "UpdateShownButtons", function(self)
				if not m.on then return end
				if waits[self] then Catch(m, self) end
				if self == PetActionBar then ShowBlanks(m) end
			end)
		end
		WatchLayout(m)
		-- These come in bursts, so check the slots once, on the next frame.
		local slots = CreateFrame("Frame")
		for _, event in ipairs({ "ACTIONBAR_SLOT_CHANGED", "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM",
			"UPDATE_VEHICLE_ACTIONBAR", "UPDATE_OVERRIDE_ACTIONBAR", "PLAYER_ENTERING_WORLD", "PET_BAR_UPDATE",
			"UNIT_PET" }) do
			slots:RegisterEvent(event)
		end
		Shy.Entered(slots)
		local pending
		local function Refill()
			pending = nil
			if not m.on then return end
			for button in pairs(dressed) do
				if button ~= ExtraActionButton1 and Filled(button) ~= fills[button] then PaintFill(m, m.kit, button) end
			end
		end
		slots:SetScript("OnEvent", function()
			if pending or not m.on then return end
			pending = true
			C_Timer.After(0, Refill)
		end)
	end,

	-- Painting again restores the hidden buttons, so `dressed` starts empty and Catch paints them when they show.
	-- The extra button is painted even while hidden.
	Paint = function(m, kit)
		slim = Slim()
		wipe(dressed)
		for _, bar in ipairs(bars) do Catch(m, bar) end
		PaintBlanks(m, kit)
		changed = true
		ShowBlanks(m)
		PaintExtra(m, kit)
	end,

	Recolor = function(m, kit)
		for button in pairs(dressed) do RecolorButton(kit, button) end
	end,

	slotStyle = function()
		for button in pairs(dressed) do Round(button, tiles[button]) end
	end,

	Clear = function(m)
		if not m.on then
			for button in pairs(dressed) do Round(button, nil) end
			wipe(dressed)
			wipe(flashes)
			wipe(waits)
			changed = true
			ShowBlanks(m)
		end
	end,
})
