-- The away screen ("the board"), shown after you've been idle for a while with the HUD faded. Immersion.lua decides
-- when, and counts the time away and what came in.
--
-- Parts: a dark veil over the world, your chat and whispers on the left, a header above them, your character on a
-- floor along the bottom, a footer on that floor, and "the story" on the right (totals, then your statistics
-- scrolling up like credits). Nothing here takes the mouse.
--
--   Shy.Immersion.board.Set(depth, now, since, came)  depth: 0 (hidden) to 1 (fully up). now: GetTime().
--                                                     since: time away, as text. came: list of { word, text }
--   Shy.Immersion.board.Drop()                        hides it at once
--   Shy.Immersion.board.HasMap()                      true while the board has the minimap hidden
--   Shy.Immersion.board.frame / .chat / .whispers     nil until the board is first built
--   Shy.Immersion.board.vitals                        the header's status line (fps, latency, durability...)
--   Shy.Immersion.board.name                          your name in the footer
--   Shy.Immersion.board.story                         heads (totals), entries (scrolling lines), rows (their frames)
--
-- Chat lines are copied from the selected chat window and passed on without being read, since they can be secret.
-- New lines are copied a frame late, so ShyChat has rewritten them by then. Whispers come from the Whispers tab, or
-- else the first window that shows whispers.
--
-- The game draws the minimap and its blips at full strength whatever the alpha above them, so the board hides the
-- minimap. A skin that folds its map when the minimap hides must check HasMap first.

local Shy = Shy
local UI, Theme, B, I, S = Shy.UI, Shy.Theme, Shy.Brand, Shy.Immersion, Shy.Setup
local C = UI.colors
local MEDIA = Shy.MEDIA
local max, min, sin, pi = math.max, math.min, math.sin, math.pi

