-- The game menu (Esc) as a Shy window: its buttons as plates, and a Shy button on a row of its own above
-- them. The Shy button is split in two plates: its words open setup; its caret's plate, or a right click, drops the
-- Shy menu (ShyCore's Shy.WriteMenu, as the minimap button's: Settings at its top) from under the caret, the caret's
-- plate held lit while it hangs, and picking from it closes the game menu.
-- The menu is a vertical layout frame that makes its buttons again on every show (InitButtons). The plate
-- goes on its border, which the layout ignores, and grows up over the Shy row; the Shy button is ours, on
-- the border too, so the layout never measures it and Blizzard's code never reads it. The plate is the
-- menu's housing, so ShyTweaks' window mover drags it by its strip and scales it by its corners and sides.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin

local W, H = 200, 28            -- a menu button: Blizzard's are 36 tall (MainMenuFrameButtonTemplate), stood at H
local BUTTON = { 2, 2, 2, 2 }   -- the plate in a button: rows of 24 with 4 between (the layout stacks them flush)
local TEXT = 14                 -- the buttons' words
local SECTION = 20              -- between sections, as MainMenuFrameMixin:AddSection
local ROOM = 14                 -- the plate's margin round the rows, and the title line's above them

-- Blizzard's buttons stood at H, with the height each had, to give back when the skin lets go. The menu lays
-- its buttons out by their heights just after it makes them (InitButtons, then the layout on show).
local tall = setmetatable({}, { __mode = "k" })
local GLYPH = 16                -- the Shy glyph before its words
-- The Shy button is split: the words' plate, then a seam, then the caret's plate at its right end (the tail), each
-- lit and pressed alone. TAIL: the tail plate's width; SEAM: between the two; CARET: its glyph.
local TAIL, SEAM, CARET = 36, 2, 10

-- The plate's inset on the menu: round the rows, and up over the Shy row and the title strip.
local function Inset(frame)
	local left, right = frame.leftPadding or 28, frame.rightPadding or 28
	local top, bottom = frame.topPadding or 48, frame.bottomPadding or 34
	local shyTop = H - (top - SECTION)   -- the Shy button's top, above the menu's
	return {
		left + BUTTON[1] - ROOM,
		-(shyTop - BUTTON[2] + ROOM + UI.HEAD.window.line),
		right + BUTTON[3] - ROOM,
		bottom + BUTTON[4] - ROOM,
	}
end

-- The panel manager refuses addon code in a fight: the menu stays up then (Esc closes it).
local function Leave()
	if GameMenuFrame:IsShown() and not InCombatLockdown() then HideUIPanel(GameMenuFrame) end
end

-- The tail's plate as it is now: lit at rest and held lit while its menu hangs, its caret turned up then.
local function TailLook(tail)
	if not tail.kit or ns.GameArt() then return end
	local open = tail.open == true
	local set = tail.kit:Key(tail, { own = true, icon = Skin.GLYPH.caret, iconSize = CARET, on = open })
	if set and set.Turn then set:Turn(open and math.pi or 0) end
	if open then tail:LockHighlight() else tail:UnlockHighlight() end
end

-- The menu drops from the tail, flush under it, its right edge on the tail's: the tab on its top edge under it.
local function OpenList(tail)
	UI.DropMenu(tail, function(root)
		if Shy.WriteMenuTitle then Shy.WriteMenuTitle(root) end
		Shy.WriteMenu(root, Leave)
	end, {
		from = tail,
		width = Shy.MENU_WIDTH,
		align = "RIGHT",
		onShow = function(self) self.open = true; TailLook(self) end,
		onHide = function(self) self.open = nil; TailLook(self) end,
	})
end

