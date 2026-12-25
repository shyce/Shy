-- Click casting. A click on a unit frame, or a key pressed while the mouse is on one, casts on that frame's unit.
--
-- Bindings are kept per class: T.db.clicks[class][input] = what.
--   input  mouse button 1 to 5 with modifiers: "1", "shift-1", "alt-ctrl-2". Modifiers go in alt, ctrl, shift order.
--          Anything else is a game binding key: "key:F", "key:CTRL-SHIFT-1", "key:BUTTON6".
--   what   a spell name (the highest rank you know), a spell ID (that rank only), "target", or "menu" (mouse only).
--
-- The frames are secure, so every change waits for the end of combat (ns.AfterCombat).
--   A click is set as frame attributes ("shift-type1" = "spell", "shift-spell1").
--   The frame swallows Mouse 3 to 5. Unbound ones press what their key does on your bars instead (C.Through).
--   A key can't be a frame attribute. There is one secure button per key (KEYS.helpers). Restricted code (ENTER,
--   LEAVE, LET_GO) hands it the frame's unit and binds the key only while the mouse is on the frame.
-- With "Cast on press" a bound click casts on the down. A button that can open the menu stays on the up, because a
-- menu opened on the down would take the up as a pick.

local ADDON, ns = ...
local T, F = ns.T, ns.Frames
local UI = Shy.UI

local C = {}
ns.Clicks = C

C.ICON = "Interface\\AddOns\\ShyFrames\\Media\\Click"

local MOUSE = { LeftButton = "1", RightButton = "2", MiddleButton = "3", Button4 = "4", Button5 = "5" }
local CLICK = { ["1"] = "LeftButton", ["2"] = "RightButton", ["3"] = "MiddleButton", ["4"] = "Button4", ["5"] = "Button5" }
local MOUSE_NAME = { ["1"] = "Left click", ["2"] = "Right click", ["3"] = "Middle click", ["4"] = "Button 4", ["5"] = "Button 5" }
local DEFAULT = { ["1"] = "target", ["2"] = "menu" }     -- an unbound button's action, whatever modifiers are held
local KINDS = { target = "target", menu = "togglemenu" } -- non-spell binding -> the button's type attribute
local NAMES = { target = "Target", menu = "Menu" }
local PICTURES = { target = "Interface\\AddOns\\ShyFrames\\Media\\ClickTarget", menu = "Interface\\AddOns\\ShyFrames\\Media\\ClickMenu" }

-- Returns a binding's icon: the spell's, or ours for target and menu. With nil, the click casting icon.
function C.Picture(what)
	if what == nil then return C.ICON end
	return PICTURES[what] or C_Spell.GetSpellTexture(what)
end

-- The click casting icon is three layers: a grey base in the theme's icon color, a gold spark and a white pointer.
-- A texture holds one file, so the spark and pointer are extra textures that copy its show, alpha and crop.
-- They hide while it shows any other picture. Other pictures aren't tinted.
local OWN = { 1, 1, 1 }
local OVER = { C.ICON .. "Spark", C.ICON .. "Pointer" }
local over = setmetatable({}, { __mode = "k" })   -- texture -> { on, shown, overlay textures }

local function Keep(o)
	local shown = o.on and o.shown
	for i = 1, #OVER do o[i]:SetShown(shown) end
end

