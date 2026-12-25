-- Skins Blizzard's objective tracker: a panel behind it, fonts, colors, quest markers, item buttons, bars.
-- Shy's tracker is in Objectives.lua.
--
-- Blizzard's tracker must stay untainted: its item buttons call the protected UseQuestLogSpecialItem.
--   * Never write on a tracker table. Keep state in local tables, keyed by Blizzard's regions.
--   * Never call its layout functions, Update or MarkDirty. C_QuestLog.SortQuestWatches() makes it lay out again.
--   * Never change OBJECTIVE_TRACKER_COLOR: its layout reads that table.
--   * Hook the sections, not the container: the container calls a saved copy of Update, so a hook misses it.
--
-- Fonts: change the shared ObjectiveTrackerLineFont and ObjectiveTrackerHeaderFont, not single font strings, so
-- the tracker still measures its text right.
--
-- Not skinned: the key on an item button (our fonts lack the range dot), the "find a group" button, and the boxes
-- of scenario and bonus sections.

local ADDON, ns = ...
local T = ns.T
local UI, Skin, B = Shy.UI, Shy.Skin, Shy.Brand
local C, P = Skin.colors, UI.colors
local L = {}
ns.Look = L

local kit = Skin.NewKit()
local ready, on, hooked = false, false, false
local size = 12              -- the text size set in Edit Mode
local modules = {}           -- the tracker's sections
local styles = {}            -- entry of OBJECTIVE_TRACKER_COLOR -> our color
local under                  -- the panel's frame

local CLEAR, WHITE = { 0, 0, 0, 0 }, { 1, 1, 1 }
local GLYPH = Skin.GLYPH
local CHECK = Shy.MEDIA .. "GlyphCheck"
local MARKS = ns.MARK_SHEET
local PLATE = ns.MarkPicture("badge")
local CHECK_ATLAS = "ui-questtracker-tracker-check"

-- From ObjectiveTrackerManager:Init.
local MODULES = {
	"ScenarioObjectiveTracker", "UIWidgetObjectiveTracker", "CampaignQuestObjectiveTracker",
	"QuestObjectiveTracker", "AdventureObjectiveTracker", "AchievementObjectiveTracker",
	"MonthlyActivitiesObjectiveTracker", "InitiativeTasksObjectiveTracker", "ProfessionsRecipeTracker",
	"BonusObjectiveTracker", "WorldQuestObjectiveTracker",
}

