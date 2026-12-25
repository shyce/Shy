-- Our button at the top of the game menu (Esc), above Options.
--
-- It's a split button. The main part opens our window, as /shy does. The part with the caret on the right (the
-- "tail") opens the same menu as the minimap button, and so does a right click. Hidden while ShySkin restyles the
-- game menu, because that adds a button too (`owns.gamemenu`).
--
-- Never write to the menu or its buttons. The game then blocks Exit Game and Logout. Our button is a child of the
-- menu that the menu's layout puts first (layoutIndex 0; the game's start at 1). The game's buttons only get a hover
-- hook, for Edit Mode.

local Shy = Shy
local B = Shy.Brand

-- FIRST is our layoutIndex. GAP is the space under the button, the same as between the menu's sections. TAIL is the
-- tail's width. CARET and MARK are the sizes of the caret and of the fox at the left end.
local MENU = { FIRST = 0, GAP = 20, TEMPLATE = "GameMenuFrameButtonTemplate", TAIL = 40, CARET = 12, MARK = 16 }

-- The bar between the two parts, cut from the left end of the button's art so it looks like the button's rim.
-- The right half is that cut, the left half the same cut mirrored. In texels of the art:
--   FROM, TO   the columns to cut: the inner half of the rim and the bevel inside it
--   ROWS       the rows to cut, clear of the corners
--   FACE       the column where the button's face starts
--   EDGE       how far the bar stops from the button's top and bottom
local SPLIT = { FROM = 14, TO = 30, ROWS = { 30, 100 }, FACE = 20, EDGE = 18 }

local function Theirs()
	local skin = Shy.addons.Skin
	return skin ~= nil and skin.owns ~= nil and skin.owns.gamemenu == true
end

-- Shy.GameMenu: closing the game menu to open something of ours. ShySkin's button uses it too.
--   Shy.GameMenu.Leave()             closes the menu. Does nothing in combat, where the game blocks it, or while the
--                                    gamepad's A is held: closing it from our code then taints the gamepad's state,
--                                    and you can't jump or talk to anyone after. A mouse click in gamepad mode is fine.
--   Shy.GameMenu.Pad(button, open)   makes A work on our button. A runs the game's Toggle Game Menu binding, so the
--                                    game closes the menu itself, then open() runs. A mouse click needs an
--                                    OnClick that calls Leave() and opens.
local GO = { opens = setmetatable({}, { __mode = "k" }) }
Shy.GameMenu = GO
function GO.Leave()
	if not GameMenuFrame:IsShown() or InCombatLockdown() then return end
	if Shy.UI.PadOn() and IsKeyDown("PAD1") then return end
	HideUIPanel(GameMenuFrame)
