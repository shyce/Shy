-- Restyles Edit Mode: its window and dialogs, the highlight on each frame (Shy.HUD.Overlay), the grid and the snap
-- lines. ShyCore's Editor.lua adds our frames to it.
--
-- Some of these dialogs size themselves by measuring their regions, so nothing is drawn on them directly.

local ADDON, ns = ...
local UI, HUD, B = Shy.UI, Shy.HUD, Shy.Brand
local C = Shy.Skin.colors

local HEAD = ns.WINDOW.title
local LABELS = { "Label", "HorizontalLabel", "VerticalLabel" }   -- a highlight's name in Blizzard's font
local NINE = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center" }
local DIALOGS = { "EditModeLayoutDialog", "EditModeImportLayoutDialog", "EditModeImportLayoutLinkDialog", "EditModeUnsavedChangesDialog" }
local BUTTONS = { "AcceptButton", "CancelButton", "SaveAndProceedButton", "ProceedButton" }
local TITLES = { "FramesTitle", "CombatTitle", "MiscTitle" }
local GOLD = { 1, 0.81, 0.38, 0.9 }   -- snap lines, matching UI.colors.alert

-- "selection" is Blizzard's name for a frame's highlight (frame.Selection).
local overlays = setmetatable({}, { __mode = "k" })   -- selection -> our overlay
local END_CAP = Enum.EditModeSystem.MainActionBarEndCap
local hovered = setmetatable({}, { __mode = "k" })    -- selection -> true
local module

-- Highlights

-- Runs after every state change, since Blizzard sets the border's art again then.
local function Look(selection)
	local o = overlays[selection]
	if not o then return end
	local on = module.on
	if on then
		for _, key in ipairs(NINE) do module.kit:Hide(selection[key]) end
		for _, key in ipairs(LABELS) do
			if type(selection[key]) == "table" then module.kit:Hide(selection[key]) end
		end
		if type(selection.MouseOverHighlight) == "table" then module.kit:HideRegions(selection.MouseOverHighlight) end
	end
	local frame = selection:GetParent()
	-- The highlight ignores its frame's alpha, so skip frames we've faded out.
	local alpha = Shy.Alpha(frame)
	local faded = alpha == nil or alpha < 0.05
	-- A frame placed inside one of ours is covered by that one's highlight.
	local box = HUD.Adopted(frame)
	local seated = box ~= nil and box.still == true and box.given ~= nil
	-- Our screen layouts hide the gryphons, but Edit Mode shows them anyway.
	local gone = frame.system == END_CAP and frame.isVisible == false and Shy.Console.Active()
	if on and gone then module.kit:Fade(frame, 0) end
	o:SetShown(on and not faded and not seated and not gone)
	if on then
		-- HousingOf: a panel of ours around the frame, like the chat window's.
		o:Fit(HUD.HousingOf(frame) or selection)
		o:Look(selection.isSelected and "picked" or (hovered[selection] and "hover" or "idle"))
	end
end

local function Name(frame)
	local ok, name = pcall(frame.GetSystemName, frame)
	if ok and type(name) == "string" then return name end
	return ""
end

local function Dress(frame)
	local selection = frame.Selection
	if not selection or overlays[selection] then return end
	overlays[selection] = HUD.Overlay(selection, { label = Name(frame), size = 12 })
	for _, method in ipairs({ "ShowHighlighted", "ShowSelected" }) do
		if type(selection[method]) == "function" then hooksecurefunc(selection, method, Look) end
	end
	selection:HookScript("OnEnter", function(self)
		hovered[self] = true
		Look(self)
	end)
	selection:HookScript("OnLeave", function(self)
		hovered[self] = nil
		Look(self)
	end)
end

local function Highlights()
	for _, frame in ipairs(EditModeManagerFrame.registeredSystemFrames) do
		Dress(frame)
		if frame.Selection then Look(frame.Selection) end
	end
end

-- Grid and snap lines. Blizzard sets their colors every time it shows them, so there's nothing to restore.

