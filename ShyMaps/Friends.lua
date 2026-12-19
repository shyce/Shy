-- Friends and your guild on the map. The game says where someone is only in your group, so each copy of this
-- addon tells where its player is to friends (and, if you let it, guild members) who use it and are looking
-- at their map. Nothing is sent while nobody looks.
--
-- Friends are asked one by one ("look", a whisper; a Battle.net friend through their game account, on any realm).
-- A friend who has the asker on their own list, and shares, answers with where they are ("at") as they move,
-- until the asker stops asking ("done") or the ask runs out. A friend who never answers is left alone, longer
-- each time.
--
-- Your guild is asked once, on its channel ("watch", and "look" for copies from before the guild's word). Whoever
-- shares with the guild then says where they are once, on the guild's channel, however many are looking: one
-- word serves them all. Only copies of this addon are handed it, and nothing shows in chat. Each copy counts who
-- else is saying theirs and waits its share, so a guild of hundreds says no more together than a small one
-- (CAST.RATE places a second); each place says how long it holds, so a pin stays lit between two words however
-- far apart they come. A friend in your guild is covered by that word and whispered nothing.
--
--   look [hold]           ask for where the friend is, for `hold` seconds (LOOKED without)
--   done                  stop
--   at c n w m [keep]     on continent c at north n, west w (yards), on map m, good for `keep` seconds (STALE without)
--   away                  where there is no map position
--   no                    a friend's copy that hears you and doesn't share where they are
--   watch [hold]          on the guild's channel: someone of the guild looks, and hears places said there
--   off                   on the guild's channel: no longer sharing with the guild
--
-- What is known of a friend's copy comes only from what it has said (Friends.Knows): never from a silence that
-- was ours. The game drops addon messages sent too fast, in a fight's lockdown or to someone offline, and says so
-- at each send (Shy.CommSaid): an ask counts once the game took it, and one it dropped for now is said again.
-- How fast we say things follows the game's own answers: a little faster while it takes all of it, back to the
-- start when it drops one. With many looking, each hears in turn, and is told how long the place holds.
--
-- The lists are read when they change and something wants them (Needed), at most once a second, the guild's at
-- most every few seconds (a large guild is many members to read). Each of the three lists (friends, Battle.net
-- friends, the guild) is read only when it changed itself; what each read found is kept and joined again
-- (Join). Each read keeps the entries it had. Who stands where is worked out when something changed (Plan), never while the map only moves: a pan or
-- a zoom lays what is planned (Lay). A friend gone offline is asked afresh when back.
--
-- Every friend online is a pin, as everyone on the map is (ns.Person, Units.lua: your group wears the same, with this
-- file's hover and menu): a dot in their class color with their name where they are, fading as
-- their last word ages; without an answer, dim, at the middle of the zone the friends list gives; guild
-- members who don't answer stand together, one badge a zone with how many are there (its hover names them), and
-- so do those who do where a continent's map would hold too many to read (CROWD); and out of view, waiting at
-- the map's rim toward them, a caret pointing the way (friends first, RIM_MOST at the most). Its hover says who, where
-- and how far (the dial turns toward them); a click whispers (at the rim: flies the map to them), a
-- right click offers the rest (invite, send them your pin or ask them to meet you where you stand, follow
-- them with the game's waypoint arrow, show them).

local ADDON, ns = ...
local T, View = ns.T, ns.View
local UI = Shy.UI
local C = UI.colors

local Friends = {}
ns.Friends = Friends

local ASK = 20              -- seconds between asks while the map is open, at the least
local LOOKED = 45           -- seconds an ask holds for, unless it says longer
local HOLD_MOST = 600       -- ... at the most
local SAY = 2               -- seconds between answers while moving
local STILL = 12            -- ... and while standing
local MOVED = 3             -- yards that count as moving
local STALE = 30            -- seconds a friend's last place is shown for, unless their copy says longer
local KEEP_MOST = 600       -- ... at the most
local FADE = 10             -- ... the last of which it fades through
local QUIET = 300           -- seconds a friend who never answered is not asked; twice as long after each ask more
local QUIET_MOST = 3600     -- ... up to this
local FRESH = 60            -- seconds between asking the server for the friends list
local SOON = 5              -- ... at the least, when a stranger looks
local PACE = 0.25           -- seconds between looks at what waits to be said
local SEND = {
	RATE = 0.8,             -- messages a second said to begin with (the game lets a prefix about one)
	MOST = 3,               -- ... and at the most, reached little by little while the game takes all we say
	STEP = 0.2,             -- the rate goes up by this
	CLEAN = 6,              -- ... after this many in a row the game took, with more still waiting
	BACK = 0.6,             -- dropped for being too many: no faster than this share of the rate that was
	HELD = 300,             -- ... for this many seconds
	BURST = 6,              -- this many at once, of the ten the game lets: the rest is the family's other words'
	WAIT = 1.5,             -- seconds held off after the game drops one
	IDLE = 2,               -- seconds between idle beats while the map stays open with nothing queued
}
-- Your place said to the guild, on its channel.
local CAST = {
	SAY = 3,                -- seconds between two while moving, at the least
	STILL = 20,             -- ... and while standing, at the least
	RATE = 8,               -- places a second the whole guild says together, at the most
	HEART = 3,              -- standing, this many times the moving gap
	KEEP = 2.5,             -- a place holds this many times the longest wait before the next
	SPREAD = 10,            -- seconds the first, after someone starts looking, is spread over at the most
	COUNT = 5,              -- seconds between counts of who else is saying theirs
}
local GUILD_READ = 5        -- seconds between reads of the guild's members, at the least
local RIM_MOST = 16         -- pins waiting at the rim, at the most
local CROWD = 24            -- more of your guild than this on a continent's map: they stand as their zones' badges
local BADGE_ROWS = 20       -- names a badge's hover lists, at the most
local SILENT = 6            -- seconds after a second ask with no word before a friend's copy counts as silent
local GUILD = "\1guild"     -- who a word to the guild's channel waits for
local DOT = ns.Person.DOT   -- a person's dot (Units.lua)
local BADGE = 18            -- the guild's badge for a zone

local DIM = 0.55            -- alpha of a friend placed by the list alone
local WAITING = 0.8         -- ... and of one waiting at the rim
local RIM_IN = 24           -- how far inside the port's edge a waiting pin stands
local CARET = 10            -- the caret pointing out from a waiting pin

local online = {}           -- name -> { name, tell, bnet, account, guid, class, className, level, area, afk, dnd, note,
                            --   friend (on the friends list), guild (in your guild) }
local byAccount = {}        -- Battle.net game account -> name
local lookers = {}          -- name -> until when they look at our place (answered by whisper)
local places = {}           -- name -> { c, n, w, map, at, keep (seconds it holds), guild (said on the guild's channel) }
local asked = {}            -- name -> { at (the last ask the game took), count (asks since their last word), quiet
                            --   (seconds left alone now), says (their copy's last word: "at", "away", "no"; nil
                            --   while it has said nothing) }
local able = {}             -- name -> their copy hears places said on the guild's channel (it asked with "watch")
local pending = {}          -- name or game account -> when a look came from someone not listed yet
local queue = {}            -- what waits to be said: { text, to, kind ("look", "watch", "done", "place") }
local budget = { room = SEND.BURST, at = 0, wait = 0, dropped = 0, lost = 0, pool = {} }   -- how many may be said now (Drain)
local pace = { rate = SEND.RATE, clean = 0, cap = SEND.MOST, capUntil = 0, ticker = nil }   -- how fast, by the game's own answers
local cast = {              -- your place said to the guild
	watched = 0,            -- until when someone of the guild looks
	on = false,             -- we are saying it
	at = 0, next = 0,       -- when it was last said, and the first not before
	heard = {},             -- name -> until when their place, said there, holds: who else is saying theirs
	sharers = 0, most = 0,  -- how many of them now, and at the most this session
	counted = 0,            -- when they were last counted
}
local ask = { every = ASK, known = {}, others = {} } -- seconds between asks now (longer with many friends to ask)
local roster = {            -- the lists
	dirty = true,           -- the friends lists changed: read when something wants it (Needed), READ after the last
	wowDirty = true,        -- ... the friends list (FRIENDLIST_UPDATE)
	bnDirty = true,         -- ... the Battle.net friends list
	guildDirty = true,      -- the guild's members changed: read at the next beat GUILD_READ after the last
	wow = {}, nw = 0,       -- what the last read of each found, kept from read to read: { name, ...fields }
	bnet = {}, nb = 0,
	guildAt = -math.huge,
	at = -math.huge,        -- when the lists were last read
	read = 0,               -- how many reads so far (Entry)
	READ = 1,               -- seconds between reads at the least, however often the game says they changed
	bn = {},                -- Battle.net friends the game says changed, by their index: looked at alone (UpdateBN)
	byIndex = {},           -- index -> who a Battle.net friend was in this game at the last read (false: nobody)
	bnetByIndex = {},       -- index -> record in roster.bnet (false: not in this game)
}
local plan = {              -- who stands where on the map shown (Plan), laid as the map moves (Lay)
	dirty = true, expires = math.huge, laid = false, nextFade = math.huge,
	people = {}, n = 0,     -- { name, e, at (their place while it holds), friend, x, y, r, g, b, rank, zone }
	badges = {}, nb = 0,    -- { zone, title, names, x, y }
	zones = {}, zonePool = {},
	stood = {},             -- name -> their pin on the map
	free = {},              -- pins nobody stands on
	out = {},               -- those out of view, this lay
	gen = 0, scale = nil,
}
local wanted = 0            -- until when something other than the open map wants to know where friends are (List)
local looking = false       -- we were asking, at the last beat
local pins = {}
local last = { at = 0 }     -- what we last said
local askedAt, freshAt = 0, -FRESH
local followed              -- the friend the game's waypoint arrow follows
local set                   -- the waypoint we last set for them: { map, x, y }
local rims = {}             -- the pins waiting at the rim
local badges = {}           -- the guild's badges, one a zone
local ticker
local Wake, Follow, Guild   -- below

-- A name as the friends list and a whisper's sender come to the same key. Names are never taken apart
-- (a first name and a surname are one name); a whisper goes to the name the list gives.
local function Short(name)
	if not name or issecretvalue(name) then return nil end
	return Ambiguate(name, "none")
end

local function Plain(value)
	if value == nil or issecretvalue(value) then return nil end
	return value
end

-- A table the game answered with, or nil where it withheld it.
local function Given(value)
	if issecretvalue(value) or type(value) ~= "table" then return nil end
	return value
end

local CLASSES = {}
for _, c in ipairs(Shy.Classes()) do CLASSES[c.name] = c.class end

-- The friends list

-- Someone's entry, as this read of the lists finds them: the one they had, said afresh. (A read keeps each entry
-- and lets go only of who is no longer online: nothing is made for who stays.)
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

-- Your guild, as its club has it (withheld in some fights: then those read before stand): every member online
-- in the game but you, joined to a friend's entry where they are one.
local guildmates = {}
-- What is known of the guild between reads. Its members are listed, and each one's table read, only at the first
-- read, when the game says one joined or left, and SWEEP seconds apart. Between those, a read asks only after
-- those who can show on the map (in the game, not on their phone): the game says as each comes and goes.
local guild = {
	club = nil, ids = nil,   -- the guild's club and its members' ids, as last listed (nil: to list again)
	on = {},                 -- id -> true: in the game at the last word of them
	byId = {},               -- id -> index in guildmates
	dirtyIds = {},           -- id -> true (came online) | false (went offline), for incremental presence updates
	fullDirty = false,       -- full online refresh owed (GUILD_ROSTER_UPDATE)
	at = -math.huge,         -- when they were last listed
	SWEEP = 300,
	classes = {},            -- classID -> the game's class info (the same all session)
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
	-- (Each member online in a record kept from read to read.)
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

-- A Battle.net friend's game account in this game, online in this region. The one the list leads with may be
-- another game's, or another of their accounts: every one of theirs is looked at.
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

-- The n-th record of a list's last read (kept from read to read).
local function Record(list, n)
	local r = list[n]
	if not r then
		r = {}
		list[n] = r
	end
	return r
end

-- The friends list, as the game has it now: who is online.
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

-- The Battle.net friends list: who is in this game, and through which game account.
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

-- Every list's last read joined into the entries: the friends list first, the Battle.net list filling what it
-- left out, then the guild. (No game call: a change to one list never reads the others again.)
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

-- Reads the lists that changed: the guild's members no sooner than GUILD_READ after the last read, a large guild
-- being a thousand members asked one by one (force: every list, now, whatever the last read).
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
	if force or (roster.guildDirty and now - roster.guildAt >= GUILD_READ) then
		if force or not (UnitOnTaxi and UnitOnTaxi("player") == true and guild.ids and guild.fullDirty and next(guild.dirtyIds) == nil) then
			roster.guildDirty, roster.guildAt = false, now
			ReadGuild()
		end
	end
	Join()
	-- (No longer on the lists or online: let go.)
	for name, e in pairs(online) do
		if e.read ~= roster.read then online[name] = nil end
	end
	-- (Gone offline: what their copy said is let go, and they are asked afresh when they are back.)
	for name in pairs(asked) do
		if not online[name] then asked[name] = nil end
	end
	for name in pairs(places) do
		if not online[name] then places[name] = nil end
	end
	plan.dirty = true
	Pending()
end

-- A list of the friends changed: read at the next read.
local function Owe(which)
	roster[which] = true
	roster.dirty = true
end

-- A Battle.net friend the game says changed: only that index is read from Battle.net and updated in place,
-- never re-reading the entire Battle.net friends list unless the index is new.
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

-- The lists read again if they changed since, no sooner than READ after the last read.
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
	local guildDue = roster.guildDirty and now - roster.guildAt >= GUILD_READ
		and not (UnitOnTaxi and UnitOnTaxi("player") == true and guild.ids and guild.fullDirty and next(guild.dirtyIds) == nil)
	if (roster.dirty or guildDue) and now - roster.at >= roster.READ then
		Roster()
	elseif bnUpdated then
		roster.dirty = true
		if now - roster.at >= roster.READ then Roster() end
	end
end

-- Asks the server for the list (the game fills it only when its own window asks).
local function Fresh(soon)
	local now = GetTime()
	if now - freshAt < (soon and SOON or FRESH) then return end
	freshAt = now
	C_FriendList.ShowFriends()
	if T.db.guild and IsInGuild() then C_GuildInfo.GuildRoster() end
end

-- Messages

-- One word of a kind waits for each friend: a place said again takes the place of the one still waiting, and an
-- ask and a goodbye don't wait together (the later one stands).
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

-- What waits for someone, of a kind, let go.
local function Unsay(to, kind)
	for i = #queue, 1, -1 do
		if queue[i].to == to and queue[i].kind == kind then
			local item = table.remove(queue, i)
			RecycleItem(item)
		end
	end
end

-- An ask the game took: counted. (One it dropped was never heard: it says nothing about their copy.) Asked again
-- after being left alone, and still no word: left alone twice as long.
local function Asked(name, now)
	local a = asked[name]
	if not a then
		a = { count = 0 }
		asked[name] = a
	end
	a.at, a.count = now, (a.says and 0 or a.count) + 1
	if not a.says and a.count > 2 then a.quiet = math.min(QUIET_MOST, (a.quiet or QUIET) * 2) end
end

-- What is said next: asks and goodbyes first (they are few), then your place to the guild (one word for many),
-- then a place to one friend (said late, it is said newer).
local function Next()
	local guild, place
	for i, item in ipairs(queue) do
		if item.kind ~= "place" then return i end
		if item.to == GUILD then guild = guild or i else place = place or i end
	end
	return guild or place
end

-- Says what waits, as many as there is room for. The game's answer to each send decides: taken, it is done; dropped
-- for now, it waits at the head and nothing more is said for a moment; refused for good, it is let go. How fast
-- follows those answers: a step faster after a run the game took with more still waiting, back to the start when
-- it drops one for being too many (and no faster than short of that rate for a while).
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

-- Where we are, as the world has it, and the map we are on.
local function Here()
	local continent, n, w = Shy.Here(true)
	if not continent then return nil end
	return continent, n, w, (Shy.HereOn())
end

-- Whether someone asking is answered: a friend while you share, a guild member while you share with your guild.
local function Answered(name)
	local e = online[name]
	return e ~= nil and ((e.friend and T.db.share) or (e.guild and T.db.shareGuild)) == true
end

-- Whether what you say on the guild's channel reaches them: you share with your guild, and their copy hears it there.
local function Covered(name)
	return able[name] == true and T.db.shareGuild == true and IsInGuild() == true
end

local function Clamp(value, least, most)
	return math.max(least, math.min(most, value))
end

-- Your place whispered to whoever looks and isn't covered by the guild's word. Each is said it in turn, as fast as
-- words go out: with many looking each hears less often, and is told how long the place holds.
local function Answer(force)
	local now, count = GetTime(), 0
	for name, until_ in pairs(lookers) do
		if until_ < now or not Answered(name) or Covered(name) then lookers[name] = nil else count = count + 1 end
	end
	if count == 0 then return end
	local c, n, w, map = Here()
	local moved = c and (c ~= last.c or math.abs(n - last.n) + math.abs(w - last.w) > MOVED)
	local due = now - last.at >= (moved and SAY or STILL)
	if not (force or due) then return end
	local keep = math.ceil(Clamp(CAST.KEEP * math.max(STILL, count / pace.rate), STALE, KEEP_MOST))
	local text = c and ("at\t%d\t%.1f\t%.1f\t%d\t%d"):format(c, n, w, map, keep) or "away"
	if not force and text == last.text and now - last.at < STILL then return end
	last.c, last.n, last.w, last.at, last.text = c, n, w, now, text
	for name in pairs(lookers) do Send(text, name, "place") end
end

-- Who else says their place to the guild now: those whose last holds still.
local function Count(now)
	local sharers = 0
	for name, till in pairs(cast.heard) do
		if till > now then sharers = sharers + 1 else cast.heard[name] = nil end
	end
	cast.sharers, cast.counted = sharers, now
	if sharers > 0 then cast.most = sharers end
end

-- Seconds between two of your places while moving: the guild says CAST.RATE a second together at the most, so
-- each copy waits its share of that.
local function Gap()
	return math.max(CAST.SAY, (cast.sharers + 1) / CAST.RATE)
end

-- Your place said to the guild, while someone of it looks and you share with it: as you move, a gap apart; standing,
-- a heartbeat apart (once more a gap after you stop, so the last said is where you stand). The first is spread over
-- a moment by chance, so a guild that all hears one ask doesn't all answer at once.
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
	local c, n, w, map = Here()
	local moved = c ~= cast.c or (c ~= nil and math.abs(n - cast.north) + math.abs(w - cast.west) > MOVED)
	local gap = Gap()
	local heart = math.max(CAST.STILL, gap * CAST.HEART)
	if now - cast.at < ((moved or cast.moving) and gap or heart) then return end
	local keep = math.ceil(Clamp(CAST.KEEP * heart, STALE, KEEP_MOST))
	local text = c and ("at\t%d\t%.1f\t%.1f\t%d\t%d"):format(c, n, w, map, keep) or ("away\t%d"):format(keep)
	cast.c, cast.north, cast.west, cast.at, cast.moving, cast.text = c, n, w, now, moved, text
	Send(text, GUILD, "place")
end

-- Asks every online friend, or one: those whose copy has spoken first (only so many words go out at once). Your
-- guild is asked once, on its channel; a friend whose place comes that way needs no ask of their own. With many
-- to ask the asks come further apart, and each says how long it holds.
local function Ask(only)
	local now = GetTime()
	if not only then askedAt = now end
	local watch = not only and T.db.guild == true and IsInGuild() == true and #guildmates > 0
	local known, others = ask.known, ask.others
	local nk, no = 0, 0
	for name, e in pairs(online) do
		if only == name or (not only and e.friend and T.db.friends) then
			local a, at = asked[name], places[name]
			-- Asked twice and never a word: left alone for a while.
			local quiet = a and not a.says and a.count >= 2 and now - a.at < (a.quiet or QUIET)
			-- (Heard on the guild's channel, where our own ask keeps them saying it.)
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
	-- (The guild's words first: they reach the most. "look" is for copies from before the guild's word.)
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

-- What someone's copy said of them: where they are (for `keep` seconds), that no map shows them, or that they
-- don't share. guild: said on the guild's channel.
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

local function Heard(msg, name)
	local kind, c, n, w, m, keep = strsplit("\t", msg)
	if kind == "look" then
		local now = GetTime()
		local hold = Clamp(tonumber(c) or LOOKED, LOOKED, HOLD_MOST)
		if Covered(name) then
			-- (They hear the guild's word: it is kept going for them, and nothing is whispered.)
			cast.watched = math.max(cast.watched, now + hold)
			lookers[name] = nil
			Wake()
		elseif Answered(name) then
			lookers[name] = now + hold
			Answer(true)
			Wake()
		elseif online[name] and online[name].friend then
			-- (A friend, and you don't share: their copy is told so, where a silence would read as no copy at all.)
			Send("no", name, "place")
			Wake()
		end
	elseif kind == "done" then
		lookers[name] = nil
	elseif kind == "at" or kind == "away" or kind == "no" then
		Said(name, kind, c, n, w, m, keep)
	end
end

-- What is known of a friend's copy, by what it has said:
--   "placed"   it says where they are            "stale"    it did, a while ago
--   "away"     it answers from where no map shows (a dungeon)
--   "closed"   it answers, and they don't share where they are
--   "silent"   asked twice and no word: no copy, or you aren't on their friends list
--   nil        nothing known yet (not asked, or asked a moment ago)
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

-- ... and that in words, where there is something to say about a friend not on the map.
local SAYS = {
	away = "They're somewhere the map can't show, like a dungeon",
	closed = "They use ShyMaps but don't share where they are",
	silent = "No answer from them. They may not use ShyMaps, or you aren't on their friends list",
}
function Friends.Says(name)
	return SAYS[Friends.Knows(name)]
end

-- Someone the list doesn't have yet: the list is asked for again, and their look kept until it comes.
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
	-- (Someone not read yet: the lists may have them now.)
	if not online[name] then Current() end
	if channel == "GUILD" then
		if Shy.IsMe(sender) then return end
		local e = online[name]
		local kind, c, n, w, m, keep = strsplit("\t", msg)
		if kind == "watch" then
			-- Someone of the guild looks, and their copy hears places said here.
			able[name] = true
			if T.db.shareGuild then
				cast.watched = math.max(cast.watched, GetTime() + Clamp(tonumber(c) or LOOKED, LOOKED, HOLD_MOST))
				-- (Whispered until now: the guild's word covers them.)
				lookers[name] = nil
				Unsay(name, "place")
				Wake()
			end
		elseif msg == "look" then
			-- (A copy from before the guild's word is answered by whisper; one that also said "watch" is covered. One
			-- from a member not read yet waits for the next.)
			if e and e.guild and not Covered(name) then Heard(msg, name) end
		elseif kind == "at" or kind == "away" or kind == "off" then
			-- Their place, said to the guild. (Counted whoever they are: it sets how often we say ours.)
			if kind == "away" then keep = c end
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

-- Where a friend is, as words and as the map shown has it

-- A friend's place as shares of a map (the one shown, or `map`).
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

-- The zone they answered from, else the one the friends list gives. (at, e: theirs, where the caller has them.)
local function Where(name, at, e)
	at = at or places[name]
	local info = at and at.map and Shy.MapInfo(at.map)
	if info and info.name then return info.name end
	e = e or online[name]
	local area = e and e.area
	if area and area ~= "" then return area end
	return nil
end

local function Yards(at)
	local c, n, w = Here()
	if not (c and at and at.c == c) then return nil end
	return math.sqrt((at.n - n) ^ 2 + (at.w - w) ^ 2)
end

-- How to turn an up arrow toward them (counter-clockwise radians), from where we face.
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

-- The zone a friend's place names, for one the list places but who doesn't answer: by the zone's map name or its
-- area's, which the list may say instead.
local function ZoneNamed(name)
	local zone = Shy.Zone
	return zone and zone.Named(name) or nil
end

-- What a friend can be asked for

local function Whisper(e)
	if not e then return end
	if e.tell then
		ChatFrameUtil.SendTell(e.tell)
	elseif e.account then
		ChatFrameUtil.SendBNetTell(e.account)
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

-- The map flies to them (to their zone, when they don't answer but the list places them).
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

-- Following: the game's waypoint arrow stands on them, moved as they move; asked for while followed
-- even with the map closed. Stops when they go quiet or offline, or when the pin is moved or taken away.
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

-- The pin went elsewhere, or away: whoever moved it has the arrow now.
local function PinMoved()
	if not (followed and set) or Shy.UI.PinBorrowed() then return end
	local point = C_Map.GetUserWaypoint()
	local pos = point and point.position
	if not (pos and point.uiMapID == set.map and math.abs(pos.x - set.x) < 1e-3 and math.abs(pos.y - set.y) < 1e-3) then
		Unfollow()
	end
end

-- The hover, the click and the menu, for a pin or a row (its `name`)

-- Where someone of your group is, as the game has it: { c, n, w, map, at }, as a friend's copy says theirs.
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

-- Who a pin or a row stands for and where they are: name, entry, place. A friend or a guild member as the lists and
-- their copy have them. Someone of your group (owner.unit; owner.who names them where the dot wears no name) is
-- read off their unit where no list has them, and their place is the game's own.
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
	if lookers[name] then rows[#rows + 1] = { glyph = "star", text = "Looking at your map too" } end
	if followed == name then rows[#rows + 1] = { glyph = "up", text = "The arrow follows them", lit = true } end
	local age = at and GetTime() - at.at
	if age and age > FADE then rows[#rows + 1] = { glyph = "clock", text = "Last heard " .. Ago(age) .. " ago", quiet = true } end
	if not at and not owner.unit and not UnitInParty(name) then
		-- (Why they aren't on the map, only where their copy's own word, or its silence when asked, says it.)
		local knows, says = Friends.Knows(name), Friends.Says(name)
		if knows == "away" then
			rows[#rows + 1] = { text = says, quiet = true }
		else
			rows[#rows + 1] = { text = says and ("Somewhere in their zone. " .. says) or "Somewhere in their zone", quiet = true }
		end
	end
	if #rows > 0 then content.sections = { { rows = rows } } end
	content.hints = { { "left", owner.rim and "Show them" or "Whisper" }, { "right", "More" } }
	Shy.Hover.Show(owner, content)
end

-- Who a place can be shared with (Shy.Way.Share): how a friend's copy is reached, a whisper or their
-- Battle.net game account (and the account itself, for a whisper to a friend with no copy).
local function To(name, e)
	e = e or online[name]
	if not e then return nil end
	if e.bnet then return { bnet = e.bnet, account = e.bnetAccount, name = name } end
	if e.tell then return { tell = e.tell, name = name } end
	return nil
end

-- Every friend online as someone to share a place with: { label, class, uses, to }; uses: their copy has
-- answered this session (they stand first; the rest get the pin as a whisper if no copy answers).
function Friends.Targets()
	local list = {}
	for name, e in pairs(online) do
		local to = e.friend and To(name)
		if to then
			local a = asked[name]
			list[#list + 1] = { label = name, class = e.class, uses = (a ~= nil and a.says ~= nil) or Placed(name), to = to }
		end
	end
	-- Those whose copy answers first, each by name.
	table.sort(list, function(a, b)
		if a.uses ~= b.uses then return a.uses end
		return a.label < b.label
	end)
	return list
end

-- A friend's rows for sharing a place with them: your pin, and where you stand. None while ShyWay is off.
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

-- (Someone of your group is in it and on the map already, and their place is the game's own: no invite, and the
-- arrow and the map's flight only for one a list has, whose copy says where they are.)
local function Menu(owner)
	local name, e = Who(owner)
	if not e then return end
	local at = places[name]
	local following = followed == name
	-- (Whisper is the main row. Following is a tick, on while the arrow follows them.)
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

-- Every friend online: those who answer first, each by name.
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

-- A pin for someone on the map: one nobody stands on, or a new one.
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

-- A pin waiting at the rim: over the window (never on the overlay), the same dot and name, a caret pointing out.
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

-- Stands a waiting pin where the line from the port's middle toward (px, py), port units, meets the
-- rect RIM_IN inside its edge; the caret outward, the name inward.
local function AtRim(pin, px, py, pw, ph)
	-- (Where it stood: nothing to set.)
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

-- Where someone stands on the map shown, as shares of it, in view or not: their place while it holds (at), else
-- the middle of the zone the lists give; nil on another world.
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

-- The guild's badge for a zone: a quiet dot with how many of your guild are there, its hover naming them (the
-- first BADGE_ROWS, and how many more).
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

-- Who stands where on the map shown: worked out when something changed (the lists, a place heard or run out, the
-- map, a setting, your group), never while the map only moves. Friends stand each as a pin, where they are or dim
-- at their zone's middle. Guild members who aren't friends stand where they say they are; the quiet ones gather
-- as their zones' badges, and so do the others where a continent's map would hold more than CROWD of them.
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
				-- (At the rim, in this order: whoever the arrow follows, friends who say where they are, friends, the guild.)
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
		-- A badge stands in the middle of those who say where they are, else of its zone.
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

-- Lays what is planned, each beat and on every pan and zoom: on the map in view, else at the rim (RIM_MOST at the
-- most, friends first). Only what changed is set: a pan moves the map under its pins, and they are told nothing.
local function Lay()
	local port = View.Port()
	local now = GetTime()
	plan.gen = plan.gen + 1
	local gen, waiting, shown, nextFade = plan.gen, 0, 0, math.huge
	if port and plan.n + plan.nb > 0 then
		-- (A place has run out: who stands where is worked out again at the next beat.)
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

-- Worked out and laid at once (the map opened, closed or turned; a setting changed).
local function Draw()
	Plan()
	Lay()
end

-- The plate

-- The beat: answers while someone looks, asks while our map is open (or someone is followed), the
-- paced queue, and the map's drawing.

-- Whether anything wants the lists now: the map open with friends or the guild on it, someone else asking where
-- friends are (List), a friend looking at us or asking first, or one followed. Else a change waits until something does.
local function Needed()
	return (View.IsOpen() and (T.db.friends or T.db.guild) == true) or GetTime() < wanted or next(lookers) ~= nil
		or next(pending) ~= nil or followed ~= nil
end

local function Beat()
	local now = GetTime()
	-- (The lists are read only while something wants them.)
	if Needed() then
		if roster.guildDirty and now - roster.guildAt >= GUILD_READ then Roster() else Current() end
	end
	Answer(false)
	Cast()
	-- (Asked while the map is open, and for a while after something else asked where they are: List.)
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
	-- (No longer asking: their copies are told, once.)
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
		local guildDue = roster.guildDirty and now - roster.guildAt >= GUILD_READ
			and not (UnitOnTaxi and UnitOnTaxi("player") == true and guild.ids and guild.fullDirty and next(guild.dirtyIds) == nil)
		local fast = #queue > 0 or next(lookers) ~= nil or next(pending) ~= nil or cast.on
			or roster.dirty or guildDue or next(roster.bn) ~= nil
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

-- What is going on, for the copy box (/shy maps friends).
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

-- For other addons (Shy.addons.Maps:Friends()): every friend online, { name, level, className, class, zone,
-- map, x, y, placed }: on `map` at x, y (shares) where they answered from, else at the middle of the zone
-- the friends list gives (placed false); no map when neither is known. says: why one isn't placed, where their copy's
-- own word or its silence when asked says it (nil while nothing is known). Whoever lists them wants to know where
-- they are: they are asked for a while from now, as the open map asks.
function Friends.List()
	if T.db.friends then
		wanted = GetTime() + LOOKED
		Wake()
	end
	-- (The lists as they are now: changes heard while nothing wanted them were left until now.)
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
	-- (Their copies are told we stopped asking at the next beat: Beat.)
	Close = Draw,
	Map = Draw,
	-- (A zoom or a pan moves the map under what is planned: laid again, and nothing worked out.)
	Scale = Lay,
	Pan = Lay,
	Use = function(on)
		if not on then Draw() end
	end,
})

ns.OnApply(function()
	Roster(true)
	-- (No longer sharing with the guild while it listens: it is told, once.)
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

-- The lists are read at the next beat, however many of these come at once.
local LISTS = { FRIENDLIST_UPDATE = true, BN_CONNECTED = true, BN_DISCONNECTED = true, BN_FRIEND_LIST_SIZE_CHANGED = true,
	BN_FRIEND_INFO_CHANGED = true, BN_FRIEND_ACCOUNT_ONLINE = true, BN_FRIEND_ACCOUNT_OFFLINE = true, GUILD_ROSTER_UPDATE = true }
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
Shy.Entered(events)
events:RegisterEvent("USER_WAYPOINT_UPDATED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
for event in pairs(LISTS) do events:RegisterEvent(event) end
-- (The guild's members: one comes or goes from the game, or joins or leaves. ReadGuild.)
local CLUB = { CLUB_MEMBER_PRESENCE_UPDATED = true, CLUB_MEMBER_ADDED = true, CLUB_MEMBER_REMOVED = true }
for event in pairs(CLUB) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, index, member, presence)
	if event == "BN_FRIEND_INFO_CHANGED" and not issecretvalue(index) and type(index) == "number" then
		-- (One friend: looked at alone, unless their list is owed a read already.)
		if not roster.bnDirty then roster.bn[index] = true end
		if Needed() then Wake() end
	elseif CLUB[event] then
		-- (index: the club. Only your guild's, and only once it is known.)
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
		-- (Someone of your group stands as your group does: Units.lua.)
		plan.dirty = true
	else
		-- (Each list owed its own read: a guild that changes all the time never reads the friends lists again.)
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
