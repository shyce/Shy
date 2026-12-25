-- The social window, SocialUIFrame: friends, recent allies, quick join, requests, raid, and its side windows.
-- The bars, lists and buttons are also moved, to fit our frame. What the lists hold isn't touched.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin
local C = Skin.colors

local WASH = { hover = 0.14, picked = 0.22 }
local TAB_ICON = {
	Friends = "Interface\\Icons\\Achievement_GuildPerk_EverybodysFriend",
	RecentAllies = "Interface\\Icons\\Achievement_Reputation_01",
	QuickJoin = "Interface\\Icons\\INV_Misc_GroupNeedMore",
	FriendRequests = "Interface\\Icons\\INV_Letter_15",
	RecruitAFriend = "Interface\\Icons\\INV_Misc_GroupLooking",
	RaidList = "Interface\\Icons\\Ability_Warrior_BattleShout",
}
local hookedBoxes = setmetatable({}, { __mode = "k" })
local hookedViews = setmetatable({}, { __mode = "k" })
local hookedTabs = setmetatable({}, { __mode = "k" })
local hookedStatus = setmetatable({}, { __mode = "k" })
local hookedCards = setmetatable({}, { __mode = "k" })
local hookedRaid = setmetatable({}, { __mode = "k" })
local hookedTag = setmetatable({}, { __mode = "k" })

local function Part(owner, key)
	local part = owner and owner[key]
	if type(part) == "table" then return part end
end

local function Wash(color, alpha) return { color[1], color[2], color[3], alpha } end

-- Sets the font and color. Setting a font object also sets its color, so the color is set again after. The first
-- time is so the kit saves the game's. Without `color` the text keeps the one it has.
local function Words(kit, text, font, color)
	if not text then return end
	color = color or { text:GetTextColor() }
	kit:Text(text, color)
	kit:FontObject(text, font)
	kit:Text(text, color)
end

local function Line(kit, row)
	local rule = ns.Hairline(kit, row, "rule", "BACKGROUND")
	rule:ClearAllPoints()
	rule:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 0)
	rule:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 0)
end

local function TabIconFor(tab)
	local data = tab and tab.tabData
	if not (data and data.tabType and SocialUITabType) then return end
	for key, val in pairs(SocialUITabType) do
		if val == data.tabType then return TAB_ICON[key] end
	end
end

local function ApplyTabIcon(kit, tab)
	local icon = TabIconFor(tab)
	if icon and tab.Icon then kit:Art(tab.Icon, icon, { coords = UI.ICON_TRIM }) end
	local count = Part(tab, "Count")
	if count then
		kit:Place(count, nil, nil, { "BOTTOMRIGHT", tab, "BOTTOMRIGHT", -3, 3 })
		kit:Justify(count, "RIGHT")
	end
end

-- Puts the online dot beside the name and centers the text. Cards with a character name have a line more.
local function CompactCard(kit, row)
	local pres = Part(row, "PresenceHolder")
	local holder = Part(row, "TextHolder")
	if not (pres and holder) then return end
	local nameRow = Part(row, "Name")
	local hasChar = nameRow and nameRow.IsShown and nameRow:IsShown()
	local topPad = hasChar and -7 or -14
	kit:Place(pres, 12, 12, { "TOPLEFT", row, "TOPLEFT", 8, topPad - 2 })
	local raf = Part(row, "RAFSummonButton")
	local gameIcon = Part(row, "GameIconHolder")
	local rightTo = (raf and raf.IsShown and raf:IsShown() and raf)
		or (gameIcon and gameIcon.IsShown and gameIcon:IsShown() and gameIcon)
		or Part(row, "PartyButton")
	kit:Place(holder, nil, nil,
		{ "TOPLEFT", row, "TOPLEFT", 25, topPad },
		rightTo and { "RIGHT", rightTo, "LEFT", -6, 0 } or { "RIGHT", row, "RIGHT", -8, 0 },
		{ "BOTTOM", row, "BOTTOM", 0, 4 })
end

-- A card's invite or summon button. `point` is the game's anchor for it: kit:Place needs one.
local function DressActionSquare(kit, btn, point)
	if not btn then return end
	kit:Place(btn, 28, 28, point)
	ns.Button(kit, btn)
	kit:Place(Part(btn, "ActionIcon"), 16, 16, { "CENTER", btn, "CENTER", 0, 0 })
end

