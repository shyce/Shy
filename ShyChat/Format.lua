-- Rewrites chat lines. The game's history keeps each line as it came. Our text is set on the visible lines as they're
-- drawn. A secret line only gets a timestamp put before it, and is never read.

local ADDON, ns = ...
local UI = Shy.UI
local F = {}
ns.Format = F

local db
local gsub, find, sub, upper, lower = string.gsub, string.find, string.sub, string.upper, string.lower
local concat = table.concat
local UTF8_CHAR = "[%z\1-\127\194-\244][\128-\191]*"
local DOT = "\194\183"

local function Escape(s)
	return (gsub(s, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- Chat type tags ([Guild] -> [G]). Labels come from the client's global strings, so any locale works.

F.TYPE_DEFAULTS = {
	GUILD = "G", OFFICER = "O", PARTY = "P", PARTY_LEADER = "PL", PARTY_GUIDE = "DG",
	RAID = "R", RAID_LEADER = "RL", RAID_WARNING = "RW", INSTANCE_CHAT = "I",
	INSTANCE_CHAT_LEADER = "IL", GUILD_DISCORD = "GD", WHISPER = "W", WHISPER_INFORM = "To",
}

local LABEL_TO_TYPE = {}
for key in pairs(F.TYPE_DEFAULTS) do
	local template = _G["CHAT_" .. key .. "_GET"]
	local label = template and template:match("|h%[(.-)%]|h")
	if label then LABEL_TO_TYPE[label] = key end
end
local RAID_WARNING_LABEL = CHAT_RAID_WARNING_GET:match("^%[.-%]")

function F.TypeShort(key)
	local custom = db.typeNames[key]
	if custom and custom ~= "" then return custom end
	return F.TYPE_DEFAULTS[key]
end

local function Tag(label)
	if db.brackets == "round" then return "(" .. label .. ")" end
	if db.brackets == "none" then return label end
	return "[" .. label .. "]"
end

-- Channel short names are derived. "General" -> G (taken by Guild) -> Gen, "LookingForGroup" -> LFG.
-- Lower channel numbers get the shorter free names. A custom name wins.

local auto = {}          -- channel number -> automatic short name
F.channels = {}          -- { { num = 1, name = "General", off = false }, ... } currently joined (off: not where you are)

local function BaseName(text)
	text = gsub(text, "^%d+%.%s*", "")
	return (gsub(text, "%s+%-%s+.*$", ""))
end
F.BaseName = BaseName

local function Take(word, n)
	local out = {}
	for ch in word:gmatch(UTF8_CHAR) do
		if #out == n then break end
		out[#out + 1] = ch
	end
	return concat(out)
end

local function Words(name)
	local words = {}
	for w in gsub(name, "(%l)(%u)", "%1 %2"):gmatch("[^%s%-_/:]+") do words[#words + 1] = w end
	return words
end

local function Candidates(name)
	local words = Words(name)
	if #words == 0 then return { name } end
	if #words == 1 then
		local w = words[1]
		return { upper(Take(w, 1)), upper(Take(w, 1)) .. Take(w, 3):sub(#Take(w, 1) + 1), upper(Take(w, 1)) .. w:sub(#Take(w, 1) + 1) }
	end
	local initials = ""
	for _, w in ipairs(words) do initials = initials .. upper(Take(w, 1)) end
	return { initials, upper(Take(words[1], 1)) .. Take(words[1], 2):sub(#Take(words[1], 1) + 1) .. initials:sub(2) }
end

function F.RebuildChannels()
	wipe(auto)
	wipe(F.channels)
	local taken = {}
	for key in pairs(F.TYPE_DEFAULTS) do taken[lower(F.TypeShort(key))] = true end
	for _, custom in pairs(db.channelNames) do taken[lower(custom)] = true end

	local list = { GetChannelList() }
	for i = 1, #list, 3 do
		local num, base = list[i], BaseName(list[i + 1])
		local choice
		for _, candidate in ipairs(Candidates(base)) do
			if not taken[lower(candidate)] then
				choice = candidate
				break
			end
		end
		choice = choice or (Candidates(base)[1] .. num)
		taken[lower(choice)] = true
		auto[num] = choice
		-- off: listed, but you can't talk in it here. Trade outside a city is one.
		F.channels[#F.channels + 1] = { num = num, name = base, off = list[i + 2] == true }
	end
end

function F.AutoShort(num, base)
	return auto[num] or Candidates(base)[1]
end

function F.ChannelLabel(num, text)
	local base = BaseName(text)
	local custom = db.channelNames[base]
	local short = (custom and custom ~= "") and custom or F.AutoShort(num, base)
	local style = db.channelStyle
	if style == "number" then return tostring(num) end
	if style == "name" then return base end
	if style == "numshort" then return num .. DOT .. short end
	return short
end

local function Channels(msg, event)
	msg = gsub(msg, "|Hchannel:channel:(%d+)|h%[(.-)%]|h", function(num, text)
		return "|Hchannel:channel:" .. num .. "|h" .. Tag(F.ChannelLabel(tonumber(num), text)) .. "|h"
	end, 1)
	msg = gsub(msg, "|Hchannel:CHANNEL:(%d+)|h%[(.-)%]|h", function(num, text)
		return "|Hchannel:CHANNEL:" .. num .. "|h" .. Tag(F.ChannelLabel(tonumber(num), text)) .. "|h"
	end, 1)
	msg = gsub(msg, "|Hchannel:(%u[%u_]*)|h%[(.-)%]|h", function(kind, text)
		local key = LABEL_TO_TYPE[text] or kind
		local label = db.channelStyle == "name" and text or F.TypeShort(key) or text
		return "|Hchannel:" .. kind .. "|h" .. Tag(label) .. "|h"
	end, 1)
	if event == "CHAT_MSG_RAID_WARNING" and find(msg, RAID_WARNING_LABEL, 1, true) == 1 then
		local label = db.channelStyle == "name" and sub(RAID_WARNING_LABEL, 2, -2) or F.TypeShort("RAID_WARNING")
		msg = Tag(label) .. sub(msg, #RAID_WARNING_LABEL + 1)
	end
	return msg
end

-- "Thrall says: hi" -> "Thrall: hi". Whispers get a tag.

local SPEECH = {
	CHAT_MSG_SAY = { CHAT_SAY_GET },
	CHAT_MSG_YELL = { CHAT_YELL_GET },
	CHAT_MSG_WHISPER = { CHAT_WHISPER_GET, "WHISPER" },
	CHAT_MSG_WHISPER_INFORM = { CHAT_WHISPER_INFORM_GET, "WHISPER_INFORM" },
	CHAT_MSG_BN_WHISPER = { CHAT_BN_WHISPER_GET, "WHISPER" },
	CHAT_MSG_BN_WHISPER_INFORM = { CHAT_BN_WHISPER_INFORM_GET, "WHISPER_INFORM" },
}
for _, s in pairs(SPEECH) do
	s.pre, s.suf = s[1]:match("^(.-)%%s(.*)$")
end

local PLAYER_LINK = "|H%a*[Pp]layer:.-|h.-|h"

local function CompactSpeech(msg, event)
	local s = SPEECH[event]
	if not s or sub(msg, 1, #s.pre) ~= s.pre then return msg end
	local _, linkEnd = find(msg, PLAYER_LINK, #s.pre + 1)
	if not linkEnd or sub(msg, linkEnd + 1, linkEnd + #s.suf) ~= s.suf then return msg end
	local who = sub(msg, #s.pre + 1, linkEnd)
	local tag = s[2] and (Tag(F.TypeShort(s[2])) .. " ") or ""
	return tag .. who .. ": " .. sub(msg, linkEnd + #s.suf + 1)
end

-- Loot, money and XP lines, matched against the client's global strings.
local PLUS = "|cff5cff7a+|r "
local LOOT_EVENTS = { CHAT_MSG_LOOT = true, CHAT_MSG_MONEY = true, CHAT_MSG_CURRENCY = true, CHAT_MSG_COMBAT_XP_GAIN = true }
local LOOT = {
	{ LOOT_ITEM_SELF_MULTIPLE, PLUS .. "%1 x%2" },
	{ LOOT_ITEM_PUSHED_SELF_MULTIPLE, PLUS .. "%1 x%2" },
	{ CURRENCY_GAINED_MULTIPLE, PLUS .. "%1 x%2" },
	{ LOOT_ITEM_SELF, PLUS .. "%1" },
	{ LOOT_ITEM_PUSHED_SELF, PLUS .. "%1" },
	{ CURRENCY_GAINED, PLUS .. "%1" },
	{ LOOT_ITEM_CREATED_SELF, PLUS .. "%1 |cff888888crafted|r" },
	{ YOU_LOOT_MONEY, PLUS .. "%1" },
	{ LOOT_MONEY_SPLIT, PLUS .. "%1 |cff888888share|r" },
	{ COMBATLOG_XPGAIN_FIRSTPERSON, PLUS .. "%2 XP  |cff888888%1|r" },
	{ COMBATLOG_XPGAIN_FIRSTPERSON_UNNAMED, PLUS .. "%1 XP" },
}
for _, entry in ipairs(LOOT) do
	local p = gsub(Escape(entry[1]), "%%%%s", "(.-)")
	entry.pattern = "^" .. gsub(p, "%%%%d", "(%%d+)") .. "%.?$"
end

local function CompactLoot(msg)
	for _, entry in ipairs(LOOT) do
		local out, n = gsub(msg, entry.pattern, entry[2])
		if n > 0 then return out end
	end
	return msg
end

local function Names(msg)
	return (gsub(msg, "(|H%a*[Pp]layer:[^|]*|h)%[(.-)%](|h)", function(open, name, close)
		if db.hideRealm then name = gsub(name, "%-[^|%s]+", "", 1) end
		if db.nameBrackets then name = "[" .. name .. "]" end
		return open .. name .. close
	end))
end

local function OutsideLinks(msg, fn)
	local out, pos = {}, 1
	while true do
		local s, e = find(msg, "|H.-|h.-|h", pos)
		if not s then break end
		out[#out + 1] = fn(sub(msg, pos, s - 1))
		out[#out + 1] = sub(msg, s, e)
		pos = e + 1
	end
	out[#out + 1] = fn(sub(msg, pos))
	return concat(out)
end

local URL_PATTERNS = { "%a[%w+.-]*://[^%s|]+", "www%.[%w-]+%.[^%s|]+" }

local function LinkURL(url)
	local trail = url:match("[%.,;:!%?%)]+$")
	if trail then url = sub(url, 1, -#trail - 1) end
	return "|cff" .. UI.Hex(UI.colors.hot) .. "|Haddon:ShyChat:url:" .. url .. "|h" .. url .. "|h|r" .. (trail or "")
end

-- One pass per pattern. Each skips links the pass before made.
local function URLs(msg)
	for _, pattern in ipairs(URL_PATTERNS) do
		msg = OutsideLinks(msg, function(text) return (gsub(text, pattern, LinkURL)) end)
	end
	return msg
end

local mentionPatterns = {}

function F.RebuildMentions()
	wipe(mentionPatterns)
	local words = {}
	if db.mentionName then words[1] = UnitName("player") end
	for raw in db.keywords:gmatch("[^,]+") do
		local word = strtrim(raw)
		if word ~= "" then words[#words + 1] = word end
	end
	for _, word in ipairs(words) do
		local caseless = gsub(Escape(word), "%a", function(c) return "[" .. upper(c) .. lower(c) .. "]" end)
		mentionPatterns[#mentionPatterns + 1] = "%f[%w]" .. caseless .. "%f[%W]"
	end
end

local TIME_FORMATS = { ["24"] = "%H:%M", ["24s"] = "%H:%M:%S", ["12"] = "%I:%M %p", ["12s"] = "%I:%M:%S %p" }

local function Stamp(t, id)
	local text = date(TIME_FORMATS[db.timestamps], t)
	if db.timestamps == "12" or db.timestamps == "12s" then text = gsub(text, "^0", "") end
	local color = "|cff" .. UI.Hex(db.timeColor)
	if db.timeCopy then
		return color .. "|Haddon:ShyChat:line:" .. id .. "|h" .. text .. "|h|r "
	end
	return color .. text .. "|r "
end

-- A line's time as chat shows it, with a trailing space. Returns "" while timestamps are off.
function F.Time(t)
	if db.timestamps == "none" then return "" end
	local text = date(TIME_FORMATS[db.timestamps], t)
	if db.timestamps == "12" or db.timestamps == "12s" then text = gsub(text, "^0", "") end
	return "|cff" .. UI.Hex(db.timeColor) .. text .. "|r "
end

-- What someone said, as chat would show it, with web links clickable.
function F.Words(msg)
	if db.enabled then return URLs(msg) end
	return msg
end

-- Returns the new line, and true if it mentions you.
function F.Format(msg, event, t, id, author)
	if not db.enabled then return msg end
	if db.channelStyle ~= "blizzard" then msg = Channels(msg, event) end
	if db.compact then msg = CompactSpeech(msg, event) end
	if db.compactLoot and LOOT_EVENTS[event] then msg = CompactLoot(msg) end
	msg = Names(msg)
	msg = URLs(msg)

	local mentioned = false
	if author and #mentionPatterns > 0 and not Shy.IsMe(author) then
		local color = "|cff" .. UI.Hex(db.mentionColor)
		msg = OutsideLinks(msg, function(text)
			for _, pattern in ipairs(mentionPatterns) do
				text = gsub(text, pattern, function(word)
					mentioned = true
					return color .. word .. "|r"
				end)
			end
			return text
		end)
	end

	if db.timestamps ~= "none" and t then msg = Stamp(t, id) .. msg end
	return msg, mentioned
end

-- Nothing is written into the game's history. Each history entry is noted in our own tables as it comes. Its restyled
-- text is set on the frame's visible lines on every draw (the display callback). A line is formatted once and kept
-- until a setting changes. Then the frames only redraw. A line leaves these tables when the game drops its entry.

local meta = setmetatable({}, { __mode = "k" })     -- the game's entry -> what we know of its line
local byArgs = setmetatable({}, { __mode = "kv" })  -- event args table -> line. Copies and remade lines keep the args
-- Weak both ways because the line holds its args. The game's Lua never frees a weak key while its own value holds it.
-- The line lives as long as the game's entry does, through `meta`.
local byId = setmetatable({}, { __mode = "v" })     -- a timestamp link's id -> the line
local TEXTS = 512
local byText, ring, ringAt = {}, {}, 0              -- the newest lines by their words, for copies that carry nothing else
local watched = setmetatable({}, { __mode = "k" })  -- message frame -> "chat" (the game's windows) | "copy" (another's)
local version = 1                                   -- settings version the lines were formatted with
local nextId = 0
local Secret = issecretvalue

-- Returns { original, t, event, author, args, id, text, version }. `text` is set once shown.
local function Note(original, t, event, author, args)
	nextId = nextId + 1
	local line = { original = original, t = t, event = event, author = author, args = args, id = nextId }
	byId[nextId] = line
	if args then byArgs[args] = line end
	if not Secret(original) then
		ringAt = ringAt % TEXTS + 1
		local old = ring[ringAt]
		if old and byText[old.original] == old then byText[old.original] = nil end
		ring[ringAt] = line
		byText[original] = line
	end
	return line
end

-- The line as shown with current settings, formatted on first need. A secret line only gets its timestamp, and
-- nothing in it is read. Returns the text (nil keeps the game's) and whether it mentions you.
local function Shown(line)
	if line.version == version then return line.text end
	local text, hit
	if Secret(line.original) then
		if db.enabled and db.timestamps ~= "none" and line.t then text = Stamp(line.t, line.id) .. line.original end
	else
		text, hit = F.Format(line.original, line.event, line.t, line.id, line.author)
	end
	line.text, line.version = text, version
	return text, hit
end

-- Writes an earlier line into a window now, like an old whisper. It is stamped with the time it was said. When our
-- timestamps are off, that time goes before the words.
local saidAt
function F.AddAt(frame, text, r, g, b, t)
	if not (db.enabled and db.timestamps ~= "none") then text = F.Time(t) .. text end
	saidAt = t
	frame:AddMessage(text, r, g, b)
	saidAt = nil
end

-- Post-hook on each chat frame's AddMessage. The entry now at the front of the history is this line's.
-- The message, the author and the event can be secret.
function F.OnAddMessage(frame, message, r, g, b, infoID, accessID, typeID, event, eventArgs)
	if not Secret(message) and type(message) ~= "string" then return end
	local history = frame.historyBuffer
	local entry = history and history:GetEntryAtIndex(1)
	if not entry or meta[entry] then return end
	if not Secret(message) and entry.message ~= message then return end
	local args = not Secret(eventArgs) and type(eventArgs) == "table" and eventArgs or nil
	local author = args and args[2]
	if author and (Secret(author) or author == "") then author = nil end
	if Secret(event) then event = nil end
	local line = Note(message, saidAt or time(), event, author, args)
	meta[entry] = line
	local _, hit = Shown(line)
	if hit then ns.OnMention(args and args[11]) end
end

-- Finds an entry's line. First as noted, then by event args for a line the game remade (a censored line shown).
-- Then by text, for a line in another addon's copy.
local function LineOf(entry, copy)
	local line = meta[entry]
	if line then return line end
	local message = entry.message
	if Secret(message) then return nil end
	local extra = entry.extraData
	local args = type(extra) == "table" and extra[5]
	if not Secret(args) and type(args) == "table" then line = byArgs[args] end
	if line and line.original ~= message then
		-- The game uncensored it. Note it again with its first time.
		line = Note(message, line.t, line.event, line.author, args)
	end
	if not line and copy then line = byText[message] end
	if line then meta[entry] = line end
	return line
end

local function Draw(frame)
	local lines = frame.visibleLines
	if not lines then return end
	local copy = watched[frame] == "copy"
	for i = 1, #lines do
		local fontString = lines[i]
		local entry = fontString.messageInfo
		local line = entry and LineOf(entry, copy)
		if line then
			local text = Shown(line)
			if text ~= nil then fontString:SetText(text) end
		end
	end
end

local function Drawn(frame)
	local ok, err = pcall(Draw, frame)
	if not ok then geterrorhandler()(err) end
end

-- Shows a message frame's lines in our words. `kind` is "chat" for the game's windows, or "copy" for another addon's
-- frame of copied lines.
function F.Watch(frame, kind)
	if watched[frame] then return end
	if not frame.AddOnDisplayRefreshedCallback then return end
	watched[frame] = kind or "chat"
	frame:AddOnDisplayRefreshedCallback(Drawn)
	frame:MarkDisplayDirty()
end

function F.RerenderAll()
	version = version + 1
	for frame in pairs(watched) do frame:MarkDisplayDirty() end
end

-- Line `i` of a frame's history, counted as GetMessageInfo does (1 is the oldest). Returns the game's entry and our
-- line, or nil for a line that isn't ours.
function F.Line(frame, i)
	local history = frame.historyBuffer
	if not history then return nil end
	local entry = history:GetEntryAtIndex(history:GetNumElements() - i + 1)
	if not entry then return nil end
	return entry, LineOf(entry, watched[frame] == "copy")
end

-- Returns original, t, event, author and the shown text.
function F.About(line)
	return line.original, line.t, line.event, line.author, (Shown(line))
end

-- Puts a saved line back at the top of a window's history after a reload, and notes it.
function F.BackFill(frame, original, r, g, b, t, event, author)
	frame:BackFillMessage(original, r, g, b)
	local history = frame.historyBuffer
	local entry = history and history:GetEntryAtIndex(history:GetNumElements())
	if entry and not meta[entry] and entry.message == original then meta[entry] = Note(original, t, event, author) end
end

function F.FindLine(_, id)
	local line = id and byId[id]
	return line and (Shown(line)) or nil
end

function F.Init(settings)
	db = settings
	F.RebuildChannels()
	F.RebuildMentions()
end