local EDGE = 48            -- margin from the screen's edges
local FOOT = 92            -- the floor's height
local FLOOR_RISE = 40      -- how far the floor slides up as the board appears
local FOOT_IN = 14         -- gap above the footer's text
local WORDS_UP = 500       -- frame levels between the text and the board; the native look's floor reaches 400
local CHAT_W = 0.44        -- share of the screen's width
local CHAT_LIFT = 22       -- gap between the chat and the floor
local HEAD_H = 92
local TEXT = UI.TYPE.heading   -- chat text size
local LINES = 150          -- chat lines kept
local WHISPER_SHARE = 0.38 -- the most of the chat column whispers can take
local WHISPER_HEAD = 30    -- the whispers title's height
local LINE_H = 25          -- one chat line with its spacing, roughly
local WHISPER_GAP = 18     -- between the whispers and the chat below
local FIGURE_X = 0.71      -- your character's middle, as a share of the screen's width
local FIGURE_H = 0.60      -- share of the screen's height
local FIGURE_RISE = 14
local HALO = 1.1           -- share of the character's height
local HALO_AT = 0.62       -- the halo's middle, as a share of the character's height
local DISTANCE = 1.1       -- camera distance
local TURN = 0.35          -- radians, toward the text
local EMBLEM = 40
local VEIL = 0.52          -- alpha
local DUSK = 0.45          -- extra darkness behind the chat (alpha at the screen's left edge)
local DUSK_W = 0.55        -- share of the screen's width
local STAGE_UP, STAGE_DOWN = 90, 110   -- the floor's background, above and below its line
local SHADE_H, LIGHT_H = 32, 16
local GLOW_UP, GLOW_DOWN = 40, 24
local GLEAM_W, GLEAM_H = 128, 16
local MAP_GONE = 0.5       -- depth at which the minimap hides
local WHISPER_EVENTS = { CHAT_MSG_WHISPER = true, CHAT_MSG_WHISPER_INFORM = true, CHAT_MSG_BN_WHISPER = true,
	CHAT_MSG_BN_WHISPER_INFORM = true }

local board, ui = nil, {}
local up, lastDepth, at = false, 0, 0
local mirrored = {}        -- chat windows already hooked
local current, source      -- the chat window copied, and the one whispers come from
local own                  -- the Whispers tab, or nil
local heard = {}           -- chat window -> lines it got since the last Sync
local syncing = false
local whispers = 0         -- whisper lines shown
local mapHidden = false

local Board = {}
I.board = Board

local function Ease(a, b, v)
	local t = min(1, max(0, (v - a) / (b - a)))
	return t * t * (3 - 2 * t)
end

local function Art(parent, file, layer, sub, color, alpha)
	local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
	t:SetTexture(MEDIA .. file)
	if color then UI.Tint(t, color, alpha or 1) end
	return t
end

local function Light(parent, file, layer, sub, color)
	local t = Art(parent, file, layer or "OVERLAY", sub, color or Theme.Accent)
	t:SetBlendMode("ADD")
	return t
end

local function Plain(v)
	if issecretvalue(v) then return nil end
	return v
end

local function Shown(frame)
	if type(frame) ~= "table" or not frame.IsShown then return false end
	local shown = frame:IsShown()
	return not issecretvalue(shown) and shown == true
end

-- UI.Text in the font for running text. SetFontObject resets the color, so it's set again.
local function Words(parent, size, color, face)
	local fs = UI.Text(parent, "", size, false, color)
	fs:SetFontObject(face or UI.TextFont(size))
	UI.Ink(fs, color or C.text)
	return fs
end

-- Chat windows

local function Window(id)
	return rawget(_G, "ChatFrame" .. id)
end

local function Id(frame)
	for id = 1, Constants.ChatFrameConstants.MaxChatWindows do
		if Window(id) == frame then return id end
	end
end

local function CarriesWhispers(id)
	for _, group in ipairs({ GetChatWindowMessages(id) }) do
		if group == "WHISPER" or group == "BN_WHISPER" then return true end
	end
	return false
end

-- The selected chat tab, or else the first visible window. Never the combat log.
local function Current()
	local dock = GENERAL_CHAT_DOCK
	local selected = type(dock) == "table" and dock.selected
	if Shown(selected) and not IsCombatLog(selected) then return selected end
	local found
	ChatFrameUtil.ForEachChatFrame(function(frame)
		if not found and Shown(frame) and not IsCombatLog(frame) then found = frame end
	end)
	return found
end

-- The window to copy whispers from: the Whispers tab, else the current one if it shows whispers, else the first that
-- does.
local function Source()
	if own then return own end
	local id = current and Id(current)
	if id and CarriesWhispers(id) then return current end
	for i = 1, Constants.ChatFrameConstants.MaxChatWindows do
		local frame = Window(i)
		if frame and not IsCombatLog(frame) and CarriesWhispers(i) then return frame end
	end
end

-- Chat lines

-- Takes a line's values after its text and color. The game puts the chat event fourth.
local function IsWhisper(...)
	local event = select(4, ...)
	return not issecretvalue(event) and WHISPER_EVENTS[event] == true
end

-- Adds a line to `onto`. `...` is what GetMessageInfo returned.
local function Place(onto, whispersOnly, ...)
	if select("#", ...) == 0 then return end
	if whispersOnly and not IsWhisper(select(5, ...)) then return end
	onto:AddMessage(...)
	if onto == ui.whispers then whispers = whispers + 1 end
end

-- Shows the whispers section when there are whispers, unless you're on the Whispers tab. It allows a line and a half
-- for each, since long ones wrap.
local function Layout()
	local section = whispers > 0 and current ~= own
	ui.whisperHead:SetShown(section)
	ui.whispers:SetShown(section)
	if section then
		ui.whispers:SetHeight(max(LINE_H, min(ui.whisperRoom or LINE_H, (whispers * 1.5 + 0.5) * LINE_H)))
		ui.chat:SetPoint("TOPLEFT", ui.whispers, "BOTTOMLEFT", 0, -WHISPER_GAP)
	else
		ui.chat:SetPoint("TOPLEFT", board, "TOPLEFT", EDGE, -(EDGE + HEAD_H))
	end
end

-- Copies the newest `count` lines. Message 1 is the oldest.
local function Copy(frame, count, onto, whispersOnly)
	local n = frame:GetNumMessages()
	if issecretvalue(n) or type(n) ~= "number" then return end
	for i = max(1, n - min(count, LINES) + 1), n do Place(onto, whispersOnly, frame:GetMessageInfo(i)) end
end

local function Fill()
	ui.chat:Clear()
	ui.whispers:Clear()
	whispers = 0
	if current then Copy(current, LINES, ui.chat, false) end
	if source and current ~= own then Copy(source, LINES, ui.whispers, source ~= own) end
	Layout()
	ui.chat:ScrollToBottom()
	ui.whispers:ScrollToBottom()
end

-- Copies the lines that came in since the last call. Runs a frame after them, once ShyChat has rewritten them.
local function Sync()
	syncing = false
	if not up then
		wipe(heard)
		return
	end
	for frame, n in pairs(heard) do
		if frame == current then Copy(frame, n, ui.chat, false) end
		if frame == source and current ~= own then Copy(frame, n, ui.whispers, source ~= own) end
	end
	wipe(heard)
	Layout()
end

local function Echo(frame)
	if not up or not (frame == current or frame == source) then return end
	heard[frame] = (heard[frame] or 0) + 1
	if syncing then return end
	syncing = true
	C_Timer.After(0, Sync)
end

local function Mirror()
	ChatFrameUtil.ForEachChatFrame(function(frame)
		if mirrored[frame] or IsCombatLog(frame) then return end
		mirrored[frame] = true
		hooksecurefunc(frame, "AddMessage", Shy.Clocked("away: a chat line", Echo))
	end)
end

-- Building it

-- Places the footer. Some looks draw a frame along the floor's top edge (Stage.lua), and it goes below that.
local function Foot()
	if not ui.name then return end
	local top = Shy.Stage and Shy.Stage.FloorTop() or 0
	ui.name:SetPoint("TOPLEFT", ui.line, "TOPLEFT", EDGE, -(top + FOOT_IN))
	ui.gold:SetPoint("TOPRIGHT", ui.line, "TOPRIGHT", -EDGE, -(top + FOOT_IN))
	ui.clock:SetPoint("CENTER", ui.line, "TOP", 0, -(top + (FOOT - top) / 2))
end

local function BuildFloor()
	local line = CreateFrame("Frame", nil, board)
	ui.line = line
	line:SetHeight(1)
	line:SetPoint("LEFT", board, "LEFT")
	line:SetPoint("RIGHT", board, "RIGHT")
	line:SetPoint("BOTTOM", board, "BOTTOM", 0, FOOT)
	-- The background fades in above the line and is solid below it.
	local floor = CreateFrame("Frame", nil, board)
	ui.floor = floor
	floor:SetAllPoints()
	floor:SetAlpha(0)
	local fade = Art(floor, "TalkStage", "BACKGROUND", -6, C.panel, 0.9)
	fade:SetPoint("TOPLEFT", line, "TOPLEFT", 0, STAGE_UP)
	fade:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, STAGE_UP)
	fade:SetHeight(STAGE_UP + STAGE_DOWN)
	local ground = floor:CreateTexture(nil, "BACKGROUND", nil, -6)
	UI.Paint(ground, C.panel, 0.9)
	ground:SetPoint("TOPLEFT", fade, "BOTTOMLEFT")
	ground:SetPoint("BOTTOMRIGHT", board, "BOTTOMRIGHT")
	local frost = floor:CreateTexture(nil, "BACKGROUND", nil, -5)
	UI.Frost(frost)
	frost:SetAlpha(0.25)
	frost:SetPoint("TOPLEFT", fade, "TOPLEFT")
	frost:SetPoint("BOTTOMRIGHT", ground, "BOTTOMRIGHT")
	local mask = floor:CreateMaskTexture()
	mask:SetTexture(MEDIA .. "TalkStageMask", "CLAMP", "CLAMP")
	mask:SetAllPoints(fade)
	frost:AddMaskTexture(mask)
	local shade = Art(floor, "TalkStageShade", "BACKGROUND", -4)
	shade:SetPoint("TOPLEFT", line, "TOPLEFT")
	shade:SetPoint("TOPRIGHT", line, "TOPRIGHT")
	shade:SetHeight(SHADE_H)
	-- The light along the line, and the gleam that crosses it once as the board appears.
	local lit = CreateFrame("Frame", nil, board)
	ui.lit = lit
	lit:SetAllPoints()
	lit:SetAlpha(0)
	local glow = Light(lit, "TalkStageGlow", "BORDER", 0)
	glow:SetPoint("TOPLEFT", line, "TOPLEFT", 0, GLOW_UP)
	glow:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, GLOW_UP)
	glow:SetHeight(GLOW_UP + GLOW_DOWN)
	glow:SetAlpha(0.1)
	local light = Light(lit, "TalkStageLight", "BORDER", 1)
	light:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 1.5)
	light:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, 1.5)
	light:SetHeight(LIGHT_H)
	ui.gleam = Light(board, "TalkGleam", "ARTWORK", 0, Theme.light)
	ui.gleam:SetSize(GLEAM_W, GLEAM_H)
	ui.gleam:SetPoint("CENTER", line, "LEFT", 0, 0)
	ui.gleam:SetAlpha(0)
	-- Some looks replace this floor with other art.
	if Shy.Stage then
		Shy.Stage.Floor(board, { floor = floor, lit = lit, line = line, ground = ground, frost = frost, shade = shade, glow = glow, light = light,
			dressed = Foot })
	end
