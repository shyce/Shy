-- Sends map pins to other players and receives theirs.
--
-- An "offer" is a suggested route: they accept or decline it, and you're told which. A "ping" points something out
-- to your group for a few seconds and needs no answer.
--
-- If their ShyWay doesn't answer within a few seconds, they don't have it, so we send the game's map pin link in
-- chat instead. Pin links posted by your group or friends become offers too.
--
-- A `place` is { map, x, y (0 to 1), title, say (words before the chat link) }.
--
--   Shy.Way.Share.On() / SetOn(on)        whether you receive offers and pings, saved for the account
--   Shy.Way.Share.Pin() -> place          your map pin, or nil
--   Shy.Way.Share.Here() -> place         your position, or nil
--   Shy.Way.Share.Send(place, to) -> id   sends an offer. to: { group = true }, { tell = name } or
--                                         { bnet = gameAccountID, account = bnetAccountID }, each with `name` for
--                                         messages. nil and "place", "locked" or "nobody" if it can't be sent.
--   Shy.Way.Share.Targets() -> list       who you can send to: { label, class, uses, to }. Your group first, then
--                                         friends (from ShyMaps).
--   Shy.Way.Share.Write(root, place, label)   adds the "Share with" submenu. place can be a function returning one.
--   Shy.Way.Share.Offers() -> list        open offers, oldest first: { key, from, class, map, x, y, title, where, at,
--                                         till, link (true if it was a chat link) }
--   Shy.Way.Share.Accept(offer) / Decline(offer)
--   Shy.Way.Share.Ping(place, mark) -> id   pings your group. mark: raid marker 1 to 8, or nil.
--   Shy.Way.Share.Pings() -> list         current pings: { from, class, map, x, y, title, mark, where, at, till }
--   Shy.Way.Share.Lead(record)            starts guiding you to an offer or a ping
--   Shy.Way.Share.Away(offer [, done]) -> seconds, yards, working   travel time, and distance in a straight line.
--                                         Either can be nil. working: the time isn't final. done is called when
--                                         there's more (T.Journey's opts.done).
--   Shy.Way.Share.Color(class) -> color   always the same table for a class
--
-- Event: SHY_WAY_SHARE (what, record)
--   received offers   "offer" (new, or sent again), "gone" (see record.state: "accepted", "declined", "expired")
--   received pings    "ping", "unping" (its time is up)
--   what you sent     "sent", "got" (their ShyWay has it), "yes", "no", "linked" (sent as a chat link),
--                     "unheard" (that didn't work either)
--
-- Messages, tab separated. Older versions read these, so the format can't change.
--   S id map x y class name title        an offer. x and y are in ten-thousandths of the map.
--   P id map x y class name title mark   a ping. mark 0 is none.
--   G id                                 got it
--   Y id / N id                          accepted / declined

local Way = Shy.Way
local T = Shy:NewAddon("ShyWay", {
	suffix = "Way",
	icon = "Interface\\AddOns\\ShyWay\\Media\\ShyWay",
	smallIcon = "Interface\\AddOns\\ShyWay\\Media\\ShyWaySmall",
})

local Share = {}
Way.Share = Share

local K = {
	-- Times are in seconds.
	UNITS = 10000,          -- positions are sent in this fraction of a map
	HOLD = 90,              -- how long an offer stays open
	MOST = 4,               -- open offers at once
	TITLE = 60,             -- longest title, in bytes
	HEARD = 3,              -- how long to wait for an answer before sending a chat link
	EVERY = 10,             -- between offers to the same people
	PING_EVERY = 3,         -- between pings
	PINGED = 12,            -- how long a ping lasts
	SAME = 0.003,           -- two spots this close on a map (0 to 1) are the same
	TICK = 0.5,
}

local offers = {}           -- oldest first
local pings = {}            -- oldest first
local recent = {}           -- who -> { map, x, y, till }: their last pin, so its chat link isn't offered as well
local sent = {}             -- id -> { id, to, name, place, at, got, heard (answers), names, words, link, settled }
local Wake
local lastSent = {}         -- who -> when
local nextId = 0
local ticker
local colors = {}

local function Fire(what, record)
	Shy:Fire("SHY_WAY_SHARE", what, record)
end

-- Settings

local function Saved()
	local saved = Way.Saved()
	if type(saved.share) ~= "table" then saved.share = {} end
	return saved.share
end

function Share.On()
	return Saved().off ~= true
end

local function Clear()
	for i = #offers, 1, -1 do
		local offer = table.remove(offers, i)
		offer.state = "expired"
		Fire("gone", offer)
	end
	for i = #pings, 1, -1 do Fire("unping", table.remove(pings, i)) end
end

function Share.SetOn(on)
	Saved().off = (not on) and true or nil
	if not on then Clear() end
end

-- Who and where

function Share.Color(class)
	if not class then return nil end
	local color = colors[class]
	if color == nil then
		local found = Shy.ClassColor(class)
		color = found and { found.r, found.g, found.b } or false
		colors[class] = color
	end
	return color or nil
end

-- Your name with your surname, the way chat shows it.
local function Me()
	local name, surname = UnitNameUnmodified("player")
	if surname and surname ~= "" then
		name = name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
	end
	return name
end

-- Removes tabs (our separator) and chat codes.
local function Plain(text, most)
	text = tostring(text or ""):gsub("[%c|]", " ")
	text = strtrim(text)
	if #text > most then
		-- Bytes 128 to 191 continue a character, so don't cut in front of one.
		while most > 0 and text:byte(most + 1) >= 128 and text:byte(most + 1) < 192 do most = most - 1 end
		text = text:sub(1, most)
	end
	return text
end

-- "Elwynn Forest 42.1, 65.0"
local function Where(map, x, y)
	local info = C_Map.GetMapInfo(map)
	return ("%s %.1f, %.1f"):format(info and info.name or "Map", x * 100, y * 100)
end

function Share.Pin()
	local point = Shy.Waypoint.Get()
	local position = point and point.position
	if not (position and point.uiMapID and position.x and position.y) then return nil end
	return { map = point.uiMapID, x = position.x, y = position.y, title = ("%s's pin"):format(Me()) }
end

function Share.Here()
	local map, x, y = Shy.HereOn()
	if not (map and x and y and C_Map.CanSetUserWaypointOnMap(map)) then return nil end
	return { map = map, x = x, y = y, title = "Meet " .. Me(), say = "Meet me here:" }
end

-- Returns continent, north, west. nil if the map isn't part of a continent.
local function World(map, x, y)
	local continent, position = C_Map.GetWorldPosFromMapPos(map, CreateVector2D(x, y))
	if not (continent and position) then return nil end
	local north, west = position:GetXY()
	return continent, north, west
end

function Share.Away(offer, done)
	local continent, north, west = World(offer.map, offer.x, offer.y)
	local here, n, w = Shy.Here()
	if not (continent and here) then return nil end
	local journey, state = Way.Journey(Way.Place(here, n, w), Way.Place(continent, north, west), done and { done = done })
	local yards = here == continent and math.sqrt((north - n) ^ 2 + (west - w) ^ 2) or nil
	return journey and journey.seconds or nil, yards, state == "working"
end

-- Sending

local function Wire(text, to)
	if to.bnet then
		T:SendBNComm(text, to.bnet)
	elseif to.tell then
		T:SendComm(text, "WHISPER", to.tell)
	elseif to.group then
		local channel = IsInRaid() and "RAID" or IsInGroup() and "PARTY" or nil
		if not channel then return false end
		T:SendComm(text, channel)
	else
		return false
	end
	return true
end

-- Sends the map pin link in chat. kind: "BN" or a chat type. Returns false if the game blocks chat right now.
local function Link(record, kind, target)
	if not record.link or C_ChatInfo.InChatMessagingLockdown() then return false end
	local text = record.words ~= "" and (record.words .. " " .. record.link) or record.link
	if kind == "BN" then return C_BattleNet.SendWhisper(target, text) ~= false end
	C_ChatInfo.SendChatMessage(text, kind, nil, target)
	return true
end

-- Time's up for a sent pin. Sends the chat link if someone didn't answer.
local function Unheard(record)
	local to, linked = record.to, false
	if to.group then
		local kind = IsInRaid() and "RAID" or IsInGroup() and "PARTY" or nil
		if not kind or record.heard >= GetNumGroupMembers() - 1 then return end
		linked = Link(record, kind)
		-- No message for a ping: you can see the link in chat.
		if record.ping then
			if linked then Fire("linked", record) end
			return
		end
		if linked then T:Print(("linked your pin in %s chat for everyone who didn't get the route."):format(kind == "RAID" and "raid" or "party")) end
	elseif not record.got then
		if to.tell then
			linked = Link(record, "WHISPER", to.tell)
		elseif to.account then
			linked = Link(record, "BN", to.account)
		end
		if linked then T:Print(("%s got your pin as a whisper."):format(record.name)) end
	else
		return
	end
	if linked then
		Fire("linked", record)
	else
		T:Print(("%s didn't get it."):format(record.name))
		Fire("unheard", record)
	end
end

local function Tick()
	local now = GetTime()
	for i = #offers, 1, -1 do
		local offer = offers[i]
		if offer.till <= now then
			table.remove(offers, i)
			offer.state = "expired"
			Fire("gone", offer)
		end
	end
	for i = #pings, 1, -1 do
		local ping = pings[i]
		if ping.till <= now then
			table.remove(pings, i)
			Fire("unping", ping)
		end
	end
	for who, place in pairs(recent) do
		if place.till <= now then recent[who] = nil end
	end
	local waiting = next(recent) ~= nil or #pings > 0
	for id, record in pairs(sent) do
		local age = now - record.at
		if not record.settled and age >= K.HEARD then
			record.settled = true
			Unheard(record)
		end
		if age >= K.HOLD + K.HEARD then sent[id] = nil else waiting = true end
	end
	if #offers == 0 and not waiting and ticker then
		ticker:Cancel()
		ticker = nil
	end
end

Wake = function()
	if not ticker then ticker = C_Timer.NewTicker(K.TICK, Tick) end
end

-- kind: "S" for an offer, "P" for a ping.
local function Out(kind, place, to, mark)
	if type(place) == "function" then place = place() end
	if not (place and to and place.map and place.x and place.y and C_Map.CanSetUserWaypointOnMap(place.map)) then
		return nil, "place"
	end
	local ping = kind == "P"
	if C_ChatInfo.InChatMessagingLockdown() then
		if not ping then T:Print("you can't share a place right now. Try again after the fight.") end
		return nil, "locked"
	end
	local who = kind .. (to.bnet and ("bnet:" .. to.bnet) or to.tell or "group")
	local now = GetTime()
	if lastSent[who] and now - lastSent[who] < (ping and K.PING_EVERY or K.EVERY) then
		if not ping then T:Print("you just shared a place with them. Give it a moment.") end
		return nil, "locked"
	end
	nextId = nextId + 1
	local id = nextId
	local class = UnitClassBase("player") or ""
	local text = ("%s\t%d\t%d\t%d\t%d\t%s\t%s\t%s"):format(kind, id, place.map, math.floor(place.x * K.UNITS + 0.5),
		math.floor(place.y * K.UNITS + 0.5), class, Plain(Me(), 40), Plain(place.title, K.TITLE))
	if ping then text = text .. "\t" .. (mark or 0) end
	if not Wire(text, to) then return nil, "nobody" end
	lastSent[who] = now
	local words = place.say or (place.title and place.title ~= "" and place.title ~= ("%s's pin"):format(Me()) and (place.title .. ":")) or ""
	local record = { id = id, to = to, name = to.name or (to.group and "Your group") or to.tell or "Your friend", place = place, at = now,
		heard = 0, names = {}, words = Plain(words, K.TITLE + 1), link = Shy.UI.PinLink(place.map, place.x, place.y) }
	if ping then
		record.ping = true
		record.words = (mark and ("{rt%d} "):format(mark) or "") .. Plain(place.title, K.TITLE) .. ":"
	else
		PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_CHAT_SHARE)
	end
	sent[id] = record
	Fire("sent", record)
	Wake()
	return id
