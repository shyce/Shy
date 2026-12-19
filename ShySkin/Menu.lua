-- The micro menu (Edit Mode's "Menu"): each button becomes a slot.
-- Blizzard shows PushedBackground while a button's window is open, so that texture carries the glow.
-- The game menu button keeps its color: Blizzard turns it green, yellow or red while downloading.
--
-- A button's alert (the game's help tip saying you have unopened items in your collection, a talent to
-- spend, ...) is said on the family's card beside the menu, or beside the drawer's pull while a drawer
-- holds the menu (tucked, its buttons stand far too small to point at). The game's tip still decides
-- when an alert shows and goes; while the card speaks for it, it is only faded and deaf, and it gets both
-- back as it closes. The card's face and its x are secure clicks on the game's own buttons (the micro
-- button, the tip's close), so the game hears them as yours and nothing of its own is written by us:
-- two buttons of ours laid over the card by coordinates out of a fight, put away as one begins.

local ADDON, ns = ...
local UI = Shy.UI
local C = Shy.Skin.colors

local INSET = 3     -- buttons overlap their neighbours by a few pixels
local OPEN = 0.6    -- alpha of an open window's glow; Blizzard only shows and hides that texture

-- A glyph of ours where the game's doesn't read in one color (the Shop's is a gold "W"): a button's name -> its file.
-- A file holds the button's four states side by side, each a button's 32 x 40 units in the top of its quarter.
local OURS = { StoreMicroButton = "Interface\\AddOns\\ShySkin\\Media\\MenuShop" }
local CELL = {
	rest = { coords = { 0, 0.25, 0, 0.625 } }, over = { coords = { 0.25, 0.5, 0, 0.625 } },
	down = { coords = { 0.5, 0.75, 0, 0.625 } }, off = { coords = { 0.75, 1, 0, 0.625 } },
}

-- Ours goes on the textures the button already shows by state, so the game still picks the state.
local function Wear(kit, button, art)
	kit:Art(button:GetNormalTexture(), art, CELL.rest)
	kit:Art(button:GetPushedTexture(), art, CELL.down)
	kit:Art(button:GetDisabledTexture(), art, CELL.off)
	-- (Pressed, the game lights the button with its pressed art.)
	kit:Art(button:GetHighlightTexture(), art, button:GetButtonState() == "PUSHED" and CELL.down or CELL.over)
	-- The glyph an alert flashes.
	kit:Art(button.FlashContent, art, CELL.over)
	kit:Tint(button.FlashContent, C.hover)
end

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
	kit:Lit(button.PushedBackground, button, UI.colors.fill, INSET, INSET)
	kit:Fade(button.PushedBackground, OPEN)
	PaintGlyph(kit, button)
end

-- Theme-only recolor: kit:Tile already tracks SHY_THEME via Skin.lua; only glow and button glyphs re-tint here.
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

-- Blizzard parents every micro button it uses to the menu.
local function EachButton(fn, kit, ...)
	for i = 1, select("#", ...) do
		local child = select(i, ...)
		if child.Background and child.PushedBackground then fn(kit, child) end
	end
end

local function PaintButtons(kit)
	EachButton(PaintButton, kit, MicroMenu:GetChildren())
end

-- The alerts

local SYSTEM = "MicroButtons"   -- the help tips the micro menu's alerts are shown as
local CARD = "shyskin.alert"    -- the card's Shy.Hover.Stay id
local GAP = 6                   -- between the card and what it stands beside

local alert = {}                -- tip (the game's help tip), button (its micro button), text
local deaf = {}                 -- tip -> what it had before it was faded and deafened
local hooked = {}               -- tips whose OnHide is followed (they are pooled and reused)
local keys                      -- { face, close }: the secure buttons over the card
-- How long the keys' watch looks after the cursor moves (a drag moves the menu), and after they are laid (the card's
-- hints slide down as it opens).
local WATCH = { cursor = 0.25, laid = 1 }

-- The button's name as its tooltip says it, without the key bound to it.
local function Name(button)
	local words = button and button.tooltipText
	if type(words) ~= "string" then return nil end
	words = UI.PlainText(words):gsub("%s*%b()%s*$", "")
	return words ~= "" and words or nil
end

-- Beside the menu, toward the middle of the screen: on the left of a menu in the right half, hung from its
-- top in the upper half and stood on its foot in the lower. over = true: the anchor for above the menu instead
-- (below it when the menu is in the upper half), with the card's outer edge aligned to the menu's.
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

-- True if the card, where it is anchored now, overlaps no HUD piece other than the micro menu's own. Also true
-- if the card's rect can't be read.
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

-- The card goes and the game's tip is its own again.
local function Let()
	local tip = alert.tip
	alert.tip, alert.button, alert.text = nil, nil, nil
	if tip then Hear(tip) end
	Shy.Hover.Stay(CARD, nil)
	PutKeysAway()
end

-- A key over a region of the card, in UIParent's units.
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

-- The keys over the card where it stands now (out of a fight only: they are the game's secure buttons).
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

-- The card moved or grew (its hints slid down, the menu was dragged): the keys follow.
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
	-- The x lights under the mouse as it does when nothing lies over it.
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
	-- The keys follow the card while it moves or grows, and rest once it stands. The watch is a plain frame on the face:
	-- the face is secure, and nothing of ours is set on it in a fight.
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

-- The game's tip closed (its own x, its window opened, another alert came first): so does the card.
local function Closed(tip)
	if alert.tip == tip then Let() end
end

-- x on the card in a fight, where the keys can't be laid: the card goes, and the game's tip stays quiet
-- until the game closes it.
local function Dismiss()
	Shy.Hover.Stay(CARD, nil)
end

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
	local name = Name(button)
	local content = { title = name, text = info.text, hints = { { "left", name and ("Open " .. name) or "Open" } } }
	local card = Shy.Hover.Stay(CARD, content, { at = Where(button), onClose = Dismiss })
	-- If the spot beside the menu overlaps another HUD piece (the damage meter), try above the menu. If that
	-- overlaps too, go back to beside.
	if not Clear(card, button) then
		Shy.Hover.Stay(CARD, content, { at = Where(button, true), onClose = Dismiss })
		if not Clear(card, button) then Shy.Hover.Stay(CARD, content, { at = Where(button), onClose = Dismiss }) end
	end
	Keys()
	Lay()
end

-- The micro menu's alert showing now, if any.
local function Showing()
	for tip in HelpTip.framePool:EnumerateActive() do
		if tip.info and tip.info.system == SYSTEM then return tip end
	end
end

ns.MenuAlert = { Parts = function() return alert, keys, deaf end, Name = Name, Where = Where }

ns.Module({
	id = "menu",
	title = "Micro menu",
	desc = "The small menu buttons get steel frames, and their alerts show on a card beside them.",
	group = "screen",
	words = "micro buttons",
	keepsGameArt = true,   -- (under the game's own look the buttons and their frame stay the game's: Silver.lua tints them)

	Hook = function(m)
		-- Blizzard swaps the icons' art whenever a window opens or closes.
		hooksecurefunc("UpdateMicroButtons", function()
			if m.on then PaintButtons(m.kit) end
		end)
		-- A press lays the game's art on the button's lit texture again, with no word to the menu: ours goes back on.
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
		-- The keys are secure: away as a fight begins, back over the card once it ends.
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
		-- (In a look that keeps the game's art its band stays behind the buttons, as the game draws it.)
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

	-- A change of theme: the buttons' colors (an alert's card and tiles wear the theme themselves).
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
