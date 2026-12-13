-- Action bars: main, the seven extras, stance, pet and possess, and the extra ability's button, each
-- button a slot (kit:Tile).
-- Nothing is drawn on a bar itself: bars measure every region on them to size themselves.
-- Gryphons and page arrows are only tinted: a faded button would still take clicks.
-- A button's states each keep to a channel of their own: pressed and on are the slot's light (on is ShyTweaks' gold
-- frame instead while its highlight is on); auto-attack's blink is the same light in red; an equipped item is the
-- slot's frame in the game's green; a cooldown is the slot's sweep; out of range is the key in red (and ShyTweaks'
-- red over the picture); a proc is the Proc glow part's.
-- A button's key and its macro's name are words of ours (Kit:KeyLabel, Kit:NameLabel) over the game's own, put away:
-- the game's cut both short in a box of its own size. The key still goes red out of range, and a button with no key
-- shows the game's range dot.
-- No script of ours goes on a button, its holder or its bar: the game refuses to show or hide its own secure frame in a
-- fight while it carries one. A button out of sight is dressed from post-hooks on the game's own updates instead.

local ADDON, ns = ...
local C = Shy.Skin.colors

-- How far the slot's frame covers the icon, and a slim frame's (Shy.Slot's `slim`). The game's own bar layouts stand
-- buttons 2 apart: there the slots wear their slim frames, so the icons have room. The console's keep theirs.
local RIM = { 3, slim = 2 }
local GLOSS = 0.8    -- gloss alpha
local CROP = 0.08    -- trims the icon's own dark rim
local LOST = { 0.17, 0, 0, 0.64 }   -- loss-of-control swipe color (ActionButtonTemplate.xml)
-- The words on a button: as tall on screen whatever Edit Mode's icon size (it scales the button's holder), between
-- `least` and `most` of the button's own units. A long macro name goes short (Kit:NameLabel), no smaller than `fit`.
local WORDS = {
	key = { size = 11, least = 10, most = 14 },
	name = { size = 9.5, least = 10, most = 13, fit = 7 },
}
local KEY_EMPTY = 0.6   -- an empty button's key: dim, there to say which key presses it

local bars
local slim = false   -- the frames worn: slim while a layout of the game's is in use