local STRIP = UI.HEAD.piece.line - 2                          -- title strip height, inside the panel's edge
local GROUND = { left = 18, top = 5, right = 4, bottom = 8 }  -- how far the panel reaches past the tracker
local WINGS = { GROUND.left, GROUND.top, GROUND.right, GROUND.bottom }
local HEAD_IN = 8                                             -- from the panel's left edge to a header's text
local TOP_LINE, SUB_LINE = 25, 22                             -- from a header's top to its line (title, section)
local TOP_GLYPH = { 2, 2.5, 2, 2.5 }                          -- insets that leave 14 px of the title's 18 x 19 button
local SUB_GLYPH = { 1, 1, 1, 1 }                              -- the same for a section's 16 x 16 button
local GLYPH_SIZE = 11
local MARK = 17                                               -- marker size (Blizzard's is 24)
local LIGHT = 0.3                                             -- strength of the hover light behind a title
local MIN_SIZE, MAX_SIZE = 12, 20                             -- text sizes Edit Mode allows

-- A failed line under the mouse: P.bad, 40% lighter.
local HOT_BAD = { P.bad[1] + (1 - P.bad[1]) * 0.4, P.bad[2] + (1 - P.bad[2]) * 0.4, P.bad[3] + (1 - P.bad[3]) * 0.4 }

-- Fonts

-- NameFont covers every alphabet, which quest text needs.
local function LineFont()
	return UI.NameFont(size - 1)
end

local function HeadFont()
	return UI.TitleFont(size)
end

-- The line font points at "ObjectiveTrackerFont<size>". There is no function that returns the size.
local function ReadSize()
	local font = ObjectiveTrackerLineFont:GetFontObject()
	local name = font and font:GetName()
	local n = name and tonumber(name:match("^ObjectiveTrackerFont(%d+)$"))
	if n and n >= MIN_SIZE and n <= MAX_SIZE then size = n end
end

local function Fonts()
	if on then
		ObjectiveTrackerLineFont:SetFontObject(LineFont())
		ObjectiveTrackerHeaderFont:SetFontObject(HeadFont())
		UI.Follow(ObjectiveTrackerHeaderFont)   -- updates it when the theme's font changes
	else
		-- The same fonts as in ObjectiveTrackerManager:SetTextSize.
		ObjectiveTrackerLineFont:SetFontObject("ObjectiveTrackerFont" .. size)
		ObjectiveTrackerHeaderFont:SetFontObject("ObjectiveTrackerFont" .. (size + 2))
	end
	-- SetFontObject also replaces alignment and shadow. These are Blizzard's, from Blizzard_ObjectiveTrackerFonts.xml.
	ObjectiveTrackerLineFont:SetJustifyH("LEFT")
	ObjectiveTrackerLineFont:SetJustifyV("TOP")
	ObjectiveTrackerLineFont:SetShadowOffset(1, -1)
	ObjectiveTrackerLineFont:SetShadowColor(0, 0, 0, 1)
	ObjectiveTrackerHeaderFont:SetJustifyH("LEFT")
	ObjectiveTrackerHeaderFont:SetJustifyV("TOP")
	ObjectiveTrackerHeaderFont:SetShadowOffset(1, -1)
	ObjectiveTrackerHeaderFont:SetShadowColor(0, 0, 0, 1)
	if not on then ObjectiveTrackerHeaderFont:SetTextColor(NORMAL_FONT_COLOR:GetRGB()) end
end

-- Makes Blizzard lay the tracker out again after a font change. It also sorts the quests by distance, so ns.Refresh
-- puts them back in route order.
local function Relayout()
	C_QuestLog.SortQuestWatches()
	ns.Refresh()
end

-- Text colors

local inked = setmetatable({}, { __mode = "k" })   -- font strings we colored

-- Blizzard only sets a color when a font string's colorStyle changes, so ours is set after every layout and hover.
-- A style that isn't in `styles`, like a title's difficulty color, keeps Blizzard's color.
local function Ink(fontString)
	local color = styles[fontString.colorStyle]
	if not color then return end
	inked[fontString] = true
	fontString:SetTextColor(color[1], color[2], color[3])
end

local function Unink()
	for fontString in pairs(inked) do
		local style = fontString.colorStyle
		if style then fontString:SetTextColor(style.r, style.g, style.b) end
	end
	wipe(inked)
end

-- Blocks

local lights = setmetatable({}, { __mode = "k" })   -- title button -> hover light

-- The game shows the HIGHLIGHT layer only under the mouse.
local function Light(button)
	local light = lights[button]
	if not light then
		light = button:CreateTexture(nil, "HIGHLIGHT")
		light:SetTexture(B.GLOW)
		light:SetBlendMode("ADD")
		light:SetPoint("TOPLEFT", button, "TOPLEFT", -12, 3)
		light:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 12, -4)
		lights[button] = light
	end
	light:SetVertexColor(C.hover[1] * LIGHT, C.hover[2] * LIGHT, C.hover[3] * LIGHT)
	light:Show()
end

-- Replaces Blizzard's check mark. Sections use the same texture for other icons, which are left alone.
local CHECKED = {}   -- reused for every call: the kit doesn't keep it
local function PaintCheck(icon)
	if not icon:IsObjectType("Texture") then return end   -- line.Icon isn't a texture in every section
	local atlas = icon:GetAtlas()
	if not atlas or atlas == "" then return end   -- already ours
	if atlas:lower() ~= CHECK_ATLAS then
		if kit:Has(icon) then kit:Tint(icon, WHITE, true) end
		return
	end
	CHECKED.color = P.good
	kit:Art(icon, CHECK, CHECKED)
end

-- Separate from PaintBlock because hovering only changes the text colors.
local function PaintText(block)
	if block.HeaderText then Ink(block.HeaderText) end
	if not block.usedLines then return end
	local dash = block.isHighlighted and P.text or P.dim
	for _, line in pairs(block.usedLines) do
		if line.Text then Ink(line.Text) end
		if line.Dash then kit:Text(line.Dash, dash) end
	end
