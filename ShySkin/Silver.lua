-- The game's own look in your color (UI.NativeMetal): the stance and pet bars' buttons, the menu's and the bag bar's
-- frames, the XP bar's frame, the minimap's ring and the frames of the game menu, its pop-ups and Edit Mode greyed and
-- lit in it, as the look does its window frames; the grounds under them (a button's slot, the menu's) lit halfway.
-- Only what the skin isn't dressing already: the stance and pet buttons while the bars part is off, the ring while the
-- minimap isn't. Another look: all of
-- it as the game has it. The action bars are ShyBars', or the game's as it ships.
-- A look that draws no frame round the menu and the bags (its `barFrames` false) has the game's two put away. One with
-- a bar frame of its own puts that round both where the main bar wears it (its `ownBarFrames`).
-- A part of the skin switched (the game restyled, the minimap) lets go of what this holds first and looks again after
-- (ns.Silver), so the two never take each other's colors for the game's.

local ADDON, ns = ...
local T = ns.T

-- The bars whose buttons turn silver, as the game names them.
local BARS = { "StanceBar", "PetActionBar" }

-- The dialogs' frames: the game menu's, Edit Mode's and its dialogs' (the pieces of their dialog border), and each
-- pop-up's diamond border. Their red buttons stay red, as on every window the look wears.
local EDGES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge",
	"LeftEdge", "RightEdge" }
local BORDERED = { "GameMenuFrame", "EditModeManagerFrame", "EditModeSystemSettingsDialog", "EditModeLayoutDialog",
	"EditModeImportLayoutDialog", "EditModeImportLayoutLinkDialog", "EditModeUnsavedChangesDialog" }
local POPUPS = 4   -- StaticPopup1 to 4

local kit
local NONE = {}

-- The XP bars' holders, as the game names them.
local TRACKS = { "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }

-- Tint all texture regions on a frame without allocating a temporary list.
local function TintRegions(color, ...)
	for i = 1, select("#", ...) do
		local region = select(i, ...)
		if region and region:IsObjectType("Texture") then kit:Tint(region, color) end
	end
end
local function TintAll(frame, color)
	TintRegions(color, frame:GetRegions())
end

-- The dividers a frame of the game's lays between its parts (pools it fills as it lays itself out).
local function Dividers(frame, color)
	for _, key in ipairs({ "HorizontalDividersPool", "VerticalDividersPool" }) do
		local pool = rawget(frame, key)
		if pool and pool.EnumerateActive then
			for divider in pool:EnumerateActive() do TintAll(divider, color) end
		end
	end
end

-- The stance and pet buttons' frames and slots, while the bars part doesn't dress them (it does in this look too: the
-- game's art in its metal, through the slot).
local function Bars(color, ground)
	local part = ns.Get("bars")
	local buttons = not (part and part:IsOn())
	for _, name in ipairs(buttons and BARS or NONE) do
		local bar = _G[name]
		for _, button in ipairs(bar and bar.actionButtons or NONE) do
			kit:Tint(button:GetNormalTexture(), color)
			kit:Tint(rawget(button, "SlotBackground"), ground)
			kit:Tint(rawget(button, "SlotArt"), ground)
		end
	end
	-- The menu and the bag bar beside them: their frames in the same metal, the menu's ground lit halfway.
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
			kit:Tint(button:GetNormalTexture(), color)
			kit:Tint(button:GetPushedTexture(), color)
		end
	end
	-- The XP bar's frame, and the track under its fill lit halfway.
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

-- The dialogs, each in a kit of its own: one that is shut wears the metal as it next shows (Shy.WhenSeen). Letting go
-- never waits.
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

-- The metal the bars and the bag bar wear now, nil while they keep the game's (another look).
local function BarsMetal() return Metal() end

-- A look with no frame round the game's menu or its bags (its `barFrames` false): theirs put away, and the bag bar's
-- dividers with it. Only the look: the buttons are the game's.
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
-- The look's own bar frame round both instead (its `ownBarFrames`), where the main bar wears it too: on the game's own
-- layouts, while they show their bar art. Where the game's stood, so it follows them as they grow or turn.
local nines = {}   -- the menu's and the bags' frame, by the game's name for them: nine textures of ours
local function Reframe(release)
	local game = not release and Frameless() and Shy.UI.LookSays("ownBarFrames") and Shy.Slot.GameBar()
	local own = game and Shy.UI.GamePiece and Shy.UI.GamePiece(game.frame)
	local hidden, where = Shy.Slot.GameWay()
	local on = own and own.slice and where and not hidden
	for _, name in ipairs({ "MicroMenu", "BagsBar" }) do
		local frame = rawget(_G, name)
		local border = frame and rawget(frame, "BorderArt")
		if on and border then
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
	if BarsMetal() then Bars(color, UI.NativeMetal(UI.NATIVE_GROUND_LIT)) end
	if not (map and map:IsOn()) and MinimapCompassTexture then kit:Tint(MinimapCompassTexture, color) end
	-- (Those parts keep the game's art in this look: they never dress it here.)
end

-- release: restore existing silver tints before a module paints over the same frames.
-- over: repaint in place without releasing first.
-- Skips allocating kits when neither silver nor any prior silver state is active.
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

-- At login, and whenever the theme (its look, its metal) changes (ShySkin.lua dresses it then, after the parts). The
-- bag bar and the XP bars lay their dividers anew as they change (UpdateDividers), and a bag button its art as its bag
-- does (UpdateTextures, at every bag update): only what was laid again wears the metal again.
local function Relaid(frame)
	local color = kit and BarsMetal()
	if color then Dividers(frame, color) end
	if kit and frame == rawget(_G, "BagsBar") and Frameless() then Unruled(frame) end
end
local function Retextured(button)
	local color = kit and BarsMetal()
	if not color then return end
	kit:Tint(button:GetNormalTexture(), color)
	kit:Tint(button:GetPushedTexture(), color)
end
-- (The main bar's art comes and goes with the layout: the menu's and the bags' frame with it.)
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