local function Slim() return not ns.ConsoleUp() end
local function Rim() return slim and RIM.slim or RIM[1] end
-- (One table for every button's slot and gloss: neither keeps it.)
local TILED, GLOSSED, BLENDED = {}, { alpha = GLOSS }, { blend = "BLEND" }
local function Tiled(button)
	TILED.icon, TILED.slim = button.icon, slim
	return TILED
end
local function Glossed()
	local rim = Rim()
	GLOSSED.x, GLOSSED.y = rim, rim
	return GLOSSED
end

-- Heal fit: a heal's button carries a strip up its right edge, inside the frame, clear of the words on it.
-- Filled from the foot, mint is what of it would land on the friend you'd
-- cast it on (the one under your mouse, else your target, else you), soft red what would be wasted. The heal's
-- size is ShyHots' (the tables with your healing power and talents). What is missing is the game's, heals on
-- their way counted, and goes to the bar unread, so it works in a fight. It shows only while they're hurt.
-- Nothing runs while nothing changes.
local FIT = { width = 3, inset = 2, seam = Shy.UI.SEAM_DARK, track = 0.9, shade = 0.85, shadeWidth = 14, poll = 0.1, art = "Interface\\Buttons\\WHITE8X8" }
local FIT_BARS = { "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight",
	"MultiBar5", "MultiBar6", "MultiBar7" }
local fit = { strips = {}, shown = 0 }   -- button -> its strip; how many show; the unit drawn; a draw waiting

local function Sized(word, button)
	local holder = button.container
	local scale = holder and holder:GetScale() or 1
	if issecretvalue(scale) or scale <= 0 then scale = 1 end
	return math.max(word.least, math.min(word.most, math.floor(word.size / scale + 0.5)))
end

-- The command a button's key is bound to: an action button's own, a stance or bar button's, a pet button's; else a
-- click binding on the button by name.
local petButtons
local function IsPet(button)
	if not petButtons and PetActionBar then
		petButtons = {}
		for _, b in ipairs(PetActionBar.actionButtons) do petButtons[b] = true end
	end
	return petButtons ~= nil and petButtons[button] == true
end

local function Binding(button)
	local command = button.bindingAction or button.commandName
	if not command and IsPet(button) then
		command = "BONUSACTIONBUTTON" .. button:GetID()
	end
	local key = command and GetBindingKey(command)
	local name = not key and button:GetName()
	if name then key = GetBindingKey("CLICK " .. name .. ":LeftButton") end
	return key
end

-- What each button's key label says (nil: no key), whether its action is out of range, and the label itself.
local keys, far, labels = {}, {}, {}
-- The buttons dressed: one out of sight (its bar switched off, no pet, an empty slot the game hides, a stance you
-- don't have) is dressed as the game shows it (Catch). The buttons whose blink is dressed: as the game first starts
-- it, or with the button when it blinks already. And those whose equipped item's mark is: as the game first shows it.
-- The bars with a button still waiting.
local dressed, flashes, bordered, waits = {}, {}, {}, {}

-- The key's ink: the theme's text, the game's red out of range.
local function KeyInk(label, button)
	if far[button] then return label:SetTextColor(RED_FONT_COLOR:GetRGB()) end
	local c = C.text
	label:SetTextColor(c[1], c[2], c[3])
end

-- A button's key at its top right. With no key, the game's range dot while its action checks range (KeyRange).
local function PaintKey(m, kit, button)
	kit:Hide(button.HotKey)
	local caption = m.opt.hotkeys and Shy.Skin.KeyCaption(Binding(button)) or nil
	keys[button] = caption
	local text = caption
	-- RANGE_INDICATOR (U+25CF) is missing from BarlowCondensed-Bold; U+2022 (•) is present.
	if not caption and m.opt.hotkeys and far[button] ~= nil then text = "\226\128\162" end
	local label = kit:KeyLabel(button, text, Sized(WORDS.key, button))
	labels[button] = label
	KeyInk(label, button)
	return label
end

-- A macro's name along its button's foot, whole (Kit:NameLabel). The game's own is put away: read, never shown.
local function PaintName(m, kit, button)
	if not button.Name then return end
	kit:Hide(button.Name)
	local text = m.opt.macros and button.Name:GetText() or nil
	if text ~= nil and not issecretvalue(text) and text == "" then text = nil end
	local word = WORDS.name
	kit:NameLabel(button, text, Sized(word, button), word.fit)
end

-- A secret action counts as filled. A pet button is filled while its slot holds a pet action (it has no `action`:
-- its slot is its id); an empty one shows its well and its key, as an empty action button does.
local function Filled(button)
	if IsPet(button) then
		local _, texture = GetPetActionInfo(button:GetID())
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
	tile:Empty(not filled)
	-- (an empty slot keeps its key, dim, on every bar: the keys say which key presses a button you could fill.)
	PaintKey(m, kit, button):SetAlpha(filled and 1 or KEY_EMPTY)
	PaintName(m, kit, button)
	return tile
end

-- The mark on an item you wear, in the slot's shape: once the game shows it (ActionBarActionButtonMixin:Update).
local function PaintBorder(kit, button)
	local border = button.Border
	if not border then return end
	local shown = border:IsShown()
	if not issecretvalue(shown) and not shown then return end
	kit:Piece(border, "frame", button, BLENDED)
	bordered[button] = true
end

local function PaintButton(m, kit, button)
	kit:Hide(button.NormalTexture)
	kit:Hide(button.SlotBackground)
	kit:Hide(button.SlotArt)
	kit:Hide(button.HighlightTexture)
	kit:Unmask(button.icon, button.IconMask)
	kit:Crop(button.icon, CROP, 1 - CROP, CROP, 1 - CROP)
	local tile = PaintFill(m, kit, button)
	if m.opt.gloss then ns.Gloss(kit, button, Glossed()) end
	kit:Swipe(button.cooldown)
	kit:Swipe(button.lossOfControlCooldown, { color = LOST })
	ns.Lit(kit, button.PushedTexture, button, C.lit)
	ns.Lit(kit, button.CheckedTexture, button, C.on)
	-- The game's blink while you auto-attack or auto-shoot, and its mark on an item you wear: both drawn for the
	-- game's own button, a square over our frame. In the slot's shape instead; the game still shows, hides and
	-- colors them (the mark its green). The blink waits for the game to start one (StartFlash, before it shows), the
	-- mark for the game to show it.
	if flashes[button] or not button.StartFlash or button.flashing == 1 or button.flashing == true then
		flashes[button] = true
		ns.Lit(kit, button.Flash, button, Shy.UI.colors.bad)
	end
	bordered[button] = nil
	PaintBorder(kit, button)
	ns.Number(kit, button.Count)
	dressed[button] = true
end

-- The extra ability's button (one a fight or a quest hands you) is a slot like the rest. It has no slot
-- art of its own to put away, and the picture the game draws round it is left to whoever seats the button.
local function PaintExtra(m, kit)
	local button = ExtraActionButton1
	kit:Hide(button.HighlightTexture)
	kit:Unmask(button.icon, button.IconMask)
	kit:Crop(button.icon, CROP, 1 - CROP, CROP, 1 - CROP)
	local tile = kit:Tile(button, Tiled(button))
	if m.opt.gloss then ns.Gloss(kit, button, Glossed()) end
	kit:Swipe(button.cooldown)
	kit:Swipe(button.lossOfControlCooldown, { color = LOST })
	ns.Lit(kit, button.PushedTexture, button, C.lit)
	ns.Number(kit, button.Count)
	PaintKey(m, kit, button)
	dressed[button] = true
end

-- A new theme: only what wears its colors. The slots, the pieces laid as slot pieces and the words' faces follow it on
-- their own.
local function RecolorButton(kit, button)
	if not dressed[button] then return end
	kit:Tint(button.PushedTexture, C.lit, true)
	kit:Tint(button.CheckedTexture, C.on, true)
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
-- decides which of the bar's buttons show (UpdateShownButtons: an action placed, the grid shown while you drag,
-- forms learned, a pet called). An action button the game updates as it shows (its bar coming into sight) is dressed
-- then (the Update hook). Dressing touches only regions, never the secure button itself, so it is safe in a fight.
local function Catch(m, bar)
	local left = false
	for _, button in ipairs(bar.actionButtons) do
		if not dressed[button] then
			if Seen(button) then PaintButton(m, m.kit, button) else left = true end
		end
	end
	waits[bar] = left
end

-- Heal fit

local function Plain(x) return x ~= nil and not issecretvalue(x) end

-- A friend you can heal, there and alive. What the game keeps is no answer.
local function Helpable(unit)
	local there = UnitExists(unit)
	if not Plain(there) or not there then return false end
	local help, dead = UnitCanAssist("player", unit), UnitIsDeadOrGhost(unit)
	return Plain(help) and Plain(dead) and help and not dead
end

-- Whom a heal key lands on: as the keys' own macros choose.
local function Whom()
	if Helpable("mouseover") then return "mouseover" end
	if Helpable("target") then return "target" end
	return "player"
end

local function DrawFit()
	local unit = Whom()
	fit.unit = unit
	local missing = UnitHealthMissing(unit, true)
	local hurt = UnitHealthPercent(unit, true, Shy.UI.HurtCurve())
	for _, strip in pairs(fit.strips) do
		if strip.size then
			if strip.most ~= strip.size then
				strip.most = strip.size
				strip:SetMinMaxValues(0, strip.size)
			end
			strip:SetValue(missing)
			strip:SetAlpha(hurt)
		end
	end
end

-- While it shows the friend under your mouse, a look now and then for them going: the game says when one
-- comes under it, not when one goes.
local Poll
Poll = Shy.Clocked("ShySkin heal fit", function()
	fit.polling = false
	if fit.unit ~= "mouseover" or fit.shown == 0 then return end
	if not Helpable("mouseover") then return DrawFit() end
	fit.polling = true
	C_Timer.After(FIT.poll, Poll)
end)

local Draw = Shy.Clocked("ShySkin heal fit", function()
	fit.waiting = false
	DrawFit()
	if fit.unit == "mouseover" and not fit.polling then
		fit.polling = true
		C_Timer.After(FIT.poll, Poll)
	end
end)

-- Drawn once on the next frame, however many changes come before it.
local function MarkFit()
	if fit.shown == 0 or fit.waiting then return end
	fit.waiting = true
	C_Timer.After(0, Draw)
end

-- What one cast of the button's spell heals; nil for anything that is no heal on one friend.
local function HealOn(button)
	local hots = Shy.addons.Hots
	local action = button.action
	if not (hots and hots.HealSize) or not Plain(action) or not HasAction(action) then return nil end
	local spell = C_ActionBar.GetSpell(action)
	if not Plain(spell) then return nil end
	return hots:HealSize(spell)
end

-- Inside the frame, slim or not.
local function Seat(strip, button)
	local rim = Rim()
	if strip.rim == rim then return end
	strip.rim = rim
	strip:ClearAllPoints()
	strip:SetPoint("TOPRIGHT", button, "TOPRIGHT", -rim, -rim - FIT.inset)
	strip:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -rim, rim + FIT.inset)
