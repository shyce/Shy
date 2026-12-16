-- The game's bars ShyBars doesn't stand in for yet: stance, pet and possess, and the extra ability's button, each
-- button a slot (kit:Tile). The action bars are ShyBars', or the game's as it ships.
-- Nothing is drawn on a bar itself: bars measure every region on them to size themselves.
-- A button's states each keep to a channel of their own: pressed and on are the slot's light; your pet's attack blink
-- is the same light in red; a cooldown is the slot's sweep; out of range is the key in the game's red; a proc is the
-- Proc glow part's.
-- A button's key is words of ours (Kit:KeyLabel) over the game's own, put away: the game's cuts it short in a box of
-- its own size. A button with no key shows the game's range dot.
-- No script of ours goes on a button, its holder or its bar: the game refuses to show or hide its own secure frame in a
-- fight while it carries one. A button out of sight is dressed from post-hooks on the game's own updates instead.

local ADDON, ns = ...
local C = Shy.Skin.colors
local BT = Shy.Skin.BUTTON

local bars
local ours = {}      -- every button of those bars, and the extra one
local slim = false   -- the frames worn: slim while a layout of the game's is in use

local function Slim() return not Shy.Console.Active() end
local function Rim() return slim and BT.slim or BT.rim end
-- (One table for every button's slot and gloss: neither keeps it.)
-- Each button wears the finish every button on the screen wears (Shy.Slot's buttons), as ShyBars' bars do: on the
-- game's layouts a bar with no bar art, so the game's add-row art where it wears the game's; elsewhere the main bar's.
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

-- The command a button's key is bound to: a stance or bar button's, a pet button's; else a click binding on the
-- button by name.
local petButtons   -- a pet button -> its id (its pet action slot), read once
local function IsPet(button)
	if not petButtons and PetActionBar then
		petButtons = {}
		for _, b in ipairs(PetActionBar.actionButtons) do petButtons[b] = b:GetID() end
	end
	return petButtons ~= nil and petButtons[button] ~= nil
end

-- (The commands are made once a button: a pet button's and a click binding's.)
local commands, clicks = {}, {}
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

-- What each button's key label says (nil: no key), whether its action is out of range, and the label itself. bound:
-- the key its label was made from (false: none). fills: whether its slot was filled when last dressed.
local keys, far, labels, bound, fills = {}, {}, {}, {}, {}
-- The buttons dressed: one out of sight (its bar switched off, no pet, an empty slot the game hides, a stance you
-- don't have) is dressed as the game shows it (Catch). The buttons whose blink is dressed: as the game first starts
-- it, or with the button when it blinks already. The bars with a button still waiting.
local dressed, flashes, waits = {}, {}, {}

-- The key's ink: the theme's text, the game's red out of range.
local function KeyInk(label, button)
	if far[button] then return label:SetTextColor(RED_FONT_COLOR:GetRGB()) end
	local c = C.text
	label:SetTextColor(c[1], c[2], c[3])
end

-- A button's key at its top right. With no key, the game's range dot while its action checks range.
local function PaintKey(m, kit, button)
	kit:Hide(button.HotKey)
	local key = m.opt.hotkeys and Binding(button) or nil
	bound[button] = key or false
	local caption = Shy.Skin.KeyCaption(key)
	keys[button] = caption
	local text = caption
	-- RANGE_INDICATOR (U+25CF) is missing from BarlowCondensed-Bold; U+2022 (•) is present.
	if not caption and m.opt.hotkeys and far[button] ~= nil then text = "\226\128\162" end
	local label = kit:KeyLabel(button, text)
	labels[button] = label
	KeyInk(label, button)
	return label
end

-- A secret action counts as filled. A pet button is filled while its slot holds a pet action (it has no `action`:
-- its slot is its id); an empty one shows its well and its key.
local function Filled(button)
	if IsPet(button) then
		local _, texture = GetPetActionInfo(petButtons[button])
		if issecretvalue(texture) then return true end
		return texture ~= nil
	end
	local action = button.action
	if action == nil or issecretvalue(action) then return true end
	local has = HasAction(action)
	if issecretvalue(has) then return true end
	return has and true or false
end

-- Touches only our own regions, so it is safe in combat.
local function PaintFill(m, kit, button)
	local tile = kit:Tile(button, Tiled(button))
	local filled = Filled(button)
	fills[button] = filled
	tile:Empty(not filled)
	-- (An empty slot keeps its key, dim: the keys say which key presses a button you could fill.)
	PaintKey(m, kit, button):SetAlpha(filled and 1 or BT.keyEmpty)
	return tile
end

-- A button's light as ShyBars lays its own: the slot's light it follows ("pushed", "checked", "flash"), the game's
-- own where the slot wears the game's button art.
local function Light(kit, texture, button, color, piece)
	kit:Piece(texture, piece, button, { color = color, blend = "BLEND" })
end

local function PaintButton(m, kit, button)
	kit:Hide(button.NormalTexture)
	kit:Hide(button.SlotBackground)
	kit:Hide(button.SlotArt)
	kit:Hide(button.HighlightTexture)
	kit:Unmask(button.icon, button.IconMask)
	kit:Crop(button.icon, BT.crop, 1 - BT.crop, BT.crop, 1 - BT.crop)
	PaintFill(m, kit, button)
	if m.opt.gloss then ns.Gloss(kit, button, Glossed()) end
	kit:Swipe(button.cooldown)
	kit:Swipe(button.lossOfControlCooldown, LOST)
	Light(kit, button.PushedTexture, button, C.lit, "pushed")
	Light(kit, button.CheckedTexture, button, C.on, "checked")
	-- The game's blink while your pet attacks: drawn for the game's own button, a square over our frame. In the slot's
	-- shape instead; the game still shows and hides it. It waits for the game to start one (StartFlash, before it shows).
	if flashes[button] or not button.StartFlash or button.flashing == 1 or button.flashing == true then
		flashes[button] = true
		Light(kit, button.Flash, button, Shy.UI.colors.bad, "flash")
	end
	ns.Number(kit, button.Count)
	dressed[button] = true
end

-- The extra ability's button (one a fight or a quest hands you) is a slot like the rest. It has no slot
-- art of its own to put away, and the picture the game draws round it is left to whoever seats the button.
local function PaintExtra(m, kit)
	local button = ExtraActionButton1
	kit:Hide(button.HighlightTexture)
	kit:Unmask(button.icon, button.IconMask)
	kit:Crop(button.icon, BT.crop, 1 - BT.crop, BT.crop, 1 - BT.crop)
	kit:Tile(button, Tiled(button))
	if m.opt.gloss then ns.Gloss(kit, button, Glossed()) end
	kit:Swipe(button.cooldown)
	kit:Swipe(button.lossOfControlCooldown, LOST)
	Light(kit, button.PushedTexture, button, C.lit, "pushed")
	ns.Number(kit, button.Count)
	PaintKey(m, kit, button)
	dressed[button] = true
end

-- A new theme: only what wears its colors. The slots, the pieces laid as slot pieces and the words' faces follow it on
-- their own.
local function RecolorButton(kit, button)
	if not dressed[button] then return end
	kit:Tint(button.PushedTexture, C.lit, true)
	if button ~= ExtraActionButton1 then kit:Tint(button.CheckedTexture, C.on, true) end
	if flashes[button] then kit:Tint(button.Flash, Shy.UI.colors.bad, true) end
	local label = labels[button]
	if label then KeyInk(label, button) end
end

-- Whether a button is in sight now; one that can't say is taken to be.
local function Seen(frame)
	local v = frame:IsVisible()
	return issecretvalue(v) or v == true
end

-- A bar's buttons in sight, dressed now; the rest wait for the game to show them. It is asked again as the game
-- decides which of the bar's buttons show (UpdateShownButtons: forms learned, a pet called). A button the game
-- updates as it shows is dressed then (the Update hook). Dressing touches only regions, never the secure button
-- itself, so it is safe in a fight.
local function Catch(m, bar)
	local left = false
	for _, button in ipairs(bar.actionButtons) do
		if not dressed[button] then
			if Seen(button) then PaintButton(m, m.kit, button) else left = true end
		end
	end
	waits[bar] = left
end

-- The layout in use changed, the console's or one of the game's: every button's frame follows, slim or not. Only our
-- own art is touched, so it is safe in a fight.
local function Thin(m)
	if not m.on or Slim() == slim then return end
	slim = not slim
	local kit = m.kit
	for button in pairs(dressed) do
		kit:Tile(button, Tiled(button))
		if m.opt.gloss then ns.Gloss(kit, button, Glossed()) end
	end
end

local function WatchLayout(m)
	local function Later() C_Timer.After(0, function() Thin(m) end) end
	local events = CreateFrame("Frame")
	events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	events:SetScript("OnEvent", Later)
	Shy:On("SHY_CONSOLE", function() Thin(m) end)
	-- (ShyDock turned off or on: the console goes or comes with it.)
	Shy:On("SHY_SLEPT", Later)
	Shy:On("SHY_JOINED", Later)
end

ns.Module({
	id = "bars",
	title = "Stance and pet bars",
	desc = "Your stance, pet and possess buttons wear your icon frames. Empty ones go dim but keep their key.",
	group = "screen",
	-- (In the game's own look too: its buttons then wear the game's own art in its metal through the slot, as every
	-- button of ours does.)
	words = "buttons hotkeys keybinds stance pet possess extra",
	options = {
		{ key = "gloss", label = "Glossy buttons", default = true,
			desc = "A soft highlight runs across the top of each button." },
		{ key = "hotkeys", label = "Key bindings", default = true,
			desc = "Each button shows its key. Without it, the red out-of-range mark goes too." },
	},

	Hook = function(m)
		-- (Gone with the action bars, which are ShyBars' now: the gryphons' steel, the heal fit and macro names.)
		local saved = ns.T.db.options.bars
		if type(saved) == "table" then saved.endCaps, saved.fit, saved.macros = nil, nil, nil end
		bars = { StanceBar, PetActionBar, PossessActionBar }
		for _, bar in ipairs(bars) do
			for _, button in ipairs(bar.actionButtons) do ours[button] = true end
		end
		ours[ExtraActionButton1] = true
		-- A key bound or let go: the labels whose key changed follow.
		local binds = CreateFrame("Frame")
		binds:RegisterEvent("UPDATE_BINDINGS")
		binds:SetScript("OnEvent", function()
			if not m.on then return end
			for button in pairs(dressed) do
				local key = m.opt.hotkeys and Binding(button) or false
				if key ~= bound[button] then PaintKey(m, m.kit, button) end
			end
		end)
		-- In range or out: the game says so to its own key (put away), and ours takes the same ink. (It runs for the
		-- game's action buttons too: one look-up, and they are left alone.)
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
			-- Blizzard reapplies a button's art when Edit Mode switches the bar's art.
			for _, button in ipairs(bar.actionButtons) do
				hooksecurefunc(button, "UpdateButtonArt", function(self)
					if m.on and dressed[self] then PaintButton(m, m.kit, self) end
				end)
				-- The game starts a blink before it shows it: dressed then, the first time.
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
				Shy.Skin.Reword()   -- (the buttons' scale changed: their words are sized again)
				for _, button in ipairs(self.actionButtons) do
					if dressed[button] then PaintFill(m, m.kit, button) end
				end
			end)
			-- (Runs at every hover of a button: one look-up unless a button of the bar waits.)
			hooksecurefunc(bar, "UpdateShownButtons", function(self)
				if m.on and waits[self] then Catch(m, self) end
			end)
		end
		WatchLayout(m)
		-- Slot contents changed: refill once on the next frame, however many events arrive.
		local slots = CreateFrame("Frame")
		for _, event in ipairs({ "ACTIONBAR_SLOT_CHANGED", "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM",
			"UPDATE_VEHICLE_ACTIONBAR", "UPDATE_OVERRIDE_ACTIONBAR", "PLAYER_ENTERING_WORLD", "PET_BAR_UPDATE",
			"UNIT_PET" }) do
			slots:RegisterEvent(event)
		end
		Shy.Entered(slots)
		-- (Only a button whose slot filled or emptied is dressed again: its key changes with the binds alone.)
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

	-- (A button out of sight is dressed as the game shows it: Catch. A paint over itself lets go of what it doesn't
	-- touch again. The extra button is dressed now, shown or not: the game shows it in a fight.)
	Paint = function(m, kit)
		slim = Slim()
		wipe(dressed)
		for _, bar in ipairs(bars) do Catch(m, bar) end
		PaintExtra(m, kit)
	end,

	Recolor = function(m, kit)
		for button in pairs(dressed) do RecolorButton(kit, button) end
	end,

	Clear = function(m)
		if not m.on then
			wipe(dressed)
			wipe(flashes)
			wipe(waits)
		end
	end,
})