-- The game draws the decline button as a red X, so ours needs a glyph.
local function DressDecline(kit, btn)
	if not btn then return end
	kit:Hide(btn:GetNormalTexture())
	kit:Hide(btn:GetHighlightTexture())
	kit:Key(btn, { icon = UI.CLOSE_GLYPH, iconSize = UI.HEAD.window.glyph, own = true })
end

local function DressRow(m, kit, row)
	local collapse = Part(row, "CollapseButton")
	if collapse then
		if row.GetNormalTexture then kit:Hide(row:GetNormalTexture()) end
		if row.GetHighlightTexture then kit:Hide(row:GetHighlightTexture()) end
		if Part(row, "ButtonText") then kit:Text(row.ButtonText, UI.colors.head) end
		kit:Button(collapse, C.glyph, C.lit, C.hover)
		Line(kit, row)
		return
	end
	local bg = Part(row, "Background") or Part(row, "ResultBG")
	local light = Part(row, "Highlight") or (row.GetHighlightTexture and row:GetHighlightTexture())
	if not (bg or light or Part(row, "Text")) then return end   -- an empty spacer row
	if bg then kit:Hide(bg) end
	local sel = Part(row, "Selected") or Part(row, "SelectedTexture")
	if sel then
		local r, g, b = Shy.Theme.Accent()
		kit:Art(sel, { r, g, b, WASH.picked }, { blend = "BLEND" })
	end
	if light then kit:Art(light, Wash(C.hover, WASH.hover), { blend = "BLEND" }) end
	Line(kit, row)
	if Part(row, "AcceptButton") then ns.Button(kit, row.AcceptButton) end
	DressDecline(kit, Part(row, "DeclineButton"))
	local party = Part(row, "PartyButton")
	DressActionSquare(kit, party, { "RIGHT", row, "RIGHT", -4, 0 })
	if party then DressActionSquare(kit, Part(row, "RAFSummonButton"), { "RIGHT", party, "LEFT", 0, 0 }) end
	if Part(row, "PresenceHolder") and Part(row, "TextHolder") then
		CompactCard(kit, row)
		if not hookedCards[row] and row.LayoutScaledContent then
			hookedCards[row] = true
			hooksecurefunc(row, "LayoutScaledContent", function(self)
				if m.on and not m.native then CompactCard(m.kit, self) end
			end)
		end
	end
end

local function DressBox(m, kit, box)
	if not box then return end
	if not hookedBoxes[box] then
		hookedBoxes[box] = true
		box:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, function(_, row)
			if m.on and not m.native then DressRow(m, m.kit, row) end
		end, m)
	end
	if box.HasView and box:HasView() and box.ForEachFrame then
		box:ForEachFrame(function(row) DressRow(m, kit, row) end)
	end
end

-- A dark plate behind a list. `rightPad` leaves room for the scroll bar.
local function DressWell(kit, owner, box, rightPad)
	if not (owner and box) then return end
	local well = ns.Own(kit, owner, "listWell", function(o)
		local f = CreateFrame("Frame", nil, o)
		f:SetFrameLevel(math.max(1, o:GetFrameLevel()))
		return f
	end)
	well:ClearAllPoints()
	well:SetPoint("TOPLEFT", box, "TOPLEFT", -2, 2)
	well:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", rightPad or 16, -2)
	kit:Plate(well, { fill = UI.colors.bg })
	return well
end

