-- One action button: its look, clicks, drags and flyouts. Events.lua says when to redraw it.
--
-- Clicks and drags run through secure snippets (CLICK, DRAG, DROP) on one shared frame, `header`. The same frame holds
-- the flyout: a row of our buttons, one per spell you know. The game's flyout isn't used.
--
-- Many values here can be secret in combat: usable, range, counts, power, textures. Those can only be passed to a
-- setter, or to one made for them such as SetVertexColorFromBoolean. Check issecretvalue before comparing or testing
-- anything new.
--
-- `p` is P[button]: the button's textures and frames, plus what it last drew. `st` is its state in Events.lua.
--
--   Button.New(bar, index, size)         makes a button. Out of combat only.
--   Button.SetSlot(button, slot)         sets its action slot, now or after combat
--   Button.Size(button, size, deferReword)   resizes it, now or after combat. Returns true if it did.
--                                        deferReword: the caller will call Skin.Reword.
--   Button.Apply(button, opts)           applies the settings in OPTS
--   Button.Relock(button, lock, pickup)  only the lock, and the key that lets you drag off a locked bar
--   Button.Row(button, row)              see Bar.Row
--   Button.Pushed(spell, slot)           marks a slot the game put a new spell on
--   Button.Cast(what, spell)             your cast or channel started or ended. See the function.
--   Button.Parts(button)                 returns `p`. Read only.
--   Button.KEY_CLICK                     the mouse button name used for key presses (Keys.lua), to tell them from
--                                        real clicks
--
-- Only Events.lua uses the rest: Draw, Part, Range, Usable, Glow, Blink, Holds, Ranged, Power, Shorts, Release,
-- KeyDown and Flyouts.

local ADDON, ns = ...
local UI, Skin, Slot, Theme = Shy.UI, Shy.Skin, Shy.Slot, Shy.Theme
local C = Skin.colors
local floor, max, min, pi = math.floor, math.max, math.min, math.pi

local Button = { KEY_CLICK = "Keybind" }
ns.Button = Button

local BT = Skin.BUTTON
local K = {
	procArt = "UI-HUD-ActionBar-Proc-Loop-Flipbook",
	procStartArt = "UI-HUD-ActionBar-Proc-Start-Flipbook",
	procBook = { rows = 6, columns = 5, frames = 30, seconds = 1, start = 0.7 },
	flyoutMost = 12,                  -- most spells in a flyout
	flyoutGap = 2,
	caret = 0.24,                     -- flyout arrow size, as a share of the button
	words = 3,                        -- frame levels the text sits above the button
	countdownLeast = 2000,            -- shortest cooldown that shows numbers, in milliseconds. Hides them for the global cooldown.
	dot = "\226\128\162",             -- U+2022. Shows range on a button with no key.
	-- The heal strip on the right edge. track and shade are alphas. poll: seconds between mouseover checks.
	fit = { width = 3, inset = 2, track = 0.9, shade = 0.85, shadeWidth = 14, poll = 0.1, art = "Interface\\Buttons\\WHITE8X8" },
	smooth = Enum.StatusBarInterpolation.ExponentialEaseOut,
	bindIdle = 0.5,                   -- highlight alpha in Quick Keybind mode, when the mouse isn't on it
	cut = 0.4,                        -- seconds an interrupted cast flashes red
	rowPoll = 0.2,                    -- seconds between range and power checks on an open flyout
}
-- Icon tints, each with an out of range version ("plainFar"). Color objects, because SetVertexColorFromBoolean needs
-- them.
local INK = {}
do
	local far = BT.far
	for name, c in pairs({ plain = { 1, 1, 1 }, lacking = BT.lacking, unusable = BT.unusable }) do
		INK[name] = CreateColor(c[1], c[2], c[3], 1)
		INK[name .. "Far"] = CreateColor(c[1] * far[1], c[2] * far[2], c[3] * far[3], 1)
	end
end
-- The flyout arrow for each direction. The art points down.
local WAYS = {
	UP = { turn = pi, point = "TOP" },
	DOWN = { turn = 0, point = "BOTTOM" },
	LEFT = { turn = -pi / 2, point = "LEFT" },
	RIGHT = { turn = pi / 2, point = "RIGHT" },
}
local OPTS = { "keys", "macros", "counts", "numbers", "range", "empty", "lock", "pickup", "gloss", "frames", "active",
	"afford", "affordColor", "fit", "casts", "tips" }

local kit = Skin.NewKit()
local P = {}
local header
local flyouts = {}    -- flyout id -> its spells
local flyoutButtons = {}
local short = {}      -- buttons waiting for enough power
local fit = { strips = {}, shown = 0 }   -- the heal strips by button, and how many are showing
local NONE = {}

local function Events() return ns.Events end


-- Sets alpha to `yes` or `no` by a value that may be secret. shyAlpha is the last alpha set, or nil if a secret chose it.
local function Bool(region, value, yes, no)
	if issecretvalue(value) then
		region.shyAlpha = nil
		region:SetAlphaFromBoolean(value, yes, no)
		return
	end
	local alpha = value and yes or no
	if region.shyAlpha == alpha then return end
	region.shyAlpha = alpha
	region:SetAlpha(alpha)
end

local function Alpha(region, alpha)
	if region.shyAlpha == alpha then return end
	region.shyAlpha = alpha
	region:SetAlpha(alpha)
end

local function Shown(region, on)
	if region.shyOn == on then return end
	region.shyOn = on
	region:SetShown(on)
end

-- Shows the red ring when out of range. p.checks is false for a spell with no range, and nil until the first update.
local function RingAlpha(p)
	local inRange, checks = p.inRange, p.checks
	local show = p.o.range == "icon" and p.has and inRange ~= nil and checks ~= nil
	if show and not issecretvalue(checks) and not checks then show = false end
	if show then Bool(p.ring, inRange, 0, 1) else Alpha(p.ring, 0) end
end

-- Returns nil for a secret value.
local function Plain(v)
	if issecretvalue(v) then return nil end
	return v
end

---------------------------------------------------------------------------
-- Secure snippets
---------------------------------------------------------------------------

-- Runs before a click. Returning false cancels it, and a string changes which mouse button it counts as.
--   Keys follow the game's "cast on key down" option (useOnKeyDown nil). The mouse always acts on release.
--   In Quick Keybind mode nothing casts, but you can still drop what you're dragging.
--   A flyout opens its row, unless you're dragging something onto it. Escape or another button closes it.
--   With right-click self-cast on ("shy-self"), a right-click becomes "self", unless the action is harmful.
local CLICK = [[
	local key = button == "Keybind"
	if key then
		if self:GetAttribute("useOnKeyDown") ~= nil then self:SetAttribute("useOnKeyDown", nil) end
	else
		if down then return false end
		if self:GetAttribute("useOnKeyDown") ~= false then self:SetAttribute("useOnKeyDown", false) end
	end
	local quick = owner:GetFrameRef("quickbind")
	if quick and quick:IsShown() and (key or not owner:GetAttribute("carrying")) then return false end
	local open = FLYOUT_ON
	if open and open ~= self then
		owner:Hide()
		owner:ClearBindings()
		FLYOUT_ON = nil
	end
	local kind, id = GetActionInfo(self:GetAttribute("action"))
	if kind == "flyout" and not (not key and owner:GetAttribute("carrying")) then
		if key and down ~= (owner:GetAttribute("keydown") == true) then return false end
		if open == self and owner:IsShown() then
			owner:Hide()
			owner:ClearBindings()
			FLYOUT_ON = nil
			return false
		end
		local n = owner:GetAttribute("flyout-" .. id) or 0
		if n == 0 then return false end
		local size = self:GetWidth()
		local gap = owner:GetAttribute("gap") or 0
		local way = self:GetAttribute("flyoutDirection") or "UP"
		owner:SetParent(self)
		owner:SetFrameStrata("DIALOG")
		owner:ClearAllPoints()
		owner:SetPoint("CENTER", self, "CENTER", 0, 0)
		for i = 1, owner:GetAttribute("most") or 0 do
			local b = owner:GetFrameRef("button" .. i)
			if b and i <= n then
				local at = gap + (i - 1) * (size + gap)
				b:SetAttribute("spell", owner:GetAttribute("flyout-" .. id .. "-" .. i))
				b:SetWidth(size)
				b:SetHeight(size)
				b:ClearAllPoints()
				if way == "DOWN" then
					b:SetPoint("TOP", self, "BOTTOM", 0, -at)
				elseif way == "LEFT" then
					b:SetPoint("RIGHT", self, "LEFT", -at, 0)
				elseif way == "RIGHT" then
					b:SetPoint("LEFT", self, "RIGHT", at, 0)
				else
					b:SetPoint("BOTTOM", self, "TOP", 0, at)
				end
				b:Show()
			elseif b then
				b:Hide()
			end
		end
		FLYOUT_ON = self
		owner:Show()
		owner:SetBindingClick(true, "ESCAPE", "ShyBarsFlyoutClose")
		return false
	end
	if key then return "LeftButton" end
	if button == "RightButton" and self:GetAttribute("shy-self") then
		local harmful = (kind == "spell" and IsSpellHarmful(id)) or (kind == "item" and IsHarmfulItem(id))
		if not harmful then return "self" end
	end
]]

