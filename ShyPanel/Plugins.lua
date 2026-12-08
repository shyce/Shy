-- The base plugins: what stays true (who is online, your gold, where you are, the frame rate, the latency, the clock)
-- and what needs you (gear wearing out, bags filling, mail, PvP). Every one reads the family's one reading of it
-- (Shy.Facts, Shy.Money) where there is one. A part that knows more tells it over these (Shy.Panel): ShyBags opens your
-- gold, bags and mail, ShyQuest leads you to a mailbox. A hover says what the bar can't: who is online, which piece is
-- worn, how long you stay flagged.
--
-- People: names in their class's color, levels in the color of how they stand to yours. A click on friends or guild
-- lists who is online: a click on a name whispers them, a right click invites them. The guild goes by rank.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors
local Facts, Panel, Theme = Shy.Facts, Shy.Panel, Shy.Theme

local K = {
	text = 9,                -- the gold's coins, at the bar's words' size
	worn = 40, broken = 20,  -- durability, in percent: said from here, and red from here
	slow = 20,               -- frames a second: gold under this
	lag = 200, lost = 400,   -- latency in ms: gold from here, red from here
	names = 14,              -- people a hover lists before it counts the rest
	dishonored = 4,          -- the last of the ranks under the first honored one (PvPRanks)
}
ns.PLUGIN = K

local function Plain(value)
	if issecretvalue(value) then return nil end
	return value
end

-- A window of the game's own, opened from our code: after a fight, never in one. Only a window whose scripts read
-- nothing secret is opened this way; the rest press the game's own button (a plugin's secure).
local function Game(open)
	return function()
		if InCombatLockdown() then
			T:Print("that opens once the fight is over.")
			return
		end
		open()
	end
end

