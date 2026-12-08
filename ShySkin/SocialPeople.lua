-- The social window's people (Social.lua's window, through ns.Social): everyone who isn't a Battle.net friend.
--   Allies: who you played with lately (the game's Recent Allies), under Character friends (the friends you had
--   by character name, which the game keeps here), Pinned and Recently played with, each folding. A row is the
--   character in its class's color, level and class, what you last did together or your note, and where they are.
--   Who: ask the server who is on. Type what the game's /who takes, or press Around here or This zone; the answer
--   sorts by name, level, class or zone.
--   Friends gets a Characters part when the game still keeps character friends as a list of their own.
-- Everywhere a click whispers, a right-click is the game's own menu for that player, and the key at the right
-- invites.
--
-- Who's answer: the game's own Who list (the third tab of its group finder) opens itself on every answer the
-- server sends. For an answer this page asked for, that list is taken off the event until it has come (or four
-- seconds pass), then put back. Its own /who is never touched.

local ADDON, ns = ...
local X = ns.Social
if not X then return end
local UI, Theme, Skin = Shy.UI, Shy.Theme, Shy.Skin
local C = UI.colors
local Shop = ns.Shop
local L, own, S = X.L, X.own, X.state
local ICON = Shop.ICON

local OFFLINE_ICON = 0.35   -- the class of someone who is off, this strong
local HUSH = 4              -- seconds the game's own Who list sits out an answer of ours, at most
local MOST = 5              -- what you did together, on a card: this many
local SAY = {
	allies = "Allies", who = "Who", characters = "Characters",
	legacy = "Character friends", pinned = "Pinned", recent = "Recently played with",
	allySearch = "Search allies", loading = "Asking the server",
	noAllies = "No one yet", noAlliesSay = "People you group, trade or whisper with show up here.",
	ago = "%s ago", level = "Level %d", activity = "Together", sent = "Friend request sent",
	whoHint = "A name, zone, guild or class", whoGo = "Search", near = "Around here", zone = "This zone",
	ask = "Look someone up", askSay = "Type a name, a zone, a guild or a class. Or see who is around you.",
	nobody = "No one found", nobodySay = "Try fewer words, or a wider level range.",
	asking = "Asking the server", found = "%d found", first = "%d found, the first %d shown",
	sortName = "Name", sortLevel = "Level", sortClass = "Class", sortZone = "Zone",
}

-- A person, however the game told us of them:
--   name, full (what a whisper and an invite take), level, classFile, className, race
--   presence ("online", "away", "busy", nil for off), pip (false: no dot, everyone listed is on)
--   where, sub (what stands after level and class), pinned, me, menu(p), card(row, p)

local function Colored(p)
	local cc = p.classFile and RAID_CLASS_COLORS[p.classFile]
	if cc then return cc.r, cc.g, cc.b end
end

local function Whisper(row)
	local p = row.p
	if p and not p.me then ChatFrameUtil.SendTell(p.full) end
end

local function Invite(b)
	local p = b:GetParent().p
	if p and p.presence and not p.me then C_PartyInfo.InviteUnit(p.full) end
end

local function PersonRow(list)
	local row = CreateFrame("Button", nil, list.area.content)
	row:SetHeight(L.row)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	X.SlotOf(row, L.slot)
	row.invite = UI.GlyphButton(row, Skin.GLYPH.invite, 22, Invite, { width = 26, glyph = 13 })
	row.invite:SetPoint("RIGHT", -6, 0)
	row.invite:HookScript("OnEnter", function(self) UI.Tip(self, TRAVEL_PASS_INVITE, nil, { side = "TOP" }) end)
	row.invite:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	row.where = X.Text(row, UI.TextFont(UI.TYPE.note), C.dim)
	row.where:SetPoint("TOPRIGHT", -40, -5)
	row.where:SetJustifyH("RIGHT")
	row.name = X.Text(row, UI.NameFont(UI.TYPE.label), C.text)
	row.name:SetPoint("TOPLEFT", L.slot + 14, -4)
	row.mark = row:CreateTexture(nil, "ARTWORK")
	UI.Mipped(row.mark, Skin.GLYPH.pin)
	UI.GlyphFit(row.mark, 11)
	row.char = X.Text(row, UI.TextFont(UI.TYPE.note), C.dim)
	row.char:SetPoint("TOPLEFT", L.slot + 14, -20)
	row.char:SetPoint("RIGHT", -40, 0)
	row:SetScript("OnClick", function(self, button)
		local p = self.p
		if not p then return end
		if button == "RightButton" then
			if p.menu and not p.me then p.menu(p) end
		else
			Whisper(self)
		end
	end)
	row:SetScript("OnEnter", function(self)
		if self.p and self.p.card then self.p.card(self, self.p) end
	end)
	row:SetScript("OnLeave", function(self) Shy.Hover.Hide(self) end)
	X.Hot(row)
	return row
