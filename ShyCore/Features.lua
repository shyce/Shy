-- The Home page: turns the Shy addons on and off. It's the first room of the /shy window, and the first page of setup.
--
-- Words used here:
--   part        a Shy addon, as an entry of Shy.Features()
--   start       one of the three tiles at the top: "Choose your own", "Recommended" (parts with X-Shy-Default) and
--               "Everything". The last two set every row. "Choose your own" only opens the list
--   group       a heading that folds (Shy.CATEGORIES), with a row for each of its parts
--   game piece  a row for something that isn't a part: the game's cooldown manager, its damage meter, or spell alerts
--   choice      a number: which button of a row is picked. 1 is always "off" or "the game's"
--   extras      a part's optional settings, shown under its row while it's on (Pieces.Of)
--   plan        setup's picks. Outside setup, `now` takes its place
--
-- Turning a part on works at once (Shy.Bring). Turning it off does too for most (Shy.Drop). The others say they need
-- a reload. Parts with X-Shy-Always have no row.
--
-- In setup, nothing is saved until the finish button, and closing undoes it all. After setup, the page saves each pick
-- at once, and "As it was" marks the choice from when the window opened. A start changes a lot, so there it opens setup
-- (Shy.Setup.Again), where it can be saved or put back.
--
--   Shy.Parts.Keys()                    all rows: { { key, title, words }, ... }
--   Shy.Parts.Has(key)                  whether that row exists now
--   Shy.Parts.Row(parent, width, key)   makes the row, for the search and other places. nil if it doesn't exist
--   Shy.Parts.Turn(key, on)             turns a part on or off, like its row does. false if it can't
--   Shy.Parts.H                         a row's height
--   Shy.Setup.Defaults()                turns on "Recommended" before a first setup opens
local Shy = Shy
local UI = Shy.UI
local C = UI.colors
local Theme = Shy.Theme

-- Sizes. NARROW: below this page width the starts are stacked, each STACKED high.
--   GAP, BREAK, BAND, FOOT   space between starts, below an open group, below the character band, above the last line
--   CAPTION, START, ASK, STATE, LINK   heights of a group's heading, a start, the question, the "n on" line and a small
--                            button
--   OPEN, HEAD               padding around a part's extras, and the height of their heading
local PAGE = { NARROW = 600, STACKED = 58, GAP = 8, CAPTION = 30, BREAK = 10, START = 74, OPEN = 12, HEAD = 22,
	BAND = 20, ASK = 28, STATE = 34, FOOT = 18, LINK = 22 }
local GONE = "Off after you reload"

-- The starts. What they set besides the parts is in BRINGS.
--   pick(part)   whether it turns that part on
--   own          "Choose your own": it sets nothing
--   native       applies the preset that looks like the game (Look)
--   game         turns on the game settings in S.BROUGHT (Claim)
--   look         the choice for windows and bars, see SPECIAL.ShySkin
--   quests       the quest window's style: "zone" or "guide". nil: leave it
--   everything   also turns on each part's extras (Redesign)
local STARTS = {
	{ key = "game", glyph = "options", title = "Choose your own", say = "Open the list and turn on only what you want.",
		own = true, pick = function() return false end },
	{ key = "default", glyph = "star", title = "Recommended", say = "The game restyled, quests, directions, rare alerts, DoTs, HoTs and more.",
		pick = function(part) return part.default end, native = true, game = true, look = 2 },
	{ key = "all", glyph = "up", title = "Everything", say = "Everything on, with the leveling guide.",
		pick = function() return true end, quests = "guide", everything = true, game = true, look = 3 },
}

-- Marks the game settings that a start turns on (S.BROUGHT). Finish applies those in plan.claimed even if the Game page
-- has them off. plan.start is saved with the character, so Bring.Login knows which later additions it should get.
local function Claim(start, plan)
	if not plan then return end
	plan.claimed = plan.claimed or {}
	plan.start = start.key
	for _, key in ipairs(Shy.Setup.BROUGHT) do plan.claimed[key] = start.game and true or nil end
end

-- Applies the preset that looks like the game (Theme.STARTER), and updates the Theme page's plan so Finish keeps it.
local function Look(start, plan)
	if not (start.native and Shy.Theme and Shy.Theme.SetPreset) then return end
	Shy.Theme.SetPreset(Shy.Theme.STARTER)
	-- With this preset ShySkin keeps the game's art. The start's `look` decides whether its windows are changed.
	if plan and plan.skin then plan.skin.look = Shy.Theme.GAME_LOOK end
	local chooser = Shy.Chooser
	if plan and plan.theme and chooser and chooser.Snapshot then plan.theme = chooser.Snapshot() end
end

-- Shows the quest window in the start's style, or by zone if there's no guide for the character. Also updates the plan
-- of the Play page.
local function Quests(start, plan)
	local quest = Shy.addons.Quest
	if not start.quests then return end
	-- ShyQuest isn't loaded: it applies the pending pick when it logs in.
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

-- What Quests gets for a part that's turned on by itself.
local OWN = { ShyQuest = { quests = "guide" } }

-- Parts that also have an on/off setting. It's turned on together with the part.
local SWITCHED = { ShyBars = { "Bars", "on" } }
local function Switched(name)
	local s = SWITCHED[name]
	if s and Shy.Settings.Entry(s[1], s[2]) and Shy.Settings.Value(s[1], s[2]) ~= true then Shy.Settings.Change(s[1], s[2], true) end