end

local function Camera()
	ui.model:SetPortraitZoom(0)
	ui.model:SetCamDistanceScale(DISTANCE)
	ui.model:SetRotation(TURN)
end

local function BuildFigure()
	local stand = CreateFrame("Frame", nil, board)
	ui.stand = stand
	stand:SetPoint("BOTTOM", ui.line, "TOP", 0, 2)
	stand:SetAlpha(0)
	-- Light behind the chest, and at the feet.
	ui.halo = Light(stand, "Glow", "BACKGROUND", -6)
	ui.halo:SetAlpha(0.3)
	ui.pool = Light(stand, "Glow", "BACKGROUND", -6)
	ui.pool:SetAlpha(0.12)
	ui.model = CreateFrame("PlayerModel", nil, stand)
	ui.model:SetAllPoints()
	ui.model:SetKeepModelOnHide(true)
	ui.model:SetScript("OnModelLoaded", Camera)
end

local function Messages(parent)
	local frame = CreateFrame("ScrollingMessageFrame", nil, parent)
	frame:SetFontObject(UI.TextFont(TEXT))
	frame:SetJustifyH("LEFT")
	Shy.Theme.Wear(frame)   -- applies your text effect
	frame:SetFading(false)
	frame:SetMaxLines(LINES)
	frame:SetTextCopyable(false)
	frame:EnableMouse(false)
	return frame
end

local function BuildWords()
	local words = CreateFrame("Frame", nil, board)
	ui.words = words
	words:SetFrameLevel(board:GetFrameLevel() + WORDS_UP)
	words:SetAllPoints()
	words:SetAlpha(0)
	-- Whispers
	local head = CreateFrame("Frame", nil, words)
	ui.whisperHead = head
	head:SetHeight(WHISPER_HEAD)
	head:SetPoint("TOPLEFT", board, "TOPLEFT", EDGE, -(EDGE + HEAD_H))
	head.title = UI.Text(head, "Whispers", UI.TYPE.lead, true, C.alert)
	head.title:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, 8)
	head.rule = head:CreateTexture(nil, "ARTWORK")
	head.rule:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(head.rule, "HORIZONTAL", C.alert[1], C.alert[2], C.alert[3], 0.8, C.alert[1], C.alert[2], C.alert[3], 0)
	head.rule:SetHeight(1)
	head.rule:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, 2)
	head.rule:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", 0, 2)
	head:Hide()
	ui.whispers = Messages(words)
	Board.whispers = ui.whispers
	ui.whispers:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
	ui.whispers:Hide()
	-- Chat
	ui.chat = Messages(words)
	Board.chat = ui.chat
	ui.chat:SetPoint("TOPLEFT", board, "TOPLEFT", EDGE, -(EDGE + HEAD_H))
	ui.chat:SetPoint("BOTTOM", ui.line, "TOP", 0, CHAT_LIFT)
	local chat = Shy.addons.Chat
	if chat and chat.Dress then
		chat:Dress(ui.chat)
		chat:Dress(ui.whispers)
	end
	-- Header
	local emblem = B.CreateEmblem(words, Shy.core.mark, EMBLEM)
	emblem:SetPoint("TOPLEFT", board, "TOPLEFT", EDGE, -(EDGE - 8))
	ui.title = UI.Text(words, "Away", UI.TYPE.display, true)
	ui.title:SetPoint("TOPLEFT", emblem, "TOPRIGHT", 12, -2)
	ui.since = UI.Text(words, "", UI.TYPE.display, true, C.dim)
	ui.since:SetPoint("LEFT", ui.title, "RIGHT", 10, 0)
	ui.came = Words(words, UI.TYPE.title, C.dim)
	ui.came:SetPoint("TOPLEFT", ui.title, "BOTTOMLEFT", 0, -4)
	ui.vitals = Words(words, UI.TYPE.title, C.dim)
	Board.vitals = ui.vitals
	ui.vitals:SetPoint("TOPLEFT", ui.came, "BOTTOMLEFT", 0, -4)
	-- Footer
	ui.name = Words(words, UI.TYPE.page, C.text, UI.NameFont(UI.TYPE.page))
	Board.name = ui.name
	ui.where = Words(words, UI.TYPE.title, C.dim)
	ui.where:SetPoint("TOPLEFT", ui.name, "BOTTOMLEFT", 0, -6)
	ui.clock = UI.Text(words, "", UI.TYPE.hero, true)
	ui.clock:SetJustifyH("CENTER")
	ui.gold = Words(words, UI.TYPE.heading, C.text, UI.NameFont(UI.TYPE.heading))
	ui.gold:SetJustifyH("RIGHT")
	ui.friends = Words(words, UI.TYPE.title, C.dim)
	ui.friends:SetPoint("TOPRIGHT", ui.gold, "BOTTOMRIGHT", 0, -6)
	ui.friends:SetJustifyH("RIGHT")
	Foot()
