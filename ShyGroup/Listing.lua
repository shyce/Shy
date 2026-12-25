-- Your own Group Finder listing: posting it, its options, and your roles. Also opens this window in place of Blizzard's.
--
-- The game only lets a click or key create, update or remove a listing. A description can only be typed in Blizzard's
-- edit box, so that and custom listings (which are only a description) open its window.
--
-- The game can make the current listing secret, so every read here can come back nil.

local ADDON, ns = ...
local T, D = ns.T, ns.Data
local L = {}
ns.Listing = L

local LISTING_TAB, WHO_TAB = 1, 3   -- Blizzard's tab numbers

-- Uses the strings directly, because this client doesn't load GetGeneralPlaystyleString.
L.STYLES = {
	{ value = Enum.LFGEntryGeneralPlaystyle.Learning,   text = GROUP_FINDER_GENERAL_PLAYSTYLE1 },
	{ value = Enum.LFGEntryGeneralPlaystyle.FunRelaxed, text = GROUP_FINDER_GENERAL_PLAYSTYLE2 },
	{ value = Enum.LFGEntryGeneralPlaystyle.FunSerious, text = GROUP_FINDER_GENERAL_PLAYSTYLE3 },
	{ value = Enum.LFGEntryGeneralPlaystyle.Expert,     text = GROUP_FINDER_GENERAL_PLAYSTYLE4 },
}

-- Saved key -> name in Enum.LFGEntryVoiceMode.
local VOICE = { none = "None", legacy = "Legacy", discord = "Discord", custom = "Custom" }
local VOICE_WORDS = { none = "VOICE_CHAT_MODE_NONE", legacy = "VOICE_CHAT_MODE_LEGACY", discord = "VOICE_CHAT_MODE_DISCORD",
	custom = "VOICE_CHAT_MODE_CUSTOM" }
local VOICE_ORDER = { "none", "discord", "legacy", "custom" }