end

local function DrawPerson(row, p)
	row.p = p
	local on = p.presence ~= nil
	if p.classFile then
		row.icon:SetTexture("Interface\\Icons\\ClassIcon_" .. p.classFile)
		row.icon:SetTexCoord(unpack(ICON))
		row.icon:SetDesaturated(not on)
		row.icon:SetAlpha(on and 1 or OFFLINE_ICON)
		row.icon:Show()
		row.slot:Empty(false)
	else
		row.icon:Hide()
		row.slot:Empty(true)
	end
	if p.pip == false then X.SetPip(row, nil) else X.SetPip(row, p.presence) end
	row.name:SetText(p.name or "")
	local r, g, b = Colored(p)
	if on and r then row.name:SetTextColor(r, g, b) else UI.Ink(row.name, on and C.text or C.dim) end
	-- Where they are on the right; the name gives way to it.
	row.where:SetText(on and p.where or "")
	row.where:SetWidth(math.min(150, math.ceil(row.where:GetStringWidth()) + 1))
	local room = L.w - 2 * L.pad - 10 - (L.slot + 14) - 40 - row.where:GetWidth() - 22
	local wide = math.min(room, math.ceil(row.name:GetStringWidth()))
	row.name:SetWidth(wide)
	row.mark:ClearAllPoints()
	row.mark:SetPoint("LEFT", row.name, "LEFT", wide + 4, 1)
	row.mark:SetShown(p.pinned == true)
	UI.Tint(row.mark, C.alert)
	-- Under the name: level, race and class, then what there is to say of them.
	local parts = {}
	if (p.level or 0) > 0 then parts[#parts + 1] = p.level end
	if X.Plain(p.race) then parts[#parts + 1] = p.race end
	if X.Plain(p.className) then parts[#parts + 1] = p.className end
	local line = table.concat(parts, " ")
	if X.Plain(p.sub) then line = line .. (line ~= "" and "  \194\183  " or "") .. p.sub end
	row.char:SetText(line)
	row.invite:SetShown(on and not p.me)
end

-- What search reads of a person, and the status filters (a tag is a Battle.net friend's alone).
local IS = {
	isOnline = function(p) return p ~= nil end, isAFK = function(p) return p == "away" end,
	isDND = function(p) return p == "busy" end, isOffline = function(p) return p == nil end,
}
local function Fits(p, want, filters)
	local any, hit = false, false
	for key in pairs(filters or {}) do
		if type(key) == "number" then return false end
		if IS[key] then
			any = true
			hit = hit or IS[key](p.presence)
		end
	end
	if any and not hit then return false end
	if not want or want == "" then return true end
	-- (By number: any of them may be missing.)
	local fields = { p.name, p.className, p.race, p.where, p.sub, p.note }
	for i = 1, 6 do
		local field = fields[i]
		if X.Plain(field) and field:lower():find(want, 1, true) then return true end
	end
	return false
end

local function Presence(on, away, busy)
	if not on then return nil end
	return (away and "away") or (busy and "busy") or "online"
end

local function PresenceWord(presence)
	for _, s in ipairs(X.PRESENCE) do
		if s.key == presence then return X.Global(s.label) end
	end
	return X.Global("SOCIAL_UI_PRESENCE_TYPE_LABEL_OFFLINE")
end

-- Character friends, where the game still keeps them as a list of their own: a part of the Friends page

local function FriendCard(row, p)
	if not X.Plain(p.note) then return end
	local r, g, b = Colored(p)
	Shy.Hover.Show(row, { card = true, about = "friend:" .. tostring(p.full), title = p.name, titleColor = r and { r, g, b } or nil,
		kind = PresenceWord(p.presence), body = { { text = p.note, color = C.dim } },
		hints = { { "left", X.WORDS.whisper }, { "right", X.WORDS.menu } } }, { at = X.Beside(row) })
end

local function FriendMenu(p)
	UnitPopup_OpenMenu(p.presence and "FRIEND" or "FRIEND_OFFLINE", { name = p.full, friendsList = true, guid = p.guid, chatTarget = p.full })
end

local function FromFriend(info)
	local file
	if info.guid then file = select(2, GetPlayerInfoByGUID(info.guid)) end
	local on = info.connected == true
	return { name = info.name, full = info.name, guid = info.guid, level = on and info.level or nil,
		classFile = X.Plain(file) and file or nil, className = on and info.className or nil,
		presence = Presence(on, info.afk, info.dnd), where = on and info.area or nil,
		note = info.notes, sub = info.notes, menu = FriendMenu, card = FriendCard }
end

-- A list's people, apart from its own rows: a pool of this file's rows, laid where the list stands now.
local function PutPerson(list, at)
	local pool = list.people
	if not pool then
		pool = {}
		list.people = pool
	end
	local row = pool[at]
	if not row then
		row = PersonRow(list)
		pool[at] = row
	end
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", list.area.content, "TOPLEFT", 0, -list.y)
	row:SetWidth(list.width)
	row:Show()
	list.y = list.y + L.row
	return row
end

local function Characters(list, want, filters)
	local used = 0
	local function Done(shown, all, on)
		for i = used + 1, #(list.people or {}) do list.people[i]:Hide() end
		return shown, all, on
	end
	if not C_FriendList.IsLegacyFriendSystemEnabled() then return Done(0, 0, 0) end
	local n = C_FriendList.GetNumFriends() or 0
	if n == 0 then return Done(0, 0, 0) end
	local those, on = {}, 0
	for i = 1, n do
		local info = C_FriendList.GetFriendInfoByIndex(i)
		if info then
			local p = FromFriend(info)
			if Fits(p, want, filters) then
				those[#those + 1] = p
				if p.presence then on = on + 1 end
			end
		end
	end
	if #those > 0 then
		X.PutHead(list, SAY.characters, X.WORDS.online:format(on, #those), "characters")
		if not S.folds.characters then
			for _, p in ipairs(those) do
				used = used + 1
				DrawPerson(PutPerson(list, used), p)
			end
		end
		list.y = list.y + L.gap
	end
	return Done(#those, n, C_FriendList.GetNumOnlineFriends() or 0)
end
X.friendParts[#X.friendParts + 1] = Characters

-- Allies: who you played with lately

local A = { search = "" }

local function Ago(stamp)
	if not stamp then return "" end
	local format = X.Global("RECENT_ALLY_INTERACTION_TIME_FORMAT")
	if format == "" then format = SAY.ago end
	return format:format(RecentAlliesUtil.GetFormattedTime(GetServerTime() - stamp))
end

local function AllyCard(row, p)
	local a = p.ally
	local r, g, b = Colored(p)
	local body = {}
	if p.presence and X.Plain(p.where) then body[#body + 1] = { text = p.where, color = C.dim } end
	if X.Plain(p.note) then body[#body + 1] = { text = p.note, color = C.head } end
	local did = a.interactionData.interactions or {}
	if #did > 0 then
		local rows = {}
		for i = 1, math.min(MOST, #did) do
			rows[#rows + 1] = { text = RecentAlliesUtil.GenerateContextStringForInteraction(did[i]), right = Ago(did[i].timestamp), color = C.text }
		end
		body[#body + 1] = { rows = rows }
	end
	if p.sent then body[#body + 1] = { text = SAY.sent, color = C.good } end
	local key = {}
	if (p.level or 0) > 0 then key[#key + 1] = { text = SAY.level:format(p.level) .. (X.Plain(p.className) and (" " .. p.className) or ""), color = C.dim } end
	Shy.Hover.Show(row, { card = true, about = "ally:" .. tostring(p.guid), title = p.name, titleColor = r and { r, g, b } or nil,
		kind = PresenceWord(p.presence), key = key, body = body,
		hints = { { "left", X.WORDS.whisper }, { "right", X.WORDS.menu } } }, { at = X.Beside(row) })
end

local function AllyMenu(p)
	local a = p.ally
	UnitPopup_OpenMenu(p.presence and "RECENT_ALLY" or "RECENT_ALLY_OFFLINE",
		{ recentAllyData = a, name = a.characterData.fullName, guid = a.characterData.guid, isOffline = not a.stateData.isOnline })
end

local function FromAlly(a)
	local c, st, it = a.characterData, a.stateData, a.interactionData
	local class = C_CreatureInfo.GetClassInfo(c.classID)
	local last = it.interactions and it.interactions[1]
	local pinned = st.pinExpirationDate ~= nil
	local sub = it.note
	if not X.Plain(sub) and last then sub = last.description end
	return { name = RecentAlliesUtil.GetBestDisplayNameForCharacter(c), full = c.fullName, guid = c.guid, level = c.level,
		classFile = class and class.classFile or nil, className = class and class.className or nil,
		presence = Presence(st.isOnline, st.isAFK, st.isDND), where = st.currentLocation,
		pinned = pinned and not st.isConvertedLegacyFriend, legacy = pinned and st.isConvertedLegacyFriend,
		note = it.note, sub = sub, sent = st.friendRequestSentThisSession, ally = a, menu = AllyMenu, card = AllyCard }
end

local function BuildAllies(page)
	own.allySearch = Shop.Search(page, SAY.allySearch, function(text)
		if text == A.search then return end
		A.search = text
		X.Refresh()
	end)
	own.allySearch:SetPoint("TOPLEFT", L.pad, -(L.head0 + 8))
	own.allySearch:SetPoint("RIGHT", page, "RIGHT", -L.pad, 0)
	own.allySearch:SetHeight(L.find - 2)
	own.allies = X.List(page, L.head0 + L.find + 14, L.pad + L.foot + 8)
	own.alliesEmpty = X.Empty(page)
	own.allyTally = X.Text(page, UI.TextFont(UI.TYPE.note), C.dim)
	own.allyTally:SetPoint("BOTTOMLEFT", L.pad + 2, L.pad + 6)
	own.allyAdd = UI.Button(page, X.WORDS.addFriend, 130, function() AddFriendFrame_Show() end)
	own.allyAdd:SetHeight(L.foot)
	own.allyAdd:SetPoint("BOTTOMRIGHT", -L.pad, L.pad)
	own.allyAdd:SetPrimary(true)
end

local PARTS = { { "legacy", SAY.legacy, "allyLegacy" }, { "pinned", SAY.pinned, "allyPinned" }, { "rest", SAY.recent, "allyRecent" } }

local function DrawAllies()
	local list = own.allies
	X.Start(list)
	own.allyAdd:SetUsable(not C_SocialRestrictions.IsFriendsDisabled())
	if not C_RecentAllies.IsRecentAllyDataReady() then
		X.Finish(list)
		own.alliesEmpty:Say(SAY.loading)
		own.allyTally:SetText("")
		return
	end
	local all = C_RecentAllies.GetRecentAllies() or {}
	local want = A.search:lower()
	local sets, shown, online = { legacy = {}, pinned = {}, rest = {} }, 0, 0
	for _, a in ipairs(all) do
		local p = FromAlly(a)
		if p.presence then online = online + 1 end
		if Fits(p, want) then
			local set = (p.legacy and sets.legacy) or (p.pinned and sets.pinned) or sets.rest
			set[#set + 1] = p
			shown = shown + 1
		end
	end
	for _, part in ipairs(PARTS) do
		local those, fold = sets[part[1]], part[3]
		if #those > 0 then
			local on = 0
			for _, p in ipairs(those) do if p.presence then on = on + 1 end end
			X.PutHead(list, part[2], X.WORDS.online:format(on, #those), fold)
			if not S.folds[fold] then
				for _, p in ipairs(those) do DrawPerson(X.PutRow(list, PersonRow, L.row), p) end
			end
			list.y = list.y + L.gap
		end
	end
	X.Finish(list)
	if shown == 0 then
		if #all == 0 then own.alliesEmpty:Say(SAY.noAllies, SAY.noAlliesSay) else own.alliesEmpty:Say(X.WORDS.none) end
	else
		own.alliesEmpty:Hide()
	end
	own.allyTally:SetText(X.WORDS.online:format(UI.Wrap(C.good, online), #all))
end

X.AddPage({
	key = "allies", name = SAY.allies, title = "SOCIAL_UI_RECENT_ALLIES_TAB_NAME", tab = "RecentAllies", before = "join",
	icon = "Interface\\Icons\\Achievement_Reputation_01",
	has = function() return C_RecentAllies.IsSystemSupported() and C_RecentAllies.IsSystemEnabled() end,
	build = BuildAllies, draw = DrawAllies,
	enter = function() C_RecentAllies.TryRequestRecentAlliesData() end,
	events = { "RECENT_ALLIES_CACHE_UPDATE", "RECENT_ALLIES_DATA_READY", "RECENT_ALLY_DATA_UPDATED", "RECENT_ALLIES_SYSTEM_STATUS_UPDATED" },
})

-- Who

local W = { rows = {}, total = 0, sort = "name", up = true, asked = false, waiting = false }
local SORTS = {
	{ key = "name", label = SAY.sortName, read = function(p) return (p.name or ""):lower() end },
	{ key = "level", label = SAY.sortLevel, read = function(p) return p.level or 0 end },
	{ key = "class", label = SAY.sortClass, read = function(p) return (p.className or ""):lower() end },
	{ key = "zone", label = SAY.sortZone, read = function(p) return (p.where or ""):lower() end },
}

local function Sorted()
	local read
	for _, s in ipairs(SORTS) do if s.key == W.sort then read = s.read end end
	table.sort(W.rows, function(a, b)
		local x, y = read(a), read(b)
		if x == y then return (a.name or "") < (b.name or "") end
		if W.up then return x < y end
		return x > y
	end)
end

local function WhoMenu(p)
	FriendsFrame_ShowDropdown(p.full, 1)
end

local function FromWho(info)
	return { name = info.fullName, full = info.fullName, level = info.level, classFile = info.filename, className = info.classStr,
		race = info.raceStr, presence = "online", pip = false, where = info.area,
		sub = X.Plain(info.fullGuildName) and ("<" .. info.fullGuildName .. ">") or nil,
		me = info.fullName == GetUnitName("player"), menu = WhoMenu }
end

-- The game's own Who list sits out an answer of ours, then listens again.
local hushed
local function Quiet(on)
	if on then
		local theirs = LFGWhoListFrame
		if theirs and not hushed and theirs:IsEventRegistered("WHO_LIST_UPDATE") then
			theirs:UnregisterEvent("WHO_LIST_UPDATE")
			hushed = theirs
			C_Timer.After(HUSH, function() Quiet(false) end)
		end
	elseif hushed then
		hushed:RegisterEvent("WHO_LIST_UPDATE")
		hushed = nil
	end
end

-- Answers go to a list only while one is asked for; the rest of the time the game says a short answer in chat.
local function Listening(on)
	if W.listening == on then return end
	W.listening = on
	C_FriendList.SetWhoToUi(on)
end

local function Ask(text)
	if text == "" then text = WhoFrame_GetDefaultWhoCommand() end
	W.asked, W.waiting = true, true
	Quiet(true)
	Listening(true)
	C_FriendList.SendWho(text, Enum.SocialWhoOrigin.Social)
	X.Refresh()
	-- (No answer: the server lets one question through every few seconds. The page stops waiting with the hush.)
	C_Timer.After(HUSH, function()
		if not W.waiting then return end
		W.waiting = false
		X.Stale()
	end)
end

local function Answered()
	if not (W.waiting or (S.page == "who" and own.box and own.box:IsVisible())) then return end
	wipe(W.rows)
	local n, total = C_FriendList.GetNumWhoResults()
	for i = 1, n or 0 do
		local info = C_FriendList.GetWhoInfo(i)
		if info then W.rows[#W.rows + 1] = FromWho(info) end
	end
	W.total, W.waiting, W.asked = total or #W.rows, false, true
	Sorted()
	Listening(false)
	-- (Next frame: every frame the event goes to has had it by then.)
	C_Timer.After(0, function() Quiet(false) end)
	X.Stale()
end

local ears = CreateFrame("Frame")
if pcall(ears.RegisterEvent, ears, "WHO_LIST_UPDATE") then
	ears:SetScript("OnEvent", Answered)
end

local function SortKey(parent, def)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(18)
	b.text = X.Text(b, UI.NameFont(UI.TYPE.small), C.dim)
	b.text:SetPoint("LEFT", 2, 0)
	b.text:SetText(def.label)
	b.caret = b:CreateTexture(nil, "ARTWORK")
	UI.Mipped(b.caret, Skin.GLYPH.caret)
	UI.GlyphFit(b.caret, 7)
	b.caret:SetPoint("LEFT", b.text, "RIGHT", 3, 0)
	b:SetWidth(math.ceil(b.text:GetStringWidth()) + 16)
	b:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if W.sort == def.key then W.up = not W.up else W.sort, W.up = def.key, true end
		Sorted()
		X.Refresh()
	end)
	b:SetScript("OnEnter", function(self) UI.Ink(self.text, C.head) end)
	b:SetScript("OnLeave", function(self) UI.Ink(self.text, W.sort == def.key and C.head or C.dim) end)
	b.def = def
	return b
end

local function BuildWho(page)
	local top = L.head0 + 8
	own.whoGo = UI.Button(page, SAY.whoGo, 74, function() Ask(strtrim(own.whoBox:GetText() or "")) end)
	own.whoGo:SetHeight(L.find)
	own.whoGo:SetPoint("TOPRIGHT", -L.pad, -(top - 1))
	own.whoGo:SetPrimary(true)
	own.whoBox = Shop.Search(page, SAY.whoHint, function() end)
	own.whoBox:SetMaxLetters(64)
	own.whoBox:SetPoint("TOPLEFT", L.pad, -top)
	own.whoBox:SetPoint("RIGHT", own.whoGo, "LEFT", -6, 0)
	own.whoBox:SetHeight(L.find - 2)
	own.whoBox:HookScript("OnEnterPressed", function(self) Ask(strtrim(self:GetText() or "")) end)
	-- The two questions asked most, a press each.
	own.whoNear = Shop.Chip(page, SAY.near, function()
		own.whoBox:SetText("")
		Ask("")
	end)
	own.whoNear:SetPoint("TOPLEFT", L.pad, -(top + L.find + 6))
	own.whoZone = Shop.Chip(page, SAY.zone, function()
		local text = WHO_TAG_ZONE .. "\"" .. GetAreaText() .. "\""
		own.whoBox:SetText(text)
		Ask(text)
	end)
	own.whoZone:SetPoint("LEFT", own.whoNear, "RIGHT", 6, 0)
	-- What the answer is sorted by.
	own.whoSorts = {}
	local last
	for i = #SORTS, 1, -1 do
		local b = SortKey(page, SORTS[i])
		if last then b:SetPoint("RIGHT", last, "LEFT", -4, 0) else b:SetPoint("TOPRIGHT", -L.pad, -(top + L.find + 6)) end
		own.whoSorts[i] = b
		last = b
	end
	own.whoList = X.List(page, top + L.find + 30, L.pad + 18)
	own.whoEmpty = X.Empty(page)
	own.whoTally = X.Text(page, UI.TextFont(UI.TYPE.note), C.dim)
	own.whoTally:SetPoint("BOTTOMLEFT", L.pad + 2, L.pad + 2)
end

local function DrawWho()
	local list = own.whoList
	for _, b in ipairs(own.whoSorts) do
		local on = W.sort == b.def.key
		UI.Ink(b.text, on and C.head or C.dim)
		b.caret:SetShown(on)
		b.caret:SetRotation(W.up and 0 or math.pi)
		UI.Tint(b.caret, C.head)
		b:SetShown(#W.rows > 1)
	end
	own.whoGo:SetUsable(not W.waiting)
	X.Start(list)
	for _, p in ipairs(W.rows) do DrawPerson(X.PutRow(list, PersonRow, L.row), p) end
	X.Finish(list)
	if W.waiting then
		own.whoTally:SetText(SAY.asking)
	elseif not W.asked then
		own.whoTally:SetText("")
	elseif W.total > #W.rows then
		own.whoTally:SetText(SAY.first:format(W.total, #W.rows))
	else
		own.whoTally:SetText(SAY.found:format(#W.rows))
	end
	if #W.rows > 0 then own.whoEmpty:Hide()
	elseif W.waiting then own.whoEmpty:Say(SAY.asking)
	elseif W.asked then own.whoEmpty:Say(SAY.nobody, SAY.nobodySay)
	else own.whoEmpty:Say(SAY.ask, SAY.askSay) end
end

X.AddPage({
	key = "who", name = SAY.who, title = "WHO", before = "raf",
	icon = "Interface\\Icons\\INV_Misc_Spyglass_02",
	has = function() return not C_GameRules.IsGameRuleActive(Enum.GameRule.IngameWhoListDisabled) end,
	build = BuildWho, draw = DrawWho,
	leave = function()
		if own.whoBox then own.whoBox:ClearFocus() end
		Listening(false)
		Quiet(false)
	end,
})

X.who, X.allyState = W, A   -- exposed for inspection