-- Picks up the action. On a locked bar you have to hold the pickup key.
local DRAG = [[
	if self:GetAttribute("shy-lock") then
		local need = self:GetAttribute("shy-pickup")
		local held = (need == "shift" and IsShiftKeyDown()) or (need == "ctrl" and IsControlKeyDown())
			or (need == "alt" and IsAltKeyDown())
		if not held then return false end
	end
	local action = self:GetAttribute("action")
	if action and HasAction(action) then return "action", action end
	return false
]]

-- Puts what you're dragging in the slot. You pick up what was there.
local DROP = [[
	local action = self:GetAttribute("action")
	if kind and action then return "action", action end
	return false
]]

-- Closing the flyout. PICKED returns a message, which makes CLOSE run after a click on one of its spells. SHUT runs on
-- Escape.
local PICKED = [[ return nil, true ]]
local CLOSE = [[
	owner:Hide()
	owner:ClearBindings()
	FLYOUT_ON = nil
]]
local SHUT = CLOSE .. [[ return false ]]

---------------------------------------------------------------------------
-- The flyout
---------------------------------------------------------------------------

local function FlyoutTip(self)
	local spell = self:GetAttribute("spell")
	if not spell then return end
	UI.GameTipAt(self)
	GameTooltip:SetSpellByID(spell)
	GameTooltip:Show()
end
local tipped   -- the bar button the tooltip is for
local function TipOff()
	tipped = nil
	GameTooltip:Hide()
end

local function RowCooldown(p, spell)
	local cooldown = C_Spell.GetSpellCooldownDuration(spell)
	if cooldown then p.cooldown:SetCooldownFromDurationObject(cooldown) else p.cooldown:Clear() end
end

-- Same colors as Tint, but by spell instead of action slot.
local function RowTint(p, spell)
	local usable, noMana = C_Spell.IsSpellUsable(spell)
	if issecretvalue(usable) then return p.icon:SetVertexColorFromBoolean(usable, INK.plain, INK.unusable) end
	local base = "plain"
	if not usable then
		if issecretvalue(noMana) then return p.icon:SetVertexColorFromBoolean(noMana, INK.lacking, INK.unusable) end
		base = noMana and "lacking" or "unusable"
	end
	local inRange = C_Spell.IsSpellInRange(spell)
	if issecretvalue(inRange) then return p.icon:SetVertexColorFromBoolean(inRange, INK[base], INK[base .. "Far"]) end
	local color = INK[inRange == false and base .. "Far" or base]
	p.icon:SetVertexColor(color.r, color.g, color.b)
end

-- CLICK sets the "spell" attribute as it opens the flyout.
local FlyoutSpell = Shy.Clocked("ShyBars: a flyout's spell", function(self, name, value)
	if name ~= "spell" then return end
	local p = P[self]
	if value == nil then
		p.icon:SetTexture(nil)
		p.cooldown:Clear()
		return
	end
	p.icon:SetTexture(C_Spell.GetSpellTexture(value))
	RowCooldown(p, value)
	RowTint(p, value)
end)

-- Keeps an open flyout up to date: cooldowns by event, range and power on a timer (K.rowPoll).
local row = {}
local function RowEach(fn)
	for _, b in ipairs(flyoutButtons) do
		local spell = b:IsShown() and b:GetAttribute("spell")
		if spell then fn(P[b], spell) end
	end
end

-- Returns flyout button i, making it if needed. Out of combat only.
local function FlyoutButton(i)
	local b = flyoutButtons[i]
	if b then return b end
	b = CreateFrame("CheckButton", "ShyBarsFlyoutButton" .. i, header, "SecureActionButtonTemplate")
	b:SetSize(Slot.SIZES.button, Slot.SIZES.button)
	b:RegisterForClicks("AnyUp")
	b:SetAttribute("type", "spell")
	b:SetAttribute("useOnKeyDown", false)
	b:Hide()
	local icon = b:CreateTexture(nil, "BACKGROUND")
	icon:SetAllPoints(b)
	icon:SetTexCoord(BT.crop, 1 - BT.crop, BT.crop, 1 - BT.crop)
	local cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	cooldown:SetAllPoints(icon)
	cooldown:SetUsingParentLevel(true)
	cooldown:SetDrawEdge(false)
	Slot.Swipe(cooldown)
	local slot = Slot.New(b, { kin = true })
	P[b] = { icon = icon, cooldown = cooldown, slot = slot }
	b:HookScript("OnAttributeChanged", FlyoutSpell)
	b:SetScript("OnEnter", FlyoutTip)
	b:SetScript("OnLeave", TipOff)
	SecureHandlerWrapScript(b, "OnClick", header, PICKED, CLOSE)
	header:SetFrameRef("button" .. i, b)
	flyoutButtons[i] = b
	header:SetAttribute("most", i)
	return b
end