end

-- Shy.Features(), cached until Forget. It's slow, and every row needs it.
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

-- The game pieces. The first two have three choices: off, the game's, and ours. Ours is several switches together: the
-- game's settings, ShySkin's look on them, and what ShyDock does.
--   games         keys of setup's GAME list. The first one decides whether it's on
--   looks         ShySkin modules
--   swing         ours includes our cooldown manager (Console.Plate) and our swing timer (Console.OwnSwing)
--   place         ours includes placing the meter opposite chat (Console.PlaceMeter)
--   says          the row's text for each choice
--   piece         it's a setting instead, off or on, that belongs to setup's extras (Pieces.lua)
local Find, Put, Stale   -- defined below
local GAMES = {
	{ key = "cooldowns", title = "Cooldowns", glyph = "clock", group = "fight", games = { "cooldowns", "swingTimer" },
		looks = { "cooldowns" }, swing = true,
		says = { "Nothing shows. Forever's cooldown manager and swing timer stay off.",
			"Forever's cooldown manager and swing timer, unchanged.",
			"Our cooldown manager under your character: your cooldowns, health and power, cast bar and swing timer." } },
	{ key = "meter", title = "Damage meter", glyph = "up", group = "fight", games = { "damageMeter" }, looks = { "meter" },
		place = true,
		says = { "No meter.", "Forever's meter, where it puts it.", "Your theme on the meter, beside chat at chat's size." } },
	-- `under` keeps it off the "Add more" page.
	{ key = "alerts", title = "Spell alerts", glyph = "star", group = "fight", games = {}, looks = {},
		piece = { id = "Core.alerts", core = true, under = "fight", addon = "Core", key = "alerts", title = "Spell alerts",
			say = "A light when a spell is ready.",
			shown = function() return Shy.Settings.Entry("Core", "alerts") ~= nil end },
		says = { "Nothing tells you a spell is ready.",
			"Your cooldowns light up when they're ready. Pick which and how under Play." } },
}
local CHOICES = { "Off", "Forever", Shy.Brand.FAMILY }
local PLAIN = { "Off", "On" }
if Shy.Pieces then
	for _, game in ipairs(GAMES) do
		if game.piece then Shy.Pieces.Add(game.piece) end
	end
end
-- Parts with three choices. The part is on for the second and third.
--   Now()         the current choice, or nil if the part isn't loaded
--   Set(choice)   applies it. If the part isn't loaded, it does so when it logs in (Shy.Pend)
--   keeps         choice 1 leaves the part on too, so ShySkin keeps what you picked for single windows
-- Value: a setting's value, or nil if its addon isn't loaded.
local function Value(suffix, key)
	if not Shy.Settings.Entry(suffix, key) then return nil end
	return Shy.Settings.Value(suffix, key)