-- What a hover says the clicks do: the left one (a part may tell it), and the right while there's more to pick.
local function Hints(id, left)
	local plugin = Panel.Get(id)
	local hint = Panel.Call(plugin, "hint") or left
	local hints = {}
	if type(hint) == "string" then hints[#hints + 1] = { "left", hint } end
	if #Panel.Actions(plugin) > 0 then hints[#hints + 1] = { "right", "More" } end
	return #hints > 0 and hints or nil
end

-- Rows a part adds under a base plugin's hover.
local function More(id, rows)
	local extra = Panel.Call(Panel.Get(id), "more")
	for _, row in ipairs(type(extra) == "table" and extra or {}) do rows[#rows + 1] = row end
	return rows
end

---------------------------------------------------------------------------
-- People
---------------------------------------------------------------------------

local function ClassColor(file)
	local c = file and C_ClassColor.GetClassColor(file)
	return c and { c.r, c.g, c.b } or C.text
end

-- How a level stands to yours: the game's own colors, grey far under to red far over.
local function LevelColor(level)
	if type(level) ~= "number" or level <= 0 then return C.dim end
	local c = GetCreatureDifficultyColor(level)
	return c and { c.r, c.g, c.b } or C.text
end

-- "60  Bailey" (the level in its color, the name in the row's), away said quietly after it.
local function Named(who)
	local level = type(who.level) == "number" and who.level > 0 and (UI.Wrap(LevelColor(who.level), tostring(who.level)) .. "  ") or ""
	return level .. who.name .. (who.away and ("  " .. UI.Wrap(C.dim, "away")) or "")
end

local function Row(who)
	return { text = Named(who), color = ClassColor(who.file), right = who.area or "", rightColor = C.dim, wrap = false }
end

-- A guild's people under their ranks, the highest first.
local function Ranked(list)
	local ranks, byRank = {}, {}
	for _, who in ipairs(list) do
		local rank = who.rank or "Members"
		if not byRank[rank] then
			byRank[rank] = { order = who.rankOrder or 99, people = {} }
			ranks[#ranks + 1] = rank
		end
		local people = byRank[rank].people
		people[#people + 1] = who
	end
	table.sort(ranks, function(a, b) return byRank[a].order < byRank[b].order end)
	return ranks, byRank
end

local function People(owner, title, list, note, ranked)
	local sections, shown = {}, 0
	local function Section(name, people)
		local rows = {}
		for _, who in ipairs(people) do
			if shown >= K.names then break end
			shown = shown + 1
			rows[#rows + 1] = Row(who)
		end
		if #rows > 0 then sections[#sections + 1] = { title = name, rows = rows } end
	end
	if ranked then
		local ranks, byRank = Ranked(list)
		for _, rank in ipairs(ranks) do Section(rank, byRank[rank].people) end
	else
		Section(nil, list)
	end
	if #list > shown then
		sections[#sections + 1] = { rows = { { text = ("and %d more"):format(#list - shown), quiet = true } } }
	end
	UI.Tip(owner, title, nil, { side = "TOP", note = note, sections = #sections > 0 and sections or nil,
		hints = #list > 0 and { { "left", "Whisper someone" } } or nil })
end

-- Who is online as a menu: a click whispers, a right click invites. Then the game's own window.
local function Whisper(who) ChatFrameUtil.SendTell(who.tell) end
local function Invite(who) C_PartyInfo.InviteUnit(who.tell) end

-- secure: the game's button for its window, when it has one (Shy.GameClick): the row presses it.
local function Listed(list, ranked, empty, window, open, secure)
	local items = {}
	local function Add(who)
		items[#items + 1] = { text = Named(who), color = ClassColor(who.file), detail = who.area, anyButton = true,
			click = function(_, _, button)
				if button == "RightButton" then Invite(who) else Whisper(who) end
			end }
	end
	if ranked then
		local ranks, byRank = Ranked(list)
		for _, rank in ipairs(ranks) do
			items[#items + 1] = { heading = rank }
			for _, who in ipairs(byRank[rank].people) do Add(who) end
		end
	else
		for _, who in ipairs(list) do Add(who) end
	end
	if #list == 0 then items[#items + 1] = { text = empty, info = true } end
	items[#items + 1] = { divider = true }
	items[#items + 1] = { text = window, click = Game(open), secure = secure and Shy.GameClick and Shy.GameClick.Attrs(secure) or nil }
	if #list > 0 then items.foot = { "Click to whisper", "Right-click to invite" } end
	return items
end

local function OpenFriends() ToggleFriendsFrame(FRIEND_TAB_FRIENDS) end
local function OpenGuild() ToggleGuildFrame() end

Panel.Add({ id = "friends", base = true, order = 10, bar = "left", at = "left", side = "left", glyph = "talk", fact = "friends",
	label = "Friends", desc = "How many of your friends are online. Click it to whisper or invite one.",
	tip = function(owner) People(owner, "Friends online", Facts.FriendsOnline()) end,
	list = function() return Listed(Facts.FriendsOnline(), false, "No friends online", "Friends list", OpenFriends) end,
	actions = { { key = "window", text = "Friends list", order = 90, click = Game(OpenFriends) } },
	say = function()
		local n = Facts.Friends()
		if n and n > 0 then return tostring(n), C.text end
	end })

Panel.Add({ id = "guild", base = true, order = 20, bar = "left", at = "left", side = "left", glyph = "home", fact = "guild",
	label = "Guild", desc = "How many of your guild are online, by rank. Click it to whisper or invite one.",
	tip = function(owner)
		local online, total = Facts.Guild()
		People(owner, "Guild online", Facts.GuildOnline(), online and total and (online .. " of " .. total) or nil, true)
	end,
	list = function() return Listed(Facts.GuildOnline(), true, "Nobody else is online", "Guild", OpenGuild, "guild") end,
	actions = { { key = "window", text = "Guild", order = 90, click = Game(OpenGuild), secure = "guild" } },
	say = function()
		local n = Facts.Guild()
		if n and n > 0 then return tostring(n), C.text end
	end })

---------------------------------------------------------------------------
-- Gold, gear, bags, mail
---------------------------------------------------------------------------

Panel.Add({ id = "gold", base = true, order = 30, bar = "left", at = "right", side = "left", fact = "gold",
	label = "Gold", desc = "The gold you carry. Hover it for what you made today and this week.", hint = "Open your bags",
	tip = function(owner)
		local rows = More("gold", {})
		UI.Tip(owner, "Gold", nil, { side = "TOP", note = UI.Money(Shy.Money()), sections = #rows > 0 and { { rows = rows } } or nil,
			hints = Hints("gold") })
	end,
	click = function() if not InCombatLockdown() then ToggleAllBags() end end,
	say = function() return UI.Money(Shy.Money(), true, K.text), C.text end })

local function WornColor(percent)
	return percent <= K.broken and C.bad or percent <= K.worn and C.alert or C.text
end

Panel.Add({ id = "durability", base = true, order = 40, bar = "left", at = "mid", side = "mid", glyph = "repair", fact = "durability",
	label = "Durability", desc = "Your most worn piece, once it's under 40%. It turns red under 20%.",
	tip = function(owner)
		local rows = {}
		for _, piece in ipairs(Facts.Worn()) do
			local link = GetInventoryItemLink("player", piece.slot)
			local name = type(link) == "string" and not issecretvalue(link) and link:match("%[(.-)%]") or nil
			if name then rows[#rows + 1] = { text = name, color = C.text, right = piece.percent .. "%", rightColor = WornColor(piece.percent) } end
		end
		UI.Tip(owner, "Durability", nil, { side = "TOP", sections = #rows > 0 and { { rows = rows } } or nil,
			hints = Hints("durability", "Character") })
	end,
	secure = "character",
	say = function()
		local low = Facts.Durability()
		if low and low <= K.worn then return low .. "%", WornColor(low) end
	end })

Panel.Add({ id = "bags", base = true, order = 50, bar = "left", at = "right", side = "mid", glyph = "bag", fact = "bags",
	label = "Bag space", desc = "The free slots in your bags. Gold when it's down to 3, red when they're full.",
	tip = function(owner)
		local free, total = Facts.BagRoom()
		if not free then return end
		UI.Tip(owner, "Bag space", nil, { side = "TOP", note = ("%d of %d free"):format(free, total or free),
			hints = Hints("bags", "Open your bags") })
	end,
	click = function() if not InCombatLockdown() then ToggleAllBags() end end,
	say = function()
		local free = Facts.BagRoom()
		if not free then return nil end
		if free == 0 then return "Full", C.bad end
		return tostring(free), free <= Facts.TIGHT and C.alert or C.dim
	end })

-- A sealed letter while new mail waits, an open one while none does.
Panel.Add({ id = "mail", base = true, order = 60, bar = "left", at = "right", side = "mid", fact = "mail",
	label = "Mail", desc = "A sealed letter while new mail waits, an open one when none does. Hover it to see who wrote.",
	glyph = function() return Facts.Mail() and "mail" or "letter" end,
	events = { "MAIL_INBOX_UPDATE" },
	tip = function(owner)
		local sections, from = {}, {}
		for _, name in ipairs(Facts.MailFrom()) do from[#from + 1] = { text = name, color = C.text } end
		if #from > 0 then sections[#sections + 1] = { title = "From", rows = from } end
		local rows = More("mail", {})
		if #rows > 0 then sections[#sections + 1] = { title = "In your mailbox", rows = rows } end
		UI.Tip(owner, "Mail", nil, { side = "TOP", note = Facts.Mail() and "New mail" or "No new mail",
			sections = #sections > 0 and sections or nil, hints = Hints("mail") })
	end,
	say = function() return "", Facts.Mail() and C.alert or C.dim end })

---------------------------------------------------------------------------
-- PvP
---------------------------------------------------------------------------

local QUEUE = { queued = "In queue", confirm = "Ready to enter", active = "Inside" }

local function Queues()
	local out = {}
	for i = 1, Plain(GetMaxBattlefieldID()) or 0 do
		local status, name = GetBattlefieldStatus(i)
		status, name = Plain(status), Plain(name)
		if QUEUE[status] then out[#out + 1] = { status = status, name = name } end
	end
	return out
end

-- Flagged, and for how long more (nil: as long as you stay where you are).
local function Flagged()
	if Plain(UnitIsPVP("player")) ~= true then return false end
	if Plain(IsPVPTimerRunning()) ~= true then return true, nil end
	local ms = Plain(GetPVPTimer())
	return true, type(ms) == "number" and ms > 0 and math.floor(ms / 1000) or nil
end

local function Minutes(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function RankName(rank)
	if type(rank) ~= "number" or rank <= 0 then return nil end
	if rank <= K.dishonored then return "Dishonored" end
	return "Rank " .. (rank - K.dishonored)
end

Panel.Add({ id = "pvp", base = true, order = 65, bar = "left", at = "mid", side = "mid", glyph = "kill",
	pulse = function() return select(2, Flagged()) ~= nil end,
	label = "PvP", desc = "While you're flagged, how long for. A battleground queue, and today's honorable kills.",
	events = { "PLAYER_FLAGS_CHANGED", "UNIT_FACTION", "UPDATE_BATTLEFIELD_STATUS", "PLAYER_PVP_KILLS_CHANGED",
		"ZONE_CHANGED_NEW_AREA" },
	tip = function(owner)
		local sections = {}
		local flagged, left = Flagged()
		local rows = { { text = "Flagged", color = C.dim, right = flagged and (left and Minutes(left) .. " left" or "Yes") or "No",
			rightColor = flagged and C.bad or C.text } }
		for _, q in ipairs(Queues()) do
			rows[#rows + 1] = { text = q.name or "Battleground", color = C.dim, right = QUEUE[q.status],
				rightColor = q.status == "confirm" and C.alert or C.text }
		end
		sections[1] = { rows = rows }
		local kills = {}
		local today = Plain((GetPVPSessionStats()))
		local yesterday = Plain((GetPVPYesterdayStats()))
		local ever, best = GetPVPLifetimeStats()
		ever, best = Plain(ever), Plain(best)
		if today then kills[#kills + 1] = { text = "Today", color = C.dim, right = BreakUpLargeNumbers(today), rightColor = C.text } end
		if yesterday then kills[#kills + 1] = { text = "Yesterday", color = C.dim, right = BreakUpLargeNumbers(yesterday), rightColor = C.text } end
		if ever then kills[#kills + 1] = { text = "In all", color = C.dim, right = BreakUpLargeNumbers(ever), rightColor = C.text } end
		if #kills > 0 then sections[#sections + 1] = { title = "Honorable kills", rows = kills } end
		local rank = RankName(best)
		if rank then sections[#sections + 1] = { rows = { { text = "Highest rank", color = C.dim, right = rank, rightColor = C.text } } } end
		UI.Tip(owner, "PvP", nil, { side = "TOP", sections = sections, hints = Hints("pvp") })
	end,
	say = function()
		local queued
		for _, q in ipairs(Queues()) do
			if q.status == "confirm" then return "Ready", C.alert end
			if q.status == "queued" then queued = true end
		end
		local flagged, left = Flagged()
		if flagged then return left and ("PvP " .. Minutes(left)) or "PvP", C.bad end
		if queued then return "In queue", C.text end
		local today = Plain((GetPVPSessionStats()))
		if type(today) == "number" and today > 0 then return today .. " HK", C.dim end
	end })

---------------------------------------------------------------------------
-- Where you are
---------------------------------------------------------------------------

-- A zone's color by who holds it: friendly, hostile, contested, or a sanctuary.
local REACTION = Theme.REACTION
local ZONE = {
	friendly = { REACTION.friendly, "Friendly" }, hostile = { REACTION.hostile, "Hostile" },
	contested = { REACTION.neutral, "Contested" }, sanctuary = { Theme.SIGN.spirit, "Sanctuary" },
	combat = { REACTION.hostile, "Combat zone" }, arena = { REACTION.hostile, "Arena" },
}

local function Zone()
	local zone, sub = Plain(GetZoneText()), Plain(GetSubZoneText())
	local kind = Plain((C_PvP.GetZonePVPInfo()))
	return zone, sub ~= "" and sub or nil, ZONE[kind]
end

local function Spot()
	local map = Plain(C_Map.GetBestMapForUnit("player"))
	local at = map and C_Map.GetPlayerMapPosition(map, "player")
	if not at then return nil end
	local x, y = at:GetXY()
	x, y = Plain(x), Plain(y)
	if not x or not y or (x == 0 and y == 0) then return nil end
	return ("%.1f, %.1f"):format(x * 100, y * 100)
end

-- The map opens by the minimap's zone button; where that can't be pressed, never in a fight.
local ShowMap = Game(function() ToggleWorldMap() end)

Panel.Add({ id = "zone", base = true, order = 100, bar = "right", at = "left", side = "right", glyph = "zone", on = false,
	label = "Zone", desc = "Where you are, in the color of who holds it: friendly, hostile or contested.",
	events = { "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" },
	hint = "Open your map",
	tip = function(owner)
		local zone, sub, kind = Zone()
		local rows = {}
		if kind then rows[#rows + 1] = { text = "Held by", color = C.dim, right = kind[2], rightColor = kind[1] } end
		local spot = Spot()
		if spot then rows[#rows + 1] = { text = "Coordinates", color = C.dim, right = spot, rightColor = C.text } end
		UI.Tip(owner, sub or zone or "Zone", nil, { side = "TOP", note = sub and zone or nil,
			sections = #rows > 0 and { { rows = rows } } or nil, hints = Hints("zone") })
	end,
	secure = "map", click = ShowMap,
	say = function()
		local zone, sub, kind = Zone()
		local name = sub or zone
		if not name or name == "" then return nil end
		return name, kind and kind[1] or C.text
	end })

Panel.Add({ id = "coords", base = true, order = 110, bar = "right", at = "left", side = "right", pulse = true, on = false,
	label = "Coordinates", desc = "Where you stand on the zone's map.", hint = "Open your map",
	secure = "map", click = ShowMap,
	say = function()
		local spot = Spot()
		if spot then return spot, C.dim end
	end })

---------------------------------------------------------------------------
-- The pulse: frame rate, latency, the clock
---------------------------------------------------------------------------

Panel.Add({ id = "fps", base = true, order = 70, bar = "right", at = "left", side = "right", fact = "fps", pulse = true,
	label = "Frame rate", desc = "Your frames a second. It turns gold when they drop under 20.",
	say = function()
		local n = Facts.Fps()
		if n then return n .. " fps", n < K.slow and C.alert or C.dim end
	end })

Panel.Add({ id = "latency", base = true, order = 80, bar = "right", at = "left", side = "right", fact = "latency", pulse = true,
	label = "Latency", desc = "Your latency to the world. It turns gold from 200 ms and red from 400.",
	tip = function(owner)
		local _, home, world = Facts.Latency()
		local rows = {}
		if home and home > 0 then rows[#rows + 1] = { text = "Home", color = C.dim, right = home .. " ms", rightColor = C.text } end
		if world and world > 0 then rows[#rows + 1] = { text = "World", color = C.dim, right = world .. " ms", rightColor = C.text } end
		if #rows == 0 then return end
		UI.Tip(owner, "Latency", nil, { side = "TOP", sections = { { rows = rows } } })
	end,
	say = function()
		local ms = Facts.Latency()
		if ms then return ms .. " ms", ms >= K.lost and C.bad or ms >= K.lag and C.alert or C.dim end
	end })

Panel.Add({ id = "clock", base = true, order = 90, bar = "right", at = "right", side = "right", fact = "clock", pulse = true,
	label = "Clock", desc = "The time, as the game's own clock is set.",
	-- The minimap clock's own button; until its part loads, the toggle (the window reads only the time and settings).
	secure = "clock",
	click = Game(function() ToggleTimeManager() end),
	say = function() return Facts.Clock(), C.text end })