local function Grid()
	local grid = EditModeManagerFrame.Grid
	if not (module.on and grid.linePool) then return end
	for line in grid.linePool:EnumerateActive() do
		local _, _, x, y = line:GetStartPoint()
		if x == 0 and y == 0 then
			local r, g, b = UI.colors.hot[1], UI.colors.hot[2], UI.colors.hot[3]
			line:SetColorTexture(r, g, b, 0.35)
		else
			line:SetColorTexture(1, 1, 1, 0.06)
		end
	end
end

local function Guides()
	local pool = EditModeManagerFrame.magnetismPreviewLinePool
	if not (module.on and pool) then return end
	for line in pool:EnumerateActive() do line:SetColorTexture(unpack(GOLD)) end
end

-- FontObject changes the color as well. Setting the color first lets the kit save Blizzard's, and then it's set again.
local function Label(kit, text)
	if not text then return end
	kit:Text(text, UI.colors.text)
	kit:FontObject(text, UI.TextFont(UI.TYPE.body))
	kit:Text(text, UI.colors.text)
end

-- The window

local function Window(kit)
	local frame = EditModeManagerFrame
	local set = ns.Dialog(kit, frame, { title = HEAD })
	-- `native`: the look keeps the game's frame, so keep its title too.
	if not set.native then
		kit:Hide(frame.Title)
		ns.Own(kit, frame.Border, "title", function(owner)
			local title = UI.TitleText(owner, "", UI.HEAD.window.text)
			UI.OnHead(title, "LEFT", set, "LEFT", UI.HeadLeft(set) + 2)
			UI.Themed(title, function() return B.Name(" layout") end)
			return title
		end)
	end
	kit:Fade(frame.Tutorial, 0)
	kit:Text(frame.LayoutLabel, UI.colors.dim)
	kit:FontObject(frame.LayoutLabel, UI.TextFont(UI.TYPE.body))
	kit:Text(frame.LayoutLabel, UI.colors.dim)
	ns.Dropdown(kit, frame.LayoutDropdown)
	for _, key in ipairs({ "ShowGridCheckButton", "EnableSnapCheckButton", "EnableAdvancedOptionsCheckButton" }) do
		if frame[key] then ns.Toggle(kit, frame[key]) end
	end
	ns.Slider(kit, frame.GridSpacingSlider.Slider)
	ns.Button(kit, frame.SaveChangesButton)
	ns.Button(kit, frame.RevertAllChangesButton)
	-- ShyCore covers those two with other Save and Revert buttons when only our frames have changes.
	local beside = Shy.HUD and Shy.HUD.Bar and Shy.HUD.Bar.Beside
	if beside and beside.Dress then
		beside.dress = function(button) ns.Button(kit, button) end
		beside.Dress()
	end

	local settings = frame.AccountSettings
	for _, toggle in pairs(settings.settingsCheckButtons or {}) do
		if type(toggle) == "table" and toggle.Button then ns.Toggle(kit, toggle) end
	end
	local expander = settings.Expander
	if expander then
		kit:Hide(expander.Divider)
		kit:FontObject(expander.Label, UI.TitleFont(UI.TYPE.body))
		kit:Text(expander.Label, UI.colors.hot)
	end
	local container = settings.SettingsContainer
	if container then
		if container.ScrollBar then ns.ScrollBar(kit, container.ScrollBar) end
		local advanced = container.ScrollChild and container.ScrollChild.AdvancedOptionsContainer
		for _, key in ipairs(TITLES) do
			local head = advanced and advanced[key]
			if head and head.Title then
				kit:FontObject(head.Title, UI.TitleFont(UI.TYPE.label))
				kit:Text(head.Title, UI.colors.head)
			end
		end
	end
	if settings.BorderArt and not set.native then
		kit:HideRegions(settings.BorderArt)
		for _, piece in ipairs(NINE) do kit:Hide(settings.BorderArt[piece]) end
		kit:Plate(settings.BorderArt, { fill = C.well, border = UI.colors.border })
	end
end

