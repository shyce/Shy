-- Shares quest progress in a party. It's shown in tooltips (Hover.lua, Tips.lua), and party members' objectives get
-- marks on the maps (P.Marks). The messages use another quest addon's format (Wire.lua), so it works with members who
-- run either addon. With that addon loaded, it does the sending and we only read.
--
-- A message is a table with ver (the sender's version), msgVer (5) and msgId:
--   1    one quest changed    quest = { id, objectives = { { id, typ, fin, ful, req }, ... } }
--                             id: the objective's creature, object or item. typ: the first letter of the objective's
--                             type (m, i, o, e ...). fin, ful, req: finished, have, need
--   2    quest removed        id
--   10   whole log, old form  rawQuestList = { [id] = quest as in 1 }
--   11   asks for a log       answered by whisper with 12, or with 10 for a sender on version 5 or older
--   12   whole log            [1] = { quest count, then for each quest: id, objective count, and for each objective:
--                             id (0 for none), typ as a byte, have, need }
--   14   one quest, as in 12  (we read these but never send them)
--
-- When you join a group we send 11 and also our log, because the members already there don't ask for it. When someone
-- else joins we send 11. Parties only, no raids. The game drops messages sent in bursts, so one goes out a second.

local ADDON, ns = ...
local T = ns.T
local L, Wire = ns.Log, ns.Wire

local P = {}
ns.Party = P

local VERSION = "6.0.0"      -- the oldest version that reads 12. A newer one would tell others to update
local BETWEEN = 1            -- seconds between two messages
local BLOCK = 200            -- about how many bytes of the log go in one message
local ASK_WAIT = 2           -- seconds after the group changes before asking
local ANSWER_WAIT = 1.5      -- seconds after being asked before answering

local members = {}           -- name -> { quests = { [id] = { complete, goals = { { have, need, done } } } } }
local sent = {}              -- quest -> its progress when last sent
local queue = {}             -- messages to send: { text, channel, target }
local parts = {}             -- unfinished messages (Wire.Receive)
local answers = {}           -- name of who asked for our log -> { at, to, older }
local roster = {}            -- full name -> unit
local lastSent, askAt, tellAll = 0, nil, false   -- askAt: when to send 11. tellAll: send our log with it
-- What P.Marks has worked out. ground is by goal ("c723", from R.GroundOf). maps holds each map's marks and where you
-- were when they were made. They're made again after MOVE yards. version goes up with every message from the group.
local made = { ground = {}, maps = {}, version = 0, MOVE = 20 }

local function Sharing()
	return T.db.party.share
end

local function Grouped()
	return Sharing() and IsInGroup() and not IsInRaid()
end

local function Channel()
	return IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and "INSTANCE_CHAT" or "PARTY"
end

-- A unit's name written as chat events write their sender: first name and surname joined.
local function FullName(unit)
	local name, surname = UnitNameUnmodified(unit)
	if issecretvalue(name) or issecretvalue(surname) or not name then return nil end
	if surname and surname ~= "" then
		return name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
	end
	return name
end

-- Sending

local function Packet(id)
	return { ver = VERSION, msgVer = Wire.VERSION, msgId = id }
end

-- The id of the objective's creature, object or item.
local function About(goal)
	local token = goal.tokens[1]
	if token and token.kind ~= "k" then return token.id end
end

local function Letter(goal)
	return (goal.type or "e"):sub(1, 1)
end

-- A quest in the form of message 1. nil for a quest with no objectives.
local function Quest(entry)
	local objectives = {}
	for index, goal in ipairs(L.Goals(entry.id)) do
		objectives[index] = { id = About(goal), typ = Letter(goal), fin = goal.finished and true or nil,
			ful = goal.have or 0, req = goal.need or 0 }
	end
	if #objectives == 0 then return nil end
	return { id = entry.id, objectives = objectives }
end

local function Progress(entry)
	local counts = {}
	for index, goal in ipairs(entry.goals or {}) do counts[index] = goal.have .. "/" .. goal.need end
	return table.concat(counts, ",")
end

local OTHER = "Questie"      -- the other quest addon's folder

local function Send(packet, channel, target)
	if C_AddOns.IsAddOnLoaded(OTHER) then return end
	for _, frame in ipairs(Wire.Frames(Wire.Encode(packet))) do
		queue[#queue + 1] = { text = frame, channel = channel, target = target }
	end
end

-- How many bytes Wire.lua packs a whole number of 0 or more into.
local function NumBytes(n)
	if n < 222 then return 1 end
	if n < 255 then return 2 end
	if n < 65530 then return 3 end
	return 5
end

-- older: send message 10 instead of 12.
local function SendLog(channel, target, older)
	local block, count, size
	local function Close()
		if not block then return end
		local packet = Packet(older and 10 or 12)
		if older then
			packet.rawQuestList = block
		else
			block[1] = count
			packet[1] = block
		end
		Send(packet, channel, target)
		block, size = nil, 0
	end
	local function QuestBytes(quest)
		if older then return 24 + 28 * #quest.objectives end
		-- One spare byte for each quest, because Wire writes bytes 237 and 238 as two.
		local bytes = NumBytes(quest.id) + 2
		for _, o in ipairs(quest.objectives) do
			bytes = bytes + NumBytes(o.id or 0) + 1 + NumBytes(o.ful) + NumBytes(o.req)
		end
		return bytes
	end
	local function Add(quest, add)
		if not block then block, count, size = older and {} or { 0 }, 0, older and 6 or 8 end
		count = count + 1
		if older then
			block[quest.id] = quest
		else
			block[#block + 1] = quest.id
			block[#block + 1] = #quest.objectives
			for _, objective in ipairs(quest.objectives) do
				block[#block + 1] = objective.id or 0
				block[#block + 1] = objective.typ:byte()
				-- This form has no `fin`: an objective is done when both numbers are equal. One without a count is sent
				-- as 0/1 or 1/1.
				local counted = objective.req > 0
				block[#block + 1] = counted and objective.ful or objective.fin and 1 or 0
				block[#block + 1] = counted and objective.req or 1
			end
		end
		size = size + add
	end
	for _, entry in ipairs(L.order) do
		local quest = Quest(entry)
		if quest then
			local add = QuestBytes(quest)
			if block and size + add > BLOCK then Close() end
			Add(quest, add)
		end
	end
	Close()
end

local function SendChanges()
	for _, entry in ipairs(L.order) do
		local now = Progress(entry)
		if sent[entry.id] ~= now then
			local first = sent[entry.id] == nil
			sent[entry.id] = now
			local quest = Quest(entry)
			if quest and (first or now ~= "") then
				local packet = Packet(1)
				packet.quest = quest
				Send(packet, Channel())
			end
		end
	end
	for id in pairs(sent) do
		if not L.entries[id] then
			sent[id] = nil
			local packet = Packet(2)
			packet.id = id
			Send(packet, Channel())
		end
	end
end

local function Remember()
	wipe(sent)
	for _, entry in ipairs(L.order) do sent[entry.id] = Progress(entry) end
end

local function Drain()
	local now = GetTime()
	if askAt and now >= askAt then
		askAt = nil
		if Grouped() then
			Send(Packet(11), Channel())
			if tellAll then
				SendLog(Channel())
				Remember()
			end
		end
		tellAll = false
	end
	for name, answer in pairs(answers) do
		if now >= answer.at then
			answers[name] = nil
			if Grouped() then SendLog("WHISPER", answer.to, answer.older) end
		end
	end
	if #queue == 0 or now - lastSent < BETWEEN then return end
	if not Grouped() then
		wipe(queue)
		return
	end
	if C_ChatInfo.InChatMessagingLockdown() then return end
	lastSent = now
	local message = table.remove(queue, 1)
	C_ChatInfo.SendAddonMessage(Wire.PREFIX, message.text, message.channel, message.target)
end

-- Receiving

local function Whole(value)
	return type(value) == "number" and value >= 0 and value == math.floor(value)
end

local function Keep(member, id, goals)
	local complete = #goals > 0
	for _, goal in ipairs(goals) do
		if not goal.done then complete = false end
	end
	member.quests[id] = { goals = goals, complete = complete }
end

local function Take(member, quest)
	if type(quest) ~= "table" or not Whole(quest.id) or type(quest.objectives) ~= "table" then return end
	local goals = {}
	for index, objective in pairs(quest.objectives) do
		if Whole(index) and type(objective) == "table" and Whole(objective.ful) and Whole(objective.req) then
			goals[index] = { have = objective.ful, need = objective.req,
				done = objective.fin == true or (objective.req > 0 and objective.ful >= objective.req),
				about = Whole(objective.id) and objective.id > 0 and objective.id or nil,
				typ = type(objective.typ) == "string" and objective.typ:sub(1, 1) or nil }
		end
	end
	-- A bad objective leaves a gap in the list. Only those before it are kept.
	local row = {}
	for index, goal in ipairs(goals) do row[index] = goal end
	Keep(member, quest.id, row)
end

-- Reads the quest at row[at], in the form of message 12. Returns the index of the next one, or nil for bad data.
local function TakeRow(member, row, at)
	local id, count = row[at], row[at + 1]
	if not Whole(id) or not Whole(count) or count > 40 then return nil end
	local goals = {}
	at = at + 2
	for index = 1, count do
		local about, letter, have, need = row[at], row[at + 1], row[at + 2], row[at + 3]
		if not Whole(have) or not Whole(need) then return nil end
		goals[index] = { have = have, need = need, done = need > 0 and have >= need,
			about = Whole(about) and about > 0 and about or nil,
			typ = Whole(letter) and letter >= 97 and letter <= 122 and string.char(letter) or nil }
		at = at + 4
	end
	Keep(member, id, goals)
	return at
end

local handlers = {
	[1] = function(member, packet) Take(member, packet.quest) end,
	[2] = function(member, packet)
		if Whole(packet.id) then member.quests[packet.id] = nil end
	end,
	[10] = function(member, packet)
		if type(packet.rawQuestList) ~= "table" then return end
		for _, quest in pairs(packet.rawQuestList) do Take(member, quest) end
	end,
	[11] = function(_, packet, name, sender)
		if answers[name] then return end
		local major = type(packet.ver) == "string" and tonumber(packet.ver:match("^(%d+)%.")) or 0
		answers[name] = { at = GetTime() + ANSWER_WAIT, to = sender, older = major <= 5 }
	end,
	[12] = function(member, packet)
		local row = packet[1]
		if type(row) ~= "table" or not Whole(row[1]) then return end
		local at = 2
		for _ = 1, math.min(row[1], 40) do
			at = TakeRow(member, row, at)
			if not at then return end
		end
	end,
	[14] = function(member, packet)
		if type(packet[1]) == "table" then TakeRow(member, packet[1], 1) end
	end,
}

-- Whether `name` is a party member other than the player. UnitIsUnit can be secret.
local function Theirs(name)
	if roster[name] then return true end
	local me = UnitIsUnit(name, "player")
	if issecretvalue(me) or me then return false end
	return UnitInParty(name) == true
end

local function OnMessage(_, _, prefix, text, channel, sender)
	if issecretvalue(prefix) or issecretvalue(text) or issecretvalue(channel) or issecretvalue(sender) then return end
	if prefix ~= Wire.PREFIX or (channel ~= "PARTY" and channel ~= "INSTANCE_CHAT" and channel ~= "WHISPER") or not Grouped() then return end
	local name = Ambiguate(sender, "none")
	if not Theirs(name) then return end
	local whole = Wire.Receive(parts, name .. channel, text)
	local packet = whole and Wire.Decode(whole)
	if not packet or type(packet.msgVer) ~= "number" or math.floor(packet.msgVer) ~= Wire.VERSION then return end
	local handler = handlers[packet.msgId]
	if not handler then return end
	local member = members[name]
	if not member then
		member = { quests = {} }
		members[name] = member
	end
	handler(member, packet, name, sender)
	P.Stale()
end

-- The group

local function Forget()
	wipe(members)
	wipe(queue)
	wipe(sent)
	wipe(parts)
	wipe(answers)
	askAt, tellAll = nil, false
	made.version = made.version + 1
end

local function ReadRoster()
	local was, had = {}, next(roster) ~= nil
	for name in pairs(roster) do was[name] = true end
	wipe(roster)
	if IsInGroup() and not IsInRaid() then
		local me = FullName("player")
		for i = 1, GetNumSubgroupMembers() do
			local unit = "party" .. i
			local name = FullName(unit)
			if name and name ~= me then roster[name] = unit end
		end
	end
	local joined = false
	for name in pairs(roster) do
		if not was[name] then joined = true end
	end
	for name in pairs(members) do
		if not roster[name] and not UnitInParty(name) then members[name] = nil end
	end
	if not next(roster) then
		Forget()
	elseif joined and Sharing() then
		-- An empty roster before this means you just joined, or reloaded.
		askAt = askAt or (GetTime() + ASK_WAIT)
		if not had then tellAll = true end
	end
	P.Stale()
end

-- Queries

-- P.On(quest, index) -> { { name, unit, complete, have, need, finished }, ... }: the members on a quest, sorted by
-- name, or nil. have and need are only there with `index`, for that objective.
local function ByName(a, b) return a.name < b.name end
function P.On(id, index)
	local out
	for name, member in pairs(members) do
		local quest = member.quests[id]
		if quest then
			local goal = index and quest.goals[index]
			out = out or {}
			out[#out + 1] = { name = name, unit = roster[name] or name, complete = quest.complete,
				have = goal and goal.have, need = goal and goal.need,
				finished = quest.complete or (goal ~= nil and goal ~= false and goal.done) or false }
		end
	end
	if out then table.sort(out, ByName) end
	return out
end

function P.Any()
	return next(members) ~= nil
end

-- Their objectives on a map

local TOKEN = { m = "c", i = "i", o = "o" }   -- a message's objective letter -> the kind in our data
local spots = {}             -- goal and map ("c723:1429") -> its spawns there: { x, y, x, y, ... }

if Shy.Memory then
	Shy.Memory.Cache("party: their objectives' ground and marks", function()
		wipe(made.ground)
		wipe(made.maps)
	end, function()
		local count = 0
		for _ in pairs(made.ground) do count = count + 1 end
		return count
	end)
end

-- Whether everything the ground was worked out from is still the same. If not, it's all cleared and this returns false.
local function Fresh()
	local R, D = ns.Route, ns.Data
	local level = L.Level()
	if made.log == L.version and made.stamp == L.stamp and made.drops == D.dropsVersion and made.forgotten == R.forgotten
		and made.level == level then
		return true
	end
	made.log, made.stamp, made.drops, made.forgotten, made.level = L.version, L.stamp, D.dropsVersion, R.forgotten, level
	wipe(made.ground)
	wipe(made.maps)
	wipe(spots)
	return false
end

local function Ground(kind, id)
	local key = kind .. id
	local kept = made.ground[key]
	if not kept then
		local lists, _, from = ns.Route.GroundOf({ kind = kind, id = id })
		kept = { lists = lists, from = from }
		made.ground[key] = kept
	end
	return kept.lists, kept.from
end

local function Spots(kind, id, map)
	local key = kind .. id .. ":" .. map
	local found = spots[key]
	if not found then
		found = {}
		for _, places in ipairs((Ground(kind, id))) do
			for _, place in ipairs(places) do
				if place.map == map and not place.dungeon then
					for i = 1, #place.points do found[#found + 1] = place.points[i] end
				end
			end
		end
		spots[key] = found
	end
	return found
end

local function Named(kind, id)
	local thing = kind == "i" and ns.Data.Item(id) or ns.Data.Thing(kind == "c" and "n" or "o", id)
	return thing and thing.name or nil
end

local EMPTY = {}
local markSeen = {}
local function ByKey(a, b) return a.stop.key < b.stop.key end
local function OnMap(lists, map)
	for _, places in ipairs(lists) do
		for _, place in ipairs(places) do
			if place.map == map then return true end
		end
	end
	return false
end

-- One mark for each unfinished objective of a member's quest that you don't have yourself. Members on the same
-- objective share it. On the map you're on, it's where our route would send you (R.BestOf). On other maps it's a spawn.
-- Each is { stop, x, y, kind } as Pins.lua's marks, x and y from 0 to 1, with stop.party = { index, what }.
--
-- The list is reused until something changes, because the maps ask at every step and choosing a spot is slow.
function P.Marks(map)
	if not map or not Grouped() or not next(members) then return EMPTY end
	local W, D = ns.World, ns.Data
	local fresh = Fresh()
	local kept = made.maps[map]
	if fresh and kept and kept.version == made.version and kept.zone == W.map and kept.north and W.north
		and (kept.north - W.north) ^ 2 + (kept.west - W.west) ^ 2 < made.MOVE ^ 2 then
		return kept.out
	end
	local out = {}
	made.maps[map] = { version = made.version, zone = W.map, north = W.north, west = W.west, out = out }
	local onMap = W.map == map and W.x ~= nil and W.y ~= nil
	local px, py
	if onMap then px, py = W.x / 10000, W.y / 10000 end
	wipe(markSeen)
	for _, member in pairs(members) do
		for id, quest in pairs(member.quests) do
			if not quest.complete and not L.Has(id) then
				for index, goal in ipairs(quest.goals) do
					local kind = TOKEN[goal.typ or ""]
					if not goal.done and goal.about and kind then
						local key = id .. ":" .. index
						if not markSeen[key] then
							markSeen[key] = true
							local lists, from = Ground(kind, goal.about)
							if OnMap(lists, map) then
								local spot = onMap and ns.Route.BestOf(lists, from, "party" .. key, (goal.need or 1) - (goal.have or 0))
								local x, y
								if spot and spot.map == map then
									x, y = spot.x, spot.y
								else
									local points, least = Spots(kind, goal.about, map), nil
									for i = 1, #points, 2 do
										local far = px and ((points[i] / 10000 - px) ^ 2 + (points[i + 1] / 10000 - py) ^ 2) or i
										if not least or far < least then x, y, least = points[i], points[i + 1], far end
									end
								end
								if x then
									local data = D.Quest(id)
									local stop = { kind = "goal", map = map, x = x, y = y, yards = W.Distance(map, x, y),
										tone = kind == "c" and "kill" or kind == "o" and "gather" or ns.ItemKind(goal.about),
										key = "party" .. key, party = { index = index, what = Named(kind, goal.about) },
										actions = { { kind = "goal", id = id, level = data and data.level or 0,
											title = data and data.name or C_QuestLog.GetTitleForQuestID(id) or "A quest" } } }
									stop.continent, stop.north, stop.west = W.ToWorld(map, x, y)
									out[#out + 1] = { stop = stop, x = x / 10000, y = y / 10000, kind = "goal" }
								end
							end
						end
					end
				end
			end
		end
	end
	-- pairs() has no fixed order, and marks that trade places would flicker.
	if #out > 1 then table.sort(out, ByKey) end
	return out
end

-- Most messages don't change any mark. So the marks' objectives and what's left of them are put into one text
-- (MarksText), and the maps are only redrawn when it changed.
local drawn = { stale = false, at = 0, text = "" }
local DRAW_GAP = 2           -- seconds between redraws at least

function P.Stale()
	drawn.stale = true
	made.version = made.version + 1
end

-- A number that changes whenever the group's progress may have.
function P.Version() return made.version end

local function MarksText()
	if not Grouped() then return "" end
	local out = {}
	for _, member in pairs(members) do
		for id, quest in pairs(member.quests) do
			if not quest.complete and not L.Has(id) then
				for index, goal in ipairs(quest.goals) do
					if not goal.done and goal.about and TOKEN[goal.typ or ""] then
						out[#out + 1] = ("%d:%d:%d:%s:%d"):format(id, index, goal.about, goal.typ, (goal.need or 1) - (goal.have or 0))
					end
				end
			end
		end
	end
	table.sort(out)
	return table.concat(out, " ")
end

local redrawing = false
local function FlushPins()
	redrawing = false
	if T.db.goals and ns.ApplyPins then ns.ApplyPins() end
end
local function Redraw()
	if not drawn.stale or GetTime() - drawn.at < DRAW_GAP then return end
	drawn.stale = false
	local text = MarksText()
	if text == drawn.text then return end
	drawn.text, drawn.at = text, GetTime()
	if T.db.goals and ns.ApplyPins and not redrawing then
		redrawing = true
		C_Timer.After(0, FlushPins)
	end
end

-- "Clara 3/8" or "Clara done", with the name in its class color.
function P.Text(who)
	local color
	local _, class = UnitClass(who.unit)
	if class and not issecretvalue(class) then color = Shy.ClassColor(class) end
	local name = who.name:match("^[^%s%-]+") or who.name
	if color then name = ("|cff%02x%02x%02x%s|r"):format(math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5), math.floor(color.b * 255 + 0.5), name) end
	if who.finished then return name .. " done" end
	if who.have and who.need and who.need > 0 then return ("%s %d/%d"):format(name, who.have, who.need) end
	return name
end

ns.Tips.AddUnder(function(tip, id, index, indent)
	local others = P.On(id, index)
	if not others then return end
	local texts = {}
	for i, who in ipairs(others) do texts[i] = P.Text(who) end
	ns.Tips.Line(tip, table.concat(texts, ", "), Shy.UI.colors.dim, indent)
end)

local shared = true          -- whether sharing was on when the settings were last applied

function ns.ApplyParty()
	local on = Sharing()
	if not on then
		Forget()
		-- Clears drawn.text. If it still had their old marks, the same marks wouldn't be drawn after switching back on.
		P.Stale()
	elseif not shared and next(roster) then
		-- Switched on while in a group: do what joining one does.
		askAt, tellAll = GetTime() + ASK_WAIT, true
	end
	shared = on
end

Shy:On("SHY_LOGIN", function()
	C_ChatInfo.RegisterAddonMessagePrefix(Wire.PREFIX)
	local events = CreateFrame("Frame")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(events)
	events:SetScript("OnEvent", ReadRoster)
	local messages = CreateFrame("Frame")
	messages:RegisterEvent("CHAT_MSG_ADDON")
	messages:SetScript("OnEvent", OnMessage)
	ns.OnApply(ns.ApplyParty)
	ns.OnRoute(function(rebuilt)
		if rebuilt and Grouped() and next(roster) and not tellAll then SendChanges() end
		if askAt or queue[1] or next(answers) then Drain() end
		if drawn.stale then Redraw() end
	end)
end)
