-- Friends and guild members on the map.
--
-- The game only gives positions for your group. For everyone else, copies of ShyMaps send each other their
-- player's position, and only while somebody has a map open. Older copies are still in use, so the format of
-- these messages can't change. Fields are split by tabs:
--
--   look [hold]           asks for your position for `hold` seconds (LOOKED if missing)
--   done                  stop sending it
--   at c n w m [keep]     continent c, north n and west w in yards, map m; good for `keep` seconds (STALE if missing)
--   away [keep]           no map position, in a dungeon for example (`keep` only on the guild channel)
--   no                    this friend uses ShyMaps but doesn't share
--   watch [hold]          guild channel: like look, from a copy that reads positions on the guild channel
--   off                   guild channel: stopped sharing with the guild
--
-- Friends are asked by whisper, or through their game account on Battle.net, and answer by whisper. One who never
-- answers is asked less and less often.
-- The guild is asked once on its channel, and each member who shares answers there once for everybody. The more
-- members share, the longer each waits between messages, so a big guild stays under CAST.RATE a second in all.
--
-- The game drops addon messages that are sent too fast or during a lockdown. Drain() reads the result of each send,
-- repeats what was dropped and adjusts the rate. Asked() only counts messages that went out, so silence from a
-- friend really is silence.
--
-- Data flow: ReadWow/ReadBN/ReadGuild (one per list, only when it changed) -> Join (one entry per person, `online`)
-- -> Plan (who is drawn where) -> Lay (places the pins). A pan or zoom only runs Lay.
--
-- On the map:
--   a bright dot      a position from their copy, fading out before it expires
--   a dim dot         no position: the middle of the zone the friends list gives
--   a badge           guild members without a position, counted per zone (all of them past CROWD)
--   a dot at the rim  somebody outside the view, with an arrow toward them
-- The dots come from ns.Person (Units.lua). Your group's dots use this file's tooltip and menu.

local ADDON, ns = ...
local T, View = ns.T, ns.View
local UI = Shy.UI
local C = UI.colors

local Friends = {}
ns.Friends = Friends

