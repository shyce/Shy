-- Restyles the micro menu and its alerts.
--
-- An alert is one of the game's help tips on a micro button, like "You have unspent talent points". We show it on a
-- card beside the menu. The game's tip still decides when the alert starts and ends. It's only made invisible
-- and unclickable meanwhile.
--
-- Clicks on the card have to reach the game's buttons securely. So two invisible secure buttons (`keys`) lie over it:
-- one clicks the micro button, the other clicks the tip's close button. They can't be moved in combat, so they're hidden
-- then.

local ADDON, ns = ...
local UI = Shy.UI
local C = Shy.Skin.colors

local INSET = 3     -- the micro buttons overlap each other by a few pixels
local OPEN = 0.6    -- alpha of the light on a button whose window is open

-- Our icons, for buttons whose Blizzard icon doesn't work in one color: button name -> texture. The Shop's is a gold
-- W. The texture has the button's four states side by side (CELL).
local OURS = { StoreMicroButton = "Interface\\AddOns\\ShySkin\\Media\\MenuShop" }
local CELL = {
	rest = { coords = { 0, 0.25, 0, 0.625 } }, over = { coords = { 0.25, 0.5, 0, 0.625 } },
	down = { coords = { 0.5, 0.75, 0, 0.625 } }, off = { coords = { 0.75, 1, 0, 0.625 } },
}

-- Puts our icon on a button.
local function Wear(kit, button, art)
	kit:Art(button:GetNormalTexture(), art, CELL.rest)
	kit:Art(button:GetPushedTexture(), art, CELL.down)
	kit:Art(button:GetDisabledTexture(), art, CELL.off)
	-- While the button is pressed, the game uses the pressed art for the highlight too.
	kit:Art(button:GetHighlightTexture(), art, button:GetButtonState() == "PUSHED" and CELL.down or CELL.over)
	-- The icon that flashes during an alert.
	kit:Art(button.FlashContent, art, CELL.over)
	kit:Tint(button.FlashContent, C.hover)
end

-- The game menu button keeps its color, because the game turns it green, yellow or red while downloading.
local function PaintGlyph(kit, button)
	local art = OURS[button:GetName()]
	if art then Wear(kit, button, art) end
	kit:Button(button, C.glyph, C.lit, C.hover, button == MainMenuMicroButton)
end

local TILE_OPTS = { x = INSET, y = INSET }
local wasGameArt, wasSlotStyle

local function PaintButton(kit, button)
	kit:Hide(button.Background)
	kit:Tile(button, TILE_OPTS)
	-- Blizzard shows this texture while the button's window is open.
	kit:Lit(button.PushedBackground, button, UI.colors.fill, INSET, INSET)
	kit:Fade(button.PushedBackground, OPEN)
	PaintGlyph(kit, button)
end

-- New theme colors. What kit:Tile drew isn't here, because it follows SHY_THEME itself.
local slotStyleChanged
local function RecolorButton(kit, button)
	if slotStyleChanged then
		kit:Lit(button.PushedBackground, button, UI.colors.fill, INSET, INSET)
	else
		kit:Tint(button.PushedBackground, UI.colors.fill, true)
	end
	if OURS[button:GetName()] then kit:Tint(button.FlashContent, C.hover) end
	kit:Button(button, C.glyph, C.lit, C.hover, button == MainMenuMicroButton)
end

-- ...: the menu's children. The micro buttons that the game uses are among them.
local function EachButton(fn, kit, ...)
	for i = 1, select("#", ...) do
		local child = select(i, ...)
		if child.Background and child.PushedBackground then fn(kit, child) end
	end
end

local function PaintButtons(kit)
	EachButton(PaintButton, kit, MicroMenu:GetChildren())
end

-- Alerts

local SYSTEM = "MicroButtons"   -- the `system` of these help tips
local CARD = "shyskin.alert"    -- the card's id for Shy.Hover.Stay
local GAP = 6                   -- between the card and the menu

