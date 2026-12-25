-- Shy.Leave: goes back to the game's UI. The game keeps its layout, options and UI size even after the addons that
-- changed them are gone. So the old values have to be restored before the addons are turned off.
--
--   Shy.Leave.Part{ id, order, title,   something in the game that an addon changed. title: a few words for the
--                                       window. Parts with the same title share a line
--       has(),                          true if there is something to restore
--       back() }                        restores it, and stops changing it this session. Not called in combat
--   Shy.Leave.Parts()                   the parts with something to restore
--   Shy.Leave.Says()                    their titles
--   Shy.Leave.Go()                      restores everything, turns the addons off for this character, and asks for a
--                                       reload. Returns true, or false and "combat"
--   Shy.Leave.StartOver()               the same, but keeps the addons on and forgets setup, so it's offered again
--   Shy.Leave.Natural()                 keeps everything on, but with the game's look: the starter theme, no restyled
--                                       windows, and no art behind the bars. No reload
--   Shy.Leave.Open() / IsOpen()         the window with these three choices (/shy off)
--   Shy.Leave.OPTIONS, PLACES           titles that several parts share
--
-- Settings stay saved. If the player turns ShyCore on again in the AddOns list, the others are turned on too.
--
-- Saved for the account: ShyCoreDB.left[character] = { at, addons = the folders that were turned off }

local Shy = Shy
local B, P, UI = Shy.Brand, Shy.Profiles, Shy.UI
local C = UI.colors
local core = Shy.core
core.keep.left = true

local Leave = {}
Shy.Leave = Leave

local parts = {}

