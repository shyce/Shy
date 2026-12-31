-- The card that invites someone to your guild: a name box, people you could mean, and the Invite button.
-- C_GuildInfo.Invite is restricted, and the game's dialog is tainted when addon code opens it. So the name goes out
-- with the game's /ginvite, from a secure button that the player presses: with the mouse, Enter or A.
-- Secure buttons can't be set up in combat, so the Invite button is disabled there.
--   ns.GuildInvite.Toggle(owner, at, facts)   opens the card, or closes it if it's open for this owner
--       owner   the card closes when this frame is hidden
--       at      the card sits above this button. Nil: in the middle of the owner
--       facts   function() -> full, names. full: true if the guild has no room. names: who is in it, as lower case keys
--   ns.GuildInvite.Close()
--   ns.GuildInvite.Card() -> the open card, or nil

local ADDON, ns = ...
local UI = Shy.UI
local Theme = Shy.Theme
local C = UI.colors

local L = { w = 310, pad = 12, title = 18, field = 26, row = 24, rows = 5, gap = 8, button = 24, least = 90, apart = 6,
	letters = 48 }   -- letters: the limit in the game's invite dialog
local WORDS = {
	title = "Invite to your guild", hint = "Name", invite = "Invite", cancel = "Cancel", pick = "Pick",
	target = "Your target", group = "In your group", friend = "Friend", met = "Whispered",
	none = "Type a name, or target someone first.", unknown = "No one you know. You can still invite them.",
	noName = "Pick someone or type a name", full = "Your guild is full", fight = "After the fight", again = "Press Enter again",
}
local ENTER = "ShySkinGuildInviteEnter"

local card, enter
-- name: who the button invites. typed: what the player typed, which narrows the list. attrs: the button's attributes for
-- `name`, or nil while it can't be pressed. fight: in combat, or about to be. again: see Again.
local S = { name = "", typed = "", names = {}, people = {} }

local function Plain(value)
	if value == nil or issecretvalue(value) then return nil end
	return value
end

local Close, Refresh

-- The people listed

