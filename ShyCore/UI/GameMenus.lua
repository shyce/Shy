-- Shows a game dropdown's rows in our menus (UI.GameDescription, UI.GameEntries), and sends text to chat (UI.TellMenu,
-- UI.Chats, UI.PinLink, UI.Whisper, UI.ChatSay).

local UI = Shy.UI

-- Picking a row runs the game's code from ours, so don't use these for menus whose rows do something protected (unit
-- menus, Edit Mode's layouts): the game blocks it.
--   UI.GameDescription(dropdown)   the menu of a game DropdownButton, or nil if it has none
--   UI.GameEntries(root, description, icons)   adds its rows to a menu of ours. root: from UI.DropMenu, or an entry.
--   UI.MenuIcon(icons, words, description)   a row's glyph name for UI.MenuGlyph, or nil
--     icons: { [row's text] = name } or function(words, description) returning a name or nil
function UI.MenuIcon(icons, words, description)
	if type(icons) == "function" then return icons(words, description) end
	return icons and words and icons[words]
end
-- The picture the game shows on a row (tracking has these), as text to put before the words. "" for none.
local function GameIcon(data)
	if type(data) ~= "table" then return "" end
	local texture = data.texture
	if issecretvalue(texture) or (type(texture) ~= "number" and type(texture) ~= "string") then return "" end
	-- Cuts off the icon's dark rim, as the game's menu does.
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

-- Sending a line to a chat the player picks from a menu.
--
--   UI.TellMenu(root, label, line, where, opts) -> the entry   adds an entry whose submenu lists every chat
--       line() -> the text       where() -> map, x, y (0 to 1) for a map pin link after it, or nil. `where` can be nil.
--       opts.usual: the key of the chat to put first       opts.remember(key): called with the one picked
--       opts.tag: ends the line with UI.CHAT_TAG
--   UI.Chats() -> { { label, key, kind, target }, ... }   every chat the player can talk in. kind: "SAY", "PARTY",
--       "CHANNEL" and so on. target: a channel's number.
--   UI.PinLink(map, x, y) -> a link to that spot, or nil if it can't be made now
--   UI.PinBorrowed()   true while UI.PinLink is changing the player's waypoint, so ignore the change
--   UI.ChatLocked()    true when no macro or addon can send chat
--
-- The game blocks addons from sending to these chats, even on a click. So each row is a secure button with a macro
-- ("/2 the line"), and the line is made when the menu opens. Secure buttons can't be set up in combat, so the entry is
-- disabled there.
-- Don't open the chat box for the player instead: it would be tainted and the player's message blocked too.

local borrowing = false

function UI.PinBorrowed() return borrowing end

function UI.PinLink(map, x, y)
	-- Held: the waypoint can't be changed now (in combat with the world map open).
	if not (map and C_Map.CanSetUserWaypointOnMap(map)) or Shy.Waypoint.Held() then return nil end
	-- The game can only link the player's current waypoint, so move it there and put it back.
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

-- `key` is safe to save: "GROUP" for a party or a raid, and a channel's name without its zone or number.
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

local SLASH = { SAY = SLASH_SAY1, YELL = SLASH_YELL1, PARTY = SLASH_PARTY1, RAID = SLASH_RAID1, GUILD = SLASH_GUILD1 }
local LONGEST = 255   -- the most characters in a chat message
-- Goes at the end of a line we wrote for the player.
UI.CHAT_TAG = "<<ShyUI>>"

function UI.TellMenu(root, label, line, where, opts)
	opts = opts or {}
	local text = line()
	local link = where and UI.PinLink(where())
	local tag = opts.tag and (" " .. UI.CHAT_TAG) or ""
	local said = (link and (text .. " " .. link) or text) .. tag
	-- Too long: drop the pin, then cut the text.
	if #said > LONGEST then said = text .. tag end
	if #said > LONGEST then said = text:sub(1, LONGEST - #tag) .. tag end
	local tell = root:CreateButton(label)
	tell:SetTooltip(said)
	if UI.ChatLocked() then
		tell:SetEnabled(false)
		tell:SetSub("After the fight")
	end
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

-- Opening chat for the player to type or send. Always use these instead of ChatFrameUtil.SendTell, SendBNetTell or
-- OpenChat.
--   UI.Whisper(name, opts)   starts a whisper. opts.bn: name is a Battle.net account. opts.frame: the chat window to
--                            use if it's visible. opts.shown: the name to show the player.
--   UI.ChatSay(text)         puts text in the chat box, opening it if needed
-- Both return true if the box is open, or false if the player has to open it.
-- With mouse and keyboard they call the game's functions. In gamepad mode that would taint the chat box globals and,
-- through them, the gamepad's action bars until a reload. So there we keep the text in `wait`, give a chat window the
-- gamepad's focus (UI.PadFocus), and fill the box when the game says it has focus. In combat, or with no chat window
-- visible, that happens when the player opens chat.
local CHAT = { TRIES = 10, VOICE = "chat-door", FOCUSED = "ChatFrame.OnEditBoxFocusGained" }
local wait = {}   -- talkType, talk (the target), shown (the name) and text, until the box opens

-- While `setText` is 1 the game hasn't written its opening text yet and would overwrite ours, so try again next frame.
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

-- The chat window to use: `prefer` if it's visible, else the open tab. nil if neither is visible.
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
		-- As the game does: whisper their character if it can.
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