function Leave.Part(def)
	for i, part in ipairs(parts) do
		if part.id == def.id then table.remove(parts, i) break end
	end
	parts[#parts + 1] = def
	table.sort(parts, function(a, b) return (a.order or 50) < (b.order or 50) end)
	return def
end

function Leave.Parts()
	local out = {}
	for _, part in ipairs(parts) do
		local ok, has = pcall(part.has)
		if not ok then geterrorhandler()(has) end
		if ok and has then out[#out + 1] = part end
	end
	return out
end

-- Whether a folder is one of the Shy addons. They all have ShyCore as their group in the TOC.
local function Ours(name)
	return name == core.name or C_AddOns.GetAddOnMetadata(name, "Group") == core.name
end

local function Book()
	ShyCoreDB.left = ShyCoreDB.left or {}
	return ShyCoreDB.left
end

local function GiveBack()
	-- Turning an addon off already restores most of what it changed. The parts are for the rest.
	Shy.RestAll()
	for _, part in ipairs(Leave.Parts()) do
		local ok, err = pcall(part.back)
		if not ok then geterrorhandler()(err) end
	end
end

function Leave.StartOver()
	if InCombatLockdown() then return false, "combat" end
	GiveBack()
	-- Reset the positions of all HUD pieces, and the theme a new player has.
	Shy.HUD.PutPlaces({})
	if Shy.Theme and Shy.Theme.SetPreset then Shy.Theme.SetPreset(Shy.Theme.STARTER) end
	-- After this, only ShyCore loads at the next login, and shows the invitation to setup.
	if Shy.Setup and Shy.Setup.Forget then Shy.Setup.Forget() end
	Shy.Reload("Your screen is back how the game had it. Reload to start over.")
	return true
end

function Leave.Natural()
	local Settings = Shy.Settings
	if Shy.Theme and Shy.Theme.SetPreset then Shy.Theme.SetPreset(Shy.Theme.STARTER) end
	Settings.Batch(function()
		Settings.Change("Skin", "on", false)
		Settings.Change("Dock", "housing", false)
	end)
	return true
end

function Leave.Go()
	if InCombatLockdown() then return false, "combat" end
	GiveBack()
	-- Only for this character. The others still have their changed layouts, so they need the addons to restore them.
	local guid, off = UnitGUID("player"), {}
	for i = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and Ours(name) and C_AddOns.GetAddOnEnableState(name, guid) > Enum.AddOnEnableState.None then
			C_AddOns.DisableAddOn(name, guid)
			off[#off + 1] = name
		end
	end
	C_AddOns.SaveAddOns()
	local me = P.Character()
	Book()[me] = { at = time(), addons = off }
	-- woken: the class addon was turned on once for this character. Without it, that happens again.
	if ShyCoreDB.woken then ShyCoreDB.woken[me] = nil end
	if Shy.Setup and Shy.Setup.Forget then Shy.Setup.Forget() end
	Shy.Reload("Your screen is back how the game had it. Reload to finish.")
	return true
end

-- ShyCore was turned on again for a character that left. Turn the others on too.
Shy:On("SHY_LOGIN", function()
	local book, me = Book(), P.Character()
	local left = book[me]
	if not left then return end
	book[me] = nil
	local guid, back = UnitGUID("player"), 0
	for _, name in ipairs(left.addons or {}) do
		if C_AddOns.DoesAddOnExist(name) and C_AddOns.GetAddOnEnableState(name, guid) == Enum.AddOnEnableState.None then
			C_AddOns.EnableAddOn(name, guid)
			back = back + 1
		end
	end
	if back == 0 then return end
	C_AddOns.SaveAddOns()
	-- Setup has to wait for the reload, because it only covers loaded addons.
	if Shy.Setup and Shy.Setup.Close then Shy.Setup.Close() end
	Shy.Reload("The rest of your addons are back on. Reload to load them.")
end)

-- The parts for what ShyCore changed

local OPTIONS = "The game options that were changed"

Leave.Part({ id = "size", order = 20, title = "The size of everything",
	has = function() return Shy.Screen ~= nil and Shy.Screen.Changed() end,
	back = function() Shy.Screen.GiveBack() end })

Leave.Part({ id = "game", order = 30, title = OPTIONS,
	has = function() return Shy.Setup ~= nil and Shy.Setup.GiveBack(true) > 0 end,
	back = function() Shy.Setup.GiveBack() end })

Leave.Part({ id = "held", order = 31, title = OPTIONS,
	has = function() return Shy.Holding() end,
	back = function() Shy.Unhold() end })

-- ShyDock makes an Edit Mode layout, and restores the old one itself. This is for when ShyDock is turned off in the
-- AddOns list and its layout is still active. Otherwise the layout would stay after the addons are gone. Returns the
-- game's layouts and the index of ours, or nil.
local function OurLayout()
	if C_AddOns.IsAddOnLoaded("ShyDock") or not (C_EditMode and C_EditMode.GetLayouts) then return nil end
	local info = C_EditMode.GetLayouts()
	local presets = Enum.EditModePresetLayoutsMeta.NumValues
	local active = info and info.activeLayout
	local layout = active and active > presets and info.layouts[active - presets]
	if layout and layout.layoutType == Enum.EditModeLayoutType.Character
		and (layout.layoutName == Shy.Brand.FAMILY or layout.layoutName == Shy.Brand.OLD) then
		return info, active - presets
	end
	return nil
end
Leave.Part({ id = "layout", order = 80, title = "Your screen's layout",
	has = function() return OurLayout() ~= nil end,
	back = function()
		local info, mine = OurLayout()
		if not info then return end
		local presets = Enum.EditModePresetLayoutsMeta.NumValues
		local target = C_EditMode.GetEditModeDefaultLayout() + 1
		table.remove(info.layouts, mine)
		info.activeLayout = target
		Shy.HUD.WroteEditMode()
		Shy.HUD.SaveLayouts(info)
		C_EditMode.OnLayoutDeleted(presets + mine)
		Shy.HUD.SetActiveLayout(target)
	end })

Leave.Part({ id = "addons", order = 90, title = "Your other addons, back on",
	has = function() return Shy.Others ~= nil and Shy.Others.BringBack(true) > 0 end,
	back = function() Shy.Others.BringBack() end })

Leave.OPTIONS = OPTIONS
Leave.PLACES = "Your bars, chat and frames, where they were"

-- The window
--
-- W: width. LINE: height of a line in the list. WELL: the box around its icon. BAND: height of the foot. GO, LATER:
-- the buttons' widths.
local K = { W = 560, PAD = 16, GAP = 8, LINE = 32, WELL = 22, BAND = 48, GO = 112, LATER = 86 }
local win, open
local lines = {}

-- The player's other characters that are set up. Each has to do this too.
local function Others()
	local out, me = {}, P.Character()
	local chars = ShyCoreDB.setup and ShyCoreDB.setup.chars or {}
	for character, record in pairs(chars) do
		if character ~= me and (record.done or record.settled) then
			out[#out + 1] = character:match("^(.-) %- ") or character
		end
	end
	table.sort(out)
	return out
end

local function Listed(items)
	if #items < 3 then return table.concat(items, " and ") end
	return table.concat(items, ", ", 1, #items - 1) .. " and " .. items[#items]
end

function Leave.Says()
	local out, said = {}, {}
	for _, part in ipairs(Leave.Parts()) do
		if not said[part.title] then
			said[part.title] = true
			out[#out + 1] = part.title
		end
	end
	return out
end

local function Close()
	open = false
	if win then Shy.HUD.Update(win) end
end

local function Create()
	win = UI.Window({
		id = "shy.leave", portrait = "Interface\\Icons\\Spell_Holy_BorrowedTime", name = "ShyLeaveWindow", title = "Back to the game's UI",
		width = K.W, height = 200,
		point = { "CENTER", "CENTER", 0, 60 }, strata = "DIALOG",
		shown = function() return open end,
		onClose = function()
			if open then Close() end
		end,
		head = { size = "window", icon = core.mark, title = "Back to the game's UI" },
	})
	local body = UI.Body(win)
	win.body = body
	local inner = K.W - 2 * K.PAD
	win.say = UI.Words(body, UI.TextFont(UI.TYPE.label), C.text)
	win.say:SetJustifyH("LEFT")
	win.say:SetJustifyV("TOP")
	win.say:SetWordWrap(true)
	win.say:SetWidth(inner)
	win.box = CreateFrame("Frame", nil, body)
	win.box:SetWidth(inner)
	UI.Skin(win.box, C.row, C.border)
	win.notes = {}

	win.band = CreateFrame("Frame", nil, body)
	UI.PlaceFoot(win.band, win, 0, K.BAND)
	local fill = win.band:CreateTexture(nil, "BACKGROUND")
	fill:SetAllPoints()
	UI.Paint(fill, C.bg, 0.55)
	local seam = win.band:CreateTexture(nil, "BORDER")
	seam:SetPoint("TOPLEFT")
	seam:SetPoint("TOPRIGHT")
	seam:SetHeight(1)
	UI.Paint(seam, C.border, UI.RULE.line)
	win.later = UI.Button(win.band, "Not now", K.LATER, Close)
	win.later:SetPoint("LEFT", K.PAD, 0)
	local function Do(fn)
		return function()
			if not fn() then
				core:Print("you can do this once the fight is over.")
				return
			end
			Close()
		end
	end
	-- For Shy.ReloadButton, which reloads in the same click unless the function returns false.
	local function Reloads(fn)
		return function()
			if not fn() then
				core:Print("you can do this once the fight is over.")
				return false
			end
			Close()
		end
	end
	win.go = Shy.ReloadButton(win.band, "Turn it off", K.GO, Reloads(Leave.Go))
	win.go:SetPrimary(false)
	win.go:SetPoint("RIGHT", -K.PAD, 0)
	win.over = Shy.ReloadButton(win.band, "Start over", K.GO, Reloads(Leave.StartOver))
	win.over:SetPoint("RIGHT", win.go, "LEFT", -K.GAP, 0)
	win.look = UI.Button(win.band, "Game's look", K.GO, Do(Leave.Natural))
	win.look:SetPoint("RIGHT", win.over, "LEFT", -K.GAP, 0)
end

local function Line(i)
	local line = lines[i]
	if line then return line end
	line = CreateFrame("Frame", nil, win.box)
	line:SetHeight(K.LINE)
	line:SetPoint("TOPLEFT", 1, -(1 + (i - 1) * K.LINE))
	line:SetPoint("TOPRIGHT", -1, -(1 + (i - 1) * K.LINE))
	line.well = CreateFrame("Frame", nil, line)
	line.well:SetSize(K.WELL, K.WELL)
	line.well:SetPoint("LEFT", 8, 0)
	UI.Skin(line.well, C.bg, C.border)
	line.glyph = line.well:CreateTexture(nil, "ARTWORK")
	UI.GlyphArt(line.glyph, "reset")
	line.glyph:SetSize(12, 12)
	line.glyph:SetPoint("CENTER")
	UI.Tint(line.glyph, C.text)
	line.text = UI.Text(line, "", UI.TYPE.body, false, C.text)
	line.text:SetPoint("LEFT", line.well, "RIGHT", 10, 0)
	line.text:SetPoint("RIGHT", -8, 0)
	line.text:SetJustifyH("LEFT")
	line.rule = line:CreateTexture(nil, "BORDER")
	line.rule:SetPoint("BOTTOMLEFT", 6, 0)
	line.rule:SetPoint("BOTTOMRIGHT", -6, 0)
	line.rule:SetHeight(1)
	UI.Paint(line.rule, C.border, UI.RULE.row)
	lines[i] = line
	return line
end

-- Puts wrapped text number n at y. Returns the y for the next one.
local function Note(n, words, y)
	local note = win.notes[n]
	if not note then
		note = UI.Words(win.body, UI.TextFont(UI.TYPE.note), C.dim)
		note:SetJustifyH("LEFT")
		note:SetJustifyV("TOP")
		note:SetWordWrap(true)
		note:SetWidth(K.W - 2 * K.PAD)
		win.notes[n] = note
	end
	note:SetText(words)
	note:ClearAllPoints()
	note:SetPoint("TOPLEFT", K.PAD, -y)
	note:Show()
	return y + math.ceil(note:GetStringHeight()) + 4
end

local function Lay()
	local y = UI.HEAD.window.line + UI.LINE + K.PAD
	local name = (UnitName("player")) or "this character"
	win.say:SetText("Pick how far back you want to go. Your settings stay saved either way.")
	win.say:ClearAllPoints()
	win.say:SetPoint("TOPLEFT", K.PAD, -y)
	y = y + math.ceil(win.say:GetStringHeight()) + K.GAP + 4
	local n = 1
	y = Note(n, "Game's look: you keep every feature, in the game's frame and colors.", y)
	n = n + 1
	y = Note(n, "Start over: the game as it was before setup, with setup offered again. These go back:", y) + 2
	local says = Leave.Says()
	if #says == 0 then says = { "Nothing of the game's was changed yet" } end
	for i, words in ipairs(says) do
		local line = Line(i)
		line.text:SetText(words)
		line.rule:SetShown(i < #says)
		line:Show()
	end
	for i = #says + 1, #lines do lines[i]:Hide() end
	win.box:ClearAllPoints()
	win.box:SetPoint("TOPLEFT", K.PAD, -y)
	win.box:SetHeight(#says * K.LINE + 2)
	y = y + #says * K.LINE + 2 + K.GAP
	n = n + 1
	y = Note(n, ("Turn it off: the same, and the addons turn off for %s. Turn %s back on in the AddOns list to return."):format(name, B.Plain("Core")), y)
	n = n + 1
	y = Note(n, "Your hotkeys and action buttons stay as they are.", y)
	local others = Others()
	if #others > 0 then
		n = n + 1
		y = Note(n, ("You also set up %s. Do this on each of them before you delete the addons."):format(Listed(others)), y)
	end
	for i = n + 1, #win.notes do win.notes[i]:Hide() end
	y = y + K.PAD - 4
	UI.BodyFit(win, K.W, y + K.BAND)
end

function Leave.Open()
	-- Close setup first, which undoes the picks it's showing on the screen.
	if Shy.Setup and Shy.Setup.Holding and Shy.Setup.Holding() then Shy.Setup.Close() end
	if not win then Create() end
	Lay()
	open = true
	Shy.HUD.Update(win)
	win:Raise()
	return true
end

function Leave.IsOpen() return open == true end
function Leave.Window() return win, lines end

Shy.Command("off", "go back to the standard UI", function() Leave.Open() end)
for _, word in ipairs({ "uninstall", "leave", "disable", "default" }) do
	Shy.Command(word, nil, function() Leave.Open() end)
end

core:Settings({
	{ section = "Leaving" },
	{ id = "leave", label = "The standard UI", button = "Go back", words = "uninstall remove disable turn off reset default leave",
		run = function() Leave.Open() end,
		desc = "Keep the game's look, start setup over, or turn these addons off. Your settings stay saved." },
})