end

function Share.Send(place, to)
	return Out("S", place, to)
end

function Share.Ping(place, mark)
	if not (IsInRaid() or IsInGroup()) then return nil, "nobody" end
	mark = tonumber(mark)
	return Out("P", place, { group = true, name = IsInRaid() and "Your raid" or "Your party" }, mark and mark >= 1 and mark <= 8 and mark or nil)
end

function Share.Targets()
	local list = {}
	if IsInRaid() then
		list[1] = { label = "Your raid", to = { group = true, name = "Your raid" }, uses = true }
	elseif IsInGroup() then
		list[1] = { label = "Your party", to = { group = true, name = "Your party" }, uses = true }
	end
	local maps = Shy.addons.Maps
	if maps and maps.ShareTargets then
		for _, target in ipairs(maps:ShareTargets()) do list[#list + 1] = target end
	end
	return list
end

function Share.Write(root, place, label)
	local entry = root:CreateButton(label or "Share with")
	entry:SetIcon(Shy.UI.MenuGlyph("share"))
	local targets = Share.Targets()
	if #targets == 0 then
		entry:SetEnabled(false)
		entry:SetTooltip("You're not in a group and no friend is online.")
		return entry
	end
	for _, target in ipairs(targets) do
		local row = entry:CreateButton(target.label, function() Share.Send(place, target.to) end)
		local color = Share.Color(target.class)
		if color then row.item.color = color end
	end
	return entry
end

-- Answers to what you sent

local function Answered(kind, id, name)
	local record = sent[tonumber(id) or 0]
	if not record then return end
	local who = name or record.name
	if kind == "G" then
		if name and not record.names[name] then
			record.names[name] = true
			record.heard = record.heard + 1
		end
		if not record.got then
			record.got = true
			-- Everyone in a group answers, but one message is enough.
			if not record.ping then T:Print(("sent to %s."):format(record.name)) end
		end
		Fire("got", record)
	elseif kind == "Y" then
		record.got = true
		PlaySound(SOUNDKIT.UI_WORLDQUEST_MAP_SELECT)
		T:Print(("%s is on the way."):format(who))
		Fire("yes", record)
	elseif kind == "N" then
		record.got = true
		T:Print(("%s passed on it."):format(who))
		Fire("no", record)
	end
end

-- Offers

local function Close(offer, state)
	for i, each in ipairs(offers) do
		if each == offer then
			table.remove(offers, i)
			offer.state = state
			recent[offer.who] = { map = offer.map, x = offer.x, y = offer.y, till = GetTime() + K.HOLD }
			Wake()
			Fire("gone", offer)
			return true
		end
	end
	return false
end

local function Offer(offer)
	if not Share.On() then return end
	local was = offer.link and recent[offer.who]
	if was and was.map == offer.map and math.abs(was.x - offer.x) < K.SAME and math.abs(was.y - offer.y) < K.SAME then return end
	-- One open offer per person. The same spot again just gets more time.
	for i = #offers, 1, -1 do
		local each = offers[i]
		if each.who == offer.who then
			if each.map == offer.map and math.abs(each.x - offer.x) < K.SAME and math.abs(each.y - offer.y) < K.SAME then
				each.till = GetTime() + K.HOLD
				-- Their message is better than their chat link: it can be answered.
				if not offer.link then each.id, each.reply, each.link, each.title = offer.id, offer.reply, nil, offer.title end
				Fire("offer", each)
				return each
			end
			table.remove(offers, i)
			each.state = "expired"
			Fire("gone", each)
		end
	end
	while #offers >= K.MOST do
		local old = table.remove(offers, 1)
		old.state = "expired"
		Fire("gone", old)
	end
	offer.at = GetTime()
	offer.till = offer.at + K.HOLD
	offer.where = Where(offer.map, offer.x, offer.y)
	offer.key = offer.who .. ":" .. tostring(offer.id or offer.at)
	offers[#offers + 1] = offer
	Fire("offer", offer)
	Wake()
	return offer
end

function Share.Offers()
	return offers
end

-- ShyQuest guides you there if it can. Otherwise the game's map pin is set and tracked.
local function Lead(offer)
	local quest = Shy.addons.Quest
	if quest and quest.Go and quest:Go(offer.map, offer.x, offer.y, offer.title, { by = offer.from, class = offer.class }) then
		return true
	end
	return Shy.Waypoint.Set(offer.map, offer.x, offer.y, true)
end

function Share.Lead(record)
	if not (record and record.map and Lead(record)) then return false end
	PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_SUPER_TRACK_ON)
	return true
end

function Share.Pings()
	return pings
end

-- One ping per person. `recent` keeps the chat link that may follow from becoming an offer.
local function Pinged(ping)
	if not Share.On() then return end
	for i = #pings, 1, -1 do
		if pings[i].who == ping.who then Fire("unping", table.remove(pings, i)) end
	end
	ping.at = GetTime()
	ping.till = ping.at + K.PINGED
	ping.where = Where(ping.map, ping.x, ping.y)
	recent[ping.who] = { map = ping.map, x = ping.x, y = ping.y, till = ping.at + K.HOLD }
	pings[#pings + 1] = ping
	PlaySound(SOUNDKIT.MAP_PING)
	Fire("ping", ping)
	Wake()
end

function Share.Accept(offer)
	if not Close(offer, "accepted") then return false end
	if offer.reply and not C_ChatInfo.InChatMessagingLockdown() then Wire("Y\t" .. offer.id, offer.reply) end
	if not Lead(offer) then
		T:Print("the game takes no pin on that map.")
		return false
	end
	PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_SUPER_TRACK_ON)
	return true
end

function Share.Decline(offer)
	if not Close(offer, "declined") then return false end
	if offer.reply and not C_ChatInfo.InChatMessagingLockdown() then Wire("N\t" .. offer.id, offer.reply) end
	PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_REMOVE)
	return true