-- Lays out a list's page. The game can hide the filter bar or the button, and the list then fills the space.
local function LayContactsView(kit, view)
	local bar = Part(view, "FilterBar")
	if bar then
		kit:Place(bar, nil, 28, { "TOPLEFT", view, "TOPLEFT", 0, 0 }, { "TOPRIGHT", view, "TOPRIGHT", 0, 0 })
		local drop = Part(bar, "SearchFilterDropdown")
		if drop then
			kit:Place(drop, 88, 22, { "RIGHT", bar, "RIGHT", -10, 0 })
			local text = Part(drop, "Text")
			if text then
				kit:Place(text, nil, nil, { "LEFT", drop, "LEFT", 9, 0 }, { "RIGHT", drop, "RIGHT", -18, 0 })
				kit:Justify(text, "LEFT")
			end
		end
		kit:Place(Part(bar, "SearchBar"), nil, 22, { "LEFT", bar, "LEFT", 10, 0 },
			drop and { "RIGHT", drop, "LEFT", -8, 0 } or { "RIGHT", bar, "RIGHT", -10, 0 })
	end
	local act = Part(view, "ActionButton")
	kit:Place(act, nil, 24, { "BOTTOM", view, "BOTTOM", 0, 8 })
	local box = Part(view, "ScrollBox")
	if box then
		kit:Place(box, nil, nil,
			bar and bar:IsShown() and { "TOPLEFT", bar, "BOTTOMLEFT", 10, -4 } or { "TOPLEFT", view, "TOPLEFT", 10, -6 },
			act and act:IsShown() and { "BOTTOM", act, "TOP", 0, 8 } or { "BOTTOM", view, "BOTTOM", 0, 10 },
			{ "RIGHT", view, "RIGHT", -24, 0 })
		kit:Place(Part(view, "ScrollBar"), nil, nil, { "TOPLEFT", box, "TOPRIGHT", 4, -4 },
			{ "BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 4 })
	end
end

local function DressContactsView(m, kit, view)
	if not view then return end
	kit:Hide(Part(view, "TopDivider"))
	kit:Hide(Part(view, "BottomDivider"))
	local bar = Part(view, "FilterBar")
	if bar then
		-- Keep the game's filter menu. One of ours would taint C_BattleNet.SearchFriends, which is restricted.
		local drop = Part(bar, "SearchFilterDropdown")
		if drop then ns.Dropdown(kit, drop, { inset = { 0, 0, 0, 0 } }) end
		local search = Part(bar, "SearchBar")
		if search then
			kit:Hide(Part(search, "Background"))
			ns.SearchBox(kit, search, { 0, 0 })
		end
	end
	LayContactsView(kit, view)
	local box = Part(view, "ScrollBox")
	if box then DressWell(kit, view, box, 16) end
	if not hookedViews[view] and view.HookScript then
		hookedViews[view] = true
		view:HookScript("OnShow", function()
			if m.on and not m.native then LayContactsView(m.kit, view) end
		end)
	end
	if Part(view, "ActionButton") then ns.Button(kit, view.ActionButton, nil, nil, true) end
	if Part(view, "ScrollBar") then ns.ScrollBar(kit, view.ScrollBar) end
	DressBox(m, kit, box)
end

local function DressRaidRoster(kit, view)
	if view.groupPool and view.groupPool.EnumerateActive then
		for group in view.groupPool:EnumerateActive() do
			if group.GetRegions then
				for _, region in ipairs({ group:GetRegions() }) do
					if region.IsObjectType and region:IsObjectType("Texture") and not Skin.IsOwn(region) then
						kit:Hide(region)
					end
				end
			end
			kit:Plate(group, { fill = UI.colors.bg })
			Words(kit, Part(group, "GroupNumberText"), UI.TitleFont(UI.TYPE.label), UI.colors.head)
		end
	end
	for _, p in ipairs(view.players or {}) do
		kit:Hide(Part(p, "Background"))
		local drag = Part(p, "DragBackground")
		if drag then
			local r, g, b = Shy.Theme.Accent()
			kit:Art(drag, { r, g, b, WASH.picked }, { blend = "BLEND" })
		end
		local hot = ns.Own(kit, p, "hot", function(o)
			local t = o:CreateTexture(nil, "HIGHLIGHT")
			t:SetAllPoints(o)
			return t
		end)
		hot:SetColorTexture(C.hover[1], C.hover[2], C.hover[3], WASH.hover)
		Line(kit, p)
		-- These keep the game's class color, or gray and red for offline and dead.
		Words(kit, Part(p, "CharacterName"), UI.NameFont(UI.TYPE.note))
		Words(kit, Part(p, "CharacterLevel"), UI.TextFont(UI.TYPE.small))
		Words(kit, Part(p, "CharacterClass"), UI.TextFont(UI.TYPE.small))
	end
end

local function DressRaidView(m, kit, view)
	if not view then return end
	local infoBtn = Part(view, "RaidInfoButton")
	if infoBtn then
		kit:Place(infoBtn, 88, 22, { "TOPRIGHT", view, "TOPRIGHT", -10, -3 })
		ns.Button(kit, infoBtn)
	end

	local assist = Part(view, "AllAssistCheckButton")
	if assist then
		kit:Place(assist, 20, 20, { "TOPLEFT", view, "TOPLEFT", 10, -4 })   -- before ns.Check, which reads the size
		ns.Check(kit, assist)
		Words(kit, Part(assist, "AllText"), UI.TextFont(UI.TYPE.note), UI.colors.text)
	end

	for i, key in ipairs({ "TankFrame", "HealerFrame", "DamagerFrame" }) do
		local role = Part(view, key)
		if role then
			kit:Place(role, 42, 22, { "TOP", view, "TOP", (i - 2) * 46 - 10, -3 })
			local count = Part(role, "Count")
			if count then
				Words(kit, count, UI.TextFont(UI.TYPE.label), UI.colors.head)
				kit:Place(Part(role, "Icon"), 16, 16, { "LEFT", count, "RIGHT", 4, 0 })
			end
		end
	end

	local convert = Part(view, "ConvertToRaidButton")
	if convert then
		kit:Place(convert, 160, 24, { "BOTTOM", view, "BOTTOM", 0, 8 })
		ns.Button(kit, convert, nil, nil, true)
	end

	-- It holds secure unit buttons, so the kit leaves it where it is in combat.
	kit:Place(Part(view, "GroupsFrame"), nil, nil, { "TOPLEFT", view, "TOPLEFT", 6, -30 },
		{ "BOTTOMRIGHT", view, "BOTTOMRIGHT", -6, 8 })

	local desc = Part(view, "RaidDescription")
	local well = ns.Own(kit, view, "emptyWell", function(o)
		local f = CreateFrame("Frame", nil, o)
		f:SetFrameLevel(math.max(1, o:GetFrameLevel()))
		return f
	end)
	well:ClearAllPoints()
	well:SetPoint("TOPLEFT", view, "TOPLEFT", 8, -32)
	well:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -8, 40)
	kit:Plate(well, { fill = UI.colors.bg })
	local function SyncEmptyWell()
		local noRaid = not desc or not desc.IsShown or desc:IsShown()
		well:SetShown(m.on and not m.native and noRaid)
	end
	if desc then
		kit:Place(desc, nil, nil, { "TOPLEFT", well, "TOPLEFT", 16, -16 }, { "TOPRIGHT", well, "TOPRIGHT", -16, -16 },
			{ "BOTTOM", well, "BOTTOM", 0, 16 })
		Words(kit, desc, UI.TextFont(UI.TYPE.body), UI.colors.dim)
		if desc.SetSpacing then desc:SetSpacing(4) end
	end
	SyncEmptyWell()
	DressRaidRoster(kit, view)

	if not hookedRaid[view] then
		hookedRaid[view] = true
		if view.UpdateContents then
			hooksecurefunc(view, "UpdateContents", function(self)
				if m.on and not m.native then
					SyncEmptyWell()
					DressRaidRoster(m.kit, self)
				end
			end)
		end
		if view.HookScript then
			view:HookScript("OnShow", function(self)
				if m.on and not m.native then
					SyncEmptyWell()
					DressRaidRoster(m.kit, self)
				end
			end)
		end
	end
end

local function DressSideWindows(m, kit, frame)
	local notice = Part(frame, "BattleNetUnavailableNoticeFrame")
	if notice and Part(notice, "Border") then ns.Dialog(kit, notice) end

	local broadcast = Part(frame, "BattleNetBroadcastFrame")
	if broadcast then
		if Part(broadcast, "Border") then ns.Dialog(kit, broadcast) end
		if Part(broadcast, "EditBox") then ns.Input(kit, broadcast.EditBox) end
		if Part(broadcast, "UpdateButton") then ns.Button(kit, broadcast.UpdateButton, nil, nil, true) end
		if Part(broadcast, "CancelButton") then ns.Button(kit, broadcast.CancelButton) end
	end

	local ignore = Part(frame, "IgnoreListFrame")
	if ignore then
		if Part(ignore, "Border") then
			ns.Dialog(kit, ignore)
		else
			ns.Window(kit, ignore, { portrait = false, game = true })
			ns.Inset(kit, Part(ignore, "Inset"))
		end
		if Part(ignore, "BlockButton") then ns.Button(kit, ignore.BlockButton, nil, nil, true) end
		if Part(ignore, "UnblockButton") then ns.Button(kit, ignore.UnblockButton) end
		if Part(ignore, "ScrollBar") then ns.ScrollBar(kit, ignore.ScrollBar) end
		local box = Part(ignore, "ScrollBox")
		if box then DressWell(kit, ignore, box, 16) end
		DressBox(m, kit, box)
	end

	local raidInfo = Part(frame, "RaidInfoFrame")
	if raidInfo then
		if Part(raidInfo, "Border") then
			ns.Dialog(kit, raidInfo)
		else
			ns.Window(kit, raidInfo, { portrait = false, game = true })
		end
		for _, key in ipairs({ "TopInset", "BottomInset", "TopInsetEdge", "BottomInsetEdge" }) do
			kit:Hide(Part(raidInfo, key))
		end
		if Part(raidInfo, "ScrollBar") then ns.ScrollBar(kit, raidInfo.ScrollBar) end
		local ext = Part(raidInfo, "ExtendButton")
		if ext then
			kit:Place(ext, 160, 24, { "BOTTOM", raidInfo, "BOTTOM", 0, 10 })
			ns.Button(kit, ext)
		end
		local box = Part(raidInfo, "ScrollBox")
		if box then DressWell(kit, raidInfo, box, 16) end
		DressBox(m, kit, box)
	end
end

-- Moves the column of tabs. The game anchors each tab under the one before, so only the first needs it.
-- Not done through the kit: tabs are pooled, and the first one can be another frame next time.
local TABS_TOP, GAME_TABS_TOP = -32, -122
local moved   -- the tab we moved
local function LayTabs(frame, first, top)
	first:ClearAllPoints()
	first:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, top)
	moved = first
