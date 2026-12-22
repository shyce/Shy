-- Home: how much of the family is on, and the one list of it. The window's first room, and all there is to setup: a
--   character not set up yet lands here with a foot under it (Start playing), one set up finds the same page.
--   Who you are playing, then three starts across: Choose your own, Recommended (X-Shy-Default) or Everything, the
--   one you stand on lit. Recommended and Everything set every row at once. Choose your own changes nothing: it
--   opens the list. A start under the mouse shows on the groups' marks what it would turn on.
--   Under them a line a group (Shy.CATEGORIES): how many of it are on, and a mark for each, lit for one that is.
--   A click opens the group: a row for each part of the family, the game's own cooldown manager and damage meter,
--   and spell alerts (a piece of the core's). A row has one control: the game's or ours (a part that stands in for a
--   piece of the game's), off or on (one that adds something), off, the game's or ours (the game's own pieces).
--   On, a part comes in at once (Shy.Bring) and opens out under its row with its extras (Pieces.Of). Off, most go at
--   once (Shy.Drop puts them to sleep); one that can't says it goes at the next reload. A part always there (the
--   console, our action bars) has no row: it is ours, on whatever the start.
-- Not set up yet, nothing is kept until Start playing, and closing puts each back. Set up, a row is kept as you pick
-- it, and "As it was" marks where it stood when the window opened. A start changes a lot at once, so a character
-- set up tries it: the walk opens on this page (Shy.Setup.Again), and Save changes keeps it or Put it back undoes it.
--   Shy.Parts.Keys()                    every row offered now: { key, title, words }
--   Shy.Parts.Has(key)                  whether it is offered still
--   Shy.Parts.Row(parent, width, key)   its row, for whoever shows one elsewhere (what the window's field found)
--   Shy.Parts.H                         a row's height
local Shy = Shy
local UI = Shy.UI
local C = UI.colors
local Theme = Shy.Theme

-- GAP: between the starts; CAPTION: a group's line; BREAK: under an open group; START: a start's tile; OPEN: the room
-- round what opens under a row; HEAD: its heading. BAND: under the band that names you; ASK: the question's line;
-- STATE: the line under the starts that says where you stand; FOOT: the room over and under the page's last line;
-- LINK: a quiet button's height. NARROW: a page under that wide has its starts one under the other, each STACKED tall.
local PAGE = { NARROW = 600, STACKED = 58, GAP = 8, CAPTION = 30, BREAK = 10, START = 74, OPEN = 12, HEAD = 22, CODE = 22,
	BAND = 20, ASK = 28, STATE = 34, FOOT = 18, LINK = 22 }
local GONE = "Off after you reload"

-- Where you can start from. pick(part): on or off in it. quests: how the quest window works in it (your quests by
-- zone; or the guide, its page then asking zone or guide). own: no set of its own, what you picked row by row.
local STARTS = {
	{ key = "game", glyph = "options", title = "Choose your own", say = "Open the list and turn on only what you want.",
		own = true, pick = function() return false end },
	-- (Which parts: each one's own word, X-Shy-Default. What this one and Everything set beyond them: BRINGS.)
	{ key = "default", glyph = "star", title = "Recommended", say = "The game restyled, quests, directions, rare alerts, DoTs, HoTs and more.",
		pick = function(part) return part.default end, native = true, game = true, look = 2 },
	{ key = "all", glyph = "up", title = "Everything", say = "Everything on, with the leveling guide.",
		pick = function() return true end, quests = "guide", everything = true, game = true, look = 3 },
}

-- The game settings a start brings (`game`, Setup's S.BROUGHT). Set at Finish whatever the Game page's switch says
-- (plan.claimed, as a console layout brings its damage meter). Choose your own brings none. The start is kept with the
-- character at Finish (plan.start), whatever rows you change after it: a setting added to the list later comes on once
-- for one that brings it.
local function Claim(start, plan)
	if not plan then return end
	plan.claimed = plan.claimed or {}
	plan.start = start.key
	for _, key in ipairs(Shy.Setup.BROUGHT) do plan.claimed[key] = start.game and true or nil end
end

-- The game's own look, as a start puts it on (Theme.STARTER: its frames, its bronze, its gryphons and bar art): worn
-- now, and the theme's page planned from it, so Finish keeps it.
local function Look(start, plan)
	if not (start.native and Shy.Theme and Shy.Theme.SetPreset) then return end
	Shy.Theme.SetPreset(Shy.Theme.STARTER)
	-- (Our look on the game's windows and bars is the start's own pick, Windows and bars: `look`. The game's own theme
	-- keeps the game's art where our look would cover it.)
	if plan and plan.skin then plan.skin.look = Shy.Theme.GAME_LOOK end
	local chooser = Shy.Chooser
	if plan and plan.theme and chooser and chooser.Snapshot then
		local was = plan.theme
		plan.theme = chooser.Snapshot()
		plan.theme.wasStrength, plan.theme.wasWells = was.wasStrength, was.wasWells
	end
end

-- The quest window as a start has it: shown, listing your quests by zone or led by the guide (zones where no guide
-- fits). The Play page's pick follows, for Finish to keep.
local function Quests(start, plan)
	local quest = Shy.addons.Quest
	if not start.quests then return end
	-- (Not in yet, on until a reload: it takes the start's way as it logs in.)
	if not (quest and quest.SetQuestStyle) then
		Shy.Pend("quests", start.quests)
		if plan and plan.immersion then plan.immersion.questing = start.quests end
		return
	end
	Shy.Pend("quests", nil)
	local style = start.quests
	if style == "guide" and quest.HasGuide and not quest:HasGuide() then style = "zone" end
	Shy.Settings.Change("Quest", "card.shown", true)
	quest:SetQuestStyle(style)
	if plan and plan.immersion then plan.immersion.questing = style end
end

-- A part turned on by its own switch, with the settings that make it what it is for: Quests, its leveling guide (as
-- the Everything start has it, ShyWay leading the way with it).
local OWN = { ShyQuest = { quests = "guide" } }

-- A part with a switch of its own in its settings (ShyBars' "Our action bars"): turned on with a start, so the start
-- brings it in working. Set through the settings, never its saves.
local SWITCHED = { ShyBars = { "Bars", "on" } }
local function Switched(name)
	local s = SWITCHED[name]
	if s and Shy.Settings.Entry(s[1], s[2]) and Shy.Settings.Value(s[1], s[2]) ~= true then Shy.Settings.Change(s[1], s[2], true) end
end

-- The parts as the game last said them: asked again once one may have come or gone (Forget). Reading them asks the
-- game a dozen things a part, and a page asks for them in every row.
local listed
local function List()
	if not listed then listed = Shy.Features and Shy.Features() or {} end
	return listed
end
local function Forget() listed = nil end
Shy:On("SHY_JOINED", Forget)
Shy:On("SHY_SLEPT", Forget)
Shy:On("SHY_HUB_CLOSED", Forget)
do
	local loads = CreateFrame("Frame")
	loads:RegisterEvent("ADDON_LOADED")
	loads:SetScript("OnEvent", Forget)
end
if Shy.Memory then Shy.Memory.Cache("parts: what is on", Forget, function() return listed and #listed or 0 end) end

-- The game's own pieces the page offers beside our parts: the cooldown manager (its swing timer built in, one piece) and
-- the damage meter, each one choice of three. Off; the game's, as the game draws it; or ours. Ours for cooldowns: our
-- cooldown manager under your character, the plate with your cooldowns, your health and power and the cast bar's and
-- swing timer's row, in your theme (ShyDock's plate alone, L.PlateUp, with the rest of your screen as you have it; the
-- console's, when you use one), our swing timer in it and your theme on its rows (ShySkin). Ours for the meter: your
-- theme on it, beside chat at chat's size (ShyDock's Meter.lua). Each is game settings of setup's (Setup.lua's GAME,
-- `start`) and settings of the parts', put on as picked and back as they were when the window closes without Finish.
-- As you have them until you pick: clicking Recommended or Everything turns on ours for one that's off. Nothing of it
-- changes as setup starts. They stand with the family's parts, in their group (Shy.CATEGORIES).
local Find, Put, Stale   -- (the parts': made below)
local GAMES = {
	{ key = "cooldowns", title = "Cooldowns", glyph = "clock", group = "fight", games = { "cooldowns", "swingTimer" },
		looks = { "cooldowns" }, swing = true,
		says = { "Nothing shows. Forever's own cooldown manager and swing timer stay off.",
			"Forever's own rows and swing bars, as it draws them.",
			"Our cooldown manager under your character: your cooldowns, health and power, cast bar and swing timer." } },
	{ key = "meter", title = "Damage meter", glyph = "up", group = "fight", games = { "damageMeter" }, looks = { "meter" },
		place = true,
		says = { "No meter.", "Forever's meter, where it puts it.", "Your theme on the meter, beside chat at chat's size." } },
	-- (A piece of the core's, no part and none of the game's: off or on, a setting of the core's. `piece`: setup's own
	-- piece for it, so it is planned, kept and put back with the rest, Pieces.lua. `under` keeps it off the Add more page.)
	{ key = "alerts", title = "Spell alerts", glyph = "star", group = "fight", games = {}, looks = {},
		piece = { id = "Core.alerts", core = true, under = "fight", addon = "Core", key = "alerts", title = "Spell alerts",
			say = "A light when a spell is ready.",
			shown = function() return Shy.Settings.Entry("Core", "alerts") ~= nil end },
		says = { "Nothing tells you a spell is ready.",
			"Your cooldowns light up when they're ready. Pick which and how under Play." } },
}
local CHOICES = { "Off", "Forever", Shy.Brand.FAMILY }   -- (off, the game's own, the family's)
local PLAIN = { "Off", "On" }
if Shy.Pieces then
	for _, game in ipairs(GAMES) do
		if game.piece then Shy.Pieces.Add(game.piece) end
	end
end
-- Two parts are more than on or off: a row of three each, the part in for either of ours.
--   Windows and bars (ShySkin): the game's own as it ships them; our look on them (your theme's frame, title bar and
--   accents: Standard); or redesigned (the windows we made new as well: Enhanced). Chat, the head and your unit frames
--   are parts with rows of their own: this row is the game's windows and bars alone. `keeps`: its first choice keeps
--   the part in, its look off, so each window's own pair (the windows' page) stays as you left it.
--   Quests (ShyQuest): the game's objectives list; our tracker (the list redesigned, your route's quests at its top, no
--   quest window); or our quest window (your quests by zone, or the leveling guide, as its own switch has it).
-- Now(): where it stands while the part is in (nil: the part isn't here to say). Set(choice): put on, the part in; one
-- not in yet takes it as it logs in (Shy.Pend).
local function Value(suffix, key)
	if not Shy.Settings.Entry(suffix, key) then return nil end
	return Shy.Settings.Value(suffix, key)
end
local raidPicked   -- the raid's frames picked ours while ShyFrames isn't in yet
local SPECIAL = {
	ShySkin = { title = "Windows and bars", keeps = true, choices = { "Forever", "Our look", "Redesigned" },
		says = { "Forever's own windows and bars, as it ships them.",
			"Your theme's frame, title bar and accents on the game's own windows and bars.",
			"Your theme on them, and the windows we made new in place of the game's." },
		Now = function()
			local skin = Shy.addons.Skin
			return skin ~= nil and skin.LookChoice ~= nil and skin:LookChoice() or nil
		end,
		Set = function(choice)
			local skin = Shy.addons.Skin
			if skin and skin.SetLookChoice then skin:SetLookChoice(choice) else Shy.Pend("look", choice) end
		end },
	ShyQuest = { title = "Quests", choices = { "Forever", "Simple", "Guided" },
		says = { "Forever's own objectives list, as it ships.",
			"Your quests by zone, in a tracker in your theme.",
			"Your route by zone, or a leveling guide, in its own window." },
		Now = function()
			local shown = Value("Quest", "card.shown")
			if shown == nil then return nil end
			return shown and 3 or 2
		end,
		Set = function(choice)
			if not Shy.Settings.Entry("Quest", "card.shown") then
				Shy.Pend("objectives", choice == 2 or nil)
				if choice == 3 then Shy.Pend("quests", "zone") end
				return
			end
			if choice == 3 then
				Shy.Settings.Change("Quest", "card.shown", true)
			elseif choice == 2 then
				Shy.Settings.Change("Quest", "card.shown", false)
				Shy.Settings.Change("Quest", "look.on", true)
			end
		end },
	-- Unit frames (ShyFrames): the game's own; ours for you, your target and your party, the raid still the game's;
	-- or ours for the raid too.
	ShyFrames = { title = "Unit frames", choices = { "Forever", Shy.Brand.FAMILY, "Raid too" },
		says = { "Forever's own unit, party and raid frames, as it ships them.",
			"Our frames for you, your target and your party. Forever's raid frames stay.",
			"Our frames for your raid too, where Forever's raid frames stood." },
		-- (Not in yet: as picked here, which it takes as it logs in.)
		Now = function()
			local raid = Value("Frames", "raid.on")
			if raid == nil then return raidPicked and 3 or nil end
			return raid == "ours" and 3 or 2
		end,
		Set = function(choice)
			raidPicked = nil
			if Shy.Settings.Entry("Frames", "raid.on") then
				Shy.Settings.Change("Frames", "raid.on", choice == 3 and "ours" or "game")
			else
				raidPicked = choice == 3 or nil
				Shy.Pend("raid", raidPicked)
			end
		end },
}
-- Our parts that stand in for a piece of the game's: the game's, or ours. Every other part adds something: off, or on.
local INSTEAD = { ShyAuction = true, ShyBags = true, ShyBuffs = true, ShyChat = true, ShyFrames = true, ShyMaps = true,
	ShyPlates = true, ShySkin = true, ShyTip = true, ShyXP = true }

local function GameDef(key)
	for _, def in ipairs(Shy.Setup and Shy.Setup.GAME or {}) do
		if def.key == key then return def end
	end
end
local function Offered(game)
	if game.piece then return Shy.Pieces ~= nil and game.piece.shown() end
	local def = GameDef(game.games[1])
	return def ~= nil and Shy.Setup.Can(def)
end

-- The switches a game piece's choice is made of: the game's settings, our look on its part, our swing timer, the
-- meter's place.
local function IsOn(key)
	local def = GameDef(key)
	return def ~= nil and Shy.Setup.Is(def) == true
end
local function Switch(key, on)
	local def = GameDef(key)
	if def and Shy.Setup.Can(def) and Shy.Setup.Is(def) ~= on then Shy.Setup.Switch(def, on) end
end
local function Dressed(id)
	local skin = Shy.addons.Skin
	return skin ~= nil and skin.Dressed ~= nil and skin:Dressed(id) == true
end
local function Dress(id, on)
	local skin = Shy.addons.Skin
	if skin and skin.Dressed and skin:Dressed(id) ~= on then Shy.Settings.Change("Skin", "modules." .. id, on) end
end
local Console = Shy.Console
local function Owned() return Console.SwingOwned() end
local function Own(on)
	if Console.Present() and Console.SwingOwned() ~= on then Console.OwnSwing(on) end
end
local function Placed() return Console.MeterPlaced() end
local function Place(on)
	if Console.Present() and Console.MeterPlaced() ~= on then Console.PlaceMeter(on) end
end
local function Plated() return Console.Plated() end
local function Plate(on)
	if Console.Present() and Console.Plated() ~= on then Console.Plate(on) end
end

-- What the starts set beyond which parts are on: a line a setting, the one list of them. Used by a start picked, the
-- first setup and each login.
--   default, all   its value on Recommended, on Everything (none: that start leaves it as you have it)
--   extra          Everything's alone: another start picked after puts back what stood before (Bring.Back)
--   login, since   added to the start at `since` (a time()): one set up before gets it once, as it logs in. Never a
--                  theme, a layout, a place, a key, or the game's own cooldowns, swing timer and meter
--   says           its name in the line that tells you so
--   piece          one of setup's extras (Pieces.lua), whose plan follows
--   account        kept with the account, not the profile
--   row            the Home row it shows on
--   Now()          its value now, where Settings can't say it
--   Wait(value)    its part isn't in yet: kept until it logs in (nil: let go)
local BRINGS = {
	{ id = "Core.alerts", addon = "Core", key = "alerts", all = true, extra = true, login = true, since = 1796601483,
		says = "spell alerts", piece = true, row = "alerts" },
	{ id = "Frames.raid", addon = "Frames", key = "raid.on", all = "ours", extra = true, login = true, since = 1796601483,
		says = "our raid frames", row = "ShyFrames",
		Wait = function(value) SPECIAL.ShyFrames.Set(value == "ours" and 3 or 2) end },
	{ id = "Bags.bagRow", addon = "Bags", key = "bagRow", all = true, extra = true, login = true, says = "bag slots", piece = true },
	{ id = "Dock.swing", addon = "Dock", key = "swing", all = true, extra = true, piece = true },
	{ id = "Core.voice", addon = "Core", key = "voiceJoined", all = true, extra = true, account = true,
		Now = function()
			local voice = Shy.Voice
			if voice and voice.Here() then return voice.Joined() == true end
		end },
	-- (Turned on by the guide, Quests.)
	{ id = "Quest.levelling", addon = "Quest", key = "levelling", extra = true, row = "ShyQuest" },
	{ id = "Skin.minimap", addon = "Skin", key = "minimapLook", default = "square", all = "square",
		Wait = function(value) Shy.Pend("square", value == "square" or nil) end },
	{ id = "Quest.window", addon = "Quest", key = "card.shown", default = false,
		Wait = function(value) Shy.Pend("objectives", value == false or nil) end },
	{ id = "Quest.tracker", addon = "Quest", key = "look.on", default = true },
}
local Bring = {}
function Bring.Now(entry)
	if entry.Now then return entry.Now() end
	return Value(entry.addon, entry.key)
end
-- One set, its part in. False: the part isn't here to take it.
function Bring.Set(entry, value, plan)
	if Bring.Now(entry) == nil then return false end
	Shy.Settings.Change(entry.addon, entry.key, value)
	if entry.piece and plan and plan.pieces then plan.pieces[entry.id] = value end
	return true
end
-- All a start sets.
function Bring.Start(start, plan)
	Shy.Settings.Batch(function()
		for _, entry in ipairs(BRINGS) do
			local value = entry[start.key]
			if Bring.Now(entry) == nil then
				if entry.Wait then entry.Wait(value) end
			elseif value ~= nil then
				Bring.Set(entry, value, plan)
			end
		end
	end)
end
-- Each as a snapshot has it. moving: only what a profile keeps.
function Bring.Restore(kept, moving)
	for _, entry in ipairs(BRINGS) do
		local value = kept[entry.id]
		if value ~= nil and not (moving and entry.account) and Bring.Now(entry) ~= value then Bring.Set(entry, value) end
	end
end
-- What a snapshot couldn't say, its part not in yet: as it stands now that it is.
function Bring.Fill(raw)
	for _, entry in ipairs(BRINGS) do
		if raw.brings[entry.id] == nil then raw.brings[entry.id] = Bring.Now(entry) end
	end
end
-- The plans of setup's other pages that hold one of these too, told what stands, so none sets it back.
function Bring.Tell(plan)
	for _, entry in ipairs(BRINGS) do
		local now = Bring.Now(entry)
		if entry.piece and plan.pieces and now ~= nil then plan.pieces[entry.id] = now end
		if entry.id == "Dock.swing" and plan.cooldowns and now ~= nil then plan.cooldowns.swing = now end
	end
end
-- Picks kept for a part that isn't in yet, let go.
function Bring.LetGo()
	for _, entry in ipairs(BRINGS) do
		if entry.Wait and Bring.Now(entry) == nil then entry.Wait(nil) end
	end
	for _, name in ipairs({ "look", "quests" }) do Shy.Pend(name, nil) end
	for _, part in ipairs(List()) do Shy.Pend("everything." .. part.name, nil) end
end
-- Whether two snapshots differ. (A part that wasn't in has nothing to compare: its own switch says it.)
function Bring.Differ(a, b)
	for _, key in ipairs({ "owned", "placed", "plated" }) do
		if a[key] ~= b[key] then return true end
	end
	for _, key in ipairs({ "games", "looks", "parts", "special", "pieces", "brings" }) do
		for name, value in pairs(a[key]) do
			local now = b[key][name]
			if now ~= nil and now ~= value then return true end
		end
	end
	return false
end

-- Everything the page switches, as it stands: the game pieces' switches and every part. Put back so (the parts by the
-- page's own Wear, with the rest).
local function Raw()
	local raw = { games = {}, looks = {}, parts = {}, special = {}, pieces = {}, brings = {}, owned = Owned(), placed = Placed(),
		plated = Plated() }
	Bring.Fill(raw)
	for name, special in pairs(SPECIAL) do raw.special[name] = special.Now() end
	for _, game in ipairs(GAMES) do
		if game.piece and Offered(game) then raw.pieces[game.key] = Shy.Settings.Value(game.piece.addon, game.piece.key) == true end
		for _, key in ipairs(game.games) do raw.games[key] = IsOn(key) end
		for _, id in ipairs(game.looks) do raw.looks[id] = Dressed(id) end
	end
	for _, part in ipairs(List()) do raw.parts[part.name] = part.on == true end
	return raw
end
local function Restore(raw)
	if type(raw) ~= "table" then return end
	-- (First the plate, which puts back whole what stood before it when it was tried here; then our swing timer, which
	-- switches the game's own as it comes and goes.)
	Plate(raw.plated == true)
	Own(raw.owned == true)
	for key, on in pairs(raw.games or {}) do Switch(key, on) end
	for id, on in pairs(raw.looks or {}) do Dress(id, on) end
	Place(raw.placed == true)
	-- (The two rows of three as they stood, while their parts are here to say: the windows' own page puts its pairs
	-- back too, with the rest of the restyle.)
	for name, choice in pairs(raw.special or {}) do
		local special = SPECIAL[name]
		local now = special.Now()
		if now ~= nil and now ~= choice then special.Set(choice) end
	end
	Bring.Restore(raw.brings or {})
end
-- One of the game's pieces alone as a snapshot has it, in the same order.
local function Stand(game, raw)
	if game.swing then
		Plate(raw.plated == true)
		Own(raw.owned == true)
	end
	for _, key in ipairs(game.games) do Switch(key, raw.games[key] == true) end
	for _, id in ipairs(game.looks) do Dress(id, raw.looks[id] == true) end
	if game.place then Place(raw.placed == true) end
end

-- Whether we have anything of ours for a game piece now: our swing timer, our look on its part, the meter's place.
local function Ours(game)
	local skin = Shy.addons.Skin
	if (game.swing or game.place) and Console.Present() then return true end
	for _, id in ipairs(game.looks) do
		if skin and skin.CanDress and skin:CanDress(id) then return true end
	end
	return false
end

-- A row of the page: a game piece (`game`) or a part of the family (`part`). Each has its choices, the one it stands at,
-- and a way to pick another, the same for both.
--   item.choices        the words on its control
--   ChoiceOf(item, raw) where it stands in a snapshot (Raw); Choice(item, plan) where it stands now
--   Pick(item, i, plan) at once
local function Choices(item)
	if item.part and SPECIAL[item.part.name] then return SPECIAL[item.part.name].choices end
	if item.part then return INSTEAD[item.part.name] and { "Forever", Shy.Brand.FAMILY } or { "Off", "On" } end
	if item.game.piece then return PLAIN end
	return Ours(item.game) and CHOICES or { CHOICES[1], CHOICES[2] }
end
local function ChoiceOf(item, raw)
	if item.part and SPECIAL[item.part.name] then
		if not raw.parts[item.part.name] then return 1 end
		return raw.special[item.part.name] or 2
	end
	if item.part then return raw.parts[item.part.name] and 2 or 1 end
	local game = item.game
	if game.piece then return raw.pieces and raw.pieces[game.key] and 2 or 1 end
	if not raw.games[game.games[1]] then return 1 end
	-- Ours only while all of ours it stands for is on (each that can be here now): one of them alone (our look on the
	-- game's rows, the skin's default) is the game's piece with a touch of ours, and picking ours puts on the rest.
	local skin, console = Shy.addons.Skin, Console.Present()
	local any, all = false, true
	local function Has(on) any = any or on; all = all and on end
	if game.swing and console then
		Has(raw.plated == true)
		Has(raw.owned == true)
	end
	if game.place and console then Has(raw.placed == true) end
	for _, id in ipairs(game.looks) do
		if skin and skin.CanDress and skin:CanDress(id) then Has(raw.looks[id] == true) end
	end
	return (any and all) and 3 or 2
end
-- (A part's as the page's plan has it: it comes in a moment after its pick.)
local function Choice(item, plan)
	if item.part and SPECIAL[item.part.name] then
		if not plan.features[item.part.name] then return 1 end
		return SPECIAL[item.part.name].Now() or 2
	end
	if item.part then return plan.features[item.part.name] and 2 or 1 end
	return ChoiceOf(item, Raw())
end

-- A part on or off at once, with what comes with it, and what makes it what it is for (OWN: Quests, its guide; a row
-- of three says that itself, `plain`).
local function PickPart(part, on, plan, plain)
	plan.features[part.name] = on
	Put(part.name, on)
	if not on then Shy.Refuse(part.name) end   -- (off by your hand: no start switches it on again by itself)
	if on then Switched(part.name) end
	if on and OWN[part.name] and not plain then Quests(OWN[part.name], plan) end
	if on then
		for _, with in ipairs(part.with or {}) do
			plan.features[with] = true
			Put(with, true)
		end
	end
end
local function Pick(item, choice, plan)
	local special = item.part and SPECIAL[item.part.name]
	if special then
		if choice == 1 and not special.keeps then return PickPart(item.part, false, plan) end
		if not plan.features[item.part.name] then PickPart(item.part, true, plan, true) end
		special.Set(choice)
		return
	end
	if item.part then return PickPart(item.part, choice == 2, plan) end
	local game = item.game
	-- (A piece: its setting at once, and the plan told, which keeps it at Finish and puts it back without.)
	if game.piece then
		local on = choice == 2
		if plan and plan.pieces then plan.pieces[game.piece.id] = on end
		Shy.Settings.Change(game.piece.addon, game.piece.key, on)
		return
	end
	if choice == 3 then
		for _, key in ipairs(game.games) do
			-- (Our swing timer switches the game's own itself; with no swing timer of ours, the game's.)
			if key ~= "swingTimer" or not Console.Present() then Switch(key, true) end
		end
		-- (Our cooldown manager first, then our swing timer seated in it.)
		if game.swing then Plate(true) end
		for _, id in ipairs(game.looks) do Dress(id, true) end
		if game.swing then Own(true) end
		if game.place then Place(true) end
		return
	end
	if game.swing then
		Own(false)
		Plate(false)
	end
	for _, id in ipairs(game.looks) do Dress(id, false) end
	if game.place then Place(false) end
	for _, key in ipairs(game.games) do Switch(key, choice == 2) end
end

-- What stood as the window opened (taken anew each time, Worn): what closing without Finish puts back, and where a row
-- you changed shows "As it was".
-- (Set it up puts Recommended on before the window opens: what stood before it is taken then, `before`, and is what the
-- window keeps. Else what stands as the window opens.)
-- own: a row changed since a start was picked; the start lit is then Choose your own, and picking Recommended again
-- puts every row back as it has them.
-- chosen: the start last picked, lit while it still holds (two starts may hold the same parts).
local first, before, own, chosen
-- stamp: goes up whenever what a row shows may have changed (Stale): a room shown again with none reads nothing.
-- ink: goes up with the theme and the font.
local read = { stamp = 0, ink = 0 }
local function First()
	if not first then first = Raw() end
	return first
end
local function Afresh()
	if before then
		first, before = before, nil
	else
		first = Raw()
	end
	return first
end

-- (Recommended: ours for every game piece that's off; one you have on stays as you have it. Everything (`all`): ours
-- for every one that isn't ours whole.)
local function OursWhereOff(all)
	First()
	for _, game in ipairs(GAMES) do
		local item = { game = game }
		-- (A piece is Everything's alone, with setup's other pieces: Redesign.)
		local now = not game.piece and Offered(game) and Choice(item)
		local want = Ours(game) and 3 or 2
		if now and (now == 1 or (all and now ~= want)) then Pick(item, want) end
	end
end

-- What Everything put on beyond your own (the list's `extra`, and the game's pieces in our look), with what stood
-- before: { [id] = { was, to } }, kept with the character (its record's `extras`). Another start puts each back while
-- it still stands as Everything left it. One you change by hand is yours: it leaves the book.
-- extras: the walk's own copy, kept as setup is saved and dropped as it is put back.
local extras
function Bring.Book()
	if extras then return extras end
	local mine = Shy.Setup.Record()
	extras = Shy.CopyTable(mine.extras or {})
	-- (On Everything since before the book: the raid's frames are its doing. The rest can't be told from your own.)
	if mine.start == "all" and not mine.extras then extras["Frames.raid"] = { was = "game", to = "ours" } end
	return extras
end
-- One changed by hand, by its id.
function Bring.Yours(id)
	local book = (extras or Shy.Setup.IsOpen()) and Bring.Book() or Shy.Setup.Record().extras
	if book then book[id] = nil end
end
-- A Home row picked by hand: what it stands for.
function Bring.Picked(item)
	Bring.Yours(item.key)
	for _, entry in ipairs(BRINGS) do
		if entry.row == item.key then Bring.Yours(entry.id) end
	end
end
-- What stands now, to compare with after Everything is on.
function Bring.Stood()
	local raw = Raw()
	local stood = { raw = raw, at = {} }
	for _, game in ipairs(GAMES) do
		if not game.piece and Offered(game) then stood.at[game.key] = ChoiceOf({ game = game }, raw) end
	end
	return stood
end
function Bring.Keep(stood)
	local book, now = Bring.Book(), Bring.Stood()
	for key, at in pairs(stood.at) do
		if now.at[key] ~= at then
			local raw = stood.raw
			book[key] = { to = now.at[key], was = Shy.CopyTable({ games = raw.games, looks = raw.looks, owned = raw.owned,
				placed = raw.placed, plated = raw.plated }) }
		end
	end
	for _, entry in ipairs(BRINGS) do
		local was, is = stood.raw.brings[entry.id], now.raw.brings[entry.id]
		if entry.extra and was ~= nil and is ~= was then book[entry.id] = { was = was, to = is } end
	end
end
function Bring.Back(plan)
	local book = Bring.Book()
	for _, game in ipairs(GAMES) do
		local kept = book[game.key]
		if kept and Offered(game) then
			if ChoiceOf({ game = game }, Raw()) == kept.to then Stand(game, kept.was) end
			book[game.key] = nil
		end
	end
	for _, entry in ipairs(BRINGS) do
		local kept = book[entry.id]
		local now = Bring.Now(entry)
		-- (Its part off: left in the book until it is here to put back.)
		if kept and now ~= nil then
			if now == kept.to then Bring.Set(entry, kept.was, plan) end
			book[entry.id] = nil
		end
	end
end
if Shy.Pieces then Shy.Pieces.Picked = Bring.Yours end   -- (an extra ticked under its part's row)
Shy:On("SHY_SETTING", function(addon, key)
	if not addon or Shy.Settings.ByCode() then return end
	for _, entry in ipairs(BRINGS) do
		if entry.addon == addon.suffix and entry.key == key then Bring.Yours(entry.id) end
	end
end)

-- Setup saved: the book kept, and what the start picked has set told as had (`had`), so a login never sets it again.
Shy:On("SHY_SETUP_SAVED", function(plan)
	local mine = Shy.Setup.Record()
	if extras then mine.extras, extras = extras, nil end
	local start = plan and plan.start
	if not start then return end
	mine.had = {}
	for _, entry in ipairs(BRINGS) do
		-- (One whose part wasn't in to take it waits for a login that has it.)
		if entry[start] ~= nil and (Bring.Now(entry) ~= nil or entry.Wait or not entry.login) then mine.had[entry.id] = true end
	end
end)

-- As you log in: what was added to your start's list since you had it, once each (`login`). Turned off after, it
-- stays off. A character with no list yet has had what was there when it was set up.
Bring.WAIT = 7   -- (seconds after login: with setup's own word on what is new)
function Bring.Login()
	local S = Shy.Setup
	if not S.Done() or Shy.Bare() or S.IsOpen() then return end
	local mine = S.Record()
	local start = mine.start or "default"
	if start == "game" then return end
	if InCombatLockdown() then
		Bring.later = Bring.later or CreateFrame("Frame")
		Bring.later:RegisterEvent("PLAYER_REGEN_ENABLED")
		Bring.later:SetScript("OnEvent", function(self)
			self:UnregisterAllEvents()
			Bring.Login()
		end)
		return
	end
	local fresh, since = mine.had == nil, mine.done or 0
	mine.had = mine.had or {}
	local on = {}
	for _, entry in ipairs(BRINGS) do
		local value = entry[start]
		if value ~= nil and not mine.had[entry.id] then
			local now = Bring.Now(entry)
			if not entry.login or (fresh and (entry.since or 0) <= since) then
				mine.had[entry.id] = true
			elseif now ~= nil then
				mine.had[entry.id] = true
				if now ~= value and Bring.Set(entry, value) then
					if entry.extra then Bring.Book()[entry.id] = { was = now, to = value } end
					on[#on + 1] = entry.says
				end
			end
		end
	end
	if extras then mine.extras, extras = extras, nil end
	if #on == 0 then return end
	local last = table.remove(on)
	local names = #on > 0 and (table.concat(on, ", ") .. " and " .. last) or last
	Shy.core:Print(("new with your setup, and on for you now: %s. Change it any time at Home in /shy."):format(names))
end
Shy:On("SHY_LOGIN", function()
	if Shy.Setup and Shy.Setup.Done and Shy.Setup.Done() then C_Timer.After(Bring.WAIT, Bring.Login) end
end)

-- The parts the page shows: all but those always there (X-Shy-Always), which have no switch.
local function Shown()
	local out = {}
	for _, part in ipairs(List()) do
		if not part.always then out[#out + 1] = part end
	end
	return out
end

-- Each part's own extras as the Everything start has them (a part's :Everything(): ShySkin's redesigns, each window
-- made new and each part reshaped, in the look you wear; ShyPlates' plate for your pet); none for the other starts.
-- A part not in yet takes them as it logs in (Shy.Pended("everything." .. its folder)).
local function Redesign(start)
	for _, part in ipairs(List()) do
		local a = part.addon
		Shy.Pend("everything." .. part.name, start.everything and not a or nil)
		if start.everything and a and a.Everything then a:Everything() end
	end
end

function Find(name)
	for _, part in ipairs(List()) do
		if part.name == name then return part end
	end
end

-- On now, or off: brought in at once, put to sleep, or switched off for the next reload. True while one stays until
-- a reload.
function Put(name, on)
	local part = Find(name)
	if not part or part.on == on then return part ~= nil and part.loaded and not part.asleep and not on end
	Forget()
	if on then
		if not Shy.Bring(name) then Shy.Reload(("%s is ready after a quick reload."):format(part.title), true, "part:" .. name) end
		return false
	end
	return Shy.Drop(name)
end

-- Every part as `picks` has it ({ [name] = on }). True while one turned off is still here (the reload takes it).
-- switch: a part on gets its own switch on too (a start); putting back leaves the switches as they stand.
local function Wear(picks, switch)
	local stays = false
	for _, part in ipairs(List()) do
		local on = picks[part.name]
		if on ~= nil and Put(part.name, on) then stays = true end
		if on and switch then Switched(part.name) end
	end
	return stays
end

-- Each part as a start has it, with what comes with one that's on.
local function Start(start)
	local picks = {}
	for _, part in ipairs(List()) do
		if picks[part.name] == nil then picks[part.name] = (part.always or start.pick(part)) and true or false end
		if picks[part.name] then
			for _, with in ipairs(part.with) do picks[with] = true end
		end
	end
	return picks
end

-- The start the picks are, or nil: your own mix. One that puts the game's look on is it only while that look is worn.
local function Holds(start, picks)
	local same = not start.native or (Shy.UI.LookGameArt ~= nil and Shy.UI.LookGameArt())
	for name, on in pairs(Start(start)) do
		if (picks[name] == true) ~= on then same = false end
	end
	return same
end
local function Which(picks)
	if own then return nil end
	if chosen and Holds(chosen, picks) then return chosen end
	-- (Set up on Choose your own: your own mix, whatever it happens to match.)
	if not chosen and Shy.Setup and Shy.Setup.Done() and Shy.Setup.Preset() == "game" then return nil end
	for _, start in ipairs(STARTS) do
		if not start.own and Holds(start, picks) then return start end
	end
end

-- What is on, by name, in the page's order.
local function Named(picks)
	local out = {}
	for _, group in ipairs(Shy.CATEGORIES) do
		for _, part in ipairs(Shown()) do
			if part.group == group.key and picks[part.name] then out[#out + 1] = part.title end
		end
	end
	return out
end

-- What opens under a part that's on: its extras.
local function Opens(part, plan)
	if not plan.features[part.name] then return nil end
	local pieces = Shy.Pieces and part.loaded and not part.asleep and Shy.Pieces.Of(part.name:gsub("^Shy", "")) or {}
	if #pieces == 0 then return nil end
	return pieces
end

-- What opens under a part that's on: its extras, inset under its row on the accent's edge.
local function Open(parent, width, part, plan, pieces, changed)
	local f = CreateFrame("Frame", nil, parent)
	f:SetWidth(width)
	UI.Skin(f, C.row, C.border)
	local edge = f:CreateTexture(nil, "ARTWORK")
	edge:SetPoint("TOPLEFT", 1, -1)
	edge:SetPoint("BOTTOMLEFT", 1, 1)
	edge:SetWidth(3)
	UI.Paint(edge, Theme.Accent)
	local inner = width - 2 * PAGE.OPEN - 3
	-- (One choice alone is headed by its own question.)
	local ask = #pieces == 1 and pieces[1].ask
	local head = UI.Text(f, ask or ("More for %s"):format(part.title:lower()), 11, true, C.dim)
	head:SetPoint("TOPLEFT", PAGE.OPEN + 3, -PAGE.OPEN)
	local y = PAGE.OPEN + PAGE.HEAD
	local panel = Shy.Pieces.Panel(f, inner, plan, pieces)
	panel.changed = changed
	panel:SetPoint("TOPLEFT", PAGE.OPEN + 3, -y)
	f.panel = panel
	y = y + panel:GetHeight() + PAGE.GAP
	f:SetHeight(y + PAGE.OPEN - PAGE.GAP)
	function f:Refresh()
		if self.panel then self.panel:Refresh() end
	end
	return f
end

-- A row: its mark, its name, what it gives you now in a sentence, and at its right its choices on one control (the lit
-- one gliding to your pick, UI.Segmented), every row's the same width so they stand in one column down the page. A pick
-- goes on at once. Changed since the window opened, "As it was" stands under where it was. The rows are a list, not
-- boxes: a hairline between them, the accent's edge and a lift where ours is on, and a wash under the mouse.
-- (h: a row; seg, segH: its control, `top` under the row's top, level with the name and its sentence; had: "As it was",
-- `under` the control, with room kept under it above the row's foot.)
-- (tight: the control in a narrow row (narrow or less), whose sentence may take two lines.)
-- NEW: a part waiting for you (Shy.IsNew): the mark after its row's name, the gap before it, and what its group's
-- line adds.
local NEW = { word = "New", gap = 6, count = " · %d new" }
-- How many of a group's rows are parts new to you.
local function Fresh(items)
	local n = 0
	for _, item in ipairs(items) do
		if item.part and Shy.IsNew and Shy.IsNew(item.part.name) then n = n + 1 end
	end
	return n
end
local ROW = { h = 54, seg = 252, tight = 204, narrow = 510, segH = 24, top = 8, had = 10, under = 3, mark = 28 }
-- (A part comes and goes out of a fight only: said, and the pick left as it was.)
local function Fighting()
	if not InCombatLockdown() then return false end
	Shy.core:Print("you can turn that on or off once the fight is over.")
	return true
end
local function Row(parent, width, item, plan, changed)
	local b = CreateFrame("Frame", nil, parent)
	b:SetSize(width, ROW.h)
	b.item = item
	b.fill = b:CreateTexture(nil, "BACKGROUND")
	b.fill:SetAllPoints()
	b.rule = b:CreateTexture(nil, "BORDER")
	b.rule:SetPoint("BOTTOMLEFT", 12, 0)
	b.rule:SetPoint("BOTTOMRIGHT", -12, 0)
	b.rule:SetHeight(1)
	UI.Paint(b.rule, C.border, UI.RULE.row)
	b.edge = b:CreateTexture(nil, "ARTWORK")
	b.edge:SetPoint("TOPLEFT", 0, -6)
	b.edge:SetPoint("BOTTOMLEFT", 0, 6)
	b.edge:SetWidth(3)
	UI.Paint(b.edge, Theme.Accent)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(ROW.mark, ROW.mark)
	b.icon:SetPoint("LEFT", 14, 0)
	if item.game then
		Shy.Hover.Glyph(b.icon, item.game.glyph)
	else
		local part = item.part
		Theme.Icon(b.icon, (part.addon and part.addon.mark) or ("Interface\\AddOns\\" .. part.name .. "\\Media\\" .. part.name .. "Mark"))
	end
	local choices = Choices(item)
	b.choices = choices
	local tight = width <= ROW.narrow
	local control = tight and ROW.tight or ROW.seg
	b.seg = UI.Segmented(b, choices, function() return Choice(item, plan) end, function(i)
		if Fighting() then return end
		own = true
		Bring.Picked(item)
		Pick(item, i, plan)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		changed()
	end, { width = control, height = ROW.segH })
	b.seg:SetPoint("TOPRIGHT", -12, -ROW.top)
	local x = 14 + ROW.mark + 12
	local words = width - x - control - 12 - 16
	local special = item.part and SPECIAL[item.part.name]
	b.name = UI.Text(b, special and special.title or item.part and item.part.title or item.game.title, UI.TYPE.label, true, C.head)
	b.name:SetPoint("TOPLEFT", x, -(ROW.top + 2))
	b.name:SetWidth(words)
	b.name:SetWordWrap(false)
	-- (A part new to you that your start left off, Shy.IsNew: marked after its name until you turn it on or off.)
	b.new = UI.Badge(b)
	b.new:Hide()
	b.say = UI.Text(b, "", UI.TYPE.note, false, C.dim)
	b.say:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -4)
	b.say:SetWidth(words)
	b.say:SetJustifyH("LEFT")
	b.say:SetWordWrap(tight)
	b.say:SetMaxLines(tight and 2 or 1)
	-- (Under where it stood as you opened setup, once you've changed it: where closing without Finish puts it back.)
	b.had = UI.Text(b, "As it was", ROW.had, false, C.good)
	b.had:SetJustifyH("CENTER")
	b:EnableMouse(true)
	b:SetScript("OnEnter", function(self) self.over = true self:Refresh() end)
	b:SetScript("OnLeave", function(self) self.over = nil self:Refresh() end)
	-- (The name gives up room to the mark, which stands just after it.)
	function b:Mark()
		local new = self.fresh
		self.new:SetShown(new ~= false)
		self.name:SetWidth(words)
		if not new then return end
		self.new:Set({ text = NEW.word, color = Theme.Accent })
		local room = words - self.new:GetWidth() - NEW.gap
		local wide = math.min(self.name:GetUnboundedStringWidth(), room)
		self.name:SetWidth(room)
		self.new:ClearAllPoints()
		self.new:SetPoint("LEFT", self.name, "LEFT", wide + NEW.gap, 0)
	end
	function b:Fit(wide)
		words = wide - x - control - 12 - 16
		self:SetWidth(wide)
		self.say:SetWidth(words)
		self:Mark()
	end
	function b:Refresh()
		local at = Choice(item, plan)
		-- (Ours: the last choice; on a row of three of a part's, either of ours.)
		local ours = at > 1 and (special ~= nil or at == #choices)
		local off = at == 1
		-- (Turned off while it is here: it goes at the next reload, and says so.)
		local part = item.part and (Find(item.part.name) or item.part)
		local going = part ~= nil and part.loaded and not part.asleep and off and not part.on or false
		local had = ChoiceOf(item, First())
		-- (Set again only when something it shows changed: every row is asked as the room is read again.)
		local lit = self.over or false
		local new = part ~= nil and Shy.IsNew ~= nil and Shy.IsNew(part.name) or false
		if self.at == at and self.going == going and self.was == had and self.lit == lit and self.inked == read.ink
			and self.fresh == new then return end
		self.at, self.going, self.was, self.lit, self.inked, self.fresh = at, going, had, lit, read.ink, new
		self.seg:Refresh()
		self:Mark()
		if part then
			self.say:SetText(going and GONE or (special and special.says[at]) or part.words or "")
			UI.Ink(self.say, going and C.alert or C.dim)
		else
			self.say:SetText(item.game.says[at])
			UI.Ink(self.say, C.dim)
		end
		self.edge:SetShown(ours)
		self.icon:SetAlpha(off and not (item.part and INSTEAD[item.part.name]) and 0.45 or 1)
		UI.Ink(self.name, ours and C.head or C.text)
		UI.Paint(self.fill, C.hot, self.over and 0.07 or (ours and 0.035) or 0)
		self.had:SetShown(had ~= at)
		if had ~= at then
			local column = self.seg:GetWidth() / #choices
			self.had:ClearAllPoints()
			self.had:SetWidth(column)
			self.had:SetPoint("TOP", self.seg, "BOTTOMLEFT", (had - 0.5) * column, -ROW.under)
		end
	end
	b:Refresh()
	return b
end

-- A start put on: every part as it has it, then what comes with it (the look, the quest window, each part's extras,
-- the game's own pieces).
local function Begin(start, plan)
	-- (The start you are on, picked again: the game's look worn already stays as you made it.)
	local again = (chosen == nil and Shy.Setup.Done() and Shy.Setup.Preset() == start.key) or chosen == start
	First()
	own, chosen = nil, start
	Shy.Refuse()   -- (a start picked: what you had switched off before is its to have)
	if not start.everything then Bring.Back(plan) end   -- (what Everything had put on goes first, its parts still here)
	local picks = Start(start)
	for name, on in pairs(picks) do plan.features[name] = on end
	Wear(picks, true)
	Bring.Fill(First())
	local stood = start.everything and Bring.Stood() or nil
	if not (again and UI.LookGameArt ~= nil and UI.LookGameArt()) then Look(start, plan) end
	Quests(start, plan)
	Redesign(start)
	-- (Windows and bars as the start has them: our look, or redesigned too.)
	if start.look and plan.features.ShySkin then SPECIAL.ShySkin.Set(start.look) end
	Bring.Start(start, plan)
	Claim(start, plan)
	if start.game then OursWhereOff(start.everything) end
	if stood then Bring.Keep(stood) end
end

-- Whether a row stands at one of ours: its last choice, or on a row of three of a part's, either of ours.
local function Lit(item, at)
	return at > 1 and ((item.part ~= nil and SPECIAL[item.part.name] ~= nil) or at == #Choices(item))
end
-- Whether it would with a start picked (picks: the start's parts, Start): what a start under the mouse shows.
local function Would(item, start, picks, plan)
	local at = Choice(item, plan)
	if start.own then return Lit(item, at) end
	if item.part then return picks[item.part.name] == true end
	if item.game.piece then return start.everything == true or Lit(item, at) end
	return start.everything == true or (start.game == true and at == 1) or Lit(item, at)
end

-- A hover on a quiet button that says what a press does.
local function Help(frame, title, text)
	frame:HookScript("OnEnter", function(self) UI.Tip(self, title, text) end)
	frame:HookScript("OnLeave", function(self) UI.TipHide(self) end)
end
local function Quiet(parent, text, width, onClick)
	local b = UI.Button(parent, text, width, onClick)
	b:SetHeight(PAGE.LINK)
	if b.SetBare then b:SetBare(true) end
	return b
end

-- The groups standing open, by key: the same on every page that lists them, until a reload.
local folds = {}
-- A start, or everything off, picked on Home by a character set up waits here ("off", or the start's key): the walk
-- opens on its own Home (Shy.Setup.Again) and that page does it as it comes up, so nothing is kept until Save changes.
local pending
-- A group with a part new to you stands open the first time a page lists it this session, so the part is in sight.
local unfolded = {}   -- part name -> its group opened for it once
local function Unfold(key, items)
	for _, item in ipairs(items) do
		local name = item.part and item.part.name
		if name and not unfolded[name] and Shy.IsNew and Shy.IsNew(name) then
			unfolded[name], folds[key] = true, true
		end
	end
end

-- A group's line (UI.FoldHead): a caret, its name, how many of it are on, and at its right end a mark for each of its
-- rows, lit for one that's on. Open, its rows stand under it and say that themselves: the marks give way to the button that turns
-- all of it on (ours, where there's ours) or, once it's all on, all off (the game's, where the game has one).
local function Head(parent, width, group, onFold, onAll)
	-- (Its caret hangs left of the rows, as every fold's does: the name lines up with them.)
	local b = UI.FoldHead(parent, width + UI.FoldHang(), group.title, function() onFold() end, { tall = PAGE.CAPTION })
	b.items = {}
	b.all = Quiet(b, "Turn all on", 104, onAll)
	b:SetTool(b.all)
	-- Its rows, a mark each, the last at its right end.
	function b:Set(items)
		self.items = items
		for i, item in ipairs(items) do
			local t = self:Mark(i)
			if t.key ~= item.key then
				t.key, t.lit = item.key, nil
				if item.game then
					Theme.Plain(t)
					Shy.Hover.Glyph(t, item.game.glyph)
					Theme.Tint(t, Theme.icon)
				else
					local part = item.part
					Theme.Icon(t, (part.addon and part.addon.mark) or ("Interface\\AddOns\\" .. part.name .. "\\Media\\" .. part.name .. "Mark"))
				end
			end
		end
		for i = #items + 1, #self.marks do self.marks[i].key = nil end
		self:Lay(self.open, nil, #items)
	end
	-- on(item): whether its mark is lit. open: its rows stand under it. full: all of it is on.
	function b:Tell(on, open, full)
		local n = 0
		for i, item in ipairs(self.items) do
			local lit = on(item) and true or false
			if lit then n = n + 1 end
			self:Light(i, lit)
		end
		local said = ("%d of %d on"):format(n, #self.items)
		local new = Fresh(self.items)
		if new > 0 then said = said .. NEW.count:format(new) end
		self:Lay(open, said)
		if self.full ~= full then
			self.full = full
			self.all.text:SetText(full and "Turn all off" or "Turn all on")
		end
		return n
	end
	return b
end

-- The page: who you are playing, the three starts, where you stand in a line, then a line a group (Shy.CATEGORIES)
-- with its rows under it while it is open, a part's extras under its row while it's on. Laid out again when the rows,
-- what is open or what opens under a row change.
-- bare: the window's Home, for a character set up already: each row kept as it is picked, a start tried in the walk
-- (`pending`), and the room told when it grows. Its rows are laid from the top: those in sight (the room's height) as
-- it shows, the rest a few a frame in the window's spare frames. A row, a group's line and what opens under a row are
-- kept and laid again, never made twice.
local function Page(parent, width, plan, bare)
	local f = CreateFrame("Frame", nil, parent)
	f:SetWidth(width)
	f.rows, f.opens, f.starts, f.alls, f.pool = {}, {}, {}, {}, {}
	f.captions, f.unders = {}, {}
	local share = Shy.Share ~= nil and Shy.Share.Window ~= nil
	local sight = bare and parent:GetHeight() or nil
	local laid
	local Changed, Act

	-- Who you are playing. Set up, Edit Mode at its right end.
	f.band = Shy.Hub.Band(f, width)
	f.band:SetPoint("TOPLEFT")
	if bare and Shy.HUD and Shy.HUD.LayoutButton then
		f.arrange = Shy.HUD.LayoutButton(f.band, 130)
		f.arrange:SetHeight(30)
		f.arrange:SetPoint("RIGHT", -16, 0)
		f.arrange:SetPrimary(true)
		Help(f.arrange, "Edit Mode", "Move the game's pieces and the addons' in one editor. Click a piece for its settings.")
		f.band:EndAt(f.arrange)
	end
	local head = Shy.Hub.HOME.BANNER + PAGE.BAND
	f.ask = UI.Text(f, ("How much %s do you want?"):format(Shy.Brand.FAMILY), UI.TYPE.lead, true, C.head)
	UI.HeadInk(f.ask, "lead")
	f.ask:SetPoint("TOPLEFT", 0, -head)
	head = head + PAGE.ASK
	local tiles = head
	-- (A narrow page: the starts one under the other, each its words whole beside its picture.)
	local stacked = width < PAGE.NARROW
	head = head + (stacked and #STARTS * (PAGE.STACKED + PAGE.GAP) - PAGE.GAP or PAGE.START)
	-- Where you stand, in a line: the start and how many are on. At its right end, the quiet ways to all of it at once.
	f.mix = UI.Text(f, "", UI.TYPE.note, false, C.dim)
	f.mix:SetPoint("LEFT", f, "TOPLEFT", 0, -(head + PAGE.STATE / 2))
	f.mix:SetWordWrap(false)
	f.off = Quiet(f, "Turn everything off", 150, function() Act("game") end)
	f.off:SetPoint("RIGHT", f, "TOPRIGHT", 0, -(head + PAGE.STATE / 2))
	-- A friend's setup is another way to start. A code goes into a profile of its own, so the walk ends first: what
	-- you picked here goes back, as closing does. (Set up, the page's last line shares yours and takes theirs.)
	if share and not bare then
		f.code = Quiet(f, "Have a code from a friend?", 190, function()
			if InCombatLockdown() then return Shy.core:Print("you can take a code once the fight is over.") end
			Shy.Setup.Close()
			Shy.Share.Window.Open("code")
		end)
		f.code:SetPoint("RIGHT", f.off, "LEFT", -PAGE.GAP, 0)
	end
	head = head + PAGE.STATE

	-- Each group's rows: its game pieces first (what you see in a fight), then its parts.
	local function Items(group)
		local out = {}
		for _, game in ipairs(GAMES) do
			if game.group == group and Offered(game) then out[#out + 1] = { key = game.key, game = game } end
		end
		for _, part in ipairs(Shown()) do
			if part.group == group then out[#out + 1] = { key = part.name, part = part } end
		end
		return out
	end

	-- (Laid for which rows there are, their choices, what each opens, and which groups stand open.)
	local function Signature()
		local words = {}
		for _, group in ipairs(Shy.CATEGORIES) do
			words[#words + 1] = folds[group.key] and "+" or "-"
			for _, item in ipairs(Items(group.key)) do
				local pieces = item.part and Opens(item.part, plan)
				words[#words + 1] = item.key .. #Choices(item) .. (pieces and #pieces or "")
			end
		end
		return table.concat(words, " ")
	end

	local Lay
	function Changed()
		Stale()
		f:Refresh()
		if Shy.Setup and Shy.Setup.Grew then Shy.Setup.Grew() end
		if bare then Shy.Hub.Grew() end
	end

	-- All of it at once: a start by its key ("game": every part of ours off, the game's own pieces as they are). A
	-- character set up tries it in the walk, where one press puts it back: asked for from here, done on that page.
	function Act(key)
		if Fighting() then return end
		if bare then
			pending = key
			Shy.Setup.Again()
			-- (Not up after all: the start is let go, not done whenever a walk next opens.)
			if not Shy.Setup.Holding() then pending = nil end
			return
		end
		for _, start in ipairs(STARTS) do
			if start.key == key then Begin(start, plan) end
		end
		Changed()
	end

	-- The starts: three tiles across. Recommended and Everything set every row. Choose your own sets none: it opens
	-- the list, and what you pick there is your own mix. One under the mouse shows on the groups' marks what it holds.
	local each = stacked and width or (width - (#STARTS - 1) * PAGE.GAP) / #STARTS
	for i, start in ipairs(STARTS) do
		local tile = Shy.Setup.Tile(f, each, nil, start.title, function()
			if not start.own then return Act(start.key) end
			own = true
			-- (Your own from here: Home keeps it at once, as it does a row, and the walk with the rest.)
			if not bare then Claim(start, plan) elseif Shy.Setup.Done() then Shy.Setup.Chose(start.key) end
			for _, group in ipairs(Shy.CATEGORIES) do folds[group.key] = true end
			Changed()
		end, stacked and PAGE.STACKED or PAGE.START)
		Shy.Hover.Glyph(tile.glyph, start.glyph)
		tile.say:SetText(start.say)
		tile.say:SetMaxLines(3)
		tile:SetPoint("TOPLEFT", stacked and 0 or (i - 1) * (each + PAGE.GAP), -tiles - (stacked and (i - 1) * (PAGE.STACKED + PAGE.GAP) or 0))
		tile.start = start
		tile:HookScript("OnEnter", function()
			f.peek = start
			f:Glance()
		end)
		tile:HookScript("OnLeave", function()
			if f.peek ~= start then return end
			f.peek = nil
			f:Glance()
		end)
		f.starts[i] = tile
		if bare then Shy.HubTurn() end
	end
	-- (Gamepad: the pad starts on the start that is lit.)
	UI.PadFirst(f, function() return f.lit end)

	-- Set up, the page's last line: your setup as a code for a friend, and the way back to the game's own UI. At its
	-- right end, whether the addons' data was made for this game (Client.lua): quiet when it was.
	if bare then
		f.foot = CreateFrame("Frame", nil, f)
		f.foot:SetSize(width, PAGE.LINK)
		local rule = f.foot:CreateTexture(nil, "ARTWORK")
		Theme.Paint(rule, C.border, UI.RULE.faint)
		rule:SetHeight(1)
		rule:SetPoint("TOPLEFT", 0, PAGE.GAP)
		rule:SetPoint("TOPRIGHT", 0, PAGE.GAP)
		local last
		if share then
			f.share = Quiet(f.foot, "Share your setup", 140, function() Shy.Share.Window.Open() end)
			f.share:SetPoint("LEFT")
			Help(f.share, "Share your setup", "Copy your setup as a code for a friend, or take a friend's code in.")
			last = f.share
		end
		if Shy.Leave and Shy.Leave.Open then
			f.leave = Quiet(f.foot, "Back to the game's UI", 170, function()
				Shy.Hub.Close()
				Shy.Leave.Open()
			end)
			if last then f.leave:SetPoint("LEFT", last, "RIGHT", PAGE.GAP, 0) else f.leave:SetPoint("LEFT") end
			Help(f.leave, "Back to the game's UI", "Shows what gets put back, then turns everything of ours off for this character.")
		end
		f.data = UI.Text(f.foot, "", UI.TYPE.note, false, C.dim)
		f.data:SetPoint("RIGHT")
		Shy.Hub.dataLine = f.data
		Shy.HubTurn()
	end

	-- A group at once: every row to its last choice (ours, or on), or, once all are there, to its first (the game's, or off).
	local function All(line)
		if Fighting() then return end
		own = true
		for _, item in ipairs(line.items) do
			local at = line.full and 1 or #Choices(item)
			if Choice(item, plan) ~= at then
				Bring.Picked(item)
				Pick(item, at, plan)
			end
		end
		Changed()
	end
	-- A group's line told what stands: each mark, its count, and whether all of it is on. With a start under the
	-- mouse (f.peek), what that start would turn on.
	local function On(item)
		if f.peek then return Would(item, f.peek, f.peeked, plan) end
		return Lit(item, Choice(item, plan))
	end
	local function Tell(key, line)
		local full = true
		for _, item in ipairs(line.items) do
			if Choice(item, plan) ~= #Choices(item) then full = false end
		end
		line:Tell(On, folds[key] == true, full)
	end
	function f:Glance()
		self.peeked = self.peek and Start(self.peek) or nil
		for key, line in pairs(self.captions) do
			if line.listed then Tell(key, line) end
		end
	end
	-- A group opened or shut, here and on every page that lists it.
	function f:Fold(key, open)
		if open == nil then open = not folds[key] end
		folds[key] = open and true or nil
		read.stamp = read.stamp + 1
		self.opening = open and key or nil
		self:Refresh()
		self.opening = nil
		if Shy.Setup and Shy.Setup.Grew then Shy.Setup.Grew() end
		if bare then Shy.Hub.Grew() end
	end

	-- What is laid, in order: a group's line, its rows while it stands open, the room under them. `upto`: the next to
	-- lay; `y`: where.
	-- (laying: Lay's own pass, which the page's Refresh follows; a kept row laid in a later turn is read then.)
	local queue, upto, y, laying = {}, 1, 0, false
	local spined, spinedAt, spinedKey   -- the open group being laid, where its rows start, its key
	local function Queue()
		wipe(queue)
		for _, group in ipairs(Shy.CATEGORIES) do
			local items = Items(group.key)
			if #items > 0 then
				Unfold(group.key, items)
				queue[#queue + 1] = { group = group, items = items }
				if folds[group.key] then
					for _, item in ipairs(items) do queue[#queue + 1] = { item = item } end
					queue[#queue + 1] = { gap = true }
				end
			end
		end
	end
	-- (What opens under a row, kept for the same extras.)
	local function UnderKey(part, pieces)
		local key = part.name
		for _, piece in ipairs(pieces) do key = key .. " " .. tostring(piece) end
		return key
	end
	-- One laid. False, laying nothing, where it would make something and `may` is false.
	local function One(e, may)
		if e.gap then
			-- (An open group ends here: its spine runs down beside its rows to this point.)
			if spined then spined:Spine(y - spinedAt) end
			spined = nil
			y = y + PAGE.BREAK
			return true
		end
		if e.group then
			local key = e.group.key
			local line = f.captions[key]
			if not line and not may then return false end
			if not line then
				line = Head(f, width, e.group, function() f:Fold(key) end, function() All(f.captions[key]) end)
				f.captions[key], f.alls[key] = line, line.all
			end
			line:Set(e.items)
			line:ClearAllPoints()
			line:SetPoint("TOPLEFT", -UI.FoldHang(), -y)
			line:Show()
			line.listed = true
			if not laying then Tell(key, line) end
			y = y + PAGE.CAPTION
			line:Spine(0)
			spined, spinedAt, spinedKey = line, y, key
			return true
		end
		local item = e.item
		-- (A row an item, and anew when its choices change: ours for it came or went.)
		local key = item.key .. #Choices(item)
		local row = f.pool[key]
		local pieces = item.part and Opens(item.part, plan)
		local under = pieces and UnderKey(item.part, pieces)
		local open = under and f.unders[under]
		if not may and (not row or (pieces and not open)) then return false end
		if not row then
			row = Row(f, width, item, plan, Changed)
			f.pool[key] = row
		elseif not laying then
			row:Refresh()
		end
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -y)
		row:Show()
		-- (A group just clicked open: its rows come in gently, as every fold's do.)
		if f.opening and f.opening == spinedKey then UI.FadeIn(row, UI.FOLD_HEAD.fade) end
		f.rows[#f.rows + 1] = row
		y = y + ROW.h
		if pieces then
			if not open then
				open = Open(f, width - 28, item.part, plan, pieces, Changed)
				f.unders[under] = open
			elseif not laying then
				open:Refresh()
			end
			open:ClearAllPoints()
			open:SetPoint("TOPLEFT", 28, -(y + 4))
			open:Show()
			f.opens[#f.opens + 1] = open
			y = y + open:GetHeight() + 8
		end
		return true
	end
	-- Laid on from where it stopped: what is kept, and what is new until `stop` (debugprofilestop) passes; with
	-- `seen`, all that stands in sight whatever the time. No stop: all of it. True once it is all laid.
	-- cut: laid by the room's own build, which may end its turn between two rows (Shy.HubTurn).
	local function Step(stop, seen, cut)
		while upto <= #queue do
			if cut then Shy.HubTurn() end
			local may = not stop or (seen and y < sight) or debugprofilestop() < stop
			if not One(queue[upto], may) then break end
			upto = upto + 1
		end
		local tall = math.max(1, y)
		-- (The page's last line stands under all of it, wherever that has come to.)
		if f.foot then
			if f.foot.at ~= y then
				f.foot.at = y
				f.foot:SetPoint("TOPLEFT", 0, -(y + PAGE.FOOT))
			end
			tall = y + PAGE.FOOT + PAGE.LINK
		end
		if math.abs(f:GetHeight() - tall) > 0.5 then f:SetHeight(tall) end
		if upto <= #queue then return false end
		-- (Laid whole in a later turn: the window measures the room again.)
		if bare and not f.whole and not laying then Shy.Hub.Grew() end
		f.whole = true
		return true
	end
	-- The rest in the /shy window's spare frames, a few a frame: first in line while the room shows.
	local function Warm(deadline) return Step(deadline) end
	-- (In sight as it first shows, if the turns haven't laid it yet.)
	local function InSight()
		if upto > #queue then return end
		Step(debugprofilestop(), true)
		if upto <= #queue then Shy.HubWarm(Warm, true) end
	end

	-- cut: the page's own first laying, in the room's build (Step).
	Lay = function(cut)
		laid = Signature()
		for _, line in pairs(f.captions) do
			line:Hide()
			line.listed = nil
		end
		for _, open in pairs(f.unders) do open:Hide() end
		for _, row in pairs(f.pool) do row:Hide() end
		f.rows, f.opens = {}, {}
		Queue()
		upto, y, f.whole = 1, head, false
		laying = true
		-- (In sight: what can be seen at once. Out of sight, made ahead: only what is kept; the rest in turns.)
		local seen = f:IsVisible()
		if sight then Step(debugprofilestop(), seen, cut) else Step(nil, nil, cut) end
		laying = false
		if upto > #queue then return end
		if seen then return Shy.HubWarm(Warm, true) end
		Shy.WhenSeen(f, f, InSight)
		Shy.HubWarm(Warm, false, bare and "home" or nil)
	end

	function f:Refresh()
		-- (A start picked on a set-up character's Home, tried here: Act, with `pending` let go first.)
		if pending and not bare then
			local key = pending
			pending = nil
			return Act(key)
		end
		Forget()   -- (the game's list read once for the whole page)
		self.readAt = read.stamp
		if Signature() ~= laid then Lay() end
		for _, row in ipairs(self.rows) do row:Refresh() end
		for _, open in ipairs(self.opens) do open:Refresh() end
		self:Glance()
		-- (None of the starts as it stands: your own.)
		local at = Which(plan.features)
		for _, tile in ipairs(self.starts) do
			local lit = (at or STARTS[1]) == tile.start
			tile:Paint(lit)
			if lit then self.lit = tile end
		end
		local n = 0
		for _, group in ipairs(Shy.CATEGORIES) do
			for _, item in ipairs(Items(group.key)) do
				if Lit(item, Choice(item, plan)) then n = n + 1 end
			end
		end
		local mix = at and not at.own and ("%s: %d on"):format(at.title, n)
			or n == 0 and "Nothing of ours is on."
			or ("Your own mix: %d on"):format(n)
		if self.mixed ~= mix then
			self.mixed = mix
			self.mix:SetText(mix)
		end
		local any = #Named(plan.features) > 0
		if self.anyOn ~= any then
			self.anyOn = any
			self.off:SetShown(any)
		end
		if self.band.Tell then self.band:Tell(not bare) end
		if self.data then
			local words, color
			if Shy.DataCheck then words, color = Shy.DataCheck.Words() end
			self.data:SetText(words or "")
			UI.Ink(self.data, color or C.dim)
		end
	end
	Lay(bare)
	f:Refresh()
	return f
end

if not (Shy.Setup and Shy.Setup.Step) then return end

-- Outside a walk there is no plan: the rows read what stands. `live` holds it as a plan does (each part on or off,
-- each extra as it is), read again when a part came or went. `now` is the plan of whoever asks: the walk's while one
-- is open, else that.
local live = { features = {}, pieces = {} }
function Stale()
	live.fresh, live.tally = nil, nil
	read.stamp = read.stamp + 1
	Forget()
	if Shy.HubBriefStale then Shy.HubBriefStale("home") end
end
-- (What a row shows may change with no part coming or going: a game option (a game piece's switches), a setting (a
-- part's extras, its look), the theme. Read again then; how many are on stays.)
do
	local function Reread()
		live.fresh = nil
		read.stamp = read.stamp + 1
	end
	local options = CreateFrame("Frame")
	options:RegisterEvent("CVAR_UPDATE")
	options:SetScript("OnEvent", Reread)
	Shy:On("SHY_SETTING", Reread)
	local function Inked()
		read.ink = read.ink + 1
		Reread()
	end
	Shy:On("SHY_THEME", Inked)
	Shy:On("SHY_FONT", Inked)
end
local function Live()
	if live.fresh then return live end
	live.fresh = true
	wipe(live.features)
	for _, part in ipairs(List()) do live.features[part.name] = part.always or part.on end
	for _, step in ipairs(Shy.Setup.Steps()) do
		if step.id == "pieces" and step.Plan then step.Plan(live) end
	end
	return live
end
local function Walk()
	local S = Shy.Setup
	return S.IsOpen() and S.Current() or nil
end
local now = setmetatable({}, {
	__index = function(_, key) return (Walk() or Live())[key] end,
	__newindex = function(_, key, value) (Walk() or Live())[key] = value end,
})
Shy:On("SHY_JOINED", Stale)
Shy:On("SHY_SLEPT", Stale)

-- A row for whoever shows one elsewhere: the same row, picked the same way.
local function Item(key)
	for _, game in ipairs(GAMES) do
		if game.key == key then return Offered(game) and { key = key, game = game } or nil end
	end
	local part = Find(key)
	if part and not part.always then return { key = key, part = part } end
end
Shy.Parts = { H = ROW.h }
function Shy.Parts.Keys()
	local out = {}
	for _, group in ipairs(Shy.CATEGORIES) do
		for _, game in ipairs(GAMES) do
			-- (A piece is a setting, found as one: not told twice.)
			if game.group == group.key and Offered(game) and not game.piece then
				out[#out + 1] = { key = game.key, title = game.title, words = table.concat(game.says, " ") }
			end
		end
		for _, part in ipairs(Shown()) do
			if part.group == group.key then
				local special = SPECIAL[part.name]
				out[#out + 1] = { key = part.name, title = special and special.title or part.title,
					words = part.title .. " " .. part.words .. (special and (" " .. table.concat(special.says, " ")) or "") }
			end
		end
	end
	return out
end
function Shy.Parts.Has(key) return Item(key) ~= nil end
-- A part turned on or off from elsewhere, as its row's pick does: in a walk through the walk's plan. False when it
-- can't be (no such part, or a fight).
function Shy.Parts.Turn(key, on)
	local item = Item(key)
	if not (item and item.part) or Fighting() then return false end
	own = true
	Bring.Picked(item)
	Pick(item, on and 2 or 1, now)
	Stale()
	Shy.Settings.Refresh()
	return true
end
function Shy.Parts.Row(parent, width, key)
	local item = Item(key)
	if not item then return nil end
	return Row(parent, width, item, now, function()
		Stale()
		Shy.Settings.Refresh()
	end)
end

-- The window's Home, for a character set up: the page itself, each row kept as it is picked.
Shy.HubSection("home", function(page, top)
	local f = Page(page, page.width, now, true)
	Shy.HubPlace(page, f, top)
	if Shy.HubSized then Shy.HubSized(f) end
	-- (Read again only once something it shows may have changed: Stale. Who you are playing, each time: a level
	-- gained or the profile changed since.)
	return f, function()
		if f.readAt ~= read.stamp then f:Refresh() else f.band:Tell(false) end
	end
end)
-- (Made while the window is open, its rows a few a turn: it comes up at once.)
if Shy.HubAhead then Shy.HubAhead("home") end

-- Where you stand, under Home's name on the rail: the start you are on, else how many of ours are on.
local function Standing(plan)
	local start = Which(plan.features)
	if start and not start.own then return start.title end
	local n = #Named(plan.features)
	return n == 0 and "Nothing of ours on" or (n .. " on")
end
-- (Asked again once stale (Stale), as a part loads, comes or goes.)
Shy.HubBrief("home", function()
	if Walk() then return nil end
	if not live.tally then
		live.tally = true
		live.said = Standing(Live())
	end
	return live.said
end, true)
Shy:On("SHY_ADDON_LOADED", function() Stale() end)

-- (The window closed: where each row stands when it next opens is its "As it was". A walk keeps its own.)
Shy:On("SHY_HUB_CLOSED", function()
	if not Shy.Setup.IsOpen() then first, own, chosen = nil, nil, nil end
	Stale()
end)

-- Home's page in setup's walk, the walk's first: the same page, nothing kept until the foot's button. (bare: it
-- draws its own top, the band and the question.)
Shy.Setup.Step({
	id = "features", order = 2, title = "Home", glyph = "home", guided = true, bare = true,
	brief = Standing,
	-- (One always there comes in as setup opens if it isn't yet: the console, our action bars.)
	Plan = function(plan)
		plan.features = {}
		for _, part in ipairs(List()) do
			if part.always and not part.on and not Shy.Bare() then Put(part.name, true) end
			plan.features[part.name] = part.always or part.on
		end
		-- (A first setup starts where its start stands, the game settings it brings with it: the one picked, or your own.
		-- Set up already: yours since are left alone, and no start is picked until you pick one.)
		extras, plan.start = nil, nil
		for _, key in ipairs(Shy.Setup.BROUGHT) do
			if plan.claimed then plan.claimed[key] = nil end
		end
		if not Shy.Setup.Done() then Claim(Which(plan.features) or chosen or STARTS[1], plan) end
	end,
	Build = function(parent, width, plan) return Page(parent, width, plan) end,
	Lines = function(plan)
		local names = Named(plan.features)
		local lines = {}
		if #names == 0 then
			lines[1] = { text = "Nothing of ours on yet", sub = "The game as it is. Turn any of it on later at Home." }
		else
			lines[1] = { text = "On: " .. table.concat(names, ", "):lower() }
		end
		-- (The game's own pieces: each one's choice.)
		local said = {}
		for _, game in ipairs(GAMES) do
			if Offered(game) then
				local item = { game = game }
				-- (A name keeps its capital: Forever, the family's.)
				local word = Choices(item)[Choice(item, plan)]
				if word ~= "Forever" and word ~= Shy.Brand.FAMILY then word = word:lower() end
				said[#said + 1] = game.title .. ": " .. word
			end
		end
		if #said > 0 then lines[#lines + 1] = { text = table.concat(said, ", ") } end
		return lines
	end,
	-- (Each went on or off as it was ticked: Finish keeps it, with the reload one turned off waits for.)
	owes = function(plan)
		for _, part in ipairs(List()) do
			if part.loaded and not part.asleep and plan.features[part.name] == false then return true end
		end
		return false
	end,
	-- (Set up already: another start picked, or a pick that stands in a setting and not in the plan.)
	stirred = function(plan)
		if not (first and Shy.Setup.Done()) then return false end
		return (plan.start ~= nil and plan.start ~= Shy.Setup.Preset()) or Bring.Differ(first, Raw())
	end,
	whole = true,
	Run = function(plan)
		first, own, chosen = nil, nil, nil   -- (kept: the next setup takes what stands then)
		Bring.Tell(plan)
		-- (What the starts set is the profile's. A first Finish goes to a profile of its own, and it follows as it
		-- stands now. A profile you join keeps its own, but for the row of the core's.)
		local act = plan.profile and Shy.Setup.Act(plan) or "stay"
		if act ~= "stay" then
			local rows = {}
			for _, entry in ipairs(BRINGS) do
				if not entry.account and (act == "fresh" or entry.row == "alerts") then rows[entry.id] = Bring.Now(entry) end
			end
			if next(rows) ~= nil then Shy.Setup.Wait("features", rows) end
		end
		return Wear(plan.features)
	end,
	-- (An older setup kept the alerts alone, by their row.)
	Later = function(rows)
		if rows.alerts ~= nil and rows["Core.alerts"] == nil then rows["Core.alerts"] = rows.alerts end
		Shy.Settings.Batch(function() Bring.Restore(rows) end)
	end,
	Wear = function(plan) Wear(plan.features) end,
	Worn = function()
		local kept = {}
		for _, part in ipairs(List()) do kept[part.name] = part.on end
		-- (Everything as it stood before setup put anything on this time, taken anew: closing without Finish puts it back,
		-- the parts Set it up brought in with the rest.)
		kept.fight = Afresh()
		-- (One always there stays. A first setup closed without Finish puts back one that can leave at once: our bars.)
		local trying = not Shy.Setup.Done()
		for _, part in ipairs(List()) do
			local stays = part.always and not (trying and part.live)
			if not stays and kept.fight.parts[part.name] ~= nil then kept[part.name] = kept.fight.parts[part.name] end
		end
		local off = Shy.Setup.Record().off
		kept.off = off and Shy.CopyTable(off) or nil
		return kept
	end,
	-- (One brought in can't leave until a reload: the reload is asked for. moving: Finish switched profile. What is
	-- on is the character's, not the profile's: it stays as picked.)
	-- (What the starts set is: the profile left gets its own back.)
	PutBack = function(kept, moving)
		if moving then return Bring.Restore(kept.fight.brings, true) end
		Restore(kept.fight)
		first, own, chosen, extras = nil, nil, nil, nil
		Bring.LetGo()
		if Wear(kept) then Shy.Reload("A quick reload puts the rest of your game back.", true) end
		-- (What you had switched off by hand: a start picked forgets it, and putting that back remembers.)
		Shy.Setup.Record().off = kept.off
	end,
})

-- The parts the recommended start holds (X-Shy-Default), brought in as a character starts setup: on by default,
-- yours to turn off on this page.
function Shy.Setup.Defaults()
	before, own, chosen = Raw(), nil, STARTS[2]   -- (what stood before Set it up: "As it was", and what closing without Finish puts back)
	local picks = Start(STARTS[2])
	for name, on in pairs(picks) do
		if on then
			Put(name, true)
			Switched(name)
		end
	end
	Bring.Fill(before)
	Look(STARTS[2], nil)
	Quests(STARTS[2], nil)
	SPECIAL.ShySkin.Set(STARTS[2].look)
	Bring.Start(STARTS[2])
	-- (What you see in a fight is left as you have it: it changes only as you pick on the page, or a start there.)
end

-- Parts on the family's change card (Shy.Changes), each with what it does.
-- Off and waiting for you (Shy.NewParts): new to you and left off by your start.
-- Ticked to begin with: "Turn on" brings in the ticked ones and the rest stay off; "Not now" leaves them all off.
-- Either way they're answered, and never asked about again. One alone is the card's question, with no box.
-- Switched on for you by your start (Shy.Added): shown once, ticked. An unticked one goes off and stays off.
local OFFER = { title = "New in Shy", yes = "Turn on", keep = "Not now",
	one = "%s is new. It's off for you for now.",
	many = "These are new, and off for you for now. Untick any you'd rather skip.",
	added = "On for you now", untick = "Untick any you don't want." }
-- A part's line on the card: what it does, as a sentence.
local function Does(part)
	local words = part.words or ""
	if words == "" then return nil end
	return words:find("[%.!?]$") and words or (words .. ".")
end
-- (Where the family has no change card, Home marks them alone.)
if Shy.Changes then Shy.Changes.Add({
	id = "parts", order = 20, title = OFFER.title, yes = OFFER.yes, keep = OFFER.keep,
	words = function(rows)
		return #rows > 1 and OFFER.many or nil
	end,
	rows = function()
		if not Shy.NewParts then return nil end
		local rows = {}
		for _, name in ipairs(Shy.NewParts()) do
			local part = Find(name)
			if part then rows[#rows + 1] = { id = name, title = part.title, label = part.title, words = Does(part) } end
		end
		if #rows == 0 then return nil end
		if #rows == 1 then
			local row = rows[1]
			row.main, row.says, row.label = true, OFFER.one:format(row.title), OFFER.yes .. " " .. row.title
		end
		return rows
	end,
	apply = function(chosen, rows)
		for _, row in ipairs(rows) do
			if chosen[row.id] then Put(row.id, true) else Shy.Unnew(row.id) end
		end
		return true
	end,
	skip = function(rows)
		for _, row in ipairs(rows) do Shy.Unnew(row.id) end
	end,
}) end
if Shy.Changes then Shy.Changes.Add({
	id = "added", order = 5, title = OFFER.added, tells = true,
	words = function() return OFFER.untick end,
	rows = function()
		local rows = {}
		for i, name in ipairs(Shy.Added()) do
			local part = Find(name)
			rows[i] = { id = name, label = part and part.title or name, words = part and Does(part),
				icon = part and part.addon and part.addon.mark or ("Interface\\AddOns\\" .. name .. "\\Media\\" .. name .. "Mark") }
		end
		return #rows > 0 and rows or nil
	end,
	apply = function(chosen, rows)
		for _, row in ipairs(rows) do
			if not chosen[row.id] then
				Put(row.id, false)
				Shy.Refuse(row.id)
			end
		end
		Shy.Unadd()
		return true
	end,
	skip = function() Shy.Unadd() end,
}) end