end

local PaintMarker, PaintItem, PaintBar
local PaintBlock
local lead                                -- quest ID of the route's next quest (L.SetLead)

local markers = setmetatable({}, { __mode = "k" })   -- markers already hooked

-- Blizzard only makes a marker (block.poiButton) while "Show Quest Objectives" is on in the world map's filter
-- (ObjectiveTrackerManager:CanShowPOIs). Without one, the block gets a marker made here.
local owned = setmetatable({}, { __mode = "k" })     -- block -> our marker
local function OwnMarker(block, wanted)
	local id = wanted and block.poiQuestID
	local mark = owned[block]
	if not id then
		if mark then mark:Hide() end
		return
	end
	if not mark then
		mark = ns.CreateMark(block, MARK)
		mark:SetMouseMotionEnabled(true)
		mark:SetMouseClickEnabled(true)
		mark:SetScript("OnEnter", function(self)
			self:SetHovered(true)
			if T.db.tips == false then return end
			local lines = ns.Tips.Lines()
			ns.Tips.Quest(lines, self.id, true)
			if #lines == 0 then return end
			ns.Tips.Open(self, lines, { side = "LEFT" })
		end)
		mark:SetScript("OnLeave", function(self)
			self:SetHovered(false)
			ns.Tips.Close(self)
		end)
		mark:SetScript("OnMouseUp", function(self, button)
			if button ~= "LeftButton" or not self.id then return end
			Shy.Waypoint.Quest(Shy.Waypoint.QuestID() == self.id and 0 or self.id)
		end)
		owned[block] = mark
	end
	mark.id = id
	mark:ClearAllPoints()
	-- The same place as Blizzard's marker.
	mark:SetPoint("CENTER", block.HeaderText or block, "TOPLEFT", -17, -5)
	mark:Set(block.poiIsComplete and "turnin" or "goal", block.poiIsSuperTracked or id == lead, nil, ns.QuestKind(id))
	mark:Show()
end

local function RepaintQuestMarker(quest)
	local block = quest and QuestObjectiveTracker and QuestObjectiveTracker:GetExistingBlock(quest)
	if type(block) == "table" and block:IsShown() then
		if block.poiButton then PaintMarker(block.poiButton) end
		OwnMarker(block, block.poiButton == nil)
	end
end

function L.SetLead(id)
	if id == lead then return end
	local was = lead
	lead = id
	if not on then return end
	RepaintQuestMarker(was)
	RepaintQuestMarker(id)
end

function PaintBlock(block)
	PaintText(block)
	if block.HeaderButton then Light(block.HeaderButton) end
	if block.HeaderGlow and not kit:Has(block.HeaderGlow) then kit:Tint(block.HeaderGlow, P.hot) end
	if block.usedLines then
		for _, line in pairs(block.usedLines) do
			if line.Icon then PaintCheck(line.Icon) end
			if line.CheckGlow and not kit:Has(line.CheckGlow) then kit:Tint(line.CheckGlow, P.good) end
			if line.Glow and not kit:Has(line.Glow) then kit:Tint(line.Glow, P.hot) end
		end
	end
	local marker = block.poiButton
	if marker then
		if not markers[marker] then
			markers[marker] = true
			-- Blizzard sets the marker's art again when the tracked quest changes.
			hooksecurefunc(marker, "UpdateButtonStyle", function(self)
				if on then PaintMarker(self) end
			end)
			PaintMarker(marker)
		elseif not kit:Has(marker.NormalTexture) then
			PaintMarker(marker)
		end
	end
	OwnMarker(block, marker == nil)
	if block.ItemButton then PaintItem(block.ItemButton) end
	-- Progress and timer bars under a line.
	if block.addedRegions then
		for region in pairs(block.addedRegions) do
			if region.Bar and region.Bar.BorderMid then PaintBar(region) end
		end
	end
end

-- Markers

-- Reused for every marker: the kit doesn't keep them.
local AT, ART = { "CENTER", false, "CENTER", 0, 0 }, {}
local function Art(texture, coords, color, blend, file)
	ART.coords, ART.color, ART.blend = coords, color, blend
	kit:Art(texture, file or MARKS, ART)
