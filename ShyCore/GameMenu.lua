-- The way in from the game menu (Esc): its first button, over Options, in the menu's own make (its button template).
-- It is a button of ours, a child of the menu that the menu's layout stands first (its layoutIndex under the game's,
-- which start at 1) with a section's gap under it. Nothing of the menu's own is touched: a button the menu adds after
-- addon code has written its state is tainted, and the game then refuses what it does (Exit Game, Logout). Its
-- buttons only get a post-hook on hover, for Edit Mode while that waits for a reload.
-- Its words open the /shy window, or setup for a character that hasn't been through it; its caret at the right end,
-- or a right click, drops the Shy menu (Shy.WriteMenu, the minimap button's), and a pick from it closes the game
-- menu. ShySkin's game menu has a button of its own while it dresses the menu (it says so: its `owns.gamemenu`),
-- and this one stands down.

local Shy = Shy
local B = Shy.Brand

-- FIRST: its place among the menu's buttons. GAP: the room under it (the menu's own section gap, AddSection's).
-- TAIL: the caret's part at its right end; CARET: the caret's size.
local MENU = { FIRST = 0, GAP = 20, TEMPLATE = "GameMenuFrameButtonTemplate", TAIL = 28, CARET = 10 }

local function Theirs()
	local skin = Shy.addons.Skin
	return skin ~= nil and skin.owns ~= nil and skin.owns.gamemenu == true
end

-- (The panel manager refuses addon code in a fight: the menu stays up then, and Esc closes it.)
local function Leave()
	if GameMenuFrame:IsShown() and not InCombatLockdown() then HideUIPanel(GameMenuFrame) end
end

local function Open()
	Leave()
	local setup = Shy.Setup
	if setup and ((Shy.Bare and Shy.Bare()) or not setup.Done()) then
		setup.Start()
	else
		Shy.Hub.Open("home")
	end
end

-- The mouse on the caret's part.
local function OnTail(button)
	local x = GetCursorPosition() / button:GetEffectiveScale()
	local right = button:GetRight()
	return right ~= nil and not issecretvalue(right) and x >= right - MENU.TAIL
end

-- The menu may load after you log in: made once it is there, shown each time the menu fills itself.
local button
local function Hook()
	if button or not GameMenuFrame then return end
	button = CreateFrame("Button", nil, GameMenuFrame, MENU.TEMPLATE)
	button.layoutIndex, button.bottomPadding = MENU.FIRST, MENU.GAP
	button:SetText(B.FAMILY)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button.caret = button:CreateTexture(nil, "OVERLAY")
	button.caret:SetTexture(Shy.MEDIA .. "GlyphCaret")
	button.caret:SetSize(MENU.CARET, MENU.CARET)
	button.caret:SetPoint("CENTER", button, "RIGHT", -MENU.TAIL / 2, 0)
	button:SetScript("OnClick", function(self, mouse)
		if mouse == "RightButton" or OnTail(self) then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			Shy.UI.DropMenu(self, function(root) Shy.WriteMenu(root, Leave) end, { fit = true })
			return
		end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
		Open()
	end)
	button:HookScript("OnHide", function(self)
		local ui = Shy.UI
		if ui and ui.MenuOwner and ui.MenuOwner() == self then ui.CloseMenu() end
	end)
	button:SetShown(not Theirs())
	-- Its Edit Mode while that waits for a reload (Shy.HUD.ReloadForEditMode): each of the menu's buttons hooked once,
	-- as it may say Edit Mode on another fill.
	local hooked = setmetatable({}, { __mode = "k" })
	hooksecurefunc(GameMenuFrame, "InitButtons", function()
		button:SetShown(not Theirs())
		for _, each in ipairs(GameMenuFrame.buttons or {}) do
			if not hooked[each] then
				hooked[each] = true
				Shy.HUD.ReloadForEditMode(each)
			end
		end
	end)
	Shy.GameMenuButton = button
end
Shy:On("SHY_LOGIN", Hook)
local late = CreateFrame("Frame")
late:RegisterEvent("ADDON_LOADED")
late:SetScript("OnEvent", function(self)
	Hook()
	if button then self:UnregisterEvent("ADDON_LOADED") end
end)