end
-- Puts our button (this one or ShySkin's) in the gamepad's path. The game wraps from its last button to its first and
-- skips ours, so both ends are linked to ours instead. Out of combat only.
function GO.Wrap()
	local list = GameMenuFrame.buttons
	if InCombatLockdown() or not (list and #list > 0 and SmartNavigation_AddBidirectionalJumpNavigationOverride) then return end
	local ours
	for each in pairs(GO.opens) do
		if each:IsVisible() then ours = each end
	end
	if not ours then return end
	local first, last = list[1], list[#list]
	SmartNavigation_ClearJumpNavigationOverrides(first)
	SmartNavigation_ClearJumpNavigationOverrides(last)
	SmartNavigation_AddBidirectionalJumpNavigationOverride(ours, SMART_NAV_INPUT_DIRECTION.UP, last, SMART_NAV_INPUT_DIRECTION.DOWN)
	SmartNavigation_AddBidirectionalJumpNavigationOverride(first, SMART_NAV_INPUT_DIRECTION.UP, ours, SMART_NAV_INPUT_DIRECTION.DOWN)
end
function GO.Pad(button, open)
	GO.opens[button] = open
	Shy.UI.PadPress(button, "TOGGLEGAMEMENU")
	if GO.heard then return end
	GO.heard = true
	-- The menu rebuilds its buttons every time it shows. A frame later, ours have been shown or hidden.
	hooksecurefunc(GameMenuFrame, "InitButtons", function() C_Timer.After(0, GO.Wrap) end)
	-- A is still down when its binding closes the menu. Closing it with B or Esc must not open anything.
	GameMenuFrame:HookScript("OnHide", function()
		for each, fn in pairs(GO.opens) do
			if Shy.UI.PadPressing(each) and IsKeyDown("PAD1") then
				C_Timer.After(0, fn)
				return
			end
		end
	end)
end
local Leave = GO.Leave

local function Open()
	Leave()
	Shy.Hub.Open()
end

-- Returns the template's atlas suffix for a button state.
local function Postfix(self, state)
	if not self:IsEnabled() then return "-Disabled" end
	return state == "PUSHED" and "-Pressed" or ""
end

-- Cuts the bar from the art for the button's current state. `state` is nil to ask the button.
local function CutSplit(self, state)
	local art = self:GetLeftAtlasName() .. Postfix(self, state or self:GetButtonState())
	local info = C_Texture.GetAtlasInfo(art)
	if not info then return end
	local u0, u1 = SPLIT.FROM / info.width, SPLIT.TO / info.width
	local v0, v1 = SPLIT.ROWS[1] / info.height, SPLIT.ROWS[2] / info.height
	Shy.UI.AtlasCut(self.split[1], art, u1, u0, v0, v1)
	Shy.UI.AtlasCut(self.split[2], art, u0, u1, v0, v1)
end

-- Draws the button's art over the tail only, in the state `post` (an atlas suffix). The art's right end is usually
-- wider than the tail (82 on a button 36 tall), so it's cut. If it's narrower, the center art fills the rest.
local function TailArt(self, post)
	local face, stop = self.tail.art[1], self.tail.art[2]
	local left = C_Texture.GetAtlasInfo(self:GetLeftAtlasName())
	local right = C_Texture.GetAtlasInfo(self:GetRightAtlasName())
	local h = self:GetHeight()
	if not (left and right) or left.height <= 0 or right.width <= 0 or h <= 0 then return end
	-- full: the right end's width at this height. cap: how much of it shows (the template trims it on a short button).
	local full = right.width * h / left.height
	local cap = math.min(self.Right:GetWidth() * self.Right:GetScale(), full)
	local over = math.min(cap, MENU.TAIL)
	if over > 0 and Shy.UI.AtlasCut(stop, self:GetRightAtlasName() .. post, 1 - over / full, 1, 0, 1) then
		stop:ClearAllPoints()
		stop:SetPoint("TOPLEFT", self, "TOPRIGHT", -over, 0)
		stop:SetPoint("BOTTOMRIGHT")
		stop:Show()
	end
	if over < MENU.TAIL then
		face:SetAtlas(self:GetCenterAtlasName() .. post)
		face:ClearAllPoints()
		face:SetPoint("TOPLEFT", self, "TOPRIGHT", -MENU.TAIL, 0)
		face:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -over, 0)
		face:Show()
	end
end

-- Draws the tail for its state, so only the part you press looks pressed. While its menu is open the tail stays
-- pressed and lit, with the caret pointing up. `state` is the button's, nil to ask it.
local function TailLook(self, state)
	local tail = self.tail
	local open = tail.open == true
	local sunk = tail.held == true or open
	local main = (state or self:GetButtonState()) == "PUSHED"
	for _, t in ipairs(tail.art) do t:Hide() end
	if self:IsEnabled() and sunk ~= main then TailArt(self, sunk and "-Pressed" or "") end
	local step = sunk and 1 or 0
	self.caret:ClearAllPoints()
	self.caret:SetPoint("CENTER", tail, "CENTER", tail.mid + step, -step)
	-- The fox sits as far from the left end as the caret from the right.
	local push = main and 1 or 0
	self.mark:ClearAllPoints()
	self.mark:SetPoint("CENTER", self, "LEFT", MENU.TAIL / 2 - tail.mid + push, -push)
	if open then
		self.caret:SetTexCoord(0, 1, 1, 0)
		tail:LockHighlight()
	else
		self.caret:SetTexCoord(0, 1, 0, 1)
		tail:UnlockHighlight()
	end
end

-- Places the bar and the caret (tail.mid: its offset from the tail's middle), and cuts the hover light in two so each
-- part lights separately.
local function LaySplit(self)
	local info = C_Texture.GetAtlasInfo(self:GetLeftAtlasName())
	local h, w = self:GetHeight(), self:GetWidth()
	if not info or info.height <= 0 or h <= 0 or w <= MENU.TAIL then return end
	local k = h / info.height   -- units per texel: the template scales its art to the button's height
	local wide, edge = (SPLIT.TO - SPLIT.FROM) * k, SPLIT.EDGE * k
	local left, right = self.split[1], self.split[2]
	left:ClearAllPoints()
	left:SetPoint("TOPRIGHT", self, "TOPRIGHT", -MENU.TAIL, -edge)
	left:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -MENU.TAIL, edge)
	left:SetWidth(wide)
	right:ClearAllPoints()
	right:SetPoint("TOPLEFT", self, "TOPRIGHT", -MENU.TAIL, -edge)
	right:SetPoint("BOTTOMLEFT", self, "BOTTOMRIGHT", -MENU.TAIL, edge)
	right:SetWidth(wide)
	local inner, rim = (SPLIT.FACE - SPLIT.FROM) * k, SPLIT.FACE * k
	self.tail.mid = (inner - rim) / 2
	local cut = 1 - MENU.TAIL / w
	local light = self:GetHighlightAtlasName()
	local words = self:GetHighlightTexture()
	if words then
		words:ClearAllPoints()
		words:SetPoint("TOPLEFT", self, "TOPLEFT")
		words:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -MENU.TAIL, 0)
		Shy.UI.AtlasCut(words, light, 0, cut, 0, 1)
	end
	Shy.UI.AtlasCut(self.tail.light, light, cut, 1, 0, 1)
	-- Centered on the whole button, to line up with the menu's others.
	local text = self:GetFontString()
	if text then
		text:ClearAllPoints()
		text:SetPoint("CENTER")
	end
	TailLook(self)
end

-- The tail's art belongs to the main button, so it stays under the bar and the caret.
local function MakeTail(button)
	local tail = CreateFrame("Button", nil, button)
	tail:SetPoint("TOPRIGHT")
	tail:SetPoint("BOTTOMRIGHT")
	tail:SetWidth(MENU.TAIL)
	tail:SetFrameLevel(button:GetFrameLevel() + 1)
	tail:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	tail.mid = 0
	tail.light = tail:CreateTexture(nil, "HIGHLIGHT")
	tail.light:SetAllPoints()
	tail.light:SetBlendMode("ADD")
	-- The center art and the right end (TailArt).
	local face = button:CreateTexture(nil, "BACKGROUND", nil, 1)
	local stop = button:CreateTexture(nil, "BACKGROUND", nil, 1)
	tail.art = { face, stop }
	for _, t in ipairs(tail.art) do t:Hide() end
	button.tail = tail
	return tail
end

local function Drop(button)
	local tail = button.tail
	Shy.UI.DropMenu(tail, function(root)
		Shy.WriteMenuTitle(root)
		Shy.WriteMenu(root, Leave)
	end, {
		at = button, from = tail, width = Shy.MENU_WIDTH, align = "RIGHT",
		onShow = function() tail.open = true; TailLook(button) end,
		onHide = function() tail.open = nil; TailLook(button) end,
	})
end

-- The menu's Edit Mode button opens our Edit Mode when that's the one in use (Shy.HUD.Ours). The game's button can't
-- be changed, so an invisible button of ours (the "catch") covers it. The catch takes the click and lets hover
-- through, so the button still lights up. It's hidden in combat, when ours can't open.
local catch
local function OpenOurs()
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
	Leave()
	Shy.HUD.SetUnlocked(true)
end
-- Shows or hides the catch. `fighting` is true when combat is starting: PLAYER_REGEN_DISABLED fires just before
-- InCombatLockdown turns true.
local function Catch(fighting)
	local hud = Shy.HUD
	local over
	if fighting ~= true and not InCombatLockdown() and hud and hud.Ours() then
		for _, each in ipairs(GameMenuFrame.buttons or {}) do
			if each:IsShown() and each:GetText() == HUD_EDIT_MODE_MENU then over = each end
		end
	end
	if not over then
		if catch then catch:Hide() end
		return
	end
	if not catch then
		catch = CreateFrame("Button", nil, GameMenuFrame)
		catch.ignoreInLayout = true
		catch:SetMouseClickEnabled(true)
		catch:SetMouseMotionEnabled(false)
		catch:SetScript("OnClick", OpenOurs)
		Shy.GameMenuCatch = catch
	end
	catch.over = over
	catch:ClearAllPoints()
	catch:SetAllPoints(over)
	catch:SetFrameLevel(over:GetFrameLevel() + 5)
	catch:Show()
	-- Our Edit Mode never needs the reload that HUD.ReloadForEditMode offers.
	if hud.key and hud.key.owner == over then hud.key:Hide() end
end

-- Makes the button. Tried again after each addon loads, since the menu can load after login.
local button
local function Hook()
	if button or not GameMenuFrame then return end
	button = CreateFrame("Button", nil, GameMenuFrame, MENU.TEMPLATE)
	button.layoutIndex, button.bottomPadding = MENU.FIRST, MENU.GAP
	button:SetText(B.FAMILY)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local tail = MakeTail(button)
	button.caret = button:CreateTexture(nil, "OVERLAY")
	Shy.UI.Mipped(button.caret, Shy.MEDIA .. "GlyphCaret")
	button.caret:SetSize(MENU.CARET, MENU.CARET)
	button.mark = button:CreateTexture(nil, "OVERLAY")
	Shy.UI.Mipped(button.mark, Shy.MEDIA .. "ShyGlyph")
	button.mark:SetSize(MENU.MARK, MENU.MARK)
	-- BORDER: over the face and the tail's art, under the text and the hover light.
	button.split = { button:CreateTexture(nil, "BORDER"), button:CreateTexture(nil, "BORDER") }
	LaySplit(button)
	CutSplit(button)
	button:HookScript("OnSizeChanged", LaySplit)
	hooksecurefunc(button, "UpdateButton", function(self, state)
		CutSplit(self, state)
		TailLook(self, state)
	end)
	button:SetScript("OnClick", function(self, mouse)
		if mouse == "RightButton" then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			Drop(self)
			return
		end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
		Open()
	end)
	tail:SetScript("OnMouseDown", function(self)
		self.held = true
		TailLook(button)
	end)
	tail:SetScript("OnMouseUp", function(self)
		self.held = nil
		TailLook(button)
	end)
	tail:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Drop(button)
	end)
	button:HookScript("OnHide", function()
		tail.held = nil
		local ui = Shy.UI
		if ui and ui.MenuOwner and ui.MenuOwner() == tail then ui.CloseMenu() end
	end)
	button:SetShown(not Theirs())
	GO.Pad(button, function() Shy.Hub.Open() end)
	-- The menu sets its buttons' hover scripts again each time, which drops our hooks, so they're hooked again here.
	hooksecurefunc(GameMenuFrame, "InitButtons", function()
		button:SetShown(not Theirs())
		for _, each in ipairs(GameMenuFrame.buttons or {}) do
			Shy.HUD.ReloadForEditMode(each)
		end
		Catch()
	end)
	local fight = CreateFrame("Frame")
	fight:RegisterEvent("PLAYER_REGEN_DISABLED")
	fight:RegisterEvent("PLAYER_REGEN_ENABLED")
	fight:SetScript("OnEvent", function(_, event) Catch(event == "PLAYER_REGEN_DISABLED") end)
	Shy.GameMenuButton = button
end
Shy:On("SHY_LOGIN", Hook)
local late = CreateFrame("Frame")
late:RegisterEvent("ADDON_LOADED")
late:SetScript("OnEvent", function(self)
	Hook()
	if button then self:UnregisterEvent("ADDON_LOADED") end
end)
