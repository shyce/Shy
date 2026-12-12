-- The social window ("O"): SocialUIFrame and its panels, lists, side tabs and dialogs in your theme. What the
-- game shows, where it lays it and all Battle.net / Recent Allies data stay the game's own.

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

local function ApplyTabIcon(tab)
	local icon = TabIconFor(tab)
	if icon and tab.Icon then tab.Icon:SetTexture(icon) end
	local count = Part(tab, "Count")
	if count then
		count:ClearAllPoints()
		count:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -3, 3)
		count:SetJustifyH("RIGHT")
	end
end

-- Pulls the presence dot inline beside the name instead of leaving it floating on a blank top row, and centers
-- the text block vertically inside the card.
local function CompactCard(row)
	local pres = Part(row, "PresenceHolder")
	local holder = Part(row, "TextHolder")
	if not (pres and holder) then return end
	local nameRow = Part(row, "Name")
	local hasChar = nameRow and nameRow.IsShown and nameRow:IsShown()
	local topPad = hasChar and -7 or -14
	pres:SetSize(12, 12)
	pres:ClearAllPoints()
	pres:SetPoint("TOPLEFT", row, "TOPLEFT", 8, topPad - 2)
	local raf = Part(row, "RAFSummonButton")
	local gameIcon = Part(row, "GameIconHolder")
	local rightTo = (raf and raf.IsShown and raf:IsShown() and raf)
		or (gameIcon and gameIcon.IsShown and gameIcon:IsShown() and gameIcon)
		or Part(row, "PartyButton")
	holder:ClearAllPoints()
	holder:SetPoint("TOPLEFT", row, "TOPLEFT", 25, topPad)
	if rightTo then
		holder:SetPoint("RIGHT", rightTo, "LEFT", -6, 0)
	else
		holder:SetPoint("RIGHT", row, "RIGHT", -8, 0)
	end
	holder:SetPoint("BOTTOM", row, "BOTTOM", 0, 4)
end

local function DressActionSquare(kit, btn)
	if not btn then return end
	btn:SetSize(28, 28)
	ns.Button(kit, btn)
	local icon = Part(btn, "ActionIcon")
	if icon then
		icon:ClearAllPoints()
		icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
		icon:SetSize(16, 16)
	end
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
	if bg then kit:Hide(bg) end
	local sel = Part(row, "Selected") or Part(row, "SelectedTexture")
	if sel then
		local r, g, b = Shy.Theme.Accent()
		kit:Art(sel, { r, g, b, WASH.picked }, { blend = "BLEND" })
	end
	local light = Part(row, "Highlight") or (row.GetHighlightTexture and row:GetHighlightTexture())
	if light then kit:Art(light, Wash(C.hover, WASH.hover), { blend = "BLEND" }) end
	Line(kit, row)
	for _, key in ipairs({ "AcceptButton", "DeclineButton" }) do
		local b = Part(row, key)
		if b then ns.Button(kit, b) end
	end
	DressActionSquare(kit, Part(row, "PartyButton"))
	DressActionSquare(kit, Part(row, "RAFSummonButton"))
	if Part(row, "PresenceHolder") and Part(row, "TextHolder") then
		CompactCard(row)
		if not hookedCards[row] and row.LayoutScaledContent then
			hookedCards[row] = true
			hooksecurefunc(row, "LayoutScaledContent", function(self)
				if m.on and not m.native then CompactCard(self) end
			end)
		end
	end
end

local function DressBox(m, kit, box)
	if not box then return end
	if not hookedBoxes[box] then
		hookedBoxes[box] = true
		if type(box.Update) == "function" then
			hooksecurefunc(box, "Update", function(self)
				if m.on and not m.native and self.ForEachFrame then
					self:ForEachFrame(function(row) DressRow(m, m.kit, row) end)
				end
			end)
		elseif box.RegisterCallback and ScrollBoxListMixin and ScrollBoxListMixin.Event then
			box:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, function(_, row)
				if m.on and not m.native then DressRow(m, m.kit, row) end
			end, m)
		end
	end
	if box.HasView and box:HasView() and box.ForEachFrame then
		box:ForEachFrame(function(row) DressRow(m, kit, row) end)
	end
end

-- Sunken dark well framing a scroll list, as MacroFrame and LFG use.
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

