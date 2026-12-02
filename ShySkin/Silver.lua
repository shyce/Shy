-- The game's own look in your color (UI.NativeMetal): the game's own action bar art (the main bar's frame, its
-- gryphons and dividers, the menu's and the bag bar's frames, the XP bar's frame), the minimap's ring and the frames of
-- the game menu, its pop-ups and Edit Mode greyed and lit in it, as the look does its window frames; the grounds under
-- them (a button's slot, the menu's) lit halfway. Only what the skin isn't dressing
-- already: the bars' art while the game isn't restyled or wears its art (UI.LookGameArt: the bars part leaves it the
-- game's then), the ring while the minimap isn't. Another look: all of it as the game has it.
-- A part of the skin switched (the game restyled, the minimap) lets go of what this holds first and looks again after
-- (ns.Silver), so the two never take each other's colors for the game's.

local ADDON, ns = ...
local T = ns.T

-- The bars whose art turns silver, as the game names them.
local BARS = { "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight",
	"MultiBar5", "MultiBar6", "MultiBar7", "StanceBar", "PetActionBar" }

-- The dialogs' frames: the game menu's, Edit Mode's and its dialogs' (the pieces of their dialog border), and each
-- pop-up's diamond border. Their red buttons stay red, as on every window the look wears.
local EDGES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge",
	"LeftEdge", "RightEdge" }
local BORDERED = { "GameMenuFrame", "EditModeManagerFrame", "EditModeSystemSettingsDialog", "EditModeLayoutDialog",
	"EditModeImportLayoutDialog", "EditModeImportLayoutLinkDialog", "EditModeUnsavedChangesDialog" }
local POPUPS = 4   -- StaticPopup1 to 4

local kit

-- The XP bars' holders, as the game names them.
local TRACKS = { "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }

-- A frame's textures, every one (a divider's three slices).
local function TintAll(frame, color)
	for _, region in ipairs({ frame:GetRegions() }) do
		if region:IsObjectType("Texture") then kit:Tint(region, color) end
	end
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

-- The bars' art: the main bar's frame, gryphons and dividers, and each button's frame and slot.
local function Bars(color, ground)
	local main = MainActionBar
	if main then
		kit:Tint(main.BorderArt, color)
		local caps = main.EndCaps
		if caps then
			kit:Tint(caps.LeftEndCap and caps.LeftEndCap.Texture, color)
			kit:Tint(caps.RightEndCap and caps.RightEndCap.Texture, color)
		end
		Dividers(main, color)
	end
	for _, name in ipairs(BARS) do
		local bar = _G[name]
		for _, button in ipairs(bar and bar.actionButtons or {}) do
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
			for _, bar in pairs(rawget(track, "bars") or {}) do
				local status = rawget(bar, "StatusBar")
				kit:Tint(status and rawget(status, "Background"), ground)
			end
		end
	end
end

local function Dialogs(color)
	for _, name in ipairs(BORDERED) do
		local frame = rawget(_G, name)
		local border = frame and rawget(frame, "Border")
		if border then
			for _, key in ipairs(EDGES) do kit:Tint(border[key], color) end
		end
		local header = frame and rawget(frame, "Header")
		if header then
			kit:Tint(header.LeftBG, color)
			kit:Tint(header.RightBG, color)
			kit:Tint(header.CenterBG, color)
		end
	end
	for i = 1, POPUPS do
		local popup = rawget(_G, "StaticPopup" .. i)
		local bg = popup and rawget(popup, "BG")
		if bg then kit:Tint(bg.Top, color) end
	end
end

-- release: only let go (a part of the skin is about to dress what this held).
function ns.Silver(release)
	if not kit then kit = Shy.Skin.NewKit() end
	kit:Restore()
	if release or T.asleep then return end
	local UI = Shy.UI
	local color = UI.NativeMetal and UI.NativeMetal()
	if not color then return end
	local bars, map = ns.Get("bars"), ns.Get("minimap")
	if not (bars and bars:IsOn()) or ns.GameArt() then Bars(color, UI.NativeMetal(UI.NATIVE_GROUND)) end
	if not (map and map:IsOn()) and MinimapCompassTexture then kit:Tint(MinimapCompassTexture, color) end
	-- (Those parts keep the game's art in this look: they never dress it here.)
	Dialogs(color)
end

-- At login, and whenever the theme (its look, its metal) changes. The bars lay their dividers anew as they change
-- (UpdateDividers), and a bag button its art as its bag does (UpdateTextures): they wear the metal again, next frame,
-- once however many changed.
local again = false
local function Again()
	if again then return end
	again = true
	C_Timer.After(0, function()
		again = false
		ns.Silver()
	end)
end
Shy:On("SHY_LOGIN", function()
	ns.Silver()
	for _, name in ipairs({ "MainActionBar", "BagsBar", TRACKS[1], TRACKS[2] }) do
		local frame = rawget(_G, name)
		if frame and frame.UpdateDividers then hooksecurefunc(frame, "UpdateDividers", Again) end
	end
	local manager = rawget(_G, "MainMenuBarBagManager")
	if not manager then return end
	for _, button in manager:EnumerateBagButtons() do
		if button.UpdateTextures then hooksecurefunc(button, "UpdateTextures", Again) end
	end
end)
Shy:On("SHY_THEME", function() ns.Silver() end)