-- Adds the spells you know in a flyout to `out`, only the highest rank of each.
local function Spells(id, out)
	local info = C_Flyout.GetFlyoutInfo(id)
	if not (info and info.isKnown) then return out end
	local byName = {}
	for i = 1, info.numSlots or 0 do
		local s = C_Flyout.GetFlyoutSlotInfo(id, i)
		local spell = s and s.isKnown and (s.overrideSpellID ~= 0 and s.overrideSpellID or s.spellID)
		if spell and #out < K.flyoutMost then
			local name = s.name or spell
			local was = byName[name]
			if not was then
				out[#out + 1] = spell
				byName[name] = #out
			elseif (C_Spell.GetSpellLevelLearned(spell) or 0) >= (C_Spell.GetSpellLevelLearned(out[was]) or 0) then
				out[was] = spell
			end
		end
	end
	return out
end

-- Copies a flyout's spells to the header's attributes, where CLICK can read them. Out of combat only.
local function Record(id)
	local list = Spells(id, {})
	local was = flyouts[id]
	flyouts[id] = list
	for i = 1, #list do FlyoutButton(i) end
	local most = was and #was or 0
	header:SetAttribute("flyout-" .. id, #list)
	for i = 1, max(most, #list) do header:SetAttribute("flyout-" .. id .. "-" .. i, list[i]) end
end

-- Reads every known flyout again.
function Button.Flyouts()
	ns.Safe("shybars.flyouts", function()
		for id in pairs(flyouts) do Record(id) end
	end)
end

-- Called when a button shows a flyout. The first time, reads its spells.
local function Flyout(id)
	if flyouts[id] then return end
	flyouts[id] = {}
	-- Reads all of them, since this replaces any other call waiting under the same key.
	ns.Safe("shybars.flyouts", function()
		for known in pairs(flyouts) do Record(known) end
	end)
end

-- Copies the game's "cast on key down" option to the header, since snippets can't read CVars.
function Button.KeyDown()
	ns.Safe("shybars.keydown", function()
		header:SetAttribute("keydown", GetCVarBool("ActionButtonUseKeyDown") and true or false)
	end)
end

header = CreateFrame("Frame", "ShyBarsFlyout", UIParent, "SecureHandlerBaseTemplate")
header:Hide()
header:SetAttribute("gap", K.flyoutGap)
header:SetAttribute("most", 0)
Button.KeyDown()
Button.header = header

-- A child of the header, so the event and timer only run while the flyout is open.
row.frame = CreateFrame("Frame", nil, header)
row.frame:SetScript("OnEvent", Shy.Clocked("ShyBars: the flyout's row", function() RowEach(RowCooldown) end))
row.frame:HookScript("OnShow", function(self) self:RegisterEvent("SPELL_UPDATE_COOLDOWN") end)
row.frame:HookScript("OnHide", function(self) self:UnregisterEvent("SPELL_UPDATE_COOLDOWN") end)
row.driver = Shy.Driver(row.frame, "ShyBars: the flyout's row", function()
	RowEach(RowTint)
	return true
end, nil, K.rowPoll)

-- Escape clicks this while the flyout is open.
local shut = CreateFrame("Button", "ShyBarsFlyoutClose", header, "SecureActionButtonTemplate")
shut:RegisterForClicks("AnyDown")
SecureHandlerWrapScript(shut, "OnClick", header, SHUT)
Button.shut = shut

-- Snippets can't tell if you're dragging something ("carrying"), or if you clicked away from the flyout. Neither can be
-- handled in combat, so "carrying" is cleared as it starts. Otherwise flyouts wouldn't open.
local function Over()
	local on = header:GetParent()
	if on and on ~= UIParent and on:IsMouseOver() then return true end
	for _, b in ipairs(flyoutButtons) do
		if b:IsShown() and b:IsMouseOver() then return true end
	end
	return false
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("CURSOR_CHANGED")
watch:RegisterEvent("GLOBAL_MOUSE_DOWN")
watch:RegisterEvent("PLAYER_REGEN_DISABLED")
watch:SetScript("OnEvent", Shy.Clocked("ShyBars: the flyout's row", function(_, event)
	if InCombatLockdown() then return end
	if event == "GLOBAL_MOUSE_DOWN" then
		if header:IsShown() and not Over() then SecureHandlerExecute(header, CLOSE) end
		return
	end
	local carrying = event == "CURSOR_CHANGED" and GetCursorInfo() ~= nil or nil
	if header:GetAttribute("carrying") ~= carrying then header:SetAttribute("carrying", carrying) end
end))

---------------------------------------------------------------------------
-- Tooltips, clicks and highlights
---------------------------------------------------------------------------

local function Tip(self)
	local p = P[self]
	local action = self:GetAttribute("action")
	if not (p and p.has and action) then return end
	local tips = p.o.tips
	if tips == "never" or (tips == "calm" and InCombatLockdown()) then return end
	tipped = self
	if KeybindFrames_InQuickKeybindMode() then
		GameTooltip_SetDefaultAnchor(GameTooltip, self)
	else
		UI.GameTipAt(self, p.icon)
	end
	GameTooltip:SetAction(action)
	GameTooltip:Show()
end

-- Shows the button pressed while its key is down. In Quick Keybind mode, binds mouse buttons other than left and right.
local Pressed = Shy.Clocked("ShyBars: a key on a button", function(self, mouse, down)
	if mouse == Button.KEY_CLICK then
		self:SetButtonState(down and "PUSHED" or "NORMAL")
	elseif down and mouse ~= "LeftButton" and mouse ~= "RightButton" and KeybindFrames_InQuickKeybindMode() then
		QuickKeybindFrame:OnKeyDown(mouse)
	end
end)

local Unmark
-- Clicking a CheckButton toggles its checked state, so set it again.
local Clicked = Shy.Clocked("ShyBars: a button clicked", function(self)
	local p = P[self]
	if not p then return end
	if p.new then Unmark(self) end
	p.checkedOn = nil
	Button.Part(self, "state")
end)

-- The page changed, so the button has a new slot.
local Moved = Shy.Clocked("ShyBars: a button's slot", function(self, name)
	if name ~= "action" then return end
	Events().Moved(self)
	Shy.Bars.Touch()
end)

-- Makes a highlight. piece: the Slot.Follow art, which follows the theme ("pushed", "checked", "flash", "glow").
local function Light(button, layer, sublevel, color, piece)
	local t = button:CreateTexture(nil, layer, nil, sublevel)
	Slot.Follow(t, piece, button)
	t:SetBlendMode("BLEND")
	t:SetVertexColor(color[1], color[2], color[3])
	return t
end

-- Recolors a highlight. SetVertexColor also sets the alpha, so pass the current one to keep it.
local function Hue(region, color)
	region:SetVertexColor(color[1], color[2], color[3], region.shyAlpha or 1)
end

local WHITE = { 1, 1, 1 }
-- Highlights made when first needed: Quick Keybind mode, a new spell, and the spellbook pointing at this spell.
local LIT = { "bind", "new", "hint" }

-- The green border on an item you're wearing.
local function EnsureEquipped(button, p)
	if p.equipped then return p.equipped end
	local eq = button:CreateTexture(nil, "ARTWORK", nil, 6)
	Slot.Follow(eq, "border", button)
	eq:SetVertexColor(BT.equipped[1], BT.equipped[2], BT.equipped[3], BT.equipped[4])
	eq:Hide()
	eq.shyOn = false
	p.equipped = eq
	return eq
end

-- Returns the look's `buttonFace` (UI\Looks.lua) for a slot with the game's art, else nil.
local function FaceOf(slot)
	return slot:GameArt() and UI.LookSays("buttonFace") or nil
end

-- Whether the look draws its buttons without the gloss, whatever the setting.
function Button.Glossless()
	local face = Slot.GameBar(Theme.Look()) and UI.LookSays("buttonFace") or nil
	return face ~= nil and face.gloss == false
end

local function Glossy(p)
	return p.o.gloss and not (p.face and p.face.gloss == false) and true or false
end

-- Places a cooldown on the icon. key: its inset's name in the look's `sweep`.
local function Seat(p, cooldown, key)
	local sweep = p.face and p.face.sweep
	local inset = sweep and sweep[key] * p.size / BT.size or 0
	cooldown:ClearAllPoints()
	cooldown:SetPoint("TOPLEFT", p.icon, "TOPLEFT", inset, -inset)
	cooldown:SetPoint("BOTTOMRIGHT", p.icon, "BOTTOMRIGHT", -inset, inset)
end

-- Applies the look's `buttonFace`: the icon's crop, the gloss, the pushed art's layer and the cooldowns. p.face is the
-- one in use, or nil.
-- resized: the insets need the new size.
local function Face(p, resized)
	local face = FaceOf(p.slot)
	if p.face == face and not resized then return end
	p.face = face
	local crop = face and face.crop or BT.crop
	p.icon:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
	Shown(p.gloss, Glossy(p))
	if face and face.pushedLayer then
		p.pushed:SetDrawLayer(face.pushedLayer)
	else
		p.pushed:SetDrawLayer("ARTWORK", 5)
	end
	Slot.Swipe(p.cooldown, face and face.sweep)
	Seat(p, p.cooldown, "inset")
	if p.lost then Seat(p, p.lost, "inset") end
	if p.charge then Seat(p, p.charge, "charge") end
end

-- Switches the button between our art and the game's, which masks the icon and adds the checked highlight. Returns true
-- if the theme uses the game's.
local function GameLights(p)
	local game = p.slot:GameArt() ~= nil
	Face(p)
	if p.gameLit == game then return game end
	p.gameLit = game
	p.checked:SetBlendMode(game and "ADD" or "BLEND")
	if game then
		if not p.mask then
			p.mask = p.button:CreateMaskTexture()
			Slot.Follow(p.mask, "iconMask", p.button)
		end
		p.icon:AddMaskTexture(p.mask)
		EnsureEquipped(p.button, p)
	elseif p.mask then
		p.icon:RemoveMaskTexture(p.mask)
	end
	return game
end

-- Recolors everything for the current theme.
local function Paint(button)
	local p = P[button]
	local lit, on, bad = C.lit, C.on, UI.colors.bad
	local game = GameLights(p)
	-- The game's art is already colored, so white leaves it as it is.
	if game then lit, on, bad = WHITE, WHITE, WHITE end
	Hue(p.pushed, lit)
	Hue(p.checked, on)
	if p.flash then Hue(p.flash, bad) end
	for _, key in ipairs(LIT) do
		local light = p[key]
		if light then
			Hue(light, lit)
			light:SetBlendMode(game and "ADD" or "BLEND")
		end
	end
	if p.cut then Hue(p.cut, bad) end
	if p.cast then p.cast.shyDressed = nil end
	if p.ring then
		Hue(p.ring, bad)
		if p.ring.shyAlpha == nil then RingAlpha(p) end   -- Hue lost the alpha a secret value chose
	end
	if p.proc then
		kit:Tint(p.proc.art, Theme.light)
		kit:Tint(p.proc.start, Theme.light)
	end
	if p.afford then p.afford.dressed = nil end
end

-- How much of the icon the frame covers on each side.
local function Rim(p)
	return (p.slim and BT.slim or BT.rim) * p.size / BT.size
end

-- Whether to use slim frames. "auto" uses full ones only with one of our layouts.
local function Slim(o)
	if o.frames == "slim" then return true end
	if o.frames == "full" then return false end
	return not Shy.Console.Active()
end

---------------------------------------------------------------------------
-- New spells, spellbook highlights and casts
---------------------------------------------------------------------------

-- Shows or hides the "new" or "hint" highlight, making it the first time.
local function Sign(button, p, key, on, piece)
	local light = p[key]
	if not light then
		if not on then return end
		light = Light(button, "OVERLAY", 2, C.lit, piece)
		light.shyOn = false
		light:Hide()
		p[key] = light
		Paint(button)
	end
	Shown(light, on)
end

-- Slots the game put a new spell on (slot -> spell). They stay highlighted until you point at or use the button, or the
-- slot gets something else.
local marked = {}

local function New(button, p, action)
	local spell = action ~= nil and marked[action]
	if spell and p.has and p.kind ~= nil and not Button.Holds(button, spell) then
		marked[action], spell = nil, nil
	end
	Sign(button, p, "new", spell and p.has or false, "glow")
end

function Button.Pushed(spell, slot)
	if spell == nil or slot == nil or issecretvalue(spell) or issecretvalue(slot) or slot <= 0 then return end
	marked[slot] = spell
end

-- The game animates a new spell's icon flying to its main bar, which is hidden. Move it to our button, or make it
-- invisible if no visible button has the slot. Don't stop it: the game fills the slot when it lands.
hooksecurefunc(IconIntroTracker, "PushSpellToActionBar", Shy.Clocked("ShyBars: a new spell's flight", function(tracker, _, slot)
	local up = ns.Up()
	local button = up and Shy.Bars.ButtonFor(slot)
	local shown = button and button:IsVisible()
	if issecretvalue(shown) then shown = true end
	for _, intro in ipairs(tracker.iconList) do
		if not intro.isFree and intro.icon and intro.icon.slot == slot then
			intro:SetAlpha((not up or shown) and 1 or 0)
			if up and shown then
				intro:ClearAllPoints()
				intro:SetPoint("CENTER", button, "CENTER", 0, 0)
			end
		end
	end
end))

-- Clears the new spell highlight from every slot with the same spell.
function Unmark(button)
	local action = Events().S[button] and Events().S[button].action
	local spell = action ~= nil and marked[action]
	if not spell then return end
	for slot, was in pairs(marked) do
		if was == spell then marked[slot] = nil end
	end
	local S = Events().S
	for other in pairs(Events().All()) do
		local p = P[other]
		if p and p.new and S[other] then New(other, p, S[other].action) end
	end
end

-- Highlights the button when you point at its spell in the spellbook or talents.
local function Hint(button, p, action)
	Sign(button, p, "hint", p.has and action ~= nil and GetOnBarHighlightMark(action) ~= nil, "checked")
end

hooksecurefunc("ActionBarController_UpdateAllSpellHighlights", Shy.Clocked("ShyBars: the spellbook's pointer", function()
	local S = Events().S
	for button in pairs(Events().All()) do
		local p, st = P[button], S[button]
		if p and st and st.seen then Hint(button, p, st.action) end
	end
end))

-- The cast fill: the button fills as you cast, or drains as you channel. The cooldown sweep is hidden meanwhile.
local casting = {}   -- button -> true while it fills

-- Returns the spell a button casts. For an item, the spell it uses.
local function CastOf(p, action)
	if not p.has or action == nil then return nil end
	if p.kind == "spell" or (p.kind == "macro" and p.sub == "spell") then return p.id end
	if p.kind == "item" then return Plain(C_ActionBar.GetSpell(action)) end
	return nil
end

local function Unfill(button, p)
	casting[button] = nil
	p.castSpell, p.channel = nil, nil
	if p.cast then p.cast:Show(false) end
	Alpha(p.cooldown, 1)
end

local function Fill(button, p, spell, channel)
	local duration
	if channel then duration = UnitChannelDuration("player") else duration = UnitCastingDuration("player") end
	if duration == nil or issecretvalue(duration) then return end
	local a = p.cast
	if not a then
		a = Skin.Afford(button, p.size)
		p.cast = a
	end
	if not a.shyDressed then
		a.shyDressed = true
		a:Dress("fill", "theme")
	end
	a.gauge:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate,
		channel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime)
	a:Show(true)
	Alpha(p.cooldown, 0)
	casting[button] = true
	p.castSpell, p.channel = spell, channel
end

local CutDone = function(self) self:GetParent():Hide() end

-- The red flash when a cast is interrupted.
local function Cut(button, p)
	local cut = p.cut
	if not cut then
		cut = Light(button, "OVERLAY", 2, UI.colors.bad, "flash")
		local fade = cut:CreateAnimationGroup()
		local alpha = fade:CreateAnimation("Alpha")
		alpha:SetFromAlpha(1)
		alpha:SetToAlpha(0)
		alpha:SetDuration(K.cut)
		fade:SetScript("OnFinished", CutDone)
		cut.fade = fade
		p.cut = cut
		Paint(button)
	end
	cut:Show()
	cut.fade:Stop()
	cut.fade:Play()
end

-- Stops the fill if the button's action or the setting changed.
local function Casting(button, p, action)
	if casting[button] and (not p.o.casts or CastOf(p, action) ~= p.castSpell) then Unfill(button, p) end
end

-- what: "start" or "channel" when one begins, "stop" or "channelStop" when it ends, "cut" when either is interrupted.
function Button.Cast(what, spell)
	if spell == nil or issecretvalue(spell) then return end
	if what == "start" or what == "channel" then
		local S = Events().S
		for button in pairs(Events().All()) do
			local p, st = P[button], S[button]
			if p and st and st.seen and p.o.casts and CastOf(p, st.action) == spell then
				Fill(button, p, spell, what == "channel")
			end
		end
		return
	end
	for button in pairs(casting) do
		local p = P[button]
		if p.castSpell == spell and (what == "cut" or (what == "channelStop") == (p.channel == true)) then
			Unfill(button, p)
		end
	end
	if what ~= "cut" then return end
	local S = Events().S
	for button in pairs(Events().All()) do
		local p, st = P[button], S[button]
		if p and st and st.seen and p.o.casts and CastOf(p, st.action) == spell then Cut(button, p) end
	end
end

---------------------------------------------------------------------------
-- Quick Keybind mode
---------------------------------------------------------------------------

-- The game's mode for binding keys by pointing at buttons. The key, mouse button or wheel turn you press is bound to
-- button.command.

local function BindLight(button, lit)
	local p = P[button]
	if not p.bind then
		p.bind = Light(button, "OVERLAY", 0, C.lit, "checked")
		Paint(button)
	end
	p.bind:SetAlpha(lit and 1 or K.bindIdle)
	p.bind:Show()
end

-- The game's frame calls this after binding a key, as button.QuickKeybindButtonSetTooltip.
local function BindTip(self, anchorToGameTooltip)
	QuickKeybindButtonTemplateMixin.QuickKeybindButtonSetTooltip(self, anchorToGameTooltip)
end

local function Wheel(_, delta)
	if KeybindFrames_InQuickKeybindMode() then QuickKeybindFrame:OnMouseWheel(delta) end
end

local function Enter(self)
	local p = P[self]
	if p and p.new then Unmark(self) end
	if KeybindFrames_InQuickKeybindMode() and self.command then
		self.commandName = self.command
		QuickKeybindFrame:SetSelected(self.command, self)
		BindTip(self)
		BindLight(self, true)
	end
	Tip(self)
end

local function Leave(self)
	if KeybindFrames_InQuickKeybindMode() then
		QuickKeybindFrame:SetSelected(nil, nil)
		BindLight(self, false)
	end
	if QuickKeybindTooltip then QuickKeybindTooltip:Hide() end
	TipOff()
end

-- The mouse wheel is only used while the mode is on, so it zooms the rest of the time.
local function Binding(on)
	local all = Events().All()
	for button in pairs(all) do
		local p = P[button]
		if on then BindLight(button, button:IsMouseOver()) elseif p and p.bind then p.bind:Hide() end
	end
	Events().Binding(on)
	ns.Safe("shybars.quickbind", function()
		if QuickKeybindFrame then header:SetFrameRef("quickbind", QuickKeybindFrame) end
		local wheel = KeybindFrames_InQuickKeybindMode() and Wheel or nil
		for button in pairs(all) do button:SetScript("OnMouseWheel", wheel) end
	end)
end

EventRegistry:RegisterCallback("QuickKeybindFrame.QuickKeybindModeEnabled",
	Shy.Clocked("ShyBars: Quick Keybind on", function() Binding(true) end), Button)
EventRegistry:RegisterCallback("QuickKeybindFrame.QuickKeybindModeDisabled",
	Shy.Clocked("ShyBars: Quick Keybind off", function() Binding(false) end), Button)
ns.Safe("shybars.quickbind", function()
	if QuickKeybindFrame then header:SetFrameRef("quickbind", QuickKeybindFrame) end
end)

---------------------------------------------------------------------------
-- Making a button
---------------------------------------------------------------------------

function Button.New(bar, index, size)
	if InCombatLockdown() then error("ShyBars: a button can't be made in a fight", 2) end
	local button = CreateFrame("CheckButton", "ShyBars" .. bar.key .. "Button" .. index, bar.frame, "SecureActionButtonTemplate")
	size = size or Slot.SIZES.button
	button:SetSize(size, size)
	button:SetAttribute("type", "action")
	button:SetAttribute("typerelease", "actionrelease")
	button:SetAttribute("checkselfcast", true)
	button:SetAttribute("checkfocuscast", true)
	button:SetAttribute("checkmouseovercast", true)
	button:SetAttribute("useOnKeyDown", false)
	button:RegisterForClicks("AnyUp", "AnyDown")
	button:RegisterForDrag("LeftButton", "RightButton")

	local db = ns.T.db or NONE
	local slim = Slim(db)
	local p = { size = size, slim = slim, framed = size, o = { gloss = db.gloss }, button = button }
	P[button] = p
	p.icon = button:CreateTexture(nil, "BACKGROUND")
	p.icon:SetAllPoints(button)
	-- Already at the final size and style, so applying the settings doesn't redo it.
	p.slot = Slot.New(button, { size = size, slim = slim or nil, button = true, row = bar.row or nil })
	p.slot:Icon(p.icon)
	p.row = bar.row or nil
	p.gloss = button:CreateTexture(nil, "ARTWORK", nil, 0)
	UI.Mipped(p.gloss, UI.GLOSS)
	local rim = Rim(p)
	p.gloss:SetPoint("TOPLEFT", button, "TOPLEFT", rim, -rim)
	p.gloss:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -rim, rim)
	p.gloss:SetAlpha(BT.gloss)

	p.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
	p.cooldown:SetUsingParentLevel(true)
	p.cooldown:SetDrawEdge(false)
	p.cooldown:SetMinimumCountdownDuration(K.countdownLeast)

	-- Text goes on a separate frame above the cooldowns. The labels from Skin.lua look for it by this name.
	local words = CreateFrame("Frame", nil, button)
	words:SetAllPoints(button)
	words:SetFrameLevel(button:GetFrameLevel() + K.words)
	button.TextOverlayContainer = words
	p.words = words
	p.count = words:CreateFontString(nil, "OVERLAY")
	p.slot:Count(p.count)

	local game = p.slot:GameArt() ~= nil
	p.gameLit = game
	local lit, on, bad = C.lit, C.on, UI.colors.bad
	if game then lit, on, bad = WHITE, WHITE, WHITE end
	p.pushed = Light(button, "ARTWORK", 5, lit, "pushed")
	button:SetPushedTexture(p.pushed)
	Face(p, true)
	p.checked = Light(button, "ARTWORK", 5, on, "checked")
	if game then p.checked:SetBlendMode("ADD") end
	button:SetCheckedTexture(p.checked)
	if game then
		p.mask = button:CreateMaskTexture()
		Slot.Follow(p.mask, "iconMask", button)
		p.icon:AddMaskTexture(p.mask)
		EnsureEquipped(button, p)
	end
	-- The out of range ring.
	p.ring = button:CreateTexture(nil, "OVERLAY", nil, 1)
	Slot.Follow(p.ring, "glow", button)
	p.ring:SetVertexColor(bad[1], bad[2], bad[3], 0)
	p.ring:SetAlpha(0)
	p.ring.shyAlpha = 0

	button:HookScript("OnAttributeChanged", Moved)
	button:HookScript("PreClick", Pressed)
	button:HookScript("PostClick", Clicked)
	button:SetScript("OnEnter", Enter)
	button:SetScript("OnLeave", Leave)
	button.UpdateTooltip = Tip
	button.QuickKeybindButtonSetTooltip = BindTip
	SecureHandlerWrapScript(button, "OnClick", header, CLICK)
	SecureHandlerWrapScript(button, "OnDragStart", header, DRAG)
	SecureHandlerWrapScript(button, "OnReceiveDrag", header, DROP)

	Events().Add(button)
	return button
end

---------------------------------------------------------------------------
-- Size, slot and settings
---------------------------------------------------------------------------

function Button.SetSlot(button, slot)
	ns.Safe(button, function()
		if button:GetAttribute("action") ~= slot then button:SetAttribute("action", slot) end
		-- Setting the attribute already calls Moved, so this is only for when it didn't change.
		local st = Events().S[button]
		if not st or st.action ~= slot then Events().Moved(button) end
	end)
end

-- Colors the cooldown numbers. The game makes the text with the first cooldown, so before that there's nothing to do.
local function CountdownInk(p)
	if p.inked then return end
	local text = p.cooldown:GetCountdownFontString()
	if type(text) ~= "table" then return end
	p.inked = true
	local c = UI.colors.text
	text:SetTextColor(c[1], c[2], c[3])
end

-- Sets the cooldown numbers' font for the button's size.
local function Countdown(p)
	local font = UI.NumberFont(Skin.WordSize(Skin.WORDS.numbers, p.button), "OUTLINE")
	local name = type(font) == "table" and font.GetName and font:GetName()
	if type(name) == "string" and p.countdown ~= name then
		p.countdown = name
		p.cooldown:SetCountdownFont(name)
		p.inked = nil
	end
	CountdownInk(p)
end

local Fit

-- Applies the slim or full frame, and fits the gloss and heal strip inside it.
local function Frames(button, p)
	local slim = Slim(p.o)
	local laid = p.slim ~= slim or p.framed ~= p.size
	p.slim, p.framed = slim, p.size
	if laid then
		p.slot:Set({ size = p.size, slim = slim or nil, button = true, row = p.row })
		local rim = Rim(p)
		p.gloss:ClearAllPoints()
		p.gloss:SetPoint("TOPLEFT", button, "TOPLEFT", rim, -rim)
		p.gloss:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -rim, rim)
		if fit.strips[button] then Fit.Seat(fit.strips[button], button, p) end
	end
	if laid then Face(p, true) end
	Shown(p.gloss, Glossy(p))
