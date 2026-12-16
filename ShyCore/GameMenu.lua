-- The way in from the game menu (Esc): its first button, over Options, in the menu's own make (its button template).
-- It is a button of ours, a child of the menu that the menu's layout stands first (its layoutIndex under the game's,
-- which start at 1) with a section's gap under it. Nothing of the menu's own is touched: a button the menu adds after
-- addon code has written its state is tainted, and the game then refuses what it does (Exit Game, Logout). Its
-- buttons only get a post-hook on hover, for Edit Mode while that waits for a reload.
-- A split button. Its words, in the middle with the family's mark at the left end, open the family's window, as /shy
-- does (the walk through it until the character is set up). Its caret's part
-- at the right end is a button of its own (the tail): it lights and presses alone, in the template's own art cut to it,
-- and drops the Shy menu (Shy.WriteMenu, the minimap button's: Settings at its top) from under itself. While the menu
-- hangs there the tail stays pressed and lit, its caret turned up, and the menu's tab stands under it. A right click
-- on the words drops it too, and a pick from it closes the game menu. ShySkin's game menu has a button of its own
-- while it dresses the menu (it says so: its `owns.gamemenu`), and this one stands down.

local Shy = Shy
local B = Shy.Brand

-- FIRST: its place among the menu's buttons. GAP: the room under it (the menu's own section gap, AddSection's).
-- TAIL: the caret's part at its right end, the split at its left edge; CARET: the caret's size. MARK: the family's
-- mark at the left end, the caret's mirror.
local MENU = { FIRST = 0, GAP = 20, TEMPLATE = "GameMenuFrameButtonTemplate", TAIL = 40, CARET = 12, MARK = 16 }

-- The split: a bar of the button's own steel rim down its face, the face's red bevel along each side, so the words
-- and the caret stand in two panels of one frame. Cut from the button's left end as the template draws it: texels
-- FROM to TO across (the rim's inner half, its keyline, the bevel inside) and ROWS down (no corner in them). The
-- bar's right half is that cut, its left half the cut mirrored. FACE: where the face starts inside the rim. EDGE:
-- the bar runs from the top rim's keyline to the foot's, this far in from each.
local SPLIT = { FROM = 14, TO = 30, ROWS = { 30, 100 }, FACE = 20, EDGE = 18 }

local function Theirs()
	local skin = Shy.addons.Skin
	return skin ~= nil and skin.owns ~= nil and skin.owns.gamemenu == true
end

-- Leaving the menu for something of ours: the one way, for this button and ShySkin's (Shy.GameMenu).
--   Shy.GameMenu.Leave()             the menu put away, where our code may: never in a fight (the panel manager
--                                    refuses it; Esc closes it), never while the pad's A is held in gamepad mode
--                                    (put away from our code under a press of A, the game's gamepad state would run
--                                    as ours after: no jumping, no talking to anyone). A mouse click in gamepad mode
--                                    puts it away as it would anywhere: measured in game, the pad works after.
--   Shy.GameMenu.Pad(button, open)   a button of ours on the menu. In gamepad mode A on it runs the game's own Toggle
--                                    Game Menu binding: the game closes its menu its own way, and open() runs the
--                                    moment it has gone. With the mouse, its click calls Leave() then open().
local GO = { opens = setmetatable({}, { __mode = "k" }) }
Shy.GameMenu = GO
function GO.Leave()
	if not GameMenuFrame:IsShown() or InCombatLockdown() then return end
	if Shy.UI.PadOn() and IsKeyDown("PAD1") then return end
	HideUIPanel(GameMenuFrame)
end
-- The game walks the menu's buttons itself, its ends joined (up from the first: the last). Ours stands over them
-- all, outside that walk: the ends are joined through ours instead, so the pad comes back to it from either end.
-- Whichever button of ours is up (this one or ShySkin's). Its marks are taken only out of a fight.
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
	-- (The menu makes its buttons again on every show: joined again each time, once every button of ours has been
	-- shown or put away for it.)
	hooksecurefunc(GameMenuFrame, "InitButtons", function() C_Timer.After(0, GO.Wrap) end)
	-- (The pad's A is down while the game runs the binding: a B or Esc that closes the menu opens nothing.)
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

-- The art's state from a button state: pressed or out of use, as the template names its pieces.
local function Postfix(self, state)
	if not self:IsEnabled() then return "-Disabled" end
	return state == "PUSHED" and "-Pressed" or ""
end

-- The split cut from the art the button wears now.
local function CutSplit(self, state)
	local art = self:GetLeftAtlasName() .. Postfix(self, state or self:GetButtonState())
	local info = C_Texture.GetAtlasInfo(art)
	if not info then return end
	local u0, u1 = SPLIT.FROM / info.width, SPLIT.TO / info.width
	local v0, v1 = SPLIT.ROWS[1] / info.height, SPLIT.ROWS[2] / info.height
	Shy.UI.AtlasCut(self.split[1], art, u1, u0, v0, v1)
	Shy.UI.AtlasCut(self.split[2], art, u0, u1, v0, v1)
end

-- The template's art under the tail alone, in the state given. The right end is wider than the tail (82 on a button
-- 36 tall), so the tail gets its last part, cut at the split. Should the end ever be narrower, the face fills the rest.
local function TailArt(self, post)
	local face, stop = self.tail.art[1], self.tail.art[2]
	local left = C_Texture.GetAtlasInfo(self:GetLeftAtlasName())
	local right = C_Texture.GetAtlasInfo(self:GetRightAtlasName())
	local h = self:GetHeight()
	if not (left and right) or left.height <= 0 or right.width <= 0 or h <= 0 then return end
	-- The end at the button's height, and as much of it as the template shows (it trims the ends on a short button).
	local full = right.width * h / left.height
	local cap = math.min(self.Right:GetWidth() * self.Right:GetScale(), full)
	local over = math.min(cap, MENU.TAIL)   -- the end's share of the tail, at its right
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

-- The tail as it is now. Sunk while held or while its menu hangs: the template's pressed art over its part alone.
-- While the words are held it keeps the art at rest, so only the part you press goes down. Open, its light stays on
-- and its caret turns up.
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
	-- The mark mirrors the caret at the left end, and goes down with the words.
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

-- Its texels at the button's scale, as the template scales its art (the button's height over the art's). The caret
-- in the middle of its panel, from the bar's keyline to the right rim's. The template's light cut in two at the split:
-- the words' share on the button, the tail's on the tail, so each lights alone.
local function LaySplit(self)
	local info = C_Texture.GetAtlasInfo(self:GetLeftAtlasName())
	local h, w = self:GetHeight(), self:GetWidth()
	if not info or info.height <= 0 or h <= 0 or w <= MENU.TAIL then return end
	local k = h / info.height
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
	-- The words in the middle of the button, in line with the menu's own.
	local text = self:GetFontString()
	if text then
		text:ClearAllPoints()
		text:SetPoint("CENTER")
	end
	TailLook(self)
end

-- The tail: over the button's right end, its art drawn by the button (under the split and the caret).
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
	-- Its own art over the template's (TailArt lays it): the face, then the right end.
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

-- Edit Mode is ours (Shy.HUD.Ours): the menu's Edit Mode button opens ours. The game's button is never touched.
-- A frame of ours with nothing to see (the catch) stands over it for as long as the menu is up, anchored to it and
-- no part of the menu's layout. It takes the click and lets the mouse's hover through, so the game's own button
-- lights under it exactly as the menu's others do, in whatever dress the menu wears.
-- In a fight ours can't open: the catch is away, and the game's button is left to the game.
local catch
local function OpenOurs()
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
	Leave()
	Shy.HUD.SetUnlocked(true)
end
-- The catch as the menu stands now: there under "Ours" out of a fight, else away.
-- `fighting`: a fight is starting (the game says so a moment before it locks down).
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
	-- (Ours opens whatever was written into the game's: no reload key over the button.)
	if hud.key and hud.key.owner == over then hud.key:Hide() end
end

-- The menu may load after you log in: made once it is there, shown each time the menu fills itself.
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
	-- (Over the face and the tail's art, under the words and the lights.)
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
	-- Its Edit Mode while that waits for a reload (Shy.HUD.ReloadForEditMode). The menu sets every button's hover
	-- script again on each fill, which drops a hook made on the last one: each button is hooked on every fill.
	hooksecurefunc(GameMenuFrame, "InitButtons", function()
		button:SetShown(not Theirs())
		for _, each in ipairs(GameMenuFrame.buttons or {}) do
			Shy.HUD.ReloadForEditMode(each)
		end
		Catch()
	end)
	-- (The menu can be up as a fight starts or ends.)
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