end

local function NewStrip(button)
	local strip = CreateFrame("StatusBar", nil, button)
	Seat(strip, button)
	strip:SetWidth(FIT.width)
	strip:SetOrientation("VERTICAL")
	strip:SetFrameLevel(button:GetFrameLevel() + 4)   -- over the cooldown's swipe
	strip:SetStatusBarTexture(FIT.art)
	local good, bad = Shy.UI.colors.good, Shy.UI.colors.bad
	strip:SetStatusBarColor(good[1], good[2], good[3], 1)
	local track = strip:CreateTexture(nil, "BACKGROUND")
	track:SetAllPoints()
	track:SetTexture(FIT.art)
	track:SetVertexColor(bad[1], bad[2], bad[3], FIT.track)
	-- A shade behind it, deepest at the edge and gone toward the middle, so it reads on any picture.
	local shade = strip:CreateTexture(nil, "BACKGROUND", nil, -8)
	shade:SetColorTexture(1, 1, 1, 1)
	shade:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, FIT.shade))
	shade:SetPoint("TOPRIGHT", strip, "TOPRIGHT", 0, 0)
	shade:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", 0, 0)
	shade:SetWidth(FIT.shadeWidth)
	-- A dark hairline beside it, so it stands off the picture.
	local seam = strip:CreateTexture(nil, "BORDER")
	seam:SetColorTexture(0, 0, 0, FIT.seam)
	seam:SetPoint("TOPRIGHT", strip, "TOPLEFT", 0, 0)
	seam:SetPoint("BOTTOMRIGHT", strip, "BOTTOMLEFT", 0, 0)
	seam:SetWidth(1)
	strip:SetAlpha(0)
	fit.strips[button] = strip
	return strip