local function LayFilterBar(bar)
	bar:SetHeight(28)
	local drop = Part(bar, "SearchFilterDropdown")
	if drop then
		drop:SetSize(88, 22)
		drop:ClearAllPoints()
		drop:SetPoint("RIGHT", bar, "RIGHT", -10, 0)
		local text = Part(drop, "Text")
		if text then
			text:ClearAllPoints()
			text:SetPoint("LEFT", drop, "LEFT", 9, 0)
			text:SetPoint("RIGHT", drop, "RIGHT", -18, 0)
			if text.SetJustifyH then text:SetJustifyH("LEFT") end
			if text.SetJustifyV then text:SetJustifyV("MIDDLE") end
		end
	end
	local search = Part(bar, "SearchBar")
	if search then
		search:SetHeight(22)
		search:ClearAllPoints()
		search:SetPoint("LEFT", bar, "LEFT", 10, 0)
		if drop then
			search:SetPoint("RIGHT", drop, "LEFT", -8, 0)
		else
			search:SetPoint("RIGHT", bar, "RIGHT", -10, 0)
		end
	end
end

local function LayContactsList(view)
	local bar = Part(view, "FilterBar")
	local box = Part(view, "ScrollBox")
	local sb = Part(view, "ScrollBar")
	local act = Part(view, "ActionButton")
	if act then
		act:SetHeight(24)
		act:ClearAllPoints()
		act:SetPoint("BOTTOM", view, "BOTTOM", 0, 8)
	end
	if box then
		box:ClearAllPoints()
		if bar and (not bar.IsShown or bar:IsShown()) then
			box:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 10, -4)
		else
			box:SetPoint("TOPLEFT", view, "TOPLEFT", 10, -6)
		end
		if act and (not act.IsShown or act:IsShown()) then
			box:SetPoint("BOTTOM", act, "TOP", 0, 8)
		else
			box:SetPoint("BOTTOM", view, "BOTTOM", 0, 10)
		end
		box:SetPoint("RIGHT", view, "RIGHT", -24, 0)
		if sb then
			sb:ClearAllPoints()
			sb:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, -4)
			sb:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 4)
		end
	end
end

local function DressContactsView(m, kit, view)
	if not view then return end
	kit:Hide(Part(view, "TopDivider"))
	kit:Hide(Part(view, "BottomDivider"))
	local bar = Part(view, "FilterBar")
	if bar then
		LayFilterBar(bar)
		-- Keep Blizzard's own untainted menu (dressed by Dropdowns.lua) so restricted SearchFriends() never errors.
		local drop = Part(bar, "SearchFilterDropdown")
		if drop then ns.Dropdown(kit, drop, { inset = { 0, 0, 0, 0 } }) end
		local search = Part(bar, "SearchBar")
		if search then ns.SearchBox(kit, search, { 0, 0 }) end
	end
	LayContactsList(view)
	local box = Part(view, "ScrollBox")
	if box then DressWell(kit, view, box, 16) end
	if not hookedViews[view] and view.HookScript then
		hookedViews[view] = true
		view:HookScript("OnShow", function()
			if m.on and not m.native then
				if bar then LayFilterBar(bar) end
				LayContactsList(view)
			end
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
			local title = Part(group, "GroupNumberText")
			if title then
				kit:FontObject(title, UI.TitleFont(UI.TYPE.label))
				kit:Text(title, UI.colors.head)
			end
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
		if Part(p, "CharacterName") then kit:FontObject(p.CharacterName, UI.NameFont(UI.TYPE.note)) end
		if Part(p, "CharacterLevel") then kit:FontObject(p.CharacterLevel, UI.TextFont(UI.TYPE.small)) end
		if Part(p, "CharacterClass") then kit:FontObject(p.CharacterClass, UI.TextFont(UI.TYPE.small)) end
	end
end

local function DressRaidView(m, kit, view)
	if not view then return end
	local infoBtn = Part(view, "RaidInfoButton")
	if infoBtn then
		infoBtn:SetSize(88, 22)
		infoBtn:ClearAllPoints()
		infoBtn:SetPoint("TOPRIGHT", view, "TOPRIGHT", -10, -3)
		ns.Button(kit, infoBtn)
	end

	local assist = Part(view, "AllAssistCheckButton")
	if assist then
		assist:SetSize(20, 20)
		assist:ClearAllPoints()
		assist:SetPoint("TOPLEFT", view, "TOPLEFT", 10, -4)
		ns.Check(kit, assist)
		local allText = Part(assist, "AllText")
		if allText then
			kit:FontObject(allText, UI.TextFont(UI.TYPE.note))
			kit:Text(allText, UI.colors.text)
		end
	end

	for i, key in ipairs({ "TankFrame", "HealerFrame", "DamagerFrame" }) do
		local role = Part(view, key)
		if role then
			role:SetSize(42, 22)
			role:ClearAllPoints()
			role:SetPoint("TOP", view, "TOP", (i - 2) * 46 - 10, -3)
			local count = Part(role, "Count")
			if count then
				kit:FontObject(count, UI.TextFont(UI.TYPE.label))
				kit:Text(count, UI.colors.head)
			end
			local icon = Part(role, "Icon")
			if icon then icon:SetSize(16, 16) end
		end
	end

	local convert = Part(view, "ConvertToRaidButton")
	if convert then
		convert:SetSize(160, 24)
		convert:ClearAllPoints()
		convert:SetPoint("BOTTOM", view, "BOTTOM", 0, 8)
		ns.Button(kit, convert, nil, nil, true)
	end

	local groups = Part(view, "GroupsFrame")
	if groups then
		groups:ClearAllPoints()
		groups:SetPoint("TOPLEFT", view, "TOPLEFT", 6, -30)
		groups:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -6, 8)
	end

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
		desc:ClearAllPoints()
		desc:SetPoint("TOPLEFT", well, "TOPLEFT", 16, -16)
		desc:SetPoint("TOPRIGHT", well, "TOPRIGHT", -16, -16)
		desc:SetPoint("BOTTOM", well, "BOTTOM", 0, 16)
		kit:FontObject(desc, UI.TextFont(UI.TYPE.body))
		kit:Text(desc, UI.colors.dim)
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
			ext:SetSize(160, 24)
			ext:ClearAllPoints()
			ext:SetPoint("BOTTOM", raidInfo, "BOTTOM", 0, 10)
			ns.Button(kit, ext)
		end
		local box = Part(raidInfo, "ScrollBox")
		if box then DressWell(kit, raidInfo, box, 16) end
		DressBox(m, kit, box)
	end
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
				if m.on and not m.native then ApplyTabIcon(self) end
			end)
		end
	end
	table.sort(tabs, function(a, b) return orderOf[a] < orderOf[b] end)
	if #tabs > 0 then
		for i, tab in ipairs(tabs) do
			tab:ClearAllPoints()
			if i == 1 then
				tab:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, -32)
			else
				tab:SetPoint("TOPLEFT", tabs[i - 1], "BOTTOMLEFT", 0, -3)
			end
		end
		ns.SideTabs(kit, frame, tabs)
		for _, tab in ipairs(tabs) do ApplyTabIcon(tab) end
	end