-- Whether the name or its surname starts with what was typed. typed must be lower case.
local function Answers(name, typed)
	if typed == "" then return true end
	name = name:lower()
	return name:sub(1, #typed) == typed or name:find("[%s%-]" .. typed:gsub("%p", "%%%0")) ~= nil
end

-- Fills S.people with up to L.rows players who aren't in your guild: your target, your group, friends who are online,
-- and once something is typed, the names the game knows.
local function Find()
	local people, seen = S.people, {}
	wipe(people)
	local typed = strtrim(S.typed):lower()
	local function Add(name, why, class)
		name = Plain(name)
		if #people >= L.rows or type(name) ~= "string" or name == "" then return end
		local shown = Ambiguate(name, "none")
		local key = shown:lower()
		if seen[key] or S.names[key] or not Answers(shown, typed) then return end
		seen[key] = true
		people[#people + 1] = { name = shown, why = why, class = class }
	end
	local function AddUnit(unit, why)
		if Plain(UnitIsPlayer(unit)) ~= true or Plain(UnitIsUnit(unit, "player")) ~= false then return end
		if Plain(UnitIsFriend("player", unit)) ~= true or Plain((GetGuildInfo(unit))) then return end
		local _, class = UnitClass(unit)
		Add(GetUnitName(unit, true), why, Plain(class))
	end
	AddUnit("target", WORDS.target)
	local raid = IsInRaid()
	for i = 1, GetNumGroupMembers() do AddUnit((raid and "raid" or "party") .. i, WORDS.group) end
	for i = 1, C_FriendList.GetNumFriends() do
		local info = C_FriendList.GetFriendInfoByIndex(i)
		if info and Plain(info.connected) == true then Add(info.name, WORDS.friend) end
	end
	if typed == "" then return end   -- the game returns nothing for an empty name
	local known, P = AUTOCOMPLETE_LIST.GUILD_INVITE, Enum.AutoCompletePriority
	local why = { [P.Friend] = WORDS.friend, [P.InGroup] = WORDS.group, [P.Interacted] = WORDS.met }
	for _, result in ipairs(C_AutoComplete.GetAutoCompleteResults(typed, L.rows * 2, #typed, true, known.include, known.exclude) or {}) do
		Add(result.name, why[result.priority])
	end
end

-- The secure buttons

-- Runs after either secure button has sent the invite. The game says in chat how it went.
local function Sent()
	Close()
end

local over = UI.SecureOver("ShySkinGuildInvitePress", { strata = "FULLSCREEN_DIALOG", level = 200, click = function(_, button)
	if button == "LeftButton" then Sent() end
end })

-- Enter clicks this hidden button through an override binding.
local function EnterButton()
	if enter then return enter end
	enter = CreateFrame("Button", ENTER, UIParent, "SecureActionButtonTemplate")
	enter:SetAttribute("type", "macro")
	-- The binding clicks it once, without a down flag, so the macro can't wait for a key-down.
	enter:SetAttribute("useOnKeyDown", false)
	enter:Hide()
	enter:SetScript("PostClick", Sent)
	return enter
end

-- Points both buttons at S.name, or turns them off. Bindings and secure buttons can't change in combat. They're turned off
-- by PLAYER_REGEN_DISABLED, which comes just before the lockdown.
local function Arm(on)
	if InCombatLockdown() then return end
	if not on then
		S.attrs = nil
		over:Clear()
		if enter then ClearOverrideBindings(enter) end
		return
	end
	local text = SLASH_GUILD_INVITE1 .. " " .. S.name
	if S.attrs and S.attrs.macrotext1 == text then return end
	S.attrs = { type1 = "macro", macrotext1 = text }
	local button = EnterButton()
	button:SetAttribute("macrotext", text)
	SetOverrideBindingClick(button, true, "ENTER", ENTER)
	SetOverrideBindingClick(button, true, "NUMPADENTER", ENTER)
end

-- A text box keeps Enter to itself, so it's passed on to the binding for this one key press.
-- If the client still doesn't pass it on, Again takes the focus from the box. The next Enter then reaches the binding.
local AGAIN = 0.25   -- seconds. By then a binding that got the key has closed the card
local function Again(box)
	if box:IsVisible() and box:HasFocus() and S.attrs and not InCombatLockdown() then
		S.again = true
		box:ClearFocus()
		Refresh()
	end
end
local function KeepKeys()
	if S.passing and not InCombatLockdown() then
		S.passing = nil
		card.box:SetPropagateKeyboardInput(false)
	end
end
local function OnBoxKey(box, key)
	if (key ~= "ENTER" and key ~= "NUMPADENTER") or not S.attrs or InCombatLockdown() then return end
	S.passing = true
	box:SetPropagateKeyboardInput(true)
	C_Timer.After(0, KeepKeys)
	C_Timer.After(AGAIN, function() Again(box) end)
end

-- Drawing

local Pick

local function Row(i)
	local row = card.rows[i]
	if row then return row end
	row = CreateFrame("Button", nil, card)
	row:SetHeight(L.row)
	row:SetPoint("TOPLEFT", card.field, "BOTTOMLEFT", 0, -L.gap - (i - 1) * L.row)
	row:SetPoint("RIGHT", card.field, "RIGHT")
	row.on = row:CreateTexture(nil, "BACKGROUND")
	row.on:SetAllPoints()
	Theme.Paint(row.on, C.fill, 0.4)
	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	Theme.Paint(hover, C.hot, UI.HOVER.row)
	row.why = UI.Text(row, "", UI.TYPE.small, false, C.dim)
	row.why:SetPoint("RIGHT", -8, 0)
	row.text = UI.Text(row, "", UI.TYPE.body, false, C.text)
	row.text:SetPoint("LEFT", 8, 0)
	row.text:SetPoint("RIGHT", row.why, "LEFT", -8, 0)
	row.text:SetJustifyH("LEFT")
	row.text:SetWordWrap(false)
	row:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Pick(self.name)
	end)
	UI.PadOwn(row)
	card.rows[i] = row
	return row
end

Refresh = function()
	if not (card and card.owner) then return end
	Find()
	for i, person in ipairs(S.people) do
		local row = Row(i)
		row.name = person.name
		row.text:SetText(person.name)
		local color = person.class and RAID_CLASS_COLORS[person.class]
		if color then row.text:SetTextColor(color.r, color.g, color.b) else UI.Ink(row.text, C.text) end
		row.why:SetText(person.why or "")
		row.on:SetShown(person.name == S.name)
		row:Show()
	end
	for i = #S.people + 1, #card.rows do card.rows[i]:Hide() end
	card.none:SetShown(#S.people == 0)
	card.none:SetText(S.typed:find("%S") and WORDS.unknown or WORDS.none)

	local stop = (S.fight and WORDS.fight) or (S.full and WORDS.full) or nil
	card.note:SetText(stop or S.again and WORDS.again or "")
	local ready = stop == nil and S.name ~= ""
	card.yes:SetUsable(ready, stop or WORDS.noName)
	Arm(ready)
	if UI.PadOn() then UI.PadFootSoon() end
end

local function SetName(text)
	S.name = strtrim((text:gsub("%c", "")))
end

Pick = function(name)
	SetName(name)
	card.box:SetText(name)
	Refresh()
	if UI.PadOn() then
		card.box:ClearFocus()
		UI.PadAim(card, card.yes)
	else
		card.box:SetFocus()
		card.box:SetCursorPosition(#name)
	end
end

local function First()
	local row = card.rows[1]
	return row and row:IsShown() and row or card.box
end

-- The card

local function Make()
	local f = CreateFrame("Frame", "ShySkinGuildInviteCard", UIParent)
	f:Hide()
	card = f
	f.rows = {}
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:SetSize(L.w, L.pad + L.title + L.gap + L.field + L.gap + L.rows * L.row + L.gap + L.button + L.pad)
	-- Solid, because the skin's fill lets the window behind show through.
	f.back = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	f.back:SetAllPoints()
	Theme.Paint(f.back, C.panel, 1)
	UI.Skin(f, C.bg, C.hot)
	f.title = UI.Text(f, WORDS.title, UI.TYPE.label, true, C.head)
	f.title:SetPoint("TOPLEFT", L.pad, -L.pad)

	f.field = UI.Input(f, nil, function() return S.name end, function(text)
		S.typed = text
		SetName(text)
		Refresh()
	end, { live = true, settle = 0, maxLetters = L.letters, placeholder = function() return WORDS.hint end })
	f.field:SetHeight(L.field)
	f.field:SetPoint("TOPLEFT", L.pad, -(L.pad + L.title + L.gap))
	f.field:SetPoint("RIGHT", -L.pad, 0)
	f.box = f.field.box
	f.box:SetScript("OnKeyDown", OnBoxKey)
	f.box:SetScript("OnEnterPressed", function() end)   -- the binding sends it (OnBoxKey), and an empty box keeps the focus
	f.box:HookScript("OnEditFocusGained", function()
		if S.again then
			S.again = nil
			Refresh()
		end
	end)
	f.box:SetScript("OnEscapePressed", function() Close() end)
	f.box:SetScript("OnTabPressed", function()
		if S.people[1] then Pick(S.people[1].name) end
	end)

	f.none = UI.Text(f, "", UI.TYPE.note, false, C.dim)
	f.none:SetPoint("TOPLEFT", f.field, "BOTTOMLEFT", 8, -(L.gap + 6))
	f.none:SetPoint("RIGHT", f.field, "RIGHT", -8, 0)
	f.none:SetJustifyH("LEFT")
	f.none:SetWordWrap(true)

	f.no = UI.Button(f, WORDS.cancel, L.least, function() Close() end)
	f.no:SetPoint("BOTTOMRIGHT", -L.pad, L.pad)
	f.yes = UI.Button(f, WORDS.invite, L.least)
	f.yes:SetPrimary(true)
	f.yes:SetPoint("RIGHT", f.no, "LEFT", -L.apart, 0)
	f.note = UI.Text(f, "", UI.TYPE.small, false, C.alert)
	f.note:SetPoint("LEFT", f, "BOTTOMLEFT", L.pad, L.pad + L.button / 2)
	f.note:SetPoint("RIGHT", f.yes, "LEFT", -L.gap, 0)
	f.note:SetJustifyH("LEFT")

	f:SetScript("OnUpdate", Shy.Clocked("frame: the guild invite card", function(self)
		if not self.owner or not self.owner:IsVisible() then return Close() end
		-- The card moves with its owner, and the secure button is placed by coordinates.
		if S.attrs and not InCombatLockdown() then
			over:Lay(self.yes, S.attrs)
			over:Done()
		end
	end))
	f:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			S.fight = true
		elseif event == "PLAYER_REGEN_ENABLED" then
			S.fight = false
			KeepKeys()
		end
		Refresh()
	end)
	UI.Esc(f, function() Close() end)
	UI.PadCard(f, First, function() Close() end)
	UI.PadAction(f, "A", { text = function(at)
		if at == f.yes then return f.yes:IsUsable() and WORDS.invite or false end
		return at and rawget(at, "name") and at:GetParent() == f and WORDS.pick or ACTION_LABEL_SELECT
	end })
	return f
end

local EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE", "FRIENDLIST_UPDATE" }

Close = function()
	if not (card and card.owner) then return end
	card.owner = nil
	for _, event in ipairs(EVENTS) do card:UnregisterEvent(event) end
	Arm(false)
	card.box:ClearFocus()
	UI.PadLetGo(card)
	card:Hide()
end

local function Open(owner, at, facts)
	Close()
	local f = card or Make()
	S.name, S.typed, S.attrs, S.fight, S.again = "", "", nil, InCombatLockdown(), nil
	S.full, S.names = facts()
	f.owner = owner
	f.box:SetText("")
	f:ClearAllPoints()
	if at then
		f:SetPoint("BOTTOMRIGHT", at, "TOPRIGHT", 0, L.gap)
	else
		f:SetPoint("CENTER", owner, "CENTER")
	end
	for _, event in ipairs(EVENTS) do f:RegisterEvent(event) end
	C_FriendList.ShowFriends()   -- asks the server for who is online. FRIENDLIST_UPDATE brings the answer
	Refresh()
	-- Your target is most likely who you mean.
	local first = S.people[1]
	if first and first.why == WORDS.target then
		SetName(first.name)
		f.box:SetText(first.name)
		Refresh()
	end
	f:Show()
	f:Raise()
	if not UI.PadOn() then
		f.box:SetFocus()
		f.box:HighlightText()
	end
end

ns.GuildInvite = {
	Toggle = function(owner, at, facts)
		if card and card.owner == owner then Close() else Open(owner, at, facts) end
	end,
	Close = function() Close() end,
	Card = function() return card and card.owner and card or nil end,
}
