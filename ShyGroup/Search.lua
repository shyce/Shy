-- Finds people with Who searches (S.who), and groups and players with Group Finder searches (S.finder).
--
-- The game only allows either one from a click or key. The server returns up to 50 Who results, and ignores a search
-- sent too soon after the last. Blizzard's Who window opens whenever results arrive, so we stop it listening while ours
-- are on the way.

local ADDON, ns = ...
local T, D = ns.T, ns.Data
local S = {}
ns.Search = S

-- All in seconds.
local WHO_WAIT = 5        -- between Who searches
local WHO_TIMEOUT = 6     -- with no answer by then, the server ignored it
local WHO_KEEP = 600      -- how long a Who result stays in the list
local FINDER_TIMEOUT = 8
local LOOK_WAIT = 5       -- between Group Finder searches
local LOOK_FRESH = 60     -- don't search the same category again this soon, unless you press Refresh

-- state   idle, searching, done or silent (no answer)
-- zone    the zone the last search was limited to
-- wide    for a run in a zone: the next search looks everywhere instead of only there
S.who = { state = "idle", list = {}, found = 0, total = 0, zone = nil, wide = false }
-- state   idle, searching, done or failed
-- kind    the category searched, nil if it was narrower than one
-- when    time() of the results
-- owed    a category picked in a way that can't search. The player has to press Refresh
S.finder = { state = "idle", all = {}, kind = nil, when = nil, owed = nil }

-- Who

local whoSent, whoPending = -WHO_WAIT, false
local finderSent = -LOOK_WAIT

-- Returns nil for a secret or empty value.
local function Open(value)
	if value == nil or issecretvalue(value) or value == "" then return nil end
	return value
end

-- The area each player was last seen in, from Who results and listings. It isn't saved, and starts over when it's full.
local where, whereKept = {}, 0
local WHERE_MOST = 500
local function Saw(name, area)
	if not (name and area) then return end
	if not where[name] then
		if whereKept >= WHERE_MOST then
			wipe(where)
			whereKept = 0
		end
		whereKept = whereKept + 1
	end
	where[name] = area
end
S.Saw = Saw

-- The zones of friends and guildmates who are online. It's only read again when S.Where needs it after a change.
local roster = { places = {}, stale = true }
-- Leaves out the mobile app, where a zone means nothing.
local ONLINE = { "Online", "Away", "Busy" }

local function Keep(name, area)
	name, area = Open(name), Open(area)
	if name and area then roster.places[ns.Short(name)] = area end
end

local function ReadRoster()
	roster.stale = false
	local places = roster.places
	wipe(places)
	for i = 1, C_FriendList.GetNumFriends() do
		local info = C_FriendList.GetFriendInfoByIndex(i)
		if info and not issecretvalue(info) and not issecretvalue(info.connected) and info.connected then Keep(info.name, info.area) end
	end
	local club = IsInGuild() and C_Club.GetGuildClubId()
	if club and not issecretvalue(club) then
		local online = {}
		for _, key in ipairs(ONLINE) do online[Enum.ClubMemberPresence[key]] = true end
		for _, member in ipairs(C_Club.GetClubMembers(club) or {}) do
			local info = C_Club.GetMemberInfo(club, member)
			local presence = info and not issecretvalue(info) and info.presence
			if presence and not issecretvalue(presence) and online[presence] and not info.isSelf then Keep(info.name, info.zone) end
		end
	end
end

-- Returns the area someone is in, or was last seen in. nil if we don't know.
function S.Where(name)
	if not name then return nil end
	if roster.stale then ReadRoster() end
	return roster.places[name] or where[name]
end

local function BlizzardWhoList()
	return LFGWhoListFrame   -- nil until Blizzard's Group Finder has loaded
end

-- Who results don't say which search they're for, and the player or another addon can search too. So we never search
-- while one of theirs is waiting, and give up on ours if they send one.
--   sending   true while we call SendWho, so the hook knows it's ours
--   foreign   GetTime() of theirs, until its results come
local who = { sending = false, foreign = nil }