end

function Button.Size(button, size, deferReword)
	local p = P[button]
	if not p or p.size == size then return false end
	local resized = false
	ns.Safe(p, function()
		button:SetSize(size, size)
		if p.size == size then return end
		p.size = size
		resized = true
		Frames(button, p)
		if not deferReword then Skin.Reword() end
		Countdown(p)
		if p.proc then
			p.proc:SetSize(size * BT.proc, size * BT.proc)
			local start = BT.procStart * size / BT.size
			p.proc.start:SetSize(start, start)
		end
		if p.armed then p.armed:Size(size) end
		if p.afford then p.afford:Size(size) end
		if p.cast then p.cast:Size(size) end
		Events().Refresh(button)
	end)
	return resized
end

function Button.Row(button, row)
	local p = P[button]
	row = row and true or nil
	if not p or p.row == row then return end
	p.row = row
	ns.Safe(p, function()
		p.slot:Set({ size = p.size, slim = p.slim or nil, button = true, row = row })
		GameLights(p)
	end)
end

local function Lock(button, o)
	local lock, pickup = o.lock and true or false, o.pickup or nil
	if button:GetAttribute("shy-lock") ~= lock then button:SetAttribute("shy-lock", lock) end
	if button:GetAttribute("shy-pickup") ~= pickup then button:SetAttribute("shy-pickup", pickup) end
