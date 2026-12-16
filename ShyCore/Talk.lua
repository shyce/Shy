-- Shy.Talk: the quest dialog of immersive quest text. While quest text is "immersive", talking to a quest
-- giver or a gossip NPC puts the talk on a stage: a dark wash rising from the foot of the screen, its top
-- edge lit with the accent; the speaker's head in a seal standing on that line, their name on a plaque
-- pinned to it, their words under it read out a page at a time, and your answers under the words
-- (options, quests, objectives, rewards, buttons). Space or a click reads on, Backspace or a right-click
-- goes back a page (or plays the first again), the wheel turns pages, 1-9 pick, Esc leaves.
--
-- Space always leads somewhere, and pressed enough always ends the talk: once the words are read it gives
-- the page's answer, and its keycap stands on whatever it gives. On a list it gives the lead quest (one
-- ready to hand in, else one offered; never an option, which opens another window, nor an offer an addon
-- would have you pass by) and its cap stands at that row's right end; with no quest to lead, or an answer
-- that can't be given yet (a hand-in short of its items, a quest with a cost to pay), it says Goodbye. A reward to choose always has one suggested
-- (ShyGear's pick, else the first) lit as chosen with a word saying why; Complete hands the quest in with
-- whichever reward is chosen. An option's row
-- carries the glyph of what it opens. Shift+Space (or a click on its cap, which stands beside Read on
-- while there is reading left) skips: all the words at once, the answers in, and the page's answer given
-- as Space gives it, the dialog still seen.
--
--   Shy.Talk.Page()          while it stands in for the game's windows: the page the game is on, "gossip",
--                            "greeting", "detail", "progress" or "reward" (nil otherwise)
--   Shy.Talk.IsOn()          the game's quest and gossip windows are stood down
--   Shy.Talk.Speaker(kind)   the unit whose head a page shows ("questnpc" or "npc"), nil for none
--   Shy.Talk.Want(id, fn)    what your addon would have the player pick on a gossip page (ShyQuest: the
--                            trainer's line at the trainer its card sent you to). fn(npc, lines) is asked
--                            as each page comes, with the NPC's id (nil when withheld) and the page's lines
--                            in order, each { index, id, kind, name } (kind: what it opens, by the game's
--                            icon: "train", "unlearn", "vendor", "auction", "fly", "inn", "bank", "battle",
--                            "petition", "tabard", "heal" or "talk"), and answers one of the lines and a
--                            few words why, or nil. The dialog shows the page with that line's words why,
--                            and Space leads it when no quest comes first (one ready to hand in or newly
--                            offered). A talk you came to for a quest (a quest's page was up in it) is
--                            left alone: the line isn't led, and Space ends the talk.
--   Shy.Talk.Note(id, fn)    a word on a quest offered you that your addon wouldn't have you take (ShyQuest:
--                            "Not in your guide"). fn(questID) is asked as a list or a quest's page is drawn and
--                            answers the words or nil. The quest's row is quiet (its mark and title dimmed,
--                            never led to by Space), and carries the words at its right end after a skip
--                            glyph, both in the "no" tone; a quest's own page shows them beside its title.
--                            Nothing is said where no addon answers (a zone followed, no guide).
--   Shy.Talk.Pass(id, fn)    an offered quest Space should pass by, without a word (ShyQuest: off your guide, or
--                            one your settings leave out, gray among them). fn(questID) is asked as a list is
--                            drawn and answers true to pass it: its row is quiet and still there to click, and
--                            Space leads another, else says Goodbye. A line asked for (Want) isn't held back by it.
--   Shy.Talk.Shell(win)      the make of the talk's window on a window of your addon's (see "The shell"); its
--                            measures are Shy.Talk.WIN
--   Shy.Talk.Yield()         your window takes the talk's place (a vendor's goods): the talk's window is gone at
--                            once and where it stood is answered (left, top, width, height), nil while none is up
--
-- Voices (Shy.Voice): with the voice addon installed and joined, the speaker's recorded line plays as the page comes
-- (that addon finds and plays it from the game's events, and keeps the NPC's own greeting from talking
-- over it), and the stage shows it in its own words (ui.Voice): the word being heard lit in the accent at
-- full strength (Voice.Ink), the words typed out as the voice reaches them (as that addon's settings ask), the pages
-- turning with the voice (only forward, only for a line begun since this page came, never back onto a page
-- you went back from), the seal's light breathing, and a key at the foot's right end to stop the voice or
-- play it again, with one beside it to skip it while it speaks. A line is over once its page is: an answer of yours stops it there and then (Mine), as does
-- the talk ending (you walk away or leave), and the page left behind never has its line begun late either
-- (Voice.Hush with its words). Reading on by yourself leaves the voice where it is (a recording plays from
-- its start only, so it can't be moved on to your page): it reaches you. A talk the dialog never stood in
-- for (an instant turn-in) keeps its voice. A quest page whose line you have heard is not read
-- again by itself: the voice's key stands ready to play it (Voice.lua). A quest page no voice pack has says
-- so there instead ("No voice yet", ui.Missing), with a key to send its text to be voiced where the voice
-- addon takes it. Space, Backspace and the pips turn the pages as ever.
--
-- The game's QuestFrame and GossipFrame are reparented to a frame that is never shown (the attic), and
-- only while neither is shown. Their own event code still opens and closes them, so IsShown answers, the
-- panel manager and Esc keep working, and their OnShow / OnHide never run. Of what those did, ending the
-- talk is done here (CloseQuest, C_GossipInfo.CloseGossip) when the player leaves it. The game's panels
-- under QuestFrame are put away before it goes home: up here none of them ever hid the others. While it is
-- up there QuestFrame hears no QUEST_ITEM_UPDATE: it would lay its rewards out with no layout to go by.
--
-- A page is shown a frame after it came, and only while the game's window for it is open (the game may
-- answer a page itself, or decline to open its window) and nobody has answered it meanwhile: picking,
-- accepting, handing in and closing are post-hooked, so another addon acting on the page (ShyQuest's
-- instant turn-in, a gossip skipper) is noticed and the dialog never flashes. Whatever is left unanswered
-- for PACE.wait seconds is shown after all. Choosing another kind of quest text ends a talk in progress and
-- gives the windows back the moment they are closed.
--
-- The head: a character model takes its unit only while it is shown and drops it when hidden unless told
-- to keep it, so the model is asked once the dialog is up (and again whenever it shows), keeps its model
-- while hidden, and is never hidden itself: a speaker with no head (a notice, a book) gets an emblem over
-- an empty model. A quest page's speaker is "questnpc", a gossip page's "npc"; either stands in for the other.
-- A model can't be masked, and is drawn over every texture of its own strata, so the window it stands
-- in is its own square, framed in steel.
--
-- Motion is light, and never in the way: the stage comes up in under a second with a gleam running once
-- along its line, the seal and then the plaque fade in, the words come with a soft fading front, the seal's
-- light breathes while they are said and settles after, the answers arrive in a short cascade once the
-- first page is read. Any key or click finishes what is moving at once. Nothing runs a frame while still.

local Shy = Shy
local UI, Theme, I = Shy.UI, Shy.Theme, Shy.Immersion
local C = UI.colors
local max, min = math.max, math.min
local MEDIA = Shy.MEDIA

local Talk = {}
Shy.Talk = Talk

-- The stage, in units (the Talk art is drawn to these numbers).
local R = 112                -- the seal's radius: the place the speaker stands, its middle on the line
local RIM = 7                -- the name stands this far inside the seal's right edge
local LINE = R + 2           -- the stage line, from the box's top: the seal's centre stands 2 above it
-- The wash: it fades in `up` over the line and is full `down` under it; the darker band under the line (`shade`), the
-- line's light (`light`) and its light on the world and the stage (`glowUp`, `glowDown`); the world darkening toward
-- the line (`vignette`); the accent behind the head (`halo`).
local STAGE = { up = 90, down = 110, shade = 32, light = 16, glowUp = 40, glowDown = 24, vignette = 260, halo = 1.5 * R }
-- The figure: its frame from this far left of the dialog to `clear` short of the name, this tall over the line (the
-- body cut there); the glow behind the head this high over the seal's middle, held this soft.
local FIGURE = { left = -70, clear = 4, tall = 300, headY = 145, glow = 0.35 }
local NAME_X = 2 * R - RIM + 2   -- the plaque's start, past the figure's frame (a model draws over any texture of its strata)
local NAME_Y = LINE + 1
local PLAQUE_H = 24
local PLAQUE_END = PLAQUE_H * 16 / 36
local RING = 28              -- the ring at the plaque's head
local TEXT_X = NAME_X + 12
local TEXT_W = 640
-- The words and what stands under them, top down (one table: the file is at the game's 200 locals):
--   top    the words, this far under the plaque (it stands on the line, PLAQUE_H tall)
--   least  their height at the least: two lines
--   clear  Space's key (KEY.h tall) this far under their last line, the pips and the chevrons on its row: as
--          much air under the words as over them
--   rule   the hairline, this far under that row's middle
--   body   the answers, this far under it
local SPEECH = { top = 22, least = 47, clear = 13, rule = 16, body = 24 }
-- The window (quest text in a window: see "The window"): its width and shop-yield measures, the band under its header
-- (the speaker's face and what the page is about), the foot holding its buttons, the room round the words, the face's
-- square and the model's zoom on it, the ring with the page's mark, a pill's height and gap.
local WIN = { w = 470, h = 600, least = { 380, 420 }, band = 82, face = 58, foot = 44, pad = 14,
	top = 18, bottom = 10, minContent = 160,
	zoom = 1, ring = 22, pill = 18, pillGap = 6, button = 12, between = 8,
	-- The parchment content area: generous native margins left and right, and air under the speech.
	inset = 20, after = 14, feather = 18,
	parchment = { atlas = "spellbook-Page-Right-C60", crop = { 0, 791 / 810, 62 / 682, 672 / 682 }, fit = true,
		material = "Parchment" },
	-- The foot's buttons: their height and words, the quiet one's room round its words, the voice's key.
	key = 26, word = UI.TYPE.label, quiet = 12, voice = 26,
	-- The quest's words (the speech and its paragraphs among the answers), before the quest text size setting scales them.
	text = UI.TYPE.label }
local TEXT_Y = NAME_Y + PLAQUE_H / 2 + SPEECH.top
local PIP = 12               -- pips, that far apart
local PIPS = 8
local ROW_H = 36             -- a row; the buttons stand 8 under the last
-- A key: its cap (Space's is as wide as its word and pad), its font, and where a row's mark stands past
-- it (the words 13 past the mark).
-- Space's cap beside the buttons stands at their height, its word at hintFont with hintPad of room.
local KEY = { w = 20, h = 18, pad = 12, font = UI.TYPE.note, mark = 32, hintFont = UI.TYPE.body, hintPad = 24 }
local SLICE = UI.KEY_SLICE   -- the edge and the face of a keyed piece's art (TalkButton, TalkFace)
local TILE_H, ICON = 36, 36
local TILE_ROW = TILE_H + 18 -- offered rewards' rows
local TILE_GAP, PICK_GAP = 250, 300    -- rewards two across: offered, and to choose from
local PICK_H, PICK_ROW = 46, 54        -- a reward to choose: its height (the slot 5 inside), and its rows
local PICK_IN = (PICK_H - ICON) / 2
local AFTER_PICK, AFTER_TILE = 18, 15  -- from the last row's slot to what comes next
local GAINS_H = 28           -- the money and experience line, to the buttons
local BUTTON_H = 24
local WIDTH = TEXT_X + TEXT_W
local ZOOM = 0.55            -- the model's portrait zoom: head and chest
local TURN = 0.3             -- radians the head is turned toward the words

-- The pace of the words and of the window: characters, seconds, units.
local PACE = {
	page = 220,  -- most characters on a page of speech
	cps = 60,
	spread = 36,  -- characters read out a second, and the width of the fading front
	whole = 4096,  -- a fading front past the end of any page
	wait = 3,  -- seconds an answer asked for by someone else may take
	look = 0.25,  -- seconds between looks while ShyQuest waits for the game
	linger = 0.2,  -- seconds a closed page waits for the next before the dialog goes
	answer = 1,  -- seconds clicks wait after one of ours, for the game's answer
	enter = 0.6,  -- the entrance
	leave = 0.2,  -- the exit
	cascade = 0.2,
	stagger = 0.06,  -- an answer arriving, and the gap to the next
	lift = 10,  -- units an answer rises as it arrives
	breath = 2.4,  -- seconds a breath of the seal's light takes while words are said
	light = 0.85,
	lightLow = 0.75,
	lightSpeak = 0.25,  -- the glow behind the head at rest, and its breath
	flash = 0.4,  -- seconds the light brightens as a page opens
}

local DIGITS = {}
for i = 1, 9 do
	DIGITS[tostring(i)] = i
	DIGITS["NUMPAD" .. i] = i
end
local PAGES = { gossip = true, greeting = true, detail = true, progress = true, reward = true }
-- What an option opens, by the game's icon for it (the files under Interface\GossipFrame), and the glyph
-- its row wears for that.
local OPTIONS = {
	kind = {
		[132053] = "talk", [1019848] = "talk",   -- gossip, chat bubble
		[132060] = "vendor", [528409] = "auction",
		[132058] = "train", [132059] = "unlearn",
		[132057] = "fly",                        -- flight master
		[132052] = "inn",                        -- innkeeper
		[132050] = "bank",
		[132051] = "battle",                     -- battlemaster
		[132055] = "petition",
		[132056] = "tabard", [132054] = "heal",
		[132061] = "stable",                     -- stable master
		[1130508] = "transmog",                  -- transmogrifier
		[1673939] = "workorder",                 -- crafting orders
	},
	-- Painted Shy.Art subjects for gossip options and window portrait badges (never the flat search/hover glyphs).
	glyph = { talk = "talk", vendor = "vendor", auction = "auction", train = "train", unlearn = "reset", fly = "flight",
		inn = "inn", bank = "bank", battle = "battle", petition = "note", tabard = "trade", heal = "spirit",
		stable = "stable", mail = "mail", transmog = "repair", queue = "dungeon", portal = "portal",
		workorder = "profession", xp = "skill" },
	signAlias = { fly = "flight", coin = "vendor", book = "trainer", bag = "bank", kill = "battle" },
	service = {
		fly       = { glyph = "flight",     label = "Flight paths",    tone = "hot" },
		vendor    = { glyph = "vendor",     label = "Vendor",          tone = "alert" },
		auction   = { glyph = "auction",    label = "Auctions",        tone = "alert" },
		train     = { glyph = "trainer",    label = "Training",        tone = "hot" },
		unlearn   = { glyph = "reset",      label = "Talents",         tone = "hot" },
		inn       = { glyph = "inn",        label = "Inn",             tone = "good" },
		bank      = { glyph = "bank",       label = "Bank",            tone = "alert" },
		battle    = { glyph = "battle",     label = "Battlegrounds",   tone = "bad" },
		petition  = { glyph = "note",       label = "Charter",         tone = "alert" },
		tabard    = { glyph = "trade",      label = "Guild tabard",    tone = "alert" },
		heal      = { glyph = "spirit",     label = "Spirit Healer",   tone = "hot" },
		stable    = { glyph = "stable",     label = "Stable",          tone = "good" },
		mail      = { glyph = "mail",       label = "Mailbox",         tone = "alert" },
		transmog  = { glyph = "repair",     label = "Transmogrify",    tone = "hot" },
		queue     = { glyph = "dungeon",    label = "Instance queue",  tone = "hot" },
		portal    = { glyph = "portal",     label = "Portal",          tone = "hot" },
		workorder = { glyph = "profession", label = "Crafting orders", tone = "alert" },
		xp        = { glyph = "skill",      label = "Experience",      tone = "alert" },
	},
	-- Text fallback when a server sends a generic gossip icon on a standard service line.
	serviceByWords = {
		{ "where i can fly", "fly" }, { "flight master", "fly" },
		{ "browse your goods", "vendor" }, { "see your wares", "vendor" }, { "trade with you", "vendor" },
		{ "make this inn", "inn" }, { "stable my pet", "stable" }, { "guild bank", "bank" },
		{ "transmogrif", "transmog" }, { "experience gain", "xp" }, { "crafting order", "workorder" },
		{ "teleport", "portal" }, { "queue for", "queue" },
	},
	-- Where a guard can point you (a page of directions): each place by its words (lowercased, the first match
	-- wins) and its mark: a painted Shy.Art subject ("art:<subject>"), a game trade icon ("Icons\\...", worn round),
	-- or a minimap tracking mark for any place without painted art.
	place = {
		{ "alchemy", "art:potion" }, { "blacksmith", "Icons\\Trade_BlackSmithing" },
		{ "cooking", "art:food" }, { "enchant", "Icons\\Trade_Engraving" },
		{ "engineer", "Icons\\Trade_Engineering" }, { "first aid", "art:aid" },
		{ "fishing", "Icons\\Trade_Fishing" }, { "herbalis", "art:herb" },
		{ "leatherwork", "Icons\\Trade_LeatherWorking" }, { "mining", "Icons\\Trade_Mining" },
		{ "skinning", "Icons\\INV_Misc_Pelt_Wolf_01" }, { "tailor", "Icons\\Trade_Tailoring" },
		{ "guild", "art:trade" }, { "tram", "art:tram" },
		{ "auction", "art:auction" }, { "bank", "art:bank" }, { "%f[%a]inn", "art:inn" }, { "mail", "art:mail" },
		{ "stable", "art:stable" }, { "gryphon", "art:flight" }, { "wind rider", "art:flight" },
		{ "hippogryph", "art:flight" }, { "bat handler", "art:flight" }, { "flight", "art:flight" },
		{ "battlemaster", "art:battle" }, { "barber", "Barbershop" }, { "profession", "art:profession" },
		{ "weapon", "art:weapon" }, { "class", "art:trainer" }, { "trainer", "art:trainer" },
	},
	tracking = "Interface\\Minimap\\Tracking\\",
	icons = "Interface\\",
	round = "Interface\\CharacterFrame\\TempPortraitAlphaMask",   -- an icon worn round
	-- A page of directions: places two across, each a tile this tall with this gap, its mark this size, its key
	-- this far in; at least `least` places, and half of them known, make one.
	tile = { h = 40, gap = 8, icon = 22, inset = 8, least = 3 },
}

-- The mark for a place a guard can point you to, by the option's words; nil for one not known.
function OPTIONS.Place(name)
	if issecretvalue(name) or type(name) ~= "string" then return nil end
	local words = name:lower()
	for _, place in ipairs(OPTIONS.place) do
		if words:find(place[1]) then
			local target = place[2]
			if target:find("^art:") then return target end
			return (target:find("^Icons\\") and OPTIONS.icons or OPTIONS.tracking) .. target
		end
	end
	local classes = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
	if type(classes) == "table" then
		for _, class in pairs(classes) do
			if words == class:lower() then return "art:trainer" end
		end
	end
end

-- A page of directions: options only, every one a plain line, enough of them and half of them places known. Returns
-- each option's mark (false for a place not known), or nil for any other page.
function OPTIONS.Directions(options)
	if #options < OPTIONS.tile.least then return nil end
	local marks, known = {}, 0
	for i, option in ipairs(options) do
		local icon = option.overrideIconID or option.icon
		if issecretvalue(icon) or (icon and OPTIONS.kind[icon] and OPTIONS.kind[icon] ~= "talk") then return nil end
		marks[i] = OPTIONS.Place(option.name) or false
		if marks[i] then known = known + 1 end
	end
	if known * 2 < #options then return nil end
	return marks
end
local INK = { grey = { 0.30, 0.31, 0.35 }, black = { 0, 0, 0 }, white = { 1, 1, 1 } }

local s = {
	want = false, on = false,
	kind = nil,        -- the page the game is on
	gen = 0,           -- counts pages and closes
	pageAt = 0,        -- when the last page (or close) came
	heardAt = nil,     -- when someone else last answered the game
	mine = false,      -- one of our own calls is running
	questAt = nil,     -- when a quest's page last came (Ask.Quested)
	overAt = nil,      -- when the game's windows were last all shut after a talk
	open = false,      -- the dialog is up
	leaving = nil,     -- the dialog is on its way out
	shownGen = nil,    -- gen of what the dialog shows
	busy = nil,        -- when we last asked the game something
	toQuest = false,   -- the last row picked was a quest
	pages = {}, page = 1, progress = 0, length = 0, revealing = false, breath = 0,
	arrived = false,   -- the answers are in
	lead = nil,        -- the row Space gives
	choice = 0, choices = 0,
	suggested = false, -- the choice standing is the suggestion, not the player's
	why = nil,         -- the word on the suggested reward
	other = nil,       -- the reward that sells for more than the suggestion: { index, words }
	rows = 0, tiles = 0, chips = 0, lines = 0, caps = 0, goals = 0,
	directions = false,   -- the gossip page is a guard's directions: its places stand as tiles
	voiced = nil,      -- the furthest page the voice turned to on this page's talk
	voicing = nil,     -- the voice is being shown on the words (ui.Voice)
	said = nil,       -- the words of the page shown, whole (nil where withheld)
	voiceText = nil,   -- the words as the voice last marked them, nil for the page as it is
	missing = false,   -- no voice pack has this quest page's line (ui.Missing)
	contribute = false,   -- ... and its text can be sent to be voiced
	make = "stage",    -- how the talk is worn: "stage" (immersive) or "window" (Talk.Window)
	windowed = false,  -- quest text that isn't immersive stands in a window of ours (Talk.Window)
}
local ui = { keyed = {}, w = TEXT_W }   -- keyed: every key, to dress again as the theme changes; w: the words' column
local W = {}   -- the window (see "The window")
local attic
local home = {}

local function Window(kind)
	return kind == "gossip" and GossipFrame or QuestFrame
end

local function Blizzard()
	return { QuestFrame, GossipFrame }
end

local function AnyShown()
	return QuestFrame:IsShown() or GossipFrame:IsShown()
end

-- Text the game may withhold goes to a setter as it is.
local function Say(fs, text)
	if issecretvalue(text) or text then fs:SetText(text) else fs:SetText("") end
end

local function Readable(text)
	return text ~= nil and not issecretvalue(text)
end

-- A flag the game may withhold: a withheld one counts as no.
local function Yes(flag)
	return not issecretvalue(flag) and flag == true
end

local function Ease(k)
	k = max(0, min(1, k))
	return 1 - (1 - k) ^ 3
end

-- Pages of speech: paragraphs together while they fit, a long one by sentences. Withheld text is one page.

local function Sentences(para)
	local list, from = {}, 1
	while from <= #para do
		local _, stop = para:find("[%.!%?]+[\"')]*%s+", from)
		if not stop then
			list[#list + 1] = para:sub(from)
			break
		end
		list[#list + 1] = para:sub(from, stop)
		from = stop + 1
	end
	return list
end

local function Pages(text)
	local out = {}
	if text == nil then return out end
	if issecretvalue(text) then
		out[1] = text
		return out
	end
	if s.make == "window" then
		local clean = text:gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", "")
		if clean ~= "" then out[1] = clean end
		return out
	end
	local page = ""
	local function Put(piece, joint)
		piece = piece:gsub("^%s+", ""):gsub("%s+$", "")
		if piece == "" then return end
		if page ~= "" and #page + #joint + #piece > PACE.page then
			out[#out + 1] = page
			page = ""
		end
		page = page == "" and piece or (page .. joint .. piece)
	end
	for para in (text:gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
		if para:find("%S") then
			if #para <= PACE.page then
				Put(para, "\n\n")
			else
				for i, sentence in ipairs(Sentences(para)) do Put(sentence, i == 1 and "\n\n" or " ") end
			end
		end
	end
	if page ~= "" then out[#out + 1] = page end
	return out
end

-- Our own calls into the game; the post-hooks below tell them from anyone else's. Each is an answer of yours:
-- what the page was saying is over, whatever page comes of it.
local function Mine(fn, ...)
	if s.open and s.talkAt then Shy.Voice.Hush(s.talkAt, s.said) end
	s.mine, s.busy = true, GetTime()
	local ok, err = pcall(fn, ...)
	s.mine = false
	if not ok then geterrorhandler()(err) end
end

local function Busy()
	return s.busy ~= nil and GetTime() - s.busy < PACE.answer
end

-- Motion: tweens run on one frame's OnUpdate, which is cleared the moment none is left.

local tweens = {}
local animator = CreateFrame("Frame")

local function Run(list)
	for _, tween in ipairs(list) do
		tween.fn(1)
		if tween.done then tween.done() end
	end
end

local Step = Shy.Clocked("talk: pieces moving", function(_, dt)
	local over
	for key, tween in pairs(tweens) do
		tween.t = tween.t + dt
		if tween.t >= tween.dur then
			tweens[key] = nil
			over = over or {}
			over[#over + 1] = tween
		else
			tween.fn(tween.t / tween.dur)
		end
	end
	if over then Run(over) end
	if not next(tweens) then animator:SetScript("OnUpdate", nil) end
end)

local function Tween(key, dur, fn, done)
	tweens[key] = { t = 0, dur = dur, fn = fn, done = done }
	fn(0)
	animator:SetScript("OnUpdate", Step)
end

-- Finishes one tween, or every one: what a key or a click does to anything still moving.
local function Settle(key)
	local over = {}
	for k, tween in pairs(tweens) do
		if not key or k == key then
			tweens[k] = nil
			over[#over + 1] = tween
		end
	end
	Run(over)
	if not next(tweens) then animator:SetScript("OnUpdate", nil) end
end

-- Pieces

local function Art(parent, file, layer, sub, color, alpha)
	local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
	UI.Mipped(t, MEDIA .. file)
	if color then UI.Tint(t, color, alpha or 1) end
	return t
end

local function Light(parent, file, layer, sub, color)
	local t = Art(parent, file, layer or "OVERLAY", sub, color or Theme.Accent)
	t:SetBlendMode("ADD")
	return t
end

-- A flat color that runs out to the right (or down): kept in step with the theme by Repaint.
local washes = {}

local function PaintWash(t, def)
	local c = def.color
	local r, g, b
	if type(c) == "function" then r, g, b = c() else r, g, b = c[1], c[2], c[3] end
	t:SetGradient(def.vertical and "VERTICAL" or "HORIZONTAL", CreateColor(r, g, b, def.alpha), CreateColor(r, g, b, 0))
end

local function Wash(parent, layer, sub, color, alpha, vertical)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
	t:SetColorTexture(1, 1, 1, 1)
	washes[t] = { color = color, alpha = alpha, vertical = vertical }
	PaintWash(t, washes[t])
	return t
end

local function Repaint()
	for t, def in pairs(washes) do PaintWash(t, def) end
	for k in pairs(ui.keyed) do
		if k.state then k:Look(k.state) end
	end
end

-- One of the dialog's sliced pieces over the whole of its frame: a keyed piece's face and edge.
local function Sliced(parent, file, layer, color, sub, alpha)
	local t = Art(parent, file, layer, sub, color, alpha)
	t:SetTextureSliceMargins(SLICE, SLICE, SLICE, SLICE)
	t:SetAllPoints()
	return t
end

-- What every keyed piece (a key, a button) is made of: the family's (UI.Keyed), with the accent as light
-- along its top when it is Space's or the primary.
local Keyed = UI.Keyed

-- (Its words wear the text effect, as the kit's do: they stand on the look's own housings.)
local function Shadowed(fs)
	return Shy.Theme.Wear(fs)
end

-- A string centred on its capitals: its measured line box, moved by the share of its height the face on screen
-- stands its capitals off the line's middle (Theme.FontInk, from the face's own measures).
local function Centre(fs, frame)
	local tall = fs:GetStringHeight()
	if issecretvalue(tall) or not tall then tall = 0 end
	local _, size = fs:GetFont()
	if issecretvalue(size) or type(size) ~= "number" then size = nil end
	fs:ClearAllPoints()
	fs:SetPoint("CENTER", frame, "CENTER", 0, tall * Shy.Theme.FontInk(size))
end

-- A key: a keyed piece holding its digit or word. At rest graphite in a steel edge, the word in the text
-- ink (the dim ink, and fainter, on a faint row); "over" (its row under the mouse) the hot edge and the
-- head ink; "lit" (chosen, or Space's, which always stands lit) a face in the accent (Look), the hot edge
-- and light along its top.
-- Crisp pixel-snapped 1px outer perimeter + keycap base shadow and inner bevel, so small 18px caps never lose
-- their bottom border to sub-pixel filtering against bright fills or light parchment.
local function FrameKeycap(f)
	local function Bar(layer, sub)
		local t = f:CreateTexture(nil, layer, nil, sub)
		t:SetColorTexture(1, 1, 1, 1)
		t:SetSnapToPixelGrid(true)
		t:SetTexelSnappingBias(0)
		return t
	end
	f.drop = f:CreateTexture(nil, "BACKGROUND", nil, -3)
	f.drop:SetColorTexture(1, 1, 1, 1)
	f.drop:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.34))
	f.drop:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 1, 0)
	f.drop:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", -1, 0)
	f.drop:SetHeight(2)

	f.bevelTop = Bar("ARTWORK", 1)
	f.bevelTop:SetPoint("TOPLEFT", 1, -1)
	f.bevelTop:SetPoint("TOPRIGHT", -1, -1)
	f.bevelTop:SetHeight(1)

	f.bevelBot = Bar("ARTWORK", 1)
	f.bevelBot:SetPoint("BOTTOMLEFT", 1, 1)
	f.bevelBot:SetPoint("BOTTOMRIGHT", -1, 1)
	f.bevelBot:SetHeight(1)

	f.rimBars = {
		Bar("OVERLAY", 2),
		Bar("OVERLAY", 2),
		Bar("OVERLAY", 2),
		Bar("OVERLAY", 2),
	}
	f.rimBars[1]:SetPoint("TOPLEFT", 0, 0)
	f.rimBars[1]:SetPoint("TOPRIGHT", 0, 0)
	f.rimBars[1]:SetHeight(1)
	f.rimBars[2]:SetPoint("BOTTOMLEFT", 0, 0)
	f.rimBars[2]:SetPoint("BOTTOMRIGHT", 0, 0)
	f.rimBars[2]:SetHeight(1)
	f.rimBars[3]:SetPoint("TOPLEFT", 0, -1)
	f.rimBars[3]:SetPoint("BOTTOMLEFT", 0, 1)
	f.rimBars[3]:SetWidth(1)
	f.rimBars[4]:SetPoint("TOPRIGHT", 0, -1)
	f.rimBars[4]:SetPoint("BOTTOMRIGHT", 0, 1)
	f.rimBars[4]:SetWidth(1)

	f.light:ClearAllPoints()
	f.light:SetPoint("TOPLEFT", 2, -1)
	f.light:SetPoint("TOPRIGHT", -2, -1)
	f.light:SetHeight(6)
end

local function PaintKeycapRim(f, lit, over)
	local rimA = lit and 0.72 or (over and 0.62 or 0.52)
	for i = 1, 4 do f.rimBars[i]:SetVertexColor(0.06, 0.04, 0.03, rimA) end
	f.bevelTop:SetVertexColor(1, 1, 1, lit and 0.36 or (over and 0.18 or 0.10))
	f.bevelBot:SetVertexColor(0, 0, 0, lit and 0.26 or 0.20)
end

local function Key(parent, word, wide)
	local k = CreateFrame("Frame", nil, parent)
	k:SetSize(wide or KEY.w, KEY.h)
	Keyed(k, UI.KEY_WELL)
	k.fill:ClearAllPoints()
	k.fill:SetPoint("TOPLEFT", 1, -1)
	k.fill:SetPoint("BOTTOMRIGHT", -1, 1)
	FrameKeycap(k)
	k.text = Shadowed(k:CreateFontString(nil, "OVERLAY"))
	UI.TitleFace(k.text, KEY.font)
	UI.Ink(k.text, C.text)
	function k:Set(text)
		self.text:SetText(text)
		Centre(self.text, self)
	end
	-- As wide as its word and a little room.
	function k:Fit()
		local wide = self.text:GetStringWidth()
		if issecretvalue(wide) or not wide then wide = 30 end
		self:SetWidth(math.floor(wide + (self.pad or KEY.pad) + 0.5))
	end
	-- Painted as the buttons are, so a cap reads as one of them in every look (a look's corner marks crowd a cap
	-- this small): lit, the primary button's make and its very face, the accent itself (a gradient's color where it
	-- stands), so its word takes the same ink as the button's: on a mid tone like rose, where white and black read
	-- about alike, a face of its own could tip the other way. Dressed again as the theme changes (Repaint), so a new accent decides again.
	function k:Look(state)
		self.state = state
		local lit, over = state == "lit", state == "over"
		self.face = (lit and Theme.Accent) or (over and C.bgHot) or C.bg
		UI.Tint(self.fill, self.face, (lit and 1) or 0.94)
		UI.Tint(self.edge, (lit or over) and C.hot or Theme.skin.metal)
		PaintKeycapRim(self, lit, over)
		self.light:SetAlpha(lit and 0.7 or 0)
		-- Its word in the ink and shadow its face asks for, where it stands (UI.FaceInk).
		UI.FaceInk(self.text, self, self.face, ((lit or over) and C.head) or (self.faint and C.dim) or C.text)
	end
	-- Its size: a row's cap, or beside the buttons as tall as they are, its word at theirs.
	function k:Size(tall, font, pad)
		self:SetHeight(tall)
		UI.TitleFace(self.text, font)
		self.pad = pad
		self:Fit()
		Centre(self.text, self)
	end
	-- On a faint row (a quest not yet yours to take), the key fades with its words.
	function k:Faint(faint)
		self.faint = faint == true
		self:SetAlpha(faint and 0.55 or 1)
	end
	ui.keyed[k] = true
	k:Set(word)
	return k
end

-- The game's tooltip over the quiet screen: outside the quest window in window mode (so neither the tooltip nor its
-- equipped comparison covers the quest text or reward choices), or beside the slot on the stage.
local function TipOn(self)
	if not self.tip then return end
	if W.TipAt then W.TipAt(self, self.compare) else GameTooltip:SetOwner(self.cell or self, "ANCHOR_RIGHT") end
	self.tip(GameTooltip)
	GameTooltip:Show()
	I.Solid(GameTooltip)
	self.peeking = true
end

local function TipOff(self)
	if not self.peeking then return end
	self.peeking = false
	GameTooltip:Hide()
end

local Arrive   -- the answers come in

local function Pressed(button, fn)
	button:SetScript("OnClick", function(self)
		if self.off or Busy() then return end
		fn(self)
	end)
end

-- A row's or a pick's two states, each its own channel. Under the mouse it is quiet: a faint wash of the
-- accent, the key's edge in the hot shade and its word brighter, a pick's slot rim in the hot shade.
-- Chosen (a pick), or the answer given (a row): the accent's wash with light along its foot, the key lit
-- and a pick's slot rim in the accent. Chosen wins. Space's cap on the lead row always stands lit. now: no
-- fade (a page laid out, a frame hidden).
local function State(frame, now)
	local on = frame.on == true
	local over = frame.over == true and not on
	local toOn, toOver = on and 1 or 0, over and 1 or 0
	if now then
		Settle(frame)
		frame.glow:SetAlpha(toOn)
		frame.hover:SetAlpha(toOver)
	else
		local fromOn, fromOver = frame.glow:GetAlpha(), frame.hover:GetAlpha()
		Tween(frame, 0.12, function(k)
			local e = Ease(k)
			frame.glow:SetAlpha(fromOn + (toOn - fromOn) * e)
			frame.hover:SetAlpha(fromOver + (toOver - fromOver) * e)
		end)
	end
	if frame.key then frame.key:Look((on and "lit") or (frame.over and "over") or "idle") end
	if frame.cap then frame.cap:Look("lit") end
	if frame.mark and frame.markGlow then
		local onPaper = s.make == "window" and W.lightPaper == true
		local lit = (on or frame.over) and frame.markGlowFile ~= nil and frame.mark:IsShown()
		frame.markGlow:SetShown(lit)
		if lit then
			UI.Tint(frame.markGlow, onPaper and W.PAPER_HOVER or C.hot, onPaper and 0.65 or 0.75)
		end
	end
	if frame.glyph then
		local onPaper = s.make == "window" and W.lightPaper == true
		if frame.pictured then
			UI.Tint(frame.glyph, INK.white, 1)
			if frame.glyphGlow then
				local lit = (on or frame.over) and frame.glyphGlowFile ~= nil and frame.glyph:IsShown()
				frame.glyphGlow:SetShown(lit)
				if lit then
					UI.Tint(frame.glyphGlow, onPaper and W.PAPER_HOVER or C.hot, onPaper and 0.65 or 0.75)
				end
			end
		else
			if frame.glyphGlow then frame.glyphGlow:Hide() end
			local idle = onPaper and W.PAPER_GLYPH or C.dim
			local hot = onPaper and W.PAPER_HOT or C.hot
			UI.Tint(frame.glyph, (on or frame.over) and hot or idle)
		end
	end
	if frame.plate then
		local inWin = s.make == "window"
		local onPaper = inWin and W.lightPaper == true
		frame.plate:SetShown(inWin)
		frame.plateEdge:SetShown(inWin)
		if frame.plateDrop then frame.plateDrop:SetShown(onPaper) end
		if frame.plateSheen then frame.plateSheen:SetShown(inWin) end
		if frame.plateBevelTop then frame.plateBevelTop:SetShown(inWin) end
		if frame.plateBevelBot then frame.plateBevelBot:SetShown(inWin) end
		if frame.plateLight then frame.plateLight:SetShown(inWin and on) end
		if frame.plateRim then
			for i = 1, 4 do frame.plateRim[i]:SetShown(inWin) end
		end
		if frame.chosen then
			local showChosen = inWin and frame.pick == true and on
			frame.chosen:SetShown(showChosen)
			if showChosen then UI.Tint(frame.chosen, Theme.light) end
		end
		if inWin then
			if onPaper then
				frame.plate:SetColorTexture(
					on and 0.14 or (over and 0.13 or 0.11),
					on and 0.10 or (over and 0.09 or 0.08),
					on and 0.07 or (over and 0.065 or 0.06),
					on and 0.95 or (over and 0.92 or 0.89))
			else
				frame.plate:SetColorTexture(
					on and 0.08 or (over and 0.07 or 0.04),
					on and 0.08 or (over and 0.07 or 0.04),
					on and 0.11 or (over and 0.09 or 0.06),
					on and 0.72 or (over and 0.62 or 0.50))
			end
			local tone = frame.tone
			local ar, ag, ab = Theme.Accent()
			if frame.plateSheen then
				if on then
					Shy.Gradient(frame.plateSheen, "HORIZONTAL", ar, ag, ab, 0.28, ar, ag, ab, 0.04)
				elseif over then
					Shy.Gradient(frame.plateSheen, "HORIZONTAL", C.hot[1], C.hot[2], C.hot[3], 0.16, C.hot[1], C.hot[2], C.hot[3], 0.02)
				elseif tone then
					Shy.Gradient(frame.plateSheen, "HORIZONTAL", tone[1], tone[2], tone[3], 0.12, tone[1], tone[2], tone[3], 0)
				else
					Shy.Gradient(frame.plateSheen, "HORIZONTAL", 1, 0.95, 0.86, 0.03, 1, 0.95, 0.86, 0)
				end
			end
			if frame.plateBevelTop then
				frame.plateBevelTop:SetColorTexture(1, 0.96, 0.88, on and 0.26 or (over and 0.15 or 0.08))
				frame.plateBevelBot:SetColorTexture(0, 0, 0, on and 0.42 or 0.32)
			end
			if on then
				UI.Paint(frame.plateEdge, Theme.Accent, 0.96)
			elseif over then
				UI.Paint(frame.plateEdge, C.hot, 0.88)
			elseif tone then
				frame.plateEdge:SetColorTexture(tone[1], tone[2], tone[3], 0.68)
			elseif onPaper then
				frame.plateEdge:SetColorTexture(0.44, 0.33, 0.21, 0.50)
			else
				frame.plateEdge:SetColorTexture(0.32, 0.34, 0.40, 0.45)
			end
			if frame.plateRim then
				local rr, rg, rb, ra
				if on then
					rr, rg, rb, ra = ar * 0.72 + C.hot[1] * 0.28, ag * 0.72 + C.hot[2] * 0.28, ab * 0.72 + C.hot[3] * 0.28, 0.96
				elseif over then
					rr, rg, rb, ra = C.hot[1], C.hot[2], C.hot[3], 0.84
				else
					local br, bg, bb = onPaper and 0.44 or 0.30, onPaper and 0.33 or 0.32, onPaper and 0.21 or 0.38
					if tone then
						rr, rg, rb = br * 0.62 + tone[1] * 0.38, bg * 0.62 + tone[2] * 0.38, bb * 0.62 + tone[3] * 0.38
						ra = onPaper and 0.78 or 0.64
					else
						rr, rg, rb, ra = br, bg, bb, onPaper and 0.68 or 0.52
					end
				end
				for i = 1, 4 do frame.plateRim[i]:SetColorTexture(rr, rg, rb, ra) end
			end
			if frame.Indent then frame:Indent() end
		end
	end
	if frame.rimOver then
		frame.rimOver:SetShown(over)
	end
	if frame.rimOn then
		frame.rimOn:SetShown(on)
	end
end

local function Over(frame, on)
	frame.over = on
	State(frame)
end

local function Watched(frame)
	frame:HookScript("OnEnter", function(self) Over(self, true) end)
	frame:HookScript("OnLeave", function(self) Over(self, false) end)
	frame:HookScript("OnHide", function(self)
		self.over = false
		State(self, true)
	end)
end

-- A row's two washes of the accent, fading to the right: a full one with light along its foot (chosen),
-- and a faint one (under the mouse), across the frame's width. pad: how far they reach over and under the row.
local function Washes(frame, pad)
	local function Layer()
		local f = CreateFrame("Frame", nil, frame)
		f:SetPoint("TOPLEFT", -10, pad)
		f:SetPoint("BOTTOMRIGHT", 0, -pad)
		f:SetFrameLevel(frame:GetFrameLevel())
		f:SetAlpha(0)
		return f
	end
	local glow = Layer()
	local glowWash = Wash(glow, "BACKGROUND", 0, Theme.Accent, 0.22)
	glowWash:SetAllPoints()
	local foot = Light(glow, "HoverLight", "BORDER", 0, Theme.light)
	foot:SetPoint("BOTTOMLEFT", 2, -6)
	foot:SetPoint("BOTTOMRIGHT", -40, -6)
	foot:SetHeight(9)
	foot:SetAlpha(0.9)
	local hover = Layer()
	local hoverWash = Wash(hover, "BACKGROUND", 0, Theme.Accent, 0.09)
	hoverWash:SetAllPoints()
	frame.glow, frame.hover = glow, hover
	frame.glowWash, frame.glowFoot, frame.hoverWash = glowWash, foot, hoverWash
end

-- A key in a row or a pick: a click on it is the row's. (No hover of its own: a number on a row says what it does.)
local function OwnKey(owner)
	local k = Key(owner, "")
	k.owned = true
	UI.PadSkip(k, true)   -- (the gamepad stops on the row itself, not its key)
	k:SetScript("OnEnter", function() Over(owner, true) end)
	k:SetScript("OnLeave", function() Over(owner, false) end)
	k:SetScript("OnMouseUp", function(self, button)
		if button == "LeftButton" and self:IsMouseOver() then owner:Click() end
	end)
	return k
end

-- Mouse on a row or a pick, and its keys.
local function Touchable(frame, on)
	frame:EnableMouse(on)
	if frame.key and frame.key.owned then frame.key:EnableMouse(on) end
	if frame.cap then frame.cap:EnableMouse(on) end
end

-- A button: a keyed piece at a word's size, graphite in a steel edge; the primary one in the accent's deep
-- shade, its edge in the hot shade and light along its top. Under the mouse the edge goes hot, the words
-- brighter and a wash of the accent comes over the face. Its hover says what it does, and its key when
-- Space gives it.
local function NewButton(parent, index)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(110, BUTTON_H)
	Keyed(b)
	b.fill:ClearAllPoints()
	b.fill:SetPoint("TOPLEFT", 1, -1)
	b.fill:SetPoint("BOTTOMRIGHT", -1, 1)
	FrameKeycap(b)
	b.glow = Sliced(b, "TalkFace", "ARTWORK", Theme.Accent, 1)
	b.glow:ClearAllPoints()
	b.glow:SetPoint("TOPLEFT", 1, -1)
	b.glow:SetPoint("BOTTOMRIGHT", -1, 1)
	b.glow:SetAlpha(0)
	b.text = Shadowed(b:CreateFontString(nil, "OVERLAY"))
	UI.TitleFace(b.text, UI.TYPE.label)
	Centre(b.text, b)
	b.index = index
	b:SetScript("OnEnter", function(self)
		if self.off then return end
		Tween(self, 0.12, function(k) self.glow:SetAlpha(0.14 * Ease(k)) end)
		UI.Tint(self.edge, C.hot)
		if not self.primary then UI.FaceInk(self.text, self, self.face, C.head) end
	end)
	b:SetScript("OnLeave", function(self)
		local from = self.glow:GetAlpha()
		Tween(self, 0.12, function(k) self.glow:SetAlpha(from * (1 - Ease(k))) end)
		UI.Tint(self.edge, self.primary and C.hot or Theme.skin.metal)
		UI.FaceInk(self.text, self, self.face, self.primary and C.head or C.text)
	end)
	Pressed(b, function(self)
		PlaySound(SOUNDKIT.IG_QUEST_LIST_SELECT)
		self.act()
	end)
	-- Its hover only where it says what can't be seen: why it waits, or that it asks first.
	UI.Help(b, function(self)
		if not (self.off or self.explain) then return nil end
		return self.text:GetText() .. (ui.space == self and " (Space)" or "")
	end, function(self) return self.say end)
	return b
end

-- Where an answer stands; while arriving it is lifted a little and faded.
local function Place(frame, lift)
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", ui.body, "TOPLEFT", frame.ax, -(frame.ay + (lift or 0)))
end

-- One of the answers: unseen, and not under the mouse, until they come in.
local function Arriving(frame, mouse)
	ui.arrivals[#ui.arrivals + 1] = frame
	frame:SetAlpha(s.arrived and (frame.dim or 1) or 0)
	frame.mouse = mouse
	if mouse then Touchable(frame, s.arrived) end
end

local function Stand(frame, x, y, mouse)
	frame.ax, frame.ay = x, y
	Place(frame)
	frame:Show()
	Arriving(frame, mouse)
end

-- The foot's buttons; the first is the page's answer. Space gives it once the words are read, or, where
-- it can't be given (off, or never Space's), the second if that one takes Space (Goodbye): pressed
-- enough, Space always ends the talk.
local function Buttons(first, second)
	local any, x = false, 0
	ui.space = nil
	for i, def in ipairs({ first or false, second or false }) do
		local b = ui.buttons[i]
		b:SetShown(def ~= false)
		if def then
			any = true
			UI.TitleFace(b.text, s.make == "window" and WIN.word or UI.TYPE.label)
			b:SetHeight(s.make == "window" and WIN.key or BUTTON_H)
			b.text:SetText(def.text)
			b.act, b.off, b.explain = def.act, def.off == true, def.explain == true
			b.space = def.space == true and not b.off and ui.space == nil and (i == 1 or not s.lead)
			if b.space then ui.space = b end
			b.say = b.off and def.wait or def.say
			b.dim = b.off and 0.45 or 1
			b.primary = i == 1
			local wide = b.text:GetStringWidth()
			if issecretvalue(wide) then wide = 60 end
			-- Its width, and the least it may give way to in a narrow window (W.Foot): its words and a little room.
			b.full, b.least = max(110, wide + 34), math.ceil(wide + 24)
			b:SetWidth(b.full)
			Centre(b.text, b)
			b.face = b.primary and Theme.Accent or C.bg
			UI.Tint(b.fill, b.face, b.primary and 1 or 0.94)
			UI.Tint(b.edge, b.primary and C.hot or Theme.skin.metal)
			PaintKeycapRim(b, b.primary, false)
			b.light:SetAlpha(b.primary and 0.7 or 0)
			if s.make == "window" then
				-- In the window's foot, laid there by W.Foot; they come in with the answers.
				b.ax = nil
				b:Show()
				Arriving(b, true)
			else
				Stand(b, x, ui.y, true)
			end
			-- Its word in the ink and shadow its face asks for, once it stands where it will (UI.FaceInk).
			UI.FaceInk(b.text, b, b.face, b.primary and C.head or C.text)
			x = x + b:GetWidth() + 10
		end
	end
	if any and s.make ~= "window" then ui.y = ui.y + BUTTON_H end
	return any
end

-- A caption in small capitals on the stage; in the window, a native quest section heading on the parchment (with an
-- optional concise right-hand tag and rule so section prompts never need verbose full-length paragraphs).
local function Caption(text, native, tag, tagLit)
	s.caps = s.caps + 1
	local fs = ui.caps[s.caps]
	if not fs then
		fs = Shadowed(ui.body:CreateFontString(nil, "OVERLAY"))
		fs:SetJustifyH("LEFT")
		ui.caps[s.caps] = fs
	end
	ui.capTags = ui.capTags or {}
	ui.capRules = ui.capRules or {}
	local right = ui.capTags[s.caps]
	local rule = ui.capRules[s.caps]
	if s.make == "window" then
		if native == false then
			-- Sub-section divider inside Rewards ("ALSO GRANTED").
			fs:SetFontObject(UI.TitleFont(UI.TYPE.small))
			W.Ink(fs, W.dimInk)
			fs:SetText(text)
			if right then right:Hide() end
			if not rule then
				rule = W.Snap(ui.body:CreateTexture(nil, "ARTWORK"))
				rule:SetHeight(1)
				ui.capRules[s.caps] = rule
			end
			rule:ClearAllPoints()
			rule:SetPoint("LEFT", fs, "RIGHT", 8, 0)
			rule:SetPoint("RIGHT", ui.body, "TOPRIGHT", 0, -(ui.y + 7))
			if W.lightPaper then
				rule:SetColorTexture(0.20, 0.13, 0.06, 0.16)
			else
				UI.Paint(rule, C.border, UI.RULE.line)
			end
			rule:Show()
			Arriving(rule)
			Stand(fs, 0, ui.y)
			ui.y = ui.y + 18
			return
		end
		fs:SetFontObject(UI.NameFont(UI.TYPE.heading))
		W.Ink(fs, W.titleInk or W.textInk)
		fs:SetText(native or text)
		Stand(fs, 0, ui.y)
		if tag and tag ~= "" then
			if not right then
				right = Shadowed(ui.body:CreateFontString(nil, "OVERLAY"))
				right:SetJustifyH("RIGHT")
				right:SetWordWrap(false)
				ui.capTags[s.caps] = right
			end
			UI.TitleFace(right, UI.TYPE.small)
			W.Ink(right, tagLit and (W.lightPaper and W.PAPER_HOT or C.alert) or W.dimInk)
			right:SetText(tag)
			right.ax = nil
			right:ClearAllPoints()
			right:SetPoint("BOTTOMRIGHT", ui.body, "TOPRIGHT", 0, -(ui.y + 16))
			right:Show()
			Arriving(right)
		elseif right then
			right:Hide()
		end
		if rule then rule:Hide() end
		ui.y = ui.y + 24
	else
		if right then right:Hide() end
		if rule then rule:Hide() end
		fs:SetFontObject(UI.TextFont(UI.TYPE.small))
		UI.Ink(fs, C.dim)
		fs:SetText(text)
		Stand(fs, 0, ui.y)
		ui.y = ui.y + 16
	end
end

-- The game's words among the answers.
local function Para(text, color, size)
	s.lines = s.lines + 1
	local fs = ui.lines[s.lines]
	if not fs then
		fs = Shadowed(ui.body:CreateFontString(nil, "OVERLAY"))
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(true)
		ui.lines[s.lines] = fs
	end
	fs:SetFontObject(UI.TextFont(math.floor((size and size - W.Smaller() or W.Words()) * I.TextSize() + 0.5)))
	fs:SetSpacing(s.make == "window" and 3 or 2)
	if s.make == "window" then
		W.Ink(fs, color or W.textInk)
	else
		UI.Ink(fs, color or C.text)
	end
	fs:SetWidth(ui.w)
	Say(fs, text)
	Stand(fs, 0, ui.y)
	local tall = fs:GetStringHeight()
	if issecretvalue(tall) then tall = 20 end
	ui.y = ui.y + tall + 8
end

-- A quest with a page of its own (a letter, a notice) closes it with a seal and a signature, as the game's
-- window does (QuestInfo_ShowSeal): the signature in the title face at the left, the seal's own art beside it.
-- The seal is the game's picture, drawn as it is; where the quest has neither, nothing stands.
local SIGN = { h = 78, art = 160, inset = 6 }
local function Seal()
	if QuestTextContrast and QuestTextContrast.IsEnabled and QuestTextContrast.IsEnabled() then return end
	local id = GetQuestID()
	if not id or issecretvalue(id) then return end
	local theme = C_QuestLog.GetQuestDetailsTheme(id)
	if type(theme) ~= "table" or issecretvalue(theme.signature) or issecretvalue(theme.seal) then return end
	local words = theme.signature
	local atlas = theme.seal
	local hasWords = type(words) == "string" and words ~= ""
	local hasArt = type(atlas) == "string" and atlas ~= "" and C_Texture.GetAtlasInfo(atlas) ~= nil
	if not (hasWords or hasArt) then return end
	local sign = ui.sign
	if not sign then
		sign = CreateFrame("Frame", nil, ui.body)
		sign:SetSize(ui.w, SIGN.h)
		sign.text = Shadowed(sign:CreateFontString(nil, "OVERLAY"))
		sign.text:SetFontObject(UI.NameFont(UI.TYPE.banner))
		UI.Ink(sign.text, C.head)
		sign.text:SetPoint("LEFT", 0, -10)
		sign.text:SetWidth(SIGN.art - 12)
		sign.text:SetJustifyH("LEFT")
		sign.text:SetMaxLines(2)
		sign.art = sign:CreateTexture(nil, "ARTWORK")
		sign.art:SetPoint("TOPLEFT", SIGN.art, -SIGN.inset)
		ui.sign = sign
	end
	sign:SetWidth(ui.w)
	sign.text:SetText(hasWords and words or "")
	if s.make == "window" then W.Ink(sign.text, W.titleInk or W.textInk) else UI.Ink(sign.text, C.head) end
	sign.art:SetShown(hasArt)
	if hasArt then sign.art:SetAtlas(atlas, true) end
	ui.y = ui.y + 4
	Stand(sign, 0, ui.y)
	ui.y = ui.y + SIGN.h
end

-- An objective: its words, and how far along at the right (stripping any inline x/y count so it is never said twice).
local function Goal(text, have, need, done)
	s.goals = s.goals + 1
	local goal = ui.goals[s.goals]
	if not goal then
		goal = CreateFrame("Frame", nil, ui.body)
		goal:SetSize(ui.w, 20)
		goal.text = Shadowed(goal:CreateFontString(nil, "OVERLAY"))
		goal.text:SetFontObject(UI.TextFont(UI.TYPE.title))
		UI.Ink(goal.text, C.text)
		goal.text:SetPoint("TOPLEFT", 0, -2)
		goal.text:SetJustifyH("LEFT")
		goal.text:SetWordWrap(true)
		goal.text:SetMaxLines(2)
		goal.count = Shadowed(goal:CreateFontString(nil, "OVERLAY"))
		goal.count:SetFontObject(UI.TextFont(UI.TYPE.title))
		UI.Ink(goal.count, C.dim)
		goal.count:SetPoint("TOPLEFT", goal.text, "TOPRIGHT", 12, 0)
		ui.goals[s.goals] = goal
	end
	local hasCount = issecretvalue(have) or issecretvalue(need) or (need and need > 0)
	if hasCount and Readable(text) then
		local stripped = text:gsub("^%s*%d+%s*/%s*%d+%s+", ""):gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
		if stripped ~= "" then text = stripped end
	end
	goal.text:SetFontObject(UI.TextFont(s.make == "window" and WIN.text or UI.TYPE.title))
	goal.count:SetFontObject(UI.TextFont(s.make == "window" and WIN.text or UI.TYPE.title))
	local complete = Yes(done) or (not issecretvalue(have) and not issecretvalue(need) and need and need > 0 and (have or 0) >= need)
	if s.make == "window" then
		W.Ink(goal.text, W.textInk)
		W.Ink(goal.count, complete and C.good or W.dimInk)
	else
		UI.Ink(goal.text, C.text)
		UI.Ink(goal.count, complete and C.good or C.dim)
	end
	Say(goal.text, text)
	-- The words hug their count; one too long for the column (its count kept at the right) wraps to a second line.
	goal.text:SetWidth(0)
	local wide = goal.text:GetStringWidth()
	if issecretvalue(wide) or not wide then wide = 0 end
	goal:SetWidth(ui.w)
	local room = ui.w - 70
	if wide > room then goal.text:SetWidth(room) end
	if issecretvalue(have) or issecretvalue(need) then
		goal.count:SetText(("%s/%s"):format(have, need))
	elseif need and need > 0 then
		goal.count:SetText(("%d/%d"):format(have or 0, need))
	else
		goal.count:SetText("")
	end
	local tall = goal.text:GetStringHeight()
	if issecretvalue(tall) or not tall or tall < 16 then tall = 16 end
	goal:SetHeight(max(20, tall + 4))
	Stand(goal, 0, ui.y)
	ui.y = ui.y + goal:GetHeight()
end

-- What the game lists for a quest, when it does (a quest already yours).
local function Goals()
	local list = C_QuestLog.GetQuestObjectives(GetQuestID())
	if not list then return false end
	local any = false
	for _, goal in ipairs(list) do
		if issecretvalue(goal.text) or (goal.text and goal.text ~= "") then
			any = true
			Goal(goal.text, goal.numFulfilled, goal.numRequired, goal.finished)
		end
	end
	return any
end

-- A row: a key, a mark, the words, and on the lead row Space's cap at its right end. mark: "!" offered,
-- "?" ready, "-" in progress, "talk" an option (with the glyph of what it opens, by the game's icon).
local function Row(def)
	s.rows = s.rows + 1
	local i = s.rows
	local row = ui.rows[i]
	if not row then
		row = CreateFrame("Button", nil, ui.body)
		Washes(row, 2)
		row.key = OwnKey(row)
		row.key:SetPoint("LEFT", 0, 0)
		row.cap = OwnKey(row)
		row.cap:Set("Space")
		row.cap:Fit()
		row.cap:SetPoint("RIGHT", -2, 0)
		row.cap:Look("lit")
		row.markGlow = row:CreateTexture(nil, "ARTWORK", nil, 2)
		row.markGlow:Hide()
		row.mark = row:CreateTexture(nil, "OVERLAY")
		row.mark:SetSize(17, 17)
		row.mark:SetPoint("CENTER", row, "LEFT", KEY.mark, 0)
		row.markGlow:SetPoint("CENTER", row.mark, "CENTER", 0, 0)
		row.glyphGlow = row:CreateTexture(nil, "ARTWORK", nil, 2)
		row.glyphGlow:Hide()
		row.glyph = row:CreateTexture(nil, "OVERLAY")
		row.glyph:SetSize(16, 16)
		row.glyph:SetPoint("CENTER", row, "LEFT", KEY.mark, 0)
		row.glyphGlow:SetPoint("CENTER", row.glyph, "CENTER", 0, 0)
		row.label = Shadowed(row:CreateFontString(nil, "OVERLAY"))
		row.label:SetFontObject(UI.TextFont(UI.TYPE.card))
		row.label:SetPoint("LEFT", KEY.mark + 13, -0.6)
		row.label:SetWidth(ui.w - KEY.mark - 17)
		row.label:SetJustifyH("LEFT")
		row.label:SetWordWrap(true)
		row.label:SetMaxLines(2)
		-- Why a line is asked for (an addon's words), at the row's right end, in a subtle recessed well chip when noted.
		row.whyBg = row:CreateTexture(nil, "BACKGROUND", nil, 2)
		row.whyBg:SetColorTexture(0, 0, 0, 0.12)
		row.whyBg:Hide()
		row.whyTop = row:CreateTexture(nil, "BORDER", nil, 1)
		row.whyTop:SetSnapToPixelGrid(true)
		row.whyTop:SetTexelSnappingBias(0)
		row.whyTop:SetPoint("TOPLEFT", row.whyBg, "TOPLEFT", 0, 0)
		row.whyTop:SetPoint("TOPRIGHT", row.whyBg, "TOPRIGHT", 0, 0)
		row.whyTop:SetHeight(1)
		row.whyTop:Hide()
		row.whyBot = row:CreateTexture(nil, "BORDER", nil, 1)
		row.whyBot:SetSnapToPixelGrid(true)
		row.whyBot:SetTexelSnappingBias(0)
		row.whyBot:SetPoint("BOTTOMLEFT", row.whyBg, "BOTTOMLEFT", 0, 0)
		row.whyBot:SetPoint("BOTTOMRIGHT", row.whyBg, "BOTTOMRIGHT", 0, 0)
		row.whyBot:SetHeight(1)
		row.whyBot:Hide()
		row.why = Shadowed(row:CreateFontString(nil, "OVERLAY"))
		row.why:SetFontObject(UI.TextFont(UI.TYPE.body))
		row.why:SetJustifyH("RIGHT")
		-- A quest an addon wouldn't have you take (Talk.Note): a skip glyph with a crisp drop shadow before its words.
		local skip = UI.MenuGlyph("skip")[1]
		row.offShadow = row:CreateTexture(nil, "ARTWORK", nil, 2)
		row.offShadow:SetSize(11, 11)
		UI.Mipped(row.offShadow, skip[1])
		row.offShadow:SetTexCoord(unpack(skip.coords))
		row.offShadow:Hide()
		row.offGlyph = row:CreateTexture(nil, "OVERLAY")
		row.offGlyph:SetSize(11, 11)
		row.offGlyph:SetPoint("RIGHT", row.why, "LEFT", -5, 0)
		row.offShadow:SetPoint("CENTER", row.offGlyph, "CENTER", 1, -1)
		UI.Mipped(row.offGlyph, skip[1])
		row.offGlyph:SetTexCoord(unpack(skip.coords))
		-- Subtle warm highlight strip across the primary lead row (connecting key 1 to Space).
		row.leadBand = Wash(row, "BACKGROUND", 0, INK.white, 0.08)
		row.leadBand:SetPoint("TOPLEFT", -4, 1)
		row.leadBand:SetPoint("BOTTOMRIGHT", 2, -1)
		row.leadBand:Hide()
		row.leadLip = row:CreateTexture(nil, "BACKGROUND", nil, 1)
		row.leadLip:SetSnapToPixelGrid(true)
		row.leadLip:SetTexelSnappingBias(0)
		row.leadLip:SetPoint("BOTTOMLEFT", row.leadBand, "BOTTOMLEFT", 0, 0)
		row.leadLip:SetPoint("BOTTOMRIGHT", row.leadBand, "BOTTOMRIGHT", 0, 0)
		row.leadLip:SetHeight(1)
		row.leadLip:Hide()
		-- The hairline under the row, from past its key, fading to the right.
		row.rule = Wash(row, "BACKGROUND", 1, INK.white, 0.10)
		row.rule:SetPoint("BOTTOMLEFT", KEY.w + 8, 0)
		row.rule:SetPoint("BOTTOMRIGHT", 0, 0)
		row.rule:SetHeight(1)
		-- As a place's tile: a card a shade off the page, a lip of light along its top and a groove along its foot,
		-- and the place's mark in its own colors (never tinted with the row's state).
		row.card = row:CreateTexture(nil, "BACKGROUND", nil, -2)
		row.card:SetAllPoints()
		row.card:SetColorTexture(1, 1, 1, 0.045)
		row.lip = row:CreateTexture(nil, "BACKGROUND", nil, -1)
		row.lip:SetColorTexture(1, 1, 1, UI.GROOVE.lip)
		row.lip:SetPoint("TOPLEFT")
		row.lip:SetPoint("TOPRIGHT")
		row.lip:SetHeight(1)
		row.groove = row:CreateTexture(nil, "BACKGROUND", nil, -1)
		row.groove:SetColorTexture(0, 0, 0, 0.55)
		row.groove:SetPoint("BOTTOMLEFT")
		row.groove:SetPoint("BOTTOMRIGHT")
		row.groove:SetHeight(1)
		row.place = row:CreateTexture(nil, "OVERLAY")
		row.place:SetSize(OPTIONS.tile.icon, OPTIONS.tile.icon)
		-- An icon (a trade's, the guild's) is worn round, as the tracking marks are, its square frame trimmed away.
		row.round = row:CreateMaskTexture()
		row.round:SetTexture(OPTIONS.round, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		row.round:SetAllPoints(row.place)
		row.rounded = false
		-- Its pieces stood as a row (its key, its mark, the words) or a directions tile (two across).
		function row:Lay(tile)
			if self.tiled == tile then return end
			self.tiled = tile
			local t = OPTIONS.tile
			local at = tile and (t.inset + t.icon / 2) or KEY.mark
			self.from = at + (tile and (t.icon / 2 + 10) or 13)
			self.keyRoom = tile and (KEY.w + t.inset + 6) or 0
			self.key:ClearAllPoints()
			if tile then self.key:SetPoint("RIGHT", -t.inset, 0) else self.key:SetPoint("LEFT", 0, 0) end
			self.mark:ClearAllPoints()
			self.mark:SetPoint("CENTER", self, "LEFT", at, 0)
			self.glyph:ClearAllPoints()
			self.glyph:SetPoint("CENTER", self, "LEFT", at, 0)
			self.place:ClearAllPoints()
			self.place:SetPoint("CENTER", self, "LEFT", at, 0)
			self.label:ClearAllPoints()
			self.label:SetPoint("LEFT", self.from, -0.6)
			for _, piece in ipairs({ self.card, self.lip, self.groove }) do piece:SetShown(tile) end
			for _, layer in ipairs({ self.glow, self.hover }) do
				layer:ClearAllPoints()
				if tile then
					layer:SetAllPoints()
				else
					layer:SetPoint("TOPLEFT", -10, 2)
					layer:SetPoint("BOTTOMRIGHT", 0, -2)
				end
			end
		end
		row.tiled = nil
		Watched(row)
		-- The answer given is lit until the game's answer comes (a new page lays the rows out again).
		Pressed(row, function(self)
			PlaySound(SOUNDKIT.IG_QUEST_LIST_SELECT)
			s.toQuest = self.quest
			self.on = true
			State(self)
			local gen = s.gen
			C_Timer.After(PACE.answer, function()
				if s.gen ~= gen or not self.on then return end
				self.on = false
				State(self)
			end)
			self.act()
		end)
		-- A trainer's spell or custom gossip/quest row tooltip: outside the window or beside the row.
		row:HookScript("OnEnter", function(self)
			if not (self.spell or self.tip) then return end
			if W.TipAt then W.TipAt(self, false) else GameTooltip:SetOwner(self, "ANCHOR_RIGHT") end
			if self.tip then
				self.tip(GameTooltip)
			else
				GameTooltip:SetSpellByID(self.spell)
			end
			GameTooltip:Show()
			I.Solid(GameTooltip)
			self.peeking = true
		end)
		row:HookScript("OnLeave", TipOff)
		row:HookScript("OnHide", TipOff)
		ui.rows[i] = row
	end
	-- A place a guard can point you to stands as a tile, two across (def.tile: its column); any other answer is a row.
	-- The last of an odd number of places takes its line's whole width, so no line has an empty half.
	local tile = def.tile ~= nil
	local alone = tile and def.last and def.tile == 0
	local wide = (tile and not alone) and math.floor((ui.w - OPTIONS.tile.gap) / 2) or ui.w
	local lightPaper = s.make == "window" and W.lightPaper == true
	if not tile and def.gap and i > 1 then
		ui.rows[i - 1].groupEnd = true
		ui.rows[i - 1].rule:Hide()
		ui.y = ui.y + def.gap
	end
	row.groupEnd = false
	row:Lay(tile)
	if tile then
		if lightPaper then
			row.card:SetColorTexture(0.16, 0.10, 0.05, 0.11)
			row.lip:SetColorTexture(1, 0.95, 0.85, 0.22)
			row.groove:SetColorTexture(0.14, 0.08, 0.03, 0.28)
		else
			row.card:SetColorTexture(1, 1, 1, 0.045)
			row.lip:SetColorTexture(1, 1, 1, UI.GROOVE.lip)
			row.groove:SetColorTexture(0, 0, 0, 0.55)
		end
	elseif row.lightRule ~= lightPaper then
		row.lightRule = lightPaper
		washes[row.rule].color = lightPaper and W.RULE_INK or INK.white
		washes[row.rule].alpha = lightPaper and 0.18 or 0.10
		PaintWash(row.rule, washes[row.rule])
	end
	if row.lightWash ~= lightPaper then
		row.lightWash = lightPaper
		washes[row.hoverWash].color = lightPaper and W.PAPER_HOVER or Theme.Accent
		washes[row.hoverWash].alpha = lightPaper and 0.18 or 0.09
		PaintWash(row.hoverWash, washes[row.hoverWash])
		washes[row.glowWash].color = lightPaper and W.PAPER_HOVER or Theme.Accent
		washes[row.glowWash].alpha = lightPaper and 0.30 or 0.22
		PaintWash(row.glowWash, washes[row.glowWash])
		row.glowFoot:SetShown(not lightPaper)
	end
	local optKind = def.optKind or OPTIONS.kind[def.icon]
	row.label:SetFontObject(UI.TextFont((tile and 14 or 15) - W.Smaller()))
	row.key:SetShown(i <= 9)
	row.key:Set(tostring(i))
	local talk = def.mark == "talk"
	row.mark:SetShown(not talk)
	if not talk then
		local subject = (def.mark == "?" or def.mark == "-") and "?" or "!"
		Shy.Art.Set(row.mark, subject, 17)
		local glowFile = Shy.Art.Glow(subject)
		row.markGlowFile = glowFile
		if glowFile then
			UI.Mipped(row.markGlow, glowFile)
			row.markGlow:SetTexCoord(0, 1, 0, 1)
			local side = row.mark:GetWidth() / Shy.Art.glow
			row.markGlow:SetSize(side, side)
		end
		if def.mark == "-" or def.faint then
			row.mark:SetDesaturated(true)
			row.mark:SetVertexColor(0.82, 0.82, 0.86, 0.85)
		elseif def.note then
			row.mark:SetDesaturated(false)
			row.mark:SetVertexColor(0.86, 0.76, 0.66, 0.72)
		elseif def.markTint then
			row.mark:SetDesaturated(false)
			row.mark:SetVertexColor(def.markTint[1], def.markTint[2], def.markTint[3], 1)
		else
			row.mark:SetDesaturated(false)
			row.mark:SetVertexColor(1, 1, 1, 1)
		end
	else
		row.markGlowFile = nil
		row.markGlow:Hide()
	end
	-- A known place wears its painted Shy.Art picture (or trade icon); any other line the painted picture of what it opens.
	local marked = tile and def.place
	row.place:SetShown(marked and true or false)
	if marked then
		local artSubject = marked:match("^art:(.+)$")
		local icon = false
		if artSubject and Shy.Art.Set(row.place, artSubject, OPTIONS.tile.icon) then
			UI.Tint(row.place, INK.white, 1)
		else
			row.place:SetTexture(marked)
			UI.Tint(row.place, INK.white, 1)
			icon = marked:find(OPTIONS.icons .. "Icons\\", 1, true) == 1
			row.place:SetTexCoord(icon and 0.08 or 0, icon and 0.92 or 1, icon and 0.08 or 0, icon and 0.92 or 1)
		end
		if icon ~= row.rounded then
			if icon then row.place:AddMaskTexture(row.round) else row.place:RemoveMaskTexture(row.round) end
			row.rounded = icon
		end
	end
	row.glyph:SetShown(talk and not marked)
	if talk and not marked then
		local subject = tile and "go" or OPTIONS.glyph[optKind] or "talk"
		subject = OPTIONS.signAlias[subject] or subject
		if Shy.Art.Set(row.glyph, subject, 17) then
			row.pictured = true
			UI.Tint(row.glyph, INK.white, 1)
			local glowFile = Shy.Art.Glow(subject)
			row.glyphGlowFile = glowFile
			if glowFile then
				UI.Mipped(row.glyphGlow, glowFile)
				row.glyphGlow:SetTexCoord(0, 1, 0, 1)
				local side = row.glyph:GetWidth() / Shy.Art.glow
				row.glyphGlow:SetSize(side, side)
			end
		else
			row.pictured, row.glyphGlowFile = false, nil
			row.glyphGlow:Hide()
			Shy.Hover.Glyph(row.glyph, subject, 15)
		end
	else
		row.glyphGlow:Hide()
	end
	local faint = def.faint or def.mark == "-"
	if s.make == "window" then
		W.Ink(row.label, faint and W.quietInk or W.textInk)
	else
		UI.Ink(row.label, faint and C.quiet or C.text)
	end
	row.key:Faint(faint)
	Say(row.label, def.text)
	row.lead = def.lead == true
	row.cap:SetShown(row.lead and not (s.revealing or s.page < #s.pages))
	local showLead = row.lead and not tile
	row.leadBand:SetShown(showLead)
	row.leadLip:SetShown(showLead)
	if showLead then
		washes[row.leadBand].color = lightPaper and { 1.0, 0.93, 0.75 } or Theme.Accent
		washes[row.leadBand].alpha = lightPaper and 0.24 or 0.08
		PaintWash(row.leadBand, washes[row.leadBand])
		if lightPaper then
			row.leadLip:SetColorTexture(0.24, 0.15, 0.06, 0.20)
		else
			row.leadLip:SetColorTexture(1, 1, 1, 0.08)
		end
	end
	local why = def.why or def.note
	row.why:SetText(why or "")
	row.why:SetShown(why ~= nil)
	if s.make == "window" then
		W.Ink(row.why, W.dimInk)
	else
		UI.Ink(row.why, def.note and C.bad or C.dim, def.note and 0.85 or 1)
	end
	local hasNote = def.note ~= nil
	row.offGlyph:SetShown(hasNote)
	row.offShadow:SetShown(hasNote)
	if hasNote then
		if lightPaper then
			row.offGlyph:SetVertexColor(0.50, 0.26, 0.14, 0.92)
			row.offShadow:SetVertexColor(0.08, 0.04, 0.01, 0.32)
		else
			row.offGlyph:SetVertexColor(0.80, 0.46, 0.40, 0.88)
			row.offShadow:SetVertexColor(0, 0, 0, 0.60)
		end
	end
	row.why:ClearAllPoints()
	if row.lead then row.why:SetPoint("RIGHT", row.cap, "LEFT", -10, 0) else row.why:SetPoint("RIGHT", -8, 0) end
	local whyWide = why and row.why:GetStringWidth() or 0
	if issecretvalue(whyWide) then whyWide = 80 end
	if hasNote then whyWide = whyWide + 16 end
	row.whyBg:SetShown(hasNote and not tile)
	row.whyTop:SetShown(hasNote and not tile)
	row.whyBot:SetShown(hasNote and not tile)
	if hasNote and not tile then
		row.whyBg:ClearAllPoints()
		row.whyBg:SetPoint("RIGHT", row.why, "RIGHT", 6, 0)
		row.whyBg:SetPoint("LEFT", row.offGlyph, "LEFT", -6, 0)
		row.whyBg:SetHeight(18)
		if lightPaper then
			row.whyBg:SetColorTexture(0.16, 0.09, 0.04, 0.11)
			row.whyTop:SetColorTexture(0.12, 0.06, 0.02, 0.18)
			row.whyBot:SetColorTexture(1.0, 0.95, 0.86, 0.24)
		else
			row.whyBg:SetColorTexture(0, 0, 0, 0.28)
			row.whyTop:SetColorTexture(0, 0, 0, 0.45)
			row.whyBot:SetColorTexture(1, 1, 1, 0.07)
		end
	end
	-- (On a tile that leads, its key stands before Space's cap.)
	if tile then
		row.key:ClearAllPoints()
		if row.lead then row.key:SetPoint("RIGHT", row.cap, "LEFT", -6, 0) else row.key:SetPoint("RIGHT", -OPTIONS.tile.inset, 0) end
	end
	row.label:SetWidth(wide - row.from - 4 - row.keyRoom - (row.lead and (row.cap:GetWidth() + 12) or 0) - (why and (whyWide + 12) or 0))
	row.rule:SetShown(not tile)
	row.kind = def.mark
	row.act, row.spell, row.tip, row.off, row.quest = def.act, def.spell, def.tip, def.act == nil, def.mark ~= "talk"
	row.on = false
	State(row, true)
	local tall = row.label:GetStringHeight()
	if issecretvalue(tall) then tall = 18 end
	if tile then
		-- Two to a line: the line goes down after the right one, or after the last.
		local t = OPTIONS.tile
		row:SetSize(wide, max(t.h, tall + 12))
		Stand(row, def.tile * (wide + t.gap), ui.y, true)
		if def.tile == 1 or def.last then ui.y = ui.y + row:GetHeight() + t.gap end
		return
	end
	row:SetSize(ui.w, max(ROW_H, tall + 12))
	Stand(row, 0, ui.y, true)
	ui.y = ui.y + row:GetHeight()
end

local function QualityColor(quality)
	return quality and not issecretvalue(quality) and quality > Enum.ItemQuality.Common
		and ColorManager.GetColorDataForBagItemQuality(quality) or nil
end

-- What ShyGear says of an item, if it is loaded: a word and its color.
local function Verdict(link)
	local gear = Shy.addons.Gear
	if not (link and gear and gear.Judge and gear.MarkFor) then return nil, nil, nil, nil end
	local ok, verdict = pcall(gear.Judge, gear, link)
	if not ok or not verdict then return nil, nil, nil, nil end
	local kind = gear:MarkFor(verdict)
	if kind == "upgrade" then
		local words = gear.Words and gear:Words(verdict) or ""
		if s.make == "window" then
			return words ~= "" and ("Upgrade \194\183 " .. words) or "Upgrade", C.good, kind, verdict
		end
		return "Upgrade" .. (words ~= "" and (": " .. words) or ""), C.good, kind, verdict
	elseif kind == "later" then
		if s.make == "window" and type(verdict.level) == "number" and not issecretvalue(verdict.level) and verdict.level > 0 then
			return ("Equip at level %d"):format(verdict.level), C.alert, kind, verdict
		end
		return "Upgrade later", C.alert, kind, verdict
	end
	return nil, nil, nil, verdict
end

local function Choose(n)
	if n < 1 or n > s.choices then return end
	s.choice, s.suggested, s.why = n, false, nil
	for i = 1, s.tiles do
		local tile = ui.tiles[i]
		tile.on = i == n
		State(tile)
	end
	PlaySound(SOUNDKIT.IG_QUEST_LIST_SELECT)
	Talk.Refresh()
	-- (On a gamepad, a reward chosen: the pad goes on to the page's answer, Complete; B there comes back to it.)
	local go = ui.space or ui.buttons[1]
	if s.make == "window" and W.win and go and go:IsShown() and ui.tiles[n] then UI.PadStep(W.win, go, ui.tiles[n]) end
end

-- The slot's own light over its frame: the hot shade under the mouse, the accent chosen.
local function Rim(tile, color, sub)
	local t = tile.cell:CreateTexture(nil, "OVERLAY", nil, sub)
	tile.slot:Light(t, color)
	t:Hide()
	return t
end

-- An item in the family's slot with its name beside, and ShyGear's word under the name: a reward, or
-- something to bring. Picks (a reward to choose) carry a key, and show what is chosen and what is under
-- the mouse (State). Special Forever/Retail rewards (learned spells/abilities/recipes, bonus skill points,
-- cosmetic/decor/relic items, warband bonuses) wear their own outlines and badges.
local function NewTile(pool, index, pick)
	local tile = CreateFrame("Button", nil, ui.body)
	tile.pick = pick == true
	tile:SetSize(pick and PICK_GAP - 10 or TILE_GAP - 10, pick and PICK_H or TILE_H)
	tile:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	tile.cell = CreateFrame("Frame", nil, tile)
	tile.cell:SetSize(ICON, ICON)
	tile.cell:SetPoint("TOPLEFT", 0, pick and -PICK_IN or 0)
	tile.icon = tile.cell:CreateTexture(nil, "ARTWORK")
	tile.icon:SetAllPoints()
	tile.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	tile.slot = Shy.Slot.New(tile.cell, { icon = tile.icon })
	tile.count = tile.cell:CreateFontString(nil, "OVERLAY")
	tile.slot:Count(tile.count)

	-- Special reward outlines & badges on the icon cell (Blizzard Forever / Retail parity + Shy polish).
	tile.spellBorder = tile.cell:CreateTexture(nil, "OVERLAY", nil, 3)
	tile.spellBorder:SetTexture("Interface\\Spellbook\\Spellbook-Parts")
	tile.spellBorder:SetTexCoord(0.00390625, 0.27734375, 0.44140625, 0.69531250)
	tile.spellBorder:SetSize(64, 60)
	tile.spellBorder:SetPoint("CENTER", tile.icon, "CENTER", 2, 0)
	tile.spellBorder:Hide()

	tile.overlay = tile.cell:CreateTexture(nil, "OVERLAY", nil, 2)
	tile.overlay:SetAllPoints(tile.icon)
	tile.overlay:Hide()
	tile.overlay2 = tile.cell:CreateTexture(nil, "OVERLAY", nil, 3)
	tile.overlay2:SetAllPoints(tile.icon)
	tile.overlay2:Hide()

	tile.skillBg = tile.cell:CreateTexture(nil, "OVERLAY", nil, 4)
	tile.skillBg:SetTexture("Interface\\QuestFrame\\SkillUp-BG")
	tile.skillBg:SetSize(28, 28)
	tile.skillBg:SetPoint("BOTTOMRIGHT", tile.icon, "BOTTOMRIGHT", 9, -5)
	tile.skillBg:Hide()
	tile.skillGlow = tile.cell:CreateTexture(nil, "OVERLAY", nil, 5)
	tile.skillGlow:SetTexture("Interface\\QuestFrame\\SkillUp-Glow")
	tile.skillGlow:SetBlendMode("ADD")
	tile.skillGlow:SetAlpha(0.32)
	tile.skillGlow:SetSize(54, 54)
	tile.skillGlow:SetPoint("CENTER", tile.skillBg, "CENTER")
	tile.skillGlow:Hide()
	tile.skillVal = Shadowed(tile.cell:CreateFontString(nil, "OVERLAY"))
	if tile.skillVal.SetDrawLayer then tile.skillVal:SetDrawLayer("OVERLAY", 7) end
	UI.TitleFace(tile.skillVal, UI.TYPE.label)
	UI.Ink(tile.skillVal, C.head)
	tile.skillVal:SetPoint("CENTER", tile.skillBg, "CENTER", 4, 0)
	tile.skillVal:Hide()

	-- Forged, pixel-snapped reward plaque paired at the exact same height as the 45x45 heroic icon crest
	-- across a crisp 6px parchment seam (full 4-sided border, top specular bevel, inner quality/selection sheen).
	local function SnapTex(layer, sub)
		local t = tile:CreateTexture(nil, layer, nil, sub)
		t:SetSnapToPixelGrid(true)
		t:SetTexelSnappingBias(0)
		t:Hide()
		return t
	end
	tile.plate = SnapTex("BACKGROUND", 1)
	tile.plate:SetPoint("TOPLEFT", tile.cell, "TOPRIGHT", W.SEAM, 0)
	tile.plate:SetPoint("BOTTOMLEFT", tile.cell, "BOTTOMRIGHT", W.SEAM, 0)
	tile.plate:SetPoint("RIGHT", tile, "RIGHT", 0, 0)

	tile.plateDrop = tile:CreateTexture(nil, "BACKGROUND", nil, 0)
	tile.plateDrop:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(tile.plateDrop, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.28)
	tile.plateDrop:SetPoint("TOPLEFT", tile.plate, "BOTTOMLEFT", 1, 0)
	tile.plateDrop:SetPoint("TOPRIGHT", tile.plate, "BOTTOMRIGHT", -1, 0)
	tile.plateDrop:SetHeight(2)
	tile.plateDrop:Hide()

	tile.plateSheen = tile:CreateTexture(nil, "BACKGROUND", nil, 2)
	tile.plateSheen:SetColorTexture(1, 1, 1, 1)
	tile.plateSheen:SetPoint("TOPLEFT", tile.plate, "TOPLEFT", 1, -1)
	tile.plateSheen:SetPoint("BOTTOMRIGHT", tile.plate, "BOTTOMRIGHT", -1, 1)
	tile.plateSheen:Hide()

	tile.plateBevelTop = SnapTex("BORDER", 1)
	tile.plateBevelTop:SetPoint("TOPLEFT", tile.plate, "TOPLEFT", 1, -1)
	tile.plateBevelTop:SetPoint("TOPRIGHT", tile.plate, "TOPRIGHT", -1, -1)
	tile.plateBevelTop:SetHeight(1)

	tile.plateBevelBot = SnapTex("BORDER", 1)
	tile.plateBevelBot:SetPoint("BOTTOMLEFT", tile.plate, "BOTTOMLEFT", 1, 1)
	tile.plateBevelBot:SetPoint("BOTTOMRIGHT", tile.plate, "BOTTOMRIGHT", -1, 1)
	tile.plateBevelBot:SetHeight(1)

	tile.plateEdge = SnapTex("BORDER", 2)
	tile.plateEdge:SetPoint("TOPLEFT", tile.plate, "TOPLEFT", 0, -1)
	tile.plateEdge:SetPoint("BOTTOMLEFT", tile.plate, "BOTTOMLEFT", 0, 1)
	tile.plateEdge:SetWidth(2)

	tile.plateRim = { SnapTex("OVERLAY", 1), SnapTex("OVERLAY", 1), SnapTex("OVERLAY", 1), SnapTex("OVERLAY", 1) }
	tile.plateRim[1]:SetPoint("TOPLEFT", tile.plate, "TOPLEFT", 0, 0)
	tile.plateRim[1]:SetPoint("TOPRIGHT", tile.plate, "TOPRIGHT", 0, 0)
	tile.plateRim[1]:SetHeight(1)
	tile.plateRim[2]:SetPoint("BOTTOMLEFT", tile.plate, "BOTTOMLEFT", 0, 0)
	tile.plateRim[2]:SetPoint("BOTTOMRIGHT", tile.plate, "BOTTOMRIGHT", 0, 0)
	tile.plateRim[2]:SetHeight(1)
	tile.plateRim[3]:SetPoint("TOPLEFT", tile.plate, "TOPLEFT", 0, -1)
	tile.plateRim[3]:SetPoint("BOTTOMLEFT", tile.plate, "BOTTOMLEFT", 0, 1)
	tile.plateRim[3]:SetWidth(1)
	tile.plateRim[4]:SetPoint("TOPRIGHT", tile.plate, "TOPRIGHT", 0, -1)
	tile.plateRim[4]:SetPoint("BOTTOMRIGHT", tile.plate, "BOTTOMRIGHT", 0, 1)
	tile.plateRim[4]:SetWidth(1)

	tile.rimOver = Rim(tile, C.hot, 1)
	if pick then
		tile.plateLight = Light(tile, "HoverLight", "OVERLAY", 2, Theme.light)
		tile.plateLight:SetPoint("BOTTOMLEFT", tile.plate, "BOTTOMLEFT", 4, -5)
		tile.plateLight:SetPoint("BOTTOMRIGHT", tile.plate, "BOTTOMRIGHT", -16, -5)
		tile.plateLight:SetHeight(9)
		tile.plateLight:SetAlpha(0.85)
		tile.plateLight:Hide()
		tile.chosen = tile:CreateTexture(nil, "OVERLAY", nil, 3)
		tile.chosen:SetSize(13, 13)
		Shy.Hover.Glyph(tile.chosen, "check")
		tile.chosen:SetPoint("RIGHT", tile.plate, "RIGHT", -10, 0)
		tile.chosen:Hide()
		Washes(tile, 0)
		tile.rimOn = Rim(tile, Theme.Accent, 2)
		tile.key = OwnKey(tile)
		tile.key:SetPoint("LEFT", tile.cell, "RIGHT", 9, 0)
	else
		Washes(tile, 0)
	end

	-- Keeps the window's 45x45 equal-height slot + 6px seam pairing and the stage's 36x36 layout independent.
	function tile:SyncMake(inWin)
		if self.winMode == inWin then return end
		self.winMode = inWin
		local side = inWin and W.SLOT or ICON
		self:SetHeight(inWin and W.SLOT or (self.pick and PICK_H or TILE_H))
		self.cell:SetSize(side, side)
		self.cell:ClearAllPoints()
		self.cell:SetPoint("TOPLEFT", 0, (not inWin and self.pick) and -PICK_IN or 0)
		self.spellBorder:SetSize(inWin and 68 or 64, inWin and 64 or 60)
		self.skillBg:SetSize(inWin and 30 or 28, inWin and 30 or 28)
		self.skillBg:ClearAllPoints()
		self.skillBg:SetPoint("BOTTOMRIGHT", self.icon, "BOTTOMRIGHT", inWin and 7 or 9, inWin and -4 or -5)
		if self.key then
			self.key:ClearAllPoints()
			if inWin then
				self.key:SetFrameLevel(self:GetFrameLevel() + 6)
				self.key:SetPoint("CENTER", self.plate, "TOPLEFT", 0, 0)
			else
				self.key:SetPoint("LEFT", self.cell, "RIGHT", 9, 0)
			end
		end
	end

	tile.meta = Shadowed(tile:CreateFontString(nil, "OVERLAY"))
	tile.meta:SetFontObject(UI.TextFont(UI.TYPE.note))
	tile.meta:SetJustifyH("RIGHT")
	tile.meta:SetWordWrap(false)
	tile.meta:Hide()

	tile.contextIcon = tile:CreateTexture(nil, "OVERLAY", nil, 3)
	tile.contextIcon:SetSize(15, 19)
	tile.contextIcon:Hide()

	tile.name = Shadowed(tile:CreateFontString(nil, "OVERLAY"))
	tile.name:SetFontObject(UI.TextFont(UI.TYPE.title))
	tile.name:SetJustifyH("LEFT")
	tile.name:SetWordWrap(false)
	tile.say = Shadowed(tile:CreateFontString(nil, "OVERLAY"))
	tile.say:SetFontObject(UI.TextFont(UI.TYPE.note))
	tile.say:SetJustifyH("LEFT")
	tile.say:SetWordWrap(false)

	-- The words stand past the key while it is shown, else inside the plaque's left margin; centered vertically when 1-line,
	-- or symmetrically spaced with generous top/bottom air when 2-line, leaving room for right-side price/check.
	function tile:Indent()
		local inWin = s.make == "window"
		local hasKey = self.key and self.key:IsShown()
		local from
		if inWin then
			local seam = self.plateSeam or W.SEAM
			from = W.SLOT + seam + 11
		else
			from = ICON + (hasKey and (9 + KEY.w + 8) or 10)
		end
		local sayText = self.say:GetText()
		local hasSay = issecretvalue(sayText) or (sayText ~= nil and sayText ~= "")
		local nameY, sayY
		if inWin then
			nameY = hasSay and 7.5 or 0
			sayY = -8.5
		else
			nameY = hasSay and 4 or 0
			sayY = -11
		end
		local rightRoom = inWin and 11 or 4
		local checkShown = self.chosen and self.chosen:IsShown()
		if checkShown and not inWin then rightRoom = rightRoom + 19 end
		if self.meta and self.meta:IsShown() then
			self.meta:ClearAllPoints()
			if checkShown then
				self.meta:SetPoint("RIGHT", self.chosen, "LEFT", -7, 0)
			else
				self.meta:SetPoint("RIGHT", self, "RIGHT", -10, 0)
			end
			local mw = self.meta:GetStringWidth()
			if issecretvalue(mw) or not mw then mw = 54 end
			rightRoom = rightRoom + math.ceil(mw) + 10
		end
		if self.contextIcon and self.contextIcon:IsShown() then
			self.contextIcon:ClearAllPoints()
			if self.meta and self.meta:IsShown() then
				self.contextIcon:SetPoint("RIGHT", self.meta, "LEFT", -6, 0)
			elseif checkShown then
				self.contextIcon:SetPoint("RIGHT", self.chosen, "LEFT", -6, 0)
			else
				self.contextIcon:SetPoint("RIGHT", self, "RIGHT", -10, 0)
			end
			rightRoom = rightRoom + 20
		end
		self.name:ClearAllPoints()
		self.name:SetPoint("LEFT", self.cell, "LEFT", from, nameY)
		self.name:SetPoint("RIGHT", -rightRoom, nameY)
		self.say:ClearAllPoints()
		self.say:SetPoint("LEFT", self.cell, "LEFT", from, sayY)
		self.say:SetPoint("RIGHT", -rightRoom, sayY)
	end
	tile:Indent()
	tile:EnableMouse(true)
	Watched(tile)
	tile:SetScript("OnClick", function(self)
		if IsModifiedClick() then
			if self.link and type(HandleModifiedItemClick) == "function" then
				HandleModifiedItemClick(self.link)
				return
			elseif self.spellID and IsModifiedClick("CHATLINK") and C_Spell and C_Spell.GetSpellLink
				and ChatFrameUtil and ChatFrameUtil.InsertLink then
				local link = C_Spell.GetSpellLink(self.spellID)
				if link then ChatFrameUtil.InsertLink(link) return end
			end
		end
		if pick and not (self.off or Busy()) then Choose(index) end
	end)
	tile:HookScript("OnEnter", TipOn)
	tile:HookScript("OnLeave", TipOff)
	tile:HookScript("OnHide", TipOff)
	pool[index] = tile
	return tile
end

-- The room a tile's words want: past the slot (and key), the longer of its name and word, and the room after.
-- A name the game withholds can't be measured: it wants all there is.
local function Wants(tile)
	if s.make == "window" and tile.def and tile.def.special then return math.huge end
	local most = 0
	for _, fs in ipairs({ tile.name, tile.say }) do
		local wide = fs:GetUnboundedStringWidth()
		if issecretvalue(wide) then return math.huge end
		most = max(most, wide or 0)
	end
	local hasKey = tile.key and tile.key:IsShown()
	if s.make == "window" then
		return W.SLOT + W.SEAM + 11 + math.ceil(most) + 30
	end
	return ICON + (hasKey and (9 + KEY.w + 8) or 10) + math.ceil(most) + 4
end

-- { icon, name, count, quality, link, tip = function(tooltip) }. pick: a choice to make. Two across while
-- every name reads whole there (at the stage's measure, else half the column); otherwise one to a row across
-- the whole column, as is a reward alone.
local function Tiles(list, pick, isChoice)
	local inWin = s.make == "window"
	local half = math.floor(ui.w / 2)
	local pool, tall = ui.chips, TILE_ROW
	if pick then pool, tall = ui.tiles, PICK_ROW end
	local drawn = {}
	for n, def in ipairs(list) do
		local index = pick and s.tiles + 1 or s.chips + 1
		if pick then s.tiles = index else s.chips = index end
		local tile = pool[index] or NewTile(pool, index, pick)
		tile:SyncMake(inWin)
		drawn[n] = tile
		tile.def = def
		tile.link, tile.spellID, tile.compare = def.link, def.spellID, def.compare == true
		tile.name:SetFontObject(UI.TextFont(14 - W.Smaller()))
		tile.icon:SetTexture(def.icon)
		local unusable = def.usable == false
		UI.Tint(tile.icon, unusable and W.CANT_ICON or INK.white, 1)
		local count = def.count
		if type(count) == "string" then
			tile.count:SetText(count)
		else
			tile.count:SetText((count and not issecretvalue(count) and count > 1) and tostring(count) or "")
		end
		local color = QualityColor(def.quality)
		local qColor = color and { color.r, color.g, color.b } or nil

		-- Special icon outlines: spellbook filigree (learned spells/abilities/recipes/auras/unlocks),
		-- gilt frame (titles, bonus skill points, companions), item overlays (cosmetic/decor/relic/conduit), or standard slot.
		local isSpell = def.special == "spell" or def.special == "aura"
		tile.spellBorder:SetShown(isSpell)
		if isSpell then
			if def.special == "aura" then
				tile.spellBorder:SetVertexColor(0.76, 0.90, 1.0, 1)
			else
				tile.spellBorder:SetVertexColor(1, 1, 1, 1)
			end
		end
		if inWin then
			local seam = isSpell and (W.SEAM + 8) or W.SEAM
			if tile.plateSeam ~= seam then
				tile.plateSeam = seam
				tile.plate:ClearAllPoints()
				tile.plate:SetPoint("TOPLEFT", tile.cell, "TOPRIGHT", seam, 0)
				tile.plate:SetPoint("BOTTOMLEFT", tile.cell, "BOTTOMRIGHT", seam, 0)
				tile.plate:SetPoint("RIGHT", tile, "RIGHT", 0, 0)
			end
		end
		if inWin then
			local seam = isSpell and (W.SEAM + 8) or W.SEAM
			if tile.plateSeam ~= seam then
				tile.plateSeam = seam
				tile.plate:ClearAllPoints()
				tile.plate:SetPoint("TOPLEFT", tile.cell, "TOPRIGHT", seam, 0)
				tile.plate:SetPoint("BOTTOMLEFT", tile.cell, "BOTTOMRIGHT", seam, 0)
				tile.plate:SetPoint("RIGHT", tile, "RIGHT", 0, 0)
			end
		end
		local useGilt = def.special == "gilt" or def.special == "skill"
		tile.slot:Set({ icon = tile.icon, size = inWin and W.SLOT or ICON, style = useGilt and "gilt" or nil })
		tile.slot:Bare(isSpell)
		if unusable then
			tile.slot:Mark(0.86, 0.24, 0.24)
		else
			tile.slot:Mark(nil)
		end
		tile.slot:Quality(not isSpell and def.quality or nil)

		local ov = def.overlay
		if ov and ov.atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(ov.atlas) then
			tile.overlay:SetAtlas(ov.atlas)
			local tc = ov.tintQuality and qColor or nil
			tile.overlay:SetVertexColor(tc and tc[1] or 1, tc and tc[2] or 1, tc and tc[3] or 1, 1)
			tile.overlay:Show()
		elseif ov and ov.texture then
			tile.overlay:SetTexture(ov.texture)
			local tc = ov.tintQuality and qColor or nil
			tile.overlay:SetVertexColor(tc and tc[1] or 1, tc and tc[2] or 1, tc and tc[3] or 1, 1)
			tile.overlay:Show()
		else
			tile.overlay:Hide()
		end
		if ov and ov.atlas2 and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(ov.atlas2) then
			tile.overlay2:SetAtlas(ov.atlas2)
			tile.overlay2:Show()
		else
			tile.overlay2:Hide()
		end

		local hasSkill = def.special == "skill" and def.skillPoints and def.skillPoints > 0
		tile.skillBg:SetShown(hasSkill)
		tile.skillGlow:SetShown(hasSkill)
		tile.skillVal:SetShown(hasSkill)
		if hasSkill then tile.skillVal:SetText(tostring(def.skillPoints)) end

		if def.contextIcon and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(def.contextIcon) then
			tile.contextIcon:SetAtlas(def.contextIcon)
			tile.contextIcon:Show()
		else
			tile.contextIcon:Hide()
		end

		tile.tone = (unusable and C.bad) or def.tone or (ov and ov.tone) or qColor or nil

		local titleInk = def.titleInk or qColor or C.text
		Say(tile.name, def.name)
		UI.Ink(tile.name, titleInk)

		local words, ink, mark, verdict = Verdict(def.link)
		if def.link and s.saying then s.saying[#s.saying + 1] = words or "" end
		if not words and (unusable or (verdict and verdict.kind == "cant")) then
			words = inWin and (def.equipKind and ("Can't equip \194\183 " .. def.equipKind) or "Can't equip") or nil
			ink = words and C.bad or nil
		end
		if not words and def.sub then
			words, ink = def.sub, def.subInk
		end
		if not words and ov and ov.tag then
			words, ink = ov.tag, ov.tone
		end
		-- The suggested reward says why it is, where ShyGear's word doesn't already (asked about too: nokey).
		if pick and s.suggested and (n == s.choice or def.nokey) and not words then
			words = s.why or "Suggested"
			if inWin and s.whyKind == "sell" then ink = C.alert end
		end
		-- What sells for more than what you'd take says so, for the coin you'd pass up (on stage; window shows prices at right).
		if pick and not inWin and s.other and n == s.other.index and n ~= s.choice and not words then
			words = s.other.words
		end
		tile.primarySay, tile.primaryInk = words, ink
		tile.say:SetText(words or "")
		tile.meta:Hide()

		local onPlate = inWin and W.lightPaper == true
		UI.Ink(tile.name, titleInk)
		UI.Ink(tile.say, ink or (inWin and W.PLAQUE_DIM or C.dim))
		if tile.lightWash ~= onPlate then
			tile.lightWash = onPlate
			washes[tile.hoverWash].color = inWin and INK.white or Theme.Accent
			washes[tile.hoverWash].alpha = inWin and 0 or 0.09
			PaintWash(tile.hoverWash, washes[tile.hoverWash])
			washes[tile.glowWash].color = inWin and INK.white or Theme.Accent
			washes[tile.glowWash].alpha = inWin and 0 or 0.22
			PaintWash(tile.glowWash, washes[tile.glowWash])
			tile.glowFoot:SetShown(not inWin)
		end
		local gear = Shy.addons.Gear
		if mark and gear and gear.Mark and not tile.gear then tile.gear = gear:Mark(tile.cell, tile.icon) end
		if tile.gear then tile.gear:Set(mark) end
		local sellMark = pick and s.sellsIndex == n and (s.sellsWorth or 0) > 0 and "sell" or nil
		if sellMark and not tile.sellPin then tile.sellPin = Shy.Slot.Pin(tile.cell, tile.icon, "BOTTOMLEFT") end
		if tile.sellPin then tile.sellPin:Set(sellMark) end
		tile.tip = def.tip
		if pick then
			tile.key:SetShown(n <= 9 and not def.nokey)
			tile.key:Set(tostring(n))
			tile.on = n == s.choice
		else
			tile.on = false
		end
		tile:Indent()
	end
	local wants = 0
	for _, tile in ipairs(drawn) do wants = max(wants, Wants(tile)) end
	local across, gap = 1, ui.w
	if #drawn > 1 then
		if inWin then
			across, gap = 2, math.floor((ui.w - 8) / 2) + 8
		else
			local snug = min(pick and PICK_GAP or TILE_GAP, half)
			if wants <= snug - 10 then across, gap = 2, snug
			elseif wants <= half - 10 then across, gap = 2, half end
		end
	end
	if inWin then tall = W.SLOT + 6 end
	local colW = (inWin and across == 2) and (gap - 8) or (across == 2 and gap - 10 or gap)
	for n, tile in ipairs(drawn) do
		local def = tile.def
		tile:SetWidth(colW)
		if inWin then
			-- Enrich 1-across cards with armor/weapon type and right-aligned vendor value so full-width plaques feel balanced and scannable.
			local sayWords, sayInk = tile.primarySay, tile.primaryInk
			if def.equipKind then
				if not sayWords then
					sayWords, sayInk = def.equipKind, W.PLAQUE_SUB
				elseif pick and s.whyKind == "sell" and n == s.choice and sayWords == s.why then
					sayWords = def.equipKind .. " \194\183 " .. sayWords
				end
			end
			tile.say:SetText(sayWords or "")
			UI.Ink(tile.say, sayInk or W.PLAQUE_DIM)
			local showPrice = false
			if showPrice then
				tile.meta:SetText(UI.Money(def.worth))
				UI.Ink(tile.meta, (s.sellsIndex == n) and C.head or W.PLAQUE_DIM)
				tile.meta:Show()
			else
				tile.meta:Hide()
			end
		end
		State(tile, not s.arrived)
		tile:Indent()
		Stand(tile, ((n - 1) % across) * gap, ui.y + math.floor((n - 1) / across) * tall, true)
	end
	-- What comes next stands under the last row's slot, however many rows there are.
	local rows = math.ceil(#list / across)
	if rows == 0 then return end
	local foot = ui.y + (rows - 1) * tall + (inWin and W.SLOT or ((pick and PICK_IN or 0) + ICON))
	local after = pick and AFTER_PICK or AFTER_TILE
	if inWin then
		local overhang = false
		for i = (rows - 1) * across + 1, #drawn do
			local t = drawn[i]
			if t and ((t.spellBorder and t.spellBorder:IsShown()) or (t.skillBg and t.skillBg:IsShown())) then
				overhang = true
				break
			end
		end
		after = overhang and 14 or 10
	end
	ui.y = foot + after
end

-- Money, experience, and honor on one line: recessed framed reward chips in the window, plain text on the stage.
local function Gains(money, xp, honor)
	local coins = money and not issecretvalue(money) and money > 0
	local gain = xp and not issecretvalue(xp) and xp > 0
	local pvp = honor and not issecretvalue(honor) and honor > 0
	if s.make ~= "window" then
		if ui.gainPills then for _, p in ipairs(ui.gainPills) do p:Hide() end end
		for _, fs in ipairs({ ui.money, ui.xp }) do
			if fs:GetParent() ~= ui.body then fs:SetParent(ui.body) end
		end
		ui.money:SetText(coins and UI.Money(money) or "")
		ui.xp:SetText(gain and ("%d XP"):format(xp) or "")
		ui.money:SetShown(coins)
		ui.xp:SetShown(gain)
		if not (coins or gain) then return end
		UI.Ink(ui.money, C.text)
		UI.Ink(ui.xp, C.dim)
		if coins then
			Stand(ui.money, 0, ui.y)
			if gain then
				ui.xp.ax = nil
				ui.xp:ClearAllPoints()
				ui.xp:SetPoint("LEFT", ui.money, "RIGHT", 20, 0)
				Arriving(ui.xp)
			end
		else
			Stand(ui.xp, 0, ui.y)
		end
		ui.y = ui.y + GAINS_H
		return
	end
	ui.money:SetText(coins and UI.Money(money) or "")
	ui.xp:SetText(gain and (W.Commas(xp) .. " XP") or "")
	ui.money:SetShown(coins)
	ui.xp:SetShown(gain)
	if not (coins or gain or pvp) then
		if ui.gainPills then for _, p in ipairs(ui.gainPills) do p:Hide() end end
		return
	end
	W.LayGains(coins, gain, pvp and honor or nil)
	ui.y = ui.y + GAINS_H
end

-- The pages

-- An item of the quest's, as the game's own quest window shows it: with what you wear beside it, plus any warband bonus note.
local function QuestTip(kind, index, contextNote)
	return function(tip)
		tip:SetQuestItem(kind, index)
		GameTooltip_ShowCompareItem(tip)
		if contextNote and GameTooltip_AddBlankLineToTooltip and GameTooltip_AddColoredLine then
			GameTooltip_AddBlankLineToTooltip(tip)
			GameTooltip_AddColoredLine(tip, contextNote, QUEST_REWARD_CONTEXT_FONT_COLOR or HIGHLIGHT_FONT_COLOR)
		end
	end
end

local function SpellChips(list)
	local quest = GetQuestID()
	local enum = Enum and Enum.QuestCompleteSpellType
	local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
	for _, spell in ipairs(C_QuestInfoSystem.GetQuestRewardSpells(quest) or {}) do
		if spell and not issecretvalue(spell) and spell > 0 then
			local info = C_QuestInfoSystem.GetQuestRewardSpellInfo(quest, spell)
			local known = bank and C_SpellBook and C_SpellBook.IsSpellInSpellBook and C_SpellBook.IsSpellInSpellBook(spell, bank, true)
			local boostSkip = info and Yes(info.isBoostSpell) and type(IsCharacterNewlyBoosted) == "function" and not IsCharacterNewlyBoosted()
			local followerSkip = info and info.garrFollowerID and not issecretvalue(info.garrFollowerID)
				and C_Garrison and C_Garrison.IsFollowerCollected and C_Garrison.IsFollowerCollected(info.garrFollowerID)
			if info and info.texture and not known and not boostSkip and not followerSkip then
				local special, sub, tone = W.ClassifySpell(info, enum)
				local name, icon = info.name, info.texture
				if info.garrFollowerID and not issecretvalue(info.garrFollowerID) and C_Garrison and C_Garrison.GetFollowerInfo then
					local fi = C_Garrison.GetFollowerInfo(info.garrFollowerID)
					if fi and fi.name then name = fi.name end
				end
				list[#list + 1] = {
					icon = icon, name = name, spellID = spell,
					special = special, sub = sub, subInk = tone, tone = tone,
					tip = function(tip) tip:SetSpellByID(spell) end,
				}
			end
		end
	end
end

local function ItemChips(kind, count, list)
	for i = 1, count do
		local lootType = type(GetQuestItemInfoLootType) == "function" and GetQuestItemInfoLootType(kind, i) or 0
		if not issecretvalue(lootType) and lootType == 1 and C_QuestOffer and C_QuestOffer.GetQuestRewardCurrencyInfo then
			local ci = C_QuestOffer.GetQuestRewardCurrencyInfo(kind, i)
			if ci and ci.currencyID then
				local name, texture, amount, quality = ci.name, ci.texture, ci.totalRewardAmount, ci.quality
				if CurrencyContainerUtil and CurrencyContainerUtil.GetCurrencyContainerInfo then
					name, texture, amount, quality = CurrencyContainerUtil.GetCurrencyContainerInfo(ci.currencyID, amount, name, texture, quality)
				end
				local ctxIcon, ctxNote = W.RewardContext(ci.questRewardContextFlags, ci)
				list[#list + 1] = {
					icon = texture, name = name, count = amount, quality = quality,
					sub = s.make == "window" and "Currency" or nil, contextIcon = ctxIcon,
					tip = function(tip)
						if tip.SetQuestCurrency then tip:SetQuestCurrency(kind, i)
						elseif tip.SetCurrencyByID then tip:SetCurrencyByID(ci.currencyID) end
						if ctxNote and GameTooltip_AddBlankLineToTooltip and GameTooltip_AddColoredLine then
							GameTooltip_AddBlankLineToTooltip(tip)
							GameTooltip_AddColoredLine(tip, ctxNote, QUEST_REWARD_CONTEXT_FONT_COLOR or HIGHLIGHT_FONT_COLOR)
						end
					end,
				}
			end
		else
			local name, texture, number, quality, isUsable, _, contextFlags = GetQuestItemInfo(kind, i)
			local link = GetQuestItemLink(kind, i)
			local usable = issecretvalue(isUsable) or isUsable ~= false
			local ctxIcon, ctxNote = W.RewardContext(contextFlags, nil)
			local worth = W.ItemWorth(link, number)
			list[#list + 1] = {
				icon = texture, name = name, count = number, quality = quality, link = link,
				usable = usable, compare = true, worth = worth,
				equipKind = W.EquipKind(link), overlay = W.ItemOverlay(link), contextIcon = ctxIcon,
				tip = QuestTip(kind, i, ctxNote),
			}
		end
	end
	return list
end

-- What a quest gives: choices to pick from (at hand-in), or shown (offered); the rest after.
local function Rewards(picking)
	-- The reward to suggest among those to choose from: ShyGear's pick (the best upgrade, else what sells
	-- for the most), else the first. Third: the one that sells for more, when that isn't it. Asked at every
	-- refresh, since an item may load late.
	local function Suggest(choices)
		local gear = Shy.addons.Gear
		local pick
		local bestSell, bestWorth = nil, 0
		for i = 1, choices do
			local _, _, count = GetQuestItemInfo("choice", i)
			local w = W.ItemWorth(GetQuestItemLink("choice", i), count)
			if w and w > bestWorth then bestSell, bestWorth = i, w end
		end
		if gear and gear.PickReward then
			local list = {}
			for i = 1, choices do
				local _, _, count = GetQuestItemInfo("choice", i)
				list[i] = { link = GetQuestItemLink("choice", i), count = not issecretvalue(count) and count or 1 }
			end
			local ok, got = pcall(gear.PickReward, gear, list)
			pick = ok and type(got) == "table" and got or nil
		end
		local index, why, whyKind = pick and pick.index, nil, pick and pick.kind or nil
		if pick and pick.sells then bestSell, bestWorth = pick.sells, pick.worth or bestWorth end
		if index then
			if pick.kind == "sell" then
				why = s.make == "window" and "Best value" or "Sells for the most"
			end
		else
			-- Without a pick, the first reward ShyGear calls an upgrade (now, else later).
			local later
			for i = 1, choices do
				local _, _, kind = Verdict(GetQuestItemLink("choice", i))
				if kind == "upgrade" then index, whyKind = i, "upgrade" break end
				later = later or (kind == "later" and i) or nil
			end
			if not index and later then index, whyKind = later, "later" end
			index = index or 1
		end
		local other
		if pick and pick.sells and pick.sells ~= index and pick.worth then
			other = { index = pick.sells, words = "Or sell it for " .. UI.Money(pick.worth) }
		end
		return index, why, other, whyKind, bestSell, bestWorth
	end
	local choices, fixed = GetNumQuestChoices(), GetNumQuestRewards()
	local money, xp = GetRewardMoney(), GetRewardXP()
	local honor = type(GetRewardHonor) == "function" and GetRewardHonor() or 0
	if issecretvalue(honor) then honor = 0 end
	s.saying = {}   -- ShyGear's word on each item drawn (Tiles), to tell when a new verdict changes one
	s.choices = picking and choices > 1 and choices or 0
	s.sellsIndex, s.sellsWorth, s.whyKind = nil, nil, nil
	local list = {}
	if choices == 1 then ItemChips("choice", 1, list) end
	W.SkillChip(list)
	ItemChips("reward", fixed, list)
	W.CurrencyChips(list)
	W.ReputationChips(list)
	W.WarModeChip(list)
	SpellChips(list)
	W.TitleChip(list)
	W.SessionBonusChip(list)
	if s.make == "window" then
		local hasChoice = s.choices > 0 or choices > 1
		local hasAny = hasChoice or #list > 0 or (money and not issecretvalue(money) and money > 0)
			or (xp and not issecretvalue(xp) and xp > 0) or (honor and honor > 0)
		if hasAny then
			local tag = s.choices > 0 and "CHOOSE ONE" or (choices > 1 and "CHOICE OF ONE") or nil
			Caption("REWARDS", QUEST_REWARDS or "Rewards", tag, s.choices > 0)
		end
		if s.choices > 0 then
			local index, why, other, whyKind, bestSell, bestWorth = Suggest(choices)
			s.other, s.whyKind, s.sellsIndex, s.sellsWorth = other, whyKind, bestSell, bestWorth
			if s.choice == 0 or s.suggested then
				s.choice, s.why = index, why
				s.suggested = true
			end
			Tiles(ItemChips("choice", choices, {}), true, true)
		elseif choices > 1 then
			local _, _, _, _, bestSell, bestWorth = Suggest(choices)
			s.sellsIndex, s.sellsWorth = bestSell, bestWorth
			Tiles(ItemChips("choice", choices, {}), nil, true)
		end
		if #list > 0 then
			if hasChoice then Caption("ALSO GRANTED", false) end
			Tiles(list)
		end
	else
		if s.choices > 0 then
			local index, why, other, whyKind, bestSell, bestWorth = Suggest(choices)
			s.other, s.whyKind, s.sellsIndex, s.sellsWorth = other, whyKind, bestSell, bestWorth
			if s.choice == 0 or s.suggested then
				s.choice, s.why = index, why
				s.suggested = true
			end
			Caption("CHOOSE A REWARD")
			Tiles(ItemChips("choice", choices, {}), true)
		elseif choices > 1 then
			Caption("CHOICE OF")
			Tiles(ItemChips("choice", choices, {}))
		end
		if #list > 0 then
			Caption(s.choices > 0 and "YOU ALSO GET" or "REWARDS")
			Tiles(list)
		end
	end
	Gains(money, xp, honor)
end

local function Close()
	Mine(function()
		if s.kind == "gossip" then C_GossipInfo.CloseGossip() else CloseQuest() end
	end)
	PlaySound(SOUNDKIT.IG_QUEST_CANCEL)
end

local GOODBYE = { text = "Goodbye", act = Close, say = "Ends the conversation.", space = true }

-- Lines asked for
-- What other addons would have you pick on a gossip page (Shy.Talk.Want), asked as each page comes with
-- the NPC and the page's lines.

-- notes: Talk.Note's, facts: Talk.Facts', passes: Talk.Pass', by id; OVER: seconds after a close the windows must stay
-- shut for the talk to be over (kept here: the file has no locals to spare)
local Ask = { wants = {}, notes = {}, facts = {}, passes = {}, OVER = 1 }

-- What your addon knows of a quest the window shows (ShyQuest: your guide, its chain, where it's handed in). fn(questID,
-- kind) is asked as a quest's page is drawn (kind: "detail", "progress" or "reward") and answers a list of
-- { text, tone } (tone: "good", "bad", "alert", "hot" or nil for the quiet ink), or nil. The window shows them as pills
-- under the quest's title, in the order the addons registered, as many as fit.
function Talk.Facts(id, fn)
	if fn == nil then
		if Ask.facts[id] then
			Ask.facts[id] = nil
			for i, k in ipairs(Ask.facts) do if k == id then table.remove(Ask.facts, i) break end end
		end
		return
	end
	if not Ask.facts[id] then Ask.facts[#Ask.facts + 1] = id end
	Ask.facts[id] = fn
end

function Talk.Note(id, fn)
	Ask.notes[id] = fn
end

-- The first word an addon has on an offered quest; nil for none (or a quest it can't be told about).
function Ask.Noted(quest)
	if quest == nil or issecretvalue(quest) then return nil end
	for _, fn in pairs(Ask.notes) do
		local ok, words = pcall(fn, quest)
		if not ok then
			geterrorhandler()(words)
		elseif type(words) == "string" and words ~= "" then
			s.steered = true
			return words
		end
	end
	return nil
end

function Talk.Pass(id, fn)
	Ask.passes[id] = fn
end

-- Whether Space passes an offered quest by: an addon would have you leave it (Talk.Pass), or has a word against it
-- (Talk.Note, `note` when already asked). A quest that can't be told about is never passed.
function Ask.Passed(quest, note)
	if quest == nil or issecretvalue(quest) then return false end
	if note ~= nil then return true end
	for _, fn in pairs(Ask.passes) do
		local ok, yes = pcall(fn, quest)
		if not ok then
			geterrorhandler()(yes)
		elseif yes == true then
			s.steered = true
			return true
		end
	end
	return false
end

function Talk.Want(id, fn)
	local wants = Ask.wants
	for i, want in ipairs(wants) do
		if want.id == id then
			table.remove(wants, i)
			break
		end
	end
	if fn == nil then return end   -- forgotten
	wants[#wants + 1] = { id = id, fn = fn }
	table.sort(wants, function(a, b) return a.id < b.id end)
end

function Ask.Talker()
	local guid = UnitGUID("npc")
	if guid == nil or issecretvalue(guid) then return nil end
	return tonumber((select(6, strsplit("-", guid))))
end

-- The page's lines in order, each { index, id, kind, name }; one the game keeps secret is left out.
function Ask.Lines()
	local lines = {}
	for _, option in ipairs(C_GossipInfo.GetOptions()) do
		local index, id, name = option.orderIndex, option.gossipOptionID, option.name
		local icon = option.overrideIconID or option.icon
		if index ~= nil and not issecretvalue(index) and not issecretvalue(id) then
			lines[#lines + 1] = { index = index, id = id, kind = (not issecretvalue(icon) and OPTIONS.kind[icon]) or "talk",
				name = not issecretvalue(name) and name or nil }
		end
	end
	table.sort(lines, function(a, b) return a.index < b.index end)
	return lines
end

-- The line an addon asks for on this page and its words, or nil.
function Ask.Line()
	if #Ask.wants == 0 then return nil end
	local lines = Ask.Lines()
	if #lines == 0 then return nil end
	local npc = Ask.Talker()
	for _, want in ipairs(Ask.wants) do
		local ok, line, why = pcall(want.fn, npc, lines)
		if not ok then
			geterrorhandler()(line)
		elseif line then
			s.steered = true
			return line, why
		end
	end
end

-- This talk was about a quest: a quest's page came since the game's windows were last all shut. What you
-- came for is done; a line asked for isn't led until the next talk.
function Ask.Quested()
	return s.questAt ~= nil and (s.overAt == nil or s.overAt < s.questAt)
end

-- A window closed: once none is left a moment later, the talk is over.
function Ask.Over()
	if not AnyShown() then s.overAt = GetTime() end
end

local Answer = {}

-- The row Space gives in a list: a quest ready to hand in, else one offered, the plain before the faint;
-- then a line asked for, unless this talk was about a quest (Ask.Quested); never one in progress, an offer
-- passed by (Ask.Passed) or another option.
local function Lead(defs)
	s.lead = nil
	local best, rank = nil, 0
	local quested = Ask.Quested()
	for i, def in ipairs(defs) do
		local r = 0
		if def.pass then r = 0
		elseif def.act and def.mark == "?" then r = def.faint and 2 or 4
		elseif def.act and def.mark == "!" then r = def.faint and 1 or 3
		elseif def.act and def.asked and not quested then r = 2 end
		if r > rank then best, rank = i, r end
	end
	if best then
		defs[best].lead = true
		s.lead = best
	end
	for _, def in ipairs(defs) do Row(def) end
	if #defs > 0 then ui.y = ui.y + 8 end   -- air between the rows and the buttons
end

local function NoTitle()
	ui.title:SetText("")
	ui.title:Hide()
	ui.level:Hide()
	ui.off:Hide()
	ui.offGlyph:Hide()
end

-- The quest's title, with its level beside it; offered (`offered`), an addon's word on it under it.
local function QuestTitle(offered)
	local note = offered and Ask.Noted(GetQuestID()) or nil
	ui.off:SetShown(note ~= nil)
	ui.offGlyph:SetShown(note ~= nil)
	if note then
		ui.off:SetText(note)
		UI.Ink(ui.off, C.bad, 0.85)
		UI.Tint(ui.offGlyph, C.bad, 0.85)
	end
	Say(ui.title, GetTitleText())
	if s.make == "window" then
		ui.title:Show()   -- in the band, at once (W.Band)
		ui.title:SetAlpha(1)
	else
		Stand(ui.title, 0, ui.y)
	end
	local level = C_QuestLog.GetQuestDifficultyLevel(GetQuestID())
	if issecretvalue(level) then
		ui.level:SetText(("%s"):format(level))
		UI.Ink(ui.level, C.alert)
	elseif level and level > 0 then
		ui.level:SetText(("%d"):format(level))
		local diff = type(GetQuestDifficultyColor) == "function" and GetQuestDifficultyColor(level) or nil
		UI.Ink(ui.level, diff and { diff.r, diff.g, diff.b } or C.alert)
	else
		ui.level:SetText("")
		UI.Ink(ui.level, C.alert)
	end
	ui.level:Show()
	if s.make == "window" then
		ui.level:SetAlpha(1)
	else
		Arriving(ui.level)
		ui.y = ui.y + 30 + (note and 20 or 0)
	end
end

function Answer.gossip()
	NoTitle()
	local defs = {}
	for _, quest in ipairs(C_GossipInfo.GetAvailableQuests()) do
		local id = quest.questID
		local note = Ask.Noted(id)
		local ignored = Yes(quest.isIgnored)
		local pass = ignored or Ask.Passed(id, note)
		local qTag, qTint = W.QuestRowMeta(id, quest)
		defs[#defs + 1] = { mark = "!", text = quest.title,
			faint = Yes(quest.isTrivial) or pass, note = note or (ignored and "Ignored" or nil),
			why = (not note and not ignored) and qTag or nil, markTint = qTint, pass = pass,
			act = not issecretvalue(id) and function() Mine(C_GossipInfo.SelectAvailableQuest, id) end or nil }
	end
	local afterAvail = #defs > 0
	for n, quest in ipairs(C_GossipInfo.GetActiveQuests()) do
		local id = quest.questID
		local ignored = Yes(quest.isIgnored)
		local qTag, qTint = W.QuestRowMeta(id, quest)
		defs[#defs + 1] = { mark = Yes(quest.isComplete) and "?" or "-", text = quest.title,
			faint = Yes(quest.isTrivial) or ignored, note = ignored and "Ignored" or nil,
			why = (not ignored) and qTag or nil, markTint = qTint, pass = ignored,
			gap = (afterAvail and n == 1) and 10 or nil,
			act = not issecretvalue(id) and function() Mine(C_GossipInfo.SelectActiveQuest, id) end or nil }
	end
	local afterQuests = #defs > 0
	local options = C_GossipInfo.GetOptions()
	local sortable = true
	for _, option in ipairs(options) do
		if issecretvalue(option.orderIndex) then sortable = false end
	end
	if sortable then table.sort(options, function(a, b) return (a.orderIndex or 0) < (b.orderIndex or 0) end) end
	local asked, why = Ask.Line()
	-- A guard's directions (a list of places and nothing else): the places as tiles, two across.
	local places = #defs == 0 and OPTIONS.Directions(options) or nil
	s.directions = places ~= nil
	s.service = nil
	for n, option in ipairs(options) do
		local index, spell = option.orderIndex, option.spellID
		local icon = option.overrideIconID or option.icon
		local cleanIcon = not issecretvalue(icon) and icon or nil
		local optKind = cleanIcon and OPTIONS.kind[cleanIcon] or nil
		if (not optKind or optKind == "talk") and not issecretvalue(option.name) and type(option.name) == "string" then
			local low = option.name:lower()
			for _, pair in ipairs(OPTIONS.serviceByWords) do
				if low:find(pair[1], 1, true) then optKind = pair[2] break end
			end
		end
		if not s.service and optKind and OPTIONS.service[optKind] then s.service = optKind end
		local label, blocked, faintOpt, statusNote, statusWhy, optTip = W.GossipOptionMeta(option)
		local mine = not blocked and asked ~= nil and not issecretvalue(index) and index == asked.index
		defs[#defs + 1] = { mark = "talk", text = label, spell = not issecretvalue(spell) and spell or nil,
			icon = cleanIcon, optKind = optKind, asked = mine,
			faint = faintOpt, pass = blocked, note = statusNote,
			why = (mine and why) or statusWhy or nil, tip = optTip,
			gap = (afterQuests and n == 1) and 10 or nil,
			tile = places and (n - 1) % 2 or nil, place = places and places[n] or nil, last = places and n == #options or nil,
			act = (not blocked and not issecretvalue(index)) and function() Mine(C_GossipInfo.SelectOptionByIndex, index) end or nil }
	end
	Lead(defs)
	return Buttons(nil, GOODBYE)
end

function Answer.greeting()
	NoTitle()
	local defs = {}
	for i = 1, GetNumActiveQuests() do
		local title, done = GetActiveTitle(i)
		local qID = type(GetActiveQuestID) == "function" and GetActiveQuestID(i) or nil
		local qTag, qTint = W.QuestRowMeta(qID, nil)
		defs[#defs + 1] = { mark = Yes(done) and "?" or "-", text = title, faint = Yes(IsActiveQuestTrivial(i)),
			why = qTag, markTint = qTint,
			act = function() Mine(SelectActiveQuest, i) end }
	end
	local afterActive = #defs > 0
	for i = 1, GetNumAvailableQuests() do
		local trivial, frequency, isRepeatable, isLegendary, id = GetAvailableQuestInfo(i)
		local note = Ask.Noted(id)
		local pass = Ask.Passed(id, note)
		local qTag, qTint = W.QuestRowMeta(id, { frequency = frequency, isRepeatable = isRepeatable, isLegendary = isLegendary })
		defs[#defs + 1] = { mark = "!", text = GetAvailableTitle(i), faint = Yes(trivial) or pass, note = note,
			why = (not note) and qTag or nil, markTint = qTint, pass = pass,
			gap = (afterActive and i == 1) and 10 or nil,
			act = function() Mine(SelectAvailableQuest, i) end }
	end
	Lead(defs)
	return Buttons(nil, GOODBYE)
end

function Answer.detail()
	QuestTitle(true)
	W.ShowPortraitCallout("detail")
	local goal = GetObjectiveText()
	local hasGoal = issecretvalue(goal) or (goal and goal ~= "")
	local waypoint = W.WaypointText()
	local timer = W.QuestTimerText()
	local group = GetSuggestedGroupSize()
	local hasGroup = group and not issecretvalue(group) and group > 0
	local cSpell, cName, cIcon, cDone = W.CriteriaSpell()
	local hasList = false
	for _, entry in ipairs(C_QuestLog.GetQuestObjectives(GetQuestID()) or {}) do
		if issecretvalue(entry.text) or (entry.text and entry.text ~= "") then hasList = true break end
	end
	local hasObj = hasGoal or waypoint ~= nil or timer ~= nil or hasGroup or hasList or cSpell ~= nil
	if s.make == "window" and hasObj then
		Caption("OBJECTIVES", QUEST_OBJECTIVES or "Quest Objectives")
	end
	if waypoint then Para(waypoint, C.alert, 13) end
	if hasGoal then Para(goal) end
	if timer then Para(timer, C.alert, 13) end
	if hasGroup then Para(("Suggested group: %d"):format(group), C.alert, 13) end
	Goals()
	if cSpell then W.ShowCriteriaSpell(cSpell, cName, cIcon, cDone) end
	if s.make ~= "window" or hasObj then ui.y = ui.y + 8 end
	Rewards(false)
	Seal()
	local auto = QuestGetAutoAccept()
	return Buttons({ text = auto and "Okay" or "Accept", space = true,
		say = auto and "You already have this quest." or "Accepts the quest.", act = function()
		PlaySound(SOUNDKIT.IG_QUEST_LIST_SELECT)
		if QuestFlagsPVP() then
			-- (In gamepad mode the game's own question is never shown from here: UI.GamePopupShow. Asked on Accept.)
			if not UI.GamePopupShow("CONFIRM_ACCEPT_PVP_QUEST") then
				UI.Confirm(ui.buttons[1], CONFIRM_ACCEPT_PVP_QUEST, ACCEPT, function() Mine(AcceptQuest) end)
			end
		elseif auto then
			Mine(AcknowledgeAutoAcceptQuest)
		else
			Mine(AcceptQuest)
		end
	end }, not auto and { text = "Decline", act = Close, say = "Turns the quest down." } or nil)
end

function Answer.progress()
	QuestTitle()
	local waypoint = W.WaypointText()
	local timer = W.QuestTimerText()
	local cSpell, cName, cIcon, cDone = W.CriteriaSpell()
	if s.make == "window" then
		local anyObj = cSpell ~= nil or waypoint ~= nil or timer ~= nil
		if not anyObj then
			for _, entry in ipairs(C_QuestLog.GetQuestObjectives(GetQuestID()) or {}) do
				if issecretvalue(entry.text) or (entry.text and entry.text ~= "") then anyObj = true break end
			end
		end
		if anyObj then Caption("OBJECTIVES", QUEST_OBJECTIVES or "Quest Objectives") end
	end
	if waypoint then Para(waypoint, C.alert, 13) end
	if timer then Para(timer, C.alert, 13) end
	Goals()
	if cSpell then W.ShowCriteriaSpell(cSpell, cName, cIcon, cDone) end
	local list = {}
	if not C_QuestOffer.GetHideRequiredItems() then
		for i = 1, GetNumQuestItems() do
			if IsQuestItemHidden(i) == 0 then
				local name, texture, number, quality = GetQuestItemInfo("required", i)
				local link = GetQuestItemLink("required", i)
				list[#list + 1] = { icon = texture, name = name, count = number, quality = quality, link = link,
					compare = true, tip = QuestTip("required", i) }
			end
		end
		local reqCur = type(GetNumQuestCurrencies) == "function" and GetNumQuestCurrencies() or 0
		if not issecretvalue(reqCur) and reqCur > 0 and C_QuestOffer and C_QuestOffer.GetQuestRequiredCurrencyInfo then
			for i = 1, reqCur do
				local ci = C_QuestOffer.GetQuestRequiredCurrencyInfo(i)
				if ci and ci.currencyID then
					list[#list + 1] = {
						icon = ci.texture, name = ci.name, count = ci.requiredAmount, quality = ci.quality,
						sub = s.make == "window" and "Currency" or nil,
						tip = function(tip)
							if tip.SetQuestCurrency then tip:SetQuestCurrency("required", i)
							elseif tip.SetCurrencyByID then tip:SetCurrencyByID(ci.currencyID) end
						end,
					}
				end
			end
		end
	end
	if #list > 0 then
		if ui.y > 0 then ui.y = ui.y + 8 end
		Caption("BRING", TURN_IN_ITEMS or "Required items:")
		Tiles(list)
	end
	local cost = GetQuestMoneyToGet()
	local short = cost > 0 and cost > GetMoney()
	if cost > 0 then Para("Costs " .. UI.Money(cost), short and C.bad or C.alert, 13) end
	Seal()
	local ready = IsQuestCompletable() and not short
	return Buttons({ text = "Continue", space = true, off = not ready, say = "Hands over what the quest asks for.",
		wait = short and "Not enough gold." or "Bring everything the quest asks for first.", act = function()
		PlaySound(SOUNDKIT.IG_QUEST_LIST_OPEN)
		Mine(CompleteQuest)
	end }, GOODBYE)
end

function Answer.reward()
	QuestTitle()
	W.ShowPortraitCallout("reward")
	Rewards(true)
	local cost = GetQuestMoneyToGet()
	local short = cost > 0 and cost > GetMoney()
	if cost > 0 then Para("Costs " .. UI.Money(cost), short and C.bad or C.alert, 13) end
	Seal()
	local choices = GetNumQuestChoices()
	local pick = choices == 1 and 1 or s.choice
	-- A cost is paid with a click, never with Space.
	return Buttons({ text = "Complete", space = cost == 0, off = (choices > 1 and s.choice == 0) or short, explain = cost > 0,
		say = cost > 0 and "Pays the cost and hands the quest in." or "Hands the quest in.",
		wait = short and "Not enough gold." or "Choose a reward first.", act = function()
		Mine(GetQuestReward, pick)
	end }, GOODBYE)
end

-- The speech

local function Pips()
	local count = #s.pages
	local many = count > 1
	for i, pip in ipairs(ui.pips) do
		pip:SetShown(many and i <= count)
		local lit = i == s.page
		UI.Tint(pip.art, lit and Theme.light or INK.grey)
		pip.halo:SetShown(lit)
	end
	ui.back:SetShown(many)
	ui.next:SetShown(many)
	if many then
		ui.next:ClearAllPoints()
		ui.next:SetPoint("CENTER", ui.foot, "LEFT", 18 + PIP * min(count, PIPS) + 12, 0)
	end
	UI.Tint(ui.next.art, s.page < count and C.head or C.dim)
end

-- The hint: the key that reads on, at the pips; once all is read, the key that gives the page's answer,
-- at the right of the buttons. A lead row carries Space's cap itself, so the hint stands down for it.
local function Hint()
	local word, reading
	-- (In the window a single page has no controls' row to stand Read on in: W.Turns.)
	if (s.revealing or s.page < #s.pages) and not (s.make == "window" and not W.Turns()) then
		word, reading = "Read on", true
	elseif not s.lead and ui.space and s.make ~= "window" then
		-- (In the window the button Space gives says so itself: W.Foot.)
		word = ui.space.text:GetText()
	end
	ui.hint:SetShown(word ~= nil)
	ui.hint.reading = reading == true
	-- Skip's cap stands beside Read on while there is reading left to skip.
	ui.skip:SetShown(reading == true)
	-- One cap for Space: the lead row wears it only once Space gives the row.
	if s.lead and ui.rows[s.lead] then ui.rows[s.lead].cap:SetShown(not reading) end
	ui.hintText:SetText(word or "")
	ui.hint:ClearAllPoints()
	ui.hintText:ClearAllPoints()
	-- At the pips a key's size; beside the buttons one of them.
	if reading then ui.hint:Size(KEY.h, KEY.font, KEY.pad) else ui.hint:Size(BUTTON_H, KEY.hintFont, KEY.hintPad) end
	if reading then
		local many = #s.pages > 1
		ui.hint:SetPoint("LEFT", ui.foot, "LEFT", many and (18 + PIP * min(#s.pages, PIPS) + 30) or -2, 0)
		ui.hintText:SetPoint("LEFT", ui.hint, "RIGHT", 7, 0)
	else
		ui.hintText:SetPoint("RIGHT", ui.body, "TOPRIGHT", 0, -((ui.space and ui.space.ay) or 0) - BUTTON_H / 2)
		ui.hint:SetPoint("RIGHT", ui.hintText, "LEFT", -7, 0)
	end
	-- Moved: its face is the gradient's color where it stands now.
	ui.hint:Look("lit")
	-- In the window, the foot makes room for it (or lets it go) again.
	if s.make == "window" and s.open then W.Foot() end
end

-- The glow behind the head, settled after the words.
local function Hush()
	local from = ui.sealLight:GetAlpha()
	Tween("hush", 0.5, function(k) ui.sealLight:SetAlpha(from + (PACE.light - from) * Ease(k)) end)
end

local function Done()
	s.revealing = false
	ui.reader:SetScript("OnUpdate", nil)
	Hush()
	Hint()
	if s.page == 1 then Arrive() end
end

local function Reveal(_, dt)
	s.progress = s.progress + dt * PACE.cps
	s.breath = s.breath + dt
	ui.text:SetAlphaGradient(s.progress, PACE.spread)
	local breath = PACE.lightLow + PACE.lightSpeak * (0.5 - 0.5 * math.cos(2 * math.pi * s.breath / PACE.breath))
	ui.sealLight:SetAlpha(min(1, breath + 0.3 * max(0, 1 - s.breath / PACE.flash)))
	if s.progress >= s.length + PACE.spread then Done() end
end

local function ShowPage(n)
	s.page = n
	local text = s.pages[n]
	Say(ui.text, text)
	s.voiceText = nil
	W.HideWordMark()
	Settle("hush")
	if Readable(text) and s.make ~= "window" then
		s.length, s.progress, s.revealing, s.breath = strlenutf8(text), 0, true, 0
		ui.text:SetAlphaGradient(0, PACE.spread)
		ui.reader:SetScript("OnUpdate", Reveal)
	else
		-- Withheld words, or the window: shown whole at once.
		s.revealing = false
		ui.text:SetAlphaGradient(Readable(text) and max(PACE.whole, strlenutf8(text) + PACE.spread) or PACE.whole, PACE.spread)
		ui.reader:SetScript("OnUpdate", nil)
		Arrive()
	end
	Pips()
	Hint()
end

local function Finish()
	s.progress = s.length + PACE.spread
	ui.text:SetAlphaGradient(s.progress, PACE.spread)
	Done()
end

-- Space, a click on the words or the wheel: the rest of this page, the next page, then (Space alone) the
-- page's answer: the lead row, or the button Space gives. While the game answers the last press, Space
-- is swallowed rather than handed on: it never jumps you mid-talk.
local function Advance(byKey)
	Settle("enter")
	if s.revealing then
		Finish()
		return true
	end
	if not s.arrived then
		Arrive(true)
		return true
	end
	-- Answers still coming in are all in at once, and the key does what it does as well.
	Settle("cascade")
	if s.make == "window" and W.book and W.bookAt < #W.book then
		W.BookShow(W.bookAt + 1, true)
		return true
	end
	if s.make ~= "window" and s.page < #s.pages then
		ShowPage(s.page + 1)
		return true
	end
	if not byKey then return false end
	local lead = s.lead and ui.rows[s.lead]
	local gives = (lead and not lead.off and lead) or ui.space
	if not gives then return false end
	if not Busy() then gives:Click() end
	return true
end

-- Shift+Space, or a click on the Skip cap: the last page whole, the answers in, and the page's answer
-- given as Space gives it. The reading is skipped, never the talk: the dialog is seen, and a reward to
-- choose is asked about as ever.
local function Skip()
	Settle("enter")
	if s.make == "window" and W.book and W.bookAt < #W.book then
		W.BookShow(#W.book, false)
	elseif #s.pages > 0 and s.page < #s.pages then
		ShowPage(#s.pages)
	end
	if s.revealing then Finish() end
	Arrive(true)
	Settle("cascade")
	return Advance(true)
end

-- Backspace, a right-click on the words or the wheel: the page before, or this one again from the start.
local function Back()
	Settle("enter")
	if s.make == "window" and W.book then
		if W.bookAt <= 1 then return false end
		W.BookShow(W.bookAt - 1, true)
		return true
	end
	if #s.pages == 0 or not Readable(s.pages[s.page]) then return false end
	ShowPage(max(1, s.page - 1))
	return true
end

local function Pick(n)
	if s.choices > 0 then
		if n > s.choices then return false end
		Choose(n)
		return true
	end
	-- A number with a row to it is the dialog's, even while the game answers the last press or the row
	-- can't be picked: handed on, it would press an action bar.
	local row = ui.rows[n]
	if n > s.rows or not row then return false end
	if not s.arrived then Arrive(true) end
	if not (row.off or Busy()) then row:Click() end
	return true
end

-- The answers come in after the first page is read (or at once when asked for), one after another, each
-- rising into its place.
function Arrive(now)
	if s.arrived then
		if now then Settle("cascade") end
		return
	end
	s.arrived = true
	local list = ui.arrivals
	for _, frame in ipairs(list) do
		if frame.mouse then Touchable(frame, true) end
	end
	local total = PACE.cascade + PACE.stagger * max(0, #list - 1)
	Tween("cascade", total, function(k)
		local t = k * total
		for i, frame in ipairs(list) do
			local e = Ease((t - (i - 1) * PACE.stagger) / PACE.cascade)
			frame:SetAlpha((frame.dim or 1) * e)
			if frame.ax then Place(frame, PACE.lift * (1 - e)) end
		end
	end)
	if now then Settle("cascade") end
end

-- The head

-- Who speaks: a quest page's "questnpc", a gossip page's "npc", either standing in for the other.
function Talk.Speaker(kind)
	local order = kind == "gossip" and { "npc", "questnpc" } or { "questnpc", "npc" }
	for _, unit in ipairs(order) do
		local exists = UnitExists(unit)
		if not issecretvalue(exists) and exists then return unit end
	end
end

-- The camera on the model once it has one: head and shoulders, turned a little toward the words.
local function Frame()
	if s.make == "window" then return W.Camera(ui.model) end
	W.Refocus(ui.model)
	ui.model:SetPortraitZoom(ZOOM)
	ui.model:SetRotation(TURN)
	ui.model:SetLight(true, W.Light())
end

-- Asked while the model is shown: hidden, it neither takes a unit nor keeps one.
local function Face()
	if not (s.kind and ui.model:IsVisible()) then return end
	local unit = Talk.Speaker(s.kind)
	local shown = false
	if unit then
		local withheld = C_Secrets.ShouldUnitIdentityBeSecret(unit)
		if not issecretvalue(withheld) and not withheld then
			local ok, set = pcall(ui.model.SetUnit, ui.model, unit)
			shown = ok and (issecretvalue(set) or set ~= false)
		end
	end
	if not shown then
		local pDisplay = W.QuestPortrait(s.kind)
		if pDisplay == -1 then
			local ok, set = pcall(ui.model.SetUnit, ui.model, "player")
			shown = ok and (issecretvalue(set) or set ~= false)
		elseif pDisplay and pDisplay > 0 and ui.model.SetDisplayInfo then
			local ok = pcall(ui.model.SetDisplayInfo, ui.model, pDisplay)
			shown = ok == true
		end
	end
	if shown then
		Frame()
	else
		ui.model:ClearModel()
	end
	ui.face = shown and (unit or "portrait") or nil
	ui.emblem:SetShown(not shown)
	if W.emblem then W.emblem:SetShown(not shown) end
end

local function Measure(text)
	ui.text:SetText(text)
	local tall = ui.text:GetStringHeight()
	return issecretvalue(tall) and 0 or tall
end

-- Hides what the last page used.
local function Clear()
	for _, pool in ipairs({ ui.rows, ui.tiles, ui.chips, ui.lines, ui.caps, ui.goals,
		ui.capTags or {}, ui.capRules or {}, ui.gainPills or {} }) do
		for _, region in pairs(pool) do region:Hide() end
	end
	ui.money:Hide()
	ui.xp:Hide()
	if ui.sign then ui.sign:Hide() end
	s.rows, s.tiles, s.chips, s.lines, s.caps, s.goals, s.choices = 0, 0, 0, 0, 0, 0, 0
	s.lead, s.service, ui.space, s.steered = nil, nil, nil, false
	ui.y = 0
	wipe(ui.arrivals)
end

-- The answers alone (a choice made, an item loaded); the words stay where they are.
local function Fill()
	Clear()
	local buttons = Answer[s.kind]()
	if s.rows > 0 then ui.rows[s.rows].rule:Hide() end
	local need = ui.y + (buttons and 12 or 0)
	Hint()
	return need
end

-- The mark in the ring at the plaque's head: what this talk is about.
local function Mark(kind)
	local mark, color = nil, C.alert
	if kind == "detail" then
		mark = "!"
	elseif kind == "reward" then
		mark = "?"
	elseif kind == "progress" then
		mark = "?"
		if not IsQuestCompletable() then color = C.dim end
	else
		local offered, ready, going = false, false, false
		for i = 1, s.rows do
			local kind = ui.rows[i].kind
			if kind == "!" then offered = true elseif kind == "?" then ready = true elseif kind == "-" then going = true end
		end
		if offered then mark = "!" elseif ready then mark = "?" elseif going then mark, color = "?", C.dim end
	end
	local glyph = (kind == "gossip" and s.service and OPTIONS.service[s.service] and OPTIONS.service[s.service].glyph) or "talk"
	glyph = OPTIONS.signAlias[glyph] or glyph
	ui.mark:SetShown(mark ~= nil)
	ui.glyph:SetShown(mark == nil)
	if mark == nil and ui.glyphName ~= glyph then
		ui.glyphName = glyph
		if Shy.Art.Set(ui.glyph, glyph, 16) then
			UI.Tint(ui.glyph, INK.white, 1)
		else
			Shy.Hover.Glyph(ui.glyph, glyph)
			UI.Tint(ui.glyph, C.hot)
		end
	end
	ui.mark:SetText(mark or "")
	UI.Ink(ui.mark, color)
	if W.mark then W.Mark(mark, color, glyph) end
end

-- The words' height follows the longest page, so nothing jumps between pages; the answers hang under.
-- The box is sized to what its page needs (the words' room is the tallest page's, so the answers never
-- jump between pages) and the HUD clamps it to the screen holding its top, so a tall page lifts the whole
-- stage rather than running off the foot. Sideways, every line of words has the column's width or an
-- ellipsis (rows wrap to two lines, a title, a name, an item's name and an objective are cut or wrapped),
-- so nothing runs past the column or off the screen.
local function Fit(answerNeed)
	if s.make == "window" then return W.Fit(answerNeed) end
	-- The controls' row: its middle, so Space's key stands SPEECH.clear under the words' last line.
	local foot = TEXT_Y + max(SPEECH.least, ui.textTall) + KEY.h / 2 + SPEECH.clear
	ui.foot:SetPoint("TOPLEFT", ui.box, "TOPLEFT", TEXT_X, -foot)
	ui.reader:SetHeight(foot - TEXT_Y + 20)
	ui.rule:SetPoint("TOPLEFT", ui.box, "TOPLEFT", TEXT_X, -(foot + SPEECH.rule))
	ui.body:SetPoint("TOPLEFT", ui.box, "TOPLEFT", TEXT_X, -(foot + SPEECH.body))
	Mark(s.kind)
	Shy.HUD.Resize(ui.box, WIDTH, max(2 * R, foot + SPEECH.body + answerNeed + 12))
end

function Talk.Refresh()
	if not (s.open and s.kind) then return end
	Fit(Fill())
end

local Build

local function Words(kind)
	if kind == "gossip" then return C_GossipInfo.GetText() end
	if kind == "greeting" then return GetGreetingText() end
	if kind == "detail" then return GetQuestText() end
	if kind == "progress" then return GetProgressText() end
	return GetRewardText()
end

local function Name(unit)
	local name = unit and UnitName(unit)
	if not name or (not issecretvalue(name) and name == "") then
		local _, _, pName = W.QuestPortrait(s.kind)
		if pName then name = pName end
	end
	Say(ui.name, name)
	local wide = ui.name:GetStringWidth()
	if issecretvalue(wide) or not wide then wide = 120 end
	-- A name longer than the column is cut with an ellipsis rather than run off the plaque's end.
	local room = TEXT_W - 60
	ui.name:SetWidth(wide > room and room or 0)
	wide = min(wide, room)
	ui.strip:SetWidth(16 + wide + 20)
	ui.plaque:SetShown(s.make ~= "window" and (issecretvalue(name) or name ~= nil))
	if s.make == "window" then W.Name(name) end
end

local function Render()
	Build()
	W.Make(s.make)
	W.Page()
	if s.make == "window" then W.PreparePaper() end
	local kind = s.kind
	Name(Talk.Speaker(kind))
	local words = Words(kind)
	s.rawWords = words
	s.pages = Pages(words)
	-- The page's words are up: its line may be said, though the talk left this page a moment ago.
	s.said = Readable(words) and words or nil
	Shy.Voice.Opened(s.said, kind)
	ui.textTall = 0
	for _, page in ipairs(s.pages) do ui.textTall = max(ui.textTall, Measure(page)) end
	s.choice, s.busy, s.arrived = 0, nil, false
	s.suggested, s.why, s.other = false, nil, nil
	s.voiced, s.voicing = 1, nil
	Settle("cascade")
	local need = Fill()
	if s.make == "window" then
		Fit(need)
	else
		ShowPage(1)
		if #s.pages == 0 then Arrive() end
		Fit(need)
	end
	s.shownGen = s.gen
	if ui.box:IsVisible() then Face() end
	-- The voice: none of this page's yet, its key down until one begins; or none to come.
	ui.Missing()
	-- A new page: the gamepad starts again where it should on it (W.PadStart). Not as its answers change (a reward
	-- picked): the pad stays where you took it.
	if s.make == "window" and W.win then UI.PadFirst(W.win, W.PadStart) end
end

-- Where the gamepad starts on a page: where Space goes, when Space leads a row (a quest to hand in or take, or the
-- line an addon asked for) or an addon steered the page (its guide passed the offers by: Space says Goodbye, and so
-- does the pad). Else, nothing chosen for you, the first answer, then the page's own button (Accept, Complete).
function W.PadStart()
	local lead = s.lead and ui.rows[s.lead]
	if lead and not lead.off and lead:IsVisible() then return lead end
	if s.steered and ui.space and ui.space:IsVisible() then return ui.space end
	for i = 1, s.rows do
		local row = ui.rows[i]
		if row and not row.off and row:IsVisible() then return row end
	end
	return ui.space or (ui.buttons[1] and ui.buttons[1]:IsVisible() and ui.buttons[1]) or nil
end

-- The entrance: the stage comes up with a gleam running once along its line, the seal out of the dark,
-- the plaque after it, the words with their reveal.
local function Unfurl(k)
	local t = k * PACE.enter
	ui.stage:SetAlpha(Ease(t / 0.3))
	ui.seal:SetAlpha(Ease(t / 0.35))
	ui.under:SetAlpha(Ease(t / 0.35))
	ui.plaque:SetAlpha(Ease((t - 0.25) / 0.3))
	ui.reader:SetAlpha(Ease((t - 0.3) / 0.3))
	local run = (t - 0.1) / 0.5
	ui.gleam:SetAlpha(k < 1 and max(0, math.sin(math.pi * max(0, min(1, run)))) or 0)
	local wide = UIParent:GetWidth()
	if issecretvalue(wide) then wide = 1600 end
	ui.gleam:ClearAllPoints()
	ui.gleam:SetPoint("CENTER", ui.line, "LEFT", wide * max(0, min(1, run)), 0)
end

local function Open()
	if s.leaving then
		s.leaving = nil
		Settle("leave")
	end
	if s.open then return end
	s.open = true
	-- When this talk began: its voice is the lines begun since, hushed as it ends (Shut).
	s.talkAt = s.pageAt
	if s.make == "window" then return W.Open() end
	ui.box:SetAlpha(1)
	Shy.HUD.Update(ui.box)
	ui.stage:SetShown(ui.box:IsShown())
	ui.under:SetShown(ui.box:IsShown())
	ui.keys:SetShown(not InCombatLockdown())
	-- Still: nothing behind the dialog comes back under the cursor; windows and tooltips stay solid.
	I.Quiet("talk", true, ui.box, true)
	Face()
	Tween("enter", PACE.enter, Unfurl)
	PlaySound(SOUNDKIT.IG_QUEST_LIST_OPEN)
end

-- soft: it fades out over a moment; otherwise it is gone at once (the talk ended under it, or another window
-- takes its place).
-- The talk's voice ends with it: walked away from, left or answered, the line stops. A talk the dialog never
-- stood in for (an instant turn-in, the game's own windows) is no business of this, so its voice plays on.
local function Shut(soft, quiet)
	if not s.open then return end
	s.open, s.shownGen = false, nil
	if s.talkAt then Shy.Voice.Hush(s.talkAt, s.said) end
	s.talkAt = nil
	s.revealing = false
	W.HideWordMark()
	ui.reader:SetScript("OnUpdate", nil)
	ui.keys:Hide()
	I.Quiet("talk", false)
	-- (quiet: another window takes its place, Talk.Yield: nothing closed to the ear)
	if not quiet then PlaySound(SOUNDKIT.IG_QUEST_LIST_CLOSE) end
	Settle()
	-- What the talk is worn in: the stage's dialog, or the window.
	local shell = s.make == "window" and W.win or ui.box
	if soft then
		local token = {}
		s.leaving = token
		Tween("leave", PACE.leave, function(k)
			shell:SetAlpha(1 - Ease(k))
			if shell == ui.box then
				ui.stage:SetAlpha(1 - Ease(k))
				ui.under:SetAlpha(1 - Ease(k))
			end
		end)
		C_Timer.After(PACE.leave, function()
			if s.leaving ~= token then return end
			s.leaving = nil
			Shy.HUD.Update(shell)
		end)
	else
		s.leaving = nil
		-- Hiding it puts away a tooltip of ours (OnHide).
		Shy.HUD.Update(shell)
	end
end

-- Keys: Space reads on, Shift+Space skips, Backspace goes back, 1-9 pick; everything else (Esc included)
-- goes on to the game. Key propagation can't be changed in combat, so the frame that takes keys is down
-- while in one. It takes the keyboard once, at load, out of combat.
local function OnKey(self, key)
	local used = false
	local typing = GetCurrentKeyBoardFocus()
	if key == "SPACE" and not typing and IsShiftKeyDown() and not (IsControlKeyDown() or IsAltKeyDown()) then
		used = Skip()
	elseif not (IsModifierKeyDown() or typing) then
		if key == "SPACE" then
			used = Advance(true)
		elseif key == "BACKSPACE" then
			used = Back()
		elseif DIGITS[key] then
			used = Pick(DIGITS[key])
		end
	end
	self:SetPropagateKeyboardInput(not used)
end

ui.keys = CreateFrame("Frame", nil, UIParent)
ui.keys:Hide()
ui.keys:EnableKeyboard(true)
ui.keys:SetScript("OnKeyDown", OnKey)

local function Chevron(parent, flip)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(14, 14)
	b.art = Art(b, "TalkChevron", "ARTWORK", 0, C.dim)
	b.art:SetSize(12, 12)
	b.art:SetPoint("CENTER")
	if flip then b.art:SetTexCoord(1, 0, 0, 1) end
	b:SetScript("OnEnter", function(self) UI.Tint(self.art, C.hot) end)
	b:SetScript("OnLeave", function(self) UI.Tint(self.art, self.lit and C.head or C.dim) end)
	return b
end

-- The stage: a wash over the foot of the screen that follows the box's line and spans the screen.
local function BuildStage(box)
	local stage = CreateFrame("Frame", nil, UIParent)
	ui.stage = stage
	stage:SetFrameStrata("MEDIUM")
	stage:SetFrameLevel(6)   -- over the head's frame (level 2): a level of 0 or 1 is clamped and ties are drawn in creation order
	stage:SetIgnoreParentAlpha(true)
	stage:SetPoint("TOPLEFT", UIParent, "TOPLEFT")
	stage:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT")
	stage:Hide()
	-- The line: where the wash's top edge lies, level with the seal's foot.
	local line = CreateFrame("Frame", nil, stage)
	ui.line = line
	line:SetHeight(1)
	line:SetPoint("LEFT", UIParent, "LEFT")
	line:SetPoint("RIGHT", UIParent, "RIGHT")
	line:SetPoint("TOP", box, "TOP", 0, -LINE)
	-- The world darkens toward the line, and at the foot's left corner.
	local dusk = stage:CreateTexture(nil, "BACKGROUND", nil, -8)
	dusk:SetColorTexture(1, 1, 1, 1)
	dusk:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.28), CreateColor(0, 0, 0, 0))
	dusk:SetPoint("BOTTOMLEFT", line, "TOPLEFT")
	dusk:SetPoint("BOTTOMRIGHT", line, "TOPRIGHT")
	dusk:SetHeight(STAGE.vignette)
	local corner = Art(stage, "Glow", "BACKGROUND", -7, INK.black, 0.3)
	corner:SetSize(700, 700)
	corner:SetPoint("CENTER", line, "LEFT", 0, -100)
	-- The wash: its fade over the line, then solid to the foot of the screen, with frost over both.
	local fade = Art(stage, "TalkStage", "BACKGROUND", -6, C.panel, 0.86)
	fade:SetPoint("TOPLEFT", line, "TOPLEFT", 0, STAGE.up)
	fade:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, STAGE.up)
	fade:SetHeight(STAGE.up + STAGE.down)
	local floor = stage:CreateTexture(nil, "BACKGROUND", nil, -6)
	UI.Paint(floor, C.panel, 0.86)
	floor:SetPoint("TOPLEFT", fade, "BOTTOMLEFT")
	floor:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT")
	local frost = stage:CreateTexture(nil, "BACKGROUND", nil, -5)
	UI.Frost(frost)
	frost:SetAlpha(0.25)
	frost:SetPoint("TOPLEFT", fade, "TOPLEFT")
	frost:SetPoint("BOTTOMRIGHT", floor, "BOTTOMRIGHT")
	local mask = stage:CreateMaskTexture()
	mask:SetTexture(MEDIA .. "TalkStageMask", "CLAMP", "CLAMP")
	mask:SetAllPoints(fade)
	frost:AddMaskTexture(mask)
	-- Under the line a darker band; the line itself the accent as light, falling onto both sides.
	local shade = Art(stage, "TalkStageShade", "BACKGROUND", -4)
	shade:SetPoint("TOPLEFT", line, "TOPLEFT")
	shade:SetPoint("TOPRIGHT", line, "TOPRIGHT")
	shade:SetHeight(STAGE.shade)
	local glow = Light(stage, "TalkStageGlow", "BORDER", 0)
	glow:SetPoint("TOPLEFT", line, "TOPLEFT", 0, STAGE.glowUp)
	glow:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, STAGE.glowUp)
	glow:SetHeight(STAGE.glowUp + STAGE.glowDown)
	glow:SetAlpha(0.1)
	local light = Light(stage, "TalkStageLight", "BORDER", 1)
	light:SetPoint("TOPLEFT", line, "TOPLEFT", 0, 1.5)
	light:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, 1.5)
	light:SetHeight(STAGE.light)
	ui.gleam = Light(stage, "TalkGleam", "ARTWORK", 0, Theme.light)
	ui.gleam:SetSize(128, 16)
	ui.gleam:SetPoint("CENTER", line, "LEFT", 0, 0)
	ui.gleam:SetAlpha(0)
	box:HookScript("OnShow", function() stage:Show() end)
	box:HookScript("OnHide", function() stage:Hide() end)
	-- A dialog's ground, not a piece of the HUD: as solid whatever the Background setting.
	stage.wash, stage.floor, stage.light = fade, floor, light
	-- (Its other pieces by name, for a look that dresses the stage its own way: Stage.lua.)
	stage.art = { frost = frost, shade = shade, glow = glow }
	return stage
end

local function BuildSeal(box)
	-- The head: no window round it. The speaker stands behind the stage, head and chest rising out of its line, the
	-- model's frame cut at the line so the body goes down behind the seam; a soft glow of the accent behind the head
	-- is its light. The seal is the place it stands (the dialog is held there to move it).
	local seal = CreateFrame("Frame", nil, box)
	ui.seal = seal
	seal:SetSize(2 * R, 2 * R)
	seal:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
	seal:SetFrameLevel(box:GetFrameLevel() + 4)
	-- A frame of its own beside the stage, a strata over it (a child would draw under the dialog's own ground).
	local under = CreateFrame("Frame", nil, UIParent)
	ui.under = under
	under:SetFrameStrata("HIGH")
	under:SetFrameLevel(box:GetFrameLevel() + 5)
	under:SetIgnoreParentAlpha(true)
	under:SetPoint("BOTTOMLEFT", box, "TOPLEFT", FIGURE.left, -LINE)
	under:SetPoint("BOTTOMRIGHT", box, "TOPLEFT", NAME_X - FIGURE.clear, -LINE)
	under:SetHeight(FIGURE.tall)
	under:Hide()
	box:HookScript("OnShow", function() under:Show() end)
	box:HookScript("OnHide", function() under:Hide() end)
	-- The glow behind the head, breathing while the words are said: its own frame holds it soft.
	local glow = CreateFrame("Frame", nil, under)
	glow:SetAllPoints()
	glow:SetAlpha(FIGURE.glow)
	ui.sealLight = Light(glow, "Glow", "BACKGROUND", -6)
	ui.sealLight:SetSize(STAGE.halo, STAGE.halo)
	ui.sealLight:SetPoint("CENTER", seal, "CENTER", 0, FIGURE.headY)
	ui.sealLight:SetAlpha(PACE.light)
	ui.model = CreateFrame("PlayerModel", nil, under)
	ui.model:SetAllPoints()
	ui.model:SetFrameLevel(box:GetFrameLevel() + 5)
	ui.model:SetKeepModelOnHide(true)
	ui.model:SetScript("OnShow", Face)
	ui.model:SetScript("OnModelLoaded", Frame)
	ui.model:HookScript("OnSizeChanged", function() W.QueueRefocus() end)
	W.TrackModel(ui.model)
	local rim = CreateFrame("Frame", nil, seal)
	ui.rim = rim
	rim:SetPoint("BOTTOMLEFT", seal, "LEFT", 0, -2)
	rim:SetPoint("TOPRIGHT")
	rim:SetFrameLevel(seal:GetFrameLevel() + 2)
	-- A notice, a book or anything else with no head: a painted note, standing over the line.
	ui.emblem = rim:CreateTexture(nil, "ARTWORK", nil, 0)
	if Shy.Art.Set(ui.emblem, "note", 54) then
		UI.Tint(ui.emblem, INK.white, 0.9)
	else
		Shy.Hover.Glyph(ui.emblem, "note")
		UI.Tint(ui.emblem, C.head, 0.55)
		ui.emblem:SetSize(64, 64)
	end
	ui.emblem:SetPoint("CENTER", seal, "CENTER", 0, 50)
	ui.emblem:Hide()
	-- The head is where the dialog is held to move it.
	rim:EnableMouse(true)
	Shy.HUD.DragHandle(box, rim)
	seal.art = {}
	return seal
end

local function BuildPlaque(box)
	-- The name on the family's plaque, pinned on the line out of the seal, the talk's mark in a ring at
	-- its head.
	local plaque = CreateFrame("Frame", nil, box)
	ui.plaque = plaque
	plaque:SetSize(1, PLAQUE_H)
	plaque:SetPoint("LEFT", box, "TOPLEFT", NAME_X, -NAME_Y)
	-- Over the seal's ring (its rim frame, the seal's level + 2): the ring at the plaque's head lies on it.
	plaque:SetFrameLevel(ui.rim:GetFrameLevel() + 2)
	ui.strip = Art(plaque, "HoverPlaqueMid", "ARTWORK", 0, Theme.skin.metal)
	ui.strip:SetPoint("TOPLEFT", RING * 0.2, 0)   -- tucked under the ring at its head: no gap between them
	ui.strip:SetSize(120, PLAQUE_H)
	local tip = Art(plaque, "HoverPlaqueEnd", "ARTWORK", 0, Theme.skin.metal)
	tip:SetPoint("TOPLEFT", ui.strip, "TOPRIGHT")
	tip:SetSize(PLAQUE_END, PLAQUE_H)
	local gloss = plaque:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(gloss, UI.GLOSS)
	gloss:SetPoint("TOPLEFT", ui.strip, "TOPLEFT", 2, -2)
	gloss:SetPoint("TOPRIGHT", ui.strip, "TOPRIGHT", 2, -2)
	gloss:SetHeight(PLAQUE_H / 2 - 2)
	gloss:SetAlpha(0.18)
	ui.name = Shadowed(plaque:CreateFontString(nil, "OVERLAY"))
	ui.name:SetFontObject(UI.NameFont(UI.TYPE.lead))
	UI.Ink(ui.name, C.head)
	ui.name:SetPoint("LEFT", ui.strip, "LEFT", 22, -0.8)
	ui.name:SetWordWrap(false)
	local shade = Art(plaque, "TalkRingShade", "ARTWORK", 1, INK.black, 0.8)
	shade:SetSize(RING * 1.48, RING * 1.48)
	shade:SetPoint("CENTER", plaque, "LEFT", -12 + RING / 2, 0)
	local ring = Art(plaque, "TalkRing", "ARTWORK", 2, Theme.skin.metal)
	ui.ring = ring
	ring:SetSize(RING, RING)
	ring:SetPoint("CENTER", shade, "CENTER")
	ui.mark = Shadowed(plaque:CreateFontString(nil, "OVERLAY"))
	UI.TitleFace(ui.mark, UI.TYPE.badge)
	UI.Ink(ui.mark, C.alert)
	Theme.Centre(ui.mark, ring)   -- by its ink: the "!" stands left of its own box
	ui.glyph = plaque:CreateTexture(nil, "OVERLAY")
	if Shy.Art.Set(ui.glyph, "talk", 16) then
		UI.Tint(ui.glyph, INK.white, 1)
	else
		ui.glyph:SetSize(15, 15)
		Shy.Hover.Glyph(ui.glyph, "talk")
		UI.Tint(ui.glyph, C.hot)
	end
	ui.glyph:SetPoint("CENTER", ring, "CENTER", 0, 0)
	ui.glyph:Hide()
	plaque.art = { tip = tip, gloss = gloss, strip = ui.strip }
	return plaque
end

local function BuildSpeech(box)
	-- The words: a click reads on, a right-click goes back, the wheel turns pages.
	local reader = CreateFrame("Frame", nil, box)
	ui.reader = reader
	reader:SetPoint("TOPLEFT", box, "TOPLEFT", TEXT_X - 12, -(TEXT_Y - 6))
	reader:SetSize(TEXT_W + 30, 120)
	reader:SetFrameLevel(box:GetFrameLevel() + 2)
	reader:EnableMouse(true)
	reader:EnableMouseWheel(true)
	reader:SetScript("OnMouseUp", function(_, button)
		if button == "LeftButton" then Advance(false) elseif button == "RightButton" then Back() end
	end)
	reader:SetScript("OnMouseWheel", function(_, delta)
		if delta > 0 then Back() else Advance(false) end
	end)
	local text = Shadowed(reader:CreateFontString(nil, "OVERLAY"))
	text:SetFontObject(UI.TextFont(math.floor(16 * I.TextSize() + 0.5)))
	UI.Ink(text, C.text)
	text:SetPoint("TOPLEFT", box, "TOPLEFT", TEXT_X, -TEXT_Y)
	text:SetWidth(TEXT_W)
	text:SetJustifyH("LEFT")
	text:SetJustifyV("TOP")
	text:SetSpacing(2)
	text:SetWordWrap(true)
	ui.text = text

	-- Their foot: back, a pip a page, forward; the key that reads on.
	local foot = CreateFrame("Frame", nil, reader)
	ui.foot = foot
	foot:SetSize(TEXT_W, 1)
	foot:SetPoint("TOPLEFT", box, "TOPLEFT", TEXT_X, -200)
	ui.back = Chevron(reader)
	ui.back:SetPoint("CENTER", foot, "LEFT", 4, 0)
	ui.back:SetScript("OnClick", Back)
	ui.pips = {}
	for i = 1, PIPS do
		local pip = CreateFrame("Button", nil, reader)
		pip:SetSize(12, 12)
		pip:SetPoint("CENTER", foot, "LEFT", 18 + (i - 1) * PIP, 0)
		pip.halo = Light(pip, "Glow", "ARTWORK", 0)
		pip.halo:SetSize(16, 16)
		pip.halo:SetPoint("CENTER")
		pip.halo:SetAlpha(0.55)
		pip.art = Art(pip, "TalkPip", "ARTWORK", 1, INK.grey)
		pip.art:SetAllPoints()
		pip:SetScript("OnClick", function()
			Settle("enter")
			if i <= #s.pages and Readable(s.pages[i]) then ShowPage(i) end
		end)
		pip:Hide()
		ui.pips[i] = pip
	end
	ui.next = Chevron(reader, true)
	ui.next.lit = true
	ui.next:SetScript("OnClick", function() Advance(false) end)
	-- Space's key, lit as Space's always is: a click on it is Space.
	ui.hint = Key(reader, "Space")
	UI.PadSkip(ui.hint, true)   -- (a pad's A goes where Space goes already: W.PadStart)
	ui.hint:Fit()
	ui.hint:Look("lit")
	ui.hint:EnableMouse(true)
	ui.hint:SetScript("OnMouseUp", function(self, button)
		if button == "LeftButton" and self:IsMouseOver() then Advance(true) end
	end)
	ui.hintText = Shadowed(reader:CreateFontString(nil, "OVERLAY"))
	ui.hintText:SetFontObject(UI.TextFont(UI.TYPE.body))
	UI.Ink(ui.hintText, C.dim)
	ui.hintText:SetWordWrap(false)
	ui.hint:HookScript("OnShow", function() ui.hintText:Show() end)
	ui.hint:HookScript("OnHide", function() ui.hintText:Hide() end)
	-- Skip's cap, beside Read on: a click on it is Shift+Space.
	ui.skip = Key(reader, "Shift+Space")
	ui.skip:Fit()
	ui.skip:EnableMouse(true)
	ui.skip:SetPoint("LEFT", ui.hintText, "RIGHT", 18, 0)
	ui.skip:Look("idle")
	ui.skip:SetScript("OnMouseUp", function(self, button)
		if button == "LeftButton" and self:IsMouseOver() then Skip() end
	end)
	ui.skipText = Shadowed(reader:CreateFontString(nil, "OVERLAY"))
	ui.skipText:SetFontObject(UI.TextFont(UI.TYPE.body))
	UI.Ink(ui.skipText, C.dim)
	ui.skipText:SetWordWrap(false)
	ui.skipText:SetText("Skip")
	ui.skipText:SetPoint("LEFT", ui.skip, "RIGHT", 7, 0)
	ui.skip:HookScript("OnShow", function() ui.skipText:Show() end)
	ui.skip:HookScript("OnHide", function() ui.skipText:Hide() end)
	ui.skip:Hide()
	-- The voice's key, at the foot's right end while a line of this talk is said or stopped (ui.Voice): a
	-- click stops it, or plays it again; right-click opens the voice menu.
	ui.voice = Key(reader, "Stop voice")
	ui.voice:Fit()
	ui.voice:EnableMouse(true)
	ui.voice:SetPoint("RIGHT", foot, "RIGHT", 0, 0)
	ui.voice:Look("idle")
	ui.voice:SetScript("OnMouseUp", function(self, button)
		if not self:IsMouseOver() then return end
		if button == "LeftButton" then Shy.Voice.Toggle(s.pageAt, s.kind)
		elseif button == "RightButton" then W.VoiceMenu(self) end
	end)
	ui.voice:Hide()
	-- Beside it while the line speaks: a key that ends it, as the voice addon's own Skip does.
	ui.voiceSkip = Key(reader, "Skip voice")
	ui.voiceSkip:Fit()
	ui.voiceSkip:EnableMouse(true)
	ui.voiceSkip:SetPoint("RIGHT", ui.voice, "LEFT", -8, 0)
	ui.voiceSkip:Look("idle")
	ui.voiceSkip:SetScript("OnMouseUp", function(self, button)
		if button == "LeftButton" and self:IsMouseOver() then Shy.Voice.Skip(s.pageAt) end
	end)
	ui.voiceSkip:Hide()
	-- Replay: restarts the current line from its beginning.
	ui.voiceReplay = Key(reader, "Replay")
	ui.voiceReplay:Fit()
	ui.voiceReplay:EnableMouse(true)
	ui.voiceReplay:Look("idle")
	ui.voiceReplay:SetScript("OnMouseUp", function(self, button)
		if button == "LeftButton" and self:IsMouseOver() then Shy.Voice.Replay(s.kind, s.pageAt) end
	end)
	UI.Help(ui.voiceReplay, "Replay voice", "Plays this page's line again from the start.")
	ui.voiceReplay:Hide()
	-- Stop all: shown while additional lines wait in the queue.
	ui.voiceStopAll = Key(reader, "Stop all")
	ui.voiceStopAll:Fit()
	ui.voiceStopAll:EnableMouse(true)
	ui.voiceStopAll:Look("idle")
	ui.voiceStopAll:SetScript("OnMouseUp", function(self, button)
		if button == "LeftButton" and self:IsMouseOver() then Shy.Voice.StopAll() end
	end)
	UI.Help(ui.voiceStopAll, "Stop all", function() return W.QueueTip() end)
	ui.voiceStopAll:Hide()
	-- Report: shown when the current line has a Report action.
	ui.voiceReport = Key(reader, "Report")
	ui.voiceReport:Fit()
	ui.voiceReport:EnableMouse(true)
	ui.voiceReport:Look("idle")
	ui.voiceReport:SetScript("OnMouseUp", function(self, button)
		if not self:IsMouseOver() then return end
		if button == "LeftButton" then Shy.Voice.Report(s.pageAt, s.kind)
		elseif button == "RightButton" and Shy.Voice.HasLogMenu() then Shy.Voice.ShowLogMenu(self) end
	end)
	UI.Help(ui.voiceReport, "Report voice", "Report an issue with this voice line.")
	ui.voiceReport:Hide()
	-- Quick toggles when the voice addon is installed: voices on/off, and built-in vs standalone.
	ui.voiceOn = Key(reader, "Voices on")
	ui.voiceOn:Fit()
	ui.voiceOn:EnableMouse(true)
	ui.voiceOn:Look("idle")
	ui.voiceOn:SetScript("OnMouseUp", function(self, button)
		if not self:IsMouseOver() then return end
		if button == "LeftButton" then
			Shy.Voice.SetPartsOn(not Shy.Voice.PartsOn())
			if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
		elseif button == "RightButton" then
			W.VoiceMenu(self)
		end
	end)
	UI.Help(ui.voiceOn, function() return Shy.Voice.PartsOn() and "Voices on" or "Voices off" end,
		"Click to turn quest and gossip voices on or off. Right-click for voice options.")
	ui.voiceOn:Hide()
	ui.voiceMode = Key(reader, "Built-in")
	ui.voiceMode:Fit()
	ui.voiceMode:EnableMouse(true)
	ui.voiceMode:Look("idle")
	ui.voiceMode:SetScript("OnMouseUp", function(self, button)
		if not self:IsMouseOver() then return end
		if button == "LeftButton" then
			Shy.Voice.SetJoined(not Shy.Voice.Joined())
			if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
		elseif button == "RightButton" then
			W.VoiceMenu(self)
		end
	end)
	UI.Help(ui.voiceMode, function() return Shy.Voice.Joined() and "Built-in voice" or "Standalone voice" end,
		function()
			local name = Shy.Voice.Name()
			return Shy.Voice.Joined() and ("Click to run " .. name .. " on its own.")
				or ("Click to build " .. name .. " into this window.")
		end)
	ui.voiceMode:Hide()
	-- In its place on a quest page no voice pack has (ui.Missing): a quiet word saying so, and where the page's
	-- text can be sent to be voiced, a key that opens the voice addon's own box for it.
	ui.contribute = Key(reader, "Contribute")
	ui.contribute:Fit()
	ui.contribute:EnableMouse(true)
	ui.contribute:SetPoint("RIGHT", foot, "RIGHT", 0, 0)
	ui.contribute:Look("idle")
	ui.contribute:SetScript("OnMouseUp", function(self, button)
		if button == "LeftButton" and self:IsMouseOver() then Shy.Voice.Contribute() end
	end)
	UI.Help(ui.contribute, "Contribute", "Sends this page's text so it can be voiced.")
	ui.contribute:Hide()
	ui.missing = Shadowed(reader:CreateFontString(nil, "OVERLAY"))
	ui.missing:SetFontObject(UI.TextFont(UI.TYPE.body))
	UI.Ink(ui.missing, C.dim)
	ui.missing:SetWordWrap(false)
	ui.missing:SetText("No voice yet")
	ui.missing:Hide()

	-- The hairline under them, fading to the right.
	ui.rule = Wash(box, "ARTWORK", 0, INK.white, 0.07)
	ui.rule:SetPoint("TOPLEFT", box, "TOPLEFT", TEXT_X, -230)
	ui.rule:SetSize(TEXT_W, 1)
end

local function BuildAnswers(box)
	-- Your answers under the words.
	local body = CreateFrame("Frame", nil, box)
	ui.body = body
	body:SetPoint("TOPLEFT", box, "TOPLEFT", TEXT_X, -240)
	body:SetSize(TEXT_W, 1)
	body:SetFrameLevel(box:GetFrameLevel() + 2)
	ui.title = Shadowed(body:CreateFontString(nil, "OVERLAY"))
	ui.title:SetFontObject(UI.NameFont(UI.TYPE.heading))
	UI.Ink(ui.title, C.text)
	ui.title:SetWidth(TEXT_W - 60)
	ui.title:SetJustifyH("LEFT")
	ui.title:SetWordWrap(false)
	ui.level = Shadowed(body:CreateFontString(nil, "OVERLAY"))
	ui.level:SetFontObject(UI.NameFont(UI.TYPE.label))
	UI.Ink(ui.level, C.alert)
	ui.level:SetPoint("BOTTOMLEFT", ui.title, "BOTTOMRIGHT", 10, 1)
	ui.level:Hide()
	-- An offered quest an addon wouldn't have you take (Talk.Note): its words under the title, after a skip glyph.
	ui.offGlyph = body:CreateTexture(nil, "OVERLAY")
	ui.offGlyph:SetSize(12, 12)
	ui.offGlyph:SetPoint("TOPLEFT", ui.title, "BOTTOMLEFT", 1, -7)
	local skip = UI.MenuGlyph("skip")[1]
	UI.Mipped(ui.offGlyph, skip[1])
	ui.offGlyph:SetTexCoord(unpack(skip.coords))
	ui.offGlyph:Hide()
	ui.off = Shadowed(body:CreateFontString(nil, "OVERLAY"))
	ui.off:SetFontObject(UI.TextFont(UI.TYPE.body))
	ui.off:SetPoint("LEFT", ui.offGlyph, "RIGHT", 4, 0)
	ui.off:Hide()
	ui.money = Shadowed(body:CreateFontString(nil, "OVERLAY"))
	ui.money:SetFontObject(UI.TextFont(UI.TYPE.label))
	UI.Ink(ui.money, C.text)
	ui.money:Hide()
	ui.xp = Shadowed(body:CreateFontString(nil, "OVERLAY"))
	ui.xp:SetFontObject(UI.TextFont(UI.TYPE.label))
	UI.Ink(ui.xp, C.dim)
	ui.xp:SetPoint("LEFT", ui.money, "RIGHT", 20, 0)
	ui.xp:Hide()
	ui.rows, ui.tiles, ui.chips, ui.lines, ui.caps, ui.goals, ui.arrivals = {}, {}, {}, {}, {}, {}, {}
	ui.buttons = { NewButton(body, 1), NewButton(body, 2) }
	return body
end

function Build()
	if ui.box then return end
	local box = Shy.HUD.Create({
		id = "shytalk.stage", title = "Quest dialog", width = WIDTH, height = 2 * R,
		point = { "TOP", "BOTTOM", -90, 300 + LINE },
		shown = function() return s.make == "stage" and (s.open or s.leaving ~= nil) end,
		window = true, hang = true, name = "ShyTalkDialog",
	})
	ui.box = box
	box:SetFrameStrata("HIGH")
	box:SetToplevel(true)
	-- The rest of the screen fades while a talk is up; this stays.
	box:SetIgnoreParentAlpha(true)
	table.insert(UISpecialFrames, "ShyTalkDialog")
	-- Esc (or anything else) closed it: the talk ends, as the game's window ends it. Hidden with the
	-- whole interface, it is still up.
	box:SetScript("OnHide", function(self)
		if self:IsShown() or not s.open then return end
		Shut()
		if s.kind then Close() end
	end)

	local stage = BuildStage(box)
	BuildSeal(box)
	BuildPlaque(box)
	BuildSpeech(box)
	local answer = BuildAnswers(box)
	Repaint()
	Shy:On("SHY_THEME", function() if not Shy.WhenSeen(box, box, Repaint) then Repaint() end end)
	-- In a look that dresses the stage its own way, its pieces stand in housings of that look (Stage.lua).
	if Shy.Stage then Shy.Stage.Talk(box, ui, { line = LINE, nameX = NAME_X, plaqueEnd = PLAQUE_END,
		nameAt = { 22, -0.8 }, nameSize = 16 }) end

	-- Its pieces by name, for whoever looks at it.
	local speech = ui.reader
	box.stage, box.speech, box.answer, box.keys, box.animator = stage, speech, answer, ui.keys, animator
	speech.name, speech.words, speech.model, speech.emblem, speech.pips = ui.name, ui.text, ui.model, ui.emblem, ui.pips
	speech.hint, speech.hintText, speech.back, speech.next, speech.reader = ui.hint, ui.hintText, ui.back, ui.next, ui.reader
	speech.skip, speech.skipText = ui.skip, ui.skipText
	speech.voice, speech.voiceSkip, speech.voiceReplay = ui.voice, ui.voiceSkip, ui.voiceReplay
	speech.voiceStopAll, speech.voiceReport, speech.voiceOn, speech.voiceMode = ui.voiceStopAll, ui.voiceReport, ui.voiceOn, ui.voiceMode
	speech.contribute, speech.missing = ui.contribute, ui.missing
	speech.sealLight, speech.seal, speech.plaque, speech.mark, speech.gleam = ui.sealLight, ui.seal, ui.plaque, ui.mark, ui.gleam
	speech.rim, speech.ring = ui.rim, ui.ring
	speech.foot = ui.foot
	answer.title, answer.level, answer.buttons, answer.rows, answer.tiles, answer.chips = ui.title, ui.level, ui.buttons, ui.rows, ui.tiles, ui.chips
	answer.off = ui.off
	answer.goals, answer.money, answer.xp, answer.caps, answer.lines = ui.goals, ui.money, ui.xp, ui.caps, ui.lines
	answer.Sign = function() return ui.sign end
end

-- The window
-- Quest text that isn't immersive, while ShySkin's quest windows are on (Talk.Window): every quest and NPC interaction
-- shares the same fixed 470x600 window and full-bleed pixel-snapped parchment surface (no scrollbar, scaled as one piece
-- by its HUD grip rather than reflowed, paging cleanly inside the parchment when content exceeds one page). Under its
-- header, which names the speaker, a band: their face in a slot with the page's mark at its corner, and what the page is
-- about (the quest's title and level, an addon's word on it and the pills of Talk.Facts; on a list, who the speaker is or
-- where you are, and service/quest pills matching Flights, Vendor and Trainer). The foot holds the cohesive audio player
-- deck and progress bar at its left end, and the quest buttons at its right.

W.SLOT = Shy.Slot.SIZES.button
W.SEAM = 6
W.CANT_ICON = { 0.92, 0.28, 0.28 }
W.TONE = { good = C.good, bad = C.bad, alert = C.alert, hot = C.hot }
W.RULE_INK = { 0.20, 0.13, 0.06 }
W.PAPER_HOVER = { 0.62, 0.38, 0.08 }
W.PAPER_GLYPH = { 0.28, 0.18, 0.09 }
W.PAPER_HOT = { 0.56, 0.22, 0.05 }
W.PLAQUE_DIM = { 0.68, 0.64, 0.58 }
W.PLAQUE_SUB = { 0.74, 0.70, 0.64 }
W.ARCANE_INK = { 0.54, 0.80, 1.0 }
W.LEGENDARY_MARK = { 1.0, 0.58, 0.14 }
W.REPEAT_MARK = { 0.38, 0.78, 1.0 }

-- Anchors GameTooltip outside W.win (level with the hovered row/card, growing downward) so tooltips and equipped
-- comparisons never cover the quest window; falls back to beside the slot on the stage.
function W.TipAt(piece, compare)
	if s.make == "window" and W.win then
		local at = UI.Beside(W.win, piece, { tip = GameTooltip, room = compare and 540 or 280 })
		GameTooltip:SetOwner(piece, "ANCHOR_NONE")
		GameTooltip:ClearAllPoints()
		GameTooltip:SetPoint(at[1], at[2], at[3], at[4], at[5])
		return
	end
	GameTooltip:SetOwner(piece.cell or piece, "ANCHOR_RIGHT")
end

function W.Commas(n)
	local sep = (type(LARGE_NUMBER_SEPARATORS) == "string" and LARGE_NUMBER_SEPARATORS ~= "") and LARGE_NUMBER_SEPARATORS or ","
	local str = tostring(math.floor(tonumber(n) or 0))
	return (str:reverse():gsub("(%d%d%d)", "%1" .. sep):reverse():gsub("^%" .. sep, ""))
end

function W.ItemWorth(link, count)
	if not link or issecretvalue(link) then return nil end
	local each = (Shy.Price and Shy.Price.Vendor and Shy.Price.Vendor(link))
		or (C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(link)))
	if type(each) ~= "number" or issecretvalue(each) or each <= 0 then return nil end
	local qty = (type(count) == "number" and not issecretvalue(count) and count > 0) and count or 1
	return each * qty
end

-- Concise localized slot / armor / weapon subtitle ("Mail · Chest", "Two-Handed Swords", "Shield") from instant item info.
function W.EquipKind(link)
	if not (link and not issecretvalue(link) and C_Item and C_Item.GetItemInfoInstant) then return nil end
	local ok, _, _, subType, equipLoc, _, classID, subClassID = pcall(C_Item.GetItemInfoInstant, link)
	if not ok or type(equipLoc) ~= "string" or issecretvalue(equipLoc) or equipLoc == "" or equipLoc == "INVTYPE_NON_EQUIP" then
		return nil
	end
	local slotName = rawget(_G, equipLoc)
	if type(slotName) ~= "string" or issecretvalue(slotName) or slotName == "" then slotName = nil end
	local sub = (type(subType) == "string" and not issecretvalue(subType) and subType ~= "") and subType or nil
	local armorClass = Enum and Enum.ItemClass and Enum.ItemClass.Armor or 4
	local weaponClass = Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2
	if classID == weaponClass then
		return sub or slotName
	elseif classID == armorClass then
		if subClassID == 6 then return sub or slotName end
		if sub and slotName and subClassID and subClassID >= 1 and subClassID <= 4 and equipLoc ~= "INVTYPE_CLOAK" then
			return sub .. " \194\183 " .. slotName
		end
		return slotName or sub
	end
	return slotName
end

-- Special item frame overlays mirroring Blizzard's SetItemButtonOverlay (Cosmetic, Decor, Azerite, Corrupted, Conduit, Curio/Relic).
function W.ItemOverlay(link)
	if not link or issecretvalue(link) then return nil end
	local function Check(tbl, fnName)
		local fn = tbl and tbl[fnName]
		if type(fn) ~= "function" then return false end
		local ok, yes = pcall(fn, link)
		return ok and not issecretvalue(yes) and yes == true
	end
	if Check(C_Item, "IsCosmeticItem") then
		return { atlas = "CosmeticIconFrame", tag = "Cosmetic", tone = { 1.0, 0.52, 0.96 } }
	elseif Check(C_Item, "IsDecorItem") then
		return { atlas = "housing-item-wood-frame_64", tag = "Decor", tone = C.alert }
	elseif Check(rawget(_G, "C_AzeriteEmpoweredItem"), "IsAzeriteEmpoweredItemByID") then
		return { atlas = "AzeriteIconFrame", tone = C.alert }
	elseif Check(C_Item, "IsCorruptedItem") then
		return { atlas = "Nzoth-inventory-icon", tone = { 0.60, 0.40, 1.0 } }
	elseif Check(rawget(_G, "C_Soulbinds"), "IsItemConduitByItemInfo") then
		return { atlas = "ConduitIconFrame", atlas2 = "ConduitIconFrame-Corners", tintQuality = true }
	elseif Check(C_Item, "IsCurioItem") or Check(C_Item, "IsRelicItem") then
		return { atlas = "delves-curios-icon-border", tintQuality = true }
	elseif Check(rawget(_G, "C_ItemSocketInfo"), "IsArtifactRelicItem") then
		return { texture = "Interface\\Artifacts\\RelicIconFrame", tintQuality = true }
	end
	return nil
end

-- Warband / Account completion bonus icon and tooltip text (QuestInfoRewardItemMixin).
function W.RewardContext(flags, currencyInfo)
	local enum = Enum and Enum.QuestRewardContextFlags
	if not (flags and not issecretvalue(flags) and enum and FlagsUtil and FlagsUtil.IsSet) then return nil, nil end
	local first = enum.FirstCompletionBonus and FlagsUtil.IsSet(flags, enum.FirstCompletionBonus)
	local rep = not first and enum.RepeatCompletionBonus and FlagsUtil.IsSet(flags, enum.RepeatCompletionBonus)
	if not (first or rep) then return nil, nil end
	local note
	if currencyInfo then
		local whole = currencyInfo.bonusRewardAmount == currencyInfo.totalRewardAmount
		local isRep = C_CurrencyInfo and C_CurrencyInfo.GetFactionGrantedByCurrency
			and C_CurrencyInfo.GetFactionGrantedByCurrency(currencyInfo.currencyID) ~= nil
		if first then
			local fmt = not whole and (isRep and ACCOUNT_FIRST_TIME_QUEST_BONUS_REP_TOOLTIP or ACCOUNT_FIRST_TIME_QUEST_BONUS_CURRENCY_TOOLTIP)
			note = fmt and fmt:format(currencyInfo.baseRewardAmount or 0, currencyInfo.bonusRewardAmount or 0)
				or ACCOUNT_FIRST_TIME_QUEST_BONUS_TOOLTIP
		else
			local fmt = not whole and (isRep and ACCOUNT_PREVIOUSLY_COMPLETED_QUEST_REP_BONUS_TOOLTIP or ACCOUNT_PREVIOUSLY_COMPLETED_QUEST_CURRENCY_BONUS_TOOLTIP)
			note = fmt and fmt:format(currencyInfo.baseRewardAmount or 0, currencyInfo.bonusRewardAmount or 0)
				or ACCOUNT_PREVIOUSLY_COMPLETED_QUEST_BONUS_TOOLTIP
		end
	else
		note = first and ACCOUNT_FIRST_TIME_QUEST_BONUS_TOOLTIP or ACCOUNT_PREVIOUSLY_COMPLETED_QUEST_BONUS_TOOLTIP
	end
	return "warbands-icon", note
end

-- Classifies QuestRewardSpellInfo into its special outline and concise subtitle (QuestInfo.lua GetRewardSpellBucketType).
function W.ClassifySpell(info, enum)
	local t = not issecretvalue(info.type) and info.type or nil
	if info.garrFollowerID and not issecretvalue(info.garrFollowerID) then
		return "gilt", "Companion", C.alert
	elseif enum and (t == enum.Follower or t == enum.Companion) then
		return "gilt", t == enum.Follower and "Follower" or "Companion", C.alert
	elseif (enum and t == enum.Tradeskill) or Yes(info.isTradeskill) or Yes(info.isTradeskillSpell) then
		return "spell", "New recipe", C.alert
	elseif (enum and t == enum.Ability) or Yes(info.isBoostSpell) then
		return "spell", "New ability", C.alert
	elseif (enum and t == enum.Spell) or Yes(info.isSpellLearned) then
		return "spell", "New spell", C.alert
	elseif Yes(info.genericUnlock) or (enum and (t == enum.Unlock or t == enum.QuestlineUnlock
		or t == enum.QuestlineReward or t == enum.QuestlineUnlockPart)) then
		return "spell", "Unlocks", C.hot
	elseif enum and t == enum.PossibleReward then
		return "gilt", "Bonus reward", C.alert
	end
	return "aura", "Cast on you", W.ARCANE_INK
end

function W.SkillChip(list)
	if type(GetRewardSkillPoints) ~= "function" then return end
	local skillName, skillIcon, skillPoints = GetRewardSkillPoints()
	if not (skillPoints and not issecretvalue(skillPoints) and skillPoints > 0 and skillIcon) then return end
	local cleanName = (type(skillName) == "string" and not issecretvalue(skillName) and skillName ~= "") and skillName or nil
	local title = cleanName and (BONUS_SKILLPOINTS or "%s Skill"):format(cleanName) or "Skill"
	local tipText = cleanName and (BONUS_SKILLPOINTS_TOOLTIP or "+%d %s Skill Points"):format(skillPoints, cleanName) or nil
	list[#list + 1] = {
		icon = skillIcon, name = title, special = "skill", skillPoints = skillPoints,
		sub = ("+%d skill %s"):format(skillPoints, skillPoints == 1 and "point" or "points"),
		subInk = C.alert, tone = C.alert,
		tip = tipText and function(tip) tip:SetText(tipText, 1, 1, 1) end or nil,
	}
end

function W.CurrencyChips(list)
	if not (C_QuestInfoSystem and C_QuestInfoSystem.GetQuestRewardCurrencies) then return end
	local quest = GetQuestID()
	for i, ci in ipairs(C_QuestInfoSystem.GetQuestRewardCurrencies(quest) or {}) do
		if ci and ci.currencyID then
			local name, texture, amount, quality = ci.name, ci.texture, ci.totalRewardAmount, ci.quality
			if CurrencyContainerUtil and CurrencyContainerUtil.GetCurrencyContainerInfo then
				name, texture, amount, quality = CurrencyContainerUtil.GetCurrencyContainerInfo(ci.currencyID, amount, name, texture, quality)
			end
			local ctxIcon, ctxNote = W.RewardContext(ci.questRewardContextFlags, ci)
			local idx, curID = i, ci.currencyID
			list[#list + 1] = {
				icon = texture, name = name, count = amount, quality = quality,
				sub = s.make == "window" and "Currency" or nil, contextIcon = ctxIcon,
				tip = function(tip)
					if tip.SetQuestCurrency then tip:SetQuestCurrency("reward", idx)
					elseif tip.SetCurrencyByID then tip:SetCurrencyByID(curID) end
					if ctxNote and GameTooltip_AddBlankLineToTooltip and GameTooltip_AddColoredLine then
						GameTooltip_AddBlankLineToTooltip(tip)
						GameTooltip_AddColoredLine(tip, ctxNote, QUEST_REWARD_CONTEXT_FONT_COLOR or HIGHLIGHT_FONT_COLOR)
					end
				end,
			}
		end
	end
end

function W.ReputationChips(list)
	if not (C_QuestOffer and C_QuestOffer.GetQuestOfferMajorFactionReputationRewards
		and C_MajorFactions and C_MajorFactions.GetMajorFactionData) then
		return
	end
	for _, rep in ipairs(C_QuestOffer.GetQuestOfferMajorFactionReputationRewards() or {}) do
		if rep and rep.factionID and not issecretvalue(rep.factionID) then
			local data = C_MajorFactions.GetMajorFactionData(rep.factionID)
			if data and data.name then
				local icon = data.textureKit and ("Interface\\Icons\\UI_MajorFaction_" .. data.textureKit) or "Interface\\Icons\\INV_Misc_Note_02"
				local amt = rep.rewardAmount or 0
				local fName, fID = data.name, data.factionID
				list[#list + 1] = {
					icon = icon, name = (QUEST_REPUTATION_REWARD_TITLE or "%s Reputation"):format(fName),
					special = "gilt", sub = ("+%s Reputation"):format(W.Commas(amt)), subInk = C.alert, tone = C.alert,
					tip = function(tip)
						if GameTooltip_SetTitle then GameTooltip_SetTitle(tip, (QUEST_REPUTATION_REWARD_TITLE or "%s Reputation"):format(fName), HIGHLIGHT_FONT_COLOR, false) end
						if C_Reputation and C_Reputation.IsAccountWideReputation and C_Reputation.IsAccountWideReputation(fID)
							and REPUTATION_TOOLTIP_ACCOUNT_WIDE_LABEL and GameTooltip_AddColoredLine then
							GameTooltip_AddColoredLine(tip, REPUTATION_TOOLTIP_ACCOUNT_WIDE_LABEL, ACCOUNT_WIDE_FONT_COLOR or HIGHLIGHT_FONT_COLOR)
						end
						if QUEST_REPUTATION_REWARD_TOOLTIP and GameTooltip_AddNormalLine then
							GameTooltip_AddNormalLine(tip, QUEST_REPUTATION_REWARD_TOOLTIP:format(amt, fName))
						end
					end,
				}
			end
		end
	end
end

function W.TitleChip(list)
	if type(GetRewardTitle) ~= "function" then return end
	local title = GetRewardTitle()
	if type(title) ~= "string" or issecretvalue(title) or title == "" then return end
	list[#list + 1] = {
		icon = "Interface\\Icons\\INV_Misc_Note_02", name = title,
		special = "gilt", titleInk = C.alert, sub = "Title granted", subInk = W.PLAQUE_SUB, tone = C.alert,
	}
end

function W.WarModeChip(list)
	local id = GetQuestID()
	if not (id and not issecretvalue(id) and id > 0 and C_QuestLog and C_QuestLog.QuestCanHaveWarModeBonus
		and C_PvP and C_PvP.IsWarModeDesired and C_PvP.GetWarModeRewardBonus) then
		return
	end
	if not (Yes(C_QuestLog.QuestCanHaveWarModeBonus(id)) and Yes(C_PvP.IsWarModeDesired())) then return end
	local bonus = C_PvP.GetWarModeRewardBonus()
	if not (bonus and not issecretvalue(bonus) and bonus > 0) then return end
	local label = WAR_MODE_BONUS or "War Mode Bonus"
	local pct = (PLUS_PERCENT_FORMAT or "+%d%%"):format(bonus)
	list[#list + 1] = {
		icon = "Interface\\Icons\\UI_WARMODE", name = label, count = pct,
		titleInk = C.good, sub = ("%s reward bonus"):format(pct), subInk = C.good, tone = C.good,
		tip = function(tip)
			if GameTooltip_SetTitle then GameTooltip_SetTitle(tip, label, NORMAL_FONT_COLOR) end
			if WAR_MODE_BONUS_QUEST and GameTooltip_AddColoredLine then
				GameTooltip_AddColoredLine(tip, WAR_MODE_BONUS_QUEST, HIGHLIGHT_FONT_COLOR)
			end
		end,
	}
end

function W.SessionBonusChip(list)
	local id = GetQuestID()
	if not (id and not issecretvalue(id) and id > 0 and C_QuestLog and C_QuestLog.QuestHasQuestSessionBonus
		and Yes(C_QuestLog.QuestHasQuestSessionBonus(id))) then
		return
	end
	local itemID = 171305
	local name, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(itemID)
	icon = icon or (C_Item.GetItemInfoInstant and select(5, C_Item.GetItemInfoInstant(itemID))) or "Interface\\Icons\\INV_Misc_Bag_10"
	list[#list + 1] = {
		icon = icon, name = name or "Party Sync Cache", quality = quality or 3, link = link,
		special = "gilt", sub = "Party Sync bonus chance", subInk = C.alert, tone = C.alert,
		tip = function(tip) if tip.SetItemByID then tip:SetItemByID(itemID) end end,
	}
end

-- Remote / side communicator portrait transmitted on detail or turn-in quests (GetQuestPortraitGiver / GetQuestPortraitTurnIn).
function W.QuestPortrait(kind)
	local fn = (kind == "detail" and GetQuestPortraitGiver) or (kind == "reward" and GetQuestPortraitTurnIn) or nil
	if type(fn) ~= "function" then return nil, nil, nil end
	local portrait, text, name = fn()
	if not portrait or issecretvalue(portrait) or portrait == 0 then return nil, nil, nil end
	local cleanText = (type(text) == "string" and not issecretvalue(text) and text ~= "") and text or nil
	local cleanName = (type(name) == "string" and not issecretvalue(name) and name ~= "") and name or nil
	return portrait, cleanText, cleanName
end

function W.ShowPortraitCallout(kind)
	local _, pText, pName = W.QuestPortrait(kind)
	if not pText then return end
	local speaker = Talk.Speaker(kind)
	local curName = speaker and UnitName(speaker)
	local prefix = (pName and (issecretvalue(curName) or pName ~= curName)) and (pName .. ": ") or ""
	Para(prefix .. pText, s.make == "window" and W.dimInk or C.dim, 13)
end

function W.WaypointText()
	local id = GetQuestID()
	if not (id and not issecretvalue(id) and id > 0 and C_QuestLog and C_QuestLog.GetNextWaypointText) then return nil end
	local wp = C_QuestLog.GetNextWaypointText(id)
	if type(wp) ~= "string" or issecretvalue(wp) or wp == "" then return nil end
	return (WAYPOINT_OBJECTIVE_FORMAT_OPTIONAL or "Optional: %s"):format(wp)
end

function W.QuestTimerText()
	if type(GetQuestLogTimeLeft) ~= "function" then return nil end
	local left = GetQuestLogTimeLeft()
	if not (left and not issecretvalue(left) and left > 0) then return nil end
	local fmt = type(SecondsToTime) == "function" and SecondsToTime(left) or W.Time(left)
	return (TIME_REMAINING or "Time Remaining:") .. " " .. fmt
end

-- Special quest classifications for gossip/greeting rows (Legendary, Campaign, Calling, Important, Meta, Daily, Weekly, Repeatable).
function W.QuestClassification(questID, info)
	local cls = (questID and not issecretvalue(questID) and questID > 0
		and C_QuestInfoSystem and C_QuestInfoSystem.GetQuestClassification)
		and C_QuestInfoSystem.GetQuestClassification(questID) or nil
	local enum = Enum and Enum.QuestClassification
	local freqEnum = Enum and Enum.QuestFrequency
	local freq = info and not issecretvalue(info.frequency) and info.frequency or nil
	local isLegend = (info and Yes(info.isLegendary)) or (enum and cls == enum.Legendary)
	local isCamp = enum and cls == enum.Campaign
	local isCall = enum and cls == enum.Calling
	local isImp = (info and Yes(info.isImportant)) or (enum and cls == enum.Important)
	local isMeta = (info and Yes(info.isMeta)) or (enum and cls == enum.Meta)
	local isDaily = not isMeta and freqEnum and freq == freqEnum.Daily
	local isWeekly = not isMeta and freqEnum and freq == freqEnum.Weekly
	local isRep = not isMeta and ((info and Yes(info.isRepeatable)) or (enum and cls == enum.Recurring)
		or (freqEnum and freq == freqEnum.ResetByScheduler))
	if isLegend then return "Legendary", "hot", W.LEGENDARY_MARK
	elseif isCamp then return "Campaign", "alert", nil
	elseif isCall then return "Calling", "alert", W.REPEAT_MARK
	elseif isImp then return "Important", "hot", nil
	elseif isMeta then return "Meta", "alert", W.REPEAT_MARK
	elseif isDaily then return "Daily", nil, W.REPEAT_MARK
	elseif isWeekly then return "Weekly", nil, W.REPEAT_MARK
	elseif isRep then return "Repeatable", nil, W.REPEAT_MARK end
	return nil, nil, nil
end

function W.QuestRowMeta(questID, info)
	local tag, _, tint = W.QuestClassification(questID, info)
	return tag, tint
end

-- Formats custom GossipOptionUIInfo states: Quest/Movie prepends, Locked/Unavailable/AlreadyComplete statuses,
-- failureDescription notes/tooltips, and attached item/currency option rewards.
function W.GossipOptionMeta(option)
	local label = option.name
	local flags = option.flags
	local recFlags = Enum and Enum.GossipOptionRecFlags
	if Readable(label) and flags and not issecretvalue(flags) and recFlags and FlagsUtil and FlagsUtil.IsSet then
		local prepends = {}
		if recFlags.QuestLabelPrepend and FlagsUtil.IsSet(flags, recFlags.QuestLabelPrepend) then
			prepends[#prepends + 1] = QUEST_PREPEND or "(Quest)"
		end
		if recFlags.PlayMovieLabelPrepend and FlagsUtil.IsSet(flags, recFlags.PlayMovieLabelPrepend) then
			prepends[#prepends + 1] = PLAY_MOVIE_PREPEND or "(Play Movie)"
		end
		if #prepends > 0 then
			local pre = table.concat(prepends, " ")
			label = GOSSIP_OPTION_PREPEND and GOSSIP_OPTION_PREPEND:format(pre, label) or (pre .. " " .. label)
		end
	end
	local status = not issecretvalue(option.status) and option.status or nil
	local stEnum = Enum and Enum.GossipOptionStatus
	local locked = stEnum and status == stEnum.Locked
	local unavail = stEnum and status == stEnum.Unavailable
	local complete = stEnum and status == stEnum.AlreadyComplete
	local blocked = locked or unavail
	local fail = (type(option.failureDescription) == "string" and not issecretvalue(option.failureDescription)
		and option.failureDescription ~= "") and option.failureDescription or nil
	local note, why, tipFn = nil, nil, nil
	if blocked then
		note = (fail and #fail <= 34) and fail or (locked and (LOCKED or "Locked") or "Unavailable")
		if fail then
			local head = Readable(label) and label or (locked and "Locked" or "Unavailable")
			tipFn = function(tip)
				tip:SetText(head, 1, 1, 1)
				tip:AddLine(fail, C.bad[1], C.bad[2], C.bad[3], true)
			end
		end
	elseif complete then
		why = COMPLETE or "Completed"
	end
	local rewards = type(option.rewards) == "table" and option.rewards or nil
	if rewards and #rewards > 0 then
		local r0 = rewards[1]
		if r0 and r0.id and not issecretvalue(r0.id) then
			local rType = not issecretvalue(r0.rewardType) and r0.rewardType or 0
			local qty = (not issecretvalue(r0.quantity) and (r0.quantity or 1)) or 1
			local curType = Enum and Enum.GossipOptionRewardType and Enum.GossipOptionRewardType.Currency or 1
			local rName
			if rType == curType and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
				local ci = C_CurrencyInfo.GetCurrencyInfo(r0.id)
				rName = ci and ci.name
				if not tipFn then tipFn = function(tip) if tip.SetCurrencyByID then tip:SetCurrencyByID(r0.id) end end end
			elseif C_Item and C_Item.GetItemInfo then
				rName = C_Item.GetItemInfo(r0.id)
				if not tipFn then tipFn = function(tip) if tip.SetItemByID then tip:SetItemByID(r0.id) end end end
			end
			if not why and rName and not issecretvalue(rName) and rName ~= "" then
				why = qty > 1 and ("%d\195\151 %s"):format(qty, rName) or rName
			end
		end
	end
	return label, blocked, blocked or complete, note, why, tipFn
end

-- NPC Friendship Reputation fact pill + rich tooltip for both Gossip and Quest pages (FriendshipStatusBar.lua).
function W.FriendshipFact()
	if not (C_GossipInfo and C_GossipInfo.GetFriendshipReputation) then return nil end
	local rep = C_GossipInfo.GetFriendshipReputation(0)
	if not (rep and rep.friendshipFactionID and not issecretvalue(rep.friendshipFactionID) and rep.friendshipFactionID > 0) then
		return nil
	end
	local fID = rep.friendshipFactionID
	local reaction = (type(rep.reaction) == "string" and not issecretvalue(rep.reaction) and rep.reaction ~= "") and rep.reaction or rep.name
	if not reaction or issecretvalue(reaction) or reaction == "" then return nil end
	local ranks = C_GossipInfo.GetFriendshipReputationRanks and C_GossipInfo.GetFriendshipReputationRanks(fID) or nil
	local label = reaction
	if ranks and not issecretvalue(ranks.maxLevel) and (ranks.maxLevel or 0) > 0 and not issecretvalue(ranks.currentLevel) then
		label = ("%s (%d/%d)"):format(reaction, ranks.currentLevel, ranks.maxLevel)
	end
	local icon = (rep.texture and not issecretvalue(rep.texture) and rep.texture > 0) and rep.texture or "Interface\\Common\\friendship-heart"
	return {
		text = label, tone = "good", icon = icon,
		tip = function(tip)
			local cur = C_GossipInfo.GetFriendshipReputation(fID) or rep
			local rk = C_GossipInfo.GetFriendshipReputationRanks and C_GossipInfo.GetFriendshipReputationRanks(fID) or ranks
			local title = cur.name or reaction
			if rk and (rk.maxLevel or 0) > 0 then
				title = ("%s (%d / %d)"):format(title, rk.currentLevel or 0, rk.maxLevel)
			end
			tip:SetText(title, 1, 1, 1)
			if cur.text and cur.text ~= "" then
				tip:AddLine(" ")
				tip:AddLine(cur.text, NORMAL_FONT_COLOR and NORMAL_FONT_COLOR.r or 1, NORMAL_FONT_COLOR and NORMAL_FONT_COLOR.g or 0.82, NORMAL_FONT_COLOR and NORMAL_FONT_COLOR.b or 0, true)
			end
			if cur.nextThreshold and cur.reactionThreshold then
				local have = (cur.standing or 0) - cur.reactionThreshold
				local span = cur.nextThreshold - cur.reactionThreshold
				tip:AddLine(("%s (%d / %d)"):format(cur.reaction or reaction, have, span), 1, 1, 1, true)
			elseif cur.reaction then
				tip:AddLine(cur.reaction, 1, 1, 1, true)
			end
		end,
	}
end

function W.QuestFacts(id)
	local out = {}
	local clsLabel, clsTone = W.QuestClassification(id, nil)
	if clsLabel then out[#out + 1] = { text = clsLabel, tone = clsTone } end
	if C_QuestLog and C_QuestLog.GetQuestTagInfo then
		local tag = C_QuestLog.GetQuestTagInfo(id)
		if tag and type(tag.tagName) == "string" and not issecretvalue(tag.tagName) and tag.tagName ~= "" and tag.tagName ~= clsLabel then
			local tEnum = Enum and Enum.QuestTag
			local tID = not issecretvalue(tag.tagID) and tag.tagID or nil
			local tone = (tEnum and (tID == tEnum.Raid or tID == tEnum.Raid10 or tID == tEnum.Raid25 or tID == tEnum.Heroic)) and "bad"
				or ((tEnum and (tID == tEnum.Dungeon or tID == tEnum.Group or tID == tEnum.PvP)) or Yes(tag.isElite)) and "alert" or nil
			out[#out + 1] = { text = tag.tagName, tone = tone }
		end
	end
	if type(QuestFlagsPVP) == "function" and Yes(QuestFlagsPVP()) then
		local hasPvP = false
		for _, f in ipairs(out) do if f.text == (PVP or "PvP") then hasPvP = true break end end
		if not hasPvP then out[#out + 1] = { text = PVP or "PvP", tone = "bad" } end
	end
	return out
end

function W.InstallHyperlinks(frame)
	if not (frame and frame.SetHyperlinksEnabled) or frame.shyLinksInstalled then return end
	frame.shyLinksInstalled = true
	frame:SetHyperlinksEnabled(true)
	frame:SetScript("OnHyperlinkEnter", function(self, link)
		if type(link) ~= "string" or issecretvalue(link) then return end
		local linkType, linkData = strsplit(":", link, 2)
		local title, body
		if linkType == "questReplay" then
			title, body = QUEST_SESSION_REPLAY_TOOLTIP_TITLE_ENABLED, QUEST_SESSION_REPLAY_TOOLTIP_BODY_ENABLED
		elseif linkType == "questDisabled" then
			title, body = QUEST_SESSION_ON_HOLD_TOOLTIP_TITLE, QUEST_SESSION_ON_HOLD_TOOLTIP_TEXT
		elseif linkType == "item" or linkType == "spell" or linkType == "currency" or linkType == "quest" or linkType == "enchant" then
			W.TipAt(self, false)
			GameTooltip:SetHyperlink(link)
			GameTooltip:Show()
			I.Solid(GameTooltip)
			return
		elseif tonumber(linkData) and QuestUtil and QuestUtil.GetQuestTypeDetails then
			local qID = tonumber(linkData)
			local _, tagText = QuestUtil.GetQuestTypeDetails(qID)
			title = tagText
		end
		if title then
			W.TipAt(self, false)
			GameTooltip:SetText(title, 1, 1, 1)
			if body then GameTooltip:AddLine(body, nil, nil, nil, true) end
			GameTooltip:Show()
			I.Solid(GameTooltip)
		end
	end)
	frame:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
end

function W.CriteriaSpell()
	if type(GetCriteriaSpell) ~= "function" then return nil end
	local spellID, spellName, spellTexture, finished = GetCriteriaSpell()
	if not (spellID and not issecretvalue(spellID) and spellID > 0 and spellTexture) then return nil end
	return spellID, spellName, spellTexture, finished
end

function W.ShowCriteriaSpell(spellID, spellName, spellTexture, finished)
	local done = Yes(finished)
	if ui.y > 0 then ui.y = ui.y + 6 end
	Tiles({ {
		icon = spellTexture, name = spellName, spellID = spellID,
		special = "spell", sub = done and "Learned" or (LEARN_SPELL_OBJECTIVE and LEARN_SPELL_OBJECTIVE:gsub(":%s*$", "") or "Learn spell"),
		subInk = done and C.good or C.alert, tone = done and C.good or C.alert,
		tip = function(tip) tip:SetSpellByID(spellID) end,
	} })
end

-- Forged pill tokens for Money, XP, and Honor in window mode, sharing the reward plaques' specular bevel and shadow.
function W.GainPill(index)
	ui.gainPills = ui.gainPills or {}
	local pill = ui.gainPills[index]
	if pill then return pill end
	pill = CreateFrame("Frame", nil, ui.body)
	pill:SetHeight(26)
	pill.drop = pill:CreateTexture(nil, "BACKGROUND", nil, 0)
	pill.drop:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(pill.drop, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.24)
	pill.drop:SetPoint("TOPLEFT", pill, "BOTTOMLEFT", 1, 0)
	pill.drop:SetPoint("TOPRIGHT", pill, "BOTTOMRIGHT", -1, 0)
	pill.drop:SetHeight(2)
	pill.fill = W.Snap(pill:CreateTexture(nil, "BACKGROUND", nil, 1))
	pill.fill:SetAllPoints()
	pill.sheen = pill:CreateTexture(nil, "BACKGROUND", nil, 2)
	pill.sheen:SetColorTexture(1, 1, 1, 1)
	pill.sheen:SetPoint("TOPLEFT", 1, -1)
	pill.sheen:SetPoint("BOTTOMRIGHT", -1, 1)
	pill.bevelTop = W.Snap(pill:CreateTexture(nil, "BORDER", nil, 0))
	pill.bevelTop:SetPoint("TOPLEFT", 1, -1)
	pill.bevelTop:SetPoint("TOPRIGHT", -1, -1)
	pill.bevelTop:SetHeight(1)
	pill.top = W.Snap(pill:CreateTexture(nil, "BORDER", nil, 1))
	pill.top:SetPoint("TOPLEFT", 0, 0)
	pill.top:SetPoint("TOPRIGHT", 0, 0)
	pill.top:SetHeight(1)
	pill.bot = W.Snap(pill:CreateTexture(nil, "BORDER", nil, 1))
	pill.bot:SetPoint("BOTTOMLEFT", 0, 0)
	pill.bot:SetPoint("BOTTOMRIGHT", 0, 0)
	pill.bot:SetHeight(1)
	pill.left = W.Snap(pill:CreateTexture(nil, "BORDER", nil, 1))
	pill.left:SetPoint("TOPLEFT", 0, -1)
	pill.left:SetPoint("BOTTOMLEFT", 0, 1)
	pill.left:SetWidth(1)
	pill.right = W.Snap(pill:CreateTexture(nil, "BORDER", nil, 1))
	pill.right:SetPoint("TOPRIGHT", 0, -1)
	pill.right:SetPoint("BOTTOMRIGHT", 0, 1)
	pill.right:SetWidth(1)
	pill.accent = W.Snap(pill:CreateTexture(nil, "BORDER", nil, 2))
	pill.accent:SetPoint("TOPLEFT", 0, -1)
	pill.accent:SetPoint("BOTTOMLEFT", 0, 1)
	pill.accent:SetWidth(2)
	pill.icon = pill:CreateTexture(nil, "ARTWORK")
	pill.icon:SetSize(15, 15)
	pill.icon:SetPoint("LEFT", 8, 0)
	pill.icon:Hide()
	pill.text = Shadowed(pill:CreateFontString(nil, "OVERLAY"))
	pill.text:SetFontObject(UI.TextFont(UI.TYPE.label))
	pill.text:Hide()
	pill:SetScript("OnEnter", TipOn)
	pill:SetScript("OnLeave", TipOff)
	pill:SetScript("OnHide", TipOff)
	ui.gainPills[index] = pill
	return pill
end

function W.LayGains(coins, gain, honor)
	ui.gainPills = ui.gainPills or {}
	local onPaper = W.lightPaper == true
	local x, count = 0, 0
	local function Add(fs, text, accentColor, iconFile, tipFn)
		count = count + 1
		local pill = W.GainPill(count)
		local padLeft = iconFile and 27 or 10
		local label = fs or pill.text
		if fs then
			pill.text:Hide()
			if fs:GetParent() ~= pill then fs:SetParent(pill) end
			fs.ax = nil
			fs:ClearAllPoints()
			fs:SetPoint("LEFT", pill, "LEFT", padLeft, 0)
			UI.Ink(fs, C.head)
			Arriving(fs)
		else
			pill.text:SetText(text or "")
			pill.text:ClearAllPoints()
			pill.text:SetPoint("LEFT", pill, "LEFT", padLeft, 0)
			UI.Ink(pill.text, C.head)
			pill.text:Show()
		end
		if iconFile then
			pill.icon:SetTexture(iconFile)
			pill.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			pill.icon:Show()
		else
			pill.icon:Hide()
		end
		pill.drop:SetShown(onPaper)
		pill.bevelTop:SetColorTexture(1, 0.96, 0.88, 0.10)
		Shy.Gradient(pill.sheen, "HORIZONTAL", accentColor[1], accentColor[2], accentColor[3], 0.12, accentColor[1], accentColor[2], accentColor[3], 0)
		if onPaper then
			pill.fill:SetColorTexture(0.11, 0.08, 0.06, 0.90)
			for _, bar in ipairs({ pill.top, pill.bot, pill.left, pill.right }) do
				bar:SetColorTexture(0.44, 0.33, 0.21, 0.68)
			end
		else
			pill.fill:SetColorTexture(0.05, 0.05, 0.07, 0.54)
			for _, bar in ipairs({ pill.top, pill.bot, pill.left, pill.right }) do
				bar:SetColorTexture(0.30, 0.32, 0.38, 0.52)
			end
		end
		pill.accent:SetColorTexture(accentColor[1], accentColor[2], accentColor[3], 0.88)
		local tw = label:GetStringWidth()
		if issecretvalue(tw) or not tw or tw <= 0 then tw = 56 end
		local wide = math.ceil(padLeft + tw + 11)
		pill:SetWidth(wide)
		pill.tip = tipFn
		pill:EnableMouse(tipFn ~= nil)
		Stand(pill, x, ui.y, tipFn ~= nil)
		x = x + wide + 8
	end
	if coins then
		Add(ui.money, nil, C.alert, nil, nil)
	end
	if gain then
		Add(ui.xp, nil, { 0.68, 0.44, 0.98 }, "Interface\\Icons\\XP_Icon", nil)
	end
	if honor then
		local faction = type(UnitFactionGroup) == "function" and UnitFactionGroup("player")
		local icon = (not issecretvalue(faction) and faction == "Horde")
			and "Interface\\Icons\\PVPCurrency-Honor-Horde" or "Interface\\Icons\\PVPCurrency-Honor-Alliance"
		local honorCur = Constants and Constants.CurrencyConsts and Constants.CurrencyConsts.HONOR_CURRENCY_ID
		Add(nil, W.Commas(honor) .. " " .. (HONOR or "Honor"), C.bad, icon,
			honorCur and function(tip) if tip.SetCurrencyByID then tip:SetCurrencyByID(honorCur) end end or nil)
	end
	for i = count + 1, #ui.gainPills do ui.gainPills[i]:Hide() end
end

function W.Ink(fs, ink)
	UI.FaceInk(fs, W.page or W.ground or ui.box, W.paperFace or C.bg, ink or W.textInk or C.text)
end

function W.Time(sec)
	sec = max(0, math.floor((tonumber(sec) or 0) + 0.5))
	return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

function W.QueueTip()
	local n = Shy.Voice.Waiting()
	local head = n > 0 and ("Stops the voice and clears %d queued %s."):format(n, n == 1 and "line" or "lines")
		or "Stops the voice and clears the queue."
	local list = Shy.Voice.Queue()
	if #list == 0 then return head end
	local lines = { head, "" }
	for i = 1, min(#list, 5) do
		local item = list[i]
		local who = item.speaker and (item.speaker .. ": ") or ""
		local dur = (item.length and item.length > 0) and (" (" .. W.Time(item.length) .. ")") or ""
		lines[#lines + 1] = ("%d. %s%s%s"):format(i, who, item.title, dur)
	end
	if #list > 5 then lines[#lines + 1] = ("+%d more"):format(#list - 5) end
	return table.concat(lines, "\n")
end

function W.Snap(region)
	region:SetSnapToPixelGrid(true)
	region:SetTexelSnappingBias(0)
	return region
end

function W.HideWordMark()
	if not ui.wordMarks then return end
	for _, m in ipairs(ui.wordMarks) do
		m.wash:Hide()
		m.line:Hide()
		m.shade:Hide()
	end
end

function W.ShowWordMark(ink, from, to)
	if W.wordSpanMute or not (ui.reader and ui.text and ui.text.CalculateScreenAreaFromCharacterSpan
		and type(ink) == "string" and from and to and from <= to) then
		W.HideWordMark()
		return
	end
	local ok, areas = pcall(ui.text.CalculateScreenAreaFromCharacterSpan, ui.text, from, to + 1)
	if not ok then
		W.wordSpanMute = true
		W.HideWordMark()
		geterrorhandler()(areas)
		return
	end
	if type(areas) ~= "table" or issecretvalue(areas) or #areas == 0 then
		W.HideWordMark()
		return
	end
	local r = (tonumber(ink:sub(5, 6), 16) or 255) / 255
	local g = (tonumber(ink:sub(7, 8), 16) or 209) / 255
	local b = (tonumber(ink:sub(9, 10), 16) or 0) / 255
	local light = s.make == "window" and W.lightPaper == true
	local per = UI.Per(ui.reader)
	local barH = UI.Px(1.6, per, 1)
	local shadeH = UI.Px(1, per, 1)
	ui.wordMarks = ui.wordMarks or {}
	ui.reader.wordMarks = ui.wordMarks
	local shown = 0
	for i = 1, min(#areas, 2) do
		local a = areas[i]
		if type(a) == "table" and not issecretvalue(a.left) and not issecretvalue(a.bottom)
			and not issecretvalue(a.width) and not issecretvalue(a.height)
			and type(a.left) == "number" and type(a.bottom) == "number"
			and type(a.width) == "number" and type(a.height) == "number"
			and a.width > 1 and a.height > 0 then
			shown = shown + 1
			local m = ui.wordMarks[shown]
			if not m then
				m = {
					wash = W.Snap(ui.reader:CreateTexture(nil, "BACKGROUND")),
					shade = W.Snap(ui.reader:CreateTexture(nil, "OVERLAY", nil, 1)),
					line = W.Snap(ui.reader:CreateTexture(nil, "OVERLAY", nil, 2)),
				}
				ui.wordMarks[shown] = m
			end
			m.wash:SetColorTexture(r, g, b, light and 0.10 or 0.14)
			m.wash:ClearAllPoints()
			m.wash:SetPoint("BOTTOMLEFT", ui.text, "BOTTOMLEFT", a.left - 2, a.bottom)
			m.wash:SetPoint("TOPRIGHT", ui.text, "BOTTOMLEFT", a.left + a.width + 2, a.bottom + a.height)
			m.wash:Show()

			m.line:SetColorTexture(r, g, b, light and 0.85 or 0.90)
			m.line:ClearAllPoints()
			m.line:SetPoint("BOTTOMLEFT", ui.text, "BOTTOMLEFT", a.left, a.bottom - barH * 0.5)
			m.line:SetPoint("TOPRIGHT", ui.text, "BOTTOMLEFT", a.left + a.width, a.bottom + barH * 0.5)
			m.line:Show()

			if light then
				m.shade:SetColorTexture(0.14, 0.08, 0.03, 0.24)
			else
				m.shade:SetColorTexture(0, 0, 0, 0.55)
			end
			m.shade:ClearAllPoints()
			m.shade:SetPoint("BOTTOMLEFT", ui.text, "BOTTOMLEFT", a.left + shadeH * 0.5, a.bottom - barH * 0.5 - shadeH)
			m.shade:SetPoint("TOPRIGHT", ui.text, "BOTTOMLEFT", a.left + a.width + shadeH * 0.5, a.bottom - barH * 0.5)
			m.shade:Show()
		end
	end
	for i = shown + 1, #ui.wordMarks do
		local m = ui.wordMarks[i]
		m.wash:Hide()
		m.line:Hide()
		m.shade:Hide()
	end
end

function W.VoiceMenu(owner)
	if not Shy.Voice.Here() then return end
	if owner and owner.SetOpen then owner:SetOpen(true) end
	UI.ContextMenu(W.player or owner, function(root)
		local name = Shy.Voice.Name()
		local joined = Shy.Voice.Joined() == true
		root:CreateTitle(joined and "Quest Voice" or name)
		if joined then
			local pState = Shy.Voice.PlayerState(s.kind, s.pageAt)
			if pState == "speaking" then
				root:CreateButton("Stop voice", function() Shy.Voice.FullStop(s.pageAt) end)
				root:CreateButton("Replay from start", function() Shy.Voice.Replay(s.kind, s.pageAt) end)
			elseif pState then
				root:CreateButton("Play voice", function() Shy.Voice.Play(s.kind, s.pageAt) end)
			end
			local waiting = Shy.Voice.Waiting()
			if waiting > 0 then
				root:CreateButton(("Clear queue (%d waiting)"):format(waiting), function() Shy.Voice.StopAll() end)
			end
			root:CreateDivider()
		end
		root:CreateCheckbox("Quest and gossip voices",
			function() return Shy.Voice.PartsOn() == true end,
			function()
				Shy.Voice.SetPartsOn(not Shy.Voice.PartsOn())
				if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
			end)
		if Shy.Voice.Autoplay() ~= nil then
			root:CreateCheckbox("Read automatically",
				function() return Shy.Voice.Autoplay() == true end,
				function() Shy.Voice.SetAutoplay(not Shy.Voice.Autoplay()) end)
		end
		if Shy.Voice.GreetingsAny() ~= nil then
			root:CreateCheckbox("Read greetings every time",
				function() return Shy.Voice.GreetingsAny() == true end,
				function()
					Shy.Voice.SetGreetingsAny(not Shy.Voice.GreetingsAny())
					if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
				end)
		end
		if Shy.Voice.KeepInBackground() ~= nil then
			root:CreateCheckbox("Keep talking in background",
				function() return Shy.Voice.KeepInBackground() == true end,
				function() Shy.Voice.SetKeepInBackground(not Shy.Voice.KeepInBackground()) end)
		end
		root:CreateDivider()
		local id = (s.kind == "detail" or s.kind == "progress" or s.kind == "reward") and GetQuestID() or nil
		if id and not issecretvalue(id) and id > 0 and Shy.Voice.CanCompendium(id) then
			root:CreateButton("Open in Compendium", function() Shy.Voice.OpenCompendium(id) end)
		end
		if Shy.Voice.CanReport(s.pageAt, s.kind) then
			root:CreateButton("Report voice issue", function() Shy.Voice.Report(s.pageAt, s.kind) end)
		end
		if Shy.Voice.HasLogMenu() then
			root:CreateButton("Voice log...", function() Shy.Voice.ShowLogMenu(owner) end)
		end
		if joined then
			root:CreateButton(("Switch to %s player"):format(name), function()
				Shy.Voice.SetJoined(false)
				if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
			end)
		else
			root:CreateButton("Use built-in voice player", function()
				Shy.Voice.SetJoined(true)
				if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
			end)
		end
		root:CreateButton(("%s settings..."):format(name), function() Shy.Voice.OpenSettings() end)
	end, {
		side = "above",
		onHide = function() if owner and owner.SetOpen then owner:SetOpen(false) end end,
	})
end

-- The window's words stand a size under the stage's: a window is read closer, and narrow it must hold its lines.
function W.Smaller()
	return s.make == "window" and 1 or 0
end

-- The quest's own words: the stage's 16, the window's a little smaller again (WIN.text).
function W.Words()
	return s.make == "window" and WIN.text or 16
end

-- The shell: the make of the talk's window, on the talk's own (W.Build) and on a window of another addon's that
-- carries a talk on (ShySkin's vendor), so the two are the same to the unit and one can take the other's place
-- (Talk.Yield) with nothing in the band moving. The band under the header (your color's wash, a groove along its
-- foot), the speaker's square in it with the page's mark on its corner, the band's two lines and its pills, the foot
-- (a hover's: its floor under a groove and a lip of light) and the plain reading ground between the two.
--   local shell = Shy.Talk.Shell(win)     -- win: a UI.Window
--   shell.band, shell.foot, shell.ground (its color: ground.fill)
--   shell.face, shell.rim (what stands over a model), shell.slot, shell.emblem (shown for a speaker with no head)
--   shell.badge, shell.ring, shell.mark, shell.glyph    -- the page's mark; shell:Sign(letter, color) writes it, and
--                                         -- shell:Sign(nil, nil, name) shows one of Shy.Hover's glyphs there
--   shell.left                            -- where the band's words start, past the face
--   shell.role, shell.sub                 -- its two lines
--   shell.pills; shell:Pills(facts, y, from) -> shown   -- { { text, tone } } as pills at y, from shell.left (or
--                                         -- `from`, past something of yours on their line), as many as fit (tone:
--                                         -- "good", "bad", "alert", "hot" or none); nil puts them all away
--   shell:Head(unit) -> shown             -- the unit's head in the face (a model of the shell's own, shell.model,
--                                         -- framed and lit as the talk's), else the emblem; nil for nobody
--   shell:Who(unit)                       -- the line under the unit's name on its tooltip ("Trade Supplies"), or ""
--   shell:Answers(buttons, taken) -> x    -- UI.Buttons in the foot from its right end: the first filled, the rest
--                                         -- their words alone, each at its least width when short of room (taken:
--                                         -- what the foot's left end holds). x: where they end, from the foot's right.
--                                         -- Words stand in the middle of their button; button.keep is a width one
--                                         -- is held to while its words change, so nothing beside it moves
-- Shy.Talk.WIN: its measures (w, h, least, band, face, foot, pad, button, between, quiet, key, pill, pillGap).
W.Shelled = {}

-- Lit from the front and a little from the side, over a soft fill, so the face reads in the dark well
-- rather than standing in it as a shadow.
function W.Light()
	ui.headLight = ui.headLight or { omnidirectional = false, point = CreateVector3D(-1, 0.4, -0.3),
		ambientIntensity = 0.75, ambientColor = CreateColor(0.8, 0.8, 0.8),
		diffuseIntensity = 0.7, diffuseColor = CreateColor(1, 0.97, 0.92) }
	return ui.headLight
end

-- The camera on a model in a window's face: refocused to the square slot's aspect ratio first so heads are never cut
-- off at the top, then framed straight on at portrait zoom 1.
W.models = setmetatable({}, { __mode = "k" })

function W.Refocus(model)
	model.shyFocusW, model.shyFocusH = nil, nil
	if Shy.Head then
		Shy.Head.Refocus(model)
	elseif model.RefreshCamera then
		model:RefreshCamera()
	end
end

function W.Camera(model)
	W.Refocus(model)
	if model.SetModelScale then model:SetModelScale(1) end
	if model.SetPosition then model:SetPosition(0, 0, 0) end
	model:SetPortraitZoom(WIN.zoom)
	model:SetRotation(0)
	model:SetLight(true, W.Light())
end

function W.QueueRefocus()
	if W.refocusQueued then return end
	W.refocusQueued = true
	C_Timer.After(0, function()
		W.refocusQueued = false
		for model in pairs(W.models) do
			if model:IsVisible() then
				if model == ui.model and s.make ~= "window" then
					Frame()
				else
					W.Camera(model)
				end
			end
		end
	end)
end

function W.TrackModel(model)
	W.models[model] = true
	if not W.scaleListening then
		W.scaleListening = true
		Shy:On("SHY_HUD_SCALED", W.QueueRefocus)
	end
end

function W.Shell(win)
	local shell = setmetatable({ win = win, pills = {} }, { __index = W.Shelled })
	local head0 = UI.HEAD.window.line + UI.LINE
	-- The band and the foot stand on the window's body, inside the look's frame and its work round the edge
	-- (UI.PlaceBand, UI.PlaceFoot); the ground between them with them.
	UI.Body(win)

	-- The band: your color's wash from the left over the window's ground, a groove along its foot.
	local band = CreateFrame("Frame", nil, win)
	UI.PlaceBand(band, win, head0)
	band:SetHeight(WIN.band)
	band:SetFrameLevel(win:GetFrameLevel() + 2)
	shell.band = band
	band.fill = band:CreateTexture(nil, "BACKGROUND", nil, 0)
	band.fill:SetAllPoints()
	UI.Paint(band.fill, UI.GroundColor)
	Wash(band, "BACKGROUND", 1, Theme.Accent, 0.12):SetAllPoints()
	UI.Groove(band, "BOTTOM")

	-- The face: the model in a dark well, the slot's frame and the page's mark over it. A model draws over every texture
	-- of its own strata, so what stands over it is a strata up.
	local face = CreateFrame("Frame", nil, band)
	face:SetSize(WIN.face, WIN.face)
	face:SetPoint("LEFT", WIN.pad, 0)
	local well = face:CreateTexture(nil, "BACKGROUND")
	well:SetAllPoints()
	well:SetColorTexture(0, 0, 0, 0.6)
	shell.face = face
	local rim = CreateFrame("Frame", nil, face)
	rim:SetAllPoints()
	rim:SetFrameStrata(win:GetFrameStrata() == "HIGH" and "DIALOG" or "HIGH")
	shell.rim = rim
	shell.slot = Shy.Slot.New(rim, { well = false, hover = false })
	shell.emblem = rim:CreateTexture(nil, "ARTWORK")
	if Shy.Art.Set(shell.emblem, "note", 30) then
		UI.Tint(shell.emblem, INK.white, 0.88)
	else
		Shy.Hover.Glyph(shell.emblem, "note")
		UI.Tint(shell.emblem, C.head, 0.55)
		shell.emblem:SetSize(30, 30)
	end
	shell.emblem:SetPoint("CENTER")
	shell.emblem:Hide()
	-- The page's mark sits on the slot's corner, over its frame: a frame of its own a level up, since the slot's
	-- pieces are the rim's own textures and would draw over anything else of the rim's.
	local badge = CreateFrame("Frame", nil, rim)
	badge:SetAllPoints()
	badge:SetFrameLevel(rim:GetFrameLevel() + 2)
	shell.badge = badge
	local shade = Art(badge, "TalkRingShade", "ARTWORK", 1, INK.black, 0.8)
	shade:SetSize(WIN.ring * 1.48, WIN.ring * 1.48)
	shade:SetPoint("CENTER", face, "BOTTOMRIGHT", -2, 2)
	shell.shade = shade
	local ring = Art(badge, "TalkRing", "ARTWORK", 2, Theme.skin.metal)
	ring:SetSize(WIN.ring, WIN.ring)
	ring:SetPoint("CENTER", shade, "CENTER")
	shell.ring = ring
	shell.mark = Shadowed(badge:CreateFontString(nil, "OVERLAY"))
	UI.TitleFace(shell.mark, UI.TYPE.card)
	Theme.Centre(shell.mark, ring)   -- by its ink: the "!" stands left of its own box
	shell.glyph = badge:CreateTexture(nil, "OVERLAY")
	if Shy.Art.Set(shell.glyph, "talk", 20) then
		shell.glyphPictured = true
		UI.Tint(shell.glyph, INK.white, 1)
	else
		shell.glyph:SetSize(12, 12)
		Shy.Hover.Glyph(shell.glyph, "talk")
		UI.Tint(shell.glyph, C.hot)
	end
	shell.glyph:SetPoint("CENTER", shade, "CENTER")
	shell.glyph:Hide()

	-- The band's words, past the face: on a list, who the speaker is (or where you are) and what waits there.
	shell.left = WIN.pad + WIN.face + 14
	shell.role = Shadowed(band:CreateFontString(nil, "OVERLAY"))
	shell.role:SetFontObject(UI.NameFont(UI.TYPE.figure))
	UI.Ink(shell.role, C.head)
	shell.role:SetPoint("TOPLEFT", band, "TOPLEFT", shell.left, -18)
	shell.role:SetJustifyH("LEFT")
	shell.role:SetWordWrap(false)
	shell.sub = Shadowed(band:CreateFontString(nil, "OVERLAY"))
	shell.sub:SetFontObject(UI.TextFont(UI.TYPE.body))
	UI.Ink(shell.sub, C.dim)
	shell.sub:SetPoint("TOPLEFT", shell.role, "BOTTOMLEFT", 0, -7)
	shell.sub:SetJustifyH("LEFT")
	shell.sub:SetWordWrap(false)

	-- The foot: the family's foot band (UI.FootBand), as every window's.
	local foot = CreateFrame("Frame", nil, win)
	UI.PlaceFoot(foot, win)
	foot:SetHeight(WIN.foot)
	foot:SetFrameLevel(win:GetFrameLevel() + 6)
	shell.foot = UI.FootBand(foot)

	-- The reading ground: the look keeps the frame, the band and the foot; the words and the answers stand on the
	-- window's own plain color, never on a look's art. It follows the Background as the window's own ground does.
	local ground = CreateFrame("Frame", nil, win)
	ground:SetPoint("TOPLEFT", band, "BOTTOMLEFT")
	ground:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT")
	ground:SetFrameLevel(win:GetFrameLevel() + 1)
	ground.fill = ground:CreateTexture(nil, "BACKGROUND")
	ground.fill:SetAllPoints()
	UI.Paint(ground.fill, UI.GroundColor)   -- (the theme's ground, as every window's)
	shell.ground = ground
	return shell
end

-- The page's mark: a letter ("!", "?") in a color inside its ring, or a painted Shy.Art sign worn whole at the corner.
function W.Shelled:Sign(mark, color, glyph)
	self.mark:SetShown(mark ~= nil)
	self.glyph:SetShown(mark == nil)
	self.mark:SetText(mark or "")
	if mark then UI.Ink(self.mark, color) end
	local subject = glyph and (OPTIONS.signAlias[glyph] or glyph) or nil
	if subject and subject ~= self.glyphName then
		self.glyphName = subject
		if Shy.Art.Set(self.glyph, subject, 20) then
			self.glyphPictured = true
			UI.Tint(self.glyph, INK.white, 1)
		else
			self.glyphPictured = false
			self.glyph:SetSize(12, 12)
			Shy.Hover.Glyph(self.glyph, subject)
			UI.Tint(self.glyph, C.hot)
		end
	end
	local hideRing = mark == nil and self.glyphPictured == true
	self.ring:SetShown(not hideRing)
	if self.shade then self.shade:SetAlpha(hideRing and 0.55 or 0.8) end
end

-- Facts as pills along the band from its words' start, as many as fit its width; the rest are left out.
function W.Shelled:Pills(facts, y, from)
	local shown = 0
	local x = from or self.left
	local room = W.Width0(self.win) - 4 - WIN.pad   -- (the band's width, from the window's: the band is laid later)
	for _, fact in ipairs(facts or {}) do
		if type(fact.text) == "string" and fact.text ~= "" then
			local pill = self.pills[shown + 1]
			if not pill then
				pill = CreateFrame("Frame", nil, self.band)
				pill:SetHeight(WIN.pill)
				pill.fill = pill:CreateTexture(nil, "BACKGROUND")
				pill.fill:SetAllPoints()
				pill.edge = pill:CreateTexture(nil, "BORDER")
				pill.edge:SetPoint("TOPLEFT")
				pill.edge:SetPoint("BOTTOMLEFT")
				pill.edge:SetWidth(2)
				pill.icon = pill:CreateTexture(nil, "ARTWORK")
				pill.icon:SetSize(12, 12)
				pill.icon:SetPoint("LEFT", 6, 0)
				pill.icon:Hide()
				pill.text = Shadowed(pill:CreateFontString(nil, "OVERLAY"))
				pill.text:SetFontObject(UI.TextFont(UI.TYPE.note))
				pill.text:SetPoint("LEFT", 8, 0)
				pill.text:SetWordWrap(false)
				pill:SetScript("OnEnter", TipOn)
				pill:SetScript("OnLeave", TipOff)
				pill:SetScript("OnHide", TipOff)
				self.pills[shown + 1] = pill
			end
			local hasIcon = fact.icon ~= nil
			pill.text:ClearAllPoints()
			pill.text:SetPoint("LEFT", hasIcon and 21 or 8, 0)
			pill.text:SetText(fact.text)
			local wide = math.ceil(pill.text:GetStringWidth() + (hasIcon and 29 or 16))
			if x + wide > room then break end
			shown = shown + 1
			if hasIcon then
				pill.icon:SetTexture(fact.icon)
				pill.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				pill.icon:Show()
			else
				pill.icon:Hide()
			end
			pill.tip = fact.tip
			pill:EnableMouse(fact.tip ~= nil)
			local tone = W.TONE[fact.tone]
			UI.Paint(pill.fill, tone or C.text, tone and 0.16 or 0.07)
			UI.Paint(pill.edge, tone or C.dim, 0.9)
			UI.Ink(pill.text, tone or C.text)
			pill:SetWidth(wide)
			pill:ClearAllPoints()
			pill:SetPoint("TOPLEFT", self.band, "TOPLEFT", x, y)
			pill:Show()
			x = x + wide + WIN.pillGap
		end
	end
	for i = shown + 1, #self.pills do self.pills[i]:Hide() end
	return shown
end

-- Who a unit is beyond its name: the line under it on its tooltip ("Innkeeper", "Trade Supplies"), else "".
function W.Shelled:Who(unit)
	if not unit then return "" end
	local ok, text = pcall(function()
		local data = C_TooltipInfo.GetUnit(unit)
		local line = data and data.lines and data.lines[2]
		return line and line.leftText
	end)
	if not ok or type(text) ~= "string" or issecretvalue(text) or text == "" or text:find(LEVEL, 1, true) then return "" end
	return text
end

-- The unit's head in the face, in a model of the shell's own (the talk's window lends its own instead: W.Make).
-- Asked while the model is shown, and again whenever it shows: hidden, a model neither takes a unit nor keeps one.
function W.Shelled:Head(unit)
	local model = self.model
	if not model then
		model = CreateFrame("PlayerModel", nil, self.face)
		model:SetPoint("TOPLEFT", self.face, "TOPLEFT", 1, -1)
		model:SetPoint("BOTTOMRIGHT", self.face, "BOTTOMRIGHT", -1, 1)
		model:SetFrameLevel(self.face:GetFrameLevel() + 1)
		model:SetKeepModelOnHide(true)
		model:SetScript("OnShow", function() self:Head(self.unit) end)
		model:SetScript("OnModelLoaded", W.Camera)
		model:HookScript("OnSizeChanged", W.QueueRefocus)
		W.TrackModel(model)
		self.model = model
	end
	self.unit = unit
	local shown = false
	if unit and model:IsVisible() then
		local exists = UnitExists(unit)
		local withheld = C_Secrets.ShouldUnitIdentityBeSecret(unit)
		if not issecretvalue(exists) and exists and not issecretvalue(withheld) and not withheld then
			local ok, set = pcall(model.SetUnit, model, unit)
			shown = ok and (issecretvalue(set) or set ~= false)
		end
	end
	if shown then W.Camera(model) else model:ClearModel() end
	self.emblem:SetShown(not shown)
	return shown
end

-- UI.Buttons in the foot, from its right end: the first is the page's answer, filled; the others are their words
-- alone. Short of room each takes the width of its words.
function W.Shelled:Answers(buttons, taken)
	local gap = WIN.between
	local room = W.Width0(self.win) - 4 - 2 * WIN.button - (taken or 0)
	local need = 0
	for i, b in ipairs(buttons) do
		local quiet = i > 1
		b:SetPrimary(not quiet)
		b:SetBare(quiet)
		local wide = b.text:GetUnboundedStringWidth()
		wide = (issecretvalue(wide) or not wide) and 0 or math.ceil(wide)
		local keep = b.keep or 0
		b.full = quiet and (wide + 2 * WIN.quiet) or max(96, wide + 34, keep)
		b.least = quiet and b.full or max(wide + 22, keep - 12)
		need = need + b.full + (i > 1 and gap or 0)
	end
	local least = need > room
	local right = -WIN.button
	for _, b in ipairs(buttons) do
		b:SetWidth(least and b.least or b.full)
		b.text:SetWidth(b:GetWidth() - 8)
		b.text:SetWordWrap(false)
		b.text:SetJustifyH("CENTER")
		b:ClearAllPoints()
		b:SetPoint("RIGHT", self.foot, "RIGHT", right, 0)
		b:Show()
		right = right - b:GetWidth() - gap
	end
	return right
end

function W.Build()
	if W.win then return end
	local win = UI.Window({
		id = "shytalk.window", name = "ShyTalkWindow", title = "", width = WIN.w, height = WIN.h,
		point = { "TOPLEFT", "TOPLEFT", 16, -116 },
		shown = function() return s.make == "window" and (s.open or s.leaving ~= nil) end,
		head = { size = "window", title = " " },
		hang = true,
		-- Closed (its ×, Esc): the talk ends, as the game's window ends it.
		onClose = function()
			if not s.open then return end
			Shut()
			if s.kind then Close() end
		end,
	})
	W.win = win
	Shy:Fire("SHY_TALK_WINDOW", win)   -- (ShySkin dresses it: your theme, or the game's own look)
	-- Its band, face, foot and ground: the shell's.
	local shell = W.Shell(win)
	W.shell = shell
	local band, foot, face, ground = shell.band, shell.foot, shell.face, shell.ground
	W.band, W.foot, W.face, W.ground = band, foot, face, ground
	W.rim, W.slot, W.emblem, W.badge, W.ring, W.mark, W.glyph = shell.rim, shell.slot, shell.emblem, shell.badge, shell.ring, shell.mark, shell.glyph
	W.left, W.role, W.sub, W.pills = shell.left, shell.role, shell.sub, shell.pills

	-- Pixel-snapped 2px live playback progress bar along the top seam of the footer (accent when speaking, amber when paused).
	local progressTrack = W.Snap(foot:CreateTexture(nil, "OVERLAY", nil, 2))
	progressTrack:SetPoint("TOPLEFT", foot, "TOPLEFT", 0, 0)
	progressTrack:SetPoint("TOPRIGHT", foot, "TOPRIGHT", 0, 0)
	progressTrack:SetHeight(2)
	progressTrack:SetColorTexture(0, 0, 0, 0.45)
	progressTrack:Hide()
	W.progressTrack = progressTrack

	local progress = W.Snap(foot:CreateTexture(nil, "OVERLAY", nil, 3))
	progress:SetPoint("TOPLEFT", foot, "TOPLEFT", 0, 0)
	progress:SetHeight(2)
	UI.Paint(progress, Theme.Accent, 0.95)
	progress:Hide()
	W.progress = progress

	-- Cohesive 26px Audio Player Deck (UI.Keyed capsule matching Accept's exact height, bevel, gloss, and 12px margin).
	local player = CreateFrame("Frame", nil, foot)
	player:SetSize(160, WIN.key)
	player:SetPoint("LEFT", foot, "LEFT", WIN.button, 0)
	player:SetFrameLevel(foot:GetFrameLevel() + 2)
	Keyed(player)
	UI.Tint(player.fill, C.bg, 0.96)
	UI.Tint(player.edge, Theme.skin.metal)
	player.light:SetAlpha(0)
	player:Hide()
	W.player = player
	W.playerDividers = {}

	local function DeckCell(wide, title, desc, fn)
		local b = CreateFrame("Button", nil, player)
		b:SetSize(wide, WIN.key)
		b:SetFrameLevel(player:GetFrameLevel() + 2)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b.tone = W.Snap(b:CreateTexture(nil, "BACKGROUND", nil, 2))
		b.tone:SetPoint("TOPLEFT", 0, -2)
		b.tone:SetPoint("BOTTOMRIGHT", 0, 2)
		b.tone:SetColorTexture(1, 1, 1, 0)
		b.hoverFill = W.Snap(b:CreateTexture(nil, "BACKGROUND", nil, 3))
		b.hoverFill:SetPoint("TOPLEFT", 0, -2)
		b.hoverFill:SetPoint("BOTTOMRIGHT", 0, 2)
		b.hoverFill:SetColorTexture(1, 1, 1, 0)
		b.content = CreateFrame("Frame", nil, b)
		b.content:SetAllPoints()
		b.glyphs = {}
		b.restColor = C.text
		function b:RefreshLook()
			local active = not self.dimmed and (self.hovered or self.isOpen)
			local press = not self.dimmed and self.pressed
			self.hoverFill:SetColorTexture(1, 1, 1, press and 0.14 or (active and 0.08 or 0))
			local ink = (active or press) and C.head or self.restColor
			for _, g in ipairs(self.glyphs) do
				UI.Tint(g, ink)
			end
			if self.text then
				UI.Ink(self.text, (active or press) and C.head or self.restColor)
			end
			self.content:ClearAllPoints()
			if press then
				self.content:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -1)
				self.content:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, -1)
			else
				self.content:SetAllPoints()
			end
		end
		function b:SetEnabledCell(on)
			local dim = not on
			if self.dimmed == dim then return end
			self.dimmed = dim
			if dim then self.hovered, self.pressed = false, false end
			self.content:SetAlpha(dim and 0.28 or 1)
			self:RefreshLook()
		end
		function b:SetRest(color)
			if self.restColor == color then return end
			self.restColor = color or C.text
			self:RefreshLook()
		end
		function b:SetOpen(open)
			open = open == true
			if self.isOpen == open then return end
			self.isOpen = open
			self:RefreshLook()
		end
		function b:SetTone(color, alpha)
			if color and (alpha or 0) > 0 then
				UI.Paint(self.tone, color, alpha)
			else
				self.tone:SetColorTexture(1, 1, 1, 0)
			end
		end
		b:SetScript("OnEnter", function(self)
			if self.dimmed then return end
			self.hovered = true
			self:RefreshLook()
		end)
		b:SetScript("OnLeave", function(self)
			self.hovered, self.pressed = false, false
			self:RefreshLook()
		end)
		b:SetScript("OnMouseDown", function(self)
			if self.dimmed then return end
			self.pressed = true
			self:RefreshLook()
		end)
		b:SetScript("OnMouseUp", function(self)
			if not self.pressed then return end
			self.pressed = false
			self:RefreshLook()
		end)
		b:SetScript("OnHide", function(self)
			if self.hovered or self.pressed then
				self.hovered, self.pressed = false, false
				self:RefreshLook()
			end
		end)
		b:SetScript("OnClick", function(self, button)
			if self.dimmed then return end
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			fn(self, button)
		end)
		if title then UI.Help(b, title, desc) end
		return b
	end

	-- Cell 1: Lead Play / Stop cell (30x26 in transport mode: Play ▶ when ready, Stop ■ while speaking; WoW PlaySoundFile cannot seek mid-file).
	local voice
	voice = DeckCell(30, function()
		if voice.mode == "swap" then return "Use built-in voice player" end
		if voice.mode == "unmute" then return "Voices are muted" end
		local _, elapsed, length = Shy.Voice.Progress(s.pageAt)
		local total = length or Shy.Voice.Length(s.kind, s.pageAt)
		if W.state == "speaking" then
			local suffix = (total and total > 0) and ("  (" .. W.Time(elapsed or 0) .. " / " .. W.Time(total) .. ")") or ""
			return "Stop" .. suffix
		end
		if W.state then
			local suffix = (total and total > 0) and ("  (" .. W.Time(total) .. ")") or ""
			return "Play" .. suffix
		end
		if W.canContribute then return "Contribute voice" end
		return "No voice recording"
	end, function()
		if voice.mode == "swap" then
			return ("Switches from %s's floating frame back to the quest window's built-in audio player and word highlighting."):format(Shy.Voice.Name())
		end
		if voice.mode == "unmute" then return "Click to turn quest and gossip voices back on. Right-click for options." end
		if W.state == "speaking" then return "Stops playback and resets to 0:00. Right-click for voice options." end
		if W.state then return "Plays this page's voice recording from the start. Right-click for voice options." end
		if W.canContribute then return "Click to send this page's text so it can be voiced." end
		return "Click or right-click for voice options."
	end, function(self, button)
		if button == "RightButton" then W.VoiceMenu(self) return end
		if self.mode == "swap" then
			Shy.Voice.SetJoined(true)
			if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
		elseif self.mode == "unmute" then
			Shy.Voice.SetPartsOn(true)
			if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
		elseif W.state == "speaking" then
			Shy.Voice.FullStop(s.pageAt)
		elseif W.state then
			Shy.Voice.Play(s.kind, s.pageAt)
		elseif W.canContribute then
			Shy.Voice.Contribute(true)
		else
			W.VoiceMenu(self)
		end
	end)
	voice.glyph = voice.content:CreateTexture(nil, "OVERLAY")
	UI.Mipped(voice.glyph, Shy.Skin.GLYPH.chevron)
	UI.GlyphFit(voice.glyph, 10)
	voice.stopBox = W.Snap(voice.content:CreateTexture(nil, "OVERLAY"))
	voice.stopBox:SetTexture("Interface\\Buttons\\WHITE8x8")
	voice.stopBox:SetSize(8, 8)
	voice.stopBox:SetPoint("CENTER", voice.content, "CENTER", 0, 0)
	voice.stopBox:Hide()
	voice.text = Shadowed(voice.content:CreateFontString(nil, "OVERLAY"))
	UI.TitleFace(voice.text, UI.TYPE.body)
	voice.text:SetPoint("LEFT", voice.content, "LEFT", 25, 0)
	voice.text:SetWordWrap(false)
	voice.text:Hide()
	voice.glyphs = { voice.glyph, voice.stopBox }
	function voice:SetAction(mode, label)
		if self.mode == mode and self.label == label then return end
		self.mode, self.label = mode, label
		local pill = label ~= nil and label ~= ""
		self.text:SetText(label or "")
		self.text:SetShown(pill)
		self.stopBox:SetShown(mode == "stop")
		if mode == "stop" then
			self.glyph:Hide()
		else
			if mode == "plus" then
				UI.Mipped(self.glyph, Shy.Skin.GLYPH.plus)
				self.glyph:SetTexCoord(0, 1, 0, 1)
				UI.GlyphFit(self.glyph, 11)
			elseif mode == "mute" or mode == "unmute" then
				UI.Mipped(self.glyph, Shy.Skin.GLYPH.voice)
				self.glyph:SetTexCoord(0, 1, 0, 1)
				UI.GlyphFit(self.glyph, 12)
			else
				UI.Mipped(self.glyph, Shy.Skin.GLYPH.chevron)
				self.glyph:SetTexCoord(0, 1, 0, 1)
				UI.GlyphFit(self.glyph, 10)
			end
			self.glyph:ClearAllPoints()
			if pill then
				self.glyph:SetPoint("LEFT", self.content, "LEFT", 10, 0)
			else
				self.glyph:SetPoint("CENTER", self.content, "CENTER", 1, 0)
			end
			self.glyph:Show()
		end
		if pill then
			local wide = self.text:GetUnboundedStringWidth()
			if issecretvalue(wide) or not wide or wide <= 0 then wide = 42 end
			self:SetWidth(max(76, math.ceil(wide + 36)))
		else
			self:SetWidth(30)
		end
		self:RefreshLook()
	end
	voice:RefreshLook()
	W.voice = voice
	W.stop = voice
	W.stopAll = voice

	-- Cell 3: Replay from 0:00 (28x26, crisp 13px reset arrow).
	local resetGlyph = UI.MenuGlyph("reset")[1]
	local replay = DeckCell(28, "Replay from start", "Restarts this page's voice recording from 0:00.", function(self, button)
		if button == "RightButton" then W.VoiceMenu(self) return end
		Shy.Voice.Replay(s.kind, s.pageAt)
	end)
	replay.icon = replay.content:CreateTexture(nil, "OVERLAY")
	UI.Mipped(replay.icon, resetGlyph[1])
	replay.icon:SetTexCoord(unpack(resetGlyph.coords))
	UI.GlyphFit(replay.icon, 13)
	replay.icon:SetPoint("CENTER", replay.content, "CENTER", 0, 0)
	replay.glyphs = { replay.icon }
	replay:RefreshLook()
	W.replay = replay

	-- Cell 4: Skip forward (28x26, crisp 11px skip glyph + queue count badge when lines wait).
	local skip = DeckCell(28, "Skip line", function()
		local list = Shy.Voice.Queue()
		if #list > 0 then
			local first = list[1]
			local who = first.speaker and (first.speaker .. ": ") or ""
			return "Skips this line and plays next: " .. who .. first.title
		end
		return "Skips past the current voice line."
	end, function(self, button)
		if button == "RightButton" then W.VoiceMenu(self) return end
		Shy.Voice.Skip(s.pageAt)
	end)
	skip.icon = skip.content:CreateTexture(nil, "OVERLAY")
	UI.Mipped(skip.icon, Shy.Skin.GLYPH.pageSkip)
	UI.GlyphFit(skip.icon, 11)
	skip.icon:SetPoint("CENTER", skip.content, "CENTER", 0, 0)
	skip.badge = Shadowed(skip.content:CreateFontString(nil, "OVERLAY"))
	UI.TitleFace(skip.badge, 9)
	UI.Ink(skip.badge, C.alert)
	skip.badge:SetPoint("BOTTOMRIGHT", skip.content, "BOTTOMRIGHT", -2, 2)
	skip.badge:Hide()
	skip.glyphs = { skip.icon }
	skip:RefreshLook()
	W.skip = skip

	-- Cell 4: Tabular Time Readout ("0:08 / 0:34", measured once so digits never jitter capsule width).
	local timeCell = DeckCell(68, "Playback time", "Click to play or stop. Right-click for voice options.", function(self, button)
		if button == "RightButton" then W.VoiceMenu(self) return end
		if W.state == "speaking" then
			Shy.Voice.FullStop(s.pageAt)
		elseif W.state then
			Shy.Voice.Play(s.kind, s.pageAt)
		end
	end)
	timeCell.readout = Shadowed(timeCell.content:CreateFontString(nil, "OVERLAY"))
	timeCell.readout:SetFontObject(UI.TextFont(UI.TYPE.note))
	UI.Ink(timeCell.readout, C.dim)
	timeCell.readout:SetWordWrap(false)
	timeCell.readout:SetText("0:00 / 0:00")
	local fullRef = timeCell.readout:GetUnboundedStringWidth()
	if issecretvalue(fullRef) or not fullRef or fullRef <= 0 then fullRef = 54 end
	W.timeFullW = math.ceil(fullRef + 16)
	timeCell.readout:SetText("0:00")
	local shortRef = timeCell.readout:GetUnboundedStringWidth()
	if issecretvalue(shortRef) or not shortRef or shortRef <= 0 then shortRef = 24 end
	W.timeShortW = math.ceil(shortRef + 14)
	timeCell:SetWidth(W.timeFullW)
	Centre(timeCell.readout, timeCell.content)
	timeCell:Hide()
	W.timeCell = timeCell

	-- Cell 6: Voice Options Gear (28x26, opens popup menu right above the player deck; right-click quick-swaps player).
	local voiceMode = DeckCell(28, "Voice options", function()
		local name = Shy.Voice.Name()
		return ("Configure playback, background audio, autoplay, Compendium, or switch between the built-in player and %s."):format(name)
	end, function(self, button)
		if button == "RightButton" then
			Shy.Voice.SetJoined(not Shy.Voice.Joined())
			if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
			return
		end
		W.VoiceMenu(self)
	end)
	voiceMode.icon = voiceMode.content:CreateTexture(nil, "OVERLAY")
	UI.Mipped(voiceMode.icon, Shy.Skin.GLYPH.gear)
	UI.GlyphFit(voiceMode.icon, 12)
	voiceMode.icon:SetPoint("CENTER", voiceMode.content, "CENTER", 0, 0)
	voiceMode.glyphs = { voiceMode.icon }
	voiceMode:RefreshLook()
	W.voiceMode = voiceMode

	-- Hidden compatibility handles on win.* (actions live cleanly in the transport deck and gear menu).
	local function HiddenHandle()
		local h = CreateFrame("Button", nil, foot)
		h:Hide()
		return h
	end
	W.compendium, W.report, W.contribute, W.voiceOn = HiddenHandle(), HiddenHandle(), HiddenHandle(), HiddenHandle()

	-- Full-bleed paper surface across the entire content ground (no scrollbar, no dark framing margins).
	local page = UI.PaperPage(ground, { feather = WIN.feather })
	page:SetAllPoints(ground)
	page:SetFrameLevel(ground:GetFrameLevel() + 1)
	W.page = page

	local sheet = CreateFrame("Frame", nil, ground)
	sheet:SetAllPoints(ground)
	sheet:SetClipsChildren(true)
	sheet:SetFrameLevel(page:GetFrameLevel() + 2)
	sheet:EnableMouseWheel(true)
	W.sheet = sheet

	local bodyScroll = CreateFrame("ScrollFrame", nil, sheet)
	bodyScroll:SetClipsChildren(true)
	bodyScroll:SetFrameLevel(sheet:GetFrameLevel() + 2)
	bodyScroll:EnableMouseWheel(true)
	bodyScroll:Hide()
	W.bodyScroll = bodyScroll

	local scrollTrack = sheet:CreateTexture(nil, "ARTWORK")
	scrollTrack:SetWidth(3)
	scrollTrack:SetPoint("TOPRIGHT", bodyScroll, "TOPRIGHT", 10, 0)
	scrollTrack:SetPoint("BOTTOMRIGHT", bodyScroll, "BOTTOMRIGHT", 10, 0)
	scrollTrack:Hide()
	local scrollThumb = sheet:CreateTexture(nil, "OVERLAY")
	scrollThumb:SetWidth(3)
	scrollThumb:Hide()
	W.scrollTrack, W.scrollThumb = scrollTrack, scrollThumb

	local function ScrollFade(isBottom)
		local f = CreateFrame("Frame", nil, sheet)
		f:SetFrameLevel(sheet:GetFrameLevel() + 5)
		f:SetHeight(18)
		if isBottom then
			f:SetPoint("BOTTOMLEFT", bodyScroll, "BOTTOMLEFT", 0, 0)
			f:SetPoint("BOTTOMRIGHT", bodyScroll, "BOTTOMRIGHT", 0, 0)
		else
			f:SetPoint("TOPLEFT", bodyScroll, "TOPLEFT", 0, 0)
			f:SetPoint("TOPRIGHT", bodyScroll, "TOPRIGHT", 0, 0)
		end
		f.tex = f:CreateTexture(nil, "OVERLAY")
		f.tex:SetAllPoints()
		f.tex:SetColorTexture(1, 1, 1, 1)
		f.line = W.Snap(f:CreateTexture(nil, "OVERLAY"))
		f.line:SetHeight(1)
		if isBottom then
			f.line:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
			f.line:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
		else
			f.line:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
			f.line:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
		end
		f:Hide()
		return f
	end
	local scrollFadeBottom = ScrollFade(true)
	local scrollFadeTop = ScrollFade(false)
	W.scrollFadeBottom, W.scrollFadeTop = scrollFadeBottom, scrollFadeTop

	function W.UpdateScrollBar()
		local maxScroll = W.bodyScrollMax or 0
		if not (W.bodyScrollCanScroll and maxScroll > 1 and W.bodyScroll:IsShown()) then
			scrollTrack:Hide()
			scrollThumb:Hide()
			scrollFadeBottom:Hide()
			scrollFadeTop:Hide()
			return
		end
		local viewH = max(1, W.bodyScrollViewH or 1)
		local contentH = max(viewH, W.bodyScrollContentH or viewH)
		local thumbH = min(viewH, max(24, math.floor(viewH * (viewH / contentH) + 0.5)))
		local cur = max(0, min(maxScroll, W.bodyScrollAt or 0))
		local offset = math.floor((cur / maxScroll) * (viewH - thumbH) + 0.5)
		if W.lightPaper then
			scrollTrack:SetColorTexture(0.20, 0.13, 0.06, 0.14)
			scrollThumb:SetColorTexture(0.28, 0.18, 0.09, 0.45)
		else
			UI.Paint(scrollTrack, C.border, 0.35)
			UI.Paint(scrollThumb, C.hot, 0.75)
		end
		scrollThumb:SetHeight(thumbH)
		scrollThumb:ClearAllPoints()
		scrollThumb:SetPoint("TOPRIGHT", scrollTrack, "TOPRIGHT", 0, -offset)
		scrollTrack:Show()
		scrollThumb:Show()

		local sr, sg, sb = W.lightPaper and 0.12 or 0, W.lightPaper and 0.07 or 0, W.lightPaper and 0.02 or 0
		local botStrength = min(1, max(0, (maxScroll - cur) / 18))
		if botStrength > 0.02 then
			scrollFadeBottom.tex:SetGradient("VERTICAL", CreateColor(sr, sg, sb, 0.24 * botStrength), CreateColor(sr, sg, sb, 0))
			if W.lightPaper then
				scrollFadeBottom.line:SetColorTexture(0.20, 0.13, 0.06, 0.22 * botStrength)
			else
				UI.Paint(scrollFadeBottom.line, C.border, UI.RULE.line * botStrength)
			end
			scrollFadeBottom:Show()
		else
			scrollFadeBottom:Hide()
		end
		local topStrength = min(1, max(0, cur / 18))
		if topStrength > 0.02 then
			scrollFadeTop.tex:SetGradient("VERTICAL", CreateColor(sr, sg, sb, 0), CreateColor(sr, sg, sb, 0.24 * topStrength))
			if W.lightPaper then
				scrollFadeTop.line:SetColorTexture(0.20, 0.13, 0.06, 0.22 * topStrength)
			else
				UI.Paint(scrollFadeTop.line, C.border, UI.RULE.line * topStrength)
			end
			scrollFadeTop:Show()
		else
			scrollFadeTop:Hide()
		end

		local sr, sg, sb = W.lightPaper and 0.12 or 0, W.lightPaper and 0.07 or 0, W.lightPaper and 0.02 or 0
		local botStrength = min(1, max(0, (maxScroll - cur) / 18))
		if botStrength > 0.02 then
			scrollFadeBottom.tex:SetGradient("VERTICAL", CreateColor(sr, sg, sb, 0.24 * botStrength), CreateColor(sr, sg, sb, 0))
			if W.lightPaper then
				scrollFadeBottom.line:SetColorTexture(0.20, 0.13, 0.06, 0.22 * botStrength)
			else
				UI.Paint(scrollFadeBottom.line, C.border, UI.RULE.line * botStrength)
			end
			scrollFadeBottom:Show()
		else
			scrollFadeBottom:Hide()
		end
		local topStrength = min(1, max(0, cur / 18))
		if topStrength > 0.02 then
			scrollFadeTop.tex:SetGradient("VERTICAL", CreateColor(sr, sg, sb, 0), CreateColor(sr, sg, sb, 0.24 * topStrength))
			if W.lightPaper then
				scrollFadeTop.line:SetColorTexture(0.20, 0.13, 0.06, 0.22 * topStrength)
			else
				UI.Paint(scrollFadeTop.line, C.border, UI.RULE.line * topStrength)
			end
			scrollFadeTop:Show()
		else
			scrollFadeTop:Hide()
		end
	end

	function W.OnWheel(delta)
		if W.bodyScrollCanScroll and (W.bodyScrollMax or 0) > 1 then
			local cur = W.bodyScrollAt or 0
			local step = 36
			local nxt = delta < 0 and min(W.bodyScrollMax, cur + step) or max(0, cur - step)
			if nxt ~= cur then
				W.bodyScrollAt = nxt
				bodyScroll:SetVerticalScroll(nxt)
				W.UpdateScrollBar()
			end
			return
		end
		if delta < 0 then Advance(false) else Back() end
	end
	sheet:SetScript("OnMouseWheel", function(_, delta) W.OnWheel(delta) end)
	bodyScroll:SetScript("OnMouseWheel", function(_, delta) W.OnWheel(delta) end)

	local divider = sheet:CreateTexture(nil, "ARTWORK")
	divider:SetHeight(1)
	divider:Hide()
	W.divider = divider

	-- Book-style paging bar at the bottom of the parchment (shown only when content spans 2+ pages).
	local pager = CreateFrame("Frame", nil, sheet)
	pager:SetSize(168, 24)
	pager:SetPoint("BOTTOM", sheet, "BOTTOM", 0, 8)
	pager:SetFrameLevel(sheet:GetFrameLevel() + 6)
	pager.label = Shadowed(pager:CreateFontString(nil, "OVERLAY"))
	UI.TitleFace(pager.label, UI.TYPE.body)
	pager.label:SetPoint("CENTER", pager, "CENTER", 0, 0)
	local function PagerArrow(isNext)
		local b = CreateFrame("Button", nil, pager)
		b:SetSize(26, 24)
		b:SetPoint(isNext and "RIGHT" or "LEFT", pager, isNext and "RIGHT" or "LEFT", 0, 0)
		b.hoverFill = W.Snap(b:CreateTexture(nil, "BACKGROUND"))
		b.hoverFill:SetPoint("TOPLEFT", 2, -2)
		b.hoverFill:SetPoint("BOTTOMRIGHT", -2, 2)
		b.hoverFill:SetColorTexture(0, 0, 0, 0)
		b.icon = b:CreateTexture(nil, "OVERLAY")
		UI.Mipped(b.icon, Shy.Skin.GLYPH.chevron)
		UI.GlyphFit(b.icon, 10)
		if not isNext then b.icon:SetTexCoord(1, 0, 0, 1) end
		b.icon:SetPoint("CENTER", 0, 0)
		b:SetScript("OnEnter", function(self)
			if self.dimmed then return end
			self.hoverFill:SetColorTexture(W.lightPaper and 0.16 or 1, W.lightPaper and 0.10 or 1, W.lightPaper and 0.04 or 1, 0.10)
		end)
		b:SetScript("OnLeave", function(self)
			self.hoverFill:SetColorTexture(0, 0, 0, 0)
			self.icon:SetPoint("CENTER", 0, 0)
		end)
		b:SetScript("OnMouseDown", function(self)
			if not self.dimmed then self.icon:SetPoint("CENTER", 0, -1) end
		end)
		b:SetScript("OnMouseUp", function(self)
			self.icon:SetPoint("CENTER", 0, 0)
		end)
		b:SetScript("OnClick", function(self)
			if self.dimmed then return end
			if isNext then Advance(false) else Back() end
		end)
		return b
	end
	pager.prev = PagerArrow(false)
	pager.next = PagerArrow(true)
	pager:Hide()
	W.pager = pager

	W.playerCells = { W.voice, W.replay, W.skip, W.timeCell, W.voiceMode }
	W.voiceButtons = W.playerCells

	Shy:On("SHY_BODY", function(box)
		if box == win and s.make == "window" then
			W.Width()
			if s.open and s.kind then Talk.Refresh() end
		end
	end)
	Shy:On("SHY_THEME", function()
		if s.make == "window" and W.win then
			if W.player then
				UI.Tint(W.player.fill, C.bg, 0.96)
				UI.Tint(W.player.edge, W.state == "speaking" and C.hot or Theme.skin.metal)
				UI.Tint(W.player.light, Theme.light)
			end
			if W.voice then
				if W.state == "speaking" then
					W.voice:SetTone(Theme.Accent, 0.22)
				elseif W.state == "paused" then
					W.voice:SetTone(C.alert, 0.14)
				end
				for _, cell in ipairs(W.playerCells) do cell:RefreshLook() end
			end
			if W.progress then
				UI.Paint(W.progress, W.state == "paused" and C.alert or Theme.Accent, W.state == "paused" and 0.90 or 0.95)
			end
			if s.open and s.kind then
				W.PreparePaper()
				Talk.Refresh()
			end
		end
	end)

	-- Its pieces by name, for whoever looks at it.
	win.page, win.ground, win.sheet, win.divider, win.pager = page, ground, sheet, divider, pager
	win.bodyScroll = bodyScroll
	win.scrollFadeBottom, win.scrollFadeTop = scrollFadeBottom, scrollFadeTop
	win.band, win.foot, win.face, win.progress = band, foot, face, progress
	win.role, win.sub, win.mark, win.pills, win.emblem = W.role, W.sub, W.mark, W.pills, W.emblem
	win.player, win.voice, win.stop, win.replay, win.skip = W.player, W.voice, W.stop, W.replay, W.skip
	win.stopAll, win.timeCell, win.time = W.stopAll, W.timeCell, W.timeCell.readout
	win.compendium, win.report, win.contribute = W.compendium, W.report, W.contribute
	win.voiceOn, win.voiceMode = W.voiceOn, W.voiceMode
end

-- The column the words and the answers stand in, across the window's body.
function W.Width()
	if s.make ~= "window" or not W.win then return end
	-- (The band, ground and foot stand inside the look's frame, however thick: UI.BodyAcross.)
	local wide = UI.BodyAcross(W.win)
	if issecretvalue(wide) or not wide or wide <= 0 then wide = WIN.w end
	local column = max(120, math.floor(wide - 2 * WIN.inset))
	ui.w = column
	W.sheet:SetWidth(wide)
	ui.text:SetWidth(column)
	ui.reader:SetWidth(column + 24)
	ui.foot:SetWidth(column)
	ui.rule:SetWidth(column)
	ui.body:SetWidth(column)
	local words = max(80, wide - W.left - WIN.pad)
	ui.title:SetWidth(words - 36)   -- room for the level at the band's right end
	W.role:SetWidth(words)
	W.sub:SetWidth(words)
end

-- How the talk is worn: its pieces handed between the stage and the window.
function W.Make(make)
	if W.made == make then return end
	if make == "stage" and not W.win then
		W.made = make   -- (the stage is how it was built)
		return
	end
	W.made = make
	local window = make == "window"
	if window then W.Build() end
	local sheet = window and W.sheet or ui.box
	ui.reader:SetParent(sheet)
	ui.rule:SetParent(sheet)
	ui.body:SetParent(window and W.bodyScroll or ui.box)
	ui.reader:SetFrameLevel(sheet:GetFrameLevel() + 2)
	ui.body:SetFrameLevel(window and (W.bodyScroll:GetFrameLevel() + 1) or (sheet:GetFrameLevel() + 2))
	if window then
		ui.body:ClearAllPoints()
		ui.body:SetPoint("TOPLEFT", W.bodyScroll, "TOPLEFT", 0, 0)
		W.bodyScroll:SetScrollChild(ui.body)
	end
	local x, y = window and WIN.inset or TEXT_X, window and WIN.top or TEXT_Y
	ui.rule:SetShown(not window)   -- (in the window the page's edge parts the words from the answers)
	ui.text:ClearAllPoints()
	ui.text:SetPoint("TOPLEFT", sheet, "TOPLEFT", x, -y)
	ui.reader:ClearAllPoints()
	ui.reader:SetPoint("TOPLEFT", sheet, "TOPLEFT", x - 12, -(y - 6))
	-- Both stage and window allow wheel page-turning across multi-page talks.
	ui.reader:EnableMouseWheel(true)
	-- The buttons and the voice's keys stand in the foot.
	local foot = window and W.foot or ui.body
	for _, b in ipairs(ui.buttons) do
		b:SetParent(foot)
		b:SetFrameLevel(foot:GetFrameLevel() + 2)
	end
	local keys = window and W.foot or ui.reader
	for _, k in ipairs({ ui.voice, ui.voiceSkip, ui.contribute }) do
		k:SetParent(keys)
		k:SetFrameLevel(keys:GetFrameLevel() + 2)
		k:ClearAllPoints()
	end
	ui.voiceSkip:SetPoint("RIGHT", ui.voice, "LEFT", -8, 0)
	ui.missing:SetParent(keys)
	if window then
		ui.voice:SetPoint("LEFT", W.foot, "LEFT", WIN.button, 0)
		ui.contribute:SetPoint("LEFT", ui.missing, "RIGHT", 7, 0)
	else
		ui.voice:SetPoint("RIGHT", ui.foot, "RIGHT", 0, 0)
		ui.contribute:SetPoint("RIGHT", ui.foot, "RIGHT", 0, 0)
	end
	-- The quest's title heads the band.
	for _, region in ipairs({ ui.title, ui.level, ui.offGlyph, ui.off }) do region:SetParent(window and W.band or ui.body) end
	ui.level:ClearAllPoints()
	if window then
		ui.level:SetPoint("TOPRIGHT", W.band, "TOPRIGHT", -WIN.pad, -15)
	else
		ui.level:SetPoint("BOTTOMLEFT", ui.title, "BOTTOMRIGHT", 10, 1)
	end
	-- The speaker's face: refocused whenever it moves between the tall stage and the square window slot.
	ui.model:SetParent(window and W.face or ui.under)
	ui.model:ClearAllPoints()
	if window then
		ui.model:SetPoint("TOPLEFT", W.face, "TOPLEFT", 1, -1)
		ui.model:SetPoint("BOTTOMRIGHT", W.face, "BOTTOMRIGHT", -1, 1)
	else
		ui.model:SetAllPoints()
	end
	ui.model:SetFrameLevel(ui.model:GetParent():GetFrameLevel() + 1)
	ui.model.shyFocusW, ui.model.shyFocusH = nil, nil
	if ui.model:IsVisible() and ui.face then Frame() end
	ui.text:SetFontObject(UI.TextFont(math.floor(W.Words() * I.TextSize() + 0.5)))
	ui.text:SetSpacing(window and 3 or 2)
	if not window then
		for _, fs in ipairs({ ui.money, ui.xp }) do
			if fs:GetParent() ~= ui.body then fs:SetParent(ui.body) end
		end
	end
	if window then
		W.Width()
	else
		for _, b in ipairs(ui.buttons) do
			b.fill:SetAlpha(1)
			b.edge:SetAlpha(1)
		end
		if W.player then W.player:Hide() end
		if W.pager then W.pager:Hide() end
		if W.progress then W.progress:Hide() end
		if W.progressTrack then W.progressTrack:Hide() end
		ui.reader:Show()
		ui.body:Show()
		ui.foot:Show()
		-- On the stage the words stand on its wash: inked for the panel's color it is made of.
		UI.FaceInk(ui.text, ui.box, C.panel, C.text)
		UI.FaceInk(ui.hintText, ui.box, C.panel, C.dim)
		UI.FaceInk(ui.skipText, ui.box, C.panel, C.dim)
		ui.w = TEXT_W
		ui.text:SetWidth(TEXT_W)
		ui.reader:SetWidth(TEXT_W + 30)
		ui.foot:SetWidth(TEXT_W)
		ui.rule:SetWidth(TEXT_W)
		ui.body:SetWidth(TEXT_W)
		ui.title:SetWidth(TEXT_W - 60)
	end
end

-- A new page: the window's column at its width.
function W.Page()
	if s.make ~= "window" or not W.win then return end
	W.keys = nil
	W.Width()
end


function W.Name(name)
	if not W.win then return end
	Say(W.win.head.title, name)
end

function W.Mark(mark, color, glyph)
	W.shell:Sign(mark, color, glyph or "talk")
end

-- Who the speaker is beyond their name: the line under it on their tooltip ("Innkeeper", "Trade Supplies"), else "".
function W.Role()
	return W.shell:Who(Talk.Speaker(s.kind))
end

-- What waits on a list: "1 to hand in · 2 offered".
function W.Waiting()
	local ready, offered, going = 0, 0, 0
	for i = 1, s.rows do
		local kind = ui.rows[i].kind
		if kind == "?" then ready = ready + 1 elseif kind == "!" then offered = offered + 1 elseif kind == "-" then going = going + 1 end
	end
	local said = {}
	if ready > 0 then said[#said + 1] = ("%d to hand in"):format(ready) end
	if offered > 0 then said[#said + 1] = ("%d offered"):format(offered) end
	if going > 0 then said[#said + 1] = ("%d in progress"):format(going) end
	return table.concat(said, "  ·  ")
end

-- The band: a quest's title, an addon's word on it and the pills; on a list, the speaker and what waits there.
function W.Band()
	W.InstallHyperlinks(ui.reader)
	W.InstallHyperlinks(ui.body)
	local quest = s.kind ~= "gossip" and s.kind ~= "greeting"
	W.role:SetShown(not quest)
	W.sub:SetShown(not quest)
	local friend = W.FriendshipFact()
	if quest then
		local list = {}
		local seen = {}
		local function PushFact(fact)
			if type(fact) == "table" and type(fact.text) == "string" and fact.text ~= "" and not seen[fact.text] then
				seen[fact.text] = true
				list[#list + 1] = fact
			end
		end
		local id = GetQuestID()
		if id and not issecretvalue(id) and id > 0 then
			for _, key in ipairs(Ask.facts) do
				local ok, facts = pcall(Ask.facts[key], id, s.kind)
				if ok and type(facts) == "table" then
					for _, fact in ipairs(facts) do PushFact(fact) end
				end
			end
			for _, fact in ipairs(W.QuestFacts(id)) do PushFact(fact) end
		end
		if friend then PushFact(friend) end
		local off = ui.off:IsShown()
		local pills = W.shell:Pills(list, off and -54 or -45)
		local titleY = off and -10 or (pills > 0 and -15 or -29)
		ui.title:ClearAllPoints()
		ui.title:SetPoint("TOPLEFT", W.band, "TOPLEFT", W.left, titleY)
		ui.level:ClearAllPoints()
		ui.level:SetPoint("TOPRIGHT", W.band, "TOPRIGHT", -WIN.pad, titleY - 1)
	else
		-- Who they are, else where you are; under it pills matching Flights / Vendor / Trainer at y = -44 (with W.sub kept updated).
		local role = W.Role()
		local place = GetMinimapZoneText() or ""
		local pills = {}
		if s.kind == "gossip" and s.directions then
			W.role:SetText("Directions")
			W.sub:SetText(place)
			if place ~= "" then pills[#pills + 1] = { text = place } end
		else
			W.role:SetText(role ~= "" and role or place)
			local waiting = W.Waiting()
			W.sub:SetText(waiting ~= "" and waiting or (role ~= "" and place or ""))
			local ready, offered, going = 0, 0, 0
			for i = 1, s.rows do
				local k = ui.rows[i].kind
				if k == "?" then ready = ready + 1 elseif k == "!" then offered = offered + 1 elseif k == "-" then going = going + 1 end
			end
			if ready > 0 then pills[#pills + 1] = { text = ("%d to hand in"):format(ready), tone = "good" } end
			if offered > 0 then pills[#pills + 1] = { text = ("%d offered"):format(offered), tone = "alert" } end
			if going > 0 then pills[#pills + 1] = { text = ("%d in progress"):format(going) } end
			local svc = s.kind == "gossip" and s.service and OPTIONS.service[s.service]
			if svc then pills[#pills + 1] = { text = svc.label, tone = svc.tone } end
			if friend then pills[#pills + 1] = friend end
			if role ~= "" and place ~= "" then pills[#pills + 1] = { text = place } end
		end
		local shown = W.shell:Pills(pills, -44)
		W.sub:SetShown(shown == 0)
	end
end

-- The foot: one button stands out, the page's answer (Space gives it, as its hover says), at the right end; the other
-- (Decline, Goodbye) is quiet, its words alone, lit under the mouse; the voice is one key at the left end, a speaker
-- that stops or plays the line. Laid again whenever any of them changes (a page, the voice, a new size); short of
-- room the answer gives way to its words' width.
function W.Width0(region)
	local wide = region:IsObjectType("FontString") and region:GetStringWidth() or region:GetWidth()
	if issecretvalue(wide) or not wide then return 0 end
	return wide
end

function W.LayoutPlayer(compact)
	if not (W.player and W.player:IsShown()) then return 0 end
	if W.timeCell and W.hasDuration then
		local wantW = compact and W.timeShortW or W.timeFullW
		if W.timeCell:GetWidth() ~= wantW then
			W.timeCell:SetWidth(wantW)
			W.UpdateTimeText(compact)
		end
	end
	local x, count, divs = 2, 0, 0
	for _, cell in ipairs(W.playerCells) do
		if cell:IsShown() then
			if count > 0 then
				divs = divs + 1
				local div = W.playerDividers[divs]
				if not div then
					div = W.Snap(W.player:CreateTexture(nil, "BORDER", nil, 2))
					div:SetSize(1, 14)
					div:SetColorTexture(1, 1, 1, 0.09)
					W.playerDividers[divs] = div
				end
				div:ClearAllPoints()
				div:SetPoint("LEFT", W.player, "LEFT", x, 0)
				div:Show()
				x = x + 1
			end
			cell:ClearAllPoints()
			cell:SetPoint("LEFT", W.player, "LEFT", x, 0)
			x = x + cell:GetWidth()
			count = count + 1
		end
	end
	for i = divs + 1, #W.playerDividers do W.playerDividers[i]:Hide() end
	local totalW = max(32, x + 2)
	W.player:SetWidth(totalW)
	return totalW
end

function W.UpdateTimeText(compact)
	if not (W.timeCell and W.hasDuration) then return end
	local elapsed, total, pState = W.timeElapsed or 0, W.timeTotal or 0, W.state
	local cur = W.Time(elapsed)
	if compact then
		W.timeCell.readout:SetText((pState == "speaking" or pState == "paused") and cur or W.Time(total))
		UI.Ink(W.timeCell.readout, pState == "paused" and C.alert or (pState == "speaking" and C.head or C.dim))
	else
		local tot = W.Time(total)
		if pState == "speaking" then
			UI.Ink(W.timeCell.readout, C.dim)
			W.timeCell.readout:SetText("|cff" .. Theme.Hex(C.head) .. cur .. "|r / " .. tot)
		elseif pState == "paused" then
			UI.Ink(W.timeCell.readout, C.dim)
			W.timeCell.readout:SetText("|cff" .. Theme.Hex(C.alert) .. cur .. "|r / " .. tot)
		else
			UI.Ink(W.timeCell.readout, C.dim)
			W.timeCell.readout:SetText("0:00 / " .. tot)
		end
	end
	Centre(W.timeCell.readout, W.timeCell.content)
end

function W.Foot()
	if not W.win then return end
	local gap = WIN.between
	local room = UI.BodyAcross(W.win) - 2 * WIN.button   -- (the foot stands inside the look's frame: UI.BodyAcross)
	local buttons = {}
	for _, b in ipairs(ui.buttons) do
		if b:IsShown() then buttons[#buttons + 1] = b end
	end
	local buttonsFull, buttonsLeast = 0, 0
	for i, b in ipairs(buttons) do
		local quiet = i > 1
		b.fill:SetAlpha(quiet and 0 or 1)
		b.edge:SetAlpha(quiet and 0 or 1)
		if quiet then b.light:SetAlpha(0) end
		local wide = W.Width0(b.text)
		b.full = quiet and math.ceil(wide + 2 * WIN.quiet) or max(96, math.ceil(wide + 34))
		b.least = quiet and b.full or math.ceil(wide + 22)
		buttonsFull = buttonsFull + b.full + (i > 1 and gap or 0)
		buttonsLeast = buttonsLeast + b.least + (i > 1 and gap or 0)
	end
	local playerW = 0
	if W.player and W.player:IsShown() then
		W.compactTime = false
		playerW = W.LayoutPlayer(false)
		if playerW + gap + buttonsLeast > room and W.hasDuration then
			W.compactTime = true
			playerW = W.LayoutPlayer(true)
		end
	end
	local need = (playerW > 0 and (playerW + gap) or 0) + buttonsFull
	local least = need > room
	local right = -WIN.button
	for _, b in ipairs(buttons) do
		b:SetWidth(least and b.least or b.full)
		Centre(b.text, b)
		b:ClearAllPoints()
		b:SetPoint("RIGHT", W.foot, "RIGHT", right, 0)
		right = right - b:GetWidth() - gap
	end
end

function W.VoiceKeys(pState, missing, canContribute, waiting)
	W.state, W.canContribute = pState, canContribute
	if pState == "speaking" or pState == "paused" then W.playedGen = s.gen end
	local here = Shy.Voice.Here() == true
	local partsOn = here and Shy.Voice.PartsOn() == true
	local joined = here and Shy.Voice.Joined() == true
	local contribute = pState == nil and missing and canContribute == true
	local queued = waiting or 0

	if not here then
		W.player:Hide()
		W.hasDuration = false
	elseif not joined then
		-- External player owns playback: cohesive 2-cell deck [ ▶ Built-in Voice | ⚙ ].
		W.hasDuration = false
		W.voice:SetAction("swap", "Built-in Voice")
		W.voice:SetEnabledCell(true)
		W.voice:SetRest(C.text)
		W.voice:SetTone(nil, 0)
		W.voice:Show()
		W.replay:Hide()
		W.skip:Hide()
		W.timeCell:Hide()
		W.voiceMode:SetEnabledCell(true)
		W.voiceMode:SetRest(C.dim)
		W.voiceMode:Show()
		UI.Tint(W.player.edge, Theme.skin.metal)
		W.player.light:SetAlpha(0)
		W.player:Show()
	elseif not partsOn then
		-- Muted: cohesive 2-cell deck [ 🔇 Voices Off | ⚙ ].
		W.hasDuration = false
		W.voice:SetAction("unmute", "Voices Off")
		W.voice:SetEnabledCell(true)
		W.voice:SetRest(C.dim)
		W.voice:SetTone(nil, 0)
		W.voice:Show()
		W.replay:Hide()
		W.skip:Hide()
		W.timeCell:Hide()
		W.voiceMode:SetEnabledCell(true)
		W.voiceMode:SetRest(C.text)
		W.voiceMode:Show()
		UI.Tint(W.player.edge, Theme.skin.metal)
		W.player.light:SetAlpha(0)
		W.player:Show()
	elseif pState ~= nil then
		-- Cohesive audio player transport deck: [ ▶/■ | ↻ | ⏭ | 0:08 / 0:34 | ⚙ ].
		-- (WoW's PlaySoundFile C++ API cannot pause/seek mid-file, so the lead button toggles honestly between Play ▶ and Stop ■.)
		if pState == "speaking" then
			W.voice:SetAction("stop", nil)
			W.voice:SetRest(C.head)
			W.voice:SetTone(Theme.Accent, 0.22)
			UI.Tint(W.player.edge, C.hot)
			W.player.light:SetAlpha(0.35)
		else
			W.voice:SetAction("play", nil)
			W.voice:SetRest(C.head)
			W.voice:SetTone(nil, 0)
			UI.Tint(W.player.edge, Theme.skin.metal)
			W.player.light:SetAlpha(0)
		end
		W.voice:SetEnabledCell(true)
		W.voice:Show()

		W.replay:SetEnabledCell(true)
		W.replay:SetRest(C.text)
		W.replay:Show()

		local canSkip = pState == "speaking" or queued > 0
		W.skip:SetEnabledCell(canSkip)
		W.skip:SetRest(C.text)
		if queued > 0 then
			W.skip.badge:SetText(tostring(queued))
			W.skip.badge:Show()
		else
			W.skip.badge:Hide()
		end
		W.skip:Show()

		local _, elapsed, progLen = Shy.Voice.Progress(s.pageAt)
		local total = (progLen and progLen > 0 and progLen) or Shy.Voice.Length(s.kind, s.pageAt)
		W.hasDuration = total ~= nil and total > 0
		if W.hasDuration then
			W.timeElapsed = pState == "speaking" and (elapsed or 0) or 0
			W.timeTotal = total
			W.timeCell:SetEnabledCell(true)
			W.timeCell:Show()
			W.UpdateTimeText(W.compactTime)
		else
			W.timeCell:Hide()
		end

		W.voiceMode:SetEnabledCell(true)
		W.voiceMode:SetRest(C.text)
		W.voiceMode:Show()
		W.player:Show()
	elseif contribute or missing then
		W.hasDuration = false
		if contribute then
			W.voice:SetAction("plus", "Contribute")
			W.voice:SetEnabledCell(true)
			W.voice:SetRest(C.text)
		else
			W.voice:SetAction("mute", "No voice")
			W.voice:SetEnabledCell(false)
			W.voice:SetRest(C.dim)
		end
		W.voice:SetTone(nil, 0)
		W.voice:Show()
		W.replay:Hide()
		W.skip:Hide()
		W.timeCell:Hide()
		W.voiceMode:SetEnabledCell(true)
		W.voiceMode:SetRest(C.text)
		W.voiceMode:Show()
		UI.Tint(W.player.edge, Theme.skin.metal)
		W.player.light:SetAlpha(0)
		W.player:Show()
	else
		-- Unvoiced gossip page: compact single [ ⚙ ] capsule so options remain accessible without noise.
		W.hasDuration = false
		W.voice:Hide()
		W.replay:Hide()
		W.skip:Hide()
		W.timeCell:Hide()
		W.voiceMode:SetEnabledCell(true)
		W.voiceMode:SetRest(C.dim)
		W.voiceMode:Show()
		UI.Tint(W.player.edge, Theme.skin.metal)
		W.player.light:SetAlpha(0)
		W.player:Show()
	end

	local share = Shy.Voice.Progress(s.pageAt)
	if W.progress then
		if joined and partsOn and pState == "speaking" and share and share > 0 then
			local across = UI.BodyAcross(W.win)
			if issecretvalue(across) or not across or across <= 0 then across = WIN.w end
			UI.Paint(W.progress, Theme.Accent, 0.95)
			W.progress:SetWidth(max(4, across * max(share, 0.02)))
			if W.progressTrack then W.progressTrack:Show() end
			W.progress:Show()
		else
			if W.progressTrack then W.progressTrack:Hide() end
			W.progress:Hide()
		end
	end

	for _, piece in ipairs({ ui.voice, ui.voiceSkip, ui.voiceReplay, ui.voiceStopAll, ui.voiceReport,
		ui.voiceOn, ui.voiceMode, ui.contribute, ui.missing }) do piece:Hide() end
end

function W.Turns()
	return false
end

function W.GroundTall()
	local _, bodyTall = UI.BodySize(W.win)
	local _, _, flushBottom = UI.BodyFlush(W.win)
	if issecretvalue(bodyTall) or not bodyTall or bodyTall <= 0 then bodyTall = WIN.h end
	return max(260, bodyTall - (UI.HEAD.window.line + UI.LINE) - WIN.band - WIN.foot - flushBottom)
end

-- Splits a long text into natural paragraph pages (or sentence pages for an oversized paragraph) that each fit `room`.
function W.SplitSpeech(raw, room)
	local out = {}
	if raw == nil then return out end
	if issecretvalue(raw) then
		out[1] = raw
		return out
	end
	local clean = raw:gsub("\r", ""):gsub("^%s+", ""):gsub("%s+$", "")
	if clean == "" then return out end
	if Measure(clean) <= room then
		out[1] = clean
		return out
	end
	local cur = ""
	local function Push(piece, joint)
		piece = piece:gsub("^%s+", ""):gsub("%s+$", "")
		if piece == "" then return end
		local cand = cur == "" and piece or (cur .. joint .. piece)
		if cur ~= "" and Measure(cand) > room then
			out[#out + 1] = cur
			cur = piece
		else
			cur = cand
		end
	end
	for para in (clean .. "\n"):gmatch("(.-)\n") do
		if para:find("%S") then
			if Measure(para) <= room then
				Push(para, "\n\n")
			else
				for i, sent in ipairs(Sentences(para)) do
					Push(sent, i == 1 and "\n\n" or " ")
				end
			end
		end
	end
	if cur ~= "" then out[#out + 1] = cur end
	return out
end

function W.BookBuild(rawWords, answerNeed)
	local groundTall = W.GroundTall()
	local singleRoom = groundTall - WIN.top - WIN.bottom
	local pagedRoom = groundTall - WIN.top - 38
	W.answerNeed = answerNeed

	local fullPages = Pages(rawWords)
	local fullTall = fullPages[1] and Measure(fullPages[1]) or 0
	local divNeed = (fullTall > 0 and answerNeed > 0) and 20 or 0

	-- Everything fits on a single page (~92% of quests and interactions): zero paging controls needed.
	if fullTall + divNeed + answerNeed <= singleRoom or issecretvalue(rawWords) then
		s.pages = fullPages
		W.book = { { speech = (#s.pages > 0 and 1 or nil), answers = answerNeed > 0, rowFrom = 1, rowTo = s.rows } }
		return
	end

	-- Content exceeds one page: split cleanly into book pages inside the fixed 470x600 parchment window.
	s.pages = W.SplitSpeech(rawWords, pagedRoom)
	local book = {}
	if s.rows > 0 then
		for i = 1, max(0, #s.pages - 1) do
			book[#book + 1] = { speech = i, answers = false }
		end
		local lastIdx = #s.pages > 0 and #s.pages or nil
		local lastH = lastIdx and Measure(s.pages[lastIdx]) or 0
		local r = 1
		if lastIdx then
			local rem = pagedRoom - lastH - 20
			local firstEnd = 0
			local y0 = ui.rows[1] and ui.rows[1].ay or 0
			for i = 1, s.rows do
				local row = ui.rows[i]
				if (row.ay - y0) + row:GetHeight() <= rem then
					firstEnd = i
				else
					break
				end
			end
			if firstEnd >= 1 then
				book[#book + 1] = { speech = lastIdx, answers = true, rowFrom = 1, rowTo = firstEnd }
				r = firstEnd + 1
			else
				book[#book + 1] = { speech = lastIdx, answers = false }
			end
		end
		while r <= s.rows do
			local y0 = ui.rows[r].ay
			local rEnd = r
			for i = r, s.rows do
				local row = ui.rows[i]
				if (row.ay - y0) + row:GetHeight() <= pagedRoom then
					rEnd = i
				else
					break
				end
			end
			book[#book + 1] = { speech = nil, answers = true, rowFrom = r, rowTo = rEnd }
			r = rEnd + 1
		end
	else
		for i = 1, max(0, #s.pages - 1) do
			book[#book + 1] = { speech = i, answers = false }
		end
		if #s.pages > 0 then
			local lastIdx = #s.pages
			local lastH = Measure(s.pages[lastIdx])
			if answerNeed <= 0 or (lastH + 20 + answerNeed <= pagedRoom) then
				book[#book + 1] = { speech = lastIdx, answers = answerNeed > 0 }
			else
				book[#book + 1] = { speech = lastIdx, answers = false }
				book[#book + 1] = { speech = nil, answers = true }
			end
		else
			book[#book + 1] = { speech = nil, answers = true }
		end
	end
	if #book == 0 then book[1] = { speech = nil, answers = false } end
	W.book = book
end

function W.BookShow(at, withSound)
	local book = W.book or { { speech = (#s.pages > 0 and 1 or nil), answers = true } }
	at = max(1, min(#book, at or 1))
	W.bookAt = at
	local entry = book[at]
	local top, x = WIN.top, WIN.inset
	local below = top

	ui.foot:Hide()
	if entry.speech and s.pages[entry.speech] then
		s.page = entry.speech
		local text = s.pages[entry.speech]
		Say(ui.text, text)
		s.voiceText = nil
		W.HideWordMark()
		s.revealing = false
		ui.text:SetAlphaGradient(Readable(text) and max(PACE.whole, strlenutf8(text) + PACE.spread) or PACE.whole, PACE.spread)
		ui.reader:SetScript("OnUpdate", nil)
		local wordsTall = max(WIN.text, Measure(text))
		ui.reader:SetHeight(wordsTall + 12)
		ui.reader:Show()
		if entry.answers and (W.answerNeed or 0) > 0 then
			W.divider:ClearAllPoints()
			W.divider:SetPoint("TOPLEFT", W.sheet, "TOPLEFT", x, -(top + wordsTall + 9))
			W.divider:SetPoint("TOPRIGHT", W.sheet, "TOPRIGHT", -x, -(top + wordsTall + 9))
			if W.lightPaper then
				W.divider:SetColorTexture(0.20, 0.13, 0.06, 0.16)
			else
				UI.Paint(W.divider, C.border, UI.RULE.line)
			end
			W.divider:Show()
			below = top + wordsTall + ((s.kind == "gossip" or s.kind == "greeting") and 10 or 24)
		else
			W.divider:Hide()
		end
	else
		W.HideWordMark()
		ui.reader:Hide()
		W.divider:Hide()
	end

	local many = #book > 1
	local bottomReserve = many and 38 or WIN.bottom
	local groundTall = W.GroundTall()
	if entry.answers and (W.answerNeed or 0) > 0 then
		local shiftY = 0
		if s.rows > 0 and entry.rowFrom then
			shiftY = ui.rows[entry.rowFrom] and ui.rows[entry.rowFrom].ay or 0
			for i = 1, s.rows do
				local onPage = i >= entry.rowFrom and i <= entry.rowTo
				ui.rows[i]:SetShown(onPage)
				if onPage and not ui.rows[i].tiled then
					ui.rows[i].rule:SetShown(i < entry.rowTo and not ui.rows[i].groupEnd)
				end
			end
		end
		local viewH = max(1, groundTall - below - bottomReserve)
		local contentH = max(1, W.answerNeed or 1)
		ui.body:SetHeight(contentH)
		ui.body:ClearAllPoints()
		ui.body:SetPoint("TOPLEFT", W.bodyScroll, "TOPLEFT", 0, 0)
		W.bodyScroll:SetScrollChild(ui.body)
		W.bodyScroll:ClearAllPoints()
		W.bodyScroll:SetPoint("TOPLEFT", W.sheet, "TOPLEFT", x, -below)
		W.bodyScroll:SetPoint("BOTTOMRIGHT", W.sheet, "BOTTOMRIGHT", -x, bottomReserve)
		if s.rows > 0 and entry.rowFrom then
			W.bodyScrollCanScroll = false
			W.bodyScrollViewH, W.bodyScrollContentH, W.bodyScrollMax = viewH, contentH, 0
			W.bodyScrollAt = shiftY
			W.bodyScroll:SetVerticalScroll(shiftY)
		else
			W.bodyScrollCanScroll = contentH > viewH + 1
			W.bodyScrollViewH, W.bodyScrollContentH = viewH, contentH
			W.bodyScrollMax = max(0, contentH - viewH)
			W.bodyScrollAt = 0
			W.bodyScroll:SetVerticalScroll(0)
		end
		W.bodyScroll:Show()
		ui.body:Show()
	else
		W.bodyScrollCanScroll = false
		W.bodyScrollMax = 0
		W.bodyScroll:Hide()
		ui.body:Hide()
	end
	if W.UpdateScrollBar then W.UpdateScrollBar() end

	Arrive()
	Pips()
	Hint()

	if W.pager then
		W.pager:SetShown(many)
		if many then
			W.pager.label:SetText(("Page %d of %d"):format(at, #book))
			W.Ink(W.pager.label, W.textInk)
			local arrowInk = W.lightPaper and W.textInk or C.head
			for _, side in ipairs({ { W.pager.prev, at > 1 }, { W.pager.next, at < #book } }) do
				local btn, can = side[1], side[2]
				btn.dimmed = not can
				UI.Tint(btn.icon, arrowInk, can and 0.85 or 0.25)
			end
		end
	end

	if withSound then
		PlaySound(SOUNDKIT.IG_ABILITY_PAGE_TURN or SOUNDKIT.IG_QUEST_LIST_SELECT)
	end
end

-- The window's Fit: every quest and interaction shares the exact same fixed 470x600 window and parchment surface (like
-- Blizzard's native QuestFrame and GossipFrame), paging cleanly inside the parchment when content exceeds one page.
function W.Fit(answerNeed)
	Mark(s.kind)
	W.Surface()
	W.BookBuild(s.rawWords, answerNeed)
	W.BookShow(s.shownGen == s.gen and W.bookAt or 1, false)
	W.Band()
	W.Foot()
end

-- A quest's own paper, where it has one and the quest text contrast setting doesn't ask for plain pages: a material
-- (stone, marble, silver, bronze; GetQuestBackgroundMaterial, as the game's window lays it), the quest's theme (a
-- letter's paper: C_QuestLog.GetQuestDetailsTheme), on a gossip page the speaker's own make (its texture kit), or for
-- standard parchment the high-resolution @2x spellbook page sliced isotropically across the ground.
W.MATERIAL = UI.PAPER_TONE
W.SEAL_ATLAS = {
	[40519] = "QuestBG-Alliance", [43926] = "QuestBG-Horde", [46727] = "QuestBG-Alliance",
	[47221] = "QuestBG-TheHandofFate", [47835] = "QuestBG-TheHandofFate",
	[49929] = "QuestBG-Alliance", [49930] = "QuestBG-Horde", [50476] = "QuestBG-Horde",
	[50668] = "QuestBG-Horde", [51795] = "QuestBG-Alliance", [51796] = "QuestBG-Horde",
	[52058] = "QuestBG-Alliance", [53370] = "QuestBG-Alliance", [53372] = "QuestBG-Horde",
}

function W.Paper()
	local qtc = rawget(_G, "QuestTextContrast")
	local contrast = qtc and qtc.IsEnabled and qtc.IsEnabled()
	local light = qtc and qtc.UseLightText and qtc.UseLightText()
	local defaultMaterial = light and "Stone" or "Parchment"
	local defaultAtlas = qtc and qtc.GetDefaultBackgroundAtlas and qtc.GetDefaultBackgroundAtlas()
	local function BestPaper(atlas, material)
		if not contrast and material == "Parchment" and (atlas == nil or atlas == defaultAtlas)
			and C_Texture.GetAtlasInfo(WIN.parchment.atlas) then
			return WIN.parchment
		end
		if type(atlas) ~= "string" or issecretvalue(atlas) or atlas == "" or not C_Texture.GetAtlasInfo(atlas) then return nil end
		return { atlas = atlas, material = material }
	end
	if s.kind == "gossip" then
		local kit = not contrast and (s.gossipKit or GossipFrame.textureKit)
		local atlas = (kit and not issecretvalue(kit) and qtc and qtc.GetTextureKitBackgroundAtlas)
			and qtc.GetTextureKitBackgroundAtlas(kit) or defaultAtlas
		return BestPaper(atlas, defaultMaterial)
	end
	if not contrast then
		local rawMat = GetQuestBackgroundMaterial()
		local activeMat = (type(rawMat) == "string" and not issecretvalue(rawMat) and rawMat ~= "" and rawMat) or defaultMaterial
		if s.kind ~= "greeting" then
			local id = GetQuestID()
			if id and not issecretvalue(id) and id > 0 then
				local theme = C_QuestLog.GetQuestDetailsTheme(id)
				local atlas = (type(theme) == "table" and theme.background) or W.SEAL_ATLAS[id]
				if type(atlas) == "string" and not issecretvalue(atlas) and atlas ~= "" and C_Texture.GetAtlasInfo(atlas) then
					return { atlas = atlas, material = activeMat }
				end
			end
		end
		if activeMat ~= "Parchment" then
			if activeMat == "ParchmentLarge" and C_Texture.GetAtlasInfo("Book-bg") then
				return { atlas = "Book-bg", material = "ParchmentLarge" }
			end
			return { material = activeMat, pieces = true }
		end
	end
	return BestPaper(defaultAtlas, defaultMaterial)
end

-- Resolves the current page's paper tone and readable inks ahead of Fill(), so headings, paragraphs, goals, rows and
-- reward plaques are inked cleanly on their first pass.
function W.PreparePaper()
	local paper = W.Paper()
	W.paper = paper
	local material = paper and paper.material
	local textInk, titleInk
	if material and type(GetMaterialTextColors) == "function" then
		textInk, titleInk = GetMaterialTextColors(material)
	end
	local face = material and W.MATERIAL[material]
	if not face then
		if paper and textInk then
			local inkLum = 0.2126 * textInk[1] + 0.7152 * textInk[2] + 0.0722 * textInk[3]
			face = inkLum > 0.5 and W.MATERIAL.Stone or W.MATERIAL.Parchment
		else
			face = C.bg
		end
	end
	W.paperFace = face
	W.textInk = textInk or C.text
	W.titleInk = titleInk or W.textInk
	local lum = 0.2126 * face[1] + 0.7152 * face[2] + 0.0722 * face[3]
	W.lightPaper = paper ~= nil and lum > 0.45
	if W.lightPaper then
		W.dimInk = { W.textInk[1] * 0.65 + face[1] * 0.35, W.textInk[2] * 0.65 + face[2] * 0.35, W.textInk[3] * 0.65 + face[3] * 0.35 }
		W.quietInk = { W.textInk[1] * 0.48 + face[1] * 0.52, W.textInk[2] * 0.48 + face[2] * 0.52, W.textInk[3] * 0.48 + face[3] * 0.52 }
	else
		W.dimInk = C.dim
		W.quietInk = C.quiet
	end
end

-- Lays the paper across the fixed full-bleed ground, and inks the speech for it.
function W.Surface()
	local page = W.page
	local paper = W.paper
	page:Show()
	local face, ink = page:Lay(paper)
	W.paperFace = face
	UI.FaceInk(ui.text, page, face, ink)
	UI.FaceInk(ui.hintText, page, face, paper and ink or C.dim)
	UI.FaceInk(ui.skipText, page, face, paper and ink or C.dim)
end

function W.Open()
	W.win:SetAlpha(1)
	Shy.HUD.Update(W.win)
	ui.keys:SetShown(not InCombatLockdown())
	Face()
	ui.reader:SetAlpha(0)
	Tween("enter", PACE.enter / 2, function(k) ui.reader:SetAlpha(Ease(k)) end)
	PlaySound(SOUNDKIT.IG_QUEST_LIST_OPEN)
end

-- Deciding what shows

local Decide, Apply

local function Soon(delay)
	local gen = s.gen
	C_Timer.After(delay, function()
		if s.gen == gen then Decide() end
	end)
end

-- Ends a talk the dialog no longer stands in for: the windows go home once closed.
local function Release()
	if s.kind and AnyShown() then Close() end
	Shut()
end

function Decide()
	if s.want ~= s.on then
		if not s.want then Release() end
		Apply()
		return
	end
	if not s.on then return end
	local kind = s.kind
	if not kind then
		Shut(true)
		return
	end
	-- The game kept its window shut (it answered the page itself, or opened a CustomGossipFrameManager UI instead).
	if not Window(kind):IsShown() then
		local customMgr = kind == "gossip" and rawget(_G, "CustomGossipFrameManager")
		if s.open and customMgr and customMgr.customFrame and customMgr.customFrame:IsShown() then
			Shut()
		end
		return
	end
	-- Answered by someone else as it came (or picked for you): wait for what comes of it, but not for ever.
	if s.heardAt and s.heardAt >= s.pageAt then
		local left = PACE.wait - (GetTime() - s.pageAt)
		if left > 0 then
			Soon(left)
			return
		end
	end
	local quest = Shy.addons.Quest
	if quest and quest.TalkWaiting and quest:TalkWaiting() then
		Soon(PACE.look)
		return
	end
	if s.open and s.shownGen == s.gen then return end
	Render()
	Open()
end

function Apply()
	if s.want == s.on then return end
	if AnyShown() then return end   -- tried again as they close
	for _, frame in ipairs(Blizzard()) do
		if s.want then
			home[frame] = frame:GetParent()
			frame:SetParent(attic)
		elseif home[frame] then
			for _, panel in ipairs({ QuestFrameGreetingPanel, QuestFrameDetailPanel, QuestFrameProgressPanel, QuestFrameRewardPanel }) do
				if panel:GetParent() == frame and panel:IsShown() then panel:Hide() end
			end
			FrameUtil.SetParentMaintainRenderLayering(frame, home[frame])
		end
	end
	-- Put away, the game's quest window is never laid out, and its answer to a reward's item loading lays
	-- the rewards out by a layout it was never given: an error on a quest with two rewards side by side,
	-- before any quest was read in the log. Up here it hears no item load (the dialog shows the item itself:
	-- Refresh); home again, it does.
	if s.want then
		QuestFrame:UnregisterEvent("QUEST_ITEM_UPDATE")
	else
		QuestFrame:RegisterEvent("QUEST_ITEM_UPDATE")
	end
	s.on = s.want
	if not s.on then s.kind = nil end
	-- The voice addon's own buttons for the game's windows have no window to stand on while this stands in.
	Shy.Voice.Stood(s.on)
end

local function Want()
	local mode = I.QuestText()
	s.want = mode == "immersive" or s.windowed
	-- Immersive quest text is worn on the stage, any other in the window. A change while a talk is up shows it in
	-- the other at once.
	local make = mode == "immersive" and "stage" or "window"
	if make ~= s.make then
		local up = s.open
		if up then Shut() end
		s.make = make
		if up and s.kind and s.want then
			s.shownGen = nil
			Soon(0)
		end
	end
	if s.want ~= s.on then
		if not s.want then Release() end
		Apply()
	end
end

-- Someone else answered the game. A page that came in the same frame (GetTime is the frame's) is theirs,
-- whichever of us heard the event first. Heard whether or not the dialog stands in: a line asked for is
-- never picked over their answer.
local function Heard()
	if s.mine then return end
	s.heardAt = GetTime()
end

local QUEST = { QUEST_GREETING = "greeting", QUEST_DETAIL = "detail", QUEST_PROGRESS = "progress", QUEST_COMPLETE = "reward" }

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, arg)
	if event == "PLAYER_LOGIN" then
		attic = CreateFrame("Frame", nil, UIParent)
		attic:SetAllPoints(UIParent)   -- the panel manager places a window against its parent's edges
		attic:Hide()
		for _, name in ipairs({ "SelectAvailableQuest", "SelectActiveQuest", "AcceptQuest", "CompleteQuest", "GetQuestReward",
			"CloseQuest", "AcknowledgeAutoAcceptQuest" }) do
			hooksecurefunc(name, Heard)
		end
		for _, name in ipairs({ "SelectOption", "SelectOptionByIndex", "SelectAvailableQuest", "SelectActiveQuest", "CloseGossip" }) do
			hooksecurefunc(C_GossipInfo, name, Heard)
		end
		hooksecurefunc(C_PlayerInteractionManager, "ClearInteraction", Heard)
		-- The game's window, put away, still answers an item loading by showing its rewards; never laid
		-- out in a window, they stand loose on the screen.
		hooksecurefunc("QuestInfo_ShowRewards", function()
			local rewards = QuestInfoFrame.rewardsFrame
			if s.on and rewards and not rewards:GetParent() then rewards:Hide() end
		end)
		Want()
		return
	elseif event == "PLAYER_REGEN_DISABLED" then
		if ui.keys then ui.keys:Hide() end
		return
	elseif event == "PLAYER_REGEN_ENABLED" then
		if ui.keys and s.open then ui.keys:Show() end
		return
	elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
		W.QueueRefocus()
		return
	end
	if event == "GOSSIP_SHOW" then
		-- Capture any custom gossip textureKit straight from the event arg even while GossipFrame sits in the attic.
		s.gossipKit = (type(arg) == "string" and not issecretvalue(arg) and arg ~= "") and arg or nil
	end
	-- A quest's page makes this talk one about a quest; the windows all shut a moment after a close end it.
	if QUEST[event] and event ~= "QUEST_GREETING" then s.questAt = GetTime() end
	if event == "GOSSIP_CLOSED" or event == "QUEST_FINISHED" then C_Timer.After(Ask.OVER, Ask.Over) end
	if not s.on then
		if s.want then C_Timer.After(0, Apply) end
		return
	end
	if event == "QUEST_ITEM_UPDATE" or event == "QUEST_LOG_UPDATE" or event == "LEARNED_SPELL_IN_SKILL_LINE"
		or event == "GOSSIP_OPTIONS_REFRESHED" then
		-- Names and pictures that weren't loaded yet; a quest's state in a list; a spell learned or gossip options refreshed live.
		if s.open and s.shownGen == s.gen then
			if event == "GOSSIP_OPTIONS_REFRESHED" then
				if s.kind == "gossip" then Talk.Refresh() end
			elseif event ~= "QUEST_LOG_UPDATE" or s.kind == "gossip" or s.kind == "greeting" then
				Talk.Refresh()
			end
			ui.Missing()
		end
		return
	end
	local linger = PACE.linger
	if event == "GOSSIP_SHOW" then
		s.kind = "gossip"
	elseif QUEST[event] then
		s.kind = QUEST[event]
	elseif event == "GOSSIP_CLOSED" then
		if s.kind ~= "gossip" then return end
		s.kind = nil
		-- The talk carries on after a quest picked here: its page is on its way. After an option it
		-- carries on in the game's own window (a vendor, a trainer, a flight map), and the dialog goes.
		if arg and s.toQuest then linger = PACE.wait end
	elseif event == "QUEST_FINISHED" then
		if s.kind == "gossip" then return end
		s.kind = nil
	end
	s.gen = s.gen + 1
	s.pageAt = GetTime()
	-- A closed page waits a moment: the next one often follows (a quest picked from a list).
	Soon(s.kind and 0 or linger)
end)
for _, event in ipairs({ "PLAYER_LOGIN", "GOSSIP_SHOW", "GOSSIP_CLOSED", "GOSSIP_OPTIONS_REFRESHED",
	"QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS",
	"QUEST_COMPLETE", "QUEST_FINISHED", "QUEST_ITEM_UPDATE", "QUEST_LOG_UPDATE", "LEARNED_SPELL_IN_SKILL_LINE",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
	events:RegisterEvent(event)
end

-- ShyGear's verdicts came in or changed (an item it waited on, your gear, level or build): the rewards on
-- show say so, and the suggestion follows while it still stands. Drawn again only when ShyGear's word on
-- one of them changed from what the tiles say.
Shy:On("SHY_GEAR", function()
	if not (s.on and s.open and s.shownGen == s.gen and (s.kind == "detail" or s.kind == "reward")) then return end
	local now = {}
	for _, kind in ipairs({ "choice", "reward" }) do
		local count = kind == "choice" and GetNumQuestChoices() or GetNumQuestRewards()
		for i = 1, count do
			local link = GetQuestItemLink(kind, i)
			if link then now[#now + 1] = Verdict(link) or "" end
		end
	end
	local drawn = { unpack(s.saying or {}) }
	table.sort(now)
	table.sort(drawn)
	if table.concat(now, "\031") ~= table.concat(drawn, "\031") then Talk.Refresh() end
end)

Shy:On("SHY_IMMERSION", function(what)
	if what == "questText" and attic then Want() end
	if what == "textSize" and ui.text then ui.text:SetFontObject(UI.TextFont(math.floor(W.Words() * I.TextSize() + 0.5))) end
end)

function Talk.Page()
	if s.on and PAGES[s.kind] then return s.kind end
end

function Talk.IsOn()
	return s.on
end

-- Quest text that isn't immersive in a window of ours (ShySkin's quest windows), or the game's own again: live, a talk
-- that is up moving over as the game's windows close.
function Talk.Window(on)
	s.windowed = on == true
	if attic then Want() end
end

-- How the talk is worn now: "stage" or "window".
function Talk.Make()
	return s.make
end

-- The talk's window, once it is made (bus SHY_TALK_WINDOW (window) as it is); nil before.
function Talk.Box()
	return W.win
end

-- The make of the talk's window for a window of another addon's, and its measures (see "The shell").
Talk.Shell, Talk.WIN = W.Shell, WIN

-- Another window takes the talk's place: a vendor's goods once its line was picked, in a window of the same make
-- (Talk.Shell), so the talk turns into it where it stands. The talk's window, up or on its way out, is gone at once
-- and without its sound, and where it stood is answered: left, top, width and height in UIParent's units. nil while
-- no window of the talk's is up (the stage goes its own way, and so does whoever asked).
function Talk.Yield()
	local win = W.win
	if s.make ~= "window" or not win or not (s.open or s.leaving) then return nil end
	local left, top, wide, tall = win:GetLeft(), win:GetTop(), win:GetWidth(), win:GetHeight()
	local scale = win:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if s.open then
		Shut(false, true)
	else
		s.leaving = nil
		Settle("leave")
		Shy.HUD.Update(win)
	end
	for _, n in ipairs({ left or false, top or false, wide or false, tall or false, scale or false }) do
		if issecretvalue(n) or type(n) ~= "number" then return nil end
	end
	return left * scale, top * scale, wide * scale, tall * scale
end

-- The voice (Voice.lua), while a line begun since this page came is said: the stage's own words show it
-- as the voice addon's captions would (the word being heard lit in Voice.Ink, a step behind the voice's own
-- reckoning so it never runs ahead of what you hear; the words typed
-- out as the voice reaches them, as its settings ask), our own reveal standing down; the pages turn as
-- the voice reaches them, only forward and never back onto a page you went back from; the seal's light
-- breathes; the voice's key says whether a click stops it or plays it again. Once it stops, the page
-- reads as it is. Asked twenty times a second while a line plays, and as a page opens.
function ui.Voice()
	local state = Shy.Voice.State(s.pageAt)
	local waiting = Shy.Voice.Waiting()
	local canReport = state ~= nil and Shy.Voice.CanReport(s.pageAt, s.kind)
	ui.voice:SetShown(state ~= nil)
	ui.voiceSkip:SetShown(state == "speaking")
	ui.voiceReplay:SetShown(state == "speaking" or state == "paused")
	ui.voiceStopAll:SetShown(state ~= nil and waiting > 0)
	ui.voiceReport:SetShown(state ~= nil and canReport)
	if state then
		ui.voice:Set(state == "paused" and "Play voice" or "Stop voice")
		ui.voice:Fit()
	end
	local anchor = ui.voice
	for _, key in ipairs({ ui.voiceSkip, ui.voiceReplay, ui.voiceStopAll, ui.voiceReport }) do
		if key:IsShown() then
			key:ClearAllPoints()
			key:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
			anchor = key
		end
	end
	-- No line of this page's at all: where it stands, a word saying so and the key to send its text.
	local missing = state == nil and s.missing == true
	ui.contribute:SetShown(missing and s.contribute == true)
	ui.missing:SetShown(missing)
	ui.missing:ClearAllPoints()
	if s.make == "window" then
		-- In the window's foot, from its left end: the word, then the key to send the text.
		ui.missing:SetPoint("LEFT", W.foot, "LEFT", WIN.button, 0)
		ui.contribute:ClearAllPoints()
		ui.contribute:SetPoint("LEFT", ui.missing, "RIGHT", 7, 0)
	elseif ui.contribute:IsShown() then
		ui.missing:SetPoint("RIGHT", ui.contribute, "LEFT", -7, 0)
	else
		ui.missing:SetPoint("RIGHT", ui.foot, "RIGHT", 0, 0)
	end
	local here = Shy.Voice.Here() == true
	local partsOn = here and Shy.Voice.PartsOn() == true
	local joined = here and Shy.Voice.Joined() == true
	if s.make ~= "window" then
		ui.voiceOn:SetShown(here)
		ui.voiceMode:SetShown(here)
		if here then
			ui.voiceOn:Set(partsOn and "Voices on" or "Voices off")
			ui.voiceOn:Fit()
			ui.voiceOn:Look(partsOn and "lit" or "idle")
			ui.voiceMode:Set(joined and "Built-in" or "Standalone")
			ui.voiceMode:Fit()
			ui.voiceMode:Look(joined and "lit" or "idle")
			local leftOf = (ui.voiceReport:IsShown() and ui.voiceReport)
				or (ui.voiceStopAll:IsShown() and ui.voiceStopAll)
				or (ui.voiceReplay:IsShown() and ui.voiceReplay)
				or (ui.voiceSkip:IsShown() and ui.voiceSkip)
				or (ui.voice:IsShown() and ui.voice)
				or (ui.missing:IsShown() and ui.missing)
				or (ui.contribute:IsShown() and ui.contribute)
			ui.voiceMode:ClearAllPoints()
			ui.voiceOn:ClearAllPoints()
			if leftOf then
				ui.voiceMode:SetPoint("RIGHT", leftOf, "LEFT", -8, 0)
			else
				ui.voiceMode:SetPoint("RIGHT", ui.foot, "RIGHT", 0, 0)
			end
			ui.voiceOn:SetPoint("RIGHT", ui.voiceMode, "LEFT", -8, 0)
		end
	else
		local pState = Shy.Voice.PlayerState(s.kind, s.pageAt)
		local winMissing = pState == nil and s.winMissing == true
		local winContribute = winMissing and s.winContribute == true
		W.VoiceKeys(pState, winMissing, winContribute, waiting)
		local keys = tostring(pState ~= nil) .. tostring(W.voice and W.voice.mode) .. tostring(W.hasDuration)
			.. tostring(winMissing) .. tostring(winContribute) .. tostring(here) .. tostring(partsOn) .. tostring(joined)
		if W.keys ~= keys then
			W.keys = keys
			W.Foot()
		end
	end
	if not (state == "speaking" and #s.pages > 0) then
		if s.voiceText then
			s.voiceText = nil
			Say(ui.text, s.pages[s.page])
		end
		W.HideWordMark()
		if s.voicing then
			s.voicing = nil
			Hush()
		end
		return
	end
	local ink = Shy.Voice.LitInk(s.make == "window" and W.paperFace or nil)
	local at, text, wordFrom, wordTo = Shy.Voice.Read(s.pages, s.pageAt, s.page, ink)
	if not at then
		W.HideWordMark()
		return
	end
	s.voicing = true
	if s.revealing then Finish() end
	if at > s.page and at > (s.voiced or 1) then
		s.voiced = at
		if s.make == "window" and W.book then
			for idx, entry in ipairs(W.book) do
				if entry.speech == at then
					W.BookShow(idx, false)
					break
				end
			end
		else
			ShowPage(at)
		end
		if s.revealing then Finish() end
		at, text, wordFrom, wordTo = Shy.Voice.Read(s.pages, s.pageAt, s.page, ink)
	end
	if text then
		local curW = ui.text:GetWidth()
		if text ~= s.voiceText then
			s.voiceText = text
			ui.text:SetText(text)
			W.wordWidth = curW
			W.ShowWordMark(ink, wordFrom, wordTo)
		elseif W.wordWidth ~= curW then
			W.wordWidth = curW
			W.ShowWordMark(ink, wordFrom, wordTo)
		end
	else
		if s.voiceText then
			s.voiceText = nil
			Say(ui.text, s.pages[s.page])
		end
		W.HideWordMark()
	end
	Settle("hush")
	ui.sealLight:SetAlpha(PACE.lightLow + PACE.lightSpeak * (0.5 - 0.5 * math.cos(2 * math.pi * GetTime() / PACE.breath)))
end

Shy.Voice.Follow(function()
	if s.open and s.shownGen == s.gen and ui.voice then ui.Voice() end
end)

-- Whether the page has a recording: asked as it opens, and again once the game has filled in the quest
-- (its number can still be the last quest's that early). Quest pages only: most gossip (a vendor's, a
-- trainer's) has none, and saying so at every one would only be noise.
function ui.Missing()
	local kind = s.kind
	local checkMissing = kind ~= nil and kind ~= "gossip"
	s.missing = checkMissing and Shy.Voice.Missing(kind) == true
	s.contribute = s.missing and Shy.Voice.CanContribute()
	s.winMissing = checkMissing and Shy.Voice.MissingAny(kind) == true
	s.winContribute = s.winMissing and Shy.Voice.CanContribute(true)
	ui.Voice()
end
