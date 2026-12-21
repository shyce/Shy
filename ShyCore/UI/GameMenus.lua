-- Shy.UI and the game's own menus read into ours (UI.GameEntries, UI.GameMenu), and the menus that
-- tell chat (UI.TellMenu, UI.Chats, UI.PinLink).
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI = Shy.UI

-- The game's own menus, in ours. A game dropdown (a DropdownButton) is written by a generator into a menu
-- description of the game's; this reads one back entry by entry into a writer of ours: titles, dividers,
-- buttons, checkboxes, radios and submenus, each row's pick the game's own (the description's Pick), so it
-- does what the game's row does, and a picture the game keeps with a row (its data's texture: tracking's) is
-- shown before its words. Only for menus whose rows do nothing protected: a pick runs in our code, and the
-- game refuses a protected action from it (Edit Mode's layouts and the unit menus stay the game's).
--   UI.GameEntries(root, description)   a description's entries, written into a writer (root or an entry)
--   UI.GameDescription(dropdown)        a game dropdown's menu as a description, or nil
--   UI.GameMenu(dropdown, opts)         from now on the dropdown opens ours: opts.when() false lets the game's
--                                       open; opts.menu is UI.Menu's opts; opts.icons gives rows a glyph on the
--                                       rail (a checkbox's state is then its light and wash). A dropdown on the
--                                       right of the screen opens its menu leftwards, right edges aligned,
--                                       unless opts.menu says.
--   UI.GameEntries(root, description, icons)   the same, with icons as above
--   icons: { [row's words] = a UI.MenuGlyph name }, or function(words, description) -> a name or nil (a row known by
--          its data: the description's GetData). UI.MenuIcon(icons, words, description) reads either. ShySkin's
--          dress for the game's own menus reads the same.
function UI.MenuIcon(icons, words, description)
	if type(icons) == "function" then return icons(words, description) end
	return icons and words and icons[words]
end
local function GameIcon(data)
	if type(data) ~= "table" then return "" end
	local texture = data.texture
	if issecretvalue(texture) or (type(texture) ~= "number" and type(texture) ~= "string") then return "" end
	-- Cropped of an icon's dark rim, as the game's own menu shows a spell's.
	return ("|T%s:16:16:0:0:64:64:5:57:5:57|t "):format(tostring(texture))
end

function UI.GameEntries(root, description, icons)
	for _, desc in description:EnumerateElementDescriptions() do
		local text = MenuUtil.GetElementText(desc)
		local nested = desc:HasElements()
		local entry
		if type(text) ~= "string" or text == "" then
			if not nested then root:CreateDivider() end   -- a divider or a spacer
		else
			local label = GameIcon(desc:GetData()) .. text
			local function Pick() desc:Pick(MenuInputContext.MouseButton, "LeftButton") end
			local function Selected() return desc:IsSelected() end
			if desc:IsCheckbox() then
				entry = root:CreateCheckbox(label, Selected, Pick)
			elseif desc:IsRadio() then
				entry = root:CreateRadio(label, Selected, Pick)
			elseif desc:HasResponder() or nested then
				entry = root:CreateButton(label, (not nested or desc:ShouldRespondIfSubmenu()) and Pick or nil)
			else
				entry = root:CreateTitle(text)
			end
			if nested then UI.GameEntries(entry, desc, icons) end
			if entry and not desc:IsEnabled() then entry:SetEnabled(false) end
			local glyph = UI.MenuIcon(icons, text, desc)
			if entry and glyph then entry:SetIcon(UI.MenuGlyph(glyph)) end
		end
	end
end

function UI.GameDescription(dropdown)
	local generator = dropdown and dropdown.menuGenerator
	if type(generator) ~= "function" then return nil end
	local description = MenuUtil.CreateRootMenuDescription(dropdown.menuMixin or MenuVariants.GetDefaultMenuMixin())
	Menu.PopulateDescription(generator, dropdown, description)
	return description
end

local gameMenus = setmetatable({}, { __mode = "k" })   -- dropdown -> its opts

function UI.GameMenu(dropdown, opts)
	if not dropdown or type(dropdown.OpenMenu) ~= "function" then return end
	local hooked = gameMenus[dropdown] ~= nil
	gameMenus[dropdown] = opts or {}
	if hooked then return end
	-- The game's opens first (the same click): it is closed at once and ours opened from the same button.
	-- With a gamepad the game's stays: the gamepad drives it, and closing it from here taints the gamepad's
	-- focus, after which the game blocks its action bar's interact button.
	hooksecurefunc(dropdown, "OpenMenu", function(self)
		local o = gameMenus[self]
		if not o or (o.when and not o.when()) then return end
		if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then return end
		local description = UI.GameDescription(self)
		if not description then return end
		Menu.GetManager():CloseMenus()
		-- On the right of the screen, the menu opens leftwards under its button, toward the window it serves.
		local menuOpts = o.menu or {}
		if menuOpts.align == nil and (self:GetRight() or 0) > UIParent:GetRight() / 2 then
			local aligned = { align = "RIGHT" }
			for key, value in pairs(menuOpts) do aligned[key] = value end
			menuOpts = aligned
		end
		UI.DropMenu(self, function(root) UI.GameEntries(root, description, o.icons) end, menuOpts)
	end)
end

-- Telling chat: a menu entry over every chat the player can speak in, which sends a line there ending in
-- the game's map pin link.
--
--   UI.TellMenu(root, label, line, where, opts)   line(): the words; where(): map, x, y (shares) or nil, for the pin
--                                           opts.usual: a chat's key (see UI.Chats) that stands first, marked
--                                           "usual"; opts.remember(key): told which chat was picked;
--                                           opts.tag: the line ends in the family's mark (UI.CHAT_TAG)
--   UI.Chats()                             every chat the player can speak in now: { { label, key, kind,
--                                           target } }, key "SAY", "YELL", "GROUP", "GUILD" or a channel's own name
--   UI.PinLink(map, x, y)                   the game's map pin link there, the one its map shares
--   UI.PinBorrowed()                        true while UI.PinLink holds the player's pin: a waypoint
--                                           change then is not theirs
--   UI.ChatLocked()                         the game lets no macro or addon send chat now
--
-- The game blocks an addon's own send to these chats, even from a click: each chat is a secure row whose
-- macro ("/2 the line") the game sends itself, so the line and its pin are made when the menu opens. The
-- game gives a map pin link only for the player's own pin, so it is borrowed and put back. Secure rows
-- are no use in a fight, and opening the chat box for the player would spoil their own send too (the
-- box's OnShow sets its chat type in the caller's taint): the entry waits for the fight's end.

local borrowing = false

function UI.PinBorrowed() return borrowing end

function UI.PinLink(map, x, y)
	-- (Borrowing the pin in a fight with the world map open is blocked: Shy.Waypoint.)
	if not (map and C_Map.CanSetUserWaypointOnMap(map)) or Shy.Waypoint.Held() then return nil end
	local had = C_Map.GetUserWaypoint()
	borrowing = true
	local ok, link = pcall(function()
		C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, x, y))
		return C_Map.GetUserWaypointHyperlink()
	end)
	if had then C_Map.SetUserWaypoint(had) else C_Map.ClearUserWaypoint() end
	borrowing = false
	if not ok then
		geterrorhandler()(link)
		return nil
	end
	return link
end

function UI.ChatLocked()
	return C_ChatInfo.InChatMessagingLockdown() or InCombatLockdown()
end

-- Say, yell, the group, the guild and every channel joined. A chat's key names it across sessions: the
-- group's is one key whether it is a party or a raid, a channel's is its own name without the zone.
function UI.Chats()
	local out = { { label = SAY, kind = "SAY", key = "SAY" }, { label = YELL, kind = "YELL", key = "YELL" } }
	if IsInRaid() then
		out[#out + 1] = { label = RAID, kind = "RAID", key = "GROUP" }
	elseif IsInGroup() then
		out[#out + 1] = { label = PARTY, kind = "PARTY", key = "GROUP" }
	end
	if IsInGuild() then out[#out + 1] = { label = GUILD, kind = "GUILD", key = "GUILD" } end
	local list = { GetChannelList() }
	for i = 1, #list, 3 do
		if not list[i + 2] then
			-- "LocalDefense - Elwynn Forest" -> "LocalDefense", shown as "Local Defense"
			local key = list[i + 1]:gsub("%s+%-%s+.*$", "")
			local name = key:gsub("(%l)(%u)", "%1 %2")
			out[#out + 1] = { label = name, kind = "CHANNEL", target = list[i], key = key }
		end
	end
	return out
end
local Chats = UI.Chats

-- The slash that speaks in each kind of chat; a channel's is its number.
local SLASH = { SAY = SLASH_SAY1, YELL = SLASH_YELL1, PARTY = SLASH_PARTY1, RAID = SLASH_RAID1, GUILD = SLASH_GUILD1 }
local LONGEST = 255   -- a chat message's length
-- The family's mark at the end of a line it says for you (opts.tag): who killed you, asking for help.
UI.CHAT_TAG = "<<ShyUI>>"

function UI.TellMenu(root, label, line, where, opts)
	opts = opts or {}
	local text = line()
	local link = where and UI.PinLink(where())
	local tag = opts.tag and (" " .. UI.CHAT_TAG) or ""
	local said = (link and (text .. " " .. link) or text) .. tag
	-- (Too long for one message: the pin goes first, then the words are cut. The mark stays.)
	if #said > LONGEST then said = text .. tag end
	if #said > LONGEST then said = text:sub(1, LONGEST - #tag) .. tag end
	local tell = root:CreateButton(label)
	tell:SetTooltip(said)
	if UI.ChatLocked() then
		tell:SetEnabled(false)
		tell:SetSub("After the fight")
	end
	-- The usual chat first, then the rest in their order.
	local chats, usual = Chats(), nil
	for index, chat in ipairs(chats) do
		if chat.key == opts.usual then usual = table.remove(chats, index) break end
	end
	if usual then
		table.insert(chats, 1, usual)
		usual.usual = true
	end
	for index, chat in ipairs(chats) do
		if index == 2 and usual then tell:CreateDivider() end
		local slash = chat.kind == "CHANNEL" and ("/" .. chat.target) or SLASH[chat.kind]
		local entry = tell:CreateButton(chat.label)
		entry:SetSecure({ type = "macro", macrotext = slash .. " " .. said },
			opts.remember and function() opts.remember(chat.key) end or nil)
		if chat.usual then
			entry:SetDetail("usual")
		elseif chat.kind == "CHANNEL" then
			entry:SetDetail(tostring(chat.target))
		end
	end
	return tell
end

-- Talking in the game's chat from a press of ours. Every addon comes through here and never calls the game's chat
-- itself (ChatFrameUtil.SendTell, SendBNetTell, OpenChat).
--   UI.Whisper(name, opts)   a whisper to them. opts.bn: name is a Battle.net account. opts.frame: the chat window to
--                            prefer. opts.shown: their name as shown. Returns true when the line is open for it.
--   UI.ChatSay(text)         text in the line you have open, else in a line opened with it. Returns the same.
-- With mouse and keyboard these call the game's own. In gamepad mode they never do. The game's chat-open, run from
-- our code, writes its two chat-box globals as ours. The chat window's focus code reads them and then puts its
-- footer's keys on the game's key stack as ours. From then on the game refuses its gamepad bars
-- (SetPreferredGamepadInteractTarget) until a reload. So in gamepad mode what to say is kept, the chat window is
-- handed the pad through the game's frame manager (UI.PadFocus), and the line is set as the game reports its focus.
-- In a fight, or with no chat window in sight, it waits until you open chat.
local CHAT = { TRIES = 10, VOICE = "chat-door", FOCUSED = "ChatFrame.OnEditBoxFocusGained" }
local wait = {}

-- The text goes in once the game has written the line's own opening text, a frame later (its `setText`).
local function Put(box, tries)
	local text = wait.text
	if not text or not box:HasFocus() then return end
	if rawget(box, "setText") == 1 and tries > 0 then
		C_Timer.After(0, function() Put(box, tries - 1) end)
		return
	end
	wait.text = nil
	box:Insert(text)
end

local function Opened(_, box)
	if not box or not (wait.talkType or wait.text) then return end
	if wait.talkType then
		box:SetChatType(wait.talkType)
		box:SetTellTarget(wait.talk)
		box:UpdateHeader()
		wait.talkType, wait.talk, wait.shown = nil, nil, nil
	end
	if wait.text then C_Timer.After(0, function() Put(box, CHAT.TRIES) end) end
end

-- The chat window to hand the pad: the one asked for, else the dock's open one, as the game's own chat key picks.
local function Window(prefer)
	if prefer and prefer:IsVisible() then return prefer end
	local dock, selected = rawget(_G, "GENERAL_CHAT_DOCK"), rawget(_G, "FCFDock_GetSelectedWindow")
	local frame = dock and selected and selected(dock)
	return frame and frame:IsVisible() and frame or nil
end

local function PadSay(prefer)
	if not CHAT.heard then
		CHAT.heard = true
		EventRegistry:RegisterCallback(CHAT.FOCUSED, Opened, CHAT)
	end
	local open = ChatFrameUtil.GetActiveWindow()
	if open and open:HasFocus() then
		Opened(nil, open)
		return true
	end
	local frame = Window(prefer)
	if frame and UI.PadFocus(frame) then return true end
	if Shy.Notices and Shy.Notices.Voice then
		Shy.Notices.Voice(CHAT.VOICE, { priority = 20, hold = 4, glyph = "talk", color = UI.colors.head,
			title = wait.shown or (wait.talkType and "Whisper") or "Ready to share", under = "Open chat to send it" })
	end
	return false
end

function UI.Whisper(name, opts)
	if type(name) ~= "string" or issecretvalue(name) or name == "" then return false end
	opts = opts or {}
	if not UI.PadOn() then
		if opts.bn then ChatFrameUtil.SendBNetTell(name) else ChatFrameUtil.SendTell(name, opts.frame) end
		return true
	end
	local kind, who = opts.bn and "BN_WHISPER" or "WHISPER", name
	if opts.bn then
		-- (A Battle.net friend with a character in game gets a character whisper, as the game's own does.)
		local character = ChatFrameUtil.GetCharacterWhisperTargetIfTitleFriend(name)
		if character then kind, who = "WHISPER", character end
	end
	wait.talkType, wait.talk, wait.shown = kind, who, opts.shown
	return PadSay(opts.frame)
end

function UI.ChatSay(text)
	if type(text) ~= "string" or issecretvalue(text) or text == "" then return false end
	if not UI.PadOn() then
		local box = ChatFrameUtil.GetActiveWindow()
		if box then box:Insert(text) else ChatFrameUtil.OpenChat(text) end
		return true
	end
	wait.text = text
	return PadSay()
end