end

function Button.Apply(button, opts)
	local p = P[button]
	if not p then return end
	local o, changed = p.o, not p.applied
	for _, key in ipairs(OPTS) do
		if o[key] ~= opts[key] then
			o[key] = opts[key]
			changed = true
		end
	end
	if not changed then return end
	p.applied = true
	p.cooldown:SetHideCountdownNumbers(not o.numbers)
	Countdown(p)
	Frames(button, p)
	if p.afford then p.afford.dressed = nil end
	ns.Safe(o, function() Lock(button, o) end)
	Events().Wants(button)
	Events().Refresh(button)
end

-- The layout changed, which "auto" frames depend on.
Shy:On("SHY_CONSOLE", Shy.Clocked("ShyBars: the console", function()
	for button, p in pairs(P) do
		if p.applied and p.o.frames == "auto" and p.slim ~= Slim(p.o) then Frames(button, p) end
	end
end))

function Button.Relock(button, lock, pickup)
	local p = P[button]
	if not (p and p.applied) or (p.o.lock == lock and p.o.pickup == pickup) then return end
	p.o.lock, p.o.pickup = lock, pickup
	ns.Safe(p.o, function() Lock(button, p.o) end)
end

-- Many parts are nil until first needed: charge, lost, flash, equipped, mask, proc, caret, armed, afford, cast, cut,
-- bind, new and hint.
function Button.Parts(button) return P[button] end