end
local function Center(region, on, side)
	AT[2] = on
	side = side or MARK
	kit:Place(region, side, side, AT)
end
-- Texture sizes. A picture has an empty margin, so its texture is larger than MARK. Its glow is larger still.
local PICTURE = MARK / ns.PAINT.fill
local GLOW = PICTURE / ns.PAINT.glowSize

function PaintMarker(button)
	local style = button.style
	local ready = style == POIButtonUtil.Style.QuestComplete
	local M = ns.MARK
	-- The glow is gold when the quest is ready to turn in. A selected or next quest gets the color of its next
	-- objective, or the focus color when it has none. Other quests have no glow.
	local selected = button.selected or (lead ~= nil and button.questID == lead)
	local tone = style == POIButtonUtil.Style.QuestInProgress and (button.questID and ns.QuestKind(button.questID) or "go") or nil
	local worked = tone ~= nil and selected
	local file, glow = ns.EmblemFile(ready and "?" or tone and ns.ToneSign(tone) or nil)
	if file then
		-- The picture goes on the button's icon, and its glow on the three button textures.
		local lit = worked and ns.ToneColor(tone) or selected and M.focus or ready and M.gold or nil
		Art(button.NormalTexture, nil, lit or M.steel, nil, glow)
		kit:Fade(button.NormalTexture, lit and 1 or 0)
		Center(button.NormalTexture, button, GLOW)
		Art(button.PushedTexture, nil, M.hover, nil, glow)
		Center(button.PushedTexture, button, GLOW)
		Art(button.HighlightTexture, nil, M.hover, "BLEND", glow)
		Center(button.HighlightTexture, button, GLOW)
		kit:Hide(button.Glow)
		Art(button.Display.Icon, nil, WHITE, nil, file)
		Center(button.Display.Icon, button.Display, PICTURE)
		return
	end
	-- No picture for this style (a lock, a direction): keep Blizzard's icon, on our plate.
	kit:Fade(button.NormalTexture, 1)
	Art(button.NormalTexture, PLATE, selected and M.focus or M.steel)
	Center(button.NormalTexture, button)
	Art(button.PushedTexture, PLATE, M.hover)
	Center(button.PushedTexture, button)
	Art(button.HighlightTexture, PLATE, M.hover, "BLEND")
	Center(button.HighlightTexture, button)
	kit:Hide(button.Glow)
	local icon = button.Display.Icon
	if kit:Has(icon) then kit:Tint(icon, WHITE, true) end
end

-- Quest item and bars

-- Touch only its regions: this button is protected.
function PaintItem(button)
	local normal = button:GetNormalTexture()
	if kit:Has(normal) then return end
	kit:Hide(normal)
	kit:Hide(button:GetHighlightTexture())
	kit:Lit(button:GetPushedTexture(), button, C.lit)
	-- Blizzard flashes this while the item can be used here.
	kit:Piece(button.Glow, "glow", button, { x = -2, y = -2, color = P.hot, blend = "ADD" })
	kit:Tile(button, { icon = button.icon })
	kit:Swipe(button.Cooldown)
	kit:Font(button.Count, Shy.FONT_ROUNDED, nil, "OUTLINE")
end

local barColors = setmetatable({}, { __mode = "k" })   -- bar -> Blizzard's color

local function HideBarRegions(fill, track, ...)
	for i = 1, select("#", ...) do
		local region = select(i, ...)
		if region ~= fill and region ~= track and region:IsObjectType("Texture") then kit:Hide(region) end
	end
end

-- frame: an ObjectiveTrackerProgressBarTemplate or ObjectiveTrackerTimerBarTemplate.
function PaintBar(frame)
	local bar = frame.Bar
	if kit:Has(bar) then return end
	local track = kit:Bar(bar).track
	local fill = bar:GetStatusBarTexture()
	HideBarRegions(fill, track, bar:GetRegions())
	kit:Plate(bar, { x = -1, y = -1, fill = CLEAR })
	if not barColors[bar] then barColors[bar] = { bar:GetStatusBarColor() } end
	bar:SetStatusBarColor(Shy.Theme.Accent())
	local label = bar.Label or frame.Label
	if label then kit:Font(label, Shy.FONT_ROUNDED, 11, "OUTLINE") end
