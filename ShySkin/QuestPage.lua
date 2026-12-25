-- Restyles the window with a single quest (QuestLogPopupDetailFrame). "Open Quest Details" on a tracked quest opens it.
--
-- The quest text (the QuestInfo... font strings) is shared with the quest giver's window, and it's dark, for parchment.
-- We make it light here and put the old colors back when it goes to another window. Blizzard only sets most of those
-- colors when the background changes, so it won't correct them for us.
--
-- Some quests have special paper, like a letter with a seal (SealMaterialBG). Those keep the paper and the dark text.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin
local C = Skin.colors

local KEY = { 0, 5, 0, 5 }        -- inset of our art in the Show Map button
local GAP = { 1, 0, 1, 0 }        -- same for the three buttons at the bottom

-- Lists Blizzard's textures on a frame. Has to run once before we add ours.
local theirs = setmetatable({}, { __mode = "k" })
local FACES = { "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }
local function Art(frame)
	local list = theirs[frame]
	if not list then
		list = {}
		local listed = {}
		local function Add(texture)
			if texture and not listed[texture] then
				listed[texture] = true
				list[#list + 1] = texture
			end
		end
		for _, region in ipairs({ frame:GetRegions() }) do
			if region:IsObjectType("Texture") then Add(region) end
		end
		-- A button's state textures may not be among its regions.
		if frame:IsObjectType("Button") then
			for _, face in ipairs(FACES) do Add(frame[face](frame)) end
		end
		theirs[frame] = list
	end
	return list
end

local function HideArt(kit, list)
	for _, texture in ipairs(list) do kit:Hide(texture) end
end

-- Changes the font but keeps the color, which a font object would change too. kit:Text comes first so the kit saves
-- Blizzard's color.
local function Face(kit, fontString, object)
	if not kit:Has(fontString) then
		local r, g, b = fontString:GetTextColor()
		kit:Text(fontString, { r, g, b })
	end
	local r, g, b = fontString:GetTextColor()
	kit:FontObject(fontString, object)
	fontString:SetTextColor(r, g, b)
end

local function Words(kit, owner, key, object)
	return ns.Own(kit, owner, key, function(o)
		return UI.Words(o, object, nil, { wrap = false })
	end)
end

-- Shows the quest's special paper if it has one, and returns whether it does.
local function Paper(kit, holder)
	local paper = holder.SealMaterialBG
	local atlas = paper:IsShown() and paper:GetAtlas() or nil
	local papered = atlas ~= nil and atlas ~= ""
	kit:Fade(paper, papered and 1 or 0)
	return papered
end

local lit = setmetatable({}, { __mode = "k" })   -- font string -> { was = Blizzard's color, now = ours }

local function Same(r, g, b, c)
	return math.abs(r - c[1]) < 0.01 and math.abs(g - c[2]) < 0.01 and math.abs(b - c[3]) < 0.01
end

local function Lighten(fontString, heading)
	if not fontString then return end
	local r, g, b = fontString:GetTextColor()
	local was = lit[fontString]
	if was and Same(r, g, b, was.now) then return end
	local color
	if Same(r, g, b, { QUEST_OBJECTIVE_COMPLETED_FONT_COLOR:GetRGB() }) then
		color = UI.colors.good
	elseif 0.299 * r + 0.587 * g + 0.114 * b < 0.5 then
		color = heading and UI.colors.head or UI.colors.text
	else
		lit[fontString] = nil   -- already light
		return
	end
	lit[fontString] = { was = { r, g, b }, now = { color[1], color[2], color[3] } }
	fontString:SetTextColor(color[1], color[2], color[3])
end

-- Puts Blizzard's colors back, except on text that got another color since.
local function Darken()
	for fontString, e in pairs(lit) do
		local r, g, b = fontString:GetTextColor()
		if Same(r, g, b, e.now) then fontString:SetTextColor(e.was[1], e.was[2], e.was[3]) end
	end
	wipe(lit)
end

local function LightenPage()
	Lighten(QuestInfoTitleHeader, true)
	Lighten(QuestInfoDescriptionHeader, true)
	Lighten(QuestInfoObjectivesHeader, true)
	Lighten(QuestInfoQuestType)
	Lighten(QuestInfoObjectivesText)
	Lighten(QuestInfoTimerText)
	Lighten(QuestInfoSpellObjectiveLearnLabel)
	Lighten(QuestInfoRequiredMoneyText)
	Lighten(QuestInfoGroupSize)
	Lighten(QuestInfoDescriptionText)
	Lighten(QuestInfoRewardText)
	Lighten(QuestInfoSealFrame.Text)
	for _, objective in ipairs(QuestInfoObjectivesFrame.Objectives) do Lighten(objective) end
	local rewards = QuestInfoRewardsFrame
	Lighten(rewards.Header, true)
	Lighten(rewards.ItemChooseText)
	Lighten(rewards.ItemReceiveText)
	Lighten(rewards.PlayerTitleText)
	Lighten(rewards.QuestSessionBonusReward)
	Lighten(rewards.XPFrame.ReceiveText)
end

-- The parent of the quest text while it's in this window.
local function PageWords()
	return QuestLogPopupDetailFrame.ScrollFrame.ScrollChild
end

local function InPage()
	return QuestInfoTitleHeader:GetParent() == PageWords()
end

-- Sets the text colors for the window that the quest text is in now.
local function InkQuest(m, parent)
	if m.on and not m.native and parent == PageWords() then
		if Paper(m.kit, QuestLogPopupDetailFrame) then Darken() else LightenPage() end
	else
		Darken()
	end
end

local function PaintPage(m, kit)
	local page = QuestLogPopupDetailFrame
	local art = Art(page)
	local set = ns.Window(kit, page, { portrait = false, game = true })
	-- `native`: the look keeps the game's window, so its parchment and text colors stay too.
	m.native = set.native == true
	if m.native then return end
	HideArt(kit, art)
	Paper(kit, page)     -- HideArt hid it too
	kit:Hide(page.Inset.NineSlice)
	kit:Hide(page.Inset.Bg)
	ns.ScrollBar(kit, page.ScrollFrame.ScrollBar)

	-- The game gives this window no title.
	local title = Words(kit, page.TitleContainer, "title", UI.TitleFont(UI.HEAD.window.text))
	title:ClearAllPoints()
	title:SetPoint("LEFT", set.titleText, "LEFT", 0, 0)
	title:SetText(QUEST_LOG)
	title:SetTextColor(UI.TitleInk(C.text))
	if set.look then UI.LookTitle(set.look, title) end

	-- The game has a picture of a map here, with text beside it.
	local show = page.ShowMapButton
	kit:Hide(show.Texture)
	kit:Hide(show.Highlight)
	kit:Key(show, { inset = KEY })
	Face(kit, show.Text, UI.TextFont(UI.TYPE.body))
	kit:Text(show.Text, C.text)
	kit:Place(show.Text, nil, nil, { "CENTER", show, "CENTER", 0, 0 })

	ns.Button(kit, page.AbandonButton, GAP)
	ns.Button(kit, page.ShareButton, GAP)
	ns.Button(kit, page.TrackButton, GAP)
end

ns.Module({
	id = "questpage",
	title = "Quest pages",
	desc = "A quest's page opened from the tracker matches your theme, with light text.",
	group = "window",
	words = "quest log details",

	Ready = function()
		return QuestLogPopupDetailFrame ~= nil and ns.Window ~= nil
	end,
	opens = function() return QuestLogPopupDetailFrame end,

	Hook = function(m)
		hooksecurefunc("QuestInfo_Display", function(_, parent) InkQuest(m, parent) end)
	end,

	-- The kit doesn't track these colors.
	Clear = function()
		Darken()
	end,

	Paint = function(m, kit)
		PaintPage(m, kit)
		if InPage() then InkQuest(m, QuestInfoTitleHeader:GetParent()) end
	end,
})
