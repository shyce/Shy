-- Shy.Immersion: the questing choices, fading the HUD when idle, and hiding it behind a quest dialog.
-- The questing style, instant turn-in and the waypoint arrow belong to ShyQuest; this file reads and sets them.
-- The same choices show in setup, in the /shy window's Play room and in Settings.
--
--   Shy.Immersion.QuestText() / SetQuestText(mode)         "instant" | "normal" | "immersive". Set returns false
--                                                          when the game refused
--   Shy.Immersion.TextSize() / SetTextSize(size)           quest text size, 0.8 to 1.5; 1 is the game's
--   Shy.Immersion.QuestFontHeight(name, size)              the height of a game quest font at that size, or nil
--   Shy.Immersion.ReadAloud() / SetReadAloud(on)           recorded voices; nil unless the voice addon is joined
--                                                          (Voice.lua)
--   Shy.Immersion.Greetings() / SetGreetings(on)           NPCs greet you and read quests every time, not once; nil
--                                                          when the voice addon's setting can't be read
--   Shy.Immersion.Questing() / SetQuesting(style)          "quests" | "zone" | "guide"; nil without ShyQuest
--   Shy.Immersion.Fitting()                                the same, but "zone" when no guide fits the character
--   Shy.Immersion.Following(p)                             updates a setup plan's questing style to Fitting()
--   Shy.Immersion.InstantTurnIn() / SetInstantTurnIn(on)   nil without ShyQuest
--   Shy.Immersion.WaypointArrow() / SetWaypointArrow(on)   nil without ShyQuest; saved per character
--   Shy.Immersion.Fade() / SetFade(on)                     fade the HUD when idle
--   Shy.Immersion.Hold(key, on)        keeps the HUD from fading while on
--   Shy.Immersion.Quiet(key, on, frame, still)   hides the HUD behind a dialog while on, except in combat. frame: the
--                                      dialog. still: pieces don't come back under the cursor
--   Shy.Immersion.Faded()              whether the HUD is faded or fading
--   Shy.Immersion.Solid(frame)         while Quiet is on, shows a window or tooltip at full alpha at once
--   Shy.Immersion.Watch(key, frame, how)   keeps a frame readable while the HUD is faded. key: "chat", "group",
--                                      "minimap", "map" or a new one. how: nil for content, "housing" for a
--                                      background that fades with the HUD, false to remove the frame
--   Shy.Immersion.News(key, seconds)   shows that key's frames at full alpha for a while (12 seconds)
--   Shy.Immersion.Depth()              how far the away screen is up, 0 to 1
--   Shy.Immersion.AwayLine()           the time away and what came in, as text; nil when you're not away
--   Shy.Immersion.board                the away screen (Away.lua): Set(depth, now, since, came), Drop()
--   Shy.Immersion.Section(parent, width, plan, at, part)   builds the choices. They go into plan.immersion, or apply
--                                      live when plan is nil. at: see UI.InTurns. part: see the function
--   Shy.Immersion.GAME                 the game's camera and map options, as Setup.GAME entries
--
-- Bus: SHY_IMMERSION (what, value) when a choice changes: "questText", "textSize", "voice", "greetings", "questing",
--      "turnIn", "arrow", "fade", "game".
--      SHY_IMMERSION_FADE (faded) when the HUD starts to fade, and when it's all the way back.
--      SHY_IMMERSION_QUIET (level) how much of the nameplates to show behind a dialog, 0 to 1.
--      SHY_IMMERSION_NEWS (key) when News lights a piece while the HUD is faded.
--
-- Quest text: "instant" and "normal" are the game's Instant Quest Text setting. "immersive" is ours, saved in the
-- profile (immersion.immersive), and Talk.lua shows it.
--
-- Fading sets UIParent's alpha. That isn't protected, so the HUD can come back in combat. Nameplates and chat bubbles
-- aren't under UIParent and stay.
--
-- The watch: chat, group, minimap and the open map stay readable while the HUD is faded. Their frames get
-- SetIgnoreParentAlpha(true) and an alpha from here. Backgrounds ("housing", a frame's shyHousing list) still fade.
-- The game sets the map's alpha every frame, so the map is never dimmed. It also animates the chat tabs, so those
-- fade with the HUD.
--
-- Away: a minute after the fade without any input, the watched pieces fade too and the away screen comes up. Combat, a
-- dialog or switching the fade off ends it.
--
-- Quiet: pieces come back while the cursor rests on them (Look), unless `still` is set. Each of our HUD boxes comes
-- back alone. The game's frames come back together, since they share UIParent's alpha. Resting on the world brings
-- back the nameplates. Windows and tooltips always stay solid (Lifts). Combat ends it at once.

local Shy = Shy
local UI, S = Shy.UI, Shy.Setup
local core = Shy.core
local C = UI.colors
local max, min, abs = math.max, math.min, math.abs

local I = {}
Shy.Immersion = I

local function Db()
	local db = core.db
	db.immersion = db.immersion or {}
	return db.immersion
end

-- ShyQuest, or nil when it isn't loaded or is too old for these calls.
local function Quest()
	local quest = Shy.addons.Quest
	if quest and quest.db and quest.SetQuestStyle and quest.SetInstantTurnIn and quest.HasGuide then return quest end
end

local function Tell(what, value)
	Shy:Fire("SHY_IMMERSION", what, value)
end

-- Quest text

local INSTANT = { key = "questText", want = { instantQuestText = "1" } }

function I.QuestText()
	if Db().immersive then return "immersive" end
	return S.Is(INSTANT) and "instant" or "normal"
end

-- Sets the game's option. False when the game refused.
local function WriteText(mode)
	local want = mode == "instant"
	if S.Is(INSTANT) == want then return true end
	if not S.Can(INSTANT) then return false end
	if want then S.Take(INSTANT) else S.Return(INSTANT) end
	return S.Is(INSTANT) == want
end

local TEXT = { instant = true, normal = true, immersive = true }

function I.SetQuestText(mode)
	if not TEXT[mode] then return false end
	local was = I.QuestText()
	local ok = WriteText(mode)
	Db().immersive = mode == "immersive"
	if I.QuestText() ~= was then Tell("questText", I.QuestText()) end
	return ok
end

-- Quest text size: the game's fonts for quests, gossip and books, and our dialog's text. Only the height is set, never
-- the font file, so every alphabet keeps the right font. At size 1 the fonts are left alone.

I.SIZE_MIN, I.SIZE_MAX, I.SIZE_STEP = 0.8, 1.5, 0.05
local QUEST_FONTS = { "QuestFont", "QuestFontLeft", "QuestTitleFont", "QuestTitleFontBlackShadow", "QuestFontNormalSmall" }
local fontHeight = {}   -- font name -> the game's height, for the fonts we changed

function I.TextSize()
	return Db().textSize or 1
end

function I.QuestFontHeight(name, size)
	local font = _G[name]
	if not font then return nil end
	return math.floor((fontHeight[name] or font:GetFontHeight()) * (size or I.TextSize()) + 0.5)
end

local function SizeFonts()
	local size = I.TextSize()
	for _, name in ipairs(QUEST_FONTS) do
		local font = _G[name]
		if font and (fontHeight[name] or size ~= 1) then
			local height = I.QuestFontHeight(name, size)
			fontHeight[name] = fontHeight[name] or font:GetFontHeight()
			font:SetFontHeight(height)
		end
	end
end

function I.SetTextSize(size)
	size = math.floor(math.floor(size / I.SIZE_STEP + 0.5) * I.SIZE_STEP * 100 + 0.5) / 100
	size = max(I.SIZE_MIN, min(I.SIZE_MAX, size))
	if abs(size - I.TextSize()) < 0.001 then return end
	Db().textSize = abs(size - 1) >= 0.001 and size or nil
	SizeFonts()
	Tell("textSize", I.TextSize())
end

Shy:On("SHY_LOGIN", SizeFonts)

-- Voices and greetings are saved by the voice addon, not here, so its options and ours always agree.

function I.ReadAloud()
	return Shy.Voice.On()
end

function I.SetReadAloud(on)
	on = on and true or false
	if I.ReadAloud() == nil or I.ReadAloud() == on then return end
	Shy.Voice.SetOn(on)
	Tell("voice", on)
end

function I.Greetings()
	return Shy.Voice.Greetings()
end

function I.SetGreetings(on)
	on = on and true or false
	if I.Greetings() == nil or I.Greetings() == on then return end
	Shy.Voice.SetGreetings(on)
	Tell("greetings", on)
end

-- ShyQuest's settings

local STYLES = { quests = "Simple", zone = "Zone", guide = "Guide" }

function I.Questing()
	local quest = Quest()
	return quest and quest:QuestStyle() or nil
end

function I.SetQuesting(style)
	local quest = Quest()
	if not quest or not STYLES[style] or quest:QuestStyle() == style then return end
	quest:SetQuestStyle(style)
	Tell("questing", style)
end

-- The questing style setup shows. ShyQuest can be set to a guide while none fits this character.
function I.Fitting()
	local quest = Quest()
	if not quest then return nil end
	local style = quest:QuestStyle()
	return (style == "guide" and not quest:HasGuide()) and "zone" or style
end

-- Setup applies a questing pick at once, so the plan has to follow what's live. p: plan.immersion. Without ShyQuest
-- it stays as planned.
function I.Following(p)
	local now = I.Fitting()
	if now and p.questing ~= nil then p.questing = now end
	return p.questing
end

function I.InstantTurnIn()
	local quest = Quest()
	if not quest then return nil end
	return quest:InstantTurnIn()
end

function I.SetInstantTurnIn(on)
	local quest = Quest()
	on = on and true or false
	if not quest or quest:InstantTurnIn() == on then return end
	quest:SetInstantTurnIn(on)
	Tell("turnIn", on)
end

-- ShyQuest, or nil when it has no waypoint arrow.
local function Arrow()
	local quest = Quest()
	if quest and quest.WaypointArrow and quest.SetWaypointArrow then return quest end
end

function I.WaypointArrow()
	local quest = Arrow()
	if not quest then return nil end
	return quest:WaypointArrow()
end

function I.SetWaypointArrow(on)
	local quest = Arrow()
	on = on and true or false
	if not quest or quest:WaypointArrow() == on then return end
	quest:SetWaypointArrow(on)
	Tell("arrow", on)
end

-- Camera and map options

I.GAME = {
	{ key = "slopes", title = "Camera follows slopes", say = "Tilts as you climb and descend",
		desc = "The camera tilts up as you climb a slope and down as you descend. (Options > Controls > Follow Terrain)",
		want = { cameraTerrainTilt = "1" } },
	{ key = "mapFade", title = "Map fades as you move", say = "See the world through the map",
		desc = "The open map turns half see-through while you move. It's solid again when you stop or hover it.",
		want = { mapFade = "1" } },
}

-- The entries of GAME that this client has and lets an addon set.
local function Switches()
	local out = {}
	for _, def in ipairs(I.GAME) do
		if S.Can(def) or S.Is(def) then out[#out + 1] = def end
	end
	return out
end

local function SetSwitch(def, on)
	if on then S.Take(def) else S.Return(def) end
	Tell("game", def.key)
	return S.Is(def) == on
end

-- Fading the HUD when idle
--
-- Busy() and the EVENTS list keep the HUD up. Health and power are secret numbers, so regenerating is seen by its
-- events, which stop once you're full. Moving the character or turning the camera doesn't bring the HUD back, but
-- moving does count as being there, so the away screen stays down.

local IDLE = 30       -- idle seconds before the fade
local OUT = 1.5       -- seconds to fade out
local BACK = 0.15     -- seconds to come back
local CHECK = 0.1     -- seconds between calls to Busy
local MOVE = 4        -- cursor travel that counts as moving it, in screen pixels
local PANELS = { "left", "center", "right", "doublewide", "fullscreen" }
local WINDOWS = { "SettingsPanel" }   -- not the map: it's watched instead

-- The watch
local REST = 0.45     -- a watched piece's alpha while nothing happens in it
local NEWS = 12       -- seconds News keeps a piece lit
local LIT_IN = 0.3    -- seconds a piece takes to light up
local LIT_OUT = 2.5   -- seconds it takes to dim again
local AWAY = 60       -- idle seconds after the fade before you're away
local AWAY_IN = 3.5   -- seconds the away screen takes to come up
local AWAY_OUT = 0.5  -- seconds it takes to go

local driver = CreateFrame("Frame")
driver:Hide()
local listen = CreateFrame("Frame")
local news = CreateFrame("Frame")
local alpha, faded = 1, false
local last, since, cx, cy = 0, 0, nil, nil   -- last: when something last kept the HUD up. since: seconds since a CHECK
local active = 0                              -- as last, but moving the character counts too
local casting, broken = false, false          -- broken: Update raised an error, so the fade is off for the session
-- calm: the HUD is up and there's nothing to do but wait for you to go idle. Then Update runs from a timer every
-- calm.EVERY seconds instead of every frame.
local calm = { on = false, planned = false, at = 0, EVERY = 0.5 }
local holds, quiets, stills = {}, {}, {}      -- by the key given to Hold and Quiet

local function Set(a)
	if a == alpha then return end
	alpha = a
	UIParent:SetAlpha(a)
	local now = a < 1
	if now ~= faded then
		faded = now
		Shy:Fire("SHY_IMMERSION_FADE", faded)
	end
end

local function Enabled()
	return not broken and Db().fade == true
end

local function Active()
	return not broken and (Db().fade == true or next(quiets) ~= nil)
end

local function Shown(frame)
	if type(frame) ~= "table" or not frame.IsShown then return false end
	local shown = frame:IsShown()
	return not issecretvalue(shown) and shown == true
end

local function Visible(frame)
	if type(frame) ~= "table" or not frame.IsVisible then return false end
	local visible = frame:IsVisible()
	return not issecretvalue(visible) and visible == true
end

-- Whether any window is open, the game's or ours.
local function Windows()
	for _, key in ipairs(PANELS) do
		if GetUIPanel(key) then return true end
	end
	for _, name in ipairs(UISpecialFrames) do
		if Visible(_G[name]) then return true end
	end
	for _, name in ipairs(WINDOWS) do
		if Visible(_G[name]) then return true end
	end
	for _, frame in ipairs(UI.EscFrames) do
		if Visible(frame) then return true end
	end
	return Shy.HUD.AnyWindow() or StaticPopup_IsAnyDialogShown() or IsAnyBagOpen()
end

-- Whether the cursor is on the interface, not the world or a nameplate. Nameplates are forbidden frames.
local function OnInterface()
	local foci = GetMouseFoci()
	local frame = foci and foci[1]
	if not frame then return false end
	while frame do
		if frame == WorldFrame or (frame.IsForbidden and frame:IsForbidden()) then return false end
		frame = frame:GetParent()
	end
	return true
end

local function Resting()
	local ok, on = pcall(OnInterface)
	return ok and on
end

local function Busy()
	return InCombatLockdown() or UnitAffectingCombat("player") or UnitExists("target") or casting
		or next(holds) ~= nil or GetCurrentKeyBoardFocus() ~= nil or GetCursorInfo() ~= nil or SpellIsTargeting()
		or UnitIsDeadOrGhost("player") or Shy.HUD.IsUnlocked() or S.IsOpen() or Windows() or Resting()
end

-- Quiet: the screen behind a dialog

local SOFT_IN = 0.3   -- seconds a piece takes to come back while a dialog is up
local SOFT_OUT = 0.9  -- seconds it takes to go again
local DWELL = 0.3     -- seconds the cursor rests on a piece before it comes back
local GRACE = 6       -- seconds a piece stays after the cursor last moved outside the dialog, so you can move a bag
local HANDBACK = 1.5  -- seconds a piece stays once the cursor is back on the dialog
local TIPS = { "GameTooltip", "ShoppingTooltip1", "ShoppingTooltip2", "ItemRefTooltip", "ItemRefShoppingTooltip1",
	"ItemRefShoppingTooltip2" }
local BAGS = { "ContainerFrameCombinedBags", "ContainerFrame1", "ContainerFrame2", "ContainerFrame3", "ContainerFrame4",
	"ContainerFrame5", "ContainerFrame6", "ContainerFrame7" }

-- In these tables `was` is the frame's IsIgnoringParentAlpha() from before, and `base` the alpha its owner wants.
local areas = {}      -- one of our HUD boxes -> { was, base, level = 0 to 1 }
local hooked = {}     -- frames whose SetAlpha is hooked
local lifted = {}     -- a window or tooltip -> its `was`
-- Keyed by a box, "screen" (every game frame) or "world" (nameplates).
local seen, shown = {}, {}   -- when the cursor came to rest on it; whether it's back
local plates = 1      -- how much of the nameplates shows
local moved, back = 0, nil   -- when the cursor last moved outside the dialog; when it came back to it
local writing = false        -- true while this file sets an alpha, so the SetAlpha hook ignores it
local Shade                  -- defined below

-- One key of the watch. level: how much of it shows. lit: until when News lights it, or true for news while away.
-- lift: never dimmed.
local function Piece(lift)
	return { frames = {}, level = 1, lift = lift }
end
local pieces = { chat = Piece(), group = Piece(), minimap = Piece(), map = Piece(true) }
local BUILT_IN = {
	chat = function(fn) ChatFrameUtil.ForEachChatFrame(fn) end,
	group = function(fn) fn(rawget(_G, "PartyFrame")) end,
	minimap = function(fn) fn(rawget(_G, "MinimapCluster")) end,
	map = function(fn) fn(rawget(_G, "WorldMapFrame")) end,
}
-- A watched frame -> { key, frame, base, was, housing = the whole frame is a background, house = its background
-- regions, own = each region's alpha, homes = the child frames that have any, walked = the count they were found at }
local kept = {}
local shade = 1               -- how much of the backgrounds shows
local away, awayAt = 0, nil   -- how far the away screen is up, 0 to 1; when you went away
local tally = {}              -- what came in while away: a word of WORDS -> count

local TALLY = {
	CHAT_MSG_WHISPER = "whisper", CHAT_MSG_BN_WHISPER = "whisper",
	CHAT_MSG_PARTY = "group", CHAT_MSG_PARTY_LEADER = "group", CHAT_MSG_RAID = "group", CHAT_MSG_RAID_LEADER = "group",
	CHAT_MSG_RAID_WARNING = "group", CHAT_MSG_INSTANCE_CHAT = "group", CHAT_MSG_INSTANCE_CHAT_LEADER = "group",
	CHAT_MSG_GUILD = "guild", CHAT_MSG_OFFICER = "guild",
	GROUP_ROSTER_UPDATE = "change",
}
local WORDS = {
	{ "whisper", "%d whisper", "%d whispers" }, { "group", "%d group line", "%d group lines" },
	{ "guild", "%d guild line", "%d guild lines" }, { "change", "the group changed", "the group changed" },
}

local function Since(seconds)
	local minutes = math.floor(seconds / 60)
	if minutes < 60 then return minutes .. " min" end
	return math.floor(minutes / 60) .. " h " .. (minutes % 60) .. " min"
end

local function Came()
	local out = {}
	for _, def in ipairs(WORDS) do
		local n = tally[def[1]]
		if n then out[#out + 1] = { word = def[1], text = (n == 1 and def[2] or def[3]):format(n) } end
	end
	return out
end

local function AwayWords(now)
	local out = { Since(now - active) }
	for _, entry in ipairs(Came()) do out[#out + 1] = entry.text end
	return table.concat(out, ", ")
end

local function Quieting()
	return not broken and next(quiets) ~= nil and not InCombatLockdown() and not Shy.HUD.IsUnlocked()
end

local function Over(frame)
	if type(frame) ~= "table" or not frame.IsMouseOver or not Shown(frame) then return false end
	local over = frame:IsMouseOver()
	return not issecretvalue(over) and over == true
end

local function Paint(box, area)
	writing = true
	box:SetAlpha(area.base * area.level)
	writing = false
end

local function Dim(frame, entry)
	writing = true
	frame:SetAlpha(entry.base * pieces[entry.key].level)
	writing = false
end

-- After any SetAlpha on a frame we dim: when its owner set it, that's the new base, and ours goes on top again.
local function Followed(frame, a)
	if writing or issecretvalue(a) then return end
	local area, entry = areas[frame], kept[frame]
	if area then
		area.base = a
		Paint(frame, area)
	elseif entry then
		entry.base = a
		if entry.housing then Shade(entry) elseif not pieces[entry.key].lift then Dim(frame, entry) end
	end
end

local function Follow(frame)
	if hooked[frame] then return end
	hooked[frame] = true
	hooksecurefunc(frame, "SetAlpha", Shy.Clocked("immersion: a frame's alpha set", Followed))
end

local function Owner(box)
	for _, frame in pairs(quiets) do
		if frame == box then return true end
	end
	return false
end

-- Takes over the alpha of our HUD boxes. Windows stay solid instead (Lifts).
local function Gather()
	Shy.HUD.Each(function(box)
		if areas[box] or box.foreign or box.window or not Shown(box) or Owner(box) then return end
		local base = box:GetAlpha()
		if issecretvalue(base) then return end
		areas[box] = { was = box:IsIgnoringParentAlpha() == true, base = base, level = alpha }
		Follow(box)
		box:SetIgnoreParentAlpha(true)
		Paint(box, areas[box])
	end)
end

local function Let(box)
	local area = areas[box]
	areas[box] = nil
	writing = true
	box:SetAlpha(area.base)
	box:SetIgnoreParentAlpha(area.was)
	writing = false
end

-- Shows a frame at full alpha while UIParent is faded. Protected frames are left alone.
local function Lift(frame)
	if lifted[frame] ~= nil or not Shown(frame) or frame:IsProtected() then return end
	lifted[frame] = frame:IsIgnoringParentAlpha() == true
	frame:SetIgnoreParentAlpha(true)
end

-- The game's tooltips, and ours (Shy.Hover).
local function Tips()
	for _, name in ipairs(TIPS) do Lift(_G[name]) end
	if Shy.Hover and Shy.Hover.Each then Shy.Hover.Each(Lift) end
end

local function Lifts()
	Tips()
	for _, key in ipairs(PANELS) do
		local frame = GetUIPanel(key)
		if frame then Lift(frame) end
	end
	for _, name in ipairs(BAGS) do Lift(_G[name]) end
	for _, name in ipairs(UISpecialFrames) do Lift(_G[name]) end
	for _, frame in ipairs(UI.EscFrames) do Lift(frame) end
	-- The game's yes/no questions, such as deleting an item.
	StaticPopup_ForEachShownDialog(Lift)
	Shy.HUD.Each(function(box)
		if box.window and not box.foreign then Lift(box) end
	end)
	for frame, was in pairs(lifted) do
		if not Shown(frame) then
			lifted[frame] = nil
			frame:SetIgnoreParentAlpha(was)
		end
	end
end

local function Unlift()
	for frame, was in pairs(lifted) do frame:SetIgnoreParentAlpha(was) end
	wipe(lifted)
end

local function Plates(level)
	if level == plates then return end
	plates = level
	Shy:Fire("SHY_IMMERSION_QUIET", level)
end

-- The watch

-- The game can hide a frame by roleset while IsShown still says true. ShyFrames hides the party frame that way.
local function Filtered(frame)
	return type(frame.IsRolesetFiltered) == "function" and frame:IsRolesetFiltered() == true
end

-- Finding a watched frame's backgrounds, in the frame and its children. The map holds hundreds of pins, so the children
-- are only searched again after a frame gains a background (Skin.Homes counts them). The frames found are read again at
-- every check, since their backgrounds can be redrawn.
local skinned = {}
local DEEP = 4   -- levels of children to search
local function Take(entry, list)
	for _, region in ipairs(list) do
		if entry.own[region] == nil then
			local a = region:GetAlpha()
			entry.own[region] = not issecretvalue(a) and a or false
		end
		if entry.own[region] then entry.house[#entry.house + 1] = region end
	end
end
-- Adds the frame's backgrounds to the entry. True when it has any.
local function Home(frame, entry)
	local home = false
	if type(frame.shyHousing) == "table" then
		Take(entry, frame.shyHousing)
		home = true
	end
	wipe(skinned)
	local list = Shy.Skin.Housing(frame, skinned)
	if #list > 0 then
		Take(entry, list)
		home = true
	end
	return home
end
local function Walk(frame, entry, depth)
	if Home(frame, entry) then entry.homes[#entry.homes + 1] = frame end
	if depth < DEEP and frame:GetNumChildren() > 0 then
		local children = { frame:GetChildren() }
		for i = 1, #children do
			-- Skip aura buttons while auras are secret: method calls on them error then (Shy.Sealed).
			if not (children[i]:IsForbidden() or Shy.Sealed(children[i])) then Walk(children[i], entry, depth + 1) end
		end
	end
end
local function Housing(frame, entry)
	wipe(entry.house)
	if entry.walked == Shy.Skin.Homes() then
		for _, home in ipairs(entry.homes) do Home(home, entry) end
		return
	end
	entry.walked = Shy.Skin.Homes()
	wipe(entry.homes)
	local from = debugprofilestop()
	Walk(frame, entry, 0)
	Shy.Clock("immersion: a kept frame's tree walked"):Lap(debugprofilestop() - from)
end

function Shade(entry)
	for _, region in ipairs(entry.house) do region:SetAlpha(entry.own[region] * shade) end
	if entry.housing then
		writing = true
		entry.frame:SetAlpha(entry.base * shade)
		writing = false
	end
end

local function Apply(entry)
	if entry.housing then
		Shade(entry)
	else
		if not pieces[entry.key].lift then Dim(entry.frame, entry) end
		Shade(entry)
	end
end

local function Keep(key, frame, housing)
	if type(frame) ~= "table" or kept[frame] or areas[frame] or not Shown(frame) or Filtered(frame) then return end
	local base = frame:GetAlpha()
	if issecretvalue(base) then return end
	local entry = { key = key, frame = frame, base = base, was = frame:IsIgnoringParentAlpha() == true, housing = housing,
		house = {}, own = {}, homes = {} }
	if not housing then Housing(frame, entry) end
	kept[frame] = entry
	Follow(frame)
	frame:SetIgnoreParentAlpha(true)
	Apply(entry)
end

local function Hand(frame)
	local entry = kept[frame]
	kept[frame] = nil
	writing = true
	if not pieces[entry.key].lift then frame:SetAlpha(entry.base) end
	frame:SetIgnoreParentAlpha(entry.was)
	writing = false
	for region, own in pairs(entry.own) do
		if own then region:SetAlpha(own) end
	end
end

-- Ends the watch and gives every frame back.
local function Stand()
	for frame in pairs(kept) do Hand(frame) end
	for _, piece in pairs(pieces) do piece.level, piece.lit = 1, nil end
	shade, away, awayAt = 1, 0, nil
	wipe(tally)
	if I.board then I.board.Drop() end
end

-- Watches every frame that's on screen, and gives back the ones that were hidden.
local keepers = {}
local function Muster()
	for key, piece in pairs(pieces) do
		local builtIn = BUILT_IN[key]
		if builtIn then
			local keep = keepers[key]
			if not keep then
				keep = function(frame) Keep(key, frame) end
				keepers[key] = keep
			end
			builtIn(keep)
		end
		for frame, how in pairs(piece.frames) do Keep(key, frame, how == "housing") end
	end
	for frame, entry in pairs(kept) do
		if not Shown(frame) then
			Hand(frame)
		else
			if not entry.housing then Housing(frame, entry) end
			Apply(entry)
		end
	end
end

-- The alpha a watched piece should have: 1 while lit, else REST, and 0 once the away screen is up. News from while you
-- were away lights the piece when you're back.
local function Level(piece, now)
	local lit = false
	if piece.lit == true then
		if awayAt then lit = true else piece.lit = now + NEWS end
	end
	if piece.lit and piece.lit ~= true then
		if now < piece.lit then lit = true else piece.lit = nil end
	end
	return (lit and 1 or REST) * (1 - away)
end

local function Board(now)
	if I.board then I.board.Set(away, now, Since(now - active), Came()) end
end

-- Runs every frame during the watch. want: 1 when the HUD should come back.
local function Keeping(dt, now, want)
	local to = (awayAt and want < 1) and 1 or 0
	local was = away
	if to > away then away = min(1, away + dt / AWAY_IN) elseif to < away then away = max(0, away - dt / AWAY_OUT) end
	if away ~= was or away > 0 then Board(now) end
	for key, piece in pairs(pieces) do
		local wanted = want == 1 and 1 or Level(piece, now)
		local level = piece.level
		if wanted > level then
			level = min(wanted, level + dt / (want == 1 and BACK or LIT_IN))
		elseif wanted < level then
			level = max(wanted, level - dt / LIT_OUT)
		end
		if level ~= piece.level then
			piece.level = level
			if not piece.lift then
				for frame, entry in pairs(kept) do
					if entry.key == key and not entry.housing then Dim(frame, entry) end
				end
			end
		end
	end
	local house = want
	local shaded = shade
	if house > shade then shade = min(house, shade + dt / BACK) elseif house < shade then shade = max(house, shade - dt / OUT) end
	if shade ~= shaded then
		for _, entry in pairs(kept) do Shade(entry) end
	end
	if want == 1 and alpha == 1 and away == 0 then Stand() end
end

-- Gives everything back at once, without easing.
local function Release()
	for box in pairs(areas) do Let(box) end
	Unlift()
	Stand()
	wipe(seen)
	wipe(shown)
	Plates(1)
end

local function InDialog()
	for _, frame in pairs(quiets) do
		if Over(frame) then return true end
	end
	return false
end

-- What the cursor is on, as a key of `seen`. nil on a window, which is solid already.
local function Under()
	local foci = GetMouseFoci()
	local focus = foci and foci[1]
	local frame = focus
	while frame do
		if frame == WorldFrame then return "world" end
		if frame.IsForbidden and frame:IsForbidden() then return "screen" end
		if areas[frame] then return frame end
		if lifted[frame] ~= nil then return nil end
		frame = frame:GetParent()
	end
	return focus and "screen" or "world"
end

-- Picks which pieces show, by where the cursor rests. They stay while you drag something.
local function Look(now)
	local inside = InDialog()
	local want = {}
	if inside then
		back = back or now
	else
		back = nil
		-- Under raises an error on a nameplate, a forbidden frame. That counts as the world.
		local ok, piece = pcall(Under)
		if not ok then piece = "world" end
		if piece then want[piece] = true end
		for box in pairs(areas) do
			if Over(box) then want[box] = true end
		end
	end
	local dragging = IsMouseButtonDown("LeftButton") or GetCursorInfo() ~= nil
	local stay = dragging or (inside and now - back < HANDBACK) or (not inside and now - moved < GRACE)
	for piece in pairs(want) do
		seen[piece] = seen[piece] or now
		if now - seen[piece] >= DWELL then shown[piece] = true end
	end
	for piece in pairs(seen) do
		if not want[piece] then seen[piece] = nil end
	end
	for piece in pairs(shown) do
		if not want[piece] and not stay then shown[piece] = nil end
	end
end

local function Ease(level, to, dt, quiet)
	if to > level then return min(to, level + dt / (quiet and SOFT_IN or BACK)) end
	if to < level then return max(to, level - dt / SOFT_OUT) end
	return level
end

local function Pieces(dt, quiet)
	for box, area in pairs(areas) do
		local to = (quiet and not shown[box]) and 0 or 1
		local level = Ease(area.level, to, dt, quiet)
		if level ~= area.level then
			area.level = level
			Paint(box, area)
		end
		if not quiet and level == 1 and alpha == 1 then Let(box) end
	end
	Plates(Ease(plates, (quiet and not shown.world) and 0 or 1, dt, quiet))
	if not quiet and alpha == 1 then Unlift() end
end

-- The HUD's target alpha.
local function Want()
	if InCombatLockdown() then return 1 end
	if next(quiets) and not Shy.HUD.IsUnlocked() then return shown.screen and 1 or 0 end
	if not Enabled() then return 1 end
	return GetTime() - last >= IDLE and 0 or 1
end

local function Update(self, dt)
	local wasCalm = calm.on
	local now = GetTime()
	local x, y = Shy.Hover.Cursor()   -- read once per frame for all of our addons
	if cx and abs(x - cx) + abs(y - cy) > MOVE then
		last, active = now, now
		if not InDialog() then moved = now end
	end
	cx, cy = x, y
	local quiet = Quieting()
	since = since + dt
	if since >= CHECK then
		since = 0
		if Busy() then last, active = now, now end
		if IsPlayerMoving() then active = now end
		-- On a flight the away screen stays down and the minimap stays lit.
		if UnitOnTaxi("player") then
			active = now
			pieces.minimap.lit = now + NEWS
		end
		if quiet then
			Gather()
			Lifts()
			if next(stills) then
				wipe(seen)
				wipe(shown)
			else
				Look(now)
			end
		elseif not next(quiets) and Enabled() and now - last >= IDLE then
			Muster()
			if now - active - IDLE >= AWAY then awayAt = awayAt or now else awayAt = nil end
		end
	end
	if not quiet and next(quiets) and InCombatLockdown() then Release() end
	local want = Want()
	local soft = next(quiets) ~= nil and not InCombatLockdown()
	local fadeDt = wasCalm and 0 or dt
	if want > alpha then
		Set(min(want, alpha + fadeDt / (soft and SOFT_IN or BACK)))
	elseif want < alpha then
		Set(max(want, alpha - fadeDt / (soft and SOFT_OUT or OUT)))
	end
	Pieces(dt, quiet)
	if next(kept) then
		-- A dialog ends the watch.
		if quiet or next(quiets) then Stand() else Keeping(dt, now, want) end
	end
	if alpha == 1 and not Active() and not next(areas) and not next(kept) and plates == 1 then self:Hide() end
	calm.on = alpha == 1 and want == 1 and not quiet and not next(quiets) and not next(areas) and not next(kept) and plates == 1
end

-- An error must never leave the screen faded, so the HUD comes back and stays up for the session.
calm.Frame = Shy.Clocked("immersion: frame", function(self, dt)
	local ok, err = pcall(Update, self, dt)
	if ok then return end
	broken = true
	Set(1)
	pcall(Release)
	self:Hide()
	geterrorhandler()(err)
end)
function calm.Next(now)
	local left = IDLE - (now - last)
	return (left > 0 and left < calm.EVERY) and max(0.05, left) or calm.EVERY
end
function calm.Beat()
	calm.planned = false
	if not calm.on or not driver:IsShown() then return end
	local now = GetTime()
	local dt = now - calm.at
	calm.at = now
	calm.Frame(driver, dt)
	if calm.on and driver:IsShown() then
		calm.planned = true
		C_Timer.After(calm.Next(now), calm.Beat)
	elseif driver:IsShown() then
		driver:SetScript("OnUpdate", calm.OnUpdate)
	end
end
function calm.OnUpdate(self, dt)
	calm.Frame(self, dt)
	if calm.on and self:IsShown() then
		self:SetScript("OnUpdate", nil)
		local now = GetTime()
		calm.at = now
		if not calm.planned then
			calm.planned = true
			C_Timer.After(calm.Next(now), calm.Beat)
		end
	end
end
function calm.Fast()
	calm.on = false
	driver:SetScript("OnUpdate", calm.OnUpdate)
end
driver:SetScript("OnUpdate", calm.OnUpdate)

local function Poke()
	last = GetTime()
	active = last
end

local EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_ENTER_COMBAT", "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD",
	"CINEMATIC_STOP", "PLAYER_DEAD", "LOOT_OPENED", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "UI_ERROR_MESSAGE",
	"MODIFIER_STATE_CHANGED", "BAG_UPDATE_DELAYED" }
local PLAYER = { "UNIT_HEALTH", "UNIT_POWER_UPDATE", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START",
	"UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED",
	"UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED" }
local CASTS = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true }
local ENDS = { UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_CHANNEL_STOP = true, UNIT_SPELLCAST_INTERRUPTED = true,
	UNIT_SPELLCAST_FAILED = true }

listen:SetScript("OnEvent", function(_, event)
	Poke()
	if CASTS[event] then casting = true elseif ENDS[event] then casting = false end
	if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_ENTER_COMBAT" then
		Set(1)
		Release()
	end
end)

-- Events that light a watched piece. Public channels and system messages don't. LONGER: seconds, instead of NEWS.
local NEWS_OF = {
	CHAT_MSG_SAY = "chat", CHAT_MSG_YELL = "chat", CHAT_MSG_EMOTE = "chat", CHAT_MSG_PARTY = "chat",
	CHAT_MSG_PARTY_LEADER = "chat", CHAT_MSG_RAID = "chat", CHAT_MSG_RAID_LEADER = "chat", CHAT_MSG_RAID_WARNING = "chat",
	CHAT_MSG_INSTANCE_CHAT = "chat", CHAT_MSG_INSTANCE_CHAT_LEADER = "chat", CHAT_MSG_GUILD = "chat",
	CHAT_MSG_OFFICER = "chat", CHAT_MSG_WHISPER = "chat", CHAT_MSG_BN_WHISPER = "chat",
	GROUP_ROSTER_UPDATE = "group", READY_CHECK = "group",
	ZONE_CHANGED = "minimap", ZONE_CHANGED_INDOORS = "minimap", ZONE_CHANGED_NEW_AREA = "minimap",
}
local LONGER = { CHAT_MSG_WHISPER = 20, CHAT_MSG_BN_WHISPER = 20 }

news:SetScript("OnEvent", function(_, event)
	if event == "UNIT_HEALTH" then   -- registered for your party members only
		I.News("group")
		return
	end
	local word = TALLY[event]
	if word and awayAt then tally[word] = (tally[word] or 0) + 1 end
	I.News(NEWS_OF[event], LONGER[event])
end)

-- Starts or stops the driver and its events. Called after any change.
local function Wake()
	calm.Fast()
	if Active() then
		if not listen.on then
			listen.on = true
			for _, event in ipairs(EVENTS) do listen:RegisterEvent(event) end
			for _, event in ipairs(PLAYER) do listen:RegisterUnitEvent(event, "player") end
			for event in pairs(NEWS_OF) do news:RegisterEvent(event) end
			news:RegisterUnitEvent("UNIT_HEALTH", "party1", "party2", "party3", "party4")
		end
		Poke()
		driver:Show()
	else
		if listen.on then
			listen.on = nil
			listen:UnregisterAllEvents()
			news:UnregisterAllEvents()
			casting = false
		end
		-- Still running until the HUD is back; Update hides it then.
		driver:SetShown(alpha < 1 or next(areas) ~= nil or next(lifted) ~= nil or next(kept) ~= nil or plates < 1)
	end
end

function I.Fade()
	return Db().fade == true
end

function I.SetFade(on)
	on = on and true or false
	if Db().fade == on then return end
	Db().fade = on
	Wake()
	Tell("fade", on)
end

function I.Hold(key, on)
	holds[key] = on and true or nil
	Poke()
end

function I.Quiet(key, on, frame, still)
	quiets[key] = on and (frame or true) or nil
	stills[key] = (on and still) and true or nil
	if not next(quiets) then
		wipe(seen)
		wipe(shown)
	end
	Wake()
end

function I.Faded()
	return faded
end

-- Without this a new window stays faded until the next check. Also covers the tooltips that came up with it.
function I.Solid(frame)
	if not Quieting() then return end
	Lift(frame)
	Tips()
end

hooksecurefunc("StaticPopup_Show", function()
	if Quieting() then StaticPopup_ForEachShownDialog(Lift) end
end)

function I.Watch(key, frame, how)
	if type(key) ~= "string" or type(frame) ~= "table" then return end
	local piece = pieces[key]
	if how == false then
		if not piece then return end
		piece.frames[frame] = nil
		if kept[frame] then Hand(frame) end
		return
	end
	if not piece then
		piece = Piece()
		pieces[key] = piece
	end
	piece.frames[frame] = how == "housing" and "housing" or true
	Follow(frame)
end

function I.News(key, seconds)
	local piece = pieces[key]
	if not piece then return end
	piece.lit = awayAt and true or GetTime() + (seconds or NEWS)
	if next(kept) then Shy:Fire("SHY_IMMERSION_NEWS", key) end
end

function I.Depth()
	return away
end
-- An open window counts as activity, so nothing may open by itself while you're away.
Shy.Queue.Hold(function() return away > 0 end)

function I.AwayLine()
	if away > 0 then return AwayWords(GetTime()) end
end

Shy:On("SHY_HUD_LAYOUT", Poke)
Shy:On("SHY_LOGIN", Wake)

-- /shy watch, for debugging: prints every watched frame. Not listed in the help.
Shy.Command("watch", nil, function()
	local count = 0
	for _ in pairs(kept) do count = count + 1 end
	core:Print(("watch: HUD %.2f, shade %.2f, away %.2f%s, wants %d, %d kept"):format(alpha, shade, away,
		awayAt and " (away)" or "", Want(), count))
	for frame, entry in pairs(kept) do
		local name = frame.GetName and frame:GetName() or frame.id
		core:Print(("  %s %s %s: alpha %.2f of %.2f, %s, level %.2f, %d housing"):format(entry.key,
			entry.housing and "housing" or "content", tostring(name), frame:GetAlpha(), entry.base,
			frame:IsIgnoringParentAlpha() and "lifted" or "not lifted", pieces[entry.key].level, #entry.house))
	end
end)

-- /shy away, for debugging: brings up the away screen now. Not listed in the help.
Shy.Command("away", nil, function()
	if not Enabled() then
		core:Print("away: turn on Fade HUD when idle first.")
		return
	end
	if InCombatLockdown() then return end
	local now = GetTime()
	last = now - IDLE - AWAY
	active = last
	calm.Fast()
	driver:Show()
	core:Print("away: keep the mouse still. Clear your target and close your windows.")
end)

-- The choices, shown in setup and in the /shy window

local QUESTING = {
	{ value = "quests", glyph = "note", name = "Simple", say = "Your quests by zone, in a simple tracker." },
	{ value = "zone", glyph = "go", name = "Zone", say = "The quests where you are, in the order to do them." },
	{ value = "guide", glyph = "book", name = "Guide", say = "A leveling guide picks your next step." },
}
-- One choice over two settings, quest text and instant turn-in. `say` must fit two lines of a tile a quarter of the
-- setup page wide.
local GIVERS = {
	{ value = "instant", glyph = "fly", name = "Instant text", say = "Quest text shows all at once." },
	{ value = "normal", glyph = "note", name = "Normal text", say = "Quest text fades in as you read." },
	{ value = "immersive", glyph = "talk", name = "Immersive", say = "Talking heads tell the story." },
	{ value = "turnIn", glyph = "use", name = "Instant turn-in", say = "Talk to take and turn in quests." },
}
local TEXTS = {
	{ value = "instant", glyph = "fly", name = "Instant", say = "Quest text shows all at once." },
	{ value = "normal", glyph = "note", name = "Normal", say = "Quest text fades in as you read." },
	{ value = "immersive", glyph = "talk", name = "Immersive", say = "Talking heads tell the story." },
}
local NO_GUIDE = "The guides end at level 60."
local TILE_MIN = 170   -- narrower tiles have no room for their text, so the row breaks in two
local ARROW = { title = "Waypoint arrow", say = "Points the way to your next step and says how far it is.",
	desc = "An arrow at the top of the screen points the way to your next step." }
local ARROW_WIDEST, ARROW_WIDEST_NARROW = 180, 120   -- text width in the arrow's picture, on wide and narrow cards
local FADE = { title = "Fade HUD when idle", say = "Chat, group and minimap stay readable",
	desc = "After 30 seconds idle your UI fades, all but chat, group and minimap. A minute later an away screen comes up." }

local VOICE = { title = "Voices", say = "People speak their lines aloud.",
	desc = "Quest givers speak their lines in recorded voices, and the pages turn as they go." }
local GREETING = { title = "Greetings every time", say = "Not only the first time you meet.",
	desc = "People greet you and read their quests aloud every time you talk to them." }

local TILE_H, TEXT_H, GAP, SUB, BREAK, ROW, BAND = 58, 58, 8, 17, 10, 38, 66
local WELL, WELL_PAD = 6, 10   -- the dark well behind a sample: inset from the card, and padding inside
local WELL_SHADE = { 0, 0, 0 }

-- The waypoint arrow's card: a picture of the arrow, what it does, and a checkbox. The whole card is the button.
local function ArrowCard(parent, width, quest, Get, Set)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, BAND)
	UI.Skin(b)
	b.lit = b:CreateTexture(nil, "ARTWORK")
	b.lit:SetPoint("TOPLEFT", 1, -1)
	b.lit:SetPoint("BOTTOMLEFT", 1, 1)
	b.lit:SetWidth(2)
	UI.Paint(b.lit, Shy.Theme.Accent)

	local x = WELL + 4
	b.sample = quest.ArrowSample and quest:ArrowSample(b, width >= 700 and ARROW_WIDEST or ARROW_WIDEST_NARROW) or nil
	if b.sample then
		b.well = b:CreateTexture(nil, "BORDER")
		b.well:SetPoint("TOPLEFT", WELL + 2, -WELL)
		b.well:SetPoint("BOTTOMLEFT", WELL + 2, WELL)
		b.well:SetWidth(b.sample:GetWidth() + 2 * WELL_PAD)
		UI.Paint(b.well, WELL_SHADE, 0.32)
		b.rule = b:CreateTexture(nil, "ARTWORK")
		b.rule:SetPoint("TOPLEFT", b.well, "TOPRIGHT")
		b.rule:SetPoint("BOTTOMLEFT", b.well, "BOTTOMRIGHT")
		b.rule:SetWidth(1)
		UI.Paint(b.rule, C.rowEdge)
		b.sample:SetPoint("LEFT", b.well, "LEFT", WELL_PAD, 0)
		x = WELL + 2 + b.sample:GetWidth() + 2 * WELL_PAD + 14
	end

	b.switch = UI.Checkbox(b, "", Get, Set)
	b.switch:EnableMouse(false)
	b.switch:SetPoint("RIGHT", -14, 0)
	b.name = UI.Text(b, ARROW.title, UI.TYPE.label)
	b.name:SetPoint("BOTTOMLEFT", b, "LEFT", x, 1)
	b.say = UI.Text(b, ARROW.say, UI.TYPE.note, false, C.dim)
	b.say:SetPoint("TOPLEFT", b, "LEFT", x, -3)
	b.say:SetWidth(width - x - 52)   -- stops before the checkbox
	b.say:SetJustifyV("TOP")
	b.say:SetMaxLines(2)

	function b:Refresh()
		local on = Get()
		self.switch:Refresh()
		self.lit:SetShown(on)
		UI.SetFill(self, on and C.row or C.bg)
		UI.Ink(self.name, on and C.head or C.text)
		if self.sample then self.sample:Set(on) end
	end
	b:SetScript("OnClick", function()
		Set(not Get())
		PlaySound(Get() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
	end)
	b:SetScript("OnEnter", function(self) UI.SetBorder(self, C.hot) end)
	b:SetScript("OnLeave", function(self) UI.SetBorder(self, C.border) end)
	return b
end

local SIZE = { title = "Quest text size", sample = "Bring me eight wolf pelts, and I will see you rewarded.",
	desc = "The size of quest and gossip text, in the game's windows and the immersive dialog." }
local SIZE_H, SIZE_SLIDER = 52, 190
local sampleFont

-- The font has to be set before any text uses it.
local function SampleFont(size)
	if not sampleFont then sampleFont = CreateFont("ShyQuestTextSample") end
	sampleFont:CopyFontObject(QuestFont)
	sampleFont:SetFontHeight(I.QuestFontHeight("QuestFont", size))
	return sampleFont
end

local function SizeCard(parent, width, Get, Set)
	local b = CreateFrame("Frame", nil, parent)
	b:SetSize(width, SIZE_H)
	UI.Skin(b)
	local wellW = width - SIZE_SLIDER - 2 * WELL - 28
	local well = CreateFrame("Frame", nil, b)
	well:SetPoint("TOPLEFT", WELL, -WELL)
	well:SetPoint("BOTTOMLEFT", WELL, WELL)
	well:SetWidth(wellW)
	well:SetClipsChildren(true)
	local shade = well:CreateTexture(nil, "BORDER")
	shade:SetAllPoints()
	UI.Paint(shade, WELL_SHADE, 0.32)
	b.sample = UI.Words(well, SampleFont(Get()), C.text, { wrap = false })
	b.sample:SetPoint("LEFT", WELL_PAD, 0)
	b.sample:SetWidth(wellW - 2 * WELL_PAD)
	b.sample:SetText(SIZE.sample)

	local percent = function(v) return math.floor(v + 0.5) .. "%" end
	b.slider = UI.Slider(b, SIZE.title, I.SIZE_MIN * 100, I.SIZE_MAX * 100, I.SIZE_STEP * 100,
		function() return Get() * 100 end, function(v) Set(math.floor(v + 0.5) / 100) end,
		{ width = SIZE_SLIDER, format = percent, desc = SIZE.desc })
	b.slider:SetPoint("RIGHT", -14, 0)

	function b:Refresh()
		self.slider:Refresh()
		SampleFont(Get())
		UI.Ink(self.sample, C.text)   -- copying the quest font brings its dark color, unreadable on our dark card
	end
	return b
end

-- Many CVars can't be set in combat. Setup would then record the option as refused by the game.
local function CanWrite()
	if not InCombatLockdown() then return true end
	core:Print("you can't change game settings in combat.")
	return false
end

local function Refused(title)
	core:Print("\"" .. title .. "\" can only be changed in the game's Options window.")
end

-- part: "quests" (questing, quest givers, text size, voices) or "screen" (the arrow, the fade, the camera and map
-- options), without a caption above. nil: both, each under its caption.
function I.Section(parent, width, plan, at, part)
	local f = CreateFrame("Frame", nil, parent)
	local quests, screen = part ~= "screen", part ~= "quests"
	local LEAD = part and 0 or SUB
	local quest, arrow = Quest(), Arrow()
	local function Pick() return plan.immersion end
	local function Touch(key) Pick().touched[key] = true end

	local get, set = {}, {}
	if plan then
		get.questing = function() return I.Following(Pick()) end
		get.text = function() return Pick().text end
		get.turnIn = function() return Pick().turnIn end
		get.arrow = function() return Pick().arrow end
		get.fade = function() return Pick().fade end
		get.size = function() return Pick().size or I.TextSize() end
		-- nil until picked: the voice addon can be joined after the plan was made.
		get.voice = function()
			if Pick().voice == nil then return I.ReadAloud() end
			return Pick().voice
		end
		get.greetings = function()
			if Pick().greetings == nil then return I.Greetings() end
			return Pick().greetings
		end
		get.game = function(def) return Pick().game[def.key] end
		for _, key in ipairs({ "questing", "text", "turnIn", "arrow", "fade", "size", "voice", "greetings" }) do
			set[key] = function(v)
				Pick()[key] = v
				Touch(key)
			end
		end
		-- The questing style applies at once, so you see it on screen. Closing setup without finishing puts the old
		-- one back (Worn and PutBack below).
		set.questing = function(v)
			Pick().questing = v
			Touch("questing")
			I.SetQuesting(v)
		end
		set.game = function(def, v) Pick().game[def.key] = v end
	else
		get.questing, get.text, get.turnIn, get.fade = I.Questing, I.QuestText, I.InstantTurnIn, I.Fade
		get.arrow, set.arrow = I.WaypointArrow, I.SetWaypointArrow
		get.size, set.size = I.TextSize, I.SetTextSize
		get.voice, set.voice = I.ReadAloud, I.SetReadAloud
		get.greetings, set.greetings = I.Greetings, I.SetGreetings
		get.game = function(def) return S.Is(def) end
		set.questing, set.turnIn, set.fade = I.SetQuesting, I.SetInstantTurnIn, I.SetFade
		set.text = function(v)
			if v ~= "immersive" and not CanWrite() then return end
			if not I.SetQuestText(v) then Refused("Instant Quest Text") end
		end
		set.game = function(def, v)
			if not CanWrite() then return end
			if not SetSwitch(def, v) then Refused(def.title) end
		end
	end

	local function Caption(text, y)
		local caption = UI.Text(f, text:upper(), UI.TYPE.note, true, C.dim)
		caption:SetPoint("TOPLEFT", 0, -y)
		return SUB
	end
	local function Lead(text, y)
		if part then return 0 end
		return Caption(text, y)
	end
	-- Tiles per row: all of them, or half when they'd be too narrow.
	local function Per(count)
		return (width - (count - 1) * GAP) / count >= TILE_MIN and count or math.ceil(count / 2)
	end
	local function TilesTall(list, height)
		return math.ceil(#list / Per(#list)) * (height + GAP) - GAP
	end
	local function Tiles(list, height, choose, y)
		local per = Per(#list)
		local each = (width - (per - 1) * GAP) / per
		local tiles = {}
		for i, entry in ipairs(list) do
			if i > 1 and Shy.HubTurn then Shy.HubTurn() end
			local tile = S.Tile(f, each, nil, entry.name, function()
				choose(entry.value)
				f:Refresh()
			end, height)
			Shy.Hover.Glyph(tile.glyph, entry.glyph)
			tile.say:SetText(entry.say)
			tile.say:SetMaxLines(2)
			tile:SetPoint("TOPLEFT", ((i - 1) % per) * (each + GAP), -y - math.floor((i - 1) / per) * (height + GAP))
			tile.value = entry.value
			tiles[i] = tile
		end
		return tiles
	end

	-- A pick from GIVERS. Instant turn-in still stops at a choice of rewards, so it sets instant text too.
	local function Meet(value)
		if value == "turnIn" then
			set.turnIn(true)
			if plan or not InCombatLockdown() then set.text("instant") end
		else
			set.turnIn(false)
			set.text(value)
		end
	end
	local function Met(turnIn, text)
		return turnIn and "turnIn" or text
	end

	-- The section is built top down in pieces, a few per frame (UI.InTurns). f:Refresh runs every paint made so far. A
	-- piece made after the first Refresh (f.readAt) paints itself.
	local pieces, paints = {}, {}
	local function Piece(h, make, paint)
		pieces[#pieces + 1] = { h = h, make = function(y, later)
			local tall = make(y)
			paints[#paints + 1] = paint
			if later and f.readAt then paint() end
			return tall
		end }
	end
	-- now: the value in use, which setup marks. nil for a choice that applies at once.
	local function Painted(tiles, picked, now)
		for _, tile in ipairs(tiles) do tile:Paint(picked == tile.value, plan ~= nil and now ~= nil and now == tile.value) end
	end
	if quests and quest then
		local questing, givers
		Piece(LEAD + TilesTall(QUESTING, TILE_H), function(y)
			questing = Tiles(QUESTING, TILE_H, function(v) set.questing(v) end, y + Lead("Questing", y))
			return LEAD + TilesTall(QUESTING, TILE_H)
		end, function()
			local has = quest:HasGuide()
			Painted(questing, get.questing())
			for i, tile in ipairs(questing) do
				if tile.value == "guide" then tile.say:SetText(has and QUESTING[i].say or NO_GUIDE) end
			end
		end)
		Piece(BREAK + SUB + TilesTall(GIVERS, TILE_H), function(y)
			y = y + BREAK
			givers = Tiles(GIVERS, TILE_H, Meet, y + Caption("Quest givers", y))
			return BREAK + SUB + TilesTall(GIVERS, TILE_H)
		end, function()
			Painted(givers, Met(get.turnIn(), get.text()), Met(I.InstantTurnIn(), I.QuestText()))
		end)
	elseif quests then
		local texts
		Piece(LEAD + TilesTall(TEXTS, TEXT_H), function(y)
			texts = Tiles(TEXTS, TEXT_H, function(v) set.text(v) end, y + Lead("Quest text", y))
			return LEAD + TilesTall(TEXTS, TEXT_H)
		end, function() Painted(texts, get.text(), I.QuestText()) end)
	end
	local voiced = I.ReadAloud() ~= nil
	local TAIL = part == "quests" and 0 or BREAK
	if quests then
		local under = GAP + SIZE_H + (voiced and 6 or TAIL)
		Piece(under, function(y)
			f.size = SizeCard(f, width, function() return get.size() end, function(v)
				set.size(v)
				f:Refresh()
			end)
			f.size:SetPoint("TOPLEFT", 0, -(y + GAP))
			return under
		end, function() f.size:Refresh() end)
	end
	if quests and voiced then
		Piece(ROW + TAIL, function(y)
			local both = I.Greetings() ~= nil
			local wide = both and (width - GAP) / 2 or width
			f.voice = S.Row(f, wide, VOICE, function() return get.voice() and true or false end, function(v)
				set.voice(v)
				f:Refresh()
			end)
			f.voice:SetPoint("TOPLEFT", 0, -y)
			if both then
				if Shy.HubTurn then Shy.HubTurn() end
				f.greeting = S.Row(f, wide, GREETING, function() return get.greetings() and true or false end, function(v)
					set.greetings(v)
					f:Refresh()
				end)
				f.greeting:SetPoint("TOPLEFT", wide + GAP, -y)
			end
			return math.max(f.voice:GetHeight(), f.greeting and f.greeting:GetHeight() or 0) + TAIL
		end, function()
			f.voice:Refresh()
			if f.greeting then f.greeting:Refresh() end
		end)
	end

	if screen then
		local high = LEAD + (arrow and BAND + 6 or 0)
		Piece(high, function(y)
			y = y + Lead("Screen and camera", y)
			if arrow then
				f.arrow = ArrowCard(f, width, arrow, function() return get.arrow() and true or false end, function(v)
					set.arrow(v)
					f:Refresh()
				end)
				f.arrow:SetPoint("TOPLEFT", 0, -y)
			end
			return high
		end, function() if f.arrow then f.arrow:Refresh() end end)

		-- Two switches to a line. A row is taller when its text takes two lines.
		local half = (width - GAP) / 2
		local items = {}
		items[#items + 1] = { item = FADE, get = get.fade, set = set.fade }
		for _, def in ipairs(Switches()) do
			items[#items + 1] = { item = def, get = function() return get.game(def) end, set = function(v) set.game(def, v) end }
		end
		for i = 1, #items, 2 do
			local line = {}
			local after = i + 1 < #items and 6 or 0
			Piece(ROW + after, function(y)
				for k = i, math.min(i + 1, #items) do
					if k > i and Shy.HubTurn then Shy.HubTurn() end
					local entry = items[k]
					local row = S.Row(f, half, entry.item, function() return entry.get() and true or false end, function(v)
						entry.set(v)
						f:Refresh()
					end)
					row:SetPoint("TOPLEFT", k == i and 0 or half + GAP, -y)
					line[#line + 1] = row
				end
				return math.max(line[1]:GetHeight(), line[2] and line[2]:GetHeight() or 0) + after
			end, function()
				for _, row in ipairs(line) do row:Refresh() end
			end)
		end
	end

	f:SetSize(width, 1)
	function f:Refresh()
		for _, paint in ipairs(paints) do paint() end
	end
	f.turns = UI.InTurns(f, pieces, at, Shy.Hub and Shy.Hub.Grew)
	return f
end

-- The setup step

local function Plan(plan)
	local quest = Quest()
	-- A character's first setup recommends instant text and the arrow. Everything else starts as it's set now.
	local first = not S.Done()
	local p = { text = I.QuestText(), size = I.TextSize(), fade = I.Fade(), game = {}, touched = {} }
	if first and p.text == "normal" then p.text = "instant" end
	if I.ReadAloud() ~= nil then p.voice = I.ReadAloud() end
	if I.Greetings() ~= nil then p.greetings = I.Greetings() end
	if quest then
		p.questing = I.Fitting()
		p.turnIn = quest:InstantTurnIn()
	end
	if Arrow() then p.arrow = first or I.WaypointArrow() end
	for _, def in ipairs(Switches()) do p.game[def.key] = S.Is(def) end
	plan.immersion = p
end

local WORD = { instant = "instant", normal = "normal", immersive = "immersive" }

-- Applies the choices that belong to the profile. The "Quest" ones are skipped while ShyQuest is off.
local function Apply(answers)
	local Settings = Shy.Settings
	local quests = Shy.addons.Quest ~= nil
	Settings.Batch(function()
		if quests and answers.questing ~= nil then
			-- Simple uses our quest tracker. Zone and Guide use the quest window.
			Settings.Change("Quest", "card.shown", answers.questing ~= "quests")
			if answers.questing == "quests" then Settings.Change("Quest", "look.on", true) end
			Settings.Change("Quest", "levelling", answers.questing ~= "quests")
			if answers.questing ~= "quests" then Settings.Change("Quest", "questStyle", answers.questing == "guide") end
		end
		if quests and answers.turnIn ~= nil then Settings.Change("Quest", "giver.auto", answers.turnIn and true or false) end
		if answers.text ~= nil then Settings.Change("Core", "questText", answers.text) end
		if answers.size ~= nil then Settings.Change("Core", "questTextSize", math.floor(answers.size * 100 + 0.5)) end
		if answers.fade ~= nil then Settings.Change("Core", "fade", answers.fade and true or false) end
	end)
end

local function Run(plan)
	local p, act = plan.immersion, S.Act(plan)
	-- These don't belong to a profile, so they're set now: the game's options, the arrow (per character) and the voices.
	-- WriteText sets only the game's part of quest text. "immersive" is the profile's and waits for Apply.
	WriteText(p.text)
	local Settings = Shy.Settings
	Settings.Batch(function()
		for _, def in ipairs(Switches()) do
			local want = p.game[def.key]
			if want ~= nil then Settings.Change("Core", "game." .. def.key, want and true or false) end
		end
		if p.arrow ~= nil then Settings.Change("Core", "arrow", p.arrow and true or false) end
		if p.voice ~= nil then Settings.Change("Core", "voice", p.voice and true or false) end
		if p.greetings ~= nil then Settings.Change("Core", "greetings", p.greetings and true or false) end
	end)
	-- "use" joins another profile, which keeps its settings except the ones you changed here.
	I.Following(p)
	local answers = {}
	for _, key in ipairs({ "questing", "turnIn", "text", "size", "fade" }) do
		if act ~= "use" or p.touched[key] then answers[key] = p[key] end
	end
	if act == "stay" then Apply(answers) else S.Wait("immersion", answers) end
	return false
end

S.Step({
	id = "immersion", order = 22, title = "Play", guided = true,
	ask = "How do you want to quest?",
	lead = "Pick how you take and turn in quests, and how much of the UI you see while you play.",
	brief = function(plan)
		local p = plan.immersion
		local text = p.turnIn and "instant turn-in" or (WORD[p.text] .. " text")
		if I.Following(p) then return STYLES[p.questing] .. ", " .. text end
		return (text:gsub("^%l", string.upper))
	end,
	Plan = Plan,
	Build = function(parent, width, plan) return I.Section(parent, width, plan) end,
	Run = Run,
	Later = Apply,
	-- The questing style applies as you pick it. When setup closes without finishing, or ends on another profile, the
	-- old one is put back.
	Worn = function() return I.Questing() end,
	PutBack = function(kept)
		if I.Questing() ~= kept then I.SetQuesting(kept) end
	end,
})

-- The /shy window's Play room

-- read.stamp goes up when something the room shows has changed, and the room refreshes the next time it's shown. The
-- voice addon doesn't tell us when its switches change, so those are compared instead (Part).
local read = { stamp = 1 }
do
	local function Stale() read.stamp = read.stamp + 1 end
	for _, word in ipairs({ "SHY_IMMERSION", "SHY_SETTING", "SHY_SWITCH", "SHY_ADDON_LOADED", "SHY_SLEPT", "SHY_JOINED", "SHY_SHARE",
		"SHY_THEME", "SHY_FONT" }) do
		Shy:On(word, Stale)
	end
	local events = CreateFrame("Frame")
	events:RegisterEvent("CVAR_UPDATE")
	events:RegisterEvent("PLAYER_LEVEL_UP")
	events:SetScript("OnEvent", Stale)
end

-- One-line summaries for the folded headers.
local function Says()
	local text = I.InstantTurnIn() and "instant turn-in" or (WORD[I.QuestText()] .. " text")
	if Quest() then return (STYLES[I.Questing()] or STYLES.quests) .. ", " .. text end
	return (text:gsub("^%l", string.upper))
end
local function Switched()
	local on, all = 0, 0
	local function Count(value)
		all = all + 1
		if value then on = on + 1 end
	end
	if Arrow() then Count(I.WaypointArrow()) end
	Count(I.Fade())
	for _, def in ipairs(Switches()) do Count(S.Is(def)) end
	return ("%d of %d on"):format(on, all)
end

-- One foldable section of the room. part: as for I.Section. Say() returns its summary.
local function Part(part, text, order, Say)
	Shy.HubSection("play", function(page, top)
		local head, holder = Shy.HubFold(page, top, text, { open = true })
		if Shy.HubTurn then Shy.HubTurn() end
		local section = I.Section(holder, page.width, nil,
			{ page = page, gap = (top == page.origin and 2 or 18) + head:GetHeight() + UI.FOLD_HEAD.under }, part)
		head:Hold(section)
		if Shy.HubTurn then Shy.HubTurn() end
		head:Lay(head.open, Say(), 0)
		return holder, function()
			local voice, greetings = I.ReadAloud(), I.Greetings()
			if section.readAt == read.stamp and section.readVoice == voice and section.readGreets == greetings then return end
			section.readAt, section.readVoice, section.readGreets = read.stamp, voice, greetings
			head:Lay(head.open, Say())
			section:Refresh()
		end
	end, order)
end
Part("quests", "Questing", 10, Says)
Part("screen", "Screen and camera", 15, Switched)
-- Builds the room ahead of time while the window is open, so it opens at once.
if Shy.HubAhead then Shy.HubAhead("play") end

Shy.HubBrief("play", Says, true)
do
	local function Stale() Shy.HubBriefStale("play") end
	for _, word in ipairs({ "SHY_IMMERSION", "SHY_ADDON_LOADED", "SHY_SLEPT", "SHY_JOINED", "SHY_SHARE" }) do Shy:On(word, Stale) end
	Shy:On("SHY_SWITCH", function(id) if id == "shyquest" then Stale() end end)
	local options = CreateFrame("Frame")
	options:RegisterEvent("CVAR_UPDATE")
	options:SetScript("OnEvent", function(_, _, name)
		if type(name) == "string" and not issecretvalue(name) and name:lower() == "instantquesttext" then Stale() end
	end)
end

-- The Settings rows. Setup writes through them too (Run, Apply). The questing style and instant turn-in are rows in
-- ShyQuest's list. The setters apply themselves, so apply is None.
do
	local function None() end
	local list = {
		{ section = "Quests and the HUD" },
		{ id = "questText", label = "Quest text", default = "normal", words = "instant immersive dialog talking heads",
			items = { { value = "instant", text = "Instant" }, { value = "normal", text = "Normal" }, { value = "immersive", text = "Immersive" } },
			get = function() return I.QuestText() end,
			set = function(v)
				if v ~= "immersive" and not CanWrite() then return end
				if not I.SetQuestText(v) then Refused("Instant Quest Text") end
			end,
			apply = None, desc = "Instant shows a quest's words at once. Immersive has talking heads tell the story." },
		{ id = "questTextSize", label = SIZE.title, min = I.SIZE_MIN * 100, max = I.SIZE_MAX * 100, step = I.SIZE_STEP * 100,
			default = 100, settle = true, words = "font size dialog gossip",
			format = function(v) return math.floor(v + 0.5) .. "%" end,
			get = function() return math.floor(I.TextSize() * 100 + 0.5) end,
			set = function(v) I.SetTextSize(v / 100) end,
			apply = None, desc = SIZE.desc },
		{ id = "arrow", label = ARROW.title, default = true, words = "direction distance waypoint guide",
			shown = function() return I.WaypointArrow() ~= nil end,
			get = function() return I.WaypointArrow() == true end, set = I.SetWaypointArrow,
			apply = None, desc = ARROW.desc },
		{ id = "fade", label = FADE.title, default = false, words = "immersive hide ui away idle",
			get = I.Fade, set = I.SetFade, apply = None, desc = FADE.desc },
		{ id = "voiceJoined", label = "Voice addon built in", default = false, words = "voice over spoken quest text recorded addon captions",
			shown = function() return Shy.Voice.Here() end,
			get = function() return Shy.Voice.Joined() end, set = function(v) Shy.Voice.SetJoined(v) end,
			apply = None, desc = "Your voice addon plays in the quest window, and you place its captions in Edit Mode. With this off, it runs separately." },
		{ id = "voice", label = VOICE.title, sub = true, default = true, words = "voice over spoken quest text recorded",
			shown = function() return I.ReadAloud() ~= nil end,
			get = function() return I.ReadAloud() == true end, set = I.SetReadAloud,
			apply = None, desc = VOICE.desc },
		{ id = "greetings", label = GREETING.title, sub = true, default = false, words = "voice greet hello",
			shown = function() return I.Greetings() ~= nil end,
			get = function() return I.Greetings() == true end, set = I.SetGreetings,
			apply = None, desc = GREETING.desc },
		{ id = "voiceCaptions", label = "Voice captions", sub = true, default = true, words = "voice subtitles words spoken",
			shown = function() return Shy.Voice.Has() end,
			get = function() return Shy.Voice.Captions() end, set = function(v) Shy.Voice.SetCaptions(v) end,
			apply = None, desc = "Spoken lines show as text on screen, unless the quest window already shows them." },
		{ id = "voiceBackground", label = "Keep talking in background", sub = true, default = true, words = "voice sound alt tab",
			shown = function() return Shy.Voice.Has() and Shy.Voice.KeepInBackground() ~= nil end,
			get = function() return Shy.Voice.KeepInBackground() == true end, set = function(v) Shy.Voice.SetKeepInBackground(v) end,
			apply = None, desc = "Voices play on when you switch to another window." },
	}
	for _, def in ipairs(I.GAME) do
		list[#list + 1] = { id = "game." .. def.key, label = def.title, default = false, words = "camera map game option",
			shown = function() return S.Can(def) or S.Is(def) end,
			get = function() return S.Is(def) end,
			set = function(v)
				if CanWrite() then SetSwitch(def, v and true or false) end
			end,
			apply = None, desc = def.desc }
	end
	core:Settings(list)
	-- The Play room changes these without Settings.Change.
	Shy:On("SHY_IMMERSION", function() Shy.Settings.Refresh() end)
end