end

-- Which buttons hold a heal, and how big: when the bars, a size or the switch change.
local function FitButtons(m)
	local on = m.on and m.opt.fit and Shy.addons.Hots ~= nil
	local shown = 0
	for _, name in ipairs(FIT_BARS) do
		local bar = _G[name]
		for _, button in ipairs(bar and bar.actionButtons or {}) do
			local size = on and HealOn(button) or nil
			local strip = fit.strips[button]
			if size then
				strip = strip or NewStrip(button)
				Seat(strip, button)
				strip.size = size
				strip:Show()
				shown = shown + 1
			elseif strip and strip.size then
				strip.size = nil
				strip:Hide()
			end
		end
	end
	fit.shown = shown
	MarkFit()
end

local function WatchFit(m)
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEAL_PREDICTION", "UPDATE_MOUSEOVER_UNIT",
		"PLAYER_TARGET_CHANGED" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", function(_, event, unit)
		-- (a change to someone else's health, while it's you or your target that is shown, changes nothing)
		local drawn = fit.unit
		if Plain(unit) and (drawn == "player" or drawn == "target") and unit ~= drawn then return end
		MarkFit()
	end)
	Shy:On("SHY_HEAL_SIZES", function() FitButtons(m) end)
	-- (ShyHots turned off or on: the strips go or come with it.)
	Shy:On("SHY_SLEPT", function(a) if a ~= ns.T and not ns.T.asleep then FitButtons(m) end end)
	Shy:On("SHY_JOINED", function() if not ns.T.asleep then FitButtons(m) end end)