end

-- Receiving

-- Only your group and friends can send you pins.
local function Known(name)
	if UnitInParty(name) or UnitInRaid(name) then return true end
	return C_FriendList.GetFriendInfo(name) ~= nil
end

local function Class(token)
	return token and token ~= "" and Share.Color(token) and token or nil
end

-- Checks a message's fields. nil if they don't make a valid pin.
local function Read(id, map, x, y, class, name, title)
	id, map, x, y = tonumber(id), tonumber(map), tonumber(x), tonumber(y)
	if not (id and map and x and y) or x < 0 or y < 0 or x > K.UNITS or y > K.UNITS then return nil end
	if not (C_Map.GetMapInfo(map) and C_Map.CanSetUserWaypointOnMap(map)) then return nil end
	return { id = id, map = map, x = x / K.UNITS, y = y / K.UNITS, class = Class(class), name = Plain(name, 40),
		title = Plain(title, K.TITLE) }
end

-- who: a unique key for the sender. from: their name, or nil. reply: a `to` table for answering them.
local function Heard(msg, who, from, reply)
	local kind, id, map, x, y, class, name, title, mark = strsplit("\t", msg)
	if kind == "P" then
		local ping = Read(id, map, x, y, class, name, title)
		if not ping then return end
		ping.who, ping.from = who, from or (ping.name ~= "" and ping.name) or "Someone"
		mark = tonumber(mark)
		ping.mark = mark and mark >= 1 and mark <= 8 and mark or nil
		if ping.title == "" then ping.title = "Over here" end
		if not C_ChatInfo.InChatMessagingLockdown() then Wire("G\t" .. ping.id, reply) end
		Pinged(ping)
	elseif kind == "S" then
		-- No "got it" while routes are off, so the sender's ShyWay sends the pin as a chat link instead.
		if not Share.On() then return end
		local offer = Read(id, map, x, y, class, name, title)
		if not offer then return end
		offer.who, offer.reply = who, reply
		offer.from = from or (offer.name ~= "" and offer.name) or "A friend"
		if offer.title == "" then offer.title = ("%s's pin"):format(offer.from) end
		if not C_ChatInfo.InChatMessagingLockdown() then Wire("G\t" .. offer.id, reply) end
		Offer(offer)
	elseif kind == "G" or kind == "Y" or kind == "N" then
		Answered(kind, id, from)
	end
