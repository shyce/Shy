-- Restyles the game menu (Esc), and adds our button above the game's. Its text opens setup. The arrow at its right end
-- (the "tail"), or a right-click, opens the same menu as our minimap button.
--
-- The game makes the menu's buttons again on every show (InitButtons), then stacks them by their heights. Our panel
-- and button go on the menu's border frame, which that layout ignores.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin

local W, H = 200, 28            -- a menu button. Blizzard's are 36 tall, and we shrink them to H
local BUTTON = { 2, 2, 2, 2 }   -- our button art's inset, which leaves a gap between the rows
local TEXT = 14                 -- font size
local SECTION = 20              -- gap between sections, same as MainMenuFrameMixin:AddSection
local ROOM = 14                 -- the panel's margin around the rows

local tall = setmetatable({}, { __mode = "k" })   -- button -> the height Blizzard gave it
local GLYPH = 16
local TAIL, SEAM, CARET = 36, 2, 10   -- the tail's width, the gap before it, and the size of its arrow

-- The panel's inset on the menu. The top is negative, to make room for our button and the title.
local function Inset(frame)
	local left, right = frame.leftPadding or 28, frame.rightPadding or 28
	local top, bottom = frame.topPadding or 48, frame.bottomPadding or 34
	local shyTop = H - (top - SECTION)   -- how far our button reaches above the menu's top
	return {
		left + BUTTON[1] - ROOM,
		-(shyTop - BUTTON[2] + ROOM + UI.HEAD.window.line),
		right + BUTTON[3] - ROOM,
		bottom + BUTTON[4] - ROOM,
	}
end

local function Leave() Shy.GameMenu.Leave() end
local function Go()
	if Shy.Setup then Shy.Setup.Start() else Shy.Hub.Open("settings") end
end

-- While the tail's menu is open it stays lit and its arrow points up.
local function TailLook(tail)
	if not tail.kit or ns.GameArt() then return end
	local open = tail.open == true
	local set = tail.kit:Key(tail, { own = true, icon = Skin.GLYPH.caret, iconSize = CARET, on = open })
	if set and set.Turn then set:Turn(open and math.pi or 0) end
	if open then tail:LockHighlight() else tail:UnlockHighlight() end
end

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
	holder:EnableMouse(true)   -- this part is outside the menu, so clicks would go through to the world
	local b = CreateFrame("Button", nil, holder)
	holder.button = b
	b:SetSize(W, H)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local text = b:CreateFontString(nil, "OVERLAY")
	text:SetPoint("CENTER")
	b:SetFontString(text)
	b:SetNormalFontObject(GameFontHighlight)
	b:SetText(Shy.Brand.FAMILY)
	b.glyph = b:CreateTexture(nil, "OVERLAY")
	UI.Mipped(b.glyph, Shy.MEDIA .. "ShyGlyph")
	b.glyph:SetSize(GLYPH, GLYPH)
	b.glyph:SetPoint("CENTER", b, "LEFT", BUTTON[1] + TAIL / 2, 0)
	local tail = CreateFrame("Button", nil, b)
	b.tail = tail
	tail:SetPoint("TOPRIGHT", b, "TOPRIGHT", -BUTTON[3], -BUTTON[2])
	tail:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -BUTTON[3], BUTTON[4])
	tail:SetWidth(TAIL)
	tail:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	b:SetScript("OnEnter", function(self)
		UI.Tip(self, Shy.Brand.FAMILY, nil, { side = "RIGHT" })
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
		Go()
	end)
	Shy.GameMenu.Pad(b, Go)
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
	-- Move.lua's drag area is one level above the menu. The holder goes below it, and the button above.
	holder:SetFrameLevel(frame:GetFrameLevel())
	holder.button:SetFrameLevel(frame:GetFrameLevel() + 2)
	holder:ClearAllPoints()
	holder:SetPoint("TOPLEFT", frame, "TOPLEFT", inset[1], -inset[2])
	holder:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -inset[3], 0)
	local b = holder.button
	b:ClearAllPoints()
	b:SetPoint("BOTTOM", frame, "TOP", 0, -((frame.topPadding or 48) - SECTION))
	ns.Button(kit, b, { BUTTON[1], BUTTON[2], BUTTON[3] + TAIL + SEAM, BUTTON[4] }, TEXT)
	b.glyph:SetVertexColor(Shy.Theme.Accent())
	b.tail:SetFrameLevel(b:GetFrameLevel() + 1)
	b.tail.kit = kit
	TailLook(b.tail)
end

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
	desc = "The Esc menu matches your theme, with a button on top that opens setup.",
	group = "window",
	keepsGameArt = true,
	words = "escape main",

	Ready = function() return GameMenuFrame ~= nil end,
	opens = function() return GameMenuFrame end,
	-- Hides ShyCore's button on the menu.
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
		-- Tells Move.lua to use our panel, which is bigger than the menu, for dragging and resizing.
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
