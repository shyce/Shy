-- Asking for buffs: a whisper to someone who can cast what you're missing, or a line to your party, raid or
-- everyone nearby. One whisper asks a person for every long buff they could give you, so nobody gets whispered
-- twice. It's plain chat, so anyone can answer.

local ADDON, ns = ...
local B = ns.GroupBuffs

local A = {}
ns.Ask = A

-- Seconds before a buff is asked of someone else (askNext), or before a person is asked again (askAgain, in minutes).
local AGAIN = {}
local function Waits()
	local db = ns.T.db
	AGAIN.buff, AGAIN.person = db.askNext or 60, (db.askAgain or 2) * 60
	return AGAIN
end
local MENUS = { "PLAYER", "PARTY", "RAID_PLAYER", "RAID", "TARGET", "FOCUS" }

-- How players ask, in the voice you pick (askVoice): {name} is their first name, {what} the buffs. Whispers and
-- thanks rotate so it never reads like a bot. one: to your group when one person can give it all. all: to your
-- group or everyone nearby. The "Many" lines are for MANY buffs or more: nobody types four buff names mid-sentence.
local VOICES = {
	friendly = {
		whisper = { "Hi {name}, can I get {what} from you?", "Hey {name}, could I get {what}, please?",
			"Hi {name}, any chance of {what}?" },
		one = "{name}, can I get {what}, please?",
		all = "Can I get {what}, please?",
		whisperMany = { "Hi {name}, could you buff me? {what} would be great.",
			"Hey {name}, any chance of some buffs? {what}, please." },
		oneMany = "{name}, could you buff me? {what}, please.",
		allMany = "Could I get some buffs, please? {what}.",
		thanks = { "Thanks, {name}!", "Thank you, {name}!", "Thanks a lot, {name}!" },
	},
	short = {
		whisper = { "{what} please?", "Could I get {what}?" },
		one = "{name}, {what} please?",
		all = "{what} please?",
		whisperMany = { "buffs please? {what}", "Could I get buffs? {what}" },
		oneMany = "{name}, buffs please? {what}",
		allMany = "buffs please? {what}",
		thanks = { "ty!", "Thanks!" },
	},
	polite = {
		whisper = { "Hello {name}, may I have {what}, please?", "Hello {name}, could you spare {what}, please?" },
		one = "{name}, may I have {what}, please?",
		all = "Could anyone spare {what}, please?",
		whisperMany = { "Hello {name}, could you spare a few buffs, please? {what}.",
			"Hello {name}, would you mind buffing me? {what}, if you can." },
		oneMany = "{name}, could you spare a few buffs, please? {what}.",
		allMany = "Could anyone spare a few buffs, please? {what}.",
		thanks = { "Thank you very much, {name}.", "Much appreciated, {name}. Thank you." },
	},
}
local said, thankedWith = 0, 0

local function Voice()
	return VOICES[ns.T.db.askVoice] or VOICES.friendly
end

local function Fill(line, name, what)
	return (line:gsub("{(%a+)}", function(word)
		if word == "name" then return name or "" end
		if word == "what" then return what or "" end
	end))
end

local MANY = 3   -- at this many buffs, a line asks for buffs and then lists them