local function Build(owner)
	local holder = CreateFrame("Frame", nil, owner)
	holder:EnableMouse(true)   -- the plate above the menu: a click there doesn't fall through to the world
	local b = CreateFrame("Button", nil, holder)
	holder.button = b
	b:SetSize(W, H)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local text = b:CreateFontString(nil, "OVERLAY")
	-- (The words in the middle of the button, in line with the menu's own; the glyph at the left end, the caret's mirror.)
	text:SetPoint("CENTER")
	b:SetFontString(text)
	b:SetNormalFontObject(GameFontHighlight)
	b:SetText(Shy.Brand.FAMILY)
	b.glyph = b:CreateTexture(nil, "OVERLAY")
	UI.Mipped(b.glyph, Shy.MEDIA .. "ShyGlyph")
	b.glyph:SetSize(GLYPH, GLYPH)
	b.glyph:SetPoint("CENTER", b, "LEFT", BUTTON[1] + TAIL / 2, 0)
	-- The tail: a button of its own over the plate's right end, so it lights and presses alone.
	local tail = CreateFrame("Button", nil, b)
	b.tail = tail
	tail:SetPoint("TOPRIGHT", b, "TOPRIGHT", -BUTTON[3], -BUTTON[2])
	tail:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -BUTTON[3], BUTTON[4])
	tail:SetWidth(TAIL)
	tail:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	b:SetScript("OnEnter", function(self)
		UI.Tip(self, Shy.Brand.FAMILY, nil, { side = "RIGHT", hints = { { "left", "Set up" }, { "right", "Settings and more" } } })
	end)
	b:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	b:SetScript("OnClick", function(self, mouseButton)
		UI.TipHide(self, true)
		if mouseButton == "RightButton" then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			OpenList(tail)
			return
		end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
		Leave()
		if Shy.Setup then Shy.Setup.Start() else Shy.Hub.Open("settings") end
	end)
	tail:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		OpenList(tail)
	end)
	b:SetScript("OnHide", function()
		if UI.MenuOwner() == tail then UI.CloseMenu() end
	end)
	return holder
end

local function PaintShy(kit, frame, inset)
	local holder = ns.Own(kit, frame.Border, "shy", Build)
	-- Under the window mover's drag strip on the title (a child of the menu, a level up); the button above both.
	holder:SetFrameLevel(frame:GetFrameLevel())
	holder.button:SetFrameLevel(frame:GetFrameLevel() + 2)
	holder:ClearAllPoints()
	holder:SetPoint("TOPLEFT", frame, "TOPLEFT", inset[1], -inset[2])
	holder:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -inset[3], 0)
	local b = holder.button
	b:ClearAllPoints()
	b:SetPoint("BOTTOM", frame, "TOP", 0, -((frame.topPadding or 48) - SECTION))
	-- The words' plate ends a seam before the tail's.
	ns.Button(kit, b, { BUTTON[1], BUTTON[2], BUTTON[3] + TAIL + SEAM, BUTTON[4] }, TEXT)
	b.glyph:SetVertexColor(Shy.Theme.Accent())
	b.tail:SetFrameLevel(b:GetFrameLevel() + 1)
	b.tail.kit = kit
	TailLook(b.tail)
end

-- Blizzard's buttons, made again on every show.
local function PaintButtons(kit)
	for button in GameMenuFrame.buttonPool:EnumerateActive() do
		if not tall[button] then tall[button] = button:GetHeight() end
		button:SetHeight(H)
		ns.Button(kit, button, BUTTON, TEXT)
	end
end

ns.Module({
	id = "gamemenu",
	title = "Game menu",
	desc = "The Esc menu becomes a steel panel, with a button on top that opens setup.",
	group = "window",
	keepsGameArt = true,   -- (under the game's own look the menu is the game's, its ShyUI button the core's in the game's make)
	words = "escape main",

	Ready = function() return GameMenuFrame ~= nil end,
	-- Dressed as it first opens: the game sets its buttons up as it shows (InitButtons), then lays it out.
	opens = function() return GameMenuFrame end,
	-- (The core's own button over the menu stands down while this is on.)
	Switch = function(_, on) ns.Claim("gamemenu", on) end,

	Hook = function(mod)
		hooksecurefunc(GameMenuFrame, "InitButtons", function()
			if mod.owed then ns.Open(mod) elseif mod.on then PaintButtons(mod.kit) end
		end)
	end,

	Paint = function(_, kit)
		local frame = GameMenuFrame
		local inset = Inset(frame)
		local border = frame.Border
		kit:HideRegions(border)
		for _, piece in ipairs({ "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
			"TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center", "Bg" }) do
			kit:Hide(border[piece])
		end
		local header = frame.Header
		kit:Hide(header.LeftBG)
		kit:Hide(header.RightBG)
		kit:Hide(header.CenterBG)
		local set = kit:Head(border, { to = frame, inset = inset, text = header.Text, right = UI.HEAD.window.pad })
		-- The panel is larger than the menu: the window mover drags it by the panel's strip and grips its corners.
		Shy.HUD.SetHousing(frame, kit:Outline(set))
		PaintShy(kit, frame, inset)
		PaintButtons(kit)
	end,

	Clear = function()
		Shy.HUD.SetHousing(GameMenuFrame, nil)
		for button, height in pairs(tall) do button:SetHeight(height) end
		wipe(tall)
	end,
})
