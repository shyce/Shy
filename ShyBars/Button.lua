-- A button of ours: a secure action button standing in a Shy.Slot, fed by the one hub (Events.lua).
--
--   Button.New(bar, index) -> button   on bar.frame, named "ShyBars<bar.key>Button<index>"; out of a fight only
--   Button.SetSlot(button, slot)       the action slot it holds (waits for a fight's end)
--   Button.Size(button, size)          square, `size` across (waits for a fight's end)
--   Button.Apply(button, opts)         what it wears, live: keys, macros, counts, numbers (cooldown numbers),
--                                      range ("icon", "key", "off"), empty ("show", "hide"), lock, pickup
--                                      ("shift", "ctrl", "alt" or false: what lets you drag one off a locked bar),
--                                      gloss, frames ("auto", "slim", "full"), active ("gold", "light"), afford
--                                      ("fill", "bar", "off") and affordColor ("theme", "power"), fit (the heal
--                                      fit), casts (the cast fill), tips ("always", "calm": out of a fight, "never")
--   Button.Relock(button, lock, pickup)  only the lock and pickup key (the game's Lock Action Bars and its key)
--   Button.Pushed(spell, slot)         the game put a spell on a slot: its buttons wear the new mark
--   Button.Cast(what, spell)           your cast as the game tells it: "start", "channel", "stop", "channelStop", "cut"
--   Button.Row(button, row)            its bar has no bar art (bar.row, Bar.Art): the game's add-row art where the
--                                      slot wears the game's
--   Button.KEY_CLICK                   the mouse button a key's override click names (Keys.lua). A key acts as it
--                                      goes down while the game's "cast on key down" is on, else as it comes up.
--                                      The mouse acts as it comes up, always
--
-- What it shows, each on a channel of its own, as the kit draws a button's states (Skin.BUTTON):
--   the picture         tinted as the game tints it: grey while you can't use it, blue while you lack the power;
--                       red multiplied in while out of range ("icon")
--   out of range        that red, a red light round the slot ("icon"), and the key in the game's red ("icon", "key");
--                       a dot for a button with no key
--   short of power      the picture fills as your power comes in, dark where you're short ("fill"), or a slim bar
--                       under it ("bar"); else the game's blue
--   pressed             the slot's light
--   on                  queued, casting or on repeat: the kit's gold ("gold"), or your light with the game's red
--                       blink while you auto-attack or auto-shoot ("light")
--   worn                the game's green frame round an item you wear
--   a proc              the theme's light round it, bursting as it starts, while the game lights its spell
--   cooldowns           the sweep, its charge's edge and a loss of control's red sweep; its numbers
--   a heal              a strip up its edge: what of it would land on whoever you'd heal (fit)
--   your cast           the picture fills as it goes, a channel drains; red as it's cut off (casts)
--   a new spell         the theme's light round it until you point at it or use it
--   the spellbook       the theme's light while the spellbook or talents point at its spell
--   the slot            its frame slim or full (frames), its gloss
-- Values the game keeps secret are handed to setters, never compared.
--
-- Its click, drag and flyout run in restricted code (one header, ShyBarsFlyout): a flyout opens a row of our own
-- buttons, one for each spell of it you know, tinted and timed as the bars' own while it's open. The game's own flyout
-- is never asked.
-- In the game's Quick Keybind mode it binds its command as the game's own buttons do.
--
-- Drawn by the hub through: Draw(button), Part(button, part), Range(button, inRange, checksRange),
-- Usable(button, usable, noMana), Glow(button, on), Blink(button, lit), Holds(button, spell), Ranged(button),
-- Power(), Release(button), KeyDown(), Flyouts().

local ADDON, ns = ...
local UI, Skin, Slot, Theme = Shy.UI, Shy.Skin, Shy.Slot, Shy.Theme
local C = Skin.colors
local floor, max, min, pi = math.floor, math.max, math.min, math.pi

local Button = { KEY_CLICK = "Keybind" }
ns.Button = Button

local BT = Skin.BUTTON
local K = {
	procArt = "UI-HUD-ActionBar-Proc-Loop-Flipbook",       -- (ActionButtonSpellAlerts.xml)
	procStartArt = "UI-HUD-ActionBar-Proc-Start-Flipbook",
	procBook = { rows = 6, columns = 5, frames = 30, seconds = 1, start = 0.7 },
	flyoutMost = 12,                  -- the most spells a flyout opens
	flyoutGap = 2,
	caret = 0.24,                     -- a flyout's caret over the button's size
	words = 3,                        -- the words' layer over the button's
	countdownLeast = 0,               -- cooldown numbers from any length (milliseconds)
	dot = "\226\128\162",             -- with no key, out of range (U+2022: in the number face)
	-- The heal fit: a strip this wide up the button's right edge, in from its frame, clear of the words. track: the
	-- red under it; shade, shadeWidth: the dark behind it, so it reads on any picture. poll: seconds between looks for
	-- the friend under your mouse going.
	fit = { width = 3, inset = 2, track = 0.9, shade = 0.85, shadeWidth = 14, poll = 0.1, art = "Interface\\Buttons\\WHITE8X8" },
	smooth = Enum.StatusBarInterpolation.ExponentialEaseOut,
	bindIdle = 0.5,                   -- the game's Quick Keybind light on a button not under the mouse (QuickKeybind.lua)
	cut = 0.4,                        -- seconds a cast cut off stays red, fading
	rowPoll = 0.2,                    -- seconds between looks at the open flyout row's range and power
}
-- The picture's tints, as color objects the game can pick between when a value is secret: plain, lacking the power,
-- can't use; each again out of range.
local INK = {}
do
	local far = BT.far
	for name, c in pairs({ plain = { 1, 1, 1 }, lacking = BT.lacking, unusable = BT.unusable }) do
		INK[name] = CreateColor(c[1], c[2], c[3], 1)
		INK[name .. "Far"] = CreateColor(c[1] * far[1], c[2] * far[2], c[3] * far[3], 1)
	end
end
-- Which way a flyout opens: the caret's turn (it points down unturned) and its edge.
local WAYS = {
	UP = { turn = pi, point = "TOP" },
	DOWN = { turn = 0, point = "BOTTOM" },
	LEFT = { turn = -pi / 2, point = "LEFT" },
	RIGHT = { turn = pi / 2, point = "RIGHT" },
}
local OPTS = { "keys", "macros", "counts", "numbers", "range", "empty", "lock", "pickup", "gloss", "frames", "active",
	"afford", "affordColor", "fit", "casts", "tips" }

local kit = Skin.NewKit()
local P = {}          -- button -> its parts and what it was last given
local header          -- the restricted code's frame and the flyout's row
local flyouts = {}    -- flyout id -> the spells it opens, as the header holds them
local flyoutButtons = {}
local short = {}      -- buttons whose picture fills with your power now
local fit = { strips = {}, shown = 0 }   -- button -> its strip; how many show; the unit drawn; a draw waiting
local NONE = {}

local function Events() return ns.Events end


-- Plain: the alpha at once (and kept). Secret: the game picks.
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

-- (Shown or not, set only when it changes.)
local function Shown(region, on)
	if region.shyOn == on then return end
	region.shyOn = on
	region:SetShown(on)
end

-- The out-of-range ring as the button's range stands. (Nothing heard yet, or a spell with no range: no red.)
local function RingAlpha(p)
	local inRange, checks = p.inRange, p.checks
	local show = p.o.range == "icon" and p.has and inRange ~= nil and checks ~= nil
	if show and not issecretvalue(checks) and not checks then show = false end
	if show then Bool(p.ring, inRange, 0, 1) else Alpha(p.ring, 0) end
end

local function Plain(v)
	if issecretvalue(v) then return nil end
	return v
end

---------------------------------------------------------------------------
-- Restricted code
---------------------------------------------------------------------------

-- A key's click (Button.KEY_CLICK) leaves the game's own setting to say down or up; the mouse acts on the way up.
-- On a bar that casts on you with a right-click (shy-self, Paging.lua), a right-click on anything but a harmful spell
-- or item becomes the "self" button, whose unit is you (*unit-self).
-- A flyout opens our own row and nothing else happens, unless the mouse carries something: then the click places
-- it, as on any button. While the row is open, Escape closes it, and so does a click on another button of ours.
-- While the game's Quick Keybind mode is up (its frame, "quickbind"), a click casts nothing. One carrying something
-- still places it.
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

-- On a locked bar only the pickup key lets a button go; an empty one gives nothing.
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

-- Something dropped on it takes the slot; what was there comes onto the cursor.
local DROP = [[
	local action = self:GetAttribute("action")
	if kind and action then return "action", action end
	return false
]]

-- A spell picked from the row closes it. SHUT: Escape (its override, set as the row opens) or a click elsewhere.
local PICKED = [[ return nil, true ]]
local CLOSE = [[
	owner:Hide()
	owner:ClearBindings()
	FLYOUT_ON = nil
]]
local SHUT = CLOSE .. [[ return false ]]

---------------------------------------------------------------------------
-- The flyout's row
---------------------------------------------------------------------------

local function FlyoutTip(self)
	local spell = self:GetAttribute("spell")
	if not spell then return end
	UI.GameTipAt(self)
	GameTooltip:SetSpellByID(spell)
	GameTooltip:Show()
end
local tipped   -- the button of ours the game's tooltip stands over
local function TipOff()
	tipped = nil
	GameTooltip:Hide()
end

-- A row spell's cooldown, and its tint as the bars' own: grey while you can't cast it, blue while you lack the power,
-- red out of range of your target. What the game keeps secret it picks between itself.
local function RowCooldown(p, spell)
	local cooldown = C_Spell.GetSpellCooldownDuration(spell)
	if cooldown then p.cooldown:SetCooldownFromDurationObject(cooldown) else p.cooldown:Clear() end
end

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

-- While the row is open its spells follow the game: cooldowns as the game says they change, range and power on a
-- slow beat. Nothing runs while it's shut.
local row = {}
local function RowEach(fn)
	for _, b in ipairs(flyoutButtons) do
		local spell = b:IsShown() and b:GetAttribute("spell")
		if spell then fn(P[b], spell) end
	end
end

-- (Out of a fight: made as the first flyout asks for them.)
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

-- The spells a flyout opens, as you know them: one a spell, its best rank.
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

local function Record(id)
	local list = Spells(id, {})
	local was = flyouts[id]
	flyouts[id] = list
	for i = 1, #list do FlyoutButton(i) end
	local most = was and #was or 0
	header:SetAttribute("flyout-" .. id, #list)
	for i = 1, max(most, #list) do header:SetAttribute("flyout-" .. id .. "-" .. i, list[i]) end
end

-- Every flyout on a button, read again (spells learned, a flyout changed).
function Button.Flyouts()
	ns.Safe("shybars.flyouts", function()
		for id in pairs(flyouts) do Record(id) end
	end)
end

local function Flyout(id)
	if flyouts[id] then return end
	flyouts[id] = {}
	ns.Safe("shybars.flyouts", function()
		for known in pairs(flyouts) do Record(known) end
	end)
end

-- The game's "cast on key down", as the restricted code reads it.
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

-- (Shown with the row. Its beat stops while it's hidden and wakes as it shows.)
row.frame = CreateFrame("Frame", nil, header)
row.frame:SetScript("OnEvent", Shy.Clocked("ShyBars: the flyout's row", function() RowEach(RowCooldown) end))
row.frame:HookScript("OnShow", function(self) self:RegisterEvent("SPELL_UPDATE_COOLDOWN") end)
row.frame:HookScript("OnHide", function(self) self:UnregisterEvent("SPELL_UPDATE_COOLDOWN") end)
row.driver = Shy.Driver(row.frame, "ShyBars: the flyout's row", function()
	RowEach(RowTint)
	return true
end, nil, K.rowPoll)

-- (Escape's override clicks this while the row is open.)
local shut = CreateFrame("Button", "ShyBarsFlyoutClose", header, "SecureActionButtonTemplate")
shut:RegisterForClicks("AnyDown")
SecureHandlerWrapScript(shut, "OnClick", header, SHUT)
Button.shut = shut

-- What the restricted code can't ask: whether the mouse carries something, and a click away from the row. The
-- header takes neither in a fight. As one starts, nothing is carried, so a flyout opens its row as ever.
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
-- Making one
---------------------------------------------------------------------------

-- (Tooltips: always, out of a fight ("calm"), or never.)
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

-- (In Quick Keybind mode a mouse button other than left or right binds, as on the game's bars.)
local Pressed = Shy.Clocked("ShyBars: a key on a button", function(self, mouse, down)
	if mouse == Button.KEY_CLICK then
		self:SetButtonState(down and "PUSHED" or "NORMAL")
	elseif down and mouse ~= "LeftButton" and mouse ~= "RightButton" and KeybindFrames_InQuickKeybindMode() then
		QuickKeybindFrame:OnKeyDown(mouse)
	end
end)

-- (A click turns a check button's own checked state: read it again.)
local Unmark   -- (a new spell's mark, below)
local Clicked = Shy.Clocked("ShyBars: a button clicked", function(self)
	local p = P[self]
	if not p then return end
	if p.new then Unmark(self) end
	p.checkedOn = nil
	Button.Part(self, "state")
end)

-- (A page turned: the family's list of bars hears its slots the next frame, once for every button turned.)
local Moved = Shy.Clocked("ShyBars: a button's slot", function(self, name)
	if name ~= "action" then return end
	Events().Moved(self)
	Shy.Bars.Touch()
end)

-- piece: the slot's light it follows ("pushed", "checked", "flash": ours a glow, the game's own where the slot wears
-- the game's button art).
local function Light(button, layer, sublevel, color, piece)
	local t = button:CreateTexture(nil, layer, nil, sublevel)
	Slot.Follow(t, piece, button)
	t:SetBlendMode("BLEND")
	t:SetVertexColor(color[1], color[2], color[3])
	return t
end

-- A light's color with the alpha its state gave it: in the game a texture's color carries its alpha.
local function Hue(region, color)
	region:SetVertexColor(color[1], color[2], color[3], region.shyAlpha or 1)
end

local WHITE = { 1, 1, 1 }
local LIT = { "bind", "new", "hint" }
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

-- The game's button art: its lights are its own art (the checked one added, as the game has it), and the icon wears
-- its mask.
local function GameLights(p)
	local game = p.slot:GameArt() ~= nil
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

local function Paint(button)
	local p = P[button]
	local lit, on, bad = C.lit, C.on, UI.colors.bad
	local game = GameLights(p)
	if game then lit, on, bad = WHITE, WHITE, WHITE end
	Hue(p.pushed, lit)
	Hue(p.checked, on)
	if p.flash then Hue(p.flash, bad) end
	-- (Lights made as they are first needed: the Quick Keybind one, a new spell's, the spellbook's.)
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
		if p.ring.shyAlpha == nil then RingAlpha(p) end   -- (told by a secret: told again)
	end
	if p.proc then
		kit:Tint(p.proc.art, Theme.light)
		kit:Tint(p.proc.start, Theme.light)
	end
	if p.afford then p.afford.dressed = nil end
end

-- How far the slot's frame covers the picture now, slim or full, in the button's units.
local function Rim(p)
	return (p.slim and BT.slim or BT.rim) * p.size / BT.size
end

-- Slim frames: picked, or "auto": slim but where the bars stand in the console, whose ground the full frames were
-- drawn for.
local function Slim(o)
	if o.frames == "slim" then return true end
	if o.frames == "full" then return false end
	return not Shy.Console.Active()
end

---------------------------------------------------------------------------
-- New spells, the spellbook's pointer, your casts
---------------------------------------------------------------------------

-- A light made the first time it's needed (key: "new", "hint"), then shown or hidden.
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

-- A spell the game puts on a bar marks its slot, as the game's own buttons mark theirs: the theme's light round it
-- until you point at it or use it. A slot that comes to hold something else drops it.
local marked = {}   -- slot -> the spell put there

local function New(button, p, action)
	local spell = action ~= nil and marked[action]
	if spell and p.has and p.kind ~= nil and not Button.Holds(button, spell) then
		marked[action], spell = nil, nil
	end
	Sign(button, p, "new", spell and p.has or false, "glow")
end

-- The game says it put a spell on a slot (on a flyout there too).
function Button.Pushed(spell, slot)
	if spell == nil or slot == nil or issecretvalue(spell) or issecretvalue(slot) or slot <= 0 then return end
	marked[slot] = spell
end

-- The game flies a new spell's picture to its own main bar, hidden while ours are up. It lands on our button
-- instead, and doesn't show where no button of ours holds the slot. (The game still sets the slot as it lands.)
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

-- Pointed at or used: the mark goes, from every slot holding that spell.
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

-- The spellbook or talents point at a spell: its buttons light, as the game's own do.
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

-- The button you cast from fills as the cast goes, a channel draining, as the game's own show it; cut off, it flashes
-- red. Only a shown button holding the spell (an item's own spell, as the game matches it). The cooldown's sweep
-- waits under it while it fills.
local casting = {}   -- button -> true while it fills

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

-- A button drawn again: one whose slot or switch changed lets its fill go.
local function Casting(button, p, action)
	if casting[button] and (not p.o.casts or CastOf(p, action) ~= p.castSpell) then Unfill(button, p) end
end

-- Your cast as the game tells it (Events.lua): what starts fills, what ends lets go.
--   "start", "channel"   a cast or channel began
--   "stop"               a cast ended (done or stopped); "channelStop" a channel ended
--   "cut"                interrupted: either ends, and the buttons flash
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
-- The game's Quick Keybind mode
---------------------------------------------------------------------------

-- While it's up, every button of ours lights faintly and the one under the mouse fully, as the game's own do. The
-- one under the mouse takes the next key, mouse button or wheel turn for its command (Bar.lua gives it one). Empty
-- slots show (Events.Binding). A click casts nothing (CLICK).

-- (Made the first time the mode comes up. The game's mouseover art where the slot wears the game's.)
local function BindLight(button, lit)
	local p = P[button]
	if not p.bind then
		p.bind = Light(button, "OVERLAY", 0, C.lit, "checked")
		Paint(button)
	end
	p.bind:SetAlpha(lit and 1 or K.bindIdle)
	p.bind:Show()
end

-- (The game's frame asks the button under the mouse for this as a key is bound.)
local function BindTip(self, anchorToGameTooltip)
	QuickKeybindButtonTemplateMixin.QuickKeybindButtonSetTooltip(self, anchorToGameTooltip)
end

local function Wheel(_, delta)
	if KeybindFrames_InQuickKeybindMode() then QuickKeybindFrame:OnMouseWheel(delta) end
end

-- The action's own tooltip stands at the game's corner while the mode is up, clear of the key's.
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

-- (The wheel is taken only while the mode is up: elsewhere it zooms.)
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

	local slim = Slim(ns.T.db or NONE)
	local p = { size = size, slim = slim, framed = size, o = {}, button = button }
	P[button] = p
	p.icon = button:CreateTexture(nil, "BACKGROUND")
	p.icon:SetAllPoints(button)
	p.icon:SetTexCoord(BT.crop, 1 - BT.crop, BT.crop, 1 - BT.crop)
	-- Build the slot at its bar's actual size and frame style so Lay/Apply does not rebuild it.
	p.slot = Slot.New(button, { size = size, slim = slim or nil, button = true, row = bar.row or nil })
	p.row = bar.row or nil
	-- Soft highlight across the top of the picture, inside the frame (anchored once at initial Rim).
	p.gloss = button:CreateTexture(nil, "ARTWORK", nil, 0)
	UI.Mipped(p.gloss, UI.GLOSS)
	local rim = Rim(p)
	p.gloss:SetPoint("TOPLEFT", button, "TOPLEFT", rim, -rim)
	p.gloss:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -rim, rim)
	p.gloss:SetAlpha(BT.gloss)
	local glossy = (ns.T.db or NONE).gloss == true
	p.gloss:SetShown(glossy)
	p.gloss.shyOn = glossy

	-- (The recharge's and loss of control's sweeps are made when first needed: Sweep.)
	p.cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
	p.cooldown:SetAllPoints(p.icon)
	p.cooldown:SetUsingParentLevel(true)
	p.cooldown:SetDrawEdge(false)
	Slot.Swipe(p.cooldown)
	p.cooldown:SetMinimumCountdownDuration(K.countdownLeast)

	-- (The words stand over the cooldowns: the kit's labels go on TextOverlayContainer.)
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
	p.checked = Light(button, "ARTWORK", 5, on, "checked")
	if game then p.checked:SetBlendMode("ADD") end
	button:SetCheckedTexture(p.checked)
	if game then
		p.mask = button:CreateMaskTexture()
		Slot.Follow(p.mask, "iconMask", button)
		p.icon:AddMaskTexture(p.mask)
		EnsureEquipped(button, p)
	end
	-- Out of range: red ring around the slot. Rare textures (flash, equipped, mask) are created on first need.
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
-- Told by its bar
---------------------------------------------------------------------------

function Button.SetSlot(button, slot)
	ns.Safe(button, function()
		if button:GetAttribute("action") ~= slot then button:SetAttribute("action", slot) end
		-- OnAttributeChanged calls Events().Moved; only call it directly if the attribute was unchanged or did not fire.
		local st = Events().S[button]
		if not st or st.action ~= slot then Events().Moved(button) end
	end)
end

-- The cooldown's numbers in the theme's text color, once its words are made (with its first cooldown).
local function CountdownInk(p)
	if p.inked then return end
	local text = p.cooldown:GetCountdownFontString()
	if type(text) ~= "table" then return end
	p.inked = true
	local c = UI.colors.text
	text:SetTextColor(c[1], c[2], c[3])
end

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

local Fit   -- (the heal fit, below)

-- The slot's frame slim or full, and what stands inside it laid to match: the gloss, the heal fit's strip.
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
	Shown(p.gloss, p.o.gloss and true or false)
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

-- Whether its bar has no bar art (Bar.Art): the slot wears the game's add-row art then, where it wears the game's.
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

-- The console came or went: frames on "auto" follow it.
Shy:On("SHY_CONSOLE", Shy.Clocked("ShyBars: the console", function()
	for button, p in pairs(P) do
		if p.applied and p.o.frames == "auto" and p.slim ~= Slim(p.o) then Frames(button, p) end
	end
end))

-- Only its lock and pickup key, as the game's own settings turn (Apply sets the rest).
function Button.Relock(button, lock, pickup)
	local p = P[button]
	if not (p and p.applied) or (p.o.lock == lock and p.o.pickup == pickup) then return end
	p.o.lock, p.o.pickup = lock, pickup
	ns.Safe(p.o, function() Lock(button, p.o) end)
end

-- What a button is made of and was last given (icon, gloss, ring, cooldown, charge, lost, count, key, name, pushed,
-- checked, flash, equipped, mask, proc, caret, armed, afford; has, kind, id, cost, power, charged, slim): read it,
-- don't change it. charge, lost, flash, equipped, mask, proc, caret, armed and afford are nil until first needed.
function Button.Parts(button) return P[button] end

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

-- The key its command is bound to, read again only as the binds or the button change (Draw, the "keys" part): a
-- range change draws the key from what is kept.
local function Caption(button, p)
	local key = p.o.keys and button.command and (GetBindingKey(button.command)) or nil
	if key ~= p.bound or p.caption == nil then
		p.bound = key
		p.caption = Skin.KeyCaption(key) or false
	end
end

-- The key, at its top right, in the game's red out of range; a dot with no key while range is checked.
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
	-- (Set only as it turns, or as its font is set again, which brings the font's own color: the theme clears it.)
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

local function Name(button, p, action)
	local text
	if p.o.macros and p.has then
		local uses = C_ActionBar.UsesActionText(action)
		if issecretvalue(uses) or uses then text = C_ActionBar.GetActionText(action) end
	end
	p.nameText = text
	p.name = kit:NameLabel(button, text, p.count, p.said)
end

-- (What the count says is kept, so the name needn't read it back. Something that can't show a count tells the name
-- "", whatever the game's secret says: its name keeps the whole foot.)
local function CountText(p, action)
	local said = ""
	if p.o.counts and p.has then
		said = C_ActionBar.GetActionDisplayCount(action)
		if not issecretvalue(said) and said == nil then said = "" end
	end
	-- (Set only as it changes; a secret is handed on every time.)
	if issecretvalue(said) then
		p.countSaid = nil
		p.count:SetText(said)
	elseif p.countSaid ~= said then
		p.countSaid = said
		p.count:SetText(said)
	end
	if p.has and Skin.Counted(action) then p.said = said else p.said = "" end
end

-- The count shares the foot with the name, so the name makes room for it (Kit:NameLabel).
local function Count(button, p, action)
	CountText(p, action)
	kit:NameLabel(button, p.nameText, p.count, p.said)
end

-- Does the spell gather charges? Only such a spell has a recharge to show. The game answers nil for the rest,
-- so nothing is made for them.
local function Charged(spell)
	if spell == nil then return false end
	local info = C_Spell.GetSpellCharges(spell)
	if issecretvalue(info) then return true end
	return info ~= nil
end

-- The recharge's sweep ("charge") or loss of control's ("lost"), made the first time a button needs it. Most never do.
-- (Not protected: made in a fight too, as a proc's light is.)
local function Sweep(p, key)
	local cd = p[key]
	if cd then return cd end
	cd = CreateFrame("Cooldown", nil, p.button, "CooldownFrameTemplate")
	cd:SetAllPoints(p.icon)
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

-- Under a loss of control now? Only then does a button with no sweep for it need one.
local function Locked()
	local n = C_LossOfControl.GetActiveLossOfControlDataCount()
	return issecretvalue(n) or n > 0
end

local function Set(cd, d)
	if d then cd:SetCooldownFromDurationObject(d) else cd:Clear() end
end

-- The sweeps. Each duration the game gives is a new object, so read only what can have changed.
--   only nil          all three (a button drawn whole)
--   only "cooldown"   the cooldown, and the recharge of a spell with charges
--   only "lost"       loss of control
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
	-- (In gold the gold says it alone: your light and the red blink put away.)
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

-- An empty button shows while it may take something: always ("show"), or while the game shows every slot.
local function Empty(button, p)
	local shown = p.has or p.o.empty ~= "hide" or Events().Grid()
	Alpha(button, shown and 1 or 0)
end

-- The picture's tint, as the game's own buttons have it, with out of range's red multiplied in ("icon"). A picture
-- filling with your power ("fill") is clear. What the game keeps secret it picks between itself.
local function Ink(p, color)
	if p.ink == color then return end
	p.ink = color
	p.icon:SetVertexColor(color.r, color.g, color.b)
end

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

-- Short of power: the picture fills as it comes in ("fill"), or a bar under it ("bar"). Only for a spell whose cost
-- is known and more than you have: one the game says you lack the power for, though you have it, keeps the game's
-- blue (its cost is something else).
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

-- Your power changed: every picture filling with it follows, smoothly.
function Button.Power()
	for button in pairs(short) do
		local p = P[button]
		p.afford:Value(UnitPower("player", p.power), K.smooth)
	end
end

function Button.Shorts() return next(short) ~= nil end

-- The game lights a spell: the theme's light round the button, bursting as it starts, then looping.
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

-- The auto-attack blink, as the game's: lit, then dark.
function Button.Blink(button, lit)
	local p = P[button]
	if p and p.flash then Alpha(p.flash, lit and 1 or 0) end
end

function Button.Holds(button, spell)
	local p = P[button]
	if not (p and p.has) then return false end
	local kind, id, sub = p.kind, p.id, p.sub
	if id == nil then return false end
	if kind == "spell" or (kind == "macro" and sub == "spell") then return id == spell end
	if kind == "flyout" then return C_Flyout.FlyoutHasSpell(id, spell) == true end
	return false
end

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

-- The picture, set only as it changes; a secret is handed on every time.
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

local PARTS = {
	-- (A form taken: the game sets only the picture again, as an attack's turns with the form.)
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
	-- (A slot new to it: its range is heard again.)
	if p.drawn ~= action then
		p.drawn = action
		p.inRange, p.checks = nil, nil
	end
	Empty(button, p)
	Caption(button, p)
	Keys(button, p)
	CountText(p, action)   -- (before the name, which makes room for it)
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

-- A theme swap recolors what shows now; a button out of sight defers repainting until it shows.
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
-- The heal fit
---------------------------------------------------------------------------

-- A heal's button carries a strip up its right edge, inside the frame, clear of the words on it. Filled from the
-- foot, mint is what of it would land on the friend you'd cast it on (the one under your mouse, else your target,
-- else you), soft red what would be wasted. The heal's size is the family's (Shy.Heals). What is missing is the
-- game's, heals on their way counted, and goes to the strip unread, so it works in a fight. It shows only while
-- they're hurt. Nothing runs while no strip shows.
Fit = {}
local fitEvents = CreateFrame("Frame")
local FIT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEAL_PREDICTION", "UPDATE_MOUSEOVER_UNIT", "PLAYER_TARGET_CHANGED" }

local function Helpable(unit)
	local there = UnitExists(unit)
	if there == nil or issecretvalue(there) or not there then return false end
	local help, dead = UnitCanAssist("player", unit), UnitIsDeadOrGhost(unit)
	if help == nil or dead == nil or issecretvalue(help) or issecretvalue(dead) then return false end
	return help and not dead
end

-- Whom a heal key lands on: as the keys' own macros choose.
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

-- While it shows the friend under your mouse, a look now and then for them going: the game says when one comes
-- under it, not when one goes.
Fit.Poll = Shy.Clocked("ShyBars: the heal fit", function()
	fit.polling = false
	if fit.unit ~= "mouseover" or fit.shown == 0 then return end
	if not Helpable("mouseover") then return Fit.Draw() end
	fit.polling = true
	C_Timer.After(K.fit.poll, Fit.Poll)
end)

-- Drawn once on the next frame, however many changes come before it.
function Fit.Mark()
	if fit.shown == 0 or fit.waiting then return end
	fit.waiting = true
	C_Timer.After(0, Fit.Draw)
end

fitEvents:SetScript("OnEvent", Shy.Clocked("ShyBars: the heal fit", function(_, _, unit)
	-- (A change to someone else's health, while it's you or your target that is shown, changes nothing.)
	local drawn = fit.unit
	if unit ~= nil and not issecretvalue(unit) and (drawn == "player" or drawn == "target") and unit ~= drawn then return end
	Fit.Mark()
end))

-- Inside the frame, slim or full.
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
	strip:SetFrameLevel(button:GetFrameLevel() + K.words - 1)   -- (over the cooldown's sweep, under the words)
	strip:SetStatusBarTexture(F.art)
	local good, bad = UI.colors.good, UI.colors.bad
	strip:SetStatusBarColor(good[1], good[2], good[3], 1)
	local track = strip:CreateTexture(nil, "BACKGROUND")
	track:SetAllPoints()
	track:SetTexture(F.art)
	track:SetVertexColor(bad[1], bad[2], bad[3], F.track)
	-- A shade behind it, deepest at the edge and gone toward the middle, so it reads on any picture.
	local shade = strip:CreateTexture(nil, "BACKGROUND", nil, -8)
	shade:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(shade, "HORIZONTAL", 0, 0, 0, 0, 0, 0, 0, F.shade)
	shade:SetPoint("TOPRIGHT", strip, "TOPRIGHT", 0, 0)
	shade:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", 0, 0)
	shade:SetWidth(F.shadeWidth)
	-- A dark hairline beside it, so it stands off the picture.
	local seam = strip:CreateTexture(nil, "BORDER")
	seam:SetColorTexture(0, 0, 0, UI.SEAM_DARK)
	seam:SetPoint("TOPRIGHT", strip, "TOPLEFT", 0, 0)
	seam:SetPoint("BOTTOMRIGHT", strip, "BOTTOMLEFT", 0, 0)
	seam:SetWidth(1)
	strip:SetAlpha(0)
	fit.strips[button] = strip
	return strip
end

-- What one cast of the button's spell heals, while it's on; nil for anything that is no heal on one friend.
local function HealOn(p, action)
	if not (p.o.fit and p.has and action ~= nil and Shy.Heals.Present()) then return nil end
	local spell = C_ActionBar.GetSpell(action)
	if spell == nil or issecretvalue(spell) then return nil end
	return Shy.Heals.Size(spell)
end

local function Listen(on)
	if fit.listening == on then return end
	fit.listening = on
	for _, event in ipairs(FIT_EVENTS) do
		if on then fitEvents:RegisterEvent(event) else fitEvents:UnregisterEvent(event) end
	end
end

-- A button's strip as its slot and the switch say.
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

-- (Your heals' sizes changed, or what knows them came or went: every button's strip is set again.)
local function Again() Events().Part("fit") end
Shy:On("SHY_HEAL_SIZES", Shy.Clocked("ShyBars: the heal fit", Again))
Shy:On("SHY_SLEPT", Shy.Clocked("ShyBars: the heal fit", Again))
Shy:On("SHY_JOINED", Shy.Clocked("ShyBars: the heal fit", Again))
