-- In a look that keeps the game's art, tints the metal parts of that art in the look's color (UI.NativeMetal): the
-- stance, pet, XP and bag bars, the micro menu, the minimap's ring, the game menu, pop-ups and Edit Mode.
--
-- It also handles the frames around the micro menu and the bag bar. A look can hide them (`barFrames` false) or replace
-- them (`ownBarFrames`).
--
-- Modules that paint the same art have to call ns.Silver(true) first and ns.Silver() after. Otherwise one saves the
-- other's color as the game's.

local ADDON, ns = ...
local T = ns.T

local BARS = { "StanceBar", "PetActionBar" }

local EDGES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge",
	"LeftEdge", "RightEdge" }
local BORDERED = { "GameMenuFrame", "EditModeManagerFrame", "EditModeSystemSettingsDialog", "EditModeLayoutDialog",
	"EditModeImportLayoutDialog", "EditModeImportLayoutLinkDialog", "EditModeUnsavedChangesDialog" }
local POPUPS = 4   -- StaticPopup1 to 4

local kit
local NONE = {}

local TRACKS = { "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }   -- XP and reputation

-- Tints a texture that is part of a bar, so a gradient runs across the whole bar instead of the texture's parent.
local function TintPart(bar, texture, color)
	if not texture then return end
	Shy.Theme.Along(texture, bar)
	kit:Tint(texture, color)
end
local function TintRegions(bar, color, ...)
	for i = 1, select("#", ...) do
		local region = select(i, ...)
		if region and region:IsObjectType("Texture") then TintPart(bar, region, color) end
	end
end

-- The lines between a bar's parts.
local function Dividers(frame, color)
	for _, key in ipairs({ "HorizontalDividersPool", "VerticalDividersPool" }) do
		local pool = rawget(frame, key)
		if pool and pool.EnumerateActive then
			for divider in pool:EnumerateActive() do TintRegions(frame, color, divider:GetRegions()) end
		end
	end
end

-- `ground` is the darker color, for the backgrounds. The bars module paints the stance and pet buttons itself.
local function Bars(color, ground)
	local part = ns.Get("bars")
	local buttons = not (part and part:IsOn())
	for _, name in ipairs(buttons and BARS or NONE) do
		local bar = _G[name]
		for _, button in ipairs(bar and bar.actionButtons or NONE) do
			TintPart(bar, button:GetNormalTexture(), color)
			TintPart(bar, rawget(button, "SlotBackground"), ground)
			TintPart(bar, rawget(button, "SlotArt"), ground)
		end
	end
	local menu = rawget(_G, "MicroMenu")
	if menu then
		kit:Tint(rawget(menu, "BorderArt"), color)
		kit:Tint(rawget(menu, "BackgroundArt"), ground)
	end
	local bags = rawget(_G, "BagsBar")
	if bags then
		kit:Tint(bags.BorderArt, color)
		Dividers(bags, color)
	end
	local manager = rawget(_G, "MainMenuBarBagManager")
	if manager then
		for _, button in manager:EnumerateBagButtons() do
			TintPart(bags, button:GetNormalTexture(), color)
			TintPart(bags, button:GetPushedTexture(), color)
		end
	end
	for _, name in ipairs(TRACKS) do
		local track = rawget(_G, name)
		if track then
			kit:Tint(rawget(track, "BarFrameTexture"), color)
			Dividers(track, color)
			for _, bar in pairs(rawget(track, "bars") or NONE) do
				local status = rawget(bar, "StatusBar")
				kit:Tint(status and rawget(status, "Background"), ground)
			end
		end
	end
end

-- One kit per dialog, so a hidden one can wait until it shows (Shy.WhenSeen).
local dialogs   -- frame -> its kit
local function Metal()
	if T.asleep then return nil end
	local UI = Shy.UI
	return UI.NativeMetal and UI.NativeMetal()
end

local function TintDialog(k, frame, color)
	local border = rawget(frame, "Border")
	if border then
		for _, key in ipairs(EDGES) do k:Tint(border[key], color) end
	end
	local header = rawget(frame, "Header")
	if header then
		k:Tint(header.LeftBG, color)
		k:Tint(header.RightBG, color)
		k:Tint(header.CenterBG, color)
	end
	local bg = rawget(frame, "BG")
	if bg and bg.Top then k:Tint(bg.Top, color) end
end

local function Dialogs()
	if not dialogs then
		dialogs = {}
		for _, name in ipairs(BORDERED) do
			local frame = rawget(_G, name)
			if frame then dialogs[frame] = Shy.Skin.NewKit() end
		end
		for i = 1, POPUPS do
			local popup = rawget(_G, "StaticPopup" .. i)
			if popup then dialogs[popup] = Shy.Skin.NewKit() end
		end
	end
	return dialogs
end

local function DressDialog(frame)
	local k, color = Dialogs()[frame], Metal()
	if not k then return end
	if color then k:Repaint(TintDialog, k, frame, color) else k:Restore() end
end

local function WearDialogs()
	local color = Metal()
	for frame, k in pairs(Dialogs()) do
		if not color then
			k:Restore()
		elseif not Shy.WhenSeen(frame, frame, DressDialog) then
			DressDialog(frame)
		end
	end
end

-- Whether the look hides the game's frames around the micro menu and the bags.
local function Frameless()
	return not T.asleep and Shy.UI.LookSays("barFrames") == false
end
local function Unruled(frame)
	for _, key in ipairs({ "HorizontalDividersPool", "VerticalDividersPool" }) do
		local pool = rawget(frame, key)
		if pool and pool.EnumerateActive then
			for divider in pool:EnumerateActive() do kit:HideRegions(divider) end
		end
	end
end
-- Draws the look's frame around both, but only while the main bar has one too: in the game's layouts, with their
-- bar art showing. It's anchored to the game's border, so it follows when a bar grows or turns.
local nines = {}   -- frame name -> our nine textures
local function Reframe(release)
	local game = not release and Frameless() and Shy.UI.LookSays("ownBarFrames") and Shy.Slot.GameBar(Shy.Theme.Look())
	local Housings = Shy.Housings
	local own = game and Shy.UI.GamePiece and Shy.UI.GamePiece(game.frame)
	local hidden, where = Shy.Slot.GameWay()
	local on = own and own.slice and where and not hidden
	for _, name in ipairs({ "MicroMenu", "BagsBar" }) do
		local frame = rawget(_G, name)
		local border = frame and rawget(frame, "BorderArt")
		-- SlabHolds: it already sits in the panel under the bars.
		if on and border and not (Housings and Housings.SlabHolds and Housings.SlabHolds(name)) then
			nines[name] = nines[name] or {}
			Shy.Slot.BarNine(nines[name], frame, border, own, 0, 0, 0, 0, 1)
		else
			for _, t in ipairs(nines[name] or NONE) do t:Hide() end
		end
	end
end
local function Unframe()
	local menu = rawget(_G, "MicroMenu")
	if menu then
		kit:Hide(rawget(menu, "BorderArt"))
		kit:Hide(rawget(menu, "BackgroundArt"))
	end
	local bags = rawget(_G, "BagsBar")
	if bags then
		kit:Hide(rawget(bags, "BorderArt"))
		Unruled(bags)
	end
end

local function Dress()
	if Frameless() then Unframe() end
	local color = Metal()
	if not color then return end
	local UI = Shy.UI
	local map = ns.Get("minimap")
	Bars(color, UI.NativeMetal(UI.NATIVE_GROUND_LIT))
	if not (map and map:IsOn()) and MinimapCompassTexture then kit:Tint(MinimapCompassTexture, color) end
end

-- release: only restore the game's colors, before a module paints the same art.
-- over: repaint without restoring first.
function ns.Silver(release, over)
	Reframe(release)
	if release then
		if kit then kit:Restore() end
		if dialogs then
			for _, k in pairs(dialogs) do k:Restore() end
		end
		return
	end
	if not Metal() and not Frameless() and not kit and not dialogs then return end
	if not kit then kit = Shy.Skin.NewKit() end
	if over then
		kit:Repaint(Dress)
	else
		kit:Restore()
		Dress()
	end
	WearDialogs()
end

-- The bag bar and XP bars make new dividers when they change (UpdateDividers), and a bag button resets its art on every
-- bag update (UpdateTextures). These hooks tint just those again.
local function Relaid(frame)
	local color = kit and Metal()
	if color then Dividers(frame, color) end
	if kit and frame == rawget(_G, "BagsBar") and Frameless() then Unruled(frame) end
end
local function Retextured(button)
	local color = kit and Metal()
	if not color then return end
	local bags = rawget(_G, "BagsBar")
	TintPart(bags, button:GetNormalTexture(), color)
	TintPart(bags, button:GetPushedTexture(), color)
end
-- Everything that can show or hide the main bar's art.
for _, name in ipairs({ "SHY_LAYOUTS", "SHY_CONSOLE", "SHY_HUD_THEIRS", "SHY_SLOT_STYLE" }) do
	Shy:On(name, Shy.Clocked("ShySkin: the menu's and the bags' frame", function() Reframe() end))
end
Shy:On("SHY_LOGIN", function()
	ns.Silver()
	for _, name in ipairs({ "BagsBar", TRACKS[1], TRACKS[2] }) do
		local frame = rawget(_G, name)
		if frame and frame.UpdateDividers then hooksecurefunc(frame, "UpdateDividers", Relaid) end
	end
	local manager = rawget(_G, "MainMenuBarBagManager")
	if not manager then return end
	for _, button in manager:EnumerateBagButtons() do
		if button.UpdateTextures then hooksecurefunc(button, "UpdateTextures", Retextured) end
	end
end)