end

local BuildStory   -- defined below

local function Build()
	if board then return end
	board = CreateFrame("Frame", nil, UIParent)
	Board.frame = board
	board:SetAllPoints()
	board:SetFrameStrata("MEDIUM")
	board:SetFrameLevel(8)
	board:EnableMouse(false)
	board:SetIgnoreParentAlpha(true)
	board:Hide()
	ui.veil = board:CreateTexture(nil, "BACKGROUND", nil, -8)
	ui.veil:SetAllPoints()
	ui.veil:SetColorTexture(0, 0, 0, 1)
	ui.veil:SetAlpha(0)
	ui.dusk = board:CreateTexture(nil, "BACKGROUND", nil, -7)
	ui.dusk:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(ui.dusk, "HORIZONTAL", 0, 0, 0, DUSK, 0, 0, 0, 0)
	ui.dusk:SetPoint("TOPLEFT")
	ui.dusk:SetPoint("BOTTOMLEFT")
	ui.dusk:SetAlpha(0)
	BuildFloor()
	BuildFigure()
	BuildWords()
	BuildStory()
end

-- Header and footer text

local function Hex(color)
	local floor = math.floor
	return ("|cff%02x%02x%02x"):format(floor(color[1] * 255 + 0.5), floor(color[2] * 255 + 0.5), floor(color[3] * 255 + 0.5))
end