local alert = {}                -- the current one: { tip = the game's help tip, button = its micro button, text }
local deaf = {}                 -- tip -> its alpha and mouse settings from before Deafen
local hooked = {}               -- tips whose OnHide we've hooked. The game reuses them
local keys                      -- { face, close, watch, driver, at = the card's rect when they were placed }
-- How many seconds to keep checking whether the card moved: after the mouse moves, since you may be dragging the menu,
-- and after placing the keys, since the card still grows while it opens.
local WATCH = { cursor = 0.25, laid = 1 }

-- The button's name from its tooltip, without the key binding in brackets.
local function Name(button)
	local words = button and button.tooltipText
	if type(words) ~= "string" then return nil end
	words = UI.PlainText(words):gsub("%s*%b()%s*$", "")
	return words ~= "" and words or nil
end

-- Returns the card's anchor: beside the menu, on the side toward the middle of the screen.
-- over: above the menu instead, or below it if the menu is in the upper half of the screen.
-- If the menu is in a drawer, its buttons are tiny, so the card goes beside the drawer's handle ("pull").
local function Where(button, over)
	local anchor = button:GetParent() or button
	local _, pull = Shy.Drawer.Holding(button)
	if pull then anchor = pull end
	local x, y = anchor:GetCenter()
	local left, top = true, true
	if x and y and not issecretvalue(x) and not issecretvalue(y) then
		local s = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
		left = x * s > UIParent:GetWidth() / 2
		top = y * s > UIParent:GetHeight() / 2
	end
	local edge = top and "TOP" or "BOTTOM"
	if over then
		local side = left and "RIGHT" or "LEFT"
		return { edge .. side, anchor, (top and "BOTTOM" or "TOP") .. side, 0, top and -GAP or GAP }
	end
	if left then return { edge .. "RIGHT", anchor, edge .. "LEFT", -GAP, 0 } end
	return { edge .. "LEFT", anchor, edge .. "RIGHT", GAP, 0 }
end

-- Whether the card covers none of the frames in Shy.HUD, apart from the micro menu. Also true if the card's position is
-- secret.
local function Clear(card, button)
	local left, bottom, width, height = card:GetRect()
	if not (left and bottom and width and height) or issecretvalue(left) or issecretvalue(bottom)
		or issecretvalue(width) or issecretvalue(height) then return true end
	local own, frame = nil, button
	while frame and not own do
		own = Shy.HUD.Adopted(frame)
		frame = frame:GetParent()
	end
	local s = card:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return Shy.HUD.Clear(left * s, bottom * s, (left + width) * s, (bottom + height) * s, own)
end

-- Makes the game's tip invisible and unclickable. Hear undoes it.
local function Deafen(tip)
	if deaf[tip] then return end
	deaf[tip] = { alpha = tip:GetAlpha(), mouse = tip:IsMouseEnabled(),
		close = tip.CloseButton and tip.CloseButton:IsMouseEnabled(), okay = tip.OkayButton and tip.OkayButton:IsMouseEnabled() }
	tip:SetAlpha(0)
	tip:EnableMouse(false)
	if tip.CloseButton then tip.CloseButton:EnableMouse(false) end
	if tip.OkayButton then tip.OkayButton:EnableMouse(false) end
end

local function Hear(tip)
	local was = deaf[tip]
	if not was then return end
	deaf[tip] = nil
	tip:SetAlpha(was.alpha)
	tip:EnableMouse(was.mouse)
	if tip.CloseButton then tip.CloseButton:EnableMouse(was.close) end
	if tip.OkayButton then tip.OkayButton:EnableMouse(was.okay) end
end

local function PutKeysAway()
	if not keys or InCombatLockdown() then return end
	keys.face:Hide()
	keys.close:Hide()
	keys.at = nil
end

-- Closes the card and restores the game's tip.
local function Let()
	local tip = alert.tip
	alert.tip, alert.button, alert.text = nil, nil, nil
	if tip then Hear(tip) end
	Shy.Hover.Stay(CARD, nil)
	PutKeysAway()
end

-- Places a key exactly over a region of the card. It isn't anchored to the card, because then the card would become
-- protected in combat.
local function Cover(key, card, region, level)
	local left, bottom, width, height = region:GetRect()
	if not (left and bottom and width and height) or issecretvalue(left) then
		key:Hide()
		return false
	end
	local s = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
	key:SetFrameStrata(card:GetFrameStrata())
	key:SetFrameLevel(card:GetFrameLevel() + level)
	key:ClearAllPoints()
	key:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * s, bottom * s)
	key:SetSize(width * s, height * s)
	key:Show()
	return true
end

-- Places both keys over the card.
local function Lay()
	if not keys or InCombatLockdown() then return end
	local card, tip = Shy.Hover.Staying(CARD), alert.tip
	if not (card and tip and tip:IsShown()) then
		PutKeysAway()
		return
	end
	keys.face:SetAttribute("clickbutton", alert.button)
	keys.close:SetAttribute("clickbutton", tip.CloseButton)
	if not Cover(keys.face, card, card, 20) then return end
	if card.x and card.x:IsShown() and tip.CloseButton then
		Cover(keys.close, card, card.x, 30)
	else
		keys.close:Hide()
	end
	local at = keys.at or {}
	at[1], at[2], at[3], at[4] = card:GetRect()
	keys.at = at
	keys.driver:Wake(WATCH.laid)
end

-- Whether the card moved or changed size since the keys were placed.
local function Moved(card)
	local at = keys.at
	if not at then return true end
	local left, bottom, width, height = card:GetRect()
	return left ~= at[1] or bottom ~= at[2] or width ~= at[3] or height ~= at[4]
end

local function Keys()
	if keys then return keys end
	local function Key(name)
		local key = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
		key:RegisterForClicks("AnyUp", "AnyDown")
		key:SetAttribute("type1", "click")
		key:Hide()
		return key
	end
	keys = { face = Key("ShySkinAlertKey"), close = Key("ShySkinAlertClose") }
	-- Passes hovers on to the card's close button, so it still lights up.
	local function Pass(script)
		return function()
			local card = Shy.Hover.Staying(CARD)
			local x = card and card.x
			local fn = x and x:GetScript(script)
			if fn then fn(x) end
		end
	end
	keys.close:SetScript("OnEnter", Pass("OnEnter"))
	keys.close:SetScript("OnLeave", Pass("OnLeave"))
	-- The driver needs a frame that isn't secure, so it doesn't use the face itself.
	keys.watch = CreateFrame("Frame", nil, keys.face)
	keys.driver = Shy.Driver(keys.watch, "frame: menu alert keys", function()
		if InCombatLockdown() then return false end
		local card = Shy.Hover.Staying(CARD)
		if not (card and alert.tip) then
			PutKeysAway()
			return false
		end
		if not Moved(card) then return false end
		Lay()
		return true
	end)
	Shy.Hover.OnCursor(function()
		if keys.face:IsShown() then keys.driver:Wake(WATCH.cursor) end
	end, function() return keys.face:IsShown() end)
	return keys
end

-- OnHide of the game's tip.
local function Closed(tip)
	if alert.tip == tip then Let() end
end

-- The card's close button, which you can only reach in combat. The game's tip stays invisible until the game closes
-- it.
local function Dismiss()
	Shy.Hover.Stay(CARD, nil)
end

-- Shows a help tip on our card.
local function Take(tip)
	local info = tip.info
	local button = tip.relativeRegion
	if not (info and button) then return end
	if alert.tip and alert.tip ~= tip then Let() end
	if not hooked[tip] then
		hooked[tip] = true
		tip:HookScript("OnHide", Closed)
	end
	alert.tip, alert.button, alert.text = tip, button, info.text
	Deafen(tip)
	local content = { title = Name(button), text = info.text }
	local card = Shy.Hover.Stay(CARD, content, { at = Where(button), onClose = Dismiss })
	-- If it covers something beside the menu, try above it. If it covers something there too, go back.
	if not Clear(card, button) then
		Shy.Hover.Stay(CARD, content, { at = Where(button, true), onClose = Dismiss })
		if not Clear(card, button) then Shy.Hover.Stay(CARD, content, { at = Where(button), onClose = Dismiss }) end
	end
	Keys()
	Lay()
end

-- The help tip that's showing on a micro button, or nil.
local function Showing()
	for tip in HelpTip.framePool:EnumerateActive() do
		if tip.info and tip.info.system == SYSTEM then return tip end
	end
end

ns.MenuAlert = { Parts = function() return alert, keys, deaf end, Name = Name, Where = Where }

ns.Module({
	id = "menu",
	title = "Micro menu",
	desc = "The small menu buttons match your theme, and their alerts show on a card beside them.",
	group = "screen",
	words = "micro buttons",
	keepsGameArt = true,   -- Silver.lua tints the game's art then

	Hook = function(m)
		-- Runs whenever a window opens or closes, and sets the icons' art again.
		hooksecurefunc("UpdateMicroButtons", function()
			if m.on then PaintButtons(m.kit) end
		end)
		-- Pressing a button also puts the game's art back on its highlight.
		for name in pairs(OURS) do
			local button = _G[name]
			if button and button.SetPushed and button.SetNormal then
				local function Again()
					if m.on then PaintGlyph(m.kit, button) end
				end
				hooksecurefunc(button, "SetPushed", Again)
				hooksecurefunc(button, "SetNormal", Again)
			end
		end
		hooksecurefunc(HelpTip, "Show", function(_, _, info)
			if not (m.on and info and info.system == SYSTEM) then return end
			for tip in HelpTip.framePool:EnumerateActive() do
				if tip.info == info then
					Take(tip)
					return
				end
			end
		end)
		-- Secure frames can still be hidden in PLAYER_REGEN_DISABLED, but not after.
		local fight = CreateFrame("Frame")
		fight:RegisterEvent("PLAYER_REGEN_DISABLED")
		fight:RegisterEvent("PLAYER_REGEN_ENABLED")
		fight:SetScript("OnEvent", function(_, event)
			if not keys then return end
			if event == "PLAYER_REGEN_DISABLED" then
				keys.face:Hide()
				keys.close:Hide()
				keys.at = nil
			else
				Lay()
			end
		end)
	end,

	Paint = function(m, kit)
		wasGameArt = ns.GameArt()
		wasSlotStyle = Shy.Slot and Shy.Slot.Style and Shy.Slot.Style() or nil
		if not wasGameArt then
			kit:Hide(MicroMenu.BorderArt)
			kit:Hide(MicroMenu.BackgroundArt)
		end
		PaintButtons(kit)
		local tip = Showing()
		if tip then Take(tip) end
	end,

	Recolors = function()
		return wasGameArt == ns.GameArt()
	end,

	Recolor = function(m, kit)
		local style = Shy.Slot and Shy.Slot.Style and Shy.Slot.Style() or nil
		slotStyleChanged = style ~= wasSlotStyle
		wasSlotStyle = style
		EachButton(RecolorButton, kit, MicroMenu:GetChildren())
	end,

	Clear = function()
		Let()
	end,
})