end

local function ResetBars()
	for bar, color in pairs(barColors) do bar:SetStatusBarColor(color[1], color[2], color[3], color[4]) end
	wipe(barColors)
end

-- Headers

-- Blizzard sets a collapse button's art again on every click, so its art is hidden and a glyph drawn over it.
local function PaintFold(button, folded, inset)
	kit:Hide(button:GetNormalTexture())
	kit:Hide(button:GetPushedTexture())
	kit:Hide(button:GetHighlightTexture())
	kit:Plate(button, { inset = inset, fill = CLEAR, border = CLEAR, hover = true,
		icon = folded and GLYPH.plus or GLYPH.minus, iconSize = GLYPH_SIZE })
end

-- drop: from the header's top to the line. thin: a 1 px line instead of the theme's.
local function HeaderLine(header, drop, thin)
	local line = kit:Line(header, header).line
	line:ClearAllPoints()
	line:SetPoint("TOPLEFT", header, "TOPLEFT", 0, -drop)
	line:SetPoint("TOPRIGHT", header, "TOPRIGHT", 0, -drop)
	if thin then
		UI.LineFit(line, false)
		line:SetHeight(1)
	end
end

local HEAD_AT = { "LEFT", false, "LEFT", HEAD_IN - GROUND.left, 0 }
local function HeadWords(header)
	HEAD_AT[2] = header
	kit:Place(header.Text, nil, nil, HEAD_AT)
end

-- A section header ("Quests").
local function PaintHeader(module)
	local header = module.Header
	-- Blizzard animates this background's alpha, so hiding it with alpha wouldn't last.
	kit:Art(header.Background, CLEAR)
	kit:Text(header.Text, C.text)
	HeadWords(header)
	kit:Tint(header.Glow, P.hot)
	kit:Tint(header.Shine, P.hot)
	PaintFold(header.MinimizeButton, module.isCollapsed, SUB_GLYPH)
	HeaderLine(header, SUB_LINE, true)
end

-- The tracker's title ("All Objectives"). grounded: the panel is drawn, and its title strip already has a line.
local function PaintTitle(grounded)
	local header = ObjectiveTrackerFrame.Header
	kit:Art(header.Background, CLEAR)
	kit:Text(header.Text, C.text)
	HeadWords(header)
	PaintFold(header.MinimizeButton, ObjectiveTrackerFrame.isCollapsed, TOP_GLYPH)
	if not grounded then HeaderLine(header, TOP_LINE) end
end

-- The panel

local function Under()
	if not under then
		under = CreateFrame("Frame", nil, ObjectiveTrackerFrame)
		under:SetFrameStrata("BACKGROUND")   -- behind the whole tracker
	end
	return under
end

-- Fits the panel from the title to the last shown section, or to the title alone when collapsed.
local function Refit()
	if not (on and under) then return end
	local frame = ObjectiveTrackerFrame
	local header = frame.Header
	local last
	if not frame.isCollapsed then
		for _, module in ipairs(frame.modules) do
			if module:IsShown() then last = module end
		end
	end
	under:ClearAllPoints()
	under:SetPoint("TOP", header, "TOP", 0, -GROUND.top)
	under:SetPoint("LEFT", frame, "LEFT", -GROUND.left, 0)
	under:SetPoint("RIGHT", frame, "RIGHT", GROUND.right, 0)
	if last then
		under:SetPoint("BOTTOM", last, "BOTTOM", 0, -GROUND.bottom)
	else
		under:SetPoint("BOTTOM", header, "BOTTOM", 0, 0)
	end
end

-- Waits a frame: the last shown section isn't known until Blizzard has updated them all.
local pending
local function RefitSoon()
	if pending then return end
	pending = true
	C_Timer.After(0, function()
		pending = false
		Refit()
	end)
end

local function PaintGround(strength)
	-- Blizzard's background, set with "Opacity" in Edit Mode.
	kit:HideRegions(ObjectiveTrackerFrame.NineSlice)
	if strength <= 0 then return end
	kit:Plate(Under(), { key = "ground", panel = true, brackets = 10, title = STRIP, hud = true, is = "tracker" })
end