end
local raidPicked   -- our raid frames were picked, but ShyFrames isn't loaded yet
local SPECIAL = {
	ShySkin = { title = "Windows and bars", keeps = true, choices = { "Forever", "Our look", "Redesigned" },
		says = { "Forever's windows and bars, unchanged.",
			"Your theme's frame, title bar and accents on the game's windows and bars.",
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
		says = { "Forever's objectives list, unchanged.",
			"Your quests by zone, in a tracker in your theme.",
			"Your route by zone, or a leveling guide, in a separate window." },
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
	ShyFrames = { title = "Unit frames", choices = { "Forever", Shy.Brand.FAMILY, "Raid too" },
		says = { "Forever's unit, party and raid frames, unchanged.",
			"Our frames for you, your target and your party. Forever's raid frames stay.",
			"Our frames for your raid too, in place of Forever's." },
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
-- Parts that replace something of the game. Their rows say "Forever" and "Shy" instead of "Off" and "On".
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

-- Read and change the switches of a game piece: IsOn/Switch a game setting, Dressed/Dress ShySkin's look, Owned/Own our
-- swing timer, Placed/Place the meter's position, Plated/Plate our cooldown manager.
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

-- The settings that the starts change. Used when you pick a start, at a first setup, and at each login.
--   default, all   the value for "Recommended" and for "Everything". nil: that start doesn't change it
--   first, loud    a first setup sets `first`, so little on your screen changes at once. loud: the addon's default.
--                  "Everything" sets that again. A value you picked yourself is left alone by both
--   extra          only "Everything" sets it. Picking another start puts the old value back (Bring.Back)
--   login          characters that already did setup get it too, once, at login. Don't use it for a theme, a layout, a
--                  position, a key, or the game's cooldown manager, swing timer or meter
--   since          time() of when it was added to the list. Characters that finished setup later already have it
--   says           its name in the message about that
--   piece          it's one of setup's extras (Pieces.lua), so plan.pieces is updated too
--   account        it's saved for the account, not in the profile
--   row            the key of its row on Home, if it has one
--   Now()          returns its value, if Shy.Settings can't
--   Wait(value)    called while its addon isn't loaded, to save the value for later. nil: forget it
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
	-- No value: turning on the guide sets it (Quests). It's here so Bring.Back can undo it.
	{ id = "Quest.levelling", addon = "Quest", key = "levelling", extra = true, row = "ShyQuest" },
	{ id = "Skin.minimap", addon = "Skin", key = "minimapLook", default = "square", all = "square",
		Wait = function(value) Shy.Pend("square", value == "square" or nil) end },
	{ id = "Quest.window", addon = "Quest", key = "card.shown", default = false,
		Wait = function(value) Shy.Pend("objectives", value == false or nil) end },
	{ id = "Quest.tracker", addon = "Quest", key = "look.on", default = true },
	{ id = "Core.head", addon = "Core", key = "headRest", first = false, loud = true, extra = true },
	{ id = "Panel.place", addon = "Panel", key = "place", first = "off", loud = "auto", extra = true },
	{ id = "Buffs.missing", addon = "Buffs", key = "missing", first = false, loud = true, extra = true },
	{ id = "Chat.timestamps", addon = "Chat", key = "timestamps", first = "none", loud = "24", extra = true },
	{ id = "Chat.channels", addon = "Chat", key = "channelStyle", first = "blizzard", loud = "short", extra = true },
	{ id = "Chat.font", addon = "Chat", key = "font", first = "game", loud = "default", extra = true },
	{ id = "Chat.sidebar", addon = "Chat", key = "sidebar", first = "show", loud = "hide", extra = true },
	{ id = "Frames.health", addon = "Frames", key = "healthText", first = "none", loud = "percent", extra = true },
	{ id = "Frames.power", addon = "Frames", key = "powerText", first = "none", loud = "percent", extra = true },
}
local Bring = {}
function Bring.Now(entry)
	if entry.Now then return entry.Now() end
	return Value(entry.addon, entry.key)
end
-- Returns false if its addon isn't loaded.
function Bring.Set(entry, value, plan)
	if Bring.Now(entry) == nil then return false end
	Shy.Settings.Change(entry.addon, entry.key, value)
	if entry.piece and plan and plan.pieces then plan.pieces[entry.id] = value end
	return true
end
-- Sets everything for a start.
function Bring.Start(start, plan)
	Shy.Settings.Batch(function()
		for _, entry in ipairs(BRINGS) do
			local value, now = entry[start.key], Bring.Now(entry)
			if start.everything and entry.loud ~= nil and now == entry.first then value = entry.loud end
			if now == nil then
				if entry.Wait then entry.Wait(value) end
			elseif value ~= nil then
				Bring.Set(entry, value, plan)
			end
		end
	end)
end
-- For a first setup: hides or tones down what the game itself doesn't show.
function Bring.First()
	Shy.Settings.Batch(function()
		for _, entry in ipairs(BRINGS) do
			if entry.loud ~= nil and Bring.Now(entry) == entry.loud then Bring.Set(entry, entry.first) end
		end
	end)
end
-- kept: { [id] = value }. moving: the profile changed, so leave out what's saved for the account.
function Bring.Restore(kept, moving)
	for _, entry in ipairs(BRINGS) do
		local value = kept[entry.id]
		if value ~= nil and not (moving and entry.account) and Bring.Now(entry) ~= value then Bring.Set(entry, value) end
	end
end
-- Adds the values that are missing from a snapshot because their addon wasn't loaded then.
function Bring.Fill(raw)
	for _, entry in ipairs(BRINGS) do
		if raw.brings[entry.id] == nil then raw.brings[entry.id] = Bring.Now(entry) end
	end
end
-- Copies the current values into the plans of other pages, so those don't set old ones at Finish.
function Bring.Tell(plan)
	for _, entry in ipairs(BRINGS) do
		local now = Bring.Now(entry)
		if entry.piece and plan.pieces and now ~= nil then plan.pieces[entry.id] = now end
		if entry.id == "Dock.swing" and plan.cooldowns and now ~= nil then plan.cooldowns.swing = now end
	end
end
-- Forgets the picks that were saved for addons that aren't loaded.
function Bring.LetGo()
	for _, entry in ipairs(BRINGS) do
		if entry.Wait and Bring.Now(entry) == nil then entry.Wait(nil) end
	end
	for _, name in ipairs({ "look", "quests" }) do Shy.Pend(name, nil) end
	for _, part in ipairs(List()) do Shy.Pend("everything." .. part.name, nil) end
end
-- Whether two snapshots differ. Skips values that `b` doesn't have, because their addon wasn't loaded.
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

-- Returns a snapshot of everything this page can change. Restore puts it back, except for the parts: Wear does those.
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
	-- The order matters: our cooldown manager restores what it changed, and our swing timer switches the game's.
	Plate(raw.plated == true)
	Own(raw.owned == true)
	for key, on in pairs(raw.games or {}) do Switch(key, on) end
	for id, on in pairs(raw.looks or {}) do Dress(id, on) end
	Place(raw.placed == true)
	for name, choice in pairs(raw.special or {}) do
		local special = SPECIAL[name]
		local now = special.Now()
		if now ~= nil and now ~= choice then special.Set(choice) end
	end
	Bring.Restore(raw.brings or {})
end
-- Restores a single game piece from a snapshot, in the same order.
local function Stand(game, raw)
	if game.swing then
		Plate(raw.plated == true)
		Own(raw.owned == true)
	end
	for _, key in ipairs(game.games) do Switch(key, raw.games[key] == true) end
	for _, id in ipairs(game.looks) do Dress(id, raw.looks[id] == true) end
	if game.place then Place(raw.placed == true) end
end

-- Whether a game piece has an "ours" choice now. That needs ShyDock or ShySkin.
local function Ours(game)
	local skin = Shy.addons.Skin
	if (game.swing or game.place) and Console.Present() then return true end
	for _, id in ipairs(game.looks) do
		if skin and skin.CanDress and skin:CanDress(id) then return true end
	end
	return false
end

-- An item is what a row is for: { key, game } or { key, part }.
--   Choices(item)               the texts of its buttons
--   ChoiceOf(item, raw)         its choice in a snapshot
--   Choice(item, plan)          its choice now
--   Pick(item, choice, plan)    applies a choice at once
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
	-- It only counts as ours if everything of ours that's available is on. ShySkin's look is on by default, so that alone
	-- still counts as the game's.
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
-- Reads parts from the plan, because a part may still be loading after it was picked.
local function Choice(item, plan)
	if item.part and SPECIAL[item.part.name] then
		if not plan.features[item.part.name] then return 1 end
		return SPECIAL[item.part.name].Now() or 2
	end
	if item.part then return plan.features[item.part.name] and 2 or 1 end
	return ChoiceOf(item, Raw())
end

-- Turns a part on or off, and the parts that come with it. plain: skip OWN, because the row sets that itself.
local function PickPart(part, on, plan, plain)
	plan.features[part.name] = on
	Put(part.name, on)
	if not on then Shy.Refuse(part.name) end   -- so an update doesn't turn it on again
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
	if game.piece then
		local on = choice == 2
		if plan and plan.pieces then plan.pieces[game.piece.id] = on end
		Shy.Settings.Change(game.piece.addon, game.piece.key, on)
		return
	end
	if choice == 3 then
		for _, key in ipairs(game.games) do
			-- Our swing timer switches the game's by itself. Without ShyDock, use the game's.
			if key ~= "swingTimer" or not Console.Present() then Switch(key, true) end
		end
		-- Our cooldown manager has to come first, because the swing timer goes into it.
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

-- first    the snapshot from when the window opened, for "As it was" and for closing without Finish
-- before   the snapshot from before Shy.Setup.Defaults. If set, it becomes `first`
-- own      true once a row was changed by hand. "Choose your own" is highlighted then
-- chosen   the last start that was picked. Highlighted as long as the picks still match it
local first, before, own, chosen
-- Counters that tell a page to update. stamp: something a row shows may have changed. ink: the theme or font did.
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

-- Sets the game pieces to ours: those that are off, or with `all`, every one.
local function OursWhereOff(all)
	First()
	for _, game in ipairs(GAMES) do
		local item = { game = game }
		-- Leave out spell alerts. BRINGS sets those.
		local now = not game.piece and Offered(game) and Choice(item)
		local want = Ours(game) and 3 or 2
		if now and (now == 1 or (all and now ~= want)) then Pick(item, want) end
	end
end

-- "The book" remembers what "Everything" changed: the entries with `extra`, and the game pieces. Another start then
-- puts the old values back, except those you changed by hand since.
-- { [id or game piece key] = { was = the old value, to = the new one } }, saved in the character's record as `extras`.
-- extras: a copy to work on while setup is open. Finish saves it, closing drops it.
local extras
function Bring.Book()
	if extras then return extras end
	local mine = Shy.Setup.Record()
	extras = Shy.CopyTable(mine.extras or {})
	-- Characters that picked "Everything" before there was a book. Only the raid frames are known to come from it.
	if mine.start == "all" and not mine.extras then extras["Frames.raid"] = { was = "game", to = "ours" } end
	return extras
end
-- Changed by hand: take it out of the book.
function Bring.Yours(id)
	local book = (extras or Shy.Setup.IsOpen()) and Bring.Book() or Shy.Setup.Record().extras
	if book then book[id] = nil end
end
-- The same for everything a row stands for.
function Bring.Picked(item)
	Bring.Yours(item.key)
	for _, entry in ipairs(BRINGS) do
		if entry.row == item.key then Bring.Yours(entry.id) end
	end
end
-- Stood: a snapshot from before "Everything" is applied. Keep: compares it with now and fills the book. Back: undoes
-- what's in the book.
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
		-- If its addon isn't loaded, it stays in the book for later.
		if kept and now ~= nil then
			if now == kept.to then Bring.Set(entry, kept.was, plan) end
			book[entry.id] = nil
		end
	end
end
if Shy.Pieces then Shy.Pieces.Picked = Bring.Yours end   -- called when an extra is ticked
Shy:On("SHY_SETTING", function(addon, key)
	if not addon or Shy.Settings.ByCode() then return end
	for _, entry in ipairs(BRINGS) do
		if entry.addon == addon.suffix and entry.key == key then Bring.Yours(entry.id) end
	end
end)

-- Saves the book after Finish. `had`: the entries the character already got, so Bring.Login doesn't set them again.
Shy:On("SHY_SETUP_SAVED", function(plan)
	local mine = Shy.Setup.Record()
	if extras then mine.extras, extras = extras, nil end
	local start = plan and plan.start
	if not start then return end
	mine.had = {}
	for _, entry in ipairs(BRINGS) do
		-- If its addon wasn't loaded and it has no Wait, a later login sets it.
		if entry[start] ~= nil and (Bring.Now(entry) ~= nil or entry.Wait or not entry.login) then mine.had[entry.id] = true end
	end
end)

-- Sets the entries with `login` that were added to the character's start since setup, each only once, and prints what
-- was turned on. Characters without a `had` list already have everything from before they finished setup (`since`).
Bring.WAIT = 7   -- seconds after login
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

-- The parts that have a row.
local function Shown()
	local out = {}
	for _, part in ipairs(List()) do
		if not part.always then out[#out + 1] = part end
	end
	return out
end

-- For "Everything": calls each part's Everything method, if it has one. Parts that aren't loaded do it when they log
-- in, from Shy.Pended("everything." .. folder).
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

-- Turns a part on or off. Returns true if it was turned off but needs a reload to go away.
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

-- Turns all parts on or off. picks: { [name] = on }. switch: also turn on their on/off settings (SWITCHED).
-- Returns true if one needs a reload to go away.
local function Wear(picks, switch)
	local stays = false
	for _, part in ipairs(List()) do
		local on = picks[part.name]
		if on ~= nil and Put(part.name, on) then stays = true end
		if on and switch then Switched(part.name) end
	end
	return stays
end

-- Returns { [name] = on } for a start, including the parts that come with others.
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

-- Holds: whether the picks match a start. With `native`, the game's look has to be on too.
-- Which: the start that matches the picks, or nil if it's your own mix.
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
	-- If you picked "Choose your own" in setup, it's your own mix even if it matches a start.
	if not chosen and Shy.Setup and Shy.Setup.Done() and Shy.Setup.Preset() == "game" then return nil end
	for _, start in ipairs(STARTS) do
		if not start.own and Holds(start, picks) then return start end
	end
end

-- How many of the parts on the page are on.
local function CountOn(picks)
	local n = 0
	for _, group in ipairs(Shy.CATEGORIES) do
		for _, part in ipairs(Shown()) do
			if part.group == group.key and picks[part.name] then n = n + 1 end
		end
	end
	return n
end

-- The extras to show under a part's row, or nil.
local function Opens(part, plan)
	if not plan.features[part.name] then return nil end
	local pieces = Shy.Pieces and part.loaded and not part.asleep and Shy.Pieces.Of(part.name:gsub("^Shy", "")) or {}
	if #pieces == 0 then return nil end
	return pieces
end

-- Makes the box with a part's extras.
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

-- The mark for a part that's new and still off (Shy.IsNew), and the count on its group's heading.
local NEW = { word = "New", gap = 6, count = " · %d new" }
local function Fresh(items)
	local n = 0
	for _, item in ipairs(items) do
		if item.part and Shy.IsNew and Shy.IsNew(item.part.name) then n = n + 1 end
	end
	return n
end
-- h, mark     sizes of the row and its icon
-- seg, segH   the buttons' width and height. tight: their width if the row isn't wider than `narrow`
-- top         space above the buttons
-- had, under  the font size of "As it was", and the space above it
local ROW = { h = 54, seg = 252, tight = 204, narrow = 510, segH = 24, top = 8, had = 10, under = 3, mark = 28 }
-- Parts can't be turned on or off in combat. Prints that, and returns true.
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
	b.new = UI.Badge(b)
	b.new:Hide()
	b.say = UI.Text(b, "", UI.TYPE.note, false, C.dim)
	b.say:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -4)
	b.say:SetWidth(words)
	b.say:SetJustifyH("LEFT")
	b.say:SetWordWrap(tight)
	b.say:SetMaxLines(tight and 2 or 1)
	-- Shown under the choice from when the window opened, if you changed it.
	b.had = UI.Text(b, "As it was", ROW.had, false, C.good)
	b.had:SetJustifyH("CENTER")
	b:EnableMouse(true)
	b:SetScript("OnEnter", function(self) self.over = true self:Refresh() end)
	b:SetScript("OnLeave", function(self) self.over = nil self:Refresh() end)
	-- Shows the "New" mark after the name, and shortens the name to make room.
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
	function b:Refresh()
		local at = Choice(item, plan)
		local ours = at > 1 and (special ~= nil or at == #choices)
		local off = at == 1
		-- going: it's off, but only goes away at the next reload.
		local part = item.part and (Find(item.part.name) or item.part)
		local going = part ~= nil and part.loaded and not part.asleep and off and not part.on or false
		local had = ChoiceOf(item, First())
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

-- Applies a start at once: first the parts, then everything else it sets.
local function Begin(start, plan)
	-- If you pick the start you already have, and the game's look is on, your changes to the look are kept.
	local again = (chosen == nil and Shy.Setup.Done() and Shy.Setup.Preset() == start.key) or chosen == start
	First()
	own, chosen = nil, start
	Shy.Refuse()   -- forgets which parts you turned off by hand
	if not start.everything then Bring.Back(plan) end   -- before Wear, while the addons are still loaded
	local picks = Start(start)
	for name, on in pairs(picks) do plan.features[name] = on end
	Wear(picks, true)
	Bring.Fill(First())
	local stood = start.everything and Bring.Stood() or nil
	if not (again and UI.LookGameArt ~= nil and UI.LookGameArt()) then Look(start, plan) end
	Quests(start, plan)
	Redesign(start)
	if start.look and plan.features.ShySkin then SPECIAL.ShySkin.Set(start.look) end
	Bring.Start(start, plan)
	Claim(start, plan)
	if start.game then OursWhereOff(start.everything) end
	if stood then Bring.Keep(stood) end
end

-- Whether a choice counts as on: the last one, or for a part with three, also the second.
local function Lit(item, at)
	return at > 1 and ((item.part ~= nil and SPECIAL[item.part.name] ~= nil) or at == #Choices(item))
end
-- Whether a row would be on with a start, for the preview while the mouse is over it. picks: from Start(start).
local function Would(item, start, picks, plan)
	local at = Choice(item, plan)
	if start.own then return Lit(item, at) end
	if item.part then return picks[item.part.name] == true end
	if item.game.piece then return start.everything == true or Lit(item, at) end
	return start.everything == true or (start.game == true and at == 1) or Lit(item, at)
end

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

-- [group key] = true if it's open. Shared by all pages, until a reload.
local folds = {}
-- The key of a start that was picked on Home after setup. Setup's page applies it once it's open (Refresh).
local pending
-- [part name] = true once Unfold opened its group. A group with a new part opens by itself once per session.
local unfolded = {}
local function Unfold(key, items)
	for _, item in ipairs(items) do
		local name = item.part and item.part.name
		if name and not unfolded[name] and Shy.IsNew and Shy.IsNew(name) then
			unfolded[name], folds[key] = true, true
		end
	end
end

-- A group's heading. Closed, it has an icon for each row, bright if it's on. Open, it has a button to turn all of them
-- on or off instead.
local function Head(parent, width, group, onFold, onAll)
	-- The arrow is left of the rows, so the name lines up with them.
	local b = UI.FoldHead(parent, width + UI.FoldHang(), group.title, function() onFold() end, { tall = PAGE.CAPTION })
	b.items = {}
	b.all = Quiet(b, "Turn all on", 104, onAll)
	b:SetTool(b.all)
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
	-- on(item): whether its icon is bright. open: the group is open. full: all of it is on.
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

-- Makes the page, for setup or for the /shy window.
-- bare: for the /shy window. What fits on the screen is laid out first, the rest over the next frames (Shy.HubWarm).
--
-- The headings, rows and extras are made once and reused: f.captions by group key, f.pool by item key and number of
-- choices, f.unders by UnderKey. f.rows and f.opens are the ones in use.
local function Page(parent, width, plan, bare)
	local f = CreateFrame("Frame", nil, parent)
	f:SetWidth(width)
	f.rows, f.opens, f.starts, f.alls, f.pool = {}, {}, {}, {}, {}
	f.captions, f.unders = {}, {}
	local share = Shy.Share ~= nil and Shy.Share.Window ~= nil
	local sight = bare and parent:GetHeight() or nil
	local laid
	local Changed, Act

	f.band = Shy.Hub.Band(f, width)
	f.band:SetPoint("TOPLEFT")
	if bare and Shy.HUD and Shy.HUD.LayoutButton then
		f.arrange = Shy.HUD.LayoutButton(f.band, 130)
		f.arrange:SetHeight(30)
		f.arrange:SetPoint("RIGHT", -16, 0)
		f.arrange:SetPrimary(true)
		Help(f.arrange, "Edit Mode", "Move anything on your screen, the game's frames too. Click a piece for its settings.")
		f.band:EndAt(f.arrange)
	end
	local head = Shy.Hub.HOME.BANNER + PAGE.BAND
	f.ask = UI.Text(f, ("How much %s do you want?"):format(Shy.Brand.FAMILY), UI.TYPE.lead, true, C.head)
	UI.HeadInk(f.ask, "lead")
	f.ask:SetPoint("TOPLEFT", 0, -head)
	head = head + PAGE.ASK
	local tiles = head
	local stacked = width < PAGE.NARROW
	head = head + (stacked and #STARTS * (PAGE.STACKED + PAGE.GAP) - PAGE.GAP or PAGE.START)
	f.mix = UI.Text(f, "", UI.TYPE.note, false, C.dim)
	f.mix:SetPoint("LEFT", f, "TOPLEFT", 0, -(head + PAGE.STATE / 2))
	f.mix:SetWordWrap(false)
	f.off = Quiet(f, "Turn everything off", 150, function() Act("game") end)
	f.off:SetPoint("RIGHT", f, "TOPRIGHT", 0, -(head + PAGE.STATE / 2))
	-- A friend's code makes a new profile, so this closes setup first, which undoes the picks. After setup, the button at
	-- the bottom of the page does this instead.
	if share and not bare then
		f.code = Quiet(f, "Have a code from a friend?", 190, function()
			if InCombatLockdown() then return Shy.core:Print("you can take a code once the fight is over.") end
			Shy.Setup.Close()
			Shy.Share.Window.Open("code")
		end)
		f.code:SetPoint("RIGHT", f.off, "LEFT", -PAGE.GAP, 0)
	end
	head = head + PAGE.STATE

	-- A group's items: game pieces first, then parts.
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

	-- A string with everything that the layout depends on. If it changes, Refresh calls Lay.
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

	-- Applies a start. "game" turns off every part. After setup, this opens setup, whose page applies it (`pending`).
	function Act(key)
		if Fighting() then return end
		if bare then
			pending = key
			Shy.Setup.Again()
			-- If setup didn't open, forget it, or the next setup would apply it.
			if not Shy.Setup.Holding() then pending = nil end
			return
		end
		for _, start in ipairs(STARTS) do
			if start.key == key then Begin(start, plan) end
		end
		Changed()
	end

	local each = stacked and width or (width - (#STARTS - 1) * PAGE.GAP) / #STARTS
	for i, start in ipairs(STARTS) do
		local tile = Shy.Setup.Tile(f, each, nil, start.title, function()
			if not start.own then return Act(start.key) end
			own = true
			-- Home saves this at once. In setup it's part of the plan.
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
	-- With a gamepad, the cursor begins on the highlighted start.
	UI.PadFirst(f, function() return f.lit end)

	-- The last line. f.data says so if the addons' data is for another game version (Client.lua).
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
			Help(f.leave, "Back to the game's UI", "Keep the game's look, start setup over, or turn these addons off.")
		end
		f.data = UI.Text(f.foot, "", UI.TYPE.note, false, C.dim)
		f.data:SetPoint("RIGHT")
		Shy.Hub.dataLine = f.data
		Shy.HubTurn()
	end

	-- "Turn all on" sets every row of a group to its last choice, "Turn all off" to its first.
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
	-- Updates a group's heading. f.peek: the start the mouse is over. The headings then show what it would turn on.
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
	-- Opens or closes a group. open nil: the opposite of now.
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

	-- queue    what to lay out, in order: { group, items } a heading, { item } a row, { gap } the space below a group
	-- upto, y  the next entry, and its position
	-- laying   true during Lay. Refresh runs after it, so reused rows don't have to update themselves
	-- spined, spinedAt, spinedKey   the heading of the open group, where its rows start, and its key
	local queue, upto, y, laying = {}, 1, 0, false
	local spined, spinedAt, spinedKey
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
	local function UnderKey(part, pieces)
		local key = part.name
		for _, piece in ipairs(pieces) do key = key .. " " .. tostring(piece) end
		return key
	end
	-- Lays out one entry. may: whether it's allowed to make new frames. Returns false if it would have to but isn't.
	local function One(e, may)
		if e.gap then
			-- The end of an open group: draw the line next to its rows down to here.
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
		-- The number of choices is in the key, so the item gets another row if that changes.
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
	-- Continues the layout. Returns true when it's finished.
	--   stop   make no new frames after this debugprofilestop() time. nil: no limit
	--   seen   the page is visible, so finish the part that fits on the screen in any case
	--   cut    called while the /shy window builds the page, so it may pause between rows (Shy.HubTurn)
	local function Step(stop, seen, cut)
		while upto <= #queue do
			if cut then Shy.HubTurn() end
			local may = not stop or (seen and y < sight) or debugprofilestop() < stop
			if not One(queue[upto], may) then break end
			upto = upto + 1
		end
		local tall = math.max(1, y)
		if f.foot then
			if f.foot.at ~= y then
				f.foot.at = y
				f.foot:SetPoint("TOPLEFT", 0, -(y + PAGE.FOOT))
			end
			tall = y + PAGE.FOOT + PAGE.LINK
		end
		if math.abs(f:GetHeight() - tall) > 0.5 then f:SetHeight(tall) end
		if upto <= #queue then return false end
		if bare and not f.whole and not laying then Shy.Hub.Grew() end
		f.whole = true
		return true
	end
	local function Warm(deadline) return Step(deadline) end
	-- Runs when the page is first shown.
	local function InSight()
		if upto > #queue then return end
		Step(debugprofilestop(), true)
		if upto <= #queue then Shy.HubWarm(Warm, true) end
	end

	-- cut: see Step.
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
		-- With the current time as the limit, it only makes new frames for what's visible.
		local seen = f:IsVisible()
		if sight then Step(debugprofilestop(), seen, cut) else Step(nil, nil, cut) end
		laying = false
		if upto > #queue then return end
		if seen then return Shy.HubWarm(Warm, true) end
		Shy.WhenSeen(f, f, InSight)
		Shy.HubWarm(Warm, false, bare and "home" or nil)
	end

	function f:Refresh()
		-- A start that was picked on Home. Clear `pending` first, because Act calls Refresh again.
		if pending and not bare then
			local key = pending
			pending = nil
			return Act(key)
		end
		Forget()
		self.readAt = read.stamp
		if Signature() ~= laid then Lay() end
		for _, row in ipairs(self.rows) do row:Refresh() end
		for _, open in ipairs(self.opens) do open:Refresh() end
		self:Glance()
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
			or ("Your picks: %d on"):format(n)
		if self.mixed ~= mix then
			self.mixed = mix
			self.mix:SetText(mix)
		end
		local any = CountOn(plan.features) > 0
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

-- `now` works like a plan: it's setup's plan while setup is open, and otherwise `live`, which has the current values.
-- live.fresh: features and pieces are up to date. live.tally: live.said is.
local live = { features = {}, pieces = {} }
function Stale()
	live.fresh, live.tally = nil, nil
	read.stamp = read.stamp + 1
	Forget()
	if Shy.HubBriefStale then Shy.HubBriefStale("home") end
end
-- A game option, a setting or the theme changed. Rows may have to update, but not the number of parts that are on.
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

-- The item for a row's key, or nil if there's no such row now.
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
			-- Leave out spell alerts: the search already finds them as a setting.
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

-- Home in the /shy window.
Shy.HubSection("home", function(page, top)
	local f = Page(page, page.width, now, true)
	Shy.HubPlace(page, f, top)
	if Shy.HubSized then Shy.HubSized(f) end
	-- When it's shown again, only the character band always updates, for a new level or profile.
	return f, function()
		if f.readAt ~= read.stamp then f:Refresh() else f.band:Tell(false) end
	end
end)
if Shy.HubAhead then Shy.HubAhead("home") end

-- The text below "Home" on the rail: the start, or how many parts are on.
local function Standing(plan)
	local start = Which(plan.features)
	if start and not start.own then return start.title end
	local n = CountOn(plan.features)
	return n == 0 and "Nothing of ours on" or (n .. " on")
end
Shy.HubBrief("home", function()
	if Walk() then return nil end
	if not live.tally then
		live.tally = true
		live.said = Standing(Live())
	end
	return live.said
end, true)
Shy:On("SHY_ADDON_LOADED", function() Stale() end)

-- Forget "As it was" when the window closes, except during setup.
Shy:On("SHY_HUB_CLOSED", function()
	if not Shy.Setup.IsOpen() then first, own, chosen = nil, nil, nil end
	Stale()
end)

-- Home in setup. The fields are explained in Setup.lua.
Shy.Setup.Step({
	id = "features", order = 2, title = "Home", guided = true, bare = true,
	brief = Standing,
	-- Also turns on the X-Shy-Always parts that aren't on yet.
	Plan = function(plan)
		plan.features = {}
		for _, part in ipairs(List()) do
			if part.always and not part.on and not Shy.Bare() then Put(part.name, true) end
			plan.features[part.name] = part.always or part.on
		end
		-- A first setup begins with a start already picked. After that there's none until you pick one.
		extras, plan.start = nil, nil
		for _, key in ipairs(Shy.Setup.BROUGHT) do
			if plan.claimed then plan.claimed[key] = nil end
		end
		if not Shy.Setup.Done() then Claim(Which(plan.features) or chosen or STARTS[1], plan) end
	end,
	Build = function(parent, width, plan) return Page(parent, width, plan) end,
	-- A part that's off but still loaded needs a reload.
	owes = function(plan)
		for _, part in ipairs(List()) do
			if part.loaded and not part.asleep and plan.features[part.name] == false then return true end
		end
		return false
	end,
	-- Most of this page's changes aren't in the plan, so compare snapshots.
	stirred = function(plan)
		if not (first and Shy.Setup.Done()) then return false end
		return (plan.start ~= nil and plan.start ~= Shy.Setup.Preset()) or Bring.Differ(first, Raw())
	end,
	whole = true,
	Run = function(plan)
		first, own, chosen = nil, nil, nil
		Bring.Tell(plan)
		-- These settings are in the profile. If Finish makes a new one, set them there too (Later). If it switches to an
		-- existing one, only set the spell alerts, because they have a row on this page.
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
	-- rows.alerts: the format of an older version.
	Later = function(rows)
		if rows.alerts ~= nil and rows["Core.alerts"] == nil then rows["Core.alerts"] = rows.alerts end
		Shy.Settings.Batch(function() Bring.Restore(rows) end)
	end,
	Worn = function()
		local kept = {}
		for _, part in ipairs(List()) do kept[part.name] = part.on end
		kept.fight = Afresh()
		-- For the parts, use the snapshot from before Shy.Setup.Defaults. X-Shy-Always parts stay on, but if a first setup
		-- is closed, those that can turn off without a reload do.
		local trying = not Shy.Setup.Done()
		for _, part in ipairs(List()) do
			local stays = part.always and not (trying and part.live)
			if not stays and kept.fight.parts[part.name] ~= nil then kept[part.name] = kept.fight.parts[part.name] end
		end
		local off = Shy.Setup.Record().off
		kept.off = off and Shy.CopyTable(off) or nil
		return kept
	end,
	-- moving: Finish switches to another profile. The old one gets its settings back, but the parts stay as picked,
	-- because they're saved for the character.
	PutBack = function(kept, moving)
		if moving then return Bring.Restore(kept.fight.brings, true) end
		Restore(kept.fight)
		first, own, chosen, extras = nil, nil, nil, nil
		Bring.LetGo()
		if Wear(kept) then Shy.Reload("A quick reload puts the rest of your game back.", true) end
		-- The parts you had turned off by hand. Picking a start cleared the list.
		Shy.Setup.Record().off = kept.off
	end,
})

-- Leaves the game pieces alone. Those only change if you pick something on the page.
function Shy.Setup.Defaults()
	before, own, chosen = Raw(), nil, STARTS[2]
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
	Bring.First()
end

-- Two jobs for the change card (Shy.Changes).
--   parts   new parts that are off (Shy.NewParts). Asked once. A single one is shown as a question, without a box
--   added   new parts that were turned on, because your start includes them (Shy.Added). Unticking one turns it off
local OFFER = { title = "New in Shy", yes = "Turn on", keep = "Not now",
	one = "%s is new. It's off for you for now.",
	many = "These are new, and off for you for now. Untick any you'd rather skip.",
	added = "On for you now", untick = "Untick any you don't want." }
-- What a part does, with a period at the end.
local function Does(part)
	local words = part.words or ""
	if words == "" then return nil end
	return words:find("[%.!?]$") and words or (words .. ".")
end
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