-- Whether the settings need this button's range.
function Button.Ranged(button)
	local p = P[button]
	return p ~= nil and p.o.range ~= "off" and p.o.range ~= nil
end

function Button.Release(button)
	local p = P[button]
	if p and p.ui then
		C_ActionBar.UnregisterActionUIButton(button)
		p.ui = nil
	end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function Action(button)
	local st = Events().S[button]
	return st and st.action
end

-- Reads the button's key bind. Kept apart from Keys, which also runs on every range change.
local function Caption(button, p)
	local key = p.o.keys and button.command and (GetBindingKey(button.command)) or nil
	if key ~= p.bound or p.caption == nil then
		p.bound = key
		p.caption = Skin.KeyCaption(key) or false
	end
end

-- Draws the key text, red out of range. A button with no key shows a dot if its action has a range.
local function Keys(button, p)
	local o = p.o
	local caption = p.caption or nil
	local ranged = o.range ~= "off" and o.range ~= nil and p.has
	local checks, inRange = Plain(p.checks), Plain(p.inRange)
	local far = ranged and checks == true and inRange == false
	local text = caption
	if not text and o.keys and ranged and checks == true then text = K.dot end
	local label = kit:KeyLabel(button, text)
	p.key = label
	-- Changing the font size resets the color, so set it again then too.
	if p.keyFar ~= far or p.keySize ~= label.shySize then
		p.keyFar, p.keySize = far, label.shySize
		if far then
			label:SetTextColor(RED_FONT_COLOR:GetRGB())
		else
			local ink = C.text
			label:SetTextColor(ink[1], ink[2], ink[3])
		end
	end
	Alpha(label, p.has and 1 or BT.keyEmpty)
end

-- The macro name.
local function Name(button, p, action)
	local text
	if p.o.macros and p.has then
		local uses = C_ActionBar.UsesActionText(action)
		if issecretvalue(uses) or uses then text = C_ActionBar.GetActionText(action) end
	end
	p.nameText = text
	p.name = kit:NameLabel(button, text, p.count, p.said)
end

-- Draws the count. p.said is what NameLabel uses to leave room for it: "" if the action can never have a count, since a
-- secret one would look like it needs room.
local function CountText(p, action)
	local said = ""
	if p.o.counts and p.has then
		said = C_ActionBar.GetActionDisplayCount(action)
		if not issecretvalue(said) and said == nil then said = "" end
	end
	if issecretvalue(said) then
		p.countSaid = nil
		p.count:SetText(said)
	elseif p.countSaid ~= said then
		p.countSaid = said
		p.count:SetText(said)
	end
	if p.has and Skin.Counted(action) then p.said = said else p.said = "" end
end

-- The count sits next to the macro name, so the name has to be laid out again.
local function Count(button, p, action)
	CountText(p, action)
	kit:NameLabel(button, p.nameText, p.count, p.said)
end

-- Whether the spell has charges. GetSpellCharges returns nil if it doesn't.
local function Charged(spell)
	if spell == nil then return false end
	local info = C_Spell.GetSpellCharges(spell)
	if issecretvalue(info) then return true end
	return info ~= nil
end

-- Returns the cooldown frame for recharging ("charge") or loss of control ("lost"), making it the first time. It isn't
-- protected, so this is fine in combat.
local function Sweep(p, key)
	local cd = p[key]
	if cd then return cd end
	cd = CreateFrame("Cooldown", nil, p.button, "CooldownFrameTemplate")
	Seat(p, cd, key == "charge" and "charge" or "inset")
	cd:SetUsingParentLevel(true)
	if key == "charge" then
		cd:SetDrawSwipe(false)
		cd:SetDrawEdge(true)
	else
		cd:SetDrawEdge(false)
		Slot.Swipe(cd, { color = BT.lost })
	end
	cd:SetHideCountdownNumbers(true)
	p[key] = cd
	return cd
end

-- Whether you're stunned, silenced or similar.
local function Locked()
	local n = C_LossOfControl.GetActiveLossOfControlDataCount()
	return issecretvalue(n) or n > 0
end

local function Set(cd, d)
	if d then cd:SetCooldownFromDurationObject(d) else cd:Clear() end
end

-- only: "cooldown" for the cooldown and recharge, "lost" for loss of control, nil for all. Each duration read creates a
-- new object, so don't read more than needed.
local function Cooldowns(button, p, action, only)
	if not p.has then
		p.cooldown:Clear()
		if p.charge then p.charge:Clear() end
		if p.lost then p.lost:Clear() end
		return
	end
	if only ~= "lost" then
		Set(p.cooldown, C_ActionBar.GetActionCooldownDuration(action))
		if p.charged then
			Set(Sweep(p, "charge"), C_ActionBar.GetActionChargeDuration(action))
		elseif only == nil and p.charge then
			p.charge:Clear()
		end
	end
	if only ~= "cooldown" and (p.lost or Locked()) then
		Set(Sweep(p, "lost"), C_ActionBar.GetActionLossOfControlCooldownDuration(action))
	end
	CountdownInk(p)
	if tipped == button then Tip(button) end
end

-- Shows whether the action is queued, casting or repeating. "gold" uses a gold frame. "light" uses the checked highlight,
-- and blinks red for auto-attack and auto-shot.
local function State(button, p, action)
	local on, blink = false, false
	if p.has then
		local current, repeating = C_ActionBar.IsCurrentAction(action), C_ActionBar.IsAutoRepeatAction(action)
		if issecretvalue(current) or issecretvalue(repeating) then return end
		on = (current or repeating) and true or false
		local attack = C_ActionBar.IsAttackAction(action)
		blink = (repeating or (not issecretvalue(attack) and attack and current)) and true or false
	end
	if p.checkedOn ~= on then
		p.checkedOn = on
		if button:GetChecked() ~= on then button:SetChecked(on) end
	end
	local gold = p.o.active ~= "light"
	Alpha(p.checked, gold and 0 or 1)
	if gold then blink = false end
	if on and gold and not p.armed then p.armed = Skin.Armed(button, p.size) end
	if p.armed then p.armed:Lit(on and gold) end
	if p.blink ~= blink then
		p.blink = blink
		if blink and not p.flash then
			p.flash = Light(button, "ARTWORK", 4, p.gameLit and WHITE or UI.colors.bad, "flash")
		end
		if p.flash then
			p.flash:SetShown(blink)
			if not blink then Alpha(p.flash, 0) end
		end
		Events().Flashing(button, blink)
	end
end

local function Equipped(button, p, action)
	local worn = p.has and C_ActionBar.IsEquippedAction(action)
	if issecretvalue(worn) then return end
	if worn then
		Shown(EnsureEquipped(button, p), true)
	elseif p.equipped then
		Shown(p.equipped, false)
	end
end

-- Hides an empty button if the setting says so, except while you're dragging something. Uses alpha, which works in combat.
local function Empty(button, p)
	local shown = p.has or p.o.empty ~= "hide" or Events().Grid()
	Alpha(button, shown and 1 or 0)
end

local function Ink(p, color)
	if p.ink == color then return end
	p.ink = color
	p.icon:SetVertexColor(color.r, color.g, color.b)
end