end

local function LayStatus(status)
	status:SetSize(44, 24)
	status:ClearAllPoints()
	status:SetPoint("LEFT", status:GetParent(), "LEFT", 4, 0)
	local text = Part(status, "Text")
	if text then
		text:ClearAllPoints()
		text:SetPoint("LEFT", status, "LEFT", 5, 0)
		text:SetPoint("RIGHT", status, "RIGHT", -15, 0)
		text:SetHeight(24)
		if text.SetJustifyH then text:SetJustifyH("CENTER") end
		if text.SetJustifyV then text:SetJustifyV("MIDDLE") end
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
	if m.native then return end

	kit:Hide(Part(frame, "TopFade"))
	kit:Hide(Part(frame, "BottomFade"))

	local bar = Part(frame, "BattleNetBar")
	if bar then
		kit:Hide(Part(bar, "Background"))
		bar:SetHeight(30)
		bar:ClearAllPoints()
		bar:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -29)
		bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -29)
		local cc = Part(bar, "ControlsContainer")
		if cc then
			cc:ClearAllPoints()
			cc:SetAllPoints(bar)
			kit:Hide(Part(cc, "BattleNetBackground"))
			local status = Part(cc, "OnlineStatusDropdown")
			if status then
				LayStatus(status)
				ns.Dropdown(kit, status, { inset = { 0, 0, 0, 0 } })
				if not hookedStatus[status] and status.HookScript then
					hookedStatus[status] = true
					status:HookScript("OnShow", function(self)
						if m.on and not m.native then LayStatus(self) end
					end)
				end
			end
			local menu = Part(cc, "BattleNetMenuButton")
			if menu then
				menu:SetSize(22, 22)
				menu:ClearAllPoints()
				menu:SetPoint("RIGHT", cc, "RIGHT", -4, 0)
				ns.Button(kit, menu)
				local icon = Part(menu, "Icon")
				if icon then
					icon:ClearAllPoints()
					icon:SetPoint("CENTER", menu, "CENTER", 0, 0)
					icon:SetSize(13, 13)
					if icon.SetDesaturated then icon:SetDesaturated(true) end
					kit:Tint(icon, C.glyph)
				end
			end
			local tag = Part(cc, "PersonalBattleTagDisplay")
			if tag and status and menu then
				tag:ClearAllPoints()
				tag:SetPoint("LEFT", status, "RIGHT", 6, 0)
				tag:SetPoint("RIGHT", menu, "LEFT", -6, 0)
				DressBattleTag(m, kit, tag)
			end
		end
	end

	for _, key in ipairs({ "FriendsList", "RecentAlliesList", "QuickJoinFrame", "FriendRequestsList", "RecruitAFriendFrame", "RaidFrame" }) do
		local view = Part(frame, key)
		if view and bar then
			view:ClearAllPoints()
			view:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", -6, 0)
			view:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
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
	desc = "The social window goes dark in your theme, with its friends, allies, requests and raid lists styled.",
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
})