-- Times in seconds.
local ASK = 20              -- minimum between asks
local LOOKED = 45           -- how long an ask lasts, if it doesn't say longer
local HOLD_MOST = 600       -- maximum for that
local SAY = 2               -- between answers while moving
local STILL = 12            -- and while standing
local MOVED = 3             -- yards that count as moving
local STALE = 30            -- how long a position lasts, if the message doesn't say longer
local KEEP_MOST = 600       -- maximum for that
local FADE = 10             -- the dot fades over this much at the end
local QUIET = 300           -- pause for a friend who never answered; doubles after each further ask
local QUIET_MOST = 3600     -- maximum for that
local FRESH = 60            -- between requests to the server for the friends list
local SOON = 5              -- the same, when somebody not on the list asks
local PACE = 0.25           -- between beats
local SEND = {
	RATE = 0.8,             -- messages a second at first (the game allows about one per prefix)
	MOST = 3,               -- maximum rate
	STEP = 0.2,             -- the rate grows by this
	CLEAN = 6,              -- after this many sends in a row that weren't dropped
	BACK = 0.6,             -- after a drop, the rate is capped at this share of what it was
	HELD = 300,             -- for this long
	BURST = 6,              -- most at once (the game allows ten; the rest is for the other Shy addons)
	WAIT = 1.5,             -- pause after a drop
	IDLE = 2,               -- between beats while the map is open and nothing is going on
}
-- Sending your position to the guild
local CAST = {
	SAY = 3,                -- minimum between two while moving
	STILL = 20,             -- and while standing
	RATE = 8,               -- positions a second for the whole guild
	HEART = 3,              -- standing, the wait is this many times the moving one
	KEEP = 2.5,             -- a position lasts this many times the longest wait, so a lost message doesn't end it
	SPREAD = 10,            -- the first is sent at a random moment within this
	COUNT = 5,              -- between counts of who else is sending
}
local GUILD_READ = 5        -- minimum between reads of the guild's members
local RIM_MOST = 16         -- most dots at the rim
local CROWD = 24            -- more guild members than this on a continent's map are shown as badges
local BADGE_ROWS = 20       -- most names in a badge's tooltip
local SILENT = 6            -- with no answer this long after a second ask, a friend's copy counts as silent
local GUILD = "\1guild"     -- `to` in the queue for the guild channel (\1 can't be in a name)
local DOT = ns.Person.DOT
local BADGE = 18

local DIM = 0.55            -- alpha without a position
local WAITING = 0.8         -- alpha at the rim, multiplied with the other
local RIM_IN = 24           -- distance from the edge to a dot at the rim
local CARET = 10            -- size of the arrow on it

local online = {}           -- name -> { name, tell (name to whisper), bnet (game account id), account (Battle.net name),
                            --   bnetAccount (its id), guid, class, className, level, area, afk, dnd, note,
                            --   friend (on a friends list), guild (in your guild) }
local byAccount = {}        -- Battle.net game account id -> name
local lookers = {}          -- name -> until when to whisper them our position
local places = {}           -- name -> { c, n, w, map, at (when it came), keep, guild (came on the guild channel) }
local asked = {}            -- name -> { at (last ask that went out), count (asks since their last message), quiet (their
                            --   pause), says ("at", "away" or "no"; nil: never heard from) }
local able = {}             -- name -> their copy reads positions on the guild channel (it sent "watch")
local pending = {}          -- name or game account id -> when somebody not on the lists yet asked
local queue = {}            -- waiting to be sent: { text, to, kind ("look", "watch", "done", "place") }
local budget = { room = SEND.BURST, at = 0, wait = 0, dropped = 0, lost = 0, pool = {} }   -- how many can go now
local pace = { rate = SEND.RATE, clean = 0, cap = SEND.MOST, capUntil = 0, ticker = nil }   -- how fast (Drain)
local cast = {
	watched = 0,            -- until when somebody in the guild is looking
	on = false,
	at = 0, next = 0,       -- last sent, and the earliest the first can go
	heard = {},             -- name -> until when their position on the guild channel lasts
	sharers = 0, most = 0,  -- how many of those now, and the last count above 0
	counted = 0,
}
local ask = { every = ASK, known = {}, others = {} }   -- every: seconds between asks, more with many friends
local roster = {
	dirty = true,           -- a friends list changed
	wowDirty = true,        -- the game's friends list did
	bnDirty = true,         -- the Battle.net one did, and has to be read whole
	guildDirty = true,
	wow = {}, nw = 0,       -- records of the last read, and how many are in use
	bnet = {}, nb = 0,
	guildAt = -math.huge,   -- last read of the guild
	at = -math.huge,        -- last read of any list
	read = 0,               -- counts reads, so Roster knows which entries are out of date
	READ = 1,               -- minimum seconds between reads
	bn = {},                -- index of each Battle.net friend that changed, for UpdateBN
	byIndex = {},           -- Battle.net list index -> name (false: not in this game)
	bnetByIndex = {},       -- the same index -> index in roster.bnet (false: not in this game)
}
local plan = {              -- what Plan worked out for Lay
	dirty = true, expires = math.huge, laid = false, nextFade = math.huge,
	people = {}, n = 0,     -- { name, e, at (nil once expired), friend, x, y, r, g, b, rank, zone }
	badges = {}, nb = 0,    -- { zone, title, names, x, y }
	zones = {}, zonePool = {},
	stood = {},             -- name -> pin
	free = {},              -- unused pins
	out = {},               -- people outside the view
	gen = 0, scale = nil,
}
local wanted = 0            -- until when another addon wants positions (Friends.List)
local looking = false       -- were we asking at the last beat
local pins = {}
local last = { at = 0 }     -- our last whispered position
local askedAt, freshAt = 0, -FRESH
local followed              -- name of the friend the waypoint arrow follows
local set                   -- the waypoint we set for them: { map, x, y }
local rims = {}
local badges = {}
local ticker
local Wake, Follow, Guild

-- The friends list and a whisper's sender can write a name differently. This gives both the same key.
-- Don't split names: a surname is part of the name here.
local function Short(name)
	if not name or issecretvalue(name) then return nil end
	return Ambiguate(name, "none")
end

local function Plain(value)
	if value == nil or issecretvalue(value) then return nil end
	return value
end

local function Given(value)
	if issecretvalue(value) or type(value) ~= "table" then return nil end
	return value
end

local CLASSES = {}
for _, c in ipairs(Shy.Classes()) do CLASSES[c.name] = c.class end

-- The lists

-- Somebody's entry in `online`. The first call in each read clears its fields; the table is reused.
local ENTRY = { "friend", "guild", "tell", "guid", "level", "className", "class", "area", "note", "afk", "dnd", "bnet",
	"account", "bnetAccount" }
local function Entry(name)
	local e = online[name]
	if not e then
		e = { name = name }
		online[name] = e
	end
	if e.read ~= roster.read then
		e.read = roster.read
		for i = 1, #ENTRY do e[ENTRY[i]] = nil end
	end
	return e
end

-- Answers those who asked before they were on the lists.
local function Pending()
	local now = GetTime()
	for who, at in pairs(pending) do
		local name = type(who) == "number" and byAccount[who] or who
		if now - at > LOOKED then
			pending[who] = nil
		elseif name and online[name] then
			pending[who] = nil
			Friends.Heard("look", name, "WHISPER")
		end
	end
end

-- Guild members in the game now, without you: { id, full, name, level, zone, note, class, className }
local guildmates = {}
-- C_Club.GetMemberInfo makes a table per call, and a guild can have a thousand members. So ReadGuild reads as
-- few as it can: only those whose presence changed, else only those online, and all of them on the first read,
-- when somebody joins or leaves, and every SWEEP seconds.
local guild = {
	club = nil, ids = nil,   -- club id and member ids (ids nil: read them all again)
	on = {},                 -- id -> true: online
	byId = {},               -- id -> index in guildmates
	dirtyIds = {},           -- id -> true (came online) or false (left)
	fullDirty = false,       -- read everyone online again
	at = -math.huge,         -- last read of all members
	SWEEP = 300,
	classes = {},            -- classID -> class info, or false
}
function guild.Shows(presence)
	local P = Enum.ClubMemberPresence
	return presence ~= nil and presence ~= P.Offline and presence ~= P.Unknown and presence ~= P.OnlineMobile
end
function guild.Class(classID)
	local class = guild.classes[classID]
	if class == nil then
		class = C_CreatureInfo.GetClassInfo(classID) or false
		guild.classes[classID] = class
	end
	return class or nil
end
local function FillGuildMate(m, id, info, full)
	local classID = Plain(info.classID)
	local class = classID and guild.Class(classID)
	m.id = id
	if m.full ~= full then m.full, m.name = full, Short(full) end
	m.level, m.zone, m.note = Plain(info.level), Plain(info.zone), Plain(info.memberNote)
	m.class, m.className = class and class.classFile, class and class.className
end
local function DropGuildMate(id)
	local idx = guild.byId[id]
	if not idx then return end
	local lastIdx = #guildmates
	guild.byId[id] = nil
	if idx < lastIdx then
		local moved = guildmates[lastIdx]
		guildmates[idx] = moved
		if moved.id ~= nil then guild.byId[moved.id] = idx end
	end
	guildmates[lastIdx] = nil
end
local function ReadGuild()
	if not (T.db.guild and IsInGuild()) then
		wipe(guildmates)
		wipe(guild.byId)
		wipe(guild.dirtyIds)
		guild.ids, guild.fullDirty = nil, false
		return
	end
	local club = Plain(C_Club.GetGuildClubId())
	if not club then return end
	local now = GetTime()
	local sweep = club ~= guild.club or not guild.ids or now - guild.at >= guild.SWEEP
	if not sweep and not guild.fullDirty and next(guild.dirtyIds) ~= nil then
		for id, came in pairs(guild.dirtyIds) do
			guild.dirtyIds[id] = nil
			if not came then
				DropGuildMate(id)
			else
				local info = Given(C_Club.GetMemberInfo(club, id))
				local full = info and Plain(info.name)
				local presence = info and Plain(info.presence)
				if info then guild.on[id] = guild.Shows(presence) or nil end
				if type(full) == "string" and full ~= "" and info.isSelf ~= true and guild.Shows(presence) then
					local idx = guild.byId[id]
					local m = idx and guildmates[idx]
					if not m then
						idx = #guildmates + 1
						m = {}
						guildmates[idx] = m
						guild.byId[id] = idx
					end
					FillGuildMate(m, id, info, full)
				else
					DropGuildMate(id)
				end
			end
		end
		return
	end
	if sweep then
		local ids = Given(C_Club.GetClubMembers(club))
		if not ids then return end
		guild.club, guild.ids, guild.at = club, ids, now
		wipe(guild.on)
	end
	wipe(guild.byId)
	wipe(guild.dirtyIds)
	guild.fullDirty = false
	local n = 0
	for i = 1, #guild.ids do
		local id = guild.ids[i]
		local info = (sweep or guild.on[id]) and Given(C_Club.GetMemberInfo(club, id))
		local full = info and Plain(info.name)
		local presence = info and Plain(info.presence)
		if info then guild.on[id] = guild.Shows(presence) or nil end
		if type(full) == "string" and full ~= "" and info.isSelf ~= true and guild.Shows(presence) then
			n = n + 1
			local m = guildmates[n]
			if not m then
				m = {}
				guildmates[n] = m
			end
			FillGuildMate(m, id, info, full)
			guild.byId[id] = n
		end
	end
	for i = #guildmates, n + 1, -1 do guildmates[i] = nil end
end

Guild = function()
	for _, m in ipairs(guildmates) do
		if m.name then
			local e = Entry(m.name)
			e.guild = true
			e.tell = e.tell or m.full
			e.level, e.class, e.className = e.level or m.level, e.class or m.class, e.className or m.className
			if not e.area or e.area == "" then e.area = m.zone end
			e.note = e.note or m.note
		end
	end
end

-- The game account a Battle.net friend is playing this game on. The list's first one can be for another game,
-- so all of theirs are checked.
local function Ours(game)
	return game ~= nil and game.isOnline and game.clientProgram == BNET_CLIENT_WOW and game.wowProjectID == WOW_PROJECT_ID
		and game.isInCurrentRegion and game.gameAccountID ~= nil
end
local function GameAccount(i, account)
	if Ours(account.gameAccountInfo) then return account.gameAccountInfo end
	for j = 1, C_BattleNet.GetFriendNumGameAccounts(i) or 0 do
		local game = C_BattleNet.GetFriendGameAccountInfo(i, j)
		if Ours(game) then return game end
	end
	return nil
end

local function Record(list, n)
	local r = list[n]
	if not r then
		r = {}
		list[n] = r
	end
	return r
end

local function ReadWow()
	local n = 0
	for i = 1, C_FriendList.GetNumFriends() or 0 do
		local info = C_FriendList.GetFriendInfoByIndex(i)
		local name = info and info.connected and Short(info.name)
		if name then
			n = n + 1
			local r = Record(roster.wow, n)
			r.name, r.tell, r.guid, r.level = name, info.name, Plain(info.guid), Plain(info.level)
			r.className, r.area, r.note = Plain(info.className), Plain(info.area), Plain(info.notes)
			r.afk, r.dnd = Plain(info.afk) == true, Plain(info.dnd) == true
			r.class = r.className and CLASSES[r.className]
		end
	end
	roster.nw = n
end

local function FillBN(r, account, game, name)
	r.name, r.bnet, r.account = name, game.gameAccountID, Plain(account.accountName)
	r.bnetAccount = Plain(account.bnetAccountID)
	r.guid, r.level = Plain(game.playerGuid), Plain(game.characterLevel)
	r.className, r.class, r.area = Plain(game.className), Plain(game.classFilename), Plain(game.areaName)
	r.note = Plain(account.note)
	r.afk = Plain(account.isAFK) == true or Plain(game.isGameAFK) == true
	r.dnd = Plain(account.isDND) == true or Plain(game.isGameBusy) == true
end
local function ReadBN()
	wipe(byAccount)
	wipe(roster.bn)
	wipe(roster.byIndex)
	wipe(roster.bnetByIndex)
	local n = 0
	if C_BattleNet.IsBattleNetFriendsListEnabled() and BNConnected() then
		for i = 1, BNGetNumFriends() or 0 do
			local account = C_BattleNet.GetFriendAccountInfo(i)
			local game = account and GameAccount(i, account)
			local name = game and Short(game.characterName)
			roster.byIndex[i] = name or false
			if name then
				n = n + 1
				local r = Record(roster.bnet, n)
				FillBN(r, account, game, name)
				r.bnIndex = i
				roster.bnetByIndex[i] = n
				byAccount[game.gameAccountID] = name
			else
				roster.bnetByIndex[i] = false
			end
		end
	end
	roster.nb = n
end

-- Merges the last read of each list into `online`. The friends list wins, then Battle.net, then the guild.
local function Join()
	roster.read = roster.read + 1
	for i = 1, roster.nw do
		local r = roster.wow[i]
		local e = Entry(r.name)
		e.friend = true
		e.tell, e.guid, e.level = r.tell, r.guid, r.level
		e.className, e.area, e.note = r.className, r.area, r.note
		e.afk, e.dnd, e.class = r.afk, r.dnd, r.class
	end
	for i = 1, roster.nb do
		local r = roster.bnet[i]
		local e = Entry(r.name)
		e.friend = true
		e.bnet, e.account, e.bnetAccount = r.bnet, r.account, r.bnetAccount
		e.guid = e.guid or r.guid
		e.level = e.level or r.level
		e.className = e.className or r.className
		e.class = e.class or r.class
		e.area = e.area or r.area
		e.note = e.note or r.note
		e.afk = e.afk or r.afk
		e.dnd = e.dnd or r.dnd
	end
	Guild()
end

-- Whether the guild has to be read again. In flight, a read of everyone online waits until you land.
function guild.Due(now)
	if not roster.guildDirty or now - roster.guildAt < GUILD_READ then return false end
	return not (UnitOnTaxi("player") == true and guild.ids and guild.fullDirty and next(guild.dirtyIds) == nil)
end

-- Reads the lists that changed. force: all of them, now.
local function Roster(force)
	local now = GetTime()
	roster.dirty, roster.at = false, now
	if force or roster.wowDirty then
		roster.wowDirty = false
		ReadWow()
	end
	if force or roster.bnDirty then
		roster.bnDirty = false
		ReadBN()
	end
	if force or guild.Due(now) then
		roster.guildDirty, roster.guildAt = false, now
		ReadGuild()
	end
	Join()
	for name, e in pairs(online) do
		if e.read ~= roster.read then online[name] = nil end
	end
	-- Forget what we knew of those who left, so they're asked again when they come back.
	for name in pairs(asked) do
		if not online[name] then asked[name] = nil end
	end
	for name in pairs(places) do
		if not online[name] then places[name] = nil end
	end
	plan.dirty = true
	Pending()
end

-- which: "wowDirty" or "bnDirty"
local function Owe(which)
	roster[which] = true
	roster.dirty = true
end

-- Updates the record of one Battle.net friend by their list index. Returns true if it changed. An index we haven't
-- seen marks the whole list to be read.
local function UpdateBN(i)
	if roster.byIndex[i] == nil then
		Owe("bnDirty")
		return false
	end
	local account = C_BattleNet.GetFriendAccountInfo(i)
	local game = account and GameAccount(i, account)
	local name = game and Short(game.characterName)
	local prev = roster.byIndex[i]
	if not prev and not name then return false end
	local slot = roster.bnetByIndex[i]
	if slot and roster.bnet[slot] and roster.bnet[slot].bnet then
		byAccount[roster.bnet[slot].bnet] = nil
	end
	roster.byIndex[i] = name or false
	if name then
		local r
		if slot then
			r = roster.bnet[slot]
		else
			roster.nb = roster.nb + 1
			slot = roster.nb
			r = Record(roster.bnet, slot)
			roster.bnetByIndex[i] = slot
		end
		FillBN(r, account, game, name)
		r.bnIndex = i
		byAccount[game.gameAccountID] = name
	elseif slot then
		-- They left: the last record takes their slot.
		local lastSlot = roster.nb
		roster.bnetByIndex[i] = false
		if slot < lastSlot then
			local moved = roster.bnet[lastSlot]
			roster.bnet[slot], roster.bnet[lastSlot] = moved, roster.bnet[slot]
			if moved.bnIndex then roster.bnetByIndex[moved.bnIndex] = slot end
		end
		roster.nb = lastSlot - 1
	end
	return true
end

-- Brings `online` up to date, reading at most once every READ seconds.
local function Current()
	local bnUpdated = false
	if not roster.bnDirty and next(roster.bn) and BNConnected() then
		for i in pairs(roster.bn) do
			if UpdateBN(i) then bnUpdated = true end
			if roster.bnDirty then break end
		end
		wipe(roster.bn)
	end
	local now = GetTime()
	if (roster.dirty or guild.Due(now)) and now - roster.at >= roster.READ then
		Roster()
	elseif bnUpdated then
		roster.dirty = true
		if now - roster.at >= roster.READ then Roster() end
	end
end

-- Asks the server for the lists. The game only does this itself when its friends window opens.
local function Fresh(soon)
	local now = GetTime()
	if now - freshAt < (soon and SOON or FRESH) then return end
	freshAt = now
	C_FriendList.ShowFriends()
	if T.db.guild and IsInGuild() then C_GuildInfo.GuildRoster() end
end

-- Messages

-- The queue holds one message of each kind per person. A newer one replaces it, and "look" and "done" cancel
-- each other.
local OPPOSITE = { look = "done", done = "look" }
local function RecycleItem(item)
	item.text, item.to, item.kind = nil, nil, nil
	budget.pool[#budget.pool + 1] = item
end
local function Send(text, to, kind)
	local at
	for i = #queue, 1, -1 do
		local item = queue[i]
		if item.to == to then
			if item.kind == kind then
				at = item
			elseif item.kind == OPPOSITE[kind] then
				table.remove(queue, i)
				RecycleItem(item)
			end
		end
	end
	if at then
		at.text = text
	else
		local item = table.remove(budget.pool) or {}
		item.text, item.to, item.kind = text, to, kind
		queue[#queue + 1] = item
	end
end

local function Unsay(to, kind)
	for i = #queue, 1, -1 do
		if queue[i].to == to and queue[i].kind == kind then
			local item = table.remove(queue, i)
			RecycleItem(item)
		end
	end
end

-- Counts an ask that went out. From the third without any answer, their pause doubles each time.
local function Asked(name, now)
	local a = asked[name]
	if not a then
		a = { count = 0 }
		asked[name] = a
	end
	a.at, a.count = now, (a.says and 0 or a.count) + 1
	if not a.says and a.count > 2 then a.quiet = math.min(QUIET_MOST, (a.quiet or QUIET) * 2) end
end

-- Index of the next message to send: asks first, then your position to the guild, then to single friends.
local function Next()
	local guild, place
	for i, item in ipairs(queue) do
		if item.kind ~= "place" then return i end
		if item.to == GUILD then guild = guild or i else place = place or i end
	end
	return guild or place
end

-- Sends as much of the queue as the rate allows. Shy.CommSaid tells what the game did with each message:
-- "later" (dropped for now: goes back to the front), "lost" (can't be delivered) or sent.
local function Drain()
	local now = GetTime()
	budget.room = math.min(SEND.BURST, budget.room + (now - budget.at) * pace.rate)
	budget.at = now
	if now < budget.wait then return end
	while budget.room >= 1 do
		local index = Next()
		if not index then return end
		local item = table.remove(queue, index)
		local friend = online[item.to]
		local result, tried
		if item.to == GUILD then
			result, tried = T:SendComm(item.text, "GUILD"), true
		elseif friend and friend.bnet then
			result, tried = T:SendBNComm(item.text, friend.bnet), true
		elseif friend and friend.tell then
			result, tried = T:SendComm(item.text, "WHISPER", friend.tell), true
		end
		if tried then
			local said, why = Shy.CommSaid(result)
			if said == "later" then
				table.insert(queue, 1, item)
				budget.room, budget.wait, budget.dropped = 0, now + SEND.WAIT, budget.dropped + 1
				if why == "fast" then
					-- We sent too fast: start over, and stay below this rate for a while.
					pace.cap, pace.capUntil = math.max(SEND.RATE, pace.rate * SEND.BACK), now + SEND.HELD
					pace.rate, pace.clean = SEND.RATE, 0
				end
				return
			end
			budget.room = budget.room - 1
			if said == "lost" then
				budget.lost = budget.lost + 1
			else
				pace.clean = pace.clean + 1
				if pace.clean >= SEND.CLEAN and #queue > 0 then
					pace.clean = 0
					pace.rate = math.min(now < pace.capUntil and pace.cap or SEND.MOST, pace.rate + SEND.STEP)
				end
				if item.kind == "look" and item.to ~= GUILD then Asked(item.to, now) end
			end
		end
		RecycleItem(item)
	end
end

-- Your position: continent, north, west (yards) and map id. Nil inside dungeons. The map id alone can be nil too.
local function Here()
	local continent, n, w = Shy.Here(true)
	if not continent then return nil end
	return continent, n, w, (Shy.HereOn())
end

-- The same for a message, which can't go without the map id.
local function HereToSend()
	local continent, n, w, map = Here()
	if not map then return nil end
	return continent, n, w, map
end

-- Whether you share your position with them.
local function Answered(name)
	local e = online[name]
	return e ~= nil and ((e.friend and T.db.share) or (e.guild and T.db.shareGuild)) == true
end

-- Whether they get your position from the guild channel, so don't need a whisper.
local function Covered(name)
	return able[name] == true and T.db.shareGuild == true and IsInGuild() == true
end

local function Clamp(value, least, most)
	return math.max(least, math.min(most, value))
end

-- Whispers your position to those looking. With many of them each hears less often, so `keep` grows with the count.
-- force: even if it was sent just now.
local function Answer(force)
	local now, count = GetTime(), 0
	for name, until_ in pairs(lookers) do
		if until_ < now or not Answered(name) or Covered(name) then lookers[name] = nil else count = count + 1 end
	end
	if count == 0 then return end
	local c, n, w, map = HereToSend()
	local moved = c and (c ~= last.c or math.abs(n - last.n) + math.abs(w - last.w) > MOVED)
	local due = now - last.at >= (moved and SAY or STILL)
	if not (force or due) then return end
	local keep = math.ceil(Clamp(CAST.KEEP * math.max(STILL, count / pace.rate), STALE, KEEP_MOST))
	local text = c and ("at\t%d\t%.1f\t%.1f\t%d\t%d"):format(c, n, w, map, keep) or "away"
	if not force and text == last.text and now - last.at < STILL then return end
	last.c, last.n, last.w, last.at, last.text = c, n, w, now, text
	for name in pairs(lookers) do Send(text, name, "place") end
end

-- Counts who else is sending their position to the guild.
local function Count(now)
	local sharers = 0
	for name, till in pairs(cast.heard) do
		if till > now then sharers = sharers + 1 else cast.heard[name] = nil end
	end
	cast.sharers, cast.counted = sharers, now
	if sharers > 0 then cast.most = sharers end
end

-- Seconds between two of your positions while moving: your share of the guild's CAST.RATE.
local function Gap()
	return math.max(CAST.SAY, (cast.sharers + 1) / CAST.RATE)
end

-- Sends your position to the guild while somebody there is looking. The first waits a random moment, so that
-- the whole guild doesn't answer at once. cast.moving allows one more right after you stop.
local function Cast()
	local now = GetTime()
	if not (T.db.shareGuild == true and IsInGuild() and now < cast.watched) then
		cast.on = false
		return
	end
	if now - cast.counted >= CAST.COUNT then Count(now) end
	if not cast.on then
		cast.on, cast.c, cast.moving = true, nil, true
		cast.next = now + math.random() * math.min(CAST.SPREAD, (math.max(cast.sharers, cast.most) + 1) / CAST.RATE)
	end
	if now < cast.next then return end
	local c, n, w, map = HereToSend()
	local moved = c ~= cast.c or (c ~= nil and math.abs(n - cast.north) + math.abs(w - cast.west) > MOVED)
	local gap = Gap()
	local heart = math.max(CAST.STILL, gap * CAST.HEART)
	if now - cast.at < ((moved or cast.moving) and gap or heart) then return end
	local keep = math.ceil(Clamp(CAST.KEEP * heart, STALE, KEEP_MOST))
	local text = c and ("at\t%d\t%.1f\t%.1f\t%d\t%d"):format(c, n, w, map, keep) or ("away\t%d"):format(keep)
	cast.c, cast.north, cast.west, cast.at, cast.moving, cast.text = c, n, w, now, moved, text
	Send(text, GUILD, "place")
end

-- Asks every online friend and the guild, or only the friend named `only`. Friends whose copy has answered before
-- are asked first. With many of them the asks are further apart and last longer.
local function Ask(only)
	local now = GetTime()
	if not only then askedAt = now end
	local watch = not only and T.db.guild == true and IsInGuild() == true and #guildmates > 0
	local known, others = ask.known, ask.others
	local nk, no = 0, 0
	for name, e in pairs(online) do
		if only == name or (not only and e.friend and T.db.friends) then
			local a, at = asked[name], places[name]
			local quiet = a and not a.says and a.count >= 2 and now - a.at < (a.quiet or QUIET)
			-- Their position already comes on the guild channel, and "watch" keeps it coming.
			local covered = watch and only ~= name and at ~= nil and at.guild == true and now - at.at < (at.keep or STALE)
			if not quiet and not covered then
				if a and a.says then
					nk = nk + 1
					known[nk] = name
				else
					no = no + 1
					others[no] = name
				end
			end
		end
	end
	for i = nk + 1, #known do known[i] = nil end
	for i = no + 1, #others do others[i] = nil end
	if not only then ask.every = math.max(ASK, nk / (pace.rate * 0.5)) end
	local hold = math.ceil(Clamp(ask.every * 2 + 5, LOOKED, HOLD_MOST))
	-- "look" is for older copies, which don't know "watch".
	if watch then
		Send("watch\t" .. hold, GUILD, "watch")
		Send("look", GUILD, "look")
	end
	if nk > 1 then table.sort(known) end
	if no > 1 then table.sort(others) end
	local text = hold > LOOKED and ("look\t" .. hold) or "look"
	for i = 1, nk do Send(text, known[i], "look") end
	for i = 1, no do Send(text, others[i], "look") end
end

local function Done()
	for name, a in pairs(asked) do
		local at = places[name]
		if a.says and online[name] and name ~= followed and not (at and at.guild) then Send("done", name, "done") end
	end
end

-- Stores what somebody's copy sent. kind: "at", "away", "no" or "off". guild: it came on the guild channel.
local function Said(name, kind, c, n, w, m, keep, guild)
	local now = GetTime()
	local a = asked[name]
	if not a then
		a = { count = 0, at = now }
		asked[name] = a
	end
	if kind == "off" then kind = "no" end
	a.says, a.count, a.quiet = kind, 0, nil
	c, n, w = tonumber(c), tonumber(n), tonumber(w)
	if kind == "at" and c and n and w then
		local at = places[name]
		if not at then
			at = {}
			places[name] = at
		end
		at.c, at.n, at.w, at.map, at.at = c, n, w, tonumber(m), now
		at.keep = Clamp(tonumber(keep) or STALE, STALE, KEEP_MOST)
		at.guild = guild or nil
	else
		places[name] = nil
	end
	plan.dirty = true
	Follow(name)
end

-- A whisper from somebody on the lists. In "look" the second field is `hold`.
local function Heard(msg, name)
	local kind, c, n, w, m, keep = strsplit("\t", msg)
	if kind == "look" then
		local now = GetTime()
		local hold = Clamp(tonumber(c) or LOOKED, LOOKED, HOLD_MOST)
		if Covered(name) then
			cast.watched = math.max(cast.watched, now + hold)
			lookers[name] = nil
			Wake()
		elseif Answered(name) then
			lookers[name] = now + hold
			Answer(true)
			Wake()
		elseif online[name] and online[name].friend then
			-- You don't share. Without an answer their copy would think you don't use ShyMaps.
			Send("no", name, "place")
			Wake()
		end
	elseif kind == "done" then
		lookers[name] = nil
	elseif kind == "at" or kind == "away" or kind == "no" then
		Said(name, kind, c, n, w, m, keep)
	end
end

-- What we know from a friend's copy:
--   "placed"   we have their position
--   "stale"    we had it, but it expired
--   "away"     it answers, but they have no map position (in a dungeon)
--   "closed"   it answers, but they don't share
--   "silent"   no answer to two asks: they don't use ShyMaps, or you aren't on their friends list
--   nil        too early to say
function Friends.Knows(name)
	local a = asked[name]
	local at = places[name]
	if at and online[name] and GetTime() - at.at < (at.keep or STALE) then return "placed" end
	if not a then return nil end
	if a.says == "away" then return "away" end
	if a.says == "no" then return "closed" end
	if a.says == "at" then return "stale" end
	if a.count >= 2 and GetTime() - a.at > SILENT then return "silent" end
	return nil
end

local SAYS = {
	away = "They're somewhere the map can't show, like a dungeon",
	closed = "They use ShyMaps but don't share where they are",
	silent = "No answer from them. They may not use ShyMaps, or you aren't on their friends list",
}
function Friends.Says(name)
	return SAYS[Friends.Knows(name)]
end

-- Somebody not on the lists asked: refresh the lists, then Pending() answers them if they're on one.
local function Stranger(who, msg)
	if msg:match("^look") then
		pending[who] = GetTime()
		Fresh(true)
		Wake()
	end
end

function Friends.Heard(msg, sender, channel)
	local name = Short(sender)
	if not name then return end
	if not online[name] then Current() end
	if channel == "GUILD" then
		if Shy.IsMe(sender) then return end
		local e = online[name]
		local kind, c, n, w, m, keep = strsplit("\t", msg)
		if kind == "watch" then
			able[name] = true
			if T.db.shareGuild then
				cast.watched = math.max(cast.watched, GetTime() + Clamp(tonumber(c) or LOOKED, LOOKED, HOLD_MOST))
				-- They get it on the guild channel from now on.
				lookers[name] = nil
				Unsay(name, "place")
				Wake()
			end
		elseif msg == "look" then
			-- From an older copy, answered by whisper. Newer ones send "watch" first, so they're covered.
			if e and e.guild and not Covered(name) then Heard(msg, name) end
		elseif kind == "at" or kind == "away" or kind == "off" then
			if kind == "away" then keep = c end
			-- Count them even if they aren't on the lists yet: it sets how often we send ours.
			cast.heard[name] = kind ~= "off" and GetTime() + Clamp(tonumber(keep) or STALE, STALE, KEEP_MOST) or nil
			if e and (e.guild or e.friend) then Said(name, kind, c, n, w, m, keep, true) end
		end
		return
	end
	if channel ~= "WHISPER" then return end
	if not online[name] then return Stranger(name, msg) end
	Heard(msg, name)
end

function Friends.HeardBN(msg, account)
	local name = byAccount[account]
	if not name then return Stranger(account, msg) end
	Heard(msg, name)
end

-- Positions

-- A place as x, y (0 to 1) on `map`, or on the map that's open. Nil if it's outside.
local function OnShown(at, map)
	map = map or View.Map()
	if not (map and at and at.c) then return nil end
	local x, y = ns.OnMap(map, at.c, at.n, at.w)
	if not x then x, y = Shy.Maps.ToMap(map, at.c, at.n, at.w) end
	if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
	return nil
end

local function Placed(name)
	local at = places[name]
	return at ~= nil and GetTime() - at.at < (at.keep or STALE) and online[name] ~= nil
end

-- Name of the zone they're in, from their position or else from the friends list. at, e: optional, looked up if nil.
local function Where(name, at, e)
	at = at or places[name]
	local info = at and at.map and Shy.MapInfo(at.map)
	if info and info.name then return info.name end
	e = e or online[name]
	local area = e and e.area
	if area and area ~= "" then return area end
	return nil
end

-- Distance from you, nil on another continent.
local function Yards(at)
	local c, n, w = Here()
	if not (c and at and at.c == c) then return nil end
	return math.sqrt((at.n - n) ^ 2 + (at.w - w) ^ 2)
end

-- Rotation for an arrow that points up, so it points at them from where you face. Radians, counter-clockwise.
local function Turn(at)
	local facing = GetPlayerFacing()
	local c, n, w = Here()
	if not (facing and c and at and at.c == c) then return nil end
	return math.atan2(at.w - w, at.n - n) - facing
end

local function Ago(seconds)
	if seconds < 60 then return ("%d s"):format(math.floor(seconds)) end
	return ("%d min"):format(math.floor(seconds / 60))
end

-- Map id for a zone name from the friends list.
local function ZoneNamed(name)
	local zone = Shy.Zone
	return zone and zone.Named(name) or nil
end

-- Actions

local function Whisper(e)
	if not e then return end
	if e.tell then
		Shy.UI.Whisper(e.tell)
	elseif e.account then
		Shy.UI.Whisper(e.account, { bn = true })
	end
end

local function Invite(e)
	if not e then return end
	if e.tell then
		C_PartyInfo.InviteUnit(e.tell)
	elseif e.bnet then
		C_BattleNet.InviteFriend(e.bnet)
	end
end

-- Moves the open map to them, or to their zone without a position.
local function GoTo(name)
	if not View.IsOpen() then return end
	local at = Placed(name) and places[name]
	local function Land()
		local x, y = OnShown(at)
		if x then View.Glide(x, y, math.max(View.Scale() / View.Fit(), 2.5)) end
	end
	if at and at.c then
		local map = at.map or View.Map()
		if map == View.Map() then
			Land()
		elseif not View.Fly(map, Land) then
			View.Show(map, "into")
			Land()
		end
		return
	end
	local e = online[name]
	local zone = e and e.area and ZoneNamed(e.area)
	if zone and zone ~= View.Map() then View.Fly(zone) end
end

-- Following moves the game's waypoint to a friend whenever a position comes in. Beat() keeps asking them even while
-- the map is closed. It ends when their position expires or somebody moves the waypoint.
-- why: printed as the reason, nil when you ended it yourself.
local function Unfollow(why)
	if not followed then return end
	local name = followed
	followed, set = nil, nil
	if why then T:Print(("no longer following %s: %s."):format(name, why)) end
end

Follow = function(name)
	if name ~= followed then return end
	local at = places[name]
	local map = at and at.map
	if not at then return Unfollow("they have no map position") end
	if not (map and at.c) then return Unfollow("their copy of ShyMaps doesn't say which map they are on") end
	if not C_Map.CanSetUserWaypointOnMap(map) then return Unfollow("you can't put a pin on that map") end
	local x, y = OnShown(at, map)
	if not x then return Unfollow("they are off the map") end
	if set and set.map == map and math.abs(set.x - x) < 1e-4 and math.abs(set.y - y) < 1e-4 then return end
	set = { map = map, x = x, y = y }
	Shy.Waypoint.Set(map, x, y, true)
end

function Friends.Follow(name)
	if followed == name then
		Unfollow()
		return false
	end
	followed, set = name, nil
	Follow(name)
	if followed then
		Ask(name)
		Wake()
	end
	return followed ~= nil
end

function Friends.Following()
	return followed
end

-- Stops following if the waypoint isn't where we put it.
local function PinMoved()
	if not (followed and set) or Shy.UI.PinBorrowed() then return end
	local point = C_Map.GetUserWaypoint()
	local pos = point and point.position
	if not (pos and point.uiMapID == set.map and math.abs(pos.x - set.x) < 1e-3 and math.abs(pos.y - set.y) < 1e-3) then
		Unfollow()
	end
end

-- Tooltip, click and menu of a dot. Units.lua uses them for your group's dots.

-- A group member's position from the game, in the shape `places` has.
local function UnitAt(unit)
	local map = Plain(C_Map.GetBestMapForUnit(unit))
	local pos = map and C_Map.GetPlayerMapPosition(map, unit)
	if not pos then return nil end
	local x, y = pos:GetXY()
	if x == nil or issecretvalue(x) or issecretvalue(y) then return nil end
	local c, world = C_Map.GetWorldPosFromMapPos(map, pos)
	if not (c and world) then return nil end
	local n, w = world:GetXY()
	return { c = c, n = n, w = w, map = map, at = GetTime() }
end

-- Name, entry and place of the person a dot is for. Group members have owner.unit, and owner.who if the dot
-- shows no name; they may be on none of your lists, so their entry can come from the unit.
local function Who(owner)
	local name = owner.name or owner.who
	if not name then return nil end
	local e, at = online[name], places[name]
	local unit = owner.unit
	if unit then
		if not e then
			local className, class = UnitClass(unit)
			local level = Plain(UnitLevel(unit))
			e = { name = name, tell = name, className = Plain(className), class = Plain(class), level = level and level > 0 and level or nil }
		end
		at = UnitAt(unit) or at
	end
	return name, e, at
end

local function Tip(owner)
	local name, e, at = Who(owner)
	if not e then return end
	local color = e.class and Shy.ClassColor(e.class)
	local content = { title = name }
	if color then content.titleColor = { color.r, color.g, color.b } end
	if e.level and e.className then content.sub = ("Level %d %s"):format(e.level, e.className) end
	local rows = {}
	local where = Where(name, at, e)
	if where then rows[#rows + 1] = { glyph = "go", text = where } end
	if at and at.c and Yards(at) then
		content.dial = { yards = function() return Yards(at) end, turn = function() return Turn(at) end }
	end
	if e.afk then
		rows[#rows + 1] = { glyph = "clock", text = "Away from the keyboard", quiet = true }
	elseif e.dnd then
		rows[#rows + 1] = { glyph = "clock", text = "Busy", quiet = true }
	end
	if owner.unit then
		rows[#rows + 1] = { text = "In your group", quiet = true }
	elseif e.guild and not e.friend then
		rows[#rows + 1] = { glyph = "home", text = "In your guild", quiet = true }
	end
	if e.note and e.note ~= "" then rows[#rows + 1] = { glyph = "note", text = e.note, quiet = true } end
	if lookers[name] then rows[#rows + 1] = { glyph = "star", text = "Has the map open too" } end
	if followed == name then rows[#rows + 1] = { glyph = "up", text = "The arrow follows them", lit = true } end
	local age = at and GetTime() - at.at
	if age and age > FADE then rows[#rows + 1] = { glyph = "clock", text = "Last heard " .. Ago(age) .. " ago", quiet = true } end
	if not at and not owner.unit and not UnitInParty(name) then
		local knows, says = Friends.Knows(name), Friends.Says(name)
		if knows == "away" then
			rows[#rows + 1] = { text = says, quiet = true }
		else
			rows[#rows + 1] = { text = says and ("Somewhere in their zone. " .. says) or "Somewhere in their zone", quiet = true }
		end
	end
	if #rows > 0 then content.sections = { { rows = rows } } end
	Shy.Hover.Show(owner, content)
end

-- A friend as a target for Shy.Way.Share. account is for a Battle.net whisper, if they don't use the addon.
local function To(name, e)
	e = e or online[name]
	if not e then return nil end
	if e.bnet then return { bnet = e.bnet, account = e.bnetAccount, name = name } end
	if e.tell then return { tell = e.tell, name = name } end
	return nil
end

-- Online friends to share a place with: { label, class, uses, to }. uses: they have ShyMaps, as far as we know;
-- those come first.
function Friends.Targets()
	local list = {}
	for name, e in pairs(online) do
		local to = e.friend and To(name)
		if to then
			local a = asked[name]
			list[#list + 1] = { label = name, class = e.class, uses = (a ~= nil and a.says ~= nil) or Placed(name), to = to }
		end
	end
	table.sort(list, function(a, b)
		if a.uses ~= b.uses then return a.uses end
		return a.label < b.label
	end)
	return list
end

-- Adds the menu rows that share a place. None while ShyWay is off.
local function ShareRows(items, name, e)
	local share = Shy.Way.Share
	if Shy.Way.missing or not (share and share.Send) then return end
	local to = To(name, e)
	if not to then return end
	local pin = share.Pin()
	items[#items + 1] = { text = "Send them my pin", icon = UI.MenuGlyph("share"),
		tip = "They get your map pin as a route they can accept or decline.",
		disabled = not pin, detail = not pin and "no pin" or nil,
		click = function() share.Send(share.Pin(), to) end }
	items[#items + 1] = { text = "Ask them to meet me here", icon = UI.MenuGlyph("share"),
		tip = "They get your current spot as a route they can accept or decline.",
		click = function() share.Send(share.Here(), to) end }
	items[#items + 1] = { divider = true }
end

local function Menu(owner)
	local name, e = Who(owner)
	if not e then return end
	local at = places[name]
	local following = followed == name
	local items = {
		{ heading = name },
		{ text = "Whisper", primary = true, click = function() Whisper(e) end },
	}
	if not owner.unit then items[#items + 1] = { text = "Invite to group", click = function() Invite(e) end } end
	items[#items + 1] = { divider = true }
	ShareRows(items, name, e)
	if online[name] and not owner.unit then
		items[#items + 1] = { text = "Follow with the arrow", keep = true, on = function() return followed == name end,
			tip = "The game's waypoint arrow points at them and moves with them, until you move the pin or they go quiet.",
			disabled = not following and not (at and at.map), detail = (not following and not (at and at.map)) and "no position" or nil,
			click = function() Friends.Follow(name) end }
		items[#items + 1] = { text = "Show on the map", disabled = not (at or (e.area and ZoneNamed(e.area))), click = function() GoTo(name) end }
		items[#items + 1] = { divider = true }
	end
	items[#items + 1] = { text = "Copy their name", click = function() UI.ShowCopyBox("Their name", e.tell or name) end }
	UI.Menu(owner, items, { side = "cursor" })
end

local function Click(owner, button)
	local name, e = Who(owner)
	if not e then return end
	if button == "RightButton" then
		Menu(owner)
	elseif owner.rim then
		GoTo(name)
	else
		Whisper(e)
	end
end
Friends.Tip, Friends.Click = Tip, Click

-- Names of everyone in `online`, those with a position first.
local function Names()
	local list = {}
	for name in pairs(online) do list[#list + 1] = name end
	table.sort(list, function(a, b)
		local fa, fb = Placed(a), Placed(b)
		if fa ~= fb then return fa end
		return a < b
	end)
	return list
end

-- On the map

local function Pin()
	local pin = table.remove(plan.free)
	if not pin then
		pin = ns.Person.Dress(View.Pin("PIN_FRAME_LEVEL_GROUP_MEMBER", DOT, Tip, Click))
		pin.label:SetPoint("TOP", pin, "BOTTOM", 0, -1)
		pins[#pins + 1] = pin
	end
	pin.sx, pin.sy, pin.faded = nil, nil, nil
	return pin
end

-- A dot at the rim. Its parent is the window's chrome, so the overlay doesn't show it.
local function RimPin(i)
	local pin = rims[i]
	if not pin then
		pin = CreateFrame("Button", nil, View.Chrome())
		pin:SetSize(DOT, DOT)
		pin:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_TOPMOST") + 100)
		pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		pin.rim = true
		pin.icon = pin:CreateTexture(nil, "ARTWORK")
		pin.icon:SetAllPoints()
		ns.Person.Dress(pin)
		pin.caret = pin:CreateTexture(nil, "OVERLAY")
		UI.Mipped(pin.caret, Shy.MEDIA .. "GlyphCaret")
		pin.caret:SetSize(CARET, CARET)
		pin:SetScript("OnEnter", Tip)
		pin:SetScript("OnLeave", function(self) UI.TipHide(self) end)
		pin:SetScript("OnClick", Click)
		pin:Hide()
		rims[i] = pin
	end
	return pin
end

-- Puts a dot at the rim: on the line from the middle of the port to (px, py), RIM_IN from the edge. px, py and the
-- port's size pw, ph are in its units, y down. The arrow points out and the name is on the inner side.
-- Returns false if there's no direction to point in.
local function AtRim(pin, px, py, pw, ph)
	if pin.px == px and pin.py == py and pin.pw == pw and pin.ph == ph then return true end
	pin.px = nil
	local dx, dy = px - pw / 2, py - ph / 2
	local t = math.huge
	if dx ~= 0 then t = math.min(t, (pw / 2 - RIM_IN) / math.abs(dx)) end
	if dy ~= 0 then t = math.min(t, (ph / 2 - RIM_IN) / math.abs(dy)) end
	if t == math.huge then return false end
	local rx, ry = pw / 2 + dx * t, ph / 2 + dy * t
	pin.rx, pin.ry = rx, ry
	pin:ClearAllPoints()
	pin:SetPoint("CENTER", View.Port(), "TOPLEFT", rx, -ry)
	local len = math.sqrt(dx * dx + dy * dy)
	local ux, uy = dx / len, dy / len
	local reach = DOT / 2 + CARET / 2 + 1
	pin.caret:ClearAllPoints()
	pin.caret:SetPoint("CENTER", pin, "CENTER", ux * reach, -uy * reach)
	pin.caret:SetRotation(math.atan2(dx, dy))
	pin.label:ClearAllPoints()
	if math.abs(ux) > math.abs(uy) then
		if ux > 0 then pin.label:SetPoint("RIGHT", pin, "LEFT", -3, 0) else pin.label:SetPoint("LEFT", pin, "RIGHT", 3, 0) end
	elseif uy > 0 then
		pin.label:SetPoint("BOTTOM", pin, "TOP", 0, 2)
	else
		pin.label:SetPoint("TOP", pin, "BOTTOM", 0, -2)
	end
	pin.px, pin.py, pin.pw, pin.ph = px, py, pw, ph
	return true
end

-- x, y on `map` for somebody: their position, or the middle of their zone without one (at nil). It can be outside
-- 0 to 1. Nil on another continent.
local function Stands(map, e, at)
	if at then
		if not at.c then return nil end
		return ns.OnMap(map, at.c, at.n, at.w)
	end
	local zone = e.area and ZoneNamed(e.area)
	if not zone then return nil end
	local world, n0, w0, n1, w1 = View.World(zone)
	if not world then return nil end
	return ns.OnMap(map, world, (n0 + n1) / 2, (w0 + w1) / 2)
end

local Paint = ns.Person.Paint

local function BadgeTip(badge)
	local rows = {}
	for i, name in ipairs(badge.names) do
		if i > BADGE_ROWS then
			rows[#rows + 1] = { text = ("and %d more"):format(#badge.names - BADGE_ROWS), quiet = true }
			break
		end
		local e = online[name]
		local color = e and e.class and Shy.ClassColor(e.class)
		rows[#rows + 1] = { text = name, name = true, color = color and { color.r, color.g, color.b } or nil,
			right = e and e.level and tostring(e.level) or nil }
	end
	Shy.Hover.Show(badge, { title = badge.zone, sub = #badge.names == 1 and "1 of your guild" or (#badge.names .. " of your guild"),
		sections = { { rows = rows } } })
end

local function BadgeClick(badge, button)
	if button == "LeftButton" and badge.map and badge.map ~= View.Map() then View.Fly(badge.map) end
end

local function Badge(i)
	local badge = badges[i]
	if not badge then
		badge = View.Pin("PIN_FRAME_LEVEL_GROUP_MEMBER", BADGE, BadgeTip, BadgeClick)
		badge.icon:SetAtlas("WhiteCircle-RaidBlips")
		badge.count = UI.Words(badge, UI.NameFont(UI.TYPE.small, "OUTLINE"), nil, { world = true, justify = "CENTER" })
		Shy.Theme.Centre(badge.count, badge)
		badge:SetAlpha(DIM)
		badges[i] = badge
	end
	return badge
end

-- Works out who is drawn where on the open map. Friends always get a dot. Guild members get one if we have their
-- position; the others are counted on their zone's badge. Runs only after something changed (plan.dirty).
local function Plan()
	plan.dirty, plan.expires = false, math.huge
	local people, n, nb = plan.people, 0, 0
	local map = View.Map()
	if map and View.Port() and View.IsOpen() and (T.db.friends or T.db.guild) and not ns.Inside() then
		local now = GetTime()
		local info = Shy.MapInfo(map)
		local wide = info ~= nil and info.mapType <= Enum.UIMapType.Continent
		local crowd = 0
		for name, e in pairs(online) do
			local friend = e.friend == true and T.db.friends == true
			local member = not friend and e.guild == true and T.db.guild == true
			if (friend or member) and not (UnitInParty(name) or UnitInRaid(name)) then
				local at = places[name]
				if at then
					local till = at.at + (at.keep or STALE)
					if now < till then plan.expires = math.min(plan.expires, till) else at = nil end
				end
				n = n + 1
				local p = people[n]
				if not p then
					p = {}
					people[n] = p
				end
				local color = e.class and Shy.ClassColor(e.class)
				p.name, p.e, p.at, p.friend, p.zone = name, e, at, friend, nil
				p.r, p.g, p.b = 1, 1, 1
				if color then p.r, p.g, p.b = color.r, color.g, color.b end
				-- Order at the rim: the one you follow, friends with a position, other friends, the guild.
				p.rank = name == followed and 0 or (friend and (at and 1 or 2)) or 3
				p.x, p.y = nil, nil
				if friend or at then p.x, p.y = Stands(map, e, at) end
				if member then
					if not at then
						p.zone = e.area and ZoneNamed(e.area) or nil
					elseif wide and p.x and p.x >= 0 and p.x <= 1 and p.y >= 0 and p.y <= 1 then
						crowd = crowd + 1
					end
				end
			end
		end
		local zones, zonePool = plan.zones, plan.zonePool
		local gather = wide and crowd > CROWD
		for i = 1, n do
			local p = people[i]
			if not p.friend then
				if gather and p.at then p.zone = p.at.map or (p.e.area and ZoneNamed(p.e.area)) or nil end
				if p.zone then
					local z = zones[p.zone]
					if not z then
						z = table.remove(zonePool) or { names = {} }
						z.n, z.sx, z.sy, z.k = 0, 0, 0, 0
						zones[p.zone] = z
					end
					z.n = z.n + 1
					z.names[z.n] = p.name
					if p.x then z.sx, z.sy, z.k = z.sx + p.x, z.sy + p.y, z.k + 1 end
					p.x, p.y = nil, nil
				end
			end
		end
		-- A badge goes in the middle of its members' positions, or of its zone if there are none.
		for zone, z in pairs(zones) do
			local x, y
			if z.k > 0 then
				x, y = z.sx / z.k, z.sy / z.k
			else
				local world, n0, w0, n1, w1 = View.World(zone)
				if world then x, y = ns.OnMap(map, world, (n0 + n1) / 2, (w0 + w1) / 2) end
			end
			if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
				for i = z.n + 1, #z.names do z.names[i] = nil end
				if z.n > 1 then table.sort(z.names) end
				nb = nb + 1
				local b = plan.badges[nb]
				if not b then
					b = { names = {} }
					plan.badges[nb] = b
				end
				local bn = b.names
				for i = 1, z.n do bn[i] = z.names[i] end
				for i = z.n + 1, #bn do bn[i] = nil end
				local named = Shy.MapInfo(zone)
				b.zone, b.title, b.x, b.y = zone, named and named.name or "", x, y
			end
			for i = 1, z.n do z.names[i] = nil end
			zones[zone] = nil
			zonePool[#zonePool + 1] = z
		end
	end
	plan.n, plan.nb, plan.laid = n, nb, false
end

local function Fade(pin, alpha)
	if pin.faded ~= alpha then
		pin.faded = alpha
		pin:SetAlpha(alpha)
	end
end

-- Places the pins for the current view. It runs on every pan and zoom, so it only sets what changed; pins move
-- with the map by themselves.
local function Lay()
	local port = View.Port()
	local now = GetTime()
	plan.gen = plan.gen + 1
	local gen, waiting, shown, nextFade = plan.gen, 0, 0, math.huge
	if port and plan.n + plan.nb > 0 then
		if now >= plan.expires then plan.dirty = true end
		local pw, ph = port:GetWidth(), port:GetHeight()
		local scale = View.Scale()
		local zoomed = scale ~= plan.scale
		plan.scale = scale
		local out, outside = plan.out, 0
		for i = 1, plan.n do
			local p = plan.people[i]
			if p.x then
				local alpha = DIM
				if p.at then
					local till = p.at.at + (p.at.keep or STALE)
					local left = till - now
					if left < FADE then
						alpha = math.max(0.25, left / FADE)
						nextFade = now
					else
						local fadeAt = till - FADE
						if fadeAt < nextFade then nextFade = fadeAt end
						alpha = 1
					end
				end
				local px, py = View.ToPort(p.x, p.y)
				if px >= 0 and px <= pw and py >= 0 and py <= ph then
					local pin = plan.stood[p.name]
					if not pin then
						pin = Pin()
						plan.stood[p.name] = pin
					end
					pin.gen = gen
					if zoomed or pin.sx ~= p.x or pin.sy ~= p.y then
						pin.sx, pin.sy = p.x, p.y
						View.Stand(pin, p.x, p.y)
					end
					Paint(pin, p.name, p.r, p.g, p.b)
					Fade(pin, alpha)
				else
					outside = outside + 1
					local o = out[outside]
					if not o then
						o = {}
						out[outside] = o
					end
					o.p, o.px, o.py, o.alpha = p, px, py, alpha
				end
			end
		end
		for rank = 0, 3 do
			if waiting >= RIM_MOST then break end
			for i = 1, outside do
				local o = out[i]
				if o.p.rank == rank and waiting < RIM_MOST then
					local pin = RimPin(waiting + 1)
					if AtRim(pin, o.px, o.py, pw, ph) then
						waiting = waiting + 1
						Paint(pin, o.p.name, o.p.r, o.p.g, o.p.b)
						Fade(pin, o.alpha * WAITING)
						pin:Show()
					end
				end
			end
		end
		local tint = C.dim
		for i = 1, plan.nb do
			local b = plan.badges[i]
			local badge = Badge(i)
			badge.names, badge.map, badge.zone = b.names, b.zone, b.title
			badge.icon:SetVertexColor(tint[1], tint[2], tint[3], 1)
			if badge.said ~= #b.names then
				badge.said = #b.names
				badge.count:SetText(tostring(#b.names))
			end
			View.Stand(badge, b.x, b.y)
		end
		shown = plan.nb
	end
	for name, pin in pairs(plan.stood) do
		if pin.gen ~= gen then
			plan.stood[name] = nil
			pin:Hide()
			plan.free[#plan.free + 1] = pin
		end
	end
	for i = waiting + 1, #rims do rims[i]:Hide() end
	for i = shown + 1, #badges do badges[i]:Hide() end
	plan.laid, plan.nextFade = true, nextFade
end

local function Draw()
	Plan()
	Lay()
end

-- The beat: a ticker that sends, asks, answers and draws. It stops when there's nothing to do; Wake() starts it.

-- Whether anything needs the lists now. If not, they stay marked as changed and are read later.
local function Needed()
	return (View.IsOpen() and (T.db.friends or T.db.guild) == true) or GetTime() < wanted or next(lookers) ~= nil
		or next(pending) ~= nil or followed ~= nil
end

local function Beat()
	local now = GetTime()
	if Needed() then
		if guild.Due(now) then Roster() else Current() end
	end
	Answer(false)
	Cast()
	local asking = (View.IsOpen() or now < wanted) and (T.db.friends or T.db.guild) == true
	if asking then
		if now - askedAt >= ask.every then Ask() end
		Fresh()
	elseif followed then
		if now - askedAt >= ASK then
			askedAt = now
			Ask(followed)
		end
	end
	if looking and not asking then Done() end
	looking = asking
	if next(lookers) then Fresh() end
	if next(pending) then Fresh(true) end
	if followed and not Placed(followed) then Unfollow("they went quiet") end
	Drain()
	if View.IsOpen() then
		if plan.dirty then Plan() end
		if not plan.laid or now >= plan.nextFade or now >= plan.expires then Lay() end
	end
	local idle = #queue == 0 and next(lookers) == nil and next(pending) == nil and not View.IsOpen() and not followed
		and now >= wanted and not cast.on
	if idle and ticker then
		ticker:Cancel()
		ticker, pace.ticker = nil, nil
	elseif not idle and ticker then
		local fast = #queue > 0 or next(lookers) ~= nil or next(pending) ~= nil or cast.on
			or roster.dirty or guild.Due(now) or next(roster.bn) ~= nil
			or (View.IsOpen() and now >= plan.nextFade)
		local target = fast and PACE or SEND.IDLE
		if pace.ticker ~= target then
			ticker:Cancel()
			pace.ticker = target
			ticker = C_Timer.NewTicker(target, pace.clocked)
		end
	end
end

pace.clocked = Shy.Clocked("friends: the beat", Beat)
Wake = function()
	if not ticker or pace.ticker ~= PACE then
		if ticker then ticker:Cancel() end
		pace.ticker = PACE
		ticker = C_Timer.NewTicker(PACE, pace.clocked)
	end
end

-- Text for the copy box of /shy maps friends.
function Friends.Report()
	local now = GetTime()
	local lines = { "ShyMaps friends", "" }
	local function Add(fmt, ...) lines[#lines + 1] = fmt:format(...) end
	Add("friends on the map: %s   share where I am: %s   guild on the map: %s   share with the guild: %s   map open: %s",
		tostring(T.db.friends), tostring(T.db.share), tostring(T.db.guild), tostring(T.db.shareGuild), tostring(View.IsOpen()))
	Add("Battle.net list: %s   list asked for %s ago   beat: %s   queued: %d   following: %s",
		tostring(C_BattleNet.IsBattleNetFriendsListEnabled() and BNConnected()), Ago(now - freshAt),
		ticker and "running" or "idle", #queue, followed or "nobody")
	Add("last said: %s (%s ago)", last.text or "nothing", Ago(now - last.at))
	Add("the game dropped %d for now (said again) and refused %d; other copies can be heard: %s", budget.dropped, budget.lost,
		tostring(not Shy.commDeaf))
	Add("saying up to %.1f a second; asking every %.0f s", pace.rate, ask.every)
	Count(now)
	Add("the guild: someone looks: %s   saying my place there: %s (every %.0f s moving)   others saying theirs: %d",
		tostring(now < cast.watched), tostring(cast.on), Gap(), cast.sharers)
	lines[#lines + 1] = ""
	local count = 0
	for _, name in ipairs(Names()) do
		count = count + 1
		local e, a, at = online[name], asked[name], places[name]
		local how = (e.bnet and ("Battle.net " .. tostring(e.bnet)) or ("whisper " .. tostring(e.tell)))
			.. (e.friend and "" or ", guild")
		local askedSay = a and ("asked %d since their last word (%s ago); their copy %s; known as %s"):format(a.count, Ago(now - a.at),
			a.says and ("said " .. a.says) or "has said nothing", tostring(Friends.Knows(name))) or "not asked"
		local placeSay = at and ("at %s (%s ago, holds %.0f s%s)"):format(Where(name) or "?", Ago(now - at.at), at.keep or STALE,
			at.guild and ", by the guild's channel" or "") or "no place"
		Add("%s: %s; %s %s; %s; %s; %s", name, how, tostring(e.level), tostring(e.className), askedSay, placeSay,
			lookers[name] and "looks at us" or "not looking")
	end
	if count == 0 then lines[#lines + 1] = "nobody online on the friends list" end
	local waiting = 0
	for _ in pairs(pending) do waiting = waiting + 1 end
	if waiting > 0 then Add("%d look(s) from someone not on the list yet", waiting) end
	return table.concat(lines, "\n")
end

-- Online friends for other addons, through Shy.addons.Maps:Friends(). Each is { name, level, className, class, zone,
-- map, x, y, placed, says }. placed false: map, x, y is the middle of their zone, or nil if that isn't known.
-- says: text for why there's no position, or nil. Calling this also asks friends for their positions for a while.
function Friends.List()
	if T.db.friends then
		wanted = GetTime() + LOOKED
		Wake()
	end
	Current()
	local list = {}
	for _, name in ipairs(Names()) do
		local e = online[name]
		if e.friend then
			local entry = { name = name, level = e.level, className = e.className, class = e.class, placed = Placed(name), zone = Where(name),
				says = Friends.Says(name) }
			local at = entry.placed and places[name]
			if at then
				if at.c and at.map then entry.map, entry.x, entry.y = at.map, OnShown(at, at.map) end
				if not entry.x then entry.map = nil end
			else
				local zone = e.area and ZoneNamed(e.area)
				if zone then entry.map, entry.x, entry.y = zone, 0.5, 0.5 end
			end
			list[#list + 1] = entry
		end
	end
	return list
end

ns.Layer({
	id = "friends",
	later = true,
	Open = function()
		if not (T.db.friends or T.db.guild) then return end
		Roster()
		Fresh()
		askedAt = 0
		Wake()
	end,
	-- The next beat sends "done".
	Close = Draw,
	Map = Draw,
	Scale = Lay,
	Pan = Lay,
	Use = function(on)
		if not on then Draw() end
	end,
})

ns.OnApply(function()
	Roster(true)
	if cast.on and not T.db.shareGuild then
		cast.on = false
		Send("off", GUILD, "place")
		Wake()
	end
	if View.IsOpen() then
		if T.db.friends or T.db.guild then Wake() end
		Draw()
	end
	for name in pairs(lookers) do
		if not Answered(name) then lookers[name] = nil end
	end
end)

-- These events only mark a list as changed. The next beat reads it.
local LISTS = { FRIENDLIST_UPDATE = true, BN_CONNECTED = true, BN_DISCONNECTED = true, BN_FRIEND_LIST_SIZE_CHANGED = true,
	BN_FRIEND_INFO_CHANGED = true, BN_FRIEND_ACCOUNT_ONLINE = true, BN_FRIEND_ACCOUNT_OFFLINE = true, GUILD_ROSTER_UPDATE = true }
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
Shy.Entered(events)
events:RegisterEvent("USER_WAYPOINT_UPDATED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
for event in pairs(LISTS) do events:RegisterEvent(event) end
local CLUB = { CLUB_MEMBER_PRESENCE_UPDATED = true, CLUB_MEMBER_ADDED = true, CLUB_MEMBER_REMOVED = true }
for event in pairs(CLUB) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, index, member, presence)
	if event == "BN_FRIEND_INFO_CHANGED" and not issecretvalue(index) and type(index) == "number" then
		if not roster.bnDirty then roster.bn[index] = true end
		if Needed() then Wake() end
	elseif CLUB[event] then
		-- Here `index` is the club id. You can be in other clubs than your guild.
		if issecretvalue(index) or index == nil or index ~= guild.club then return end
		if event ~= "CLUB_MEMBER_PRESENCE_UPDATED" then
			guild.ids = nil
			guild.fullDirty = true
		elseif not issecretvalue(member) and not issecretvalue(presence) and member ~= nil then
			local shows = guild.Shows(presence)
			guild.on[member] = shows or nil
			guild.dirtyIds[member] = shows and true or false
		else
			guild.ids = nil
			guild.fullDirty = true
		end
		roster.guildDirty = true
		if Needed() then Wake() end
	elseif event == "PLAYER_LOGIN" then
		Fresh()
	elseif event == "USER_WAYPOINT_UPDATED" then
		PinMoved()
	elseif event == "GROUP_ROSTER_UPDATE" then
		-- Units.lua draws your group, so Plan leaves them out.
		plan.dirty = true
	else
		if event == "GUILD_ROSTER_UPDATE" then
			guild.fullDirty = true
			roster.guildDirty = true
		elseif event == "FRIENDLIST_UPDATE" then
			Owe("wowDirty")
		else
			Owe("bnDirty")
		end
		if Needed() then Wake() end
	end
end)