local function Over(texture)
	local o = over[texture]
	if o then return o end
	local frame, layer, sub = texture:GetParent(), texture:GetDrawLayer()
	o = { shown = texture:IsShown() }
	for i, file in ipairs(OVER) do
		local t = frame:CreateTexture(nil, layer, nil, math.min(7, sub + i))
		t:SetAllPoints(texture)
		t:SetAlpha(texture:GetAlpha())
		t:SetTexCoord(texture:GetTexCoord())
		UI.Mipped(t, file)
		o[i] = t
	end
	over[texture] = o
	hooksecurefunc(texture, "Show", function() o.shown = true Keep(o) end)
	hooksecurefunc(texture, "Hide", function() o.shown = false Keep(o) end)
	hooksecurefunc(texture, "SetShown", function(_, shown) o.shown = shown and true or false Keep(o) end)
	hooksecurefunc(texture, "SetAlpha", function(_, a) for i = 1, #OVER do o[i]:SetAlpha(a) end end)
	hooksecurefunc(texture, "SetTexCoord", function(_, ...) for i = 1, #OVER do o[i]:SetTexCoord(...) end end)
	return o
end

function C.Lay(texture, what)
	UI.Mipped(texture, C.Picture(what))
	UI.Tint(texture, what == nil and Shy.Theme.icon or OWN)
	local o = what == nil and Over(texture) or over[texture]
	if o then
		o.on = what == nil
		Keep(o)
	end
end
-- Keys that can't be a binding alone: modifiers, and keys the game keeps.
local NO_KEY = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, LMETA = true, RMETA = true,
	ESCAPE = true, PRINTSCREEN = true, UNKNOWN = true }
local KEY = "key:"

-- Your class's saved bindings, input -> what. Created on first use.
function C.Binds()
	local class = UnitClassBase("player") or "NONE"
	local all = T.db.clicks
	all[class] = all[class] or {}
	return all[class]
end

local function Held(upper)
	local held = (IsAltKeyDown() and "alt-" or "") .. (IsControlKeyDown() and "ctrl-" or "") .. (IsShiftKeyDown() and "shift-" or "")
	return upper and held:upper() or held
end

-- Returns the current click as an input. Buttons past the fifth are bound as keys, because the frames' clicks
-- only name five.
function C.Input(click)
	local n = MOUSE[click]
	if n then return Held() .. n end
	local extra = click and click:match("^Button(%d+)$")
	if extra then return KEY .. Held(true) .. "BUTTON" .. extra end
	return nil
end

-- Returns the pressed key as an input, or nil for a modifier or reserved key (Shift, Escape).
function C.KeyInput(key)
	if not key or NO_KEY[key] then return nil end
	return KEY .. Held(true) .. key
end

-- Splits an input. Returns its modifiers ("alt-ctrl-", lower case), its mouse button number, and its key.
local function Parts(input)
	if input:sub(1, #KEY) == KEY then
		local rest, mods = input:sub(#KEY + 1), ""
		for _, mod in ipairs({ "ALT-", "CTRL-", "SHIFT-" }) do
			if rest:sub(1, #mod) == mod and #rest > #mod then
				mods, rest = mods .. mod:lower(), rest:sub(#mod + 1)
			end
		end
		return mods, nil, rest
	end
	local mods, n = input:match("^([a-z%-]*)(%d)$")
	return mods or "", n, nil
end

local MOD_WORD = { alt = "Alt", ctrl = "Ctrl", shift = "Shift" }

-- An input in words: "Shift + Left click", "Ctrl + F", "Button 6".
function C.Words(input)
	local mods, n, key = Parts(input)
	local words = {}
	for mod in mods:gmatch("(%a+)%-") do words[#words + 1] = MOD_WORD[mod] end
	if n then
		words[#words + 1] = MOUSE_NAME[n]
	else
		local extra = key:match("^BUTTON(%d+)$")
		words[#words + 1] = extra and ("Button " .. extra) or GetBindingText(key)
	end
	return table.concat(words, " + ")
end

function C.Label(what)
	if what == nil then return "" end
	if NAMES[what] then return NAMES[what] end
	if type(what) == "number" then
		local name, rank = C_Spell.GetSpellName(what), C_Spell.GetSpellSubtext(what)
		if not name then return "" end
		if rank and rank ~= "" then return name .. " (" .. rank .. ")" end
		return name
	end
	return what
end

-- Every binding in list order: mouse first (by button, then modifiers), then keys by name. An unbound left and
-- right click are listed too, with `default` set. Returns { { input, what, default }, ... }.
function C.List()
	local binds, list = C.Binds(), {}
	for input, what in pairs(binds) do list[#list + 1] = { input = input, what = what } end
	for n, what in pairs(DEFAULT) do
		if binds[n] == nil then list[#list + 1] = { input = n, what = what, default = true } end
	end
	local function Rank(entry)
		local mods, n, key = Parts(entry.input)
		return n and 0 or 1, n or key, #mods, mods
	end
	table.sort(list, function(a, b)
		local ak, an, al, am = Rank(a)
		local bk, bn, bl, bm = Rank(b)
		if ak ~= bk then return ak < bk end
		if an ~= bn then return an < bn end
		if al ~= bl then return al < bl end
		return am < bm
	end)
	return list
end

-- Returns the inputs bound to a spell, by name or by `id` for one rank, in list order.
function C.Of(name, id)
	local list = {}
	for _, entry in ipairs(C.List()) do
		if not entry.default and (entry.what == name or entry.what == id) then list[#list + 1] = entry.input end
	end
	return list
end

-- How each mouse button registers for clicks. All on the up, unless cast on press is on and a click casts a spell.
-- Then all five go on the down except the ones that can open the menu.
function C.Registered(binds)
	local spell, menu = false, { ["2"] = true }
	for input, what in pairs(binds) do
		local _, n = Parts(input)
		if n then
			if what == "menu" then menu[n] = true elseif not KINDS[what] then spell = true end
		end
	end
	if not (spell and T.db.press) then return { "AnyUp" } end
	local list = {}
	for _, n in ipairs({ "1", "2", "3", "4", "5" }) do list[#list + 1] = CLICK[n] .. (menu[n] and "Up" or "Down") end
	return list
end

-- Mouse 3 to 5 over a frame go to the frame, never to their key binding. An unbound one presses that key's bar
-- button instead, so a key's heal lands on the frame's unit.
local HELD = { "", "alt-", "ctrl-", "shift-", "alt-ctrl-", "alt-shift-", "ctrl-shift-", "alt-ctrl-shift-" }

-- Returns the button name a binding presses and the mouse button to press it with, or nil.
local function Pressed(command)
	local bar, _, cell = Shy.Bars.ByCommand(command)
	if bar and bar.kind == "action" then
		local name = cell and cell.button and cell.button:GetName()
		if name then return name, "LeftButton" end
		return nil
	end
	return command:match("^CLICK ([^:]+):(.+)$")
end

-- Unbound Mouse 3 to 5 with any modifiers. Returns input -> a macro that presses their key's button, and the whole
-- set as one line to tell whether it changed. The macro presses on the down or up as your bars do.
local wearing = ""      -- the Mouse 3 to 5 line last applied
function C.Through(binds)
	local through, said = {}, {}
	local down = GetCVarBool("ActionButtonUseKeyDown") and " 1" or ""
	for n = 3, 5 do
		for _, held in ipairs(HELD) do
			local input = held .. n
			if binds[input] == nil then
				local name, click = Pressed(GetBindingAction(held:upper() .. "BUTTON" .. n) or "")
				if name then
					through[input] = ("/click %s %s%s"):format(name, click, down)
					said[#said + 1] = input .. "=" .. through[input]
				end
			end
		end
	end
	return through, table.concat(said, ";")
end

local worn = setmetatable({}, { __mode = "k" })   -- a frame's button -> the attributes it was given

local function Dress(button, binds, clicks, through)
	-- Without these the frame's "*type1" and "*type2" attributes apply again.
	for _, name in ipairs(worn[button] or {}) do button:SetAttribute(name, nil) end
	local set = {}
	for input, text in pairs(through) do
		local mods, n = Parts(input)
		button:SetAttribute(mods .. "type" .. n, "macro")
		button:SetAttribute(mods .. "macrotext" .. n, text)
		set[#set + 1] = mods .. "type" .. n
		set[#set + 1] = mods .. "macrotext" .. n
	end
	for input, what in pairs(binds) do
		local mods, n = Parts(input)
		if n then
			local kind = KINDS[what] or "spell"
			button:SetAttribute(mods .. "type" .. n, kind)
			set[#set + 1] = mods .. "type" .. n
			if kind == "spell" then
				button:SetAttribute(mods .. "spell" .. n, what)
				set[#set + 1] = mods .. "spell" .. n
			end
		end
	end
	worn[button] = set
	button:RegisterForClicks(unpack(clicks))
end

-- `lit` is the frame the mouse is on, kept in the header's restricted code. A frame can go away without OnLeave
-- (a member left). So it's released when the next frame is entered, or when it hides.
local KEYS = { helpers = {}, wrapped = setmetatable({}, { __mode = "k" }), guarded = setmetatable({}, { __mode = "k" }) }
local ENTER = [[
	if lit and lit ~= self then lit:ClearBindings() end
	lit = self
	local unit = self:GetAttribute("unit")
	for i = 1, control:GetAttribute("keys") or 0 do
		local helper = control:GetFrameRef("key" .. i)
		helper:SetAttribute("unit", unit)
		self:SetBindingClick(true, control:GetAttribute("key" .. i), helper:GetName(), "LeftButton")
	end
]]
local LEAVE = [[
	self:ClearBindings()
	if lit == self then lit = nil end
]]
-- Releases the keys when a frame hides while the mouse is on it. In combat only the game hides these frames, so this
-- runs as restricted code on a child frame of the button (KEYS.Guard). Out of combat our code can hide a frame, and
-- the game doesn't allow our code to trigger restricted code. A normal hook releases the keys then, and the guard is
-- hidden. Hiding the guard after combat also runs this, but the button is still visible, so the keys are kept.
local LET_GO = [[
	local button = self:GetParent()
	if button:IsVisible() then return end
	button:ClearBindings()
	if lit == button then lit = nil end
]]

-- Every clickable button: the frames', and the raid cells made so far.
function KEYS.Buttons()
	local out = {}
	for _, frame in ipairs(F.list) do out[#out + 1] = frame.button end
	if ns.Raid then
		for _, cell in ipairs(ns.Raid.cells) do out[#out + 1] = cell.button end
	end
	return out
end

function KEYS.Guard(button, header)
	local guard = CreateFrame("Frame", nil, button, "SecureFrameTemplate")
	guard:Hide()
	RegisterStateDriver(guard, "visibility", "[combat] show; hide")
	SecureHandlerWrapScript(guard, "OnHide", header, LET_GO)
	button:HookScript("OnHide", function(self)
		if not InCombatLockdown() then ClearOverrideBindings(self) end
	end)
end

local function Keys(binds)
	if not KEYS.header then
		KEYS.header = CreateFrame("Frame", "ShyFramesKeys", UIParent, "SecureHandlerBaseTemplate")
	end
	local header = KEYS.header
	local list = {}
	for input, what in pairs(binds) do
		local _, n, key = Parts(input)
		if key and what ~= "menu" then list[#list + 1] = input end
	end
	table.sort(list)
	for i, input in ipairs(list) do
		local helper = KEYS.helpers[i]
		if not helper then
			helper = CreateFrame("Button", "ShyFramesKey" .. i, UIParent, "SecureActionButtonTemplate")
			helper:RegisterForClicks("AnyUp", "AnyDown")
			header:SetFrameRef("key" .. i, helper)
			KEYS.helpers[i] = helper
		end
		local what = binds[input]
		local kind = KINDS[what] or "spell"
		helper:SetAttribute("type", kind)
		helper:SetAttribute("spell", kind == "spell" and what or nil)
		header:SetAttribute("key" .. i, input:sub(#KEY + 1))
	end
	header:SetAttribute("keys", #list)
	for _, button in ipairs(KEYS.Buttons()) do
		if not KEYS.wrapped[button] then
			KEYS.wrapped[button] = true
			SecureHandlerWrapScript(button, "OnEnter", header, ENTER)
			SecureHandlerWrapScript(button, "OnLeave", header, LEAVE)
		end
		-- The guard is only needed once a key is bound.
		if #list > 0 and not KEYS.guarded[button] then
			KEYS.guarded[button] = true
			KEYS.Guard(button, header)
		end
		ClearOverrideBindings(button)   -- drops stale keys. The new ones bind when the mouse enters again.
	end
end

-- Applies the bindings to every frame, in one go after combat.
function C.Apply()
	ns.AfterCombat("clicks", function()
		local binds = C.Binds()
		local through, line = C.Through(binds)
		local clicks = C.Registered(binds)
		wearing = line
		for _, button in ipairs(KEYS.Buttons()) do Dress(button, binds, clicks, through) end
		Keys(binds)
	end)
end

local panels = {}
local undo                 -- your bindings before the last change

local function Copy(binds)
	local copy = {}
	for input, what in pairs(binds) do copy[input] = what end
	return copy
end

local function Sentence(input, what)
	local words = C.Words(input)
	if what == "target" then return words .. " targets." end
	if what == "menu" then return words .. " opens the menu." end
	return words .. " casts " .. C.Label(what) .. "."
end

local function Tell(text, input)
	for _, panel in ipairs(panels) do
		panel:Refresh()
		panel:Told(text, input)
		if panel.changed then panel.changed() end   -- the panel's owner redraws what it shows of them
	end
	Shy.Settings.Refresh()   -- the settings show the bound count
end

-- Binds an input, or frees it with nil. Every panel shows the change, and C.Undo can take it back.
-- Returns true, or false and the reason.
function C.Set(input, what)
	local binds = C.Binds()
	local before = binds[input]
	if before == what then return true end
	local _, n = Parts(input)
	if what == "menu" and not n then return false, "The menu needs a mouse click, not a key." end
	undo = Copy(binds)
	binds[input] = what
	C.Apply()
	local text
	if what ~= nil then
		text = Sentence(input, what)
		if before ~= nil and not NAMES[before] then text = text .. " It cast " .. C.Label(before) .. " before." end
	else
		text = C.Words(input) .. " is free again."
	end
	Tell(text, what ~= nil and input or nil)
	return true
end

function C.Undo()
	if not undo then return end
	local binds = C.Binds()
	wipe(binds)
	for input, what in pairs(undo) do binds[input] = what end
	undo = nil
	C.Apply()
	Tell("Back the way it was.")
end

-- The castable spells in your book by name. Returns { [name] = true }.
function C.Known()
	local known = {}
	local bank = Enum.SpellBookSpellBank.Player
	for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		if info and not info.isGuild and not info.offSpecID then
			for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
				local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
				if item and item.itemType == Enum.SpellBookItemType.Spell and item.name and not item.isPassive then
					known[item.name] = true
				end
			end
		end
	end
	return known
end

-- Starter healing clicks by class. Each click lists spells in order and the first you know wins. Left still
-- targets and right still opens the menu. Spells use English names, so other locales get no offer.
local STARTER = {
	PRIEST = {
		{ "shift-1", "Flash Heal", "Lesser Heal" }, { "ctrl-1", "Renew" }, { "alt-1", "Power Word: Shield" },
		{ "3", "Greater Heal", "Heal", "Lesser Heal" }, { "shift-2", "Dispel Magic" }, { "ctrl-2", "Abolish Disease", "Cure Disease" },
		{ "alt-2", "Prayer of Mending" },
	},
	DRUID = {
		{ "shift-1", "Regrowth" }, { "ctrl-1", "Rejuvenation" }, { "alt-1", "Lifebloom" }, { "3", "Healing Touch" },
		{ "shift-2", "Remove Curse" }, { "ctrl-2", "Abolish Poison", "Cure Poison" }, { "alt-2", "Wild Growth", "Nourish" },
	},
	SHAMAN = {
		{ "shift-1", "Lesser Healing Wave", "Healing Wave" }, { "ctrl-1", "Riptide" }, { "alt-1", "Earth Shield" },
		{ "3", "Healing Wave" }, { "shift-2", "Cure Poison" }, { "ctrl-2", "Cure Disease" }, { "alt-2", "Chain Heal" },
	},
	PALADIN = {
		{ "shift-1", "Flash of Light" }, { "ctrl-1", "Holy Shock" }, { "alt-1", "Sacred Shield", "Blessing of Protection" },
		{ "3", "Holy Light" }, { "shift-2", "Cleanse", "Purify" }, { "ctrl-2", "Beacon of Light" }, { "alt-2", "Lay on Hands" },
	},
}

-- The clicks the starter would add now: each free click of your class, with the first known spell no other took.
-- Returns { { input, spell }, ... }.
function C.Starter()
	local plan, list = STARTER[UnitClassBase("player") or ""], {}
	if not plan then return list end
	local binds, known, taken = C.Binds(), C.Known(), {}
	for _, what in pairs(binds) do taken[what] = true end
	for _, entry in ipairs(plan) do
		if binds[entry[1]] == nil then
			for i = 2, #entry do
				if known[entry[i]] and not taken[entry[i]] then
					taken[entry[i]] = true
					list[#list + 1] = { input = entry[1], spell = entry[i] }
					break
				end
			end
		end
	end
	return list
end

-- Binds the starter as one change, so Undo takes it all back.
function C.SetUp()
	local list = C.Starter()
	if #list == 0 then return end
	local binds = C.Binds()
	undo = Copy(binds)
	for _, entry in ipairs(list) do binds[entry.input] = entry.spell end
	C.Apply()
	Tell(#list .. " clicks set up for healing. Change any you like, or press Undo to take them all back.")
end

-- The bindings panel. One build serves the spellbook's click casting page (T:ClickPanel) and C.Window.

local P = { row = 36, icon = 28, head = 22, line = 36, flash = 0.8, quiet = 0.55 }
C.PANEL = P

local function Row(panel, i)
	local row = CreateFrame("Button", nil, panel)
	row:SetSize(panel.width, P.row - 4)   -- width is set again by panel:Fit
	row:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -(P.head + (i - 1) * P.row))
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(P.icon, P.icon)
	row.icon:SetPoint("LEFT")
	row.icon:SetTexCoord(unpack(UI.ICON_TRIM))
	-- One hover highlight from the icon's edge to the row's end. The slot's hover is off. A ring round the icon
	-- plus a band read as two things.
	row.slot = Shy.Slot.New(row, { to = row.icon, icon = row.icon, size = P.icon, hover = false })
	row.hot = row:CreateTexture(nil, "HIGHLIGHT")
	row.hot:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 4, 0)
	row.hot:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 2)
	UI.Paint(row.hot, UI.colors.hot, UI.HOVER.row)
	row.name = UI.Text(row, "", UI.TYPE.body)
	row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -1)
	row.name:SetWidth(panel.width - P.icon - 8 - 18)
	row.name:SetWordWrap(false)
	row.words = UI.Text(row, "", UI.TYPE.note, false, UI.colors.alert)
	row.words:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
	row.words:SetWidth(panel.width - P.icon - 8 - 18)
	row.words:SetWordWrap(false)
	row.cross = row:CreateTexture(nil, "OVERLAY")
	row.cross:SetSize(10, 10)
	row.cross:SetPoint("RIGHT", -4, 0)
	UI.Mipped(row.cross, Shy.MEDIA .. "GlyphClose")
	UI.Tint(row.cross, UI.colors.dim)
	row.cross:Hide()
	-- The new-binding flash is on a separate frame so its alpha can animate.
	local light = CreateFrame("Frame", nil, row)
	light:SetAllPoints()
	light:SetFrameLevel(row:GetFrameLevel())
	light:SetAlpha(0)
	local wash = light:CreateTexture(nil, "BACKGROUND")
	wash:SetAllPoints()
	wash:SetColorTexture(1, 1, 1, 1)
	UI.Tint(wash, Shy.Theme.Accent)
	row.lit = light:CreateAnimationGroup()
	local fade = row.lit:CreateAnimation("Alpha")
	fade:SetFromAlpha(0.5)
	fade:SetToAlpha(0)
	fade:SetDuration(P.flash)
	fade:SetSmoothing("OUT")
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnClick", function(self)
		local entry = self.entry
		if entry and not entry.default then C.Set(entry.input, nil) end
	end)
	row:SetScript("OnEnter", function(self)
		local entry = self.entry
		if not entry then return end
		self.cross:SetShown(not entry.default)
		panel:Say(entry.default and (Sentence(entry.input, entry.what) .. " Bind it to change that.")
			or (Sentence(entry.input, entry.what) .. " Click to clear it."))
	end)
	row:SetScript("OnLeave", function(self)
		self.cross:Hide()
		panel:Say(nil)
	end)
	return row
end

-- A panel on `parent`, laid out by panel:Fit. With nothing bound, the starter button takes the first free row.
--   panel:Fit(width, height)   sets its size, lays it out and draws it
--   panel:Refresh()
--   panel:Say(text | nil)      sets the line under the list. nil shows the last change again.
--   panel.changed              called after any binding change, for the panel's owner
function C.Panel(parent)
	local panel = CreateFrame("Frame", nil, parent)
	panel.width, panel.count, panel.offset = 1, 1, 0
	panel:EnableMouseWheel(true)
	local title = UI.Text(panel, "Your clicks and keys", UI.TYPE.label, true)
	title:SetPoint("TOPLEFT", 0, 0)
	panel.tally = UI.Text(panel, "", UI.TYPE.note, false, UI.colors.dim)
	panel.tally:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -2)
	panel.rows = {}
	panel.start = UI.Button(panel, "Set up healing clicks", 120, function() C.SetUp() end)
	panel.start:Hide()
	panel.undo = UI.Button(panel, "Undo", 52, function() C.Undo() end)
	panel.undo:Hide()
	panel.line = UI.Text(panel, "", UI.TYPE.body)
	panel.line:SetHeight(P.line)
	panel.line:SetJustifyV("MIDDLE")
	panel.line:SetWordWrap(true)
	local function Line()
		panel.line:SetText(panel.said or panel.last or panel.idle or "")
		local can = undo ~= nil and panel.said == nil
		panel.undo:SetShown(can)
		panel.line:SetWidth(panel.width - (can and 58 or 0))
	end
	function panel:Say(text)
		self.said = text
		Line()
	end
	function panel:Fit(width, height)
		self.width = width
		self.count = math.max(1, math.floor((height - P.head - 4 - P.line) / P.row))
		self.height = P.head + self.count * P.row + 4 + P.line
		self:SetSize(width, self.height)
		for i = #self.rows + 1, self.count do self.rows[i] = Row(self, i) end
		for i, row in ipairs(self.rows) do
			row:SetWidth(width)
			row.name:SetWidth(width - P.icon - 8 - 18)
			row.words:SetWidth(width - P.icon - 8 - 18)
			if i > self.count then row:Hide() end
		end
		local foot = P.head + self.count * P.row + 4
		self.line:ClearAllPoints()
		self.line:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -foot)
		self.undo:ClearAllPoints()
		self.undo:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -(foot + 6))
		self.start:SetWidth(width)
		self:Refresh()
	end

	function panel:Refresh()
		-- It can show before Fit gives it a size. That was an error on its first row in game.
		if not self.height then return end
		for i = #self.rows + 1, self.count do self.rows[i] = Row(self, i) end
		local list = C.List()
		-- Another character's bindings. The last change wasn't theirs.
		local binds = C.Binds()
		if self.of ~= binds then self.of, self.last = binds, nil end
		local bound = 0
		for _, entry in ipairs(list) do
			if not entry.default then bound = bound + 1 end
		end
		self.offset = math.max(0, math.min(self.offset, #list - self.count))
		local shown = 0
		for i = 1, self.count do
			local row = self.rows[i]
			local entry = list[self.offset + i]
			row.entry = entry
			row:SetShown(entry ~= nil)
			if entry then
				shown = i
				C.Lay(row.icon, entry.what)
				row.name:SetText(C.Label(entry.what))
				row.words:SetText(C.Words(entry.input))
				row:SetAlpha(entry.default and P.quiet or 1)
			end
		end
		self.tally:SetText(bound > 0 and (bound .. " bound") or "")
		local start = bound == 0 and shown < self.count and #C.Starter() > 0
		self.start:SetShown(start)
		if start then
			self.start:ClearAllPoints()
			self.start:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(P.head + shown * P.row + 4))
		end
		self.idle = bound == 0 and (self.how or "Nothing bound yet. Open your spellbook and press the click casting tab on its right edge.") or nil
		Line()
	end
	-- Shows a change on the line, then scrolls to its row and flashes it.
	function panel:Told(text, input)
		self.last = text
		if input then
			for index, entry in ipairs(C.List()) do
				if entry.input == input then
					if index <= self.offset or index > self.offset + self.count then
						self.offset = math.max(0, index - self.count)
						self:Refresh()
					end
					local row = self.rows[index - self.offset]
					if row and self:IsVisible() then
						row.lit:Stop()
						row.lit:Play()
					end
				end
			end
		end
		Line()
	end
	panel:SetScript("OnMouseWheel", function(self, delta)
		self.offset = math.max(0, self.offset - delta)
		self:Refresh()
	end)
	panel:SetScript("OnShow", function(self)
		self.said = nil
		self:Refresh()
	end)
	panels[#panels + 1] = panel
	return panel
end

-- C.Open goes to the spellbook's click casting page. Without that page the list sits alone in a small window.

local WIN = { pad = 16, width = 300, rows = 8, note = 44, book = 24, top = 0 }   -- top: the head's height, once made
local win, open
C.SAYS = {
	what = "What your clicks and keys cast on the frame under your mouse. Right-click one to clear it.",
	-- The spellbook isn't restyled, or the addon that restyles it is off.
	off = "To bind a spell, switch on Spellbook and talents under Skin. Its book has a click casting tab.",
	none = "Binding a spell needs the Skin addon. Its spellbook has a click casting tab.",
	-- The book is shut and only you can open it.
	book = "To bind a spell, open your spellbook and pick its click casting tab.",
	fight = "that opens once the fight is over.",
}

-- Whether the spellbook has a click casting page. That needs ShySkin with its spellbook on.
function C.Paged()
	local skin = Shy.addons.Skin
	if not skin then return false end
	if skin.ClickCasting then return true end
	local modules = skin.db and skin.db.modules
	return modules ~= nil and modules.spells ~= false and PlayerSpellsUtil ~= nil and PlayerSpellsUtil.OpenToSpellBookTab ~= nil
end

-- Whether a panel other than our window's is showing, which means the book's page is up.
local function Seated()
	for _, panel in ipairs(panels) do
		if not (win and panel == win.panel) and panel:IsVisible() then return true end
	end
	return false
end

-- Turns the open book to its click casting tab. Returns false while there's no such tab.
local function Turn()
	if Seated() then return true end
	local tab = ShySkinSpellClicks
	if not (tab and tab:IsVisible()) then return false end
	tab:Click()
	return true
end

local function Create()
	local top = UI.HEAD.window.line + UI.LINE
	win = UI.Window({
		id = "shyframes.clicks", portrait = "Interface\\Icons\\Spell_Holy_FlashHeal", name = "ShyFramesClicksWindow", title = "Click casting",
		width = WIN.width, height = 100,
		point = { "CENTER", "CENTER", 0, 60 },
		shown = function() return open end,
		grip = { flow = function() end, min = { WIN.width, 100 } },
		strata = "HIGH",
		onClose = function() open = false end,
		head = { size = "window", icon = C.ICON, title = "Click casting" },
	})
	if win.head and win.head.icon then C.Lay(win.head.icon) end
	local body = UI.Body(win)
	win.note = UI.Text(body, "", UI.TYPE.note, false, UI.colors.dim)
	win.note:SetPoint("TOPLEFT", WIN.pad, -(top + WIN.pad))
	win.note:SetSize(WIN.width - 2 * WIN.pad, WIN.note)
	win.note:SetJustifyH("LEFT")
	win.note:SetJustifyV("TOP")
	win.note:SetWordWrap(true)
	WIN.top = top
	win.panel = C.Panel(body)
	win.panel.how = "Nothing bound yet."
	-- Opens the book through the game's spellbook button. Clicking it from our code would open it tainted.
	win.book = UI.Button(body, "Open your spellbook", WIN.width - 2 * WIN.pad, function() C.Open() end)
	win.book:SetPrimary(true)
	if Shy.GameClick then
		Shy.GameClick.Dress(win.book, function() return C.Paged() and "spellbook" or nil end, { open = true })
	end
	local room = P.head + WIN.rows * P.row + 4 + P.line
	Shy.HUD.Made(win, WIN.width, top + WIN.pad + WIN.note + 6 + room + WIN.pad)
end

-- Lays out the note, the book button when wanted, and the list in the room left. The window keeps its size.
local function Lay(book)
	local y = WIN.top + WIN.pad + WIN.note + 6
	local room = P.head + WIN.rows * P.row + 4 + P.line
	win.book:SetShown(book)
	if book then
		win.book:ClearAllPoints()
		win.book:SetPoint("TOPLEFT", WIN.pad, -y)
		y, room = y + WIN.book + 8, room - WIN.book - 8
	end
	win.panel:ClearAllPoints()
	win.panel:SetPoint("TOPLEFT", WIN.pad, -y)
	win.panel:Fit(WIN.width - 2 * WIN.pad, room)
end

-- The list in a separate window, for when there's no page. `say` replaces the default hint. `book` shows the open
-- book button under the note.
function C.Window(say, book)
	if not win then Create() end
	win.note:SetText(C.SAYS.what .. " " .. (say or (Shy.addons.Skin and C.SAYS.off or C.SAYS.none)))
	Lay(book == true)
	open = true
	Shy.HUD.Update(win)
	win:Raise()
	win.panel:Refresh()
end

-- Whether the game's spellbook is up. Not loaded yet counts as shut.
local function BookUp()
	return PlayerSpellsFrame ~= nil and PlayerSpellsFrame:IsShown() == true
end

-- Opens click casting setup: the spellbook's click casting page, or C.Window where there's none.
-- Never opens the book itself. Its scripts would run tainted, and showing it writes action bar state. The setting's
-- button clicks the game's secure spellbook button first, then this runs. If the book is still shut, C.Window
-- offers that button.
function C.Open()
	if InCombatLockdown() then
		T:Print(C.SAYS.fight)
		return
	end
	if Shy.Hub and Shy.Hub.Close then Shy.Hub.Close() end
	if not C.Paged() then return C.Window() end
	local skin = Shy.addons.Skin
	if skin.ClickCasting then
		C.Close()
		return skin:ClickCasting()
	end
	if not BookUp() then return C.Window(C.SAYS.book, true) end
	C.Close()
	if Turn() then return end
	-- The book draws its tabs as it shows, so try again next frame.
	C_Timer.After(0, function()
		if not Turn() then C.Window() end
	end)
end

function C.Close()
	open = false
	if win then Shy.HUD.Update(win) end
end

function C.Listen()
	-- SHY_SPELLS fires only on a real change. Icons and the starter offer may differ.
	Shy:On("SHY_SPELLS", function()
		for _, panel in ipairs(panels) do
			if panel:IsVisible() then panel:Refresh() end
		end
	end)
	-- Key bindings or ActionButtonUseKeyDown changed what Mouse 3 to 5 press. A key layout binds many keys at once,
	-- so this waits a frame and checks once.
	local keys, waiting = CreateFrame("Frame"), false
	-- Reapplies only when the Mouse 3 to 5 line changed.
	local Again = Shy.Clocked("ShyFrames clicks", function()
		waiting = false
		if select(2, C.Through(C.Binds())) ~= wearing then C.Apply() end
	end)
	keys:RegisterEvent("UPDATE_BINDINGS")
	keys:RegisterEvent("CVAR_UPDATE")
	keys:SetScript("OnEvent", function(_, event, name)
		if waiting or (event == "CVAR_UPDATE" and name ~= "ActionButtonUseKeyDown") then return end
		waiting = true
		C_Timer.After(0, Again)
	end)
end
