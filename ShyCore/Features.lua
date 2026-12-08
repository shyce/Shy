-- Parts: the one list of what is on. Setup's first page while you are walked through it, and the window's Parts
--   room once you are set up: the same rows, the same words. A part found by the window's field is that row too.
--   Every part of the family, and the game's own cooldown manager and damage meter, each a
--   row with one control: the game's or ours (a part that stands in for a piece of the game's), off or on (one that
--   adds something), off, the game's or ours (the game's own pieces). Every row the same, under where it shows.
--   A piece of the core's that is no part has a row too, off or on (spell alerts).
--   A start at the top: the game as it is, the recommended parts (X-Shy-Default) or everything. One click sets every
--   row; a change to one makes it your own mix. A group's caption turns all of it on (ours), or all off.
--   On, a part comes in at once (Shy.Bring) and opens out under its row with its extras (Pieces.Of); the pages that
--   set it up follow in the walk, in order. Off, most go at once (Shy.Drop puts them to sleep); one that can't says it
--   goes at the next reload. A part always there (the console) has no row: it changes nothing until its own page is used.
-- Closed without Finish, each goes back as it was. Set up already, each pick is kept as you make it, and "As it was"
-- marks where a row stood when the window opened: its way back.
--   Shy.Parts.Keys()                    every row offered now: { key, title, words }
--   Shy.Parts.Has(key)                  whether it is offered still
--   Shy.Parts.Row(parent, width, key)   its row, for whoever shows one elsewhere (what the window's field found)
--   Shy.Parts.H                         a row's height
local Shy = Shy
local UI = Shy.UI
local C = UI.colors
local Theme = Shy.Theme

-- GAP: between the starts; CAPTION: a group's caption and the room under it; BREAK: under a group; START: a start's
-- tile; OPEN: the room round what opens under a row; HEAD: its heading.
local PAGE = { GAP = 8, CAPTION = 28, BREAK = 16, START = 74, OPEN = 12, HEAD = 22, CODE = 22 }
local GONE = "Off after you reload"

-- Where you can start from. pick(part): on or off in it. quests: how the quest window works in it (your quests by
-- zone; or the guide, its page then asking zone or guide).
local STARTS = {
	{ key = "game", glyph = "home", title = "Choose your own", say = "Nothing changes. Turn on what you like below.",
		pick = function() return false end },
	-- (Quests is yours to turn on: its guide comes with it, Quests.)
	{ key = "default", glyph = "star", title = "Recommended", say = "The game's look, with our frames, nameplates, buffs, bags, chat, square map, objectives and XP.",
		pick = function(part) return part.default or part.name == "ShyQuest" end, native = true, game = true,
		objectives = true, square = true, look = 2 },
	{ key = "all", glyph = "up", title = "Everything", say = "Everything on, with the leveling guide.",
		pick = function() return true end, quests = "guide", everything = true, game = true, look = 3 },
}

-- The game settings a start brings (`game`, Setup's S.BROUGHT). Set at Finish whatever the Game page's switch says
-- (plan.claimed, as a console layout brings its damage meter). Choose your own brings none. The start is kept with the
-- character at Finish (plan.start): a setting added to the list later comes on once for one that brings it.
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

-- What Recommended brings beyond its parts: our tracker (the objectives list redesigned, no quest window: Quests' row
-- of three) and the minimap square (ShySkin's). A part not in yet takes them as it logs in (Shy.Pend).
local function Recommends(start)
	if start.square then
		if Shy.Settings.Entry("Skin", "minimapLook") then Shy.Settings.Change("Skin", "minimapLook", "square") else Shy.Pend("square", true) end
	end
	if start.objectives then
		if Shy.Settings.Entry("Quest", "card.shown") then
			Shy.Settings.Change("Quest", "card.shown", false)
			Shy.Settings.Change("Quest", "look.on", true)
		else
			Shy.Pend("objectives", true)
		end
	end
end

-- A part turned on by its own switch, with the settings that make it what it is for: Quests, its leveling guide (as
-- the Everything start has it, ShyWay leading the way with it).
local OWN = { ShyQuest = { quests = "guide" } }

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
local function Owned()
	local dock = Shy.addons.Dock
	return dock ~= nil and dock.SwingOwned ~= nil and dock:SwingOwned() == true
end
local function Own(on)
	local dock = Shy.addons.Dock
	if dock and dock.OwnSwing and dock:SwingOwned() ~= on then dock:OwnSwing(on) end
end
local function Placed()
	local dock = Shy.addons.Dock
	return dock ~= nil and dock.MeterPlaced ~= nil and dock:MeterPlaced() == true
end
local function Place(on)
	local dock = Shy.addons.Dock
	if dock and dock.PlaceMeter and dock:MeterPlaced() ~= on then dock:PlaceMeter(on) end
end
local function Plated()
	local dock = Shy.addons.Dock
	return dock ~= nil and dock.Plated ~= nil and dock:Plated() == true
end
local function Plate(on)
	local dock = Shy.addons.Dock
	if dock and dock.Plate and dock:Plated() ~= on then dock:Plate(on) end
end

-- Everything the page switches, as it stands: the game pieces' switches and every part. Put back so (the parts by the
-- page's own Wear, with the rest).
local function Raw()
	local raw = { games = {}, looks = {}, parts = {}, special = {}, pieces = {}, owned = Owned(), placed = Placed(), plated = Plated() }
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
end

-- Whether we have anything of ours for a game piece now: our swing timer, our look on its part, the meter's place.
local function Ours(game)
	local skin, dock = Shy.addons.Skin, Shy.addons.Dock
	if game.swing and dock and (dock.Plate or dock.OwnSwing) then return true end
	if game.place and dock and dock.PlaceMeter then return true end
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
	local skin, dock = Shy.addons.Skin, Shy.addons.Dock
	local any, all = false, true
	local function Has(on) any = any or on; all = all and on end
	if game.swing and dock and dock.Plate then Has(raw.plated == true) end
	if game.swing and dock and dock.OwnSwing then Has(raw.owned == true) end
	if game.place and dock and dock.PlaceMeter then Has(raw.placed == true) end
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
	local game, dock = item.game, Shy.addons.Dock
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
			if key ~= "swingTimer" or not (dock and dock.OwnSwing) then Switch(key, true) end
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
local joinedWas   -- the voice addon built in or not before Everything was picked (nil: it wasn't)
local function Redesign(start)
	for _, part in ipairs(List()) do
		local key = "everything." .. part.name
		local a = part.addon
		if start.everything and a and a.Everything then
			Shy.Pend(key, nil)
			a:Everything()
		else
			Shy.Pend(key, start.everything or nil)
		end
	end
	-- (And every piece setup offers on its own switch, the bar frame and the swing timer among them.)
	if start.everything and Shy.Pieces and Shy.Pieces.Everything then Shy.Pieces.Everything() end
	-- (The voice addon built into our quest window too. Another start after it puts back how you had it.)
	local voice = Shy.Voice
	if not (voice and voice.Here()) then return end
	if start.everything then
		if joinedWas == nil then joinedWas = voice.Joined() end
		Shy.Settings.Change("Core", "voiceJoined", true)
	elseif joinedWas ~= nil then
		Shy.Settings.Change("Core", "voiceJoined", joinedWas)
		joinedWas = nil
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
local function Wear(picks)
	local stays = false
	for _, part in ipairs(List()) do
		local on = picks[part.name]
		if on ~= nil and Put(part.name, on) then stays = true end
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
	for _, start in ipairs(STARTS) do
		if Holds(start, picks) then return start end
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
local ROW = { h = 54, seg = 252, segH = 24, top = 8, had = 10, under = 3, mark = 28 }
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
	b.seg = UI.Segmented(b, choices, function() return Choice(item, plan) end, function(i)
		if Fighting() then return end
		own = true
		Pick(item, i, plan)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		changed()
	end, { width = ROW.seg, height = ROW.segH })
	b.seg:SetPoint("TOPRIGHT", -12, -ROW.top)
	local x = 14 + ROW.mark + 12
	local words = width - x - ROW.seg - 12 - 16
	local special = item.part and SPECIAL[item.part.name]
	b.name = UI.Text(b, special and special.title or item.part and item.part.title or item.game.title, UI.TYPE.label, true, C.head)
	b.name:SetPoint("TOPLEFT", x, -(ROW.top + 2))
	b.name:SetWidth(words)
	b.name:SetWordWrap(false)
	b.say = UI.Text(b, "", UI.TYPE.note, false, C.dim)
	b.say:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -4)
	b.say:SetWidth(words)
	b.say:SetWordWrap(false)
	-- (Under where it stood as you opened setup, once you've changed it: where closing without Finish puts it back.)
	b.had = UI.Text(b, "As it was", ROW.had, false, C.good)
	b.had:SetJustifyH("CENTER")
	b:EnableMouse(true)
	b:SetScript("OnEnter", function(self) self.over = true self:Refresh() end)
	b:SetScript("OnLeave", function(self) self.over = nil self:Refresh() end)
	function b:Fit(wide)
		local room = wide - x - ROW.seg - 12 - 16
		self:SetWidth(wide)
		self.name:SetWidth(room)
		self.say:SetWidth(room)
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
		if self.at == at and self.going == going and self.was == had and self.lit == lit and self.inked == read.ink then return end
		self.at, self.going, self.was, self.lit, self.inked = at, going, had, lit, read.ink
		self.seg:Refresh()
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

-- The page: the start, then a caption a group (Shy.CATEGORIES) with its rows, a part's extras under its row while it's
-- on. Each group's caption turns all of it on (ours, where there's ours) or, once it's all on, all off (the game's, where
-- the game has one). Laid out again when the rows or what opens change.
-- bare: the window's Parts room, for a character set up already: no starts over the rows (a start is where you begin;
-- the walk has them), and the room told when it grows. Its rows are laid from the top: those in sight (the room's
-- height) as it shows, the rest a few a frame in the window's spare frames. A row, a caption and what opens under a
-- row are kept and laid again, never made twice.
local function Page(parent, width, plan, bare)
	local f = CreateFrame("Frame", nil, parent)
	f:SetWidth(width)
	f.rows, f.opens, f.starts, f.alls, f.pool = {}, {}, {}, {}, {}
	f.captions, f.unders = {}, {}
	local share = not bare and Shy.Share ~= nil and Shy.Share.Window ~= nil
	local head = bare and 0 or (PAGE.START + 8 + (share and PAGE.CODE or 14))
	local sight = bare and parent:GetHeight() or nil
	local laid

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

	-- (Laid for which rows there are, their choices, and what each opens.)
	local function Signature()
		local words = {}
		for _, group in ipairs(Shy.CATEGORIES) do
			for _, item in ipairs(Items(group.key)) do
				local pieces = item.part and Opens(item.part, plan)
				words[#words + 1] = item.key .. #Choices(item) .. (pieces and #pieces or "")
			end
		end
		return table.concat(words, " ")
	end

	local Lay
	local function Changed()
		Stale()
		f:Refresh()
		if Shy.Setup and Shy.Setup.Grew then Shy.Setup.Grew() end
		if bare then Shy.Hub.Grew() end
	end

	-- The start: three tiles across.
	local each = (width - (#STARTS - 1) * PAGE.GAP) / #STARTS
	for i, start in ipairs(bare and {} or STARTS) do
		local tile = Shy.Setup.Tile(f, each, nil, start.title, function()
			own, chosen = nil, start
			local picks = Start(start)
			for name, on in pairs(picks) do plan.features[name] = on end
			Wear(picks)
			Look(start, plan)
			Quests(start, plan)
			Redesign(start)
			Recommends(start)
			-- (Windows and bars as the start has them: our look, or redesigned too.)
			if start.look and plan.features.ShySkin then SPECIAL.ShySkin.Set(start.look) end
			-- (Unit frames as the start has them: the raid's ours with Everything alone.)
			if plan.features.ShyFrames then SPECIAL.ShyFrames.Set(start.everything and 3 or 2) end
			Claim(start, plan)
			if start.game then OursWhereOff(start.everything) end
			Changed()
		end, PAGE.START)
		Shy.Hover.Glyph(tile.glyph, start.glyph)
		tile.say:SetText(start.say)
		tile.say:SetMaxLines(2)
		tile:SetPoint("TOPLEFT", (i - 1) * (each + PAGE.GAP), 0)
		tile.start = start
		f.starts[i] = tile
	end
	f.mix = UI.Text(f, "", UI.TYPE.note, false, C.dim)
	f.mix:SetPoint("TOPLEFT", 0, -(PAGE.START + 8))
	f.mix:SetWidth(width)
	-- A friend's setup is another way to start. A code goes into a profile of its own, so the walk ends first: what
	-- you picked here goes back, as closing does.
	if share then
		f.code = UI.Button(f, "Have a code from a friend?", 190, function()
			if InCombatLockdown() then return Shy.core:Print("you can take a code once the fight is over.") end
			Shy.Setup.Close()
			Shy.Share.Window.Open("code")
		end)
		f.code:SetHeight(PAGE.CODE)
		if f.code.SetBare then f.code:SetBare(true) end
		f.code:SetPoint("TOPRIGHT", 0, -(PAGE.START + 6))
		f.mix:SetWidth(width - 200)
		f.mix:SetPoint("TOPLEFT", 0, -(PAGE.START + 6 + (PAGE.CODE - 12) / 2))
	end

	-- A group at once: every row to its last choice (ours, or on), or, once all are there, to its first (the game's, or off).
	local function All(group)
		local button
		button = UI.Button(f, "Turn all on", 104, function()
			if Fighting() then return end
			own = true
			for _, item in ipairs(button.items or {}) do
				local at = button.full and 1 or #Choices(item)
				if Choice(item, plan) ~= at then Pick(item, at, plan) end
			end
			Changed()
		end)
		button:SetHeight(22)
		if button.SetBare then button:SetBare(true) end
		f.alls[group] = button
		return button
	end

	-- What is laid, in order: a group's caption, its rows, the room under it. `upto`: the next to lay; `y`: where.
	-- (laying: Lay's own pass, which the page's Refresh follows; a kept row laid in a later turn is read then.)
	local queue, upto, y, laying = {}, 1, 0, false
	local function Queue()
		wipe(queue)
		for _, group in ipairs(Shy.CATEGORIES) do
			local items = Items(group.key)
			if #items > 0 then
				queue[#queue + 1] = { group = group, items = items }
				for _, item in ipairs(items) do queue[#queue + 1] = { item = item } end
				queue[#queue + 1] = { gap = true }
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
			y = y + PAGE.BREAK
			return true
		end
		if e.group then
			local group = e.group
			local caption = f.captions[group.key]
			if not caption and not may then return false end
			if not caption then
				caption = Shy.Hub.Caption(f, width, group.title)
				f.captions[group.key] = caption
			end
			caption:ClearAllPoints()
			caption:SetPoint("TOPLEFT", 0, -(y + 4))
			caption:Show()
			local all = f.alls[group.key] or All(group.key)
			all.items = e.items
			all:ClearAllPoints()
			all:SetPoint("RIGHT", caption, "RIGHT", 0, 0)
			all:Show()
			caption.rule:SetPoint("RIGHT", all, "LEFT", -10, 0)
			y = y + PAGE.CAPTION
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
			if cut and upto > 1 then Shy.HubTurn() end
			local may = not stop or (seen and y < sight) or debugprofilestop() < stop
			if not One(queue[upto], may) then break end
			upto = upto + 1
		end
		local tall = math.max(1, y)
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
		for _, caption in pairs(f.captions) do caption:Hide() end
		for _, open in pairs(f.unders) do open:Hide() end
		for _, row in pairs(f.pool) do row:Hide() end
		for _, button in pairs(f.alls) do button:Hide() end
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
		Shy.HubWarm(Warm, false, bare and "parts" or nil)
	end

	function f:Refresh()
		Forget()   -- (the game's list read once for the whole page)
		self.readAt = read.stamp
		if Signature() ~= laid then Lay() end
		for _, row in ipairs(self.rows) do row:Refresh() end
		for _, open in ipairs(self.opens) do open:Refresh() end
		-- (None of the starts as it stands: your own.)
		local at = Which(plan.features)
		for _, tile in ipairs(self.starts) do tile:Paint((at or STARTS[1]) == tile.start) end
		local named = Named(plan.features)
		local mix = (bare or at or #named == 0) and "" or ("Your own mix: %d of ours on. Pick Recommended to start again."):format(#named)
		if self.mixed ~= mix then
			self.mixed = mix
			self.mix:SetShown(mix ~= "")
			self.mix:SetText(mix)
		end
		for _, all in pairs(self.alls) do
			local full = true
			for _, item in ipairs(all.items or {}) do
				if Choice(item, plan) ~= #Choices(item) then full = false end
			end
			if all.full ~= full then all.text:SetText(full and "Turn all off" or "Turn all on") end
			all.full = full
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
	if Shy.HubBriefStale then Shy.HubBriefStale("parts") end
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
function Shy.Parts.Row(parent, width, key)
	local item = Item(key)
	if not item then return nil end
	return Row(parent, width, item, now, function()
		Stale()
		Shy.Settings.Refresh()
	end)
end

-- The window's Parts room: the page itself, each pick kept as it is made.
Shy.HubSection("parts", function(page, top)
	local f = Page(page, page.width, now, true)
	Shy.HubPlace(page, f, top)
	-- (Read again only once something it shows may have changed: Stale.)
	return f, function()
		if f.readAt ~= read.stamp then f:Refresh() end
	end
end)
-- (Made while the window is open, its rows a few a turn: it comes up at once.)
if Shy.HubAhead then Shy.HubAhead("parts") end

-- How many of ours are on: asked again once stale (Stale), as a part loads, comes or goes.
Shy.HubBrief("parts", function()
	if Walk() then return nil end
	if not live.tally then
		live.tally = #Named(Live().features)
		live.said = live.tally == 0 and "Nothing of ours on" or (live.tally .. " on")
	end
	return live.said
end, true)
Shy:On("SHY_ADDON_LOADED", function() Stale() end)

-- (The window closed: where each row stands when it next opens is its "As it was". A walk keeps its own.)
Shy:On("SHY_HUB_CLOSED", function()
	if not Shy.Setup.IsOpen() then first, own, chosen = nil, nil, nil end
	Stale()
end)

Shy.Setup.Step({
	id = "features", order = 2, title = "Start", glyph = "options", guided = true,
	ask = "What would you like?",
	lead = "Start from one of these, then change anything. Each shows up as you pick it, and opens out with what you can set.",
	offered = function() return #Shown() > 0 end,
	brief = function(plan)
		local start = Which(plan.features)
		if start then return start.title end
		local names = Named(plan.features)
		if #names == 0 then return "Nothing yet" end
		return #names == 1 and names[1] or (#names .. " on")
	end,
	-- (One always there, the console, comes in as setup opens if it isn't yet: it changes nothing until its page is used.)
	Plan = function(plan)
		plan.features = {}
		for _, part in ipairs(List()) do
			if part.always and not part.on and not Shy.Bare() then Put(part.name, true) end
			plan.features[part.name] = part.always or part.on
		end
		-- (A first setup starts where its start stands, the game settings it brings with it. Set up already: yours
		-- since are left alone.)
		local at = not Shy.Setup.Done() and Which(plan.features)
		if at then Claim(at, plan) end
	end,
	Build = function(parent, width, plan) return Page(parent, width, plan) end,
	Lines = function(plan)
		local names = Named(plan.features)
		local lines = {}
		if #names == 0 then
			lines[1] = { text = "Nothing of ours on yet", sub = "The game as it is. Turn any of it on later under Features." }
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
	Run = function(plan)
		first, own, chosen, joinedWas = nil, nil, nil, nil   -- (kept: the next setup takes what stands then)
		-- (A piece's row is a setting, the profile's: a first Finish goes to a profile of its own, and it follows.)
		local rows
		for _, game in ipairs(GAMES) do
			if game.piece and Offered(game) then
				rows = rows or {}
				rows[game.key] = Shy.Settings.Value(game.piece.addon, game.piece.key) == true
			end
		end
		if rows and plan.profile and Shy.Setup.Act(plan) ~= "stay" then Shy.Setup.Wait("features", rows) end
		return Wear(plan.features)
	end,
	Later = function(rows)
		for _, game in ipairs(GAMES) do
			if game.piece and rows[game.key] ~= nil and Offered(game) then
				Shy.Settings.Change(game.piece.addon, game.piece.key, rows[game.key])
			end
		end
	end,
	Wear = function(plan) Wear(plan.features) end,
	Worn = function()
		local kept = {}
		for _, part in ipairs(List()) do kept[part.name] = part.on end
		-- (Everything as it stood before setup put anything on this time, taken anew: closing without Finish puts it back,
		-- the parts Set it up brought in with the rest.)
		kept.fight = Afresh()
		for _, part in ipairs(List()) do
			if not part.always and kept.fight.parts[part.name] ~= nil then kept[part.name] = kept.fight.parts[part.name] end
		end
		return kept
	end,
	-- (One brought in can't leave until a reload: the reload is asked for. moving: Finish switched profile. What is
	-- on is the character's, not the profile's: it stays as picked.)
	PutBack = function(kept, moving)
		if moving then return end
		Restore(kept.fight)
		first, own, chosen, joinedWas = nil, nil, nil, nil
		if Wear(kept) then Shy.Reload("A quick reload puts the rest of your game back.", true) end
	end,
})

-- The parts the recommended start holds (X-Shy-Default), brought in as a character starts setup: on by default,
-- yours to turn off on this page.
function Shy.Setup.Defaults()
	before, own, chosen = Raw(), nil, STARTS[2]   -- (what stood before Set it up: "As it was", and what closing without Finish puts back)
	local picks = Start(STARTS[2])
	for name, on in pairs(picks) do
		if on then Put(name, true) end
	end
	Look(STARTS[2], nil)
	Quests(STARTS[2], nil)
	Recommends(STARTS[2])
	SPECIAL.ShySkin.Set(STARTS[2].look)
	-- (What you see in a fight is left as you have it: it changes only as you pick on the page, or a start there.)
end