-- Colors the icon: grey if unusable, blue without enough power, plus red out of range. An icon that's filling with power
-- isn't blue. p.ink is the last color set, or nil if a secret value chose it.
local function Tint(p)
	if not p.has then return Ink(p, INK.plain) end
	local usable, noMana = p.usable, p.noMana
	local checks, inRange = p.checks, p.inRange
	local ranged = p.o.range == "icon" and inRange ~= nil and checks ~= nil
	if ranged and not issecretvalue(checks) and not checks then ranged = false end
	if issecretvalue(usable) then
		p.ink = nil
		return p.icon:SetVertexColorFromBoolean(usable, INK.plain, INK.unusable)
	end
	local base = "plain"
	if not usable then
		if issecretvalue(noMana) then
			p.ink = nil
			return p.icon:SetVertexColorFromBoolean(noMana, INK.lacking, INK.unusable)
		end
		base = noMana and (p.filling and "plain" or "lacking") or "unusable"
	end
	if ranged and issecretvalue(inRange) then
		p.ink = nil
		return p.icon:SetVertexColorFromBoolean(inRange, INK[base], INK[base .. "Far"])
	end
	Ink(p, INK[(ranged and inRange == false) and base .. "Far" or base])
end

-- Shows how close you are to affording a spell. If the game says you can't afford it but you have enough of p.power, the
-- cost is something else, so the icon stays blue.
local function Afford(button, p)
	local filling = false
	local style = p.o.afford
	if style ~= "off" and style ~= nil and p.has and p.cost and p.noMana == true and p.usable == false then
		local power = UnitPower("player", p.power)
		filling = issecretvalue(power) or power < p.cost
	end
	local a = p.afford
	if filling then
		if not a then
			a = Skin.Afford(button, p.size)
			p.afford = a
		end
		if not a.dressed then
			a.dressed = true
			a:Dress(style, p.o.affordColor, p.power)
		end
		a:Most(p.cost)
		a:Value(UnitPower("player", p.power))
	end
	if a then a:Show(filling) end
	p.filling = filling
	short[button] = filling or nil
end

-- Without `usable` and `noMana`, asks the game.
function Button.Usable(button, usable, noMana)
	local p = P[button]
	if not p then return end
	if p.has and usable == nil then usable, noMana = C_ActionBar.IsUsableAction(Action(button)) end
	p.usable, p.noMana = usable, noMana
	Afford(button, p)
	Tint(p)
end

function Button.Range(button, inRange, checksRange)
	local p = P[button]
	if not p then return end
	p.inRange, p.checks = inRange, checksRange
	RingAlpha(p)
	Tint(p)
	if p.o.range ~= "off" then Keys(button, p) end
end

-- Your power changed. Updates every button that's filling.
function Button.Power()
	for button in pairs(short) do
		local p = P[button]
		p.afford:Value(UnitPower("player", p.power), K.smooth)
	end
end

function Button.Shorts() return next(short) ~= nil end

-- The glow around a button when a spell procs: a burst, then a loop. Both are flipbooks with the same grid.
local function Book(group, art, seconds)
	local book = group:CreateAnimation("FlipBook")
	book:SetDuration(seconds)
	book:SetFlipBookRows(K.procBook.rows)
	book:SetFlipBookColumns(K.procBook.columns)
	book:SetFlipBookFrames(K.procBook.frames)
	book:SetFlipBookFrameWidth(0)
	book:SetFlipBookFrameHeight(0)
	book:SetTarget(art)
	return book
end

local Started = Shy.Clocked("ShyBars: a proc's burst", function(self)
	local frame = self:GetParent()
	frame.start:SetAlpha(0)
	frame.art:SetAlpha(1)
	frame.loop:Play()
end)

local function Proc(button, p)
	local frame = CreateFrame("Frame", nil, button)
	frame:SetPoint("CENTER", button, "CENTER")
	frame:SetSize(p.size * BT.proc, p.size * BT.proc)
	frame:SetFrameLevel(button:GetFrameLevel() + K.words - 1)
	local art = frame:CreateTexture(nil, "ARTWORK")
	art:SetAllPoints(frame)
	art:SetAtlas(K.procArt)
	frame.art = art
	local start = frame:CreateTexture(nil, "ARTWORK")
	start:SetPoint("CENTER", frame, "CENTER")
	local wide = BT.procStart * p.size / BT.size
	start:SetSize(wide, wide)
	start:SetAtlas(K.procStartArt)
	frame.start = start
	local loop = frame:CreateAnimationGroup()
	loop:SetLooping("REPEAT")
	Book(loop, art, K.procBook.seconds)
	frame.loop = loop
	local burst = frame:CreateAnimationGroup()
	Book(burst, start, K.procBook.start)
	burst:SetScript("OnFinished", Started)
	frame.burst = burst
	frame:Hide()
	p.proc = frame
	kit:Tint(art, Theme.light)
	kit:Tint(start, Theme.light)
	return frame
end

function Button.Glow(button, on)
	local p = P[button]
	if not p then return end
	on = on and p.has or false
	if p.glow == on then return end
	p.glow = on
	local proc = p.proc
	if on then
		proc = proc or Proc(button, p)
		proc:Show()
		proc.art:SetAlpha(0)
		proc.start:SetAlpha(1)
		proc.burst:Play()
	elseif proc then
		proc.burst:Stop()
		proc.loop:Stop()
		proc:Hide()
	end
end

function Button.Blink(button, lit)
	local p = P[button]
	if p and p.flash then Alpha(p.flash, lit and 1 or 0) end
end

-- Whether the button casts a spell, directly, through a macro or in its flyout.
function Button.Holds(button, spell)
	local p = P[button]
	if not (p and p.has) then return false end
	local kind, id, sub = p.kind, p.id, p.sub
	if id == nil then return false end
	if kind == "spell" or (kind == "macro" and sub == "spell") then return id == spell end
	if kind == "flyout" then return C_Flyout.FlyoutHasSpell(id, spell) == true end
	return false
end

-- Sets the proc glow when the button is redrawn. Later changes come from Events.lua.
local function Lit(button, p)
	local on = false
	if p.has and p.id ~= nil then
		if p.kind == "spell" or (p.kind == "macro" and p.sub == "spell") then
			on = Plain(C_SpellActivationOverlay.IsSpellOverlayed(p.id)) == true
		elseif p.kind == "flyout" then
			for spell in pairs(Events().glows) do
				if Button.Holds(button, spell) then on = true end
			end
		end
	end
	Button.Glow(button, on)
end

-- The small arrow on a flyout button.
local function Caret(button, p)
	local flyout = p.kind == "flyout" and p.id ~= nil
	if not flyout then
		if p.caret then p.caret:Hide() end
		return
	end
	Flyout(p.id)
	local caret = p.caret
	if not caret then
		caret = p.words:CreateTexture(nil, "OVERLAY")
		UI.Mipped(caret, Skin.GLYPH.caret)
		p.caret = caret
	end
	local way = WAYS[button:GetAttribute("flyoutDirection")] or WAYS.UP
	local size = floor(p.size * K.caret + 0.5)
	caret:SetSize(size, size)
	caret:ClearAllPoints()
	caret:SetPoint(way.point, button, way.point)
	caret:SetRotation(way.turn)
	local lit = C.lit
	caret:SetVertexColor(lit[1], lit[2], lit[3])
	caret:Show()
end

local function Picture(p, action)
	local texture = C_ActionBar.GetActionTexture(action)
	if issecretvalue(texture) then
		p.texture = nil
	elseif p.texture == texture then
		return
	else
		p.texture = texture
	end
	p.icon:SetTexture(texture)
end

-- What Events.Part can redraw.
local PARTS = {
	-- For a stance or form change, which can change an icon like Attack's.
	icon = function(_, p, action) if p.has and action ~= nil then Picture(p, action) end end,
	cooldown = function(button, p, action) Cooldowns(button, p, action, "cooldown") end,
	lost = function(button, p, action) Cooldowns(button, p, action, "lost") end,
	state = State,
	count = Count,
	usable = function(button, p) Button.Usable(button) Empty(button, p) end,
	keys = function(button, p)
		Caption(button, p)
		Keys(button, p)
	end,
	equipped = Equipped,
	fit = function(button, p, action) Fit.Button(button, p, action) end,
}

function Button.Part(button, part)
	local p = P[button]
	if not p then return end
	PARTS[part](button, p, Action(button))
end