-- The settings of the selected frame. Its controls come from pools, so this runs again whenever you select another.

local function Settings(kit)
	local dialog = EditModeSystemSettingsDialog
	ns.Dialog(kit, dialog, { title = HEAD })
	local pools = dialog.pools
	if pools then
		for frame in pools:EnumerateActiveByTemplate("EditModeSettingSliderTemplate") do
			Label(kit, frame.Label)
			ns.Slider(kit, frame.Slider)
		end
		for frame in pools:EnumerateActiveByTemplate("EditModeSettingDropdownTemplate") do
			Label(kit, frame.Label)
			ns.Dropdown(kit, frame.Dropdown)
		end
		for frame in pools:EnumerateActiveByTemplate("EditModeSettingCheckboxTemplate") do ns.Toggle(kit, frame) end
		for button in pools:EnumerateActiveByTemplate("EditModeSystemSettingsDialogExtraButtonTemplate") do ns.Button(kit, button) end
	end
	local buttons = dialog.Buttons
	if buttons then
		if buttons.RevertChangesButton then ns.Button(kit, buttons.RevertChangesButton) end
		kit:Hide(buttons.Divider)
	end
end

local function Dialogs(kit)
	for _, name in ipairs(DIALOGS) do
		local dialog = _G[name]
		if dialog and dialog.Border then
			ns.Dialog(kit, dialog)
			for _, key in ipairs(BUTTONS) do
				if dialog[key] then ns.Button(kit, dialog[key]) end
			end
			if dialog.LayoutNameEditBox then ns.Input(kit, dialog.LayoutNameEditBox) end
			if dialog.CharacterSpecificLayoutCheckButton then ns.Toggle(kit, dialog.CharacterSpecificLayoutCheckButton) end
		end
	end
end

local function Open()
	local f = EditModeManagerFrame
	return f:IsShown() or f:IsEditModeActive()
end

local function PaintAll(m)
	Window(m.kit)
	Settings(m.kit)
	Dialogs(m.kit)
	if Open() then
		Highlights()
		Grid()
	end
end

module = ns.Module({
	id = "editmode",
	title = "Edit Mode",
	desc = "Edit Mode's windows match the rest, with its highlights, grid and snap lines in your color.",
	group = "window",
	words = "layout hud",
	opens = function()
		return EditModeManagerFrame, EditModeSystemSettingsDialog, EditModeLayoutDialog, EditModeImportLayoutDialog,
			EditModeImportLayoutLinkDialog, EditModeUnsavedChangesDialog
	end,

	Hook = function(m)
		hooksecurefunc(EditModeSystemSettingsDialog, "UpdateDialog", function()
			if m.on then Settings(m.kit) end
		end)
		hooksecurefunc(EditModeManagerFrame.Grid, "UpdateGrid", Grid)
		hooksecurefunc(EditModeManagerFrame, "RefreshSnapPreviewLines", Guides)
		-- Paint all of it on every entry: more frames may have registered since, like the damage meter.
		-- EditMode.Enter fires before the game lays the window out.
		EventRegistry:RegisterCallback("EditMode.Enter", function()
			if m.owed then ns.Open(m) elseif m.on then PaintAll(m) end
		end, m)
		-- The window can show the highlights without entering Edit Mode, and there's no Enter event then.
		EditModeManagerFrame:HookScript("OnShow", function(self)
			if self:IsEditModeActive() then return end
			if m.owed then ns.Open(m) elseif m.on then Highlights() end
		end)
		-- A frame was placed inside one of ours, or taken out (see `seated` in Look).
		Shy:On("SHY_HUD_STILL", function(box)
			local frame = box and box.foreign
			local selection = frame and frame.Selection
			if selection and overlays[selection] then Look(selection) end
		end)
	end,

	Paint = PaintAll,

	Clear = function()
		for selection in pairs(overlays) do Look(selection) end
		local beside = Shy.HUD and Shy.HUD.Bar and Shy.HUD.Bar.Beside
		if beside then beside.dress = nil end
	end,
})
module.overlays = overlays