-- The voice's line of this kind ("whisper", "one", "all") for `list`, filled in. `turn` picks among the whispers.
-- Buffs go in lower case, the way people type them. A.Says is defined further down, so it's passed in.
local function Line(kind, list, name, says, turn)
	local voice = Voice()
	local many = #list >= MANY
	local line = many and voice[kind .. "Many"] or voice[kind]
	if type(line) == "table" then line = line[(turn - 1) % #line + 1] end
	return Fill(line, name, says(list, many and "many" or "chat"):lower())
end

local byBuff = {}     -- buff key -> { at, who }
local byPerson = {}   -- full name -> { buff key -> when they were asked for it }
local guidOf = {}     -- full name -> their GUID, read when they were asked
local thanked = {}    -- full name -> when they were thanked
local BY_KEY = {}
for _, buff in ipairs(B.LIST) do BY_KEY[buff.key] = buff end

local function Secret(...)
	for i = 1, select("#", ...) do
		if issecretvalue((select(i, ...))) then return true end
	end
	return false
end

local function Is(value) return not Secret(value) and value and true or false end

-- What stops someone answering now: "fight", "away", or nil. A secret value counts as free.
local function Busy(unit)
	if Is(UnitAffectingCombat(unit)) then return "fight" end
	if Is(UnitIsAFK(unit)) or Is(UnitIsDND(unit)) then return "away" end
end

-- Whether this person was just asked, for `buff` or (if nil) for anything. They can be asked for something new, but
-- never twice in a row for the same thing.
local function Recent(name, buff)
	local asked = name and byPerson[name]
	if not asked then return false end
	local now = GetTime()
	Waits()
	if buff then return asked[buff.key] ~= nil and now - asked[buff.key] < AGAIN.person end
	for _, at in pairs(asked) do
		if now - at < AGAIN.person then return true end
	end
	return false
end

-- Close enough to come over right away. The game checks this range for anyone; spell range only works on your group.
local function Close(unit)
	if not (unit:find("^party") or unit:find("^raid")) then return Is(CheckInteractDistance(unit, 4)) end
	local inRange, checked = UnitInRange(unit)
	return not Secret(inRange, checked) and checked and inRange or false
end

-- THANK: a thank-you only goes out for buffs that arrived within `within` seconds of the ask. It's timed like a quick
-- typist: never instant, but before you'd think to type one yourself. `notice` seconds, plus `letter` per letter,
-- plus up to `loose` at random, so no two land on the same beat.
local THANK = { within = 300, notice = 1, letter = 0.03, loose = 0.5 }

-- How long a person would take to type `text`, in seconds.
local function Typing(text)
	return THANK.notice + #text * THANK.letter + math.random() * THANK.loose
end
A.Typing = Typing   -- for tests

local function FirstOf(name)
	local at = name:find(Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR, 1, true)
	return at and name:sub(1, at - 1) or name
end

local function First(unit)
	if not unit then return nil end
	local name = UnitName(unit)
	if Secret(name) then return nil end
	return name
end

-- The spell a buff is asked for by. For a blessing, the one that suits you.
local function Spell(buff)
	if buff.item then return buff.say end
	if buff.blessing then return B.Name(B.BLESSINGS[B.AskKind() or "might"].spells[1]) end
	return B.Name(buff.spells[1])
end

-- "A, B and C".
local function Joined(list)
	if #list <= 1 then return list[1] or "" end
	return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

-- A buff the way players say it: "Fortitude", "Kings".
local function Say(buff)
	if buff.blessing then return B.BLESSINGS[B.AskKind() or "might"].say end
	return buff.say or Spell(buff)
end

-- The buffs in a list, the way players say them: "Fortitude and Spirit". `how`: "chat" uses chat shorthand ("int");
-- "many" uses the short names a longer list uses too ("Stamina, Mark, int and Might").
function A.Says(list, how)
	local words = {}
	for _, buff in ipairs(list) do
		words[#words + 1] = (how and buff.chat) or (how == "many" and buff.short) or Say(buff)
	end
	return Joined(words)
end

local function Fresh(buff)
	local was = byBuff[buff.key]
	return not (was and GetTime() - was.at < Waits().buff)
end

-- Buffs you're missing that someone could give you and you haven't just asked for: the long ones, or with `only`
-- (key -> true) just those, situational ones included. Returns a list of buffs.
local function Wanted(only)
	local out = {}
	for _, buff in ipairs(B.LIST) do
		-- A paladin can get a blessing from another paladin.
		local mine = B.Yours(buff) and not buff.blessing
		local take = only and only[buff.key] or (not only and not buff.ask)
		if take and not buff.self and not mine and B.Asking(buff) and Fresh(buff) and B.Lacks("player", buff) then
			out[#out + 1] = buff
		end
	end
	return out
end

-- What you'd ask for now: every long buff, or with `only` (key -> true) just those. Returns a list of buffs.
function A.Wanted(only)
	return Wanted(only)
end

-- Whether the ask button asks for this buff: a long one cast on you (Stamina, Intellect, a blessing; Thorns while
-- you tank). Not conjured items or situational buffs, which have their own icons.
function A.Matters(buff)
	if buff.self or buff.ask or buff.item then return false end
	return not buff.tank or B.Tanking()
end

-- What the ask button asks for: important buffs you're missing and haven't just asked for. Returns a list of buffs.
function A.Major()
	local out = Wanted()
	for i = #out, 1, -1 do
		if not A.Matters(out[i]) then table.remove(out, i) end
	end
	return out
end

-- Who has blessed you, and the blessing you'd ask for. Read once per pass over who to ask, not for every paladin.
local blessers, kind
local function Blessed(unit)
	blessers = blessers or B.Blessers("player")
	return B.Gave(unit, blessers)
end

-- Whether what this person would cast is worth asking for, so not a rank far below what you can take.
local function Worth(unit, buff)
	if buff.blessing then kind = kind or B.AskKind() or "might" end
	return B.Worth(unit, buff, "player", kind)
end

-- Starts a new pass, so the cached reads get refreshed.
local function Look()
	blessers, kind = nil, nil
end

-- Of `wanted`, what this person could give you that you haven't just asked them for. Someone who already blessed
-- you has no blessing left for you.
local function From(unit, wanted)
	local out, name = {}, B.FullName(unit)
	for _, buff in ipairs(wanted) do
		if B.Can(unit, buff) and Worth(unit, buff) and not Recent(name, buff) and not (buff.blessing and Blessed(unit)) then
			out[#out + 1] = buff
		end
	end
	return out
end

-- Every long buff this person could give you that you're missing and haven't just asked for. Returns a list of buffs.
function A.What(unit)
	Look()
	return From(unit, Wanted())
end

-- Situational buffs this person could give you that you don't have and haven't just asked for. Returns a list.
function A.Now(unit)
	local out = {}
	Look()
	for _, buff in ipairs(B.LIST) do
		if buff.ask and not B.Yours(buff) and B.Can(unit, buff) and Worth(unit, buff) and B.Wants(buff, "player")
			and not B.Worn("player", buff) and Fresh(buff) then
			out[#out + 1] = buff
		end
	end
	return out
end

-- Who to ask for a buff: your target first, then the nearest in your group, then anyone nearby. Returns a unit, or
-- nil plus the best person who can't answer now and why ("fight", "away", "asked").
function A.Pick(buff)
	local held, why
	Look()
	local function Try(unit)
		if not (unit and B.Can(unit, buff) and B.Reach(unit) and Worth(unit, buff)) then return false end
		if buff.blessing and B.BlessedBy("player", unit) then return false end
		local busy = Busy(unit)
		if not busy and Recent(B.FullName(unit), buff) then busy = "asked" end
		if busy then
			held, why = held or unit, why or busy
			return false
		end
		return true
	end
	local outside = B.Outside()
	if Try(outside) then return outside end
	local far
	for _, unit in ipairs(B.Units()) do
		if unit ~= "player" and Try(unit) then
			if Close(unit) then return unit end
			far = far or unit
		end
	end
	if far then return far end
	for _, unit in ipairs(B.Near(buff.class)) do
		if Try(unit) then
			if Close(unit) then return unit end
			far = far or unit
		end
	end
	if far then return far end
	return nil, held, why
end

-- Whether this person could give you `buff` now: right class and level, a rank worth having, none of their blessings
-- on you yet, and (with reach) close enough to come over.
local function Gives(unit, buff, reach)
	if not (unit and B.Can(unit, buff)) then return false end
	if reach and not B.Reach(unit) then return false end
	return Worth(unit, buff) and not (buff.blessing and Blessed(unit))
end

-- Everyone who could give you `buff`, best first: free before busy, close before far, high level before low.
-- Each: { unit, name (full), first, class, level, busy ("fight", "away"), asked (when you last asked them for it,
-- within the wait), close, near (not in your group), also (what else a whisper to them asks for) }.
function A.Givers(buff)
	Look()
	local out, seen, wanted = {}, {}, nil
	local function Add(unit, reach, near)
		if not Gives(unit, buff, reach) then return end
		local name = B.FullName(unit)
		if not name or seen[name] then return end
		seen[name] = true
		local _, class = UnitClass(unit)
		local level = UnitLevel(unit)
		local asked = byPerson[name] and byPerson[name][buff.key]
		if asked and GetTime() - asked >= Waits().person then asked = nil end
		local g = { unit = unit, name = name, first = First(unit) or FirstOf(name), class = not Secret(class) and class or nil,
			level = not Secret(level) and level or 0, busy = Busy(unit), asked = asked, close = Close(unit), near = near }
		if not buff.ask then
			-- A whisper asks for every long buff they could give you. `also` is what else it asks for.
			wanted = wanted or Wanted()
			local others = {}
			for _, b in ipairs(From(unit, wanted)) do
				if b ~= buff then others[#others + 1] = b end
			end
			if #others > 0 then g.also = A.Says(others) end
		end
		out[#out + 1] = g
	end
	local aimed = B.Aimed()
	Add(aimed, true, aimed ~= nil and B.Outside() ~= nil)
	for _, unit in ipairs(B.Of(buff.class)) do Add(unit, true, false) end
	for _, unit in ipairs(B.Near(buff.class)) do Add(unit, false, true) end
	table.sort(out, function(a, b)
		local fa, fb = not (a.busy or a.asked), not (b.busy or b.asked)
		if fa ~= fb then return fa end
		if a.close ~= b.close then return a.close end
		if a.level ~= b.level then return a.level > b.level end
		return a.name < b.name
	end)
	return out
end

-- Your last ask for `buff`, while you'd still wait before asking again. Returns { at, who, name, class }, or nil.
function A.Last(buff)
	local was = byBuff[buff.key]
	if was and GetTime() - was.at < Waits().person then return was end
	return nil
end

-- How long ago, the way players say it: "just now", "40 s ago", "2 min ago".
function A.Ago(at)
	local s = math.floor(GetTime() - at)
	if s < 5 then return "just now" end
	if s < 60 then return ("%d s ago"):format(s) end
	return ("%d min ago"):format(math.floor(s / 60))
end

-- When A.Ago's text for `at` next changes.
function A.AgoTurns(at)
	local s = math.floor(GetTime() - at)
	if s < 5 then return at + 5 end
	if s < 60 then return at + s + 1 end
	return at + (math.floor(s / 60) + 1) * 60
end

-- Whether someone nearby outside your group could give you any of `list`. If so, it's worth saying out loud.
function A.Nearby(list)
	Look()
	local outside = B.Outside()
	for _, buff in ipairs(list) do
		if outside and B.Can(outside, buff) and Worth(outside, buff) then return true end
		for _, unit in ipairs(B.Near(buff.class)) do
			if B.Can(unit, buff) and Worth(unit, buff) then return true end
		end
	end
	return false
end

-- Of `wanted`, what someone in your group could give you, and who if it's one person.
-- Returns a list, and a unit or nil.
function A.InGroup(wanted)
	local out, giver, one = {}, nil, true
	Look()
	for _, buff in ipairs(wanted) do
		for _, unit in ipairs(B.Of(buff.class)) do
			if B.Can(unit, buff) and B.Reach(unit) and Worth(unit, buff) and not (buff.blessing and Blessed(unit)) then
				out[#out + 1] = buff
				if giver and not UnitIsUnit(giver, unit) then one = false end
				giver = giver or unit
				break
			end
		end
	end
	return out, one and giver or nil
end

-- The line to your party or raid for `wanted`: what they can give, naming them when one person gives it all.
-- Returns the text, the buffs it asks for and who it asks, or nil.
function A.GroupLine(wanted)
	local list, giver = A.InGroup(wanted)
	if #list == 0 then return nil end
	local name = giver and First(giver)
	local text = name and Line("one", list, name, A.Says) or Line("all", list, nil, A.Says)
	return text, list, name or (IsInRaid() and "your raid" or "your party")
end

-- The line said out loud to everyone nearby for `wanted`.
function A.SayLine(wanted)
	return Line("all", wanted, nil, A.Says)
end

-- An ask went out through the game's own chat (a secure menu row). Recorded the same way as a whisper.
function A.Said(list, who)
	local now = GetTime()
	for _, b in ipairs(list) do byBuff[b.key] = { at = now, who = who } end
end

-- Whether there's anyone to ask for `wanted` in chat right now: your party or raid, or someone nearby.
function A.Ready(wanted)
	if #wanted == 0 then return false end
	if IsInGroup() and #A.InGroup(wanted) > 0 then return true end
	return A.Nearby(wanted)
end

-- While there's nobody left to ask: who you're waiting on, and when the first of those asks expires so the next
-- person can be asked. Returns names, start and seconds, or nil.
function A.Waiting()
	local start, names, seen = nil, {}, {}
	for _, buff in ipairs(B.LIST) do
		local was = byBuff[buff.key]
		if was and GetTime() - was.at < Waits().buff and A.Matters(buff) and B.Lacks("player", buff) then
			if not start or was.at < start then start = was.at end
			if not seen[was.who] then
				seen[was.who] = true
				names[#names + 1] = was.who
			end
		end
	end
	if not start then return nil end
	return names, start, AGAIN.buff
end

function A.ButtonTip()
	local wanted = A.Major()
	if A.Ready(wanted) then
		local who = (IsInRaid() and "your raid") or (IsInGroup() and #A.InGroup(wanted) > 0 and "your party") or "everyone near you"
		return ("Asks %s for %s."):format(who, A.Says(wanted))
	end
	local names, start, length = A.Waiting()
	if not names then return "Nobody nearby can give you these right now." end
	local left = math.max(1, math.ceil(start + length - GetTime()))
	return ("Waiting on %s. The next ask is ready in %d seconds."):format(Joined(names), left)
end

-- Asks this person in one whisper: for `buff` plus every long buff they could give you, or exactly the buffs in a
-- list. Returns true or false. `name` is who you meant: a nameplate unit can move on to someone else once its
-- person walks off, so only the name is trusted.
function A.Person(unit, buff, name)
	if name and B.FullName(unit) ~= name then unit = nil end
	name = name or B.FullName(unit)
	if not name then return false end
	local list
	if buff and not buff.key then
		list = buff
	elseif not unit then
		list = { buff }
	else
		list = (buff and buff.ask) and {} or A.What(unit)
		if buff then
			local has = false
			for _, b in ipairs(list) do has = has or b == buff end
			if not has then table.insert(list, 1, buff) end
		end
	end
	if #list == 0 then return false end
	local first = First(unit) or FirstOf(name)
	-- Whispers are the only chat an addon may send by itself. Say, party and raid go through the game's own chat.
	said = said + 1
	C_ChatInfo.SendChatMessage(Line("whisper", list, first, A.Says, said), "WHISPER", nil, name)
	local now, who, class = GetTime(), first, nil
	if unit then
		local guid = UnitGUID(unit)
		if guid and not Secret(guid) then guidOf[name] = guid end
		local _, c = UnitClass(unit)
		if c and not Secret(c) then class = c end
	end
	byPerson[name] = byPerson[name] or {}
	for _, b in ipairs(list) do
		byBuff[b.key] = { at = now, who = who, name = name, class = class }
		byPerson[name][b.key] = now
	end
	return true
end

-- Asks the best person for a buff. Returns true or false.
function A.Ask(buff)
	local was = byBuff[buff.key]
	if was and GetTime() - was.at < Waits().buff then return false end
	local unit = A.Pick(buff)
	return unit ~= nil and A.Person(unit, buff)
end

-- Who you just asked for a buff.
function A.Asked(buff)
	local was = byBuff[buff.key]
	return was and GetTime() - was.at < Waits().buff and was.who or nil
end

-- A grey icon's tooltip: who you asked, who can cast it, or why they can't right now.
function A.Tip(buff)
	local who = A.Asked(buff)
	if who then return ("You asked %s."):format(who) end
	local unit, held, why = A.Pick(buff)
	local name = First(unit or held)
	if not name then return "Someone nearby can cast it." end
	if unit then return ("%s can cast it."):format(name) end
	if why == "fight" then return ("%s can cast it after this fight."):format(name) end
	if why == "away" then return ("%s can cast it, but is away."):format(name) end
	return ("You asked %s a moment ago."):format(name)
end

-- "Ask for ..." in a player's menu on their frame, when they could give you something.
-- Skipped in gamepad mode: adding rows to Blizzard's unit menu taints its MenuFooter binding stack.
local function Extend(_, root, context)
	if not ns.T.db.missing or (Shy.UI and Shy.UI.PadOn and Shy.UI.PadOn()) then return end
	local unit = type(context) == "table" and context.unit
	if type(unit) ~= "string" then return end
	local ok, list, now = pcall(function()
		if Busy(unit) or not B.Reach(unit) then return {}, {} end
		return A.What(unit), A.Now(unit)
	end)
	if not ok or #list + #now == 0 then return end
	local name = B.FullName(unit)
	if not name then return end
	root:CreateDivider()
	if #list > 0 then
		local text = #list == 1 and ("Ask for %s"):format(Spell(list[1])) or "Ask for buffs"
		root:CreateButton(text, function() A.Person(unit, list, name) end)
	end
	for _, buff in ipairs(now) do
		root:CreateButton(("Ask for %s"):format(Spell(buff)), function() A.Person(unit, buff, name) end)
	end
end

-- Whether what you asked `name` for came from them. A blessing: theirs is on you. A conjured item: it's in your bags.
-- Otherwise: it's on you, and from them, as far as we can tell.
local function Came(buff, name)
	if buff.item then return B.Has(buff) end
	if buff.blessing then
		local guid = guidOf[name]
		return guid ~= nil and B.Blessers("player")[guid] == true
	end
	local giver, worn = B.GiverOf(buff)
	return worn and (giver == nil or giver == name)
end

-- Sends one thank-you, a moment after the buff arrives from whoever you asked (askThanks). Out of combat.
function A.Thank()
	if not ns.T.db.askThanks then return end
	local now = GetTime()
	for name, asked in pairs(byPerson) do
		for key, at in pairs(asked) do
			local buff = BY_KEY[key]
			if buff and now - at < THANK.within and not (thanked[name] and thanked[name] >= at) and Came(buff, name) then
				thanked[name] = now
				local lines = Voice().thanks
				thankedWith = thankedWith % #lines + 1
				local text = Fill(lines[thankedWith], FirstOf(name))
				C_Timer.After(Typing(text), function()
					C_ChatInfo.SendChatMessage(text, "WHISPER", nil, name)
				end)
				break
			end
		end
	end
end

function A.Start()
	for _, which in ipairs(MENUS) do Menu.ModifyMenu("MENU_UNIT_" .. which, Extend) end
end