-- Redraws everything on the button.
function Button.Draw(button)
	local p = P[button]
	if not p then return end
	if p.themeDirty then
		p.themeDirty, p.inked, p.keyFar = nil, nil, nil
		Paint(button)
	end
	local action = Action(button)
	local has = false
	if action ~= nil then
		has = C_ActionBar.HasAction(action)
		if issecretvalue(has) then has = true end
		has = has and true or false
	end
	p.has = has
	local kind, id, sub
	if has then
		kind, id, sub = GetActionInfo(action)
		kind, id, sub = Plain(kind), Plain(id), Plain(sub)
	end
	p.kind, p.id, p.sub = kind, id, sub
	local spell = (kind == "spell" or (kind == "macro" and sub == "spell")) and id or nil
	p.cost, p.power = Skin.Cost(spell)
	p.charged = Charged(spell)
	if has then
		Picture(p, action)
		Shown(p.icon, true)
	else
		Shown(p.icon, false)
	end
	p.slot:Empty(not has)
	if action ~= nil and p.ui ~= action then
		p.ui = action
		C_ActionBar.RegisterActionUIButton(button, action, p.cooldown)
	end
	-- The range it has is for the old slot.
	if p.drawn ~= action then
		p.drawn = action
		p.inRange, p.checks = nil, nil
	end
	Empty(button, p)
	Caption(button, p)
	Keys(button, p)
	CountText(p, action)   -- before Name, which makes room for it
	Name(button, p, action)
	Cooldowns(button, p, action)
	State(button, p, action)
	Button.Usable(button)
	Button.Range(button, p.inRange, p.checks)
	Equipped(button, p, action)
	Lit(button, p)
	Caret(button, p)
	Fit.Button(button, p, action)
	New(button, p, action)
	Hint(button, p, action)
	Casting(button, p, action)
end

-- Hidden buttons are recolored when they next show. The TextOverlayContainer check skips flyout buttons.
Shy:On("SHY_THEME", Shy.Clocked("ShyBars: the theme", function()
	local S = Events().S
	for button, p in pairs(P) do
		if button.TextOverlayContainer then
			local st = S[button]
			if st and st.seen then
				p.themeDirty = nil
				Paint(button)
				p.inked, p.keyFar = nil, nil
				CountdownInk(p)
				if p.key and p.key:IsShown() then Keys(button, p) end
				if p.caret and p.caret:IsShown() then
					local lit = C.lit
					p.caret:SetVertexColor(lit[1], lit[2], lit[3])
				end
				if p.filling then Afford(button, p) end
			else
				p.themeDirty = true
				Events().Refresh(button)
			end
		end
	end
end))

---------------------------------------------------------------------------
-- The heal strip
---------------------------------------------------------------------------

-- Heals have a thin bar on the right edge. The green part is how much would land on whoever you'd heal, the red part how
-- much would be wasted. It only shows if they're hurt.
--
-- The bar's maximum is the size of the heal (Shy.Heals) and its value the health they're missing. The missing health can
-- be secret, so it goes straight to the bar.
Fit = {}
local fitEvents = CreateFrame("Frame")
local FIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEAL_PREDICTION", "UPDATE_MOUSEOVER_UNIT", "PLAYER_TARGET_CHANGED" }

-- Whether you can heal a unit. False if that's secret.
local function Helpable(unit)
	local there = UnitExists(unit)
	if there == nil or issecretvalue(there) or not there then return false end
	local help, dead = UnitCanAssist("player", unit), UnitIsDeadOrGhost(unit)
	if help == nil or dead == nil or issecretvalue(help) or issecretvalue(dead) then return false end
	return help and not dead
end

-- Returns who a heal would go to. Same order as the macros ShyKeys makes.
local function Whom()
	if Helpable("mouseover") then return "mouseover" end
	if Helpable("target") then return "target" end
	return "player"
end

function Fit.Draw()
	fit.waiting = false
	if fit.shown == 0 then return end
	local unit = Whom()
	fit.unit = unit
	local missing = UnitHealthMissing(unit, true)
	local hurt = UnitHealthPercent(unit, true, UI.HurtCurve())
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
	if unit == "mouseover" and not fit.polling then
		fit.polling = true
		C_Timer.After(K.fit.poll, Fit.Poll)
	end
end
Fit.Draw = Shy.Clocked("ShyBars: the heal fit", Fit.Draw)

-- UPDATE_MOUSEOVER_UNIT doesn't fire when the mouse leaves a unit, so check for that on a timer.
Fit.Poll = Shy.Clocked("ShyBars: the heal fit", function()
	fit.polling = false
	if fit.unit ~= "mouseover" or fit.shown == 0 then return end
	if not Helpable("mouseover") then return Fit.Draw() end
	fit.polling = true
	C_Timer.After(K.fit.poll, Fit.Poll)
end)

-- Redraws the strips once on the next frame.
function Fit.Mark()
	if fit.shown == 0 or fit.waiting then return end
	fit.waiting = true
	C_Timer.After(0, Fit.Draw)
end

fitEvents:SetScript("OnEvent", Shy.Clocked("ShyBars: the heal fit", function(_, _, unit)
	-- Skip other units. A mouseover unit can fire under another name, so that can't be skipped.
	local drawn = fit.unit
	if unit ~= nil and not issecretvalue(unit) and (drawn == "player" or drawn == "target") and unit ~= drawn then return end
	Fit.Mark()
end))

-- Places the strip inside the button's frame.
function Fit.Seat(strip, button, p)
	local rim, inset = Rim(p), K.fit.inset * p.size / BT.size
	strip:ClearAllPoints()
	strip:SetPoint("TOPRIGHT", button, "TOPRIGHT", -rim, -rim - inset)
	strip:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -rim, rim + inset)
end

function Fit.New(button, p)
	local F = K.fit
	local strip = CreateFrame("StatusBar", nil, button)
	Fit.Seat(strip, button, p)
	strip:SetWidth(F.width)
	strip:SetOrientation("VERTICAL")
	strip:SetFrameLevel(button:GetFrameLevel() + K.words - 1)   -- above the cooldown, below the text
	strip:SetStatusBarTexture(F.art)
	local good, bad = UI.colors.good, UI.colors.bad
	strip:SetStatusBarColor(good[1], good[2], good[3], 1)
	local track = strip:CreateTexture(nil, "BACKGROUND")
	track:SetAllPoints()
	track:SetTexture(F.art)
	track:SetVertexColor(bad[1], bad[2], bad[3], F.track)
	-- The shade and the dark line beside the strip keep it readable on bright icons.
	local shade = strip:CreateTexture(nil, "BACKGROUND", nil, -8)
	shade:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(shade, "HORIZONTAL", 0, 0, 0, 0, 0, 0, 0, F.shade)
	shade:SetPoint("TOPRIGHT", strip, "TOPRIGHT", 0, 0)
	shade:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", 0, 0)
	shade:SetWidth(F.shadeWidth)
	local seam = strip:CreateTexture(nil, "BORDER")
	seam:SetColorTexture(0, 0, 0, UI.SEAM_DARK)
	seam:SetPoint("TOPRIGHT", strip, "TOPLEFT", 0, 0)
	seam:SetPoint("BOTTOMRIGHT", strip, "BOTTOMLEFT", 0, 0)
	seam:SetWidth(1)
	strip:SetAlpha(0)
	fit.strips[button] = strip
	return strip
end

-- Returns how much the button's spell heals, or nil if it's off or not a single-target heal.
local function HealOn(p, action)
	if not (p.o.fit and p.has and action ~= nil and Shy.Heals.Present()) then return nil end
	local spell = C_ActionBar.GetSpell(action)
	if spell == nil or issecretvalue(spell) then return nil end
	return Shy.Heals.Size(spell)
end

-- Health events are only registered while a strip is in use.
local function Listen(on)
	if fit.listening == on then return end
	fit.listening = on
	for _, event in ipairs(FIT_EVENTS) do
		if on then fitEvents:RegisterEvent(event) else fitEvents:UnregisterEvent(event) end
	end
end

-- Adds or removes a button's strip for its current action.
function Fit.Button(button, p, action)
	local size = HealOn(p, action)
	local strip = fit.strips[button]
	local was = strip ~= nil and strip.size ~= nil
	if size then
		strip = strip or Fit.New(button, p)
		strip.size = size
		strip:Show()
	elseif strip and strip.size then
		strip.size = nil
		strip:Hide()
	end
	local now = size ~= nil
	if now ~= was then fit.shown = fit.shown + (now and 1 or -1) end
	Listen(fit.shown > 0)
	Fit.Mark()
end

-- Heal sizes changed, or an addon was turned on or off, which may be the one that provides them.
local function Again() Events().Part("fit") end
Shy:On("SHY_HEAL_SIZES", Shy.Clocked("ShyBars: the heal fit", Again))
Shy:On("SHY_SLEPT", Shy.Clocked("ShyBars: the heal fit", Again))
Shy:On("SHY_JOINED", Shy.Clocked("ShyBars: the heal fit", Again))
