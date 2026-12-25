-- Unit cards, and the menus for a unit.
--
-- A unit's card has a "plate" at the top: the level on a tab, and the name on a health bar. One line about the unit
-- goes under it. The rest of the tooltip goes on the card below, or there's no card if nothing is left to say.
--
-- There are two menus. Extend adds emotes to the game's right-click menu on unit frames. T:PersonItems returns the
-- rows for a full menu, for other addons to show. Raid markers and pings are blocked for addons, so those rows are
-- secure buttons. Inspect is left out because Blizzard's InspectUnit would run tainted.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors

local Unit = {}
ns.Unit = Unit

local DOT = " \194\183 "
local RAID_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"

-- Returns the value, or nil if it's secret.
local function Open(value)
	if issecretvalue(value) then return nil end
	return value
end

-- The plate

-- Returns { text, color } for the class and its token ("ROGUE"), or nil.
local function ClassWord(unit)
	local class, token = UnitClass(unit)
	class, token = Open(class), Open(token)
	if not class then return nil end
	return { text = class, color = token and ns.ClassColor(token) or nil }, token
end

-- True when a friendly player's health bar is already in their class color, so the class doesn't need words. Enemy
-- players always get the words.
local function ClassShown(unit, look)
	if not (look and look.class and look.health) then return false end
	return Open(UnitCanAttack("player", unit)) == false
end