-- Returns the voice chat choices for a menu. Discord is left out if the game has it off, unless it's already picked.
function L.Voices()
	local out = {}
	for _, key in ipairs(VOICE_ORDER) do
		if key ~= "discord" or C_Discord.IsVoiceEnabled() or T.db.voice == "discord" then
			out[#out + 1] = { value = key, text = _G[VOICE_WORDS[key]] }
		end
	end
	return out
end

function L.VoiceMode(key)
	return Enum.LFGEntryVoiceMode[VOICE[key or T.db.voice] or VOICE.none]
end

local function VoiceKey(mode)
	for key, name in pairs(VOICE) do
		if Enum.LFGEntryVoiceMode[name] == mode then return key end
	end
end

-- `value` defaults to the style in your settings.
function L.StyleName(value)
	value = value or T.db.playstyle
	for _, style in ipairs(L.STYLES) do
		if style.value == value then return style.text end
	end
	return ""
end

function L.Available()
	return C_LFGInfo.IsGroupFinderEnabled()
		and C_LFGList.GetPremadeGroupFinderStyle() == Enum.PremadeGroupFinderStyle.Vanilla
		and C_LFGInfo.CanPlayerUsePremadeGroup()
end

function L.CanEdit()
	return not IsInGroup(LE_PARTY_CATEGORY_HOME) or UnitIsGroupLeader("player", LE_PARTY_CATEGORY_HOME)
end

local function Activities()
	if not C_LFGList.HasActiveEntryInfo() then return nil end
	local entry = C_LFGList.GetActiveEntryInfo()
	if not entry or issecretvalue(entry) then return nil end
	local ids = entry.activityIDs
	if not ids or issecretvalue(ids) then return nil end
	for _, id in ipairs(ids) do
		if issecretvalue(id) then return nil end
	end
	return ids
end

local function ForRun(d, run)
	return run ~= nil and (d.key == run.key or (d.kind == "custom" and run.key == "custom"))
end

-- Returns "none", "run" (listed for this run), "other" (listed for something else) or "hidden" (listed, but secret).
function L.State()
	if not C_LFGList.HasActiveEntryInfo() then return "none" end
	local ids = Activities()
	if not ids then return "hidden" end
	local run = ns.Run.Get()
	for _, id in ipairs(ids) do
		local d = D.byActivity[id]
		if d and ForRun(d, run) then return "run" end
	end
	return "other"
end

-- Returns the Data entries your listing is for.
function L.Dungeons()
	local out, seen = {}, {}
	for _, id in ipairs(Activities() or {}) do
		local d = D.byActivity[id]
		if d and d.kind ~= "custom" and not seen[d] then
			seen[d] = true
			out[#out + 1] = d
		end
	end
	return out
end

-- Returns the listing's description. It's a protected string: you can show it, but not read or change it.
function L.Comment()
	if not C_LFGList.HasActiveEntryInfo() then return nil end
	local entry = C_LFGList.GetActiveEntryInfo()
	if not entry or issecretvalue(entry) then return nil end
	local comment = entry.comment
	if not comment or issecretvalue(comment) or comment == "" then return nil end
	return comment
end

function L.Style()
	if not C_LFGList.HasActiveEntryInfo() then return nil end
	local entry = C_LFGList.GetActiveEntryInfo()
	if not entry or issecretvalue(entry) then return nil end
	local style = entry.generalPlaystyle
	if style == nil or issecretvalue(style) then return nil end
	return style
end

-- Returns the current listing's options: new players welcome, voice mode and style. Each can be nil.
local function Says()
	if not C_LFGList.HasActiveEntryInfo() then return nil end
	local entry = C_LFGList.GetActiveEntryInfo()
	if not entry or issecretvalue(entry) then return nil end
	local friendly, voice, style = entry.newPlayerFriendly, entry.voiceMode, entry.generalPlaystyle
	if issecretvalue(friendly) then friendly = nil end
	if issecretvalue(voice) then voice = nil end
	if issecretvalue(style) then style = nil end
	return friendly, voice, style
end

-- Returns whether the run's listing no longer matches your settings. The style isn't compared, because the game can't
-- change it on a listing that's already up.
function L.Behind()
	if L.State() ~= "run" then return false end
	local friendly, voice = Says()
	if friendly ~= nil and friendly ~= T.db.friendly then return true end
	return voice ~= nil and voice ~= L.VoiceMode()
end

-- Copies a new listing's options into your settings, in case it was made in Blizzard's window.
local function Adopt()
	local friendly, voice, style = Says()
	if friendly ~= nil then T.db.friendly = friendly end
	local key = voice ~= nil and VoiceKey(voice)
	if key then T.db.voice = key end
	if style and style ~= Enum.LFGEntryGeneralPlaystyle.None then T.db.playstyle = style end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Seconds since it was listed.
function L.Age()
	if not C_LFGList.HasActiveEntryInfo() then return nil end
	local entry = C_LFGList.GetActiveEntryInfo()
	if not entry or issecretvalue(entry) then return nil end
	local duration = entry.duration
	if not duration or issecretvalue(duration) then return nil end
	return duration
end

-- The roles you've ticked in the Group Finder. The game saves them.
--
-- GetRoles still returns the old ones for a moment after SetRoles. So L.Roles returns what we set, until
-- LFG_LIST_ROLE_UPDATE comes or ROLE_HOLD seconds pass.
local ROLE_HOLD = 5
local held = { roles = nil, at = 0 }

local function Game()
	local roles = C_LFGListRoles.GetRoles()
	if not roles or issecretvalue(roles) then return { tank = false, healer = false, dps = false } end
	return { tank = roles.tank or false, healer = roles.healer or false, dps = roles.dps or false }
end

local function Write(roles)
	local set = { tank = roles.tank or false, healer = roles.healer or false, dps = roles.dps or false }
	held.roles, held.at = set, GetTime()
	C_LFGListRoles.SetRoles({ tank = set.tank, healer = set.healer, dps = set.dps })
	-- Redraw when the hold ends, in case the event never came.
	C_Timer.After(ROLE_HOLD, ns.Changed)
end

function L.Roles()
	if held.roles and GetTime() - held.at < ROLE_HOLD then
		return { tank = held.roles.tank, healer = held.roles.healer, dps = held.roles.dps }
	end
	held.roles = nil
	return Game()
end

local function RolesCame()
	held.roles = nil
end

-- Returns your ticked role, or nil unless there's exactly one.
function L.SoloRole()
	local roles = L.Roles()
	local only
	for _, role in ipairs(D.ROLES) do
		if roles[role] then
			if only then return nil end
			only = role
		end
	end
	return only
end

-- Ticking a role also makes it your role in the run. Unticking that role switches you to another ticked one. If there
-- isn't one, FillRoles picks.
function L.ToggleRole(role)
	local roles = L.Roles()
	roles[role] = not roles[role]
	Write(roles)
	local me = ns.Me()
	if roles[role] then
		ns.Run.SetRole(me, role)
	elseif ns.char.role == role then
		local other
		for _, r in ipairs(D.ROLES) do
			if roles[r] then
				other = r
				break
			end
		end
		if other then
			ns.Run.SetRole(me, other)
		else
			ns.char.role = nil
			local run = ns.Run.Get()
			if run then
				run.roles[me] = nil
				ns.Run.FillRoles()
			end
		end
	end
	ns.Changed()
end

-- Ticks your role in the run if it isn't already, because a solo listing shows the ticked ones. Skipped if it's a guess.
function L.SyncRoles()
	if IsInGroup(LE_PARTY_CATEGORY_HOME) then return end
	local run = ns.Run.Get()
	local me = ns.Me()
	local role = run and run.roles[me] or ns.char.role
	if not role or (run and ns.Run.IsGuess(me)) then return end
	local roles = L.Roles()
	if roles[role] then return end
	roles[role] = true
	Write(roles)
end

-- Listing and unlisting

-- Returns the text for the list button.
function L.Verb()
	local state = L.State()
	if state == "other" then return "Update" end
	if state == "run" then return "Remove" end
	return IsInGroup(LE_PARTY_CATEGORY_HOME) and "List the group" or "List me"
end

-- Creates the run's listing, or changes the one you have to match it.
function L.Post()
	local run = ns.Run.Get()
	if not run or not L.CanEdit() then return end
	local d = D.byKey[run.key]
	if not d then
		L.OpenBlizzard(LISTING_TAB)
		return
	end
	-- The same fields Blizzard's window sends. The style only goes with a new listing.
	local data = { activityIDs = d.ids, newPlayerFriendly = T.db.friendly, voiceMode = L.VoiceMode() }
	if C_LFGList.HasActiveEntryInfo() then
		C_LFGList.UpdateListing(data)
	else
		data.generalPlaystyle = T.db.playstyle
		C_LFGList.CreateListing(data)
	end
	L.SyncRoles()
end

-- Changes a setting and updates the listing with it. Call from a click only.
function L.Choose(key, value)
	Shy.Settings.Change("Group", key, value)
	if L.Behind() and L.CanEdit() then L.Post() end
	ns.Changed()
end

function L.Remove()
	if C_LFGList.HasActiveEntryInfo() and L.CanEdit() then C_LFGList.RemoveListing() end
end

-- Opening in place of Blizzard's window (the `takeover` setting). These hooks close it in the same frame it opens, and
-- open ours. The Who tab is left alone, and so is everything in combat.

local own = false   -- L.OpenBlizzard is opening it on purpose
local took          -- { at, wasOpen }: when we last replaced it, and whether ours was open already

local function AfterShow()
	if own or not T.db.takeover or InCombatLockdown() then return end
	if LFGParentFrame.selectedTab == WHO_TAB then return end
	HideUIPanel(LFGParentFrame)
	took = { at = GetTime(), wasOpen = ns.char.open }
	-- No search here: the game can open the window without a click, and would block it.
	ns.Window.SetOpen(true)
end

-- Runs after AfterShow when a key or button toggled the window, because LFGVanilla_ToggleFrame calls ShowFrame.
-- Closes our window if it was open already. If not, this is a real click or key, so it can search.
local function AfterToggle()
	if took and took.at == GetTime() then
		if took.wasOpen then ns.Window.SetOpen(false) else ns.Search.Auto() end
	end
	took = nil
end

-- Opens Blizzard's window, on the listing tab unless you pass another.
function L.OpenBlizzard(tab)
	GroupFinderVanillaStyle_LoadUI()
	own = true
	LFGVanilla_ShowFrame(tab or LISTING_TAB)
	own = false
end

-- Opens the Who tab, ready to type. The box clears its focus when it shows, so set it a frame later.
function L.OpenWho()
	L.OpenBlizzard(WHO_TAB)
	C_Timer.After(0, function()
		local box = rawget(_G, "WhoFrameEditBox")
		if box and box:IsVisible() then box:SetFocus() end
	end)
end

-- Opens Blizzard's description box, ready to type. It may only be there while you're listed.
function L.OpenDescription()
	if not C_LFGList.HasActiveEntryInfo() then return end
	L.OpenBlizzard(LISTING_TAB)
	C_Timer.After(0, function()
		local frame = rawget(_G, "LFGListingFrame")
		local view = frame and frame.ActivityView
		local box = view and view.Comment and view.Comment.EditBox
		if box and box:IsVisible() then box:SetFocus() end
	end)
end

function L.Init()
	local events = CreateFrame("Frame")
	events:RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
	events:RegisterEvent("LFG_LIST_ENTRY_CREATION_FAILED")
	events:RegisterEvent("LFG_LIST_ENTRY_EXPIRED_TIMEOUT")
	events:RegisterEvent("LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS")
	events:RegisterEvent("LFG_LIST_ROLE_UPDATE")
	events:RegisterEvent("LFG_LIST_AVAILABILITY_UPDATE")
	events:SetScript("OnEvent", function(_, event, created)
		if event == "LFG_LIST_ROLE_UPDATE" then
			RolesCame()
		elseif event == "LFG_LIST_AVAILABILITY_UPDATE" then
			D.Init()
			ns.Parse.Rebuild(T.db.extraWords)
		elseif T.asleep then
			return
		elseif event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" and created == true then
			Adopt()
		elseif event == "LFG_LIST_ENTRY_CREATION_FAILED" then
			T:Print("couldn't list your group. Try again in a moment.")
		elseif event == "LFG_LIST_ENTRY_EXPIRED_TIMEOUT" then
			T:Print("your Group Finder listing expired. List again from the Run tab.")
		elseif event == "LFG_LIST_ENTRY_EXPIRED_TOO_MANY_PLAYERS" then
			T:Print("your group is full, so your Group Finder listing came down.")
		end
		ns.Changed()
	end)
	EventUtil.ContinueOnAddOnLoaded("Blizzard_GroupFinder_VanillaStyle", function()
		hooksecurefunc("LFGVanilla_ShowFrame", AfterShow)
		hooksecurefunc("LFGVanilla_ToggleFrame", AfterToggle)
	end)
end