end

-- ShyWay is turned off, without a reload.
function T:OnSleep()
	Clear()
	Way.Sleep(true)
end
function T:OnWake() Way.Sleep(false) end

function T:OnComm(msg, sender, channel)
	if issecretvalue(msg) or issecretvalue(sender) or Shy.IsMe(sender) then return end
	local name = Ambiguate(sender, "none")
	if channel == "WHISPER" then
		if not Known(name) then return end
	elseif channel ~= "PARTY" and channel ~= "RAID" then
		return
	end
	-- Answers are always whispered, also to a message from the group.
	Heard(msg, name, name, { tell = sender })
end

function T:OnBNComm(msg, account)
	if issecretvalue(msg) or issecretvalue(account) then return end
	local game = C_BattleNet.GetGameAccountInfoByID(account)
	local name = game and game.characterName
	if name ~= nil and issecretvalue(name) then name = nil end
	Heard(msg, "bnet:" .. tostring(account), name, { bnet = account })
end

-- Turns map pin links in chat into offers. These have no `reply`, so the sender isn't told your answer.
local LINKED = { CHAT_MSG_PARTY = true, CHAT_MSG_PARTY_LEADER = true, CHAT_MSG_RAID = true, CHAT_MSG_RAID_LEADER = true,
	CHAT_MSG_WHISPER = true }

local function Linked(text, sender, guid)
	if Way.asleep or issecretvalue(text) or issecretvalue(sender) or not Share.On() or Shy.IsMe(sender) then return end
	local map, x, y = text:match("|Hworldmap:(%d+):(%d+):(%d+)|h")
	if not map then return end
	local name = Ambiguate(sender, "none")
	if not Known(name) then return end
	local class
	if guid and not issecretvalue(guid) and guid ~= "" then
		local _, token = GetPlayerInfoByGUID(guid)
		if token and not issecretvalue(token) then class = token end
	end
	local offer = Read(0, map, x, y, class, name, "")
	if not offer then return end
	offer.id, offer.who, offer.from, offer.link = nil, name, name, true
	offer.title = ("%s's pin"):format(name)
	Offer(offer)
end

local events = CreateFrame("Frame")
for event in pairs(LINKED) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, _, text, sender, _, _, _, _, _, _, _, _, _, guid)
	Linked(text, sender, guid)
end)