-- "Night Elf Rogue · Olympus Veterans". `shown` (from ClassShown) leaves out the class.
local function PlayerLine(unit, shown)
	local parts = {}
	local race = Open(UnitRace(unit))
	if race then parts[#parts + 1] = { text = race } end
	local class = not shown and ClassWord(unit)
	if class then
		if race then class.text = " " .. class.text end
		parts[#parts + 1] = class
	end
	local guild = Open(GetGuildInfo(unit))
	if guild and guild ~= "" then parts[#parts + 1] = { text = (#parts > 0 and DOT or "") .. guild } end
	return #parts > 0 and parts or nil
end

local LEVEL = TOOLTIP_UNIT_LEVEL:match("^(.-)%%s")   -- "Level "
local DROP_GLOBALS = { "FACTION_ALLIANCE", "FACTION_HORDE", "PVP_ENABLED", "CORPSE" }
local dropScratch = { said = {}, whole = {}, words = {} }
-- Removes color codes.
local function Plain(text)
	if not text:find("|", 1, true) then return text end
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
-- Removes the card's rows that repeat the plate or the line under it. The game may write a unit's class, race, guild
-- or creature type on separate lines, so each is also matched alone.
local function Drop(content, plate, unit, player)
	local said = dropScratch.said
	wipe(said)
	for _, name in ipairs(DROP_GLOBALS) do
		if _G[name] then said[_G[name]] = true end
	end
	local line = plate.line
	if line then
		local whole = dropScratch.whole
		wipe(whole)
		for i = 1, #line do whole[i] = line[i].text end
		said[table.concat(whole)] = true
		if #line == 1 then said[line[1].text] = true end
	end
	if unit then
		local kind, family = Open(UnitCreatureType(unit)), Open(UnitCreatureFamily(unit))
		if kind then said[kind] = true end
		if family then said[family] = true end
		local class = Open(UnitClass(unit))
		if class then said[class] = true end
		if player then
			local race = Open(UnitRace(unit))
			if race then said[race] = true end
			local guild = Open(GetGuildInfo(unit))
			if guild and guild ~= "" then
				said[guild] = true
				said["<" .. guild .. ">"] = true
			end
		end
	end
	for at = #content.body, 1, -1 do
		local rows = content.body[at].rows
		if rows then
			for i = #rows, 1, -1 do
				local row = rows[i]
				local text = type(row.text) == "string" and Plain(row.text) or nil
				-- The level line may have "+5" at the right (LevelLine in ShyTip.lua). The plate shows that too.
				local level = text and unit and LEVEL and LEVEL ~= "" and text:find(LEVEL, 1, true) == 1
				if text and ((not row.right and said[text]) or level) then
					table.remove(rows, i)
				end
			end
			if #rows == 0 then table.remove(content.body, at) end
		end
	end
end

-- Sets the plate's PvP crest, elite or rare mark, and dead state. Enemy players get a name in the Enemy color and a
-- level tab in their class color.
local function Flag(plate, unit, player)
	plate.crest = UI.PvPCrest(unit)
	plate.rank = UI.UnitRank(unit)
	plate.dead = UI.UnitDead(unit) or nil
	local attack = Open(UnitCanAttack("player", unit))
	if player and attack then
		plate.titleColor = T.db.colors.hostile
		local word = ClassWord(unit)
		plate.levelColor = word and word.color or nil
	end
end

-- Marks at the right end of the plate, the same ones the unit's nameplate has

-- `coords` picks part of the file, like SetTexCoord. nil shows all of it.
local function Picture(art, file, coords, color)
	UI.Mipped(art, file)
	if coords then art:SetTexCoord(unpack(coords)) else art:SetTexCoord(0, 1, 0, 1) end
	art:SetVertexColor(color[1], color[2], color[3])
end

local LAYERS = { "back", "face", "over" }   -- a tag's optional extra textures: two behind its picture, one over it

-- A mark another addon set with Shy.Tip.Glance, such as ShyQuest's quest mark.
local function TagSeat(tag)
	return { key = "shytip-tag", tag = tag, set = function(seat)
		if not seat.art then
			seat.back = seat:CreateTexture(nil, "BORDER")
			seat.face = seat:CreateTexture(nil, "BORDER", nil, 1)
			seat.art = seat:CreateTexture(nil, "ARTWORK")
			seat.over = seat:CreateTexture(nil, "OVERLAY")
			for _, key in ipairs(LAYERS) do seat[key]:SetAllPoints() end
			seat.art:SetAllPoints()
			seat.count = UI.Words(seat, UI.NameFont(UI.TYPE.tiny), { 1, 1, 1 })
			seat.count:SetPoint("LEFT", seat, "RIGHT", 2, UI.NameLift(9))
		end
		Picture(seat.art, tag.texture, tag.coords, tag.color or C.hot)
		for _, key in ipairs(LAYERS) do
			local layer = tag[key]
			seat[key]:SetShown(layer ~= nil)
			if layer then Picture(seat[key], layer.texture or tag.texture, layer.coords, layer.color or C.hot) end
		end
		seat.count:SetText(tag.count and tostring(tag.count) or "")
		seat.after = tag.count and (2 + math.ceil(seat.count:GetStringWidth())) or nil   -- extra width for the count
	end }
end

-- Returns a unit token for a GUID, or nil. `hint` is a token to try when the game doesn't return one.
local function TokenOf(guid, hint)
	local unit = UnitTokenFromGUID(guid)
	if not issecretvalue(unit) and unit then return unit end
	local theirs = hint and UnitGUID(hint)
	if theirs and not issecretvalue(theirs) and theirs == guid then return hint end
end

local function RaidSeatSet(seat)
	if not seat.art then
		seat.art = seat:CreateTexture(nil, "ARTWORK")
		seat.art:SetAllPoints()
		seat.art:SetTexture(RAID_ICONS)
	end
	seat.there = false
end

-- The unit's raid marker. `live` runs while the card is up, so a marker set in the meantime appears. It returns
-- whether to show one. `shown` is a marker the tag already shows, so it isn't shown twice.
local function RaidSeat(guid, hint, shown)
	return { key = "shytip-raid", guid = guid, set = RaidSeatSet, live = function(seat)
		local unit = TokenOf(guid, hint)
		if not unit then return seat.there end
		-- The index can be secret. SetRaidTargetIconTexture accepts that.
		local index = GetRaidTargetIndex(unit)
		seat.there = issecretvalue(index) or (index ~= nil and index ~= shown)
		if seat.there then SetRaidTargetIconTexture(seat.art, index) end
		return seat.there
	end }
end

-- Pings can't be shown here. The game doesn't let addons use its ping events (UNIT_PING_PIN_ADDED).

-- An NPC's title ("Innkeeper") if it has one, otherwise its creature type and class ("Humanoid · Mage"). The title is
-- the tooltip's second line, where other creatures have their level. Warrior is left out because it's the class the
-- game gives ordinary creatures.
local function CreatureLine(about, unit)
	local second = about.lines[2]
	if second and second.text ~= "" and not second.right and not (LEVEL and LEVEL ~= "" and second.text:find(LEVEL, 1, true) == 1) then
		return { { text = second.text, color = second.color } }
	end
	if not unit then return nil end
	local kind, family = Open(UnitCreatureType(unit)), Open(UnitCreatureFamily(unit))
	local parts = {}
	if kind then parts[1] = { text = family and (kind .. DOT .. family) or kind } end
	local class, token = ClassWord(unit)
	if class and token ~= "WARRIOR" then
		if kind then class.text = DOT .. class.text end
		parts[#parts + 1] = class
	end
	return #parts > 0 and parts or nil
end

local function TipUnit(tip)
	local _, token = tip:GetUnit()
	return Open(token)
end

-- Functions and target tokens kept for each unit token, so a tooltip that keeps being rewritten makes no garbage.
local unitClosures = {
	percent = {}, hurt = {}, power = {}, target = {},
	bar = setmetatable({}, { __mode = "k" }),
}

local function PercentFn(unit)
	local fn = unitClosures.percent[unit]
	if not fn then
		fn = function() return UnitHealthPercent(unit, true, CurveConstants.ScaleTo100) end
		unitClosures.percent[unit] = fn
	end
	return fn
end

local function HurtFn(unit)
	local fn = unitClosures.hurt[unit]
	if not fn then
		fn = function() return UnitHealthPercent(unit, true, UI.HurtCurve()) end
		unitClosures.hurt[unit] = fn
	end
	return fn
end

local function PowerFn(unit)
	local fn = unitClosures.power[unit]
	if not fn then
		fn = function() return UnitPower(unit), UnitPowerMax(unit), (UnitPowerType(unit)) end
		unitClosures.power[unit] = fn
	end
	return fn
end

local function BarLiveFn(bar)
	local fn = unitClosures.bar[bar]
	if not fn then
		fn = function() return bar:GetValue() end
		unitClosures.bar[bar] = fn
	end
	return fn
end

-- Sets the plate's level, health percent and power. Returns whether the unit is a player.
local function Rank(plate, unit)
	local level = Open(UnitLevel(unit))
	if type(level) == "number" then plate.level = level > 0 and tostring(level) or "??" end
	local player = Open(UnitIsPlayer(unit)) == true
	if CurveConstants and CurveConstants.ScaleTo100 then
		plate.percent = PercentFn(unit)
		plate.hurt = HurtFn(unit)   -- the percent's opacity: 0 at full health
	end
	if player then
		plate.power = PowerFn(unit)
	end
	return player
end

local function OneLine(player, unit, about, shown)
	return (player and unit and PlayerLine(unit, shown)) or (not player and CreatureLine(about, unit)) or nil
end

-- The card would cover the line under the plate, so if there is a card, the line becomes its first row.
local function LineFirst(content, plate)
	local line, body = plate.line, content.body
	if not line or #body == 0 then return end
	local words = dropScratch.words
	wipe(words)
	for i = 1, #line do
		local part = line[i]
		words[i] = part.color and UI.Wrap(part.color, part.text) or part.text
	end
	table.insert(body, 1, { rows = { { text = table.concat(words), caption = true } } })
	plate.line = nil
end

-- Lines like "Skinnable" and "Requires Mining" are left off the card.
local GATHER = { "UNIT_SKINNABLE_LEATHER", "UNIT_SKINNABLE_HERB", "UNIT_SKINNABLE_ROCK", "UNIT_SKINNABLE_BOLTS" }
local function Gathering(text)
	for _, key in ipairs(GATHER) do
		if _G[key] == text then return true end
	end
	return false
end
local function Ungather(content)
	for at = #content.body, 1, -1 do
		local rows = content.body[at].rows
		if rows then
			for i = #rows, 1, -1 do
				local row = rows[i]
				if type(row.text) == "string" and not row.right and Gathering(Plain(row.text)) then
					table.remove(rows, i)
					if #rows == 0 and not content.body[at].title then table.remove(content.body, at) end
				end
			end
		end
	end
end

-- Adds the unit's target as the last row.
local function Targeting(content, unit)
	local theirs = unitClosures.target[unit]
	if not theirs then
		theirs = unit .. "target"
		unitClosures.target[unit] = theirs
	end
	if Open(UnitExists(theirs)) ~= true then return end
	local name = Open(UnitIsUnit(theirs, "player")) == true and "you" or Open(UnitName(theirs))
	if type(name) ~= "string" then return end
	local body = content.body
	local last = body[#body]
	if not (last and last.rows) then
		last = { rows = {} }
		body[#body + 1] = last
	end
	last.rows[#last.rows + 1] = { text = "Targeting", color = C.dim, right = name }
end

-- Adds a plate to the card content Wing.lua built, and removes what the plate shows from it.
--   about.look    the unit's colors (ns.LookOf)
--   about.lines   the tooltip's lines
--   about.data    the game's data for the tooltip
function Unit.Plate(content, about)
	local tip, look = about.tip, about.look
	local plate = { title = about.name }
	-- pcall, because unit functions can error on the tooltip's unit.
	local got, unit = pcall(TipUnit, tip)
	if not got then unit = nil end
	local player = false
	if unit then
		local ok, is = pcall(Rank, plate, unit)
		if ok then player = is end
	end
	-- Health can be secret, so the tooltip bar's value goes straight to ours and is never compared.
	local color = look and look.health or C.good
	local bar = tip.StatusBar
	local shown = type(bar) == "table" and bar:IsShown()
	if shown and not issecretvalue(shown) then
		plate.health = { live = BarLiveFn(bar), color = color }
	else
		plate.health, plate.percent = { color = color }, nil
	end
	local danger = look and look.danger
	if danger then
		plate.danger = { color = danger.base, tab = danger.above and danger.above > 0 and ("+" .. danger.above) or nil }
	end
	local shown = false
	if unit and player then
		local got, is = pcall(ClassShown, unit, look)
		shown = got and is
	end
	local ok, line = pcall(OneLine, player, unit, about, shown)
	if ok then plate.line = line end
	pcall(Drop, content, plate, unit, player)
	pcall(Ungather, content)
	if unit then pcall(Flag, plate, unit, player) end
	local glance = ns.GlanceOf(tip)
	local guid = Open(about.data.guid)
	local tag = glance and glance.tag
	local marks = {}
	if tag then marks[#marks + 1] = TagSeat(tag) end
	if type(guid) == "string" then
		marks[#marks + 1] = RaidSeat(guid, unit, tag and tag.mark)
	end
	plate.marks = marks
	if unit then pcall(Targeting, content, unit) end
	pcall(LineFirst, content, plate)
	content.plate = plate
	content.title, content.titleColor, content.kind, content.key = nil, nil, nil, nil
	content.light, content.pulse, content.wash = nil, nil, nil
	content.open = nil
end

-- Menus

-- Returns { guid, name, kind } for a unit, or nil for yourself and when anything is secret.
--   "friend"  a player you can't attack       "foe"    a player you can
--   "npc"     anyone else you can't attack    "enemy"  a creature you can
local function Who(unit)
	local guid = Open(UnitGUID(unit))
	if type(guid) ~= "string" then return nil end
	local attack, player = Open(UnitCanAttack("player", unit)), Open(UnitIsPlayer(unit))
	if attack == nil or player == nil then return nil end
	local mine = Open(UnitGUID("player"))
	if mine == guid then return nil end
	local name, surname = UnitNameUnmodified(unit)
	if issecretvalue(name) or issecretvalue(surname) or type(name) ~= "string" then return nil end
	if surname and surname ~= "" then name = name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname end
	local kind = player and (attack and "foe" or "friend") or (attack and "enemy" or "npc")
	return { guid = guid, name = name, kind = kind }
end

-- Returns "target" if it's them, otherwise any unit token the game has for them, or nil.
local function Token(who)
	local target = UnitGUID("target")
	if not issecretvalue(target) and target == who.guid then return "target" end
	local unit = UnitTokenFromGUID(who.guid)
	if issecretvalue(unit) then return nil end
	return unit
end

local GREETINGS = { "WAVE", "HELLO", "CHEER", "HUG", "CONGRATULATE" }   -- first in the emote list
-- Left out, because they aren't aimed at anyone.
local ALONE = { STAND = true, SIT = true, SLEEP = true, KNEEL = true, LEAN = true, EAT = true, TALK = true }

-- The emote icons are one white sheet of 8 by 4 cells. EMOTE_CELLS must match its order.
local EMOTE_ART = "Interface\\AddOns\\ShyTip\\Media\\Emotes"
local EMOTE_COLS, EMOTE_ROWS = 8, 4
local EMOTE_CELLS = { "THANK", "WAVE", "HELLO", "CHEER", "HUG", "CONGRATULATE", "BOW", "DANCE",
	"APPLAUD", "BEG", "CHICKEN", "CRY", "FLEX", "KISS", "LAUGH", "POINT", "ROAR", "RUDE", "SALUTE", "SHY" }
local EMOTE_AT = {}
for index, token in ipairs(EMOTE_CELLS) do EMOTE_AT[token] = index - 1 end

local function EmoteIcon(token)
	local at = EMOTE_AT[token]
	if not at then return nil end
	local col, row = at % EMOTE_COLS, math.floor(at / EMOTE_COLS)
	return { { EMOTE_ART, C.head, coords = { col / EMOTE_COLS, (col + 1) / EMOTE_COLS, row / EMOTE_ROWS, (row + 1) / EMOTE_ROWS } } }
end

-- Without a name, an emote goes to your target. That's used for an NPC or mob you have targeted.
local function Emote(who, token)
	if who.kind ~= "friend" and who.kind ~= "foe" and Token(who) == "target" then
		C_ChatInfo.PerformEmote(token)
	else
		C_ChatInfo.PerformEmote(token, who.name)
	end
end

local function Emotes(who)
	local list, seen = {}, {}
	local function Add(token)
		if seen[token] or ALONE[token] then return end
		seen[token] = true
		list[#list + 1] = { text = token:sub(1, 1) .. token:sub(2):lower(), icon = EmoteIcon(token), click = function() Emote(who, token) end }
	end
	for _, token in ipairs(GREETINGS) do Add(token) end
	for _, token in ipairs(EmoteList or {}) do Add(token) end
	return list
end

local MARKS = 8

local function Marks()
	local list = {}
	for index = 1, MARKS do
		list[index] = { text = _G["RAID_TARGET_" .. index] or ("Mark " .. index),
			icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index,
			secure = { type = "raidtarget", action = "toggle", marker = index, unit = "target" } }
	end
	list[#list + 1] = { divider = true }
	list[#list + 1] = { text = "No mark", secure = { type = "raidtarget", action = "clear", unit = "target" } }
	return list
end

-- `number` is what /ping calls it.
local PINGS = {
	{ name = "PING_TYPE_ATTACK", word = "Attack", number = 1 },
	{ name = "PING_TYPE_ASSIST", word = "Assist", number = 4 },
	{ name = "PING_TYPE_WARNING", word = "Warning", number = 2 },
	{ name = "PING_TYPE_ON_MY_WAY", word = "On my way", number = 3 },
}

local function Pings()
	if not (C_Ping and C_Ping.IsPingSystemEnabled and C_Ping.IsPingSystemEnabled()) then return nil end
	local list = {}
	for index, ping in ipairs(PINGS) do
		list[index] = { text = _G[ping.name] or ping.word, secure = { type = "macro", macrotext = "/ping [@target] " .. ping.number } }
	end
	return list
end

-- What you say in /say when you invite someone or ask to join them, since the invite itself can arrive late.
local OFFER = {
	"hey %s, want to group up? sent you an invite",
	"%s, invite's on its way if you want to team up",
	"hey %s, tossed you an invite if you're up for it",
}
local ASK = {
	"hey %s, mind if I join you?",
	"%s, got room for one more?",
	"hey %s, could I get an invite?",
}
local saidLast = {}

-- Never says the same line twice in a row.
local function Say(lines, who)
	local first = who.name:match("^(%S+)") or who.name
	local pick = math.random(#lines)
	if pick == saidLast[lines] then pick = pick % #lines + 1 end
	saidLast[lines] = pick
	C_ChatInfo.SendChatMessage(lines[pick]:format(first), "SAY")
end

-- Adds the last rows of OtherItems. A friendly player's menu has them in another order (Items).
local function Common(items, who)
	items[#items + 1] = { text = "Mark", tip = "Puts a raid marker on them.", items = Marks() }
	local pings = Pings()
	if pings then items[#items + 1] = { text = "Ping", tip = "Pings them for your group.", items = pings } end
	items[#items + 1] = { divider = true }
	items[#items + 1] = { text = "Copy their name", click = function() UI.ShowCopyBox("Their name", who.name) end }
	return items
end

local SKULL, ATTACK = 8, 1   -- the raid marker, and /ping's number

-- Adds the one-click rows at the top of a menu.
local function Quick(items, who)
	local foe = who.kind == "enemy" or who.kind == "foe"
	local thank = { text = "Thank", detail = "emote", icon = EmoteIcon("THANK"), click = function() Emote(who, "THANK") end }
	local wave = { text = "Wave", detail = "emote", icon = EmoteIcon("WAVE"), click = function() Emote(who, "WAVE") end }
	local skull = { text = _G["RAID_TARGET_" .. SKULL] or "Skull", detail = "mark",
		icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. SKULL,
		secure = { type = "raidtarget", action = "toggle", marker = SKULL, unit = "target" } }
	local ping
	if C_Ping and C_Ping.IsPingSystemEnabled and C_Ping.IsPingSystemEnabled() then
		local kit = C_Ping.GetTextureKitForType and Enum.PingSubjectType and C_Ping.GetTextureKitForType(Enum.PingSubjectType.Attack)
		ping = { text = _G.PING_TYPE_ATTACK or "Attack", detail = "ping", icon = kit and { { atlas = "Ping_Wheel_Icon_" .. kit } } or nil,
			secure = { type = "macro", macrotext = "/ping [@target] " .. ATTACK } }
	end
	if foe then
		if ping then items[#items + 1] = ping end
		items[#items + 1] = skull
		if who.kind == "foe" then items[#items + 1] = wave end
	else
		items[#items + 1] = thank
		items[#items + 1] = wave
		items[#items + 1] = skull
		if ping then items[#items + 1] = ping end
	end
	items[#items + 1] = { divider = true }
	return items
end

-- The menu for an NPC, a mob or an enemy player.
local function OtherItems(who, heading)
	local items = Quick({ { heading = heading or who.name } }, who)
	items[#items + 1] = { text = who.kind == "npc" and "More emotes" or "Emote", items = Emotes(who) }
	return Common(items, who)
end

local function Items(who, heading)
	if who.kind ~= "friend" then return OtherItems(who, heading) end
	local pings = Pings()
	local items = Quick({ { heading = heading or who.name } }, who)
	for _, item in ipairs({
		{ text = "Whisper", primary = true, click = function() Shy.UI.Whisper(who.name) end },
		{ text = "More emotes", items = Emotes(who) },
		{ divider = true },
		{ text = "Invite to group", tip = "Sends an invite and tells them in /say, since invites can be slow to arrive.", click = function()
			C_PartyInfo.InviteUnit(who.name)
			Say(OFFER, who)
		end },
		{ text = "Ask to join their group", tip = "Requests an invite from their group leader and asks them in /say.", click = function()
			C_PartyInfo.RequestInviteFromUnit(who.name)
			Say(ASK, who)
		end },
		{ text = "Trade", tip = "They must be your target and in range.", click = function()
			local unit = Token(who)
			if unit then InitiateTrade(unit) else T:Print("target " .. who.name .. " first to trade with them.") end
		end },
		{ text = "Duel", click = function() StartDuel(who.name, true) end },
		{ text = "Follow", click = function() FollowUnit(who.name, true) end },
		{ text = "Mark", tip = "Puts a raid marker on them.", items = Marks() },
	}) do items[#items + 1] = item end
	if pings then items[#items + 1] = { text = "Ping", tip = "Pings them for your group.", items = pings } end
	items[#items + 1] = { divider = true }
	items[#items + 1] = { text = "Add friend", click = function() C_FriendList.AddFriend(who.name) end }
	items[#items + 1] = { text = "Copy their name", click = function() UI.ShowCopyBox("Their name", who.name) end }
	items[#items + 1] = { text = "Ignore", danger = true, color = UI.colors.bad, confirm = "Ignore them?", click = function() C_FriendList.AddIgnore(who.name) end }
	return items
end

-- Secure buttons can't be set up in combat, so those rows are disabled then.
local function Fought(items)
	if not InCombatLockdown() then return items end
	for _, item in ipairs(items) do
		if item.secure then item.disabled, item.tip = true, "You can use it after the fight." end
		if item.items then Fought(item.items) end
	end
	return items
end

-- For other addons (Shy.addons.Tip:PersonItems). Returns menu rows for someone. The marker and ping rows act on your
-- target, whoever that is.
--   who       { name, guid, kind }, with the kinds from Who
--   heading   their name if nil
function T:PersonItems(who, heading)
	return Fought(Items(who, heading))
end

-- The game's unit menu

-- The menus that get our rows, by the game's tag without "MENU_UNIT_". Yours and your pet's are left alone.
local MENUS = { "PLAYER", "ENEMY_PLAYER", "PARTY", "RAID_PLAYER", "RAID", "TARGET", "FOCUS", "OTHERPET", "BOSS" }
-- These already have a row that copies the name.
local NAMED = { PLAYER = true, ENEMY_PLAYER = true, PARTY = true, RAID_PLAYER = true }

-- Adds emotes below the game's rows when a menu opens. `context` is the game's: { unit, which }.
local function Extend(_, root, context)
	-- With the gamepad interface on, added rows would taint the bindings in Blizzard's MenuFooter.
	if not T.db.emotes or (UI.PadOn and UI.PadOn()) then return end
	local unit = type(context) == "table" and context.unit
	if type(unit) ~= "string" then return end
	local known, who = pcall(Who, unit)
	if not (known and who) then return end
	if not NAMED[context.which] then
		root:CreateButton("Copy their name", function() UI.ShowCopyBox("Their name", who.name) end)
	end
	root:CreateDivider()
	local quick = false
	if who.kind == "friend" or who.kind == "npc" then
		root:CreateButton("Thank", function() Emote(who, "THANK") end)
		quick = true
	end
	if who.kind ~= "enemy" then
		root:CreateButton("Wave", function() Emote(who, "WAVE") end)
		quick = true
	end
	local more = root:CreateButton(quick and "More emotes" or "Emote")
	for _, item in ipairs(Emotes(who)) do more:CreateButton(item.text, item.click) end
end

local started

function Unit.Start()
	if started then return end
	started = true
	for _, which in ipairs(MENUS) do Menu.ModifyMenu("MENU_UNIT_" .. which, Extend) end
end