local function Came(came)
	local parts = {}
	for _, entry in ipairs(came or {}) do
		local text = entry.text
		if entry.word == "whisper" then text = Hex(C.alert) .. text .. "|r" end
		parts[#parts + 1] = text
	end
	local n = #parts
	if n == 0 then return "Nothing new" end
	if n == 1 then return parts[1] end
	if n == 2 then return parts[1] .. " and " .. parts[2] end
	return table.concat(parts, ", ", 1, n - 1) .. ", and " .. parts[n]
end

local function Where()
	local level, class = Plain(UnitLevel("player")), Plain((UnitClass("player")))
	local sub, zone = Plain(GetSubZoneText()), Plain(GetZoneText())
	local place = (sub and sub ~= "" and sub) or zone or ""
	local who = (level and class) and ("Level " .. level .. " " .. class) or class or ""
	local here = place ~= "" and ((IsResting() and "resting at " or "in ") .. place) or ""
	if who ~= "" and here ~= "" then return who .. ", " .. here end
	return who .. here
end

local function Friends()
	local n = Shy.Facts and Shy.Facts.Friends() or Plain(C_FriendList.GetNumOnlineFriends())
	if not n or n == 0 then return "" end
	return n == 1 and "1 friend online" or (n .. " friends online")
end

local function Percent(part, whole)
	return math.floor(part / whole * 100 + 0.5) .. "%"
end

-- The status line. Without Shy.Facts it reads the game itself, and durability is your average instead of your most
-- worn item. Rested is a share of your level, and is left out at max level or with XP turned off.
local function Vitals()
	local parts = {}
	local F = Shy.Facts
	local fps = F and F.Fps() or Plain(GetFramerate())
	if fps and fps > 0 then parts[#parts + 1] = math.floor(fps + 0.5) .. " fps" end
	local _, _, home, world = GetNetStats()
	local ms = Plain(world)
	if not ms or ms <= 0 then ms = Plain(home) end
	if F then ms = F.Latency() end
	if ms and ms > 0 then parts[#parts + 1] = math.floor(ms + 0.5) .. " ms" end
	local left, whole = 0, 0
	for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
		local cur, most = GetInventoryItemDurability(slot)
		cur, most = Plain(cur), Plain(most)
		if cur and most and most > 0 then left, whole = left + cur, whole + most end
	end
	local worn = F and F.Durability()
	if worn then
		parts[#parts + 1] = "durability " .. worn .. "%"
	elseif whole > 0 and not F then
		parts[#parts + 1] = "durability " .. Percent(left, whole)
	end
	local open = 0
	for bag = Enum.BagIndex.Backpack, Enum.BagIndex.Bag_4 do
		local n, family = C_Container.GetContainerNumFreeSlots(bag)
		n, family = Plain(n), Plain(family)
		if n and family == 0 then open = open + n end
	end
	if F then open = F.BagRoom() end
	parts[#parts + 1] = open == 0 and "bags full" or (open == 1 and "1 bag slot free" or (open .. " bag slots free"))
	if not GameRulesUtil.IsPlayerAtEffectiveMaxLevel() and not IsXPUserDisabled() then
		local rested, most = Plain(GetXPExhaustion()), Plain(UnitXPMax("player"))
		if rested and most and rested > 0 and most > 0 then parts[#parts + 1] = "rested " .. Percent(rested, most) end
	end
	return table.concat(parts, ", ")
end

local function Refresh(since, came)
	ui.since:SetText(since or "")
	ui.came:SetText(Came(came))
	ui.vitals:SetText(Vitals())
	ui.clock:SetText(GameTime_GetTime(true))
	ui.where:SetText(Where())
	ui.gold:SetText(UI.Money(GetMoney(), true, 16))
	ui.friends:SetText(Friends())
end

-- The story: the right-hand column
--
-- Up to four totals at the top ("heads"), which count up as the board appears. They cover all your characters with
-- ShyBags, and only this one without. Below them "the roll" scrolls your statistics, then starts over.
--
-- Smooth scrolling needs whole pixels. Text and thin lines jitter anywhere else, and rows moved one by one round
-- differently. So Lay places every row once on `story.strip`, on whole pixels, and only the strip moves.

local STORY = {
	X = 0.80,          -- the column's left edge, as a share of the screen's width
	BIG = 30,          -- text size of a total
	SMALL = UI.TYPE.body,   -- labels and group names
	VALUE = 17,        -- text size of a statistic
	STEP = 58,         -- from one total to the next
	UNDER = 32,        -- from a total's top to its label
	GAP = 10,          -- between the totals and the roll
	CAP = 42,          -- a group name's row height
	ROW = 42,          -- a statistic's row height
	RULE = 150,        -- the line under a group name
	FADE = 56,         -- height the roll fades over, top and bottom
	SPEED = 14,        -- units a second, roughly
	STEPS = 24,        -- steps the totals count up in
	HEADS = 4,
	ICON = 26,
	ICON_GAP = 8,
}
-- Statistics shown first, under "Your best". Achievement IDs.
local BEST = {
	193,    -- Largest hit dealt
	189,    -- Largest heal cast
	1098,   -- Onyxia kills
	334,    -- Most gold ever owned
	332,    -- Most expensive auction sold
	395,    -- Warsong Gulch flags captured
	319,    -- Duels won
	1336,   -- Creature type killed the most
	594,    -- Deaths from Hogger
	1042,   -- Number of hugs
}
-- The order of the statistics groups after that. Achievement_Category IDs. Groups not listed come last, in the
-- game's order.
local GROUPS = {
	14821,  -- Boss Kills
	141,    -- Combat
	136,    -- Honorable Kills
	137,    -- Killing Blows
	153,    -- Battlegrounds
	154,    -- World PvP
	140,    -- Wealth
	135,    -- Creatures
	133,    -- Quests
	134,    -- Travel
	147,    -- Reputation
	191,    -- Gear
	14807,  -- Dungeons & Raids
	173,    -- Professions
	178,    -- Secondary Skills
	132,    -- Skills
	145,    -- Consumables
	131,    -- Social
	130,    -- Character
	122,    -- Deaths
	126,    -- Deaths in the world
	125,    -- Deaths in dungeons and raids
	124,    -- Deaths in battlegrounds
	127,    -- Resurrection
	21,     -- Player vs. Player
}
local RANK = {}
for i, id in ipairs(GROUPS) do RANK[id] = i end

local story = { rows = {}, entries = {}, heads = {}, at = 0, first = 1, last = 0, room = 0, px = 1, frames = 0, since = 0 }
Board.story = story

-- A statistic's value as text, or nil if it's empty or 0. For a "most" statistic the game gives
-- "1496 (Eastern Kingdoms)": returns "Eastern Kingdoms", true.
local function Readable(v)
	v = Plain(v)
	if type(v) == "number" then v = tostring(v) end
	if type(v) ~= "string" or v == "" or v == "--" then return nil end
	local answer = v:match("^%s*[%d,.]+%s*%((.-)%)%s*$")
	if answer and answer ~= "" then return answer, true end
	local n = tonumber(v)
	if n then return n > 0 and BreakUpLargeNumbers(n) or nil end
	return v
end

-- Shortens a "most" statistic's label, since the value is the answer. "Continent with the most Honorable Kills"
-- becomes "Most Honorable Kills", and "Creature type killed the most" becomes "Killed the most".
local function MostOf(label)
	local rest = label:match("^.- with the most (.+)$")
	if rest then return "Most " .. rest end
	local done = label:match("^.- (%a+ the most)$") or label:match("^.- (%a+ most)$")
	if done then return done:sub(1, 1):upper() .. done:sub(2) end
	return label
end

-- A statistic's name, or nil for one the game doesn't use.
local function Named(id)
	local _, name = GetAchievementInfo(id)
	name = Plain(name)
	if type(name) ~= "string" or name == "" or name:find("<", 1, true) or name:find("UNUSED", 1, true) then return nil end
	return name
end

-- A group's name. A subgroup gets its parent's in front ("Deaths · World"), unless its name already contains it.
local function GroupName(id)
	local name, parent = GetCategoryInfo(id)
	name, parent = Plain(name), Plain(parent)
	if type(name) ~= "string" then return nil end
	if type(parent) ~= "number" or parent == -1 then return name end
	local over, top = GetCategoryInfo(parent)
	over, top = Plain(over), Plain(top)
	if type(over) ~= "string" or top == -1 or name:find(over, 1, true) then return name end
	return over .. " · " .. name
end

local function Add(entries, kind, value, label)
	local h = kind == "cap" and STORY.CAP or STORY.ROW
	local last = entries[#entries]
	entries[#entries + 1] = { kind = kind, value = value, label = label, y = last and (last.y + last.h) or 0, h = h }
end

-- The roll's entries, each { kind = "cap" or "stat", value, label, y, h }. A "cap" is a group's name.
local function Statistics()
	local entries = {}
	local list = GetStatisticsCategoryList() or {}
	local ids, groups, byId = {}, {}, {}
	for key, id in pairs(list) do
		if type(key) == "number" then ids[#ids + 1] = key end
	end
	table.sort(ids)
	for order, key in ipairs(ids) do
		local category = list[key]
		local rows = {}
		for i = 1, Plain(GetCategoryNumAchievements(category)) or 0 do
			local quantity, skip, id = GetStatistic(category, i)
			id = Plain(id)
			if not Plain(skip) and id then
				local value, most = Readable(quantity)
				local label = Named(id)
				if value and label then
					if most then label = MostOf(label) end
					local row = { value = value, label = label }
					rows[#rows + 1] = row
					byId[id] = row
				end
			end
		end
		if #rows > 0 then groups[#groups + 1] = { name = GroupName(category), rows = rows, rank = RANK[category] or (#GROUPS + order) } end
	end
	local best = false
	for _, id in ipairs(BEST) do
		local row = byId[id]
		if row then
			if not best then Add(entries, "cap", "Your best") end
			best = true
			Add(entries, "stat", row.value, row.label)
			row.taken = true
		end
	end
	table.sort(groups, function(a, b) return a.rank < b.rank end)
	for _, group in ipairs(groups) do
		local named = false
		for _, row in ipairs(group.rows) do
			if not row.taken then
				if not named and group.name then Add(entries, "cap", group.name) end
				named = true
				Add(entries, "stat", row.value, row.label)
			end
		end
	end
	return entries
end

-- A total for a currency. `name` is used when the game has none.
local function Currency(id, name)
	local bags = Shy.addons.Bags
	local info = C_CurrencyInfo.GetCurrencyInfo(id)
	local n = bags and bags.Currency and bags:Currency(id) or Plain(info and info.quantity) or 0
	local icon = info and Plain(info.iconFileID)
	return { n = n, label = info and Plain(info.name) or name, icon = icon ~= 0 and icon or nil }
end

-- The totals, each { n or copper, label, icon }. Gold needs more than one character, since the footer shows this
-- one's.
local function Highlights()
	local out = {}
	local bags, crates = Shy.addons.Bags, Shy.addons.Crates
	local gold = bags and bags.Gold and bags:Gold()
	if gold and gold.chars > 1 then
		out[#out + 1] = { copper = gold.hand + gold.mail + gold.sold, label = ("Gold, %d characters"):format(gold.chars) }
	end
	if crates and crates.Count then
		out[#out + 1] = { n = crates:Count(), label = "Waylaid Crates", icon = crates.Icon and crates:Icon() or nil }
		local favor = crates.Favor and crates:Favor()
		if favor then out[#out + 1] = Currency(favor, "Merchant's Favor") end
	end
	out[#out + 1] = Currency(Constants.CurrencyConsts.HONOR_CURRENCY_ID, "Honor Points")
	return out
end

-- Shows `share` (0 to 1) of a total, for counting up.
local function Figure(head, share)
	local it = head.it
	if it.copper then
		head.value:SetText(UI.Money(math.floor(it.copper * share), true, STORY.BIG))
	else
		head.value:SetText(BreakUpLargeNumbers(math.floor(it.n * share + 0.5)))
	end
end

local function Count(depth)
	local share = math.floor(Ease(0.5, 1, depth) * STORY.STEPS + 0.5) / STORY.STEPS
	if share == story.counted then return end
	story.counted = share
	for _, head in ipairs(story.heads) do
		if head.it then Figure(head, share) end
	end
end

local Snap   -- defined below

-- Places a row's text whole pixels from its top. Between pixels, it would jump up and down as the roll moves.
local function Pin(row)
	row.value:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
	row.label:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -Snap(STORY.VALUE + 3))
	row.cap:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -Snap(STORY.CAP - 14 - STORY.SMALL))
	row.rule:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -Snap(STORY.CAP - 8 - 1))
end

local function RollRow()
	local row = CreateFrame("Frame", nil, story.strip)
	row:SetHeight(STORY.ROW)
	row.cap = Words(row, STORY.SMALL, Theme.Accent)
	row.cap:SetJustifyH("RIGHT")
	row.rule = row:CreateTexture(nil, "ARTWORK")
	row.rule:SetColorTexture(1, 1, 1, 1)
	UI.BoxFit(row.rule, STORY.RULE, 1)   -- always one pixel thick
	row.value = UI.Text(row, "", STORY.VALUE, true)
	row.value:SetJustifyH("RIGHT")
	row.label = Words(row, STORY.SMALL, C.dim)
	row.label:SetJustifyH("RIGHT")
	row.label:SetWordWrap(false)
	row:Hide()
	return row
end

local function Dress(row, e)
	row.entry = e
	local cap = e.kind == "cap"
	row.cap:SetShown(cap)
	row.rule:SetShown(cap)
	row.value:SetShown(not cap)
	row.label:SetShown(not cap)
	if cap then
		row.cap:SetText(e.value:upper())
	else
		row.value:SetText(e.value)
		row.label:SetText(e.label)
	end
	row:SetHeight(e.h)
end

-- Rounds a length to whole screen pixels.
function Snap(v)
	local px = story.px
	return math.floor(v / px + 0.5) * px
end

-- Places every row on the strip, hidden. Roll shows the ones in view: there are a few hundred, and moving the strip
-- costs more for each one shown.
local function Lay()
	local entries = story.entries
	for i, e in ipairs(entries) do
		local row = story.rows[i]
		if not row then
			row = RollRow()
			story.rows[i] = row
		end
		row:SetWidth(story.width or 1)
		row.rule:SetGradient("HORIZONTAL", story.from, story.to)
		Dress(row, e)
		Pin(row)
		row:SetPoint("TOPRIGHT", story.strip, "TOPRIGHT", 0, -Snap(e.y))
		row:Hide()
	end
	for i = #entries + 1, #story.rows do
		local row = story.rows[i]
		row:Hide()
		row.entry = nil
	end
	story.first, story.last, story.top, story.y = 1, 0, nil, nil
end

local function Rewind()
	for i = story.first, story.last do
		local row = story.rows[i]
		if row then row:Hide() end
	end
	story.first, story.last, story.top, story.y = 1, 0, nil, nil
end

-- Runs every frame. Moves the strip up one pixel every `story.every` frames.
local function Roll(_, elapsed)
	local entries = story.entries
	local n = #entries
	if n == 0 then return end
	local room = story.room
	if room <= 0 then return end
	local last = entries[n]
	local whole = last.y + last.h + room
	-- Counts frames instead of time. Timed steps land 7, 7, then 8 frames apart, and the roll wobbles. The count
	-- is checked against the frame rate each second, and changes only when that has really moved.
	story.since = story.since + elapsed
	if not story.every or story.since >= 1 then
		story.since = 0
		local fps = Plain(GetFramerate())
		local ideal = (fps and fps > 0) and fps * story.px / STORY.SPEED or 3
		if not story.every or math.abs(ideal - story.every) > 0.75 then story.every = max(1, math.floor(ideal + 0.5)) end
	end
	story.frames = story.frames + 1
	if story.frames < story.every then return end
	story.frames = 0
	story.at = story.at + story.px
	if story.at >= whole then
		story.at = story.at % whole
		Rewind()
	end
	-- Rounds the strip's place on the screen, not within the window: the window's top can fall between pixels.
	local want = room - story.at
	local edge = story.window:GetTop()
	local y = (edge and not issecretvalue(edge)) and Snap(edge - want) or -Snap(want)
	if y == story.y then return end
	story.y = y
	local top = (edge and not issecretvalue(edge)) and (edge - y) or -y
	story.top = top
	story.strip:SetPoint("TOPRIGHT", story.window, "TOPRIGHT", 0, -top)
	local rows = story.rows
	-- Past the top
	while story.first <= story.last do
		local e = entries[story.first]
		if top + Snap(e.y) + e.h > 0 then break end
		rows[story.first]:Hide()
		story.first = story.first + 1
	end
	-- Coming in at the bottom
	while story.last < n and top + Snap(entries[story.last + 1].y) < room do
		story.last = story.last + 1
		rows[story.last]:Show()
	end
	for i = story.first, story.last do
		local e = entries[i]
		local middle = top + Snap(e.y) + e.h / 2
		rows[i]:SetAlpha(max(0, min(1, middle / STORY.FADE, (room - middle) / STORY.FADE)))
	end
end

function BuildStory()
	local column = CreateFrame("Frame", nil, ui.words)
	story.frame = column
	column:SetPoint("TOPRIGHT", board, "TOPRIGHT", -EDGE, -(EDGE - 8))
	column:SetPoint("BOTTOM", ui.line, "TOP", 0, CHAT_LIFT)
	for i = 1, STORY.HEADS do
		local head = {}
		head.value = UI.Text(column, "", STORY.BIG, true)
		head.value:SetJustifyH("RIGHT")
		head.value:SetPoint("TOPRIGHT", column, "TOPRIGHT", 0, -(i - 1) * STORY.STEP)
		head.label = Words(column, STORY.SMALL, C.dim)
		head.label:SetJustifyH("RIGHT")
		head.label:SetPoint("TOPRIGHT", column, "TOPRIGHT", 0, -((i - 1) * STORY.STEP + STORY.UNDER))
		-- Anchored to the text, so it moves left as the number grows.
		head.holder = CreateFrame("Frame", nil, column)
		head.holder:SetSize(STORY.ICON, STORY.ICON)
		head.holder:SetPoint("RIGHT", head.value, "LEFT", -STORY.ICON_GAP, 0)
		head.icon = head.holder:CreateTexture(nil, "ARTWORK")
		head.icon:SetAllPoints()
		head.slot = Shy.Slot.New(head.holder, { icon = head.icon, size = STORY.ICON, hover = false })
		head.holder:Hide()
		story.heads[i] = head
	end
	local window = CreateFrame("Frame", nil, column)
	story.window = window
	window:SetClipsChildren(true)
	window:SetPoint("BOTTOMLEFT", column, "BOTTOMLEFT")
	window:SetPoint("BOTTOMRIGHT", column, "BOTTOMRIGHT")
	story.strip = CreateFrame("Frame", nil, window)
	story.strip:SetSize(1, 1)
	story.strip:SetPoint("TOPRIGHT", window, "TOPRIGHT")
	window:SetScript("OnUpdate", Shy.Clocked("away: the roll", Roll))
end

-- Reads the totals and statistics again, and restarts the roll.
local function Tell()
	-- Uses UIParent's size, because the board isn't laid out yet on its first frame.
	local width = max(1, UIParent:GetWidth() * (1 - STORY.X) - EDGE)
	story.frame:SetWidth(width)
	story.width = width
	local r, g, b = Theme.AccentSolid()
	story.from, story.to = CreateColor(r, g, b, 0), CreateColor(r, g, b, 0.7)
	local its = Highlights()
	for i, head in ipairs(story.heads) do
		local it = its[i]
		head.it = it
		head.value:SetShown(it ~= nil)
		head.label:SetShown(it ~= nil)
		if it then head.label:SetText(it.label:upper()) end
		if it and it.icon then head.icon:SetTexture(it.icon) end
		head.holder:SetShown(it ~= nil and it.icon ~= nil)
	end
	story.counted = nil
	local below = #its * STORY.STEP + STORY.GAP
	story.window:SetPoint("TOPLEFT", story.frame, "TOPLEFT", 0, -below)
	-- Calculated, not measured: the floor it's anchored to is still moving.
	story.room = UIParent:GetHeight() - (EDGE - 8) - FOOT - CHAT_LIFT - below
	local per = UI.Per(story.window)
	story.px = per and 1 / per or 1
	story.entries = Statistics()
	story.at, story.frames, story.every = 0, 0, nil
	Lay()
end

-- Hides the minimap, or shows it again if the board hid it. If it's protected, showing it waits for combat to end.
local mapRetry
local function Map(gone)
	local map = rawget(_G, "Minimap")
	if type(map) ~= "table" then return end
	if map.IsProtected and map:IsProtected() and InCombatLockdown() then
		if not gone and mapHidden then
			if not mapRetry then
				mapRetry = CreateFrame("Frame")
				mapRetry:SetScript("OnEvent", function(self)
					self:UnregisterEvent("PLAYER_REGEN_ENABLED")
					if not up then Map(false) end
				end)
			end
			mapRetry:RegisterEvent("PLAYER_REGEN_ENABLED")
		end
		return
	end
	if gone and not mapHidden and Shown(map) then
		mapHidden = true
		map:Hide()
	elseif not gone and mapHidden then
		mapHidden = false
		map:Show()
	end
end

-- Runs once each time the board appears.
local function Rise(now)
	local w, h = board:GetWidth(), board:GetHeight()
	ui.dusk:SetWidth(max(1, w * DUSK_W))
	local column = max(1, w * CHAT_W - EDGE)
	ui.chat:SetWidth(column)
	ui.whisperHead:SetWidth(column)
	ui.whisperRoom = max(LINE_H, (h - EDGE - HEAD_H - FOOT - CHAT_LIFT) * WHISPER_SHARE)
	ui.whispers:SetSize(column, ui.whisperRoom)
	local fh = h * FIGURE_H
	ui.standX = (FIGURE_X - 0.5) * w
	ui.stand:SetSize(max(1, fh * 0.5), max(1, fh))
	ui.halo:SetSize(fh * HALO, fh * HALO)
	ui.halo:SetPoint("CENTER", ui.stand, "BOTTOM", 0, fh * HALO_AT)
	ui.pool:SetSize(fh * 0.84, fh * 0.5)
	ui.pool:SetPoint("CENTER", ui.stand, "BOTTOM", 0, 0)
	local ok, set = pcall(ui.model.SetUnit, ui.model, "player")
	if ok and (issecretvalue(set) or set ~= false) then Camera() else ui.model:ClearModel() end
	local name, surname = UnitName("player")
	name, surname = Plain(name), Plain(surname)
	ui.name:SetText((name or "") .. ((surname and surname ~= "") and (" " .. surname) or ""))
	Foot()
	Mirror()
	local id = S.TellsWindow and S.TellsWindow()
	own = id and Window(id) or nil
	if own and not Shown(own) then own = nil end
	current = Current()
	source = Source()
	wipe(heard)
	Fill()
	Tell()
	at = now
end

function Board.Set(depth, now, since, came)
	if depth <= 0 then
		if up then Board.Drop() end
		return
	end
	Build()
	if not up then
		up = true
		board:Show()
		Rise(now)
		Refresh(since, came)
	end
	local k = Ease(0, 1, depth)
	ui.veil:SetAlpha(VEIL * Ease(0, 0.5, depth))
	ui.dusk:SetAlpha(k)
	ui.line:SetPoint("BOTTOM", board, "BOTTOM", 0, FOOT - FLOOR_RISE * (1 - k))
	ui.floor:SetAlpha(k)
	ui.lit:SetAlpha(Ease(0.45, 0.7, depth))
	-- Only while appearing
	local g = Ease(0.45, 0.9, depth)
	if depth >= lastDepth and g > 0 and g < 1 then
		ui.gleam:SetPoint("CENTER", ui.line, "LEFT", board:GetWidth() * g, 0)
		ui.gleam:SetAlpha(sin(pi * g))
	else
		ui.gleam:SetAlpha(0)
	end
	local f = Ease(0.35, 1, depth)
	ui.stand:SetAlpha(f)
	ui.stand:SetPoint("BOTTOM", ui.line, "TOP", ui.standX or 0, 2 - FIGURE_RISE * (1 - f))
	ui.words:SetAlpha(Ease(0.5, 1, depth))
	Map(depth >= MAP_GONE)
	if depth >= lastDepth then Count(depth) end
	lastDepth = depth
	if now - at >= 1 then
		at = now
		Refresh(since, came)
	end
end

function Board.HasMap()
	return mapHidden
end

function Board.Drop()
	up, lastDepth, current, source, own = false, 0, nil, nil, nil
	wipe(heard)
	Map(false)
	if not board then return end
	ui.gleam:SetAlpha(0)
	board:Hide()
end