end
local function TabsBack(frame)
	if moved and moved:IsShown() then LayTabs(frame, moved, GAME_TABS_TOP) end
	moved = nil
end

local function DressTabs(m, kit, frame)
	if not frame.EnumerateTabs then return end
	local tabs, orderOf = {}, {}
	for tab in frame:EnumerateTabs() do
		tabs[#tabs + 1] = tab
		orderOf[tab] = (tab.tabData and tab.tabData.tabOrder) or (100 + #tabs)
		if not hookedTabs[tab] then
			hookedTabs[tab] = true
			hooksecurefunc(tab, "SetChecked", function(self)
				if m.on and not m.native then ApplyTabIcon(m.kit, self) end
			end)
		end
	end
	table.sort(tabs, function(a, b) return orderOf[a] < orderOf[b] end)
	if #tabs > 0 then
		LayTabs(frame, tabs[1], TABS_TOP)
		ns.SideTabs(kit, frame, tabs)
		for _, tab in ipairs(tabs) do ApplyTabIcon(kit, tab) end
	end
end

local function LayStatus(kit, status)
	kit:Place(status, 44, 24, { "LEFT", status:GetParent(), "LEFT", 4, 0 })
	local text = Part(status, "Text")
	if text then
		kit:Place(text, nil, 24, { "LEFT", status, "LEFT", 5, 0 }, { "RIGHT", status, "RIGHT", -15, 0 })
		kit:Justify(text, "CENTER")
	end
end

local function SyncBattleTagWords(words)
	if not words then return end
	if BNConnected and not BNConnected() then
		words:SetText(rawget(_G, "SOCIAL_UI_BATTLE_NET_UNAVAILABLE_NOTICE") or "")
		UI.Ink(words, UI.colors.text)
		return
	end
	local raw = BNet_GetBattleTagSelf and BNet_GetBattleTagSelf() or ""
	if type(raw) ~= "string" or issecretvalue(raw) or raw == "" then
		words:SetText("")
		return
	end
	local prefix, suffix = raw:match("^(.-)(#%d+)$")
	UI.Ink(words, UI.colors.head)
	if prefix and suffix then
		words:SetText(prefix .. " |cffb6cee8" .. suffix .. "|r")
	else
		words:SetText(raw)
	end
end

local function DressBattleTag(m, kit, tag)
	local well = ns.Own(kit, tag, "tagWell", function(o)
		local f = CreateFrame("Frame", nil, o)
		f:SetFrameLevel(math.max(1, o:GetFrameLevel()))
		return f
	end)
	well:ClearAllPoints()
	well:SetPoint("TOPLEFT", tag, "LEFT", 0, 12)
	well:SetPoint("BOTTOMRIGHT", tag, "RIGHT", 0, -12)
	kit:Plate(well, { fill = UI.colors.bg })

	local display = Part(tag, "DisplayText")
	if display then
		kit:Hide(display)
		local words = ns.Own(kit, tag, "tagWords", function(o)
			return UI.Words(o, UI.NameFont(UI.TYPE.label), UI.colors.head, { wrap = false })
		end)
		words:ClearAllPoints()
		words:SetPoint("CENTER", display, "CENTER", 0, 0)
		SyncBattleTagWords(words)
		if not hookedTag[tag] and tag.ShowBestDisplayTextAndButton then
			hookedTag[tag] = true
			hooksecurefunc(tag, "ShowBestDisplayTextAndButton", function()
				if m.on and not m.native then SyncBattleTagWords(words) end
			end)
		end
	end

	local copy = Part(tag, "CopyBattleTagToClipboardButton")
	if copy and Part(copy, "Icon") then
		kit:Tint(copy.Icon, UI.colors.text, true)
	end
end

local function Paint(m, kit)
	local frame = SocialUIFrame
	local win = ns.Window(kit, frame, { portrait = false, game = true })
	m.native = win.native == true
	if m.native then return TabsBack(frame) end

	kit:Hide(Part(frame, "TopFade"))
	kit:Hide(Part(frame, "BottomFade"))

	local bar = Part(frame, "BattleNetBar")
	if bar then
		kit:Hide(Part(bar, "Background"))
		kit:Place(bar, nil, 30, { "TOPLEFT", frame, "TOPLEFT", 6, -29 }, { "TOPRIGHT", frame, "TOPRIGHT", -6, -29 })
		local cc = Part(bar, "ControlsContainer")
		if cc then
			kit:Place(cc, nil, nil, { "TOPLEFT", bar, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0 })
			kit:Hide(Part(cc, "BattleNetBackground"))
			local status = Part(cc, "OnlineStatusDropdown")
			if status then
				ns.Dropdown(kit, status, { inset = { 0, 0, 0, 0 } })
				LayStatus(kit, status)
				if not hookedStatus[status] and status.HookScript then
					hookedStatus[status] = true
					status:HookScript("OnShow", function(self)
						if m.on and not m.native then LayStatus(m.kit, self) end
					end)
				end
			end
			local menu = Part(cc, "BattleNetMenuButton")
			if menu then
				kit:Place(menu, 22, 22, { "RIGHT", cc, "RIGHT", -4, 0 })
				ns.Button(kit, menu)
				local icon = Part(menu, "Icon")
				if icon then
					kit:Place(icon, 13, 13, { "CENTER", menu, "CENTER", 0, 0 })
					kit:Tint(icon, C.glyph)
				end
			end
			local tag = Part(cc, "PersonalBattleTagDisplay")
			if tag and status and menu then
				kit:Place(tag, nil, nil, { "LEFT", status, "RIGHT", 6, 0 }, { "RIGHT", menu, "LEFT", -6, 0 })
				DressBattleTag(m, kit, tag)
			end
		end
	end

	for _, key in ipairs({ "FriendsList", "RecentAlliesList", "QuickJoinFrame", "FriendRequestsList", "RecruitAFriendFrame", "RaidFrame" }) do
		if bar then
			kit:Place(Part(frame, key), nil, nil, { "TOPLEFT", bar, "BOTTOMLEFT", -6, 0 },
				{ "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2 })
		end
	end

	for _, key in ipairs({ "FriendsList", "RecentAlliesList", "QuickJoinFrame", "FriendRequestsList" }) do
		DressContactsView(m, kit, Part(frame, key))
	end
	DressRaidView(m, kit, Part(frame, "RaidFrame"))
	DressSideWindows(m, kit, frame)
	DressTabs(m, kit, frame)
end

ns.Module({
	id = "social",
	title = "Social",
	desc = "The social window matches your theme, with its friends, allies, requests and raid lists.",
	group = "window",
	words = "friends ignore raid who allies recent quick join requests",
	Ready = function() return SocialUIFrame ~= nil end,
	opens = function() return SocialUIFrame end,
	Hook = function(m)
		local frame = SocialUIFrame
		if frame.RefreshTabs then
			hooksecurefunc(frame, "RefreshTabs", function()
				if m.on and not m.native then DressTabs(m, m.kit, frame) end
			end)
		end
		if frame.CreateContentFramesForSupportedTabs then
			hooksecurefunc(frame, "CreateContentFramesForSupportedTabs", function()
				if m.on then m:Refresh() end
			end)
		end
	end,
	Paint = Paint,
	Clear = function(m)
		if not m.on then TabsBack(SocialUIFrame) end
	end,
})