-- Panel opacity from the Background setting, which can't go below Theme.LEAST.
local function Strength()
	return Shy.UI.GroundAlpha()
end

local function Paint()
	local strength = Strength()
	PaintGround(strength)
	PaintTitle(strength > 0)
	for _, module in ipairs(modules) do
		PaintHeader(module)
		for _, blocks in pairs(module.usedBlocks) do
			for _, block in pairs(blocks) do PaintBlock(block) end
		end
	end
	Refit()
end

-- Undoes what was set without the kit.
local function Unset()
	Unink()
	ResetBars()
	for _, light in pairs(lights) do light:Hide() end
	for _, mark in pairs(owned) do mark:Hide() end
end

local function Clear()
	kit:Restore()
	Unset()
end

-- For kit:Repaint, which restores only the regions this doesn't paint.
local function Over()
	Unset()
	Paint()
end

local function Hook()
	if hooked then return end
	hooked = true
	for _, module in ipairs(modules) do
		hooksecurefunc(module, "LayoutBlock", function(_, block)
			if on then PaintBlock(block) end
		end)
		-- Blizzard recolors the block on header enter and leave.
		hooksecurefunc(module, "OnBlockHeaderEnter", function(_, block)
			if on then PaintText(block) end
		end)
		hooksecurefunc(module, "OnBlockHeaderLeave", function(_, block)
			if on then PaintText(block) end
		end)
		hooksecurefunc(module, "SetCollapsed", function(self)
			if on then PaintHeader(self) end
		end)
		hooksecurefunc(module, "Update", function()
			if on then RefitSoon() end
		end)
	end
	hooksecurefunc(ObjectiveTrackerFrame, "SetCollapsed", function()
		if not on then return end
		PaintTitle(Strength() > 0)
		Refit()
	end)
	-- Changing the text size in Edit Mode puts Blizzard's fonts back.
	hooksecurefunc(ObjectiveTrackerManager, "SetTextSize", function(_, textSize)
		if not on or textSize < MIN_SIZE or textSize > MAX_SIZE then return end
		size = textSize
		Fonts()
		kit:Repaint(Over)
		Relayout()
	end)
end

-- Safe in combat: only regions are touched, never a protected frame.
-- atLogin: true skips the relayout and SHY_WINGS, which aren't needed yet at login.
function L.Apply(atLogin)
	if not ready then return end
	local was = on
	-- Off while another quest addon's tracker is used instead (Yield.lua).
	on = T.db.look.on and not (ns.Yield ~= nil and ns.Yield.To("tracker"))
	if on and was then return kit:Repaint(Over) end
	Clear()
	if on ~= was then
		if on then ReadSize() end   -- before Fonts() replaces the font it reads
		Fonts()
		if atLogin ~= true then Relayout() end
	end
	if on then
		Hook()
		Paint()
	end
	-- Tells ShyDock how far the panel reaches past the tracker. It doesn't depend on the Background setting, so
	-- dragging that slider moves nothing.
	local had = Shy.wings.tracker ~= nil
	Shy.wings.tracker = on and WINGS or nil
	if had ~= (on and true or false) and atLogin ~= true then Shy:Fire("SHY_WINGS") end
end
ns.ApplyLook = function() L.Apply() end

Shy:On("SHY_LOGIN", function()
	local O = OBJECTIVE_TRACKER_COLOR
	styles[O.Normal], styles[O.NormalHighlight] = P.dim, P.text
	styles[O.Complete] = P.good
	styles[O.Failed], styles[O.FailedHighlight] = P.bad, HOT_BAD
	styles[O.TimeLeft], styles[O.TimeLeftHighlight] = P.bad, HOT_BAD
	styles[O.Header], styles[O.HeaderHighlight] = P.text, P.hot
	for _, name in ipairs(MODULES) do modules[#modules + 1] = _G[name] end
	ready = true
	L.Apply(true)
end)

-- Shy.WhenSeen returns true if it will call L.Themed when the tracker is next shown, false if it's visible now.
function L.Themed() L.Apply() end
Shy:On("SHY_THEME", function()
	if not (on and ObjectiveTrackerFrame and Shy.WhenSeen(ObjectiveTrackerFrame, "look", L.Themed)) then L.Apply() end
end)