end

-- The layout in use changed, the console's or one of the game's: every button's frame follows, slim or not. Only our
-- own art is touched, so it is safe in a fight.
local function Thin(m)
	if not m.on or Slim() == slim then return end
	slim = not slim
	local kit = m.kit
	for _, bar in ipairs(bars) do
		for _, button in ipairs(bar.actionButtons) do
			if dressed[button] then
				kit:Tile(button, Tiled(button))
				if m.opt.gloss then ns.Gloss(kit, button, Glossed()) end
			end
		end
	end
	local extra = ExtraActionButton1
	if dressed[extra] then
		kit:Tile(extra, Tiled(extra))
		if m.opt.gloss then ns.Gloss(kit, extra, Glossed()) end
	end
	FitButtons(m)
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

-- The main bar's own art (its band behind the buttons, the dividers, the gryphons): the game's in a look that keeps
-- it (UI.LookGameArt: the game's own, bronze or silver as its metal has it, Silver.lua); else the band goes and the
-- gryphons turn steel.
local function PaintMainBar(m, kit)
	local bar = MainActionBar
	if not ns.GameArt() then
		kit:Hide(bar.BorderArt)
		ns.HideDividers(kit, bar)
		if m.opt.endCaps then
			kit:Tint(bar.EndCaps.LeftEndCap.Texture, C.metal)
			kit:Tint(bar.EndCaps.RightEndCap.Texture, C.metal)
		end
	end
	local page = bar.ActionBarPageNumber
	kit:Button(page.UpButton, C.lit, C.lit, C.hover)
	kit:Button(page.DownButton, C.lit, C.lit, C.hover)
	kit:Title(page.Text)
	kit:Text(page.Text, C.text)
end

ns.Module({
	id = "bars",
	title = "Action bars",
	desc = "Your action buttons wear your icon frames. Empty ones go dim but keep their key.",
	group = "screen",
	-- (In the game's own look its buttons stay the game's where the game stands them: their slots, borders and labels
	-- as it draws them, so the bars look as they ship. Silver.lua greys them in its silver. In the console they stand on
	-- the look's ground instead, which the game's art wasn't made for: they wear the look's own button there, Forever.)
	keepsGameArt = function() return not ns.ConsoleUp() end,
	words = "buttons hotkeys keybinds gryphons stance pet",
	options = {
		{ key = "gloss", label = "Glossy buttons", default = true,
			desc = "A soft highlight runs across the top of each button." },
		{ key = "endCaps", label = "Steel gryphons", default = true, shown = function() return not ns.GameArt() end,
			desc = "The gryphons at the ends of your main bar turn steel, with a hint of your color." },
		{ key = "hotkeys", label = "Key bindings", default = true,
			desc = "Each button shows its key. Without it, the red out-of-range mark goes too." },
		{ key = "macros", label = "Macro names", default = true,
			desc = "A macro's name shows along the bottom of its button." },
		{ key = "fit", label = "Heal fit", default = true, shown = function() return Shy.addons.Hots ~= nil end,
			desc = "A heal's button shows in mint how much would land on whoever you'd heal. Red is what would be wasted." },
	},

	Hook = function(m)
		bars = {
			MainActionBar, MultiBarBottomLeft, MultiBarBottomRight, MultiBarLeft, MultiBarRight,
			MultiBar5, MultiBar6, MultiBar7, StanceBar, PetActionBar, PossessActionBar,
		}
		-- A key bound or let go: every button's label follows.
		local bound = CreateFrame("Frame")
		bound:RegisterEvent("UPDATE_BINDINGS")
		bound:SetScript("OnEvent", function()
			if not m.on then return end
			for _, bar in ipairs(bars) do
				for _, button in ipairs(bar.actionButtons) do
					if dressed[button] then PaintKey(m, m.kit, button) end
				end
			end
			if dressed[ExtraActionButton1] then PaintKey(m, m.kit, ExtraActionButton1) end
		end)
		-- In range or out: the game says so to its own key (put away), and ours takes the same ink.
		hooksecurefunc("ActionButton_UpdateRangeIndicator", function(button, checksRange, inRange)
			if not m.on or issecretvalue(checksRange) or issecretvalue(inRange) then return end
			local was = far[button]
			if checksRange then far[button] = not inRange else far[button] = nil end
			if far[button] == was or not dressed[button] then return end
			if keys[button] then
				KeyInk(m.kit:KeyLabel(button, keys[button], Sized(WORDS.key, button)), button)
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
				-- The game shows the mark on an item you wear as it updates the button. It updates an action button
				-- as it shows, too: one whose bar just came into sight is dressed then.
				if button.Update and button.Border then
					hooksecurefunc(button, "Update", function(self)
						if not m.on then return end
						if not dressed[self] then
							if Seen(self) then PaintButton(m, m.kit, self) end
						elseif not bordered[self] then
							PaintBorder(m.kit, self)
						end
					end)
				end
				-- The game starts a blink before it shows it: dressed then, the first time.
				if button.StartFlash then
					hooksecurefunc(button, "StartFlash", function(self)
						if flashes[self] or not (m.on and dressed[self]) then return end
						flashes[self] = true
						ns.Lit(m.kit, self.Flash, self, Shy.UI.colors.bad)
					end)
				end
			end
			hooksecurefunc(bar, "UpdateSystemSettingIconSize", function(self)
				if not m.on then return end
				for _, button in ipairs(self.actionButtons) do
					if dressed[button] then PaintFill(m, m.kit, button) end
				end
			end)
			-- (Runs at every hover of a button: one look-up unless a button of the bar waits.)
			hooksecurefunc(bar, "UpdateShownButtons", function(self)
				if m.on and waits[self] then Catch(m, self) end
			end)
		end
		hooksecurefunc(MainActionBar, "UpdateDividers", function(self)
			if m.on then ns.HideDividers(m.kit, self) end
		end)
		WatchFit(m)
		WatchLayout(m)
		-- Slot contents changed: refill once on the next frame, however many events arrive.
		local slots = CreateFrame("Frame")
		for _, event in ipairs({ "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
			"UPDATE_SHAPESHIFT_FORM", "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_OVERRIDE_ACTIONBAR", "PLAYER_ENTERING_WORLD",
			"PET_BAR_UPDATE", "UNIT_PET", "UPDATE_MACROS" }) do
			slots:RegisterEvent(event)
		end
		Shy.Entered(slots)
		local pending
		slots:SetScript("OnEvent", function()
			if pending or not m.on then return end
			pending = true
			C_Timer.After(0, function()
				pending = nil
				if not m.on then return end
				for _, bar in ipairs(bars) do
					for _, button in ipairs(bar.actionButtons) do
						if dressed[button] then PaintFill(m, m.kit, button) end
					end
				end
				FitButtons(m)
			end)
		end)
	end,

	-- (A button out of sight is dressed as the game shows it: Catch. A paint over itself lets go of what it doesn't
	-- touch again. The extra button is dressed now, shown or not: the game shows it in a fight.)
	Paint = function(m, kit)
		slim = Slim()
		wipe(dressed)
		for _, bar in ipairs(bars) do Catch(m, bar) end
		PaintExtra(m, kit)
		PaintMainBar(m, kit)
		ns.Claim("barText", true)
		FitButtons(m)
	end,

	Recolor = function(m, kit)
		for _, bar in ipairs(bars) do
			for _, button in ipairs(bar.actionButtons) do RecolorButton(kit, button) end
		end
		local extra = ExtraActionButton1
		if dressed[extra] then
			kit:Tint(extra.PushedTexture, C.lit, true)
			if labels[extra] then KeyInk(labels[extra], extra) end
		end
		PaintMainBar(m, kit)
	end,

	Clear = function(m)
		if not m.on then
			wipe(dressed)
			wipe(flashes)
			wipe(bordered)
			wipe(waits)
			ns.Claim("barText", false)
			FitButtons(m)
		end
	end,
})