-- Gives Who results back to Blizzard's window. SetWhoToUi(false) sends them to chat.
local function ReleaseWho()
	whoPending = false
	local theirs = BlizzardWhoList()
	if theirs then theirs:RegisterEvent("WHO_LIST_UPDATE") end
	C_FriendList.SetWhoToUi(theirs ~= nil and theirs:IsShown())
end

-- Runs after every SendWho, ours or not.
local function Sent()
	whoSent = GetTime()
	if who.sending then return end
	who.foreign = GetTime()
	if whoPending then
		ReleaseWho()
		S.who.state = "idle"
		ns.Changed()
	end
end

local function OnWho()
	if not whoPending then
		who.foreign = nil
		return
	end
	-- Add to the list instead of replacing it, so you can search for tanks and then healers.
	local who = S.who
	local byName = {}
	for _, c in ipairs(who.list) do byName[c.name] = c end
	local count, total = C_FriendList.GetNumWhoResults()
	for i = 1, count do
		local info = C_FriendList.GetWhoInfo(i)
		if info then
			local name = ns.Short(info.fullName)
			local c = byName[name]
			if not c then
				c = { name = name }
				byName[name] = c
				who.list[#who.list + 1] = c
			end
			c.class, c.level, c.area = Open(info.filename), Open(info.level), Open(info.area)
			c.guild = Open(info.fullGuildName)
			c.busy = D.IsInstanceArea(c.area)
			c.seen = time()
			Saw(name, c.area)
		end
	end
	for i = #who.list, 1, -1 do
		if time() - who.list[i].seen > WHO_KEEP then table.remove(who.list, i) end
	end
	who.found, who.total = count, total
	who.state = "done"
	ReleaseWho()
	ns.Changed()
end

-- Seconds until we can send a Who. S.WhoWait rounds it up.
function S.WhoLeft()
	local left = WHO_WAIT - (GetTime() - whoSent)
	if who.foreign then
		local out = WHO_TIMEOUT - (GetTime() - who.foreign)
		if out <= 0 then who.foreign = nil else left = math.max(left, out) end
	end
	return math.max(0, left)
end

function S.WhoWait()
	return math.ceil(S.WhoLeft())
end

-- Returns the Data entry and map ID of a run's zone, or nil if the run isn't for a zone or a quest in one.
function S.RunZone(run)
	local d = run and D.byKey[run.key]
	if not (d and d.kind == "zone") then return nil end
	local map = Shy.Zone and Shy.Zone.Named(d.name)
	if map then return d, map end
end

-- Returns whether an area name is the run's zone. Compares maps too, because one zone can have two names.
function S.InRunZone(run, area)
	local d, map = S.RunZone(run)
	if not d or area == nil or issecretvalue(area) then return false end
	return area == d.name or Shy.Zone.Named(area) == map
end

-- Searches the run's level range.
--   role   only classes that can play it
--   zone   { d, map } from S.RunZone, to only search there
local function SendWho(run, role, zone)
	if whoPending or S.WhoWait() > 0 then return end
	local skip = {}
	local picked = run.classes and next(run.classes) and run.classes
	for _, c in ipairs(Shy.Classes()) do
		if (role and not D.CanFill(c.class, role)) or (picked and not picked[c.class]) then skip[#skip + 1] = c.id end
	end
	local theirs = BlizzardWhoList()
	if theirs then theirs:UnregisterEvent("WHO_LIST_UPDATE") end
	C_FriendList.SetWhoToUi(true)
	-- `classIDs` are the classes to leave out. Empty `uiMapIDs` means every zone.
	who.sending = true
	C_FriendList.SendWho(run.min .. "-" .. run.max, Enum.SocialWhoOrigin.Social,
		{ classIDs = skip, raceIDs = {}, uiMapIDs = zone and { zone.map } or {} })
	who.sending = false
	whoSent, whoPending = GetTime(), true
	S.who.state, S.who.role, S.who.zone = "searching", role, zone and zone.d.name or nil
	C_Timer.After(WHO_TIMEOUT, function()
		-- The time check is for when a newer search is waiting by now.
		if whoPending and GetTime() - whoSent >= WHO_TIMEOUT - 0.1 then
			S.who.state = "silent"
			ReleaseWho()
			ns.Changed()
		end
	end)
end

-- Group Finder

local function Searching()
	local finder = S.finder
	finder.state = "searching"
	finderSent = GetTime()
	C_Timer.After(FINDER_TIMEOUT, function()
		if finder.state == "searching" and GetTime() - finderSent >= FINDER_TIMEOUT - 0.1 then
			finder.state = "failed"
			ns.Changed()
		end
	end)
end

-- Searches for the run's place only. That leaves `kind` nil, so the next S.Look won't count these results as fresh.
local function SendFinder(run)
	local d = D.byKey[run.key]
	local info = d and C_LFGList.GetActivityInfoTable(d.ids[1])
	if not info or S.finder.state == "searching" or GetTime() - finderSent < LOOK_WAIT then return end
	C_LFGList.Search(info.categoryID, 0, 0, nil, false, nil, d.ids)
	S.finder.kind = nil
	Searching()
end

-- Returns the category to search: the one the player picked, else the run's, else dungeons.
function S.Kind()
	local kind = ns.char.kind
	if kind and D.category[kind] then return kind end
	local run = ns.Run.Get()
	local d = run and D.byKey[run.key]
	if d and D.category[d.kind] then return d.kind end
	if D.category.dungeon then return "dungeon" end
	return D.kinds[1] and D.kinds[1].kind or "dungeon"
end

-- Seconds until we can search the Group Finder again.
function S.LookLeft()
	return math.max(0, LOOK_WAIT - (GetTime() - finderSent))
end

-- Searches the Group Finder for everything in a category. Returns true if it did. `force` searches even if the results
-- are fresh.
function S.Look(kind, force)
	if not ns.Listing.Available() then return false end
	-- Picking a menu row with the gamepad doesn't count as a click. The game would block the search and show an addon
	-- error, so leave it for the Refresh button.
	if Shy.UI.PadNavPress and Shy.UI.PadNavPress() then
		S.finder.owed = kind
		ns.Changed()
		return false
	end
	local categoryID = D.category[kind]
	if not categoryID or S.finder.state == "searching" then return false end
	local since = GetTime() - finderSent
	if since < LOOK_WAIT then return false end
	if not force and kind == S.finder.kind and since < LOOK_FRESH then return false end
	C_LFGList.Search(categoryID, 0, 0, nil, false, nil, C_LFGList.GetAvailableActivities(categoryID))
	S.finder.kind, S.finder.owed = kind, nil
	Searching()
	ns.Changed()
	return true
end

-- For clicks and keys that open the window or change tabs.
function S.Auto()
	return S.Look(S.Kind(), false)
end

-- Returns a listing in the same shape as a chat post in Board.lua, or nil if it's secret, yours, or for something we
-- don't know.
local function Read(resultID)
	local info = C_LFGList.GetSearchResultInfo(resultID)
	if not info or issecretvalue(info) or issecretvalue(info.leaderName) or issecretvalue(info.numMembers) then return nil end
	if not info.leaderName or info.isDelisted or info.hasSelf then return nil end
	local keys, seen, size = {}, {}, 0
	for _, id in ipairs(info.activityIDs) do
		local d = D.byActivity[id]
		if d and not seen[d] then
			seen[d] = true
			keys[#keys + 1] = d.key
			size = math.max(size, d.size)
		end
	end
	if #keys == 0 then return nil end

	local solo = info.numMembers == 1
	local leader = C_LFGList.GetSearchResultLeaderInfo(resultID)
	if issecretvalue(leader) then leader = nil end
	local roles = {}
	local have, open   -- by role: spots filled and spots open. Groups only
	if solo then
		local offered = leader and leader.lfgRoles
		if offered then roles.tank, roles.healer, roles.dps = offered.tank or nil, offered.healer or nil, offered.dps or nil end
	else
		local counts = C_LFGList.GetSearchResultMemberCounts(resultID)
		if counts and not issecretvalue(counts) then
			-- Members without a role count as DPS.
			have = { tank = counts.TANK or 0, healer = counts.HEALER or 0, dps = (counts.DAMAGER or 0) + (counts.NOROLE or 0) }
			open = { tank = counts.TANK_REMAINING or 0, healer = counts.HEALER_REMAINING or 0, dps = counts.DAMAGER_REMAINING or 0 }
			roles.tank = open.tank > 0 or nil
			roles.healer = open.healer > 0 or nil
			roles.dps = open.dps > 0 or nil
		end
	end
	local downs   -- how many bosses are dead
	if not solo then
		local defeated = C_LFGList.GetSearchResultEncounterInfo(resultID)
		downs = defeated and not issecretvalue(defeated) and #defeated or 0
	end
	local comment, age, style = info.comment, info.age, info.generalPlaystyle
	local text = comment and not issecretvalue(comment) and comment or ""
	Saw(ns.Short(info.leaderName), leader and Open(leader.areaName))
	return {
		finder = true,
		id = resultID,
		have = have,
		open = open,
		style = style and not issecretvalue(style) and style or nil,
		downs = downs,
		friendly = info.newPlayerFriendly or nil,
		guild = (info.numGuildMates or 0) > 0 or nil,
		friends = (info.numBNetFriends or 0) + (info.numCharFriends or 0) > 0 or nil,
		name = ns.Short(info.leaderName),
		class = leader and Open(leader.classFilename),
		level = leader and Open(leader.level),
		kind = solo and "lfg" or "lfm",
		keys = keys,
		roles = roles,
		count = info.numMembers,
		size = size,
		area = leader and Open(leader.areaName),
		comment = comment,
		text = text,
		foreign = text ~= "" and ns.Parse.Foreign(text, GetLocale()) or false,
		channel = "the Group Finder",
		last = time() - (age and not issecretvalue(age) and age or 0),
	}
end

local FROM_GAME = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }

-- Returns a listed group's members. Empty for groups over 10.
function S.Members(post)
	local out = {}
	if not post.id or post.count > 10 then return out end
	for i = 1, post.count do
		local m = C_LFGList.GetSearchResultPlayerInfo(post.id, i)
		if m and not issecretvalue(m) and m.name and not issecretvalue(m.name) then
			local role = Open(m.assignedRole)
			out[#out + 1] = { name = ns.Short(m.name), class = Open(m.classFilename), level = Open(m.level), area = Open(m.areaName),
				role = role and FROM_GAME[role], leader = not issecretvalue(m.isLeader) and m.isLeader == true }
			Saw(out[#out].name, out[#out].area)
		end
	end
	return out
end

-- Returns the names of the bosses a listed group has killed.
function S.Defeated(post)
	local list = post.id and C_LFGList.GetSearchResultEncounterInfo(post.id)
	if not list or issecretvalue(list) then return {} end
	return list
end

-- Also runs for searches we didn't send: ones made in Blizzard's window, and the one it does when you get listed.
local function OnFinder(failed)
	local finder = S.finder
	wipe(finder.all)
	finder.state = failed and "failed" or "done"
	if not failed then
		finder.when = time()
		local _, results = C_LFGList.GetFilteredSearchResults()
		for _, resultID in ipairs(results) do
			finder.all[#finder.all + 1] = Read(resultID)
		end
	end
	ns.Changed()
end

-- Listings can change many at a time, so wait and read them once.
local finderQueued = false

local function OnFinderChange()
	if finderQueued or S.finder.state ~= "done" then return end
	finderQueued = true
	C_Timer.After(0.5, function()
		finderQueued = false
		if S.finder.state == "done" then OnFinder(false) end
	end)
end

-- Returns every chat post and listing, foreign ones too. Someone with both only gets their chat post.
function S.Everything()
	local all = {}
	for _, post in ipairs(ns.Board.posts) do all[#all + 1] = post end
	for _, post in ipairs(S.finder.all) do
		if not ns.Board.Get(post.name) then all[#all + 1] = post end
	end
	return all
end

-- Returns the posts and listings for one place: groups first, then the newest.
function S.For(key)
	local out = {}
	for _, post in ipairs(S.Everything()) do
		if ns.Board.Readable(post) and ns.Board.About(post, key) then out[#out + 1] = post end
	end
	table.sort(out, function(a, b)
		if a.kind ~= b.kind then return a.kind == "lfm" end
		if a.last ~= b.last then return a.last > b.last end
		return a.name < b.name
	end)
	return out
end

-- Returns how many posts and listings each place has: key -> { groups, players }.
function S.Counts()
	local counts = {}
	for _, post in ipairs(S.Everything()) do
		if ns.Board.Readable(post) then
			for _, key in ipairs(post.keys) do
				local c = counts[key]
				if not c then
					c = { groups = 0, players = 0 }
					counts[key] = c
				end
				if post.kind == "lfm" then c.groups = c.groups + 1 else c.players = c.players + 1 end
			end
		end
	end
	return counts
end

-- Returns the solo players in the Group Finder who want this run.
function S.Listed()
	local out = {}
	local run = ns.Run.Get()
	if not run then return out end
	for _, post in ipairs(S.finder.all) do
		if post.kind == "lfg" then
			for _, key in ipairs(post.keys) do
				if key == run.key then
					out[#out + 1] = post
					break
				end
			end
		end
	end
	return out
end

-- For the Find people button. Runs a Who and a Group Finder search. For a run in a zone, the Who switches between the
-- zone and everywhere each time.
function S.Find(role)
	local run = ns.Run.Get()
	if not run then return end
	local d, map = S.RunZone(run)
	local zone = d and not S.who.wide and { d = d, map = map } or nil
	if S.WhoWait() == 0 and not whoPending then
		SendWho(run, role, zone)
		S.who.wide = d ~= nil and zone ~= nil
	end
	if ns.Listing.Available() then SendFinder(run) end
	ns.Changed()
end

-- Returns the zone the next Who will be limited to, or nil for everywhere.
function S.NextZone()
	local d = S.RunZone(ns.Run.Get())
	return d and not S.who.wide and d.name or nil
end

-- For the Refresh buttons.
function S.Browse()
	S.Look(S.Kind(), true)
end

-- Clears the Who results. Call when the run changes.
function S.Clear()
	wipe(S.who.list)
	S.who.state, S.who.found, S.who.total, S.who.zone, S.who.wide = "idle", 0, 0, nil, false
end

function S.Init()
	local events = CreateFrame("Frame")
	events:RegisterEvent("WHO_LIST_UPDATE")
	events:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
	events:RegisterEvent("LFG_LIST_SEARCH_FAILED")
	events:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
	events:RegisterEvent("FRIENDLIST_UPDATE")
	events:RegisterEvent("GUILD_ROSTER_UPDATE")
	hooksecurefunc(C_FriendList, "SendWho", Sent)
	events:SetScript("OnEvent", function(_, event)
		if event == "FRIENDLIST_UPDATE" or event == "GUILD_ROSTER_UPDATE" then
			roster.stale = true
		elseif event == "WHO_LIST_UPDATE" then
			OnWho()
		elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
			OnFinderChange()
		else
			OnFinder(event == "LFG_LIST_SEARCH_FAILED")
		end
	end)
end
