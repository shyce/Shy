-- ShyKeys: What a key does: a class's jobs, their macros, and what the bags hold
-- (Shy.Keys is written across this folder's files, in the order the TOC lists them.)

local ADDON, ns = ...


-- A class's keys, laid out once for every level. Each key has a job (Strike, Wall, Potion, ...) and each job is
-- a macro of the character's own that chooses the ability by stance and by what has been learned. A job is put
-- on its key when it has something to do (one of its spells is known, or the bags hold what it uses) and not
-- before, so no key stands empty; from then on its ability changes by itself as more is trained. What stood
-- on a button before is remembered, and one press puts it all back. A class addon gives its jobs; this lays
-- them out the same way for every class.
--
--   Shy.Keys.Apply(addon, jobs, opts)   writes the macros of the jobs that have something to do, puts each on the
--                                       action button its key presses, and binds the keys that press nothing yet
--                                       (the stance bar's first buttons on 1 2 3 for a class that has one:
--                                       opts.stances; and a job's spare button). Only a macro made here is
--                                       rewritten: one of the player's by the same name is left alone and named.
--                                       Out of a fight.
--                                       -> { placed, waiting, bound, left = { { job, why } }, new = { job }, learns }
--                                       Apply(addon, jobs, opts, only): every surface laid out (the keyboard, the
--                                       gamepad), or only "keys" or "pad"; -> the keyboard's result, its pad the
--                                       gamepad's (or the gamepad's alone)
--   Shy.Keys.Revert(addon)              the macros made here go, and every button and key is as it was before
--                                       the first layout.  -> { put, lost } (buttons put back; ones that couldn't be)
--                                       Revert(addon, "keys" | "pad"): that surface alone, the other kept laid out
--   Shy.Keys.Run / Shy.Keys.Back        the same two, said in chat. Run(addon, jobs, opts, asked, "force"): every
--                                       key laid out, even ones you kept or moved. Run(..., "pad"), Back(addon, "pad"):
--                                       the gamepad's buttons
--   Shy.Keys.Watch(addon, jobs, opts)   from then on: a job comes to its key when it first has something to do
--                                       (said in chat), a job from the bags follows what the bags hold, and the
--                                       whole layout follows the talent build
--   Shy.Keys.Has(addon, surface)        whether this character's keys are laid out (the keyboard; "pad"; "any")
--   Shy.Keys.List(jobs, opts, addon)    every key and what it does, as text (addon: one you moved, where it is)
--   Shy.Keys.Text(job)                  a job's macro as it would be written now, or nil
--   Shy.Keys.Bags()                     the best of each kind of supply in the bags now: kind -> item
--   Shy.Keys.At(jobs, opts, level, addon)   the keys as they would stand at a level: job -> { key, name, icon, ... }
--   Shy.Keys.Story(jobs, opts, addon)   every level's keys, what changes at each, and each key's abilities by level
--                                       At, Story and Play take "pad" last: the gamepad's spots instead
--   Shy.Keys.Viewing() / SetView(view)  what the room and the guide draw: "pad", else the way you move
--   Shy.Keys.Panel(parent, width)       the keys' controls for this character's class: lay out, put back, follow the
--                                       build, and the keys drawn on two hands at any level (Keys.WIDE across).
--                                       On the hub's page, and on a class addon's own.
--
-- A job: name (the macro's, it stands under the button), key, what (the job in words), spare (the button its key
-- is bound to when the key presses nothing), and either its lines, naming spells by ID in braces ("/cast {78}":
-- written as the game's own names), or supply = { kind, ... } (food, drink, potion, mana, rage, energy, bandage,
-- healthstone, soulstone, managem): the best of each kind in the bags that the character can use, one line a
-- kind; me = true uses it on yourself, friend = true on a friend or you, over = true on the friend the mouse is
-- on, else you; turns = true uses one a press, in the order of its kinds (a healthstone, then the potion); lines
-- beside a supply come after it (the spell that makes one). item = true: the job stands as the item itself, no
-- macro (the first of its kinds the bags hold): its button shows the item and how many you have. hand = a spell:
-- the supply isn't used, it is handed to that spell (a hunter's Feed Pet, which waits for the food: Keys.Hand).
-- live = true: the class addon changes the job's lines as things change (a hunter's dead pet), then calls
-- Keys.Follow, and its macro is written again (after a fight, if in one).
-- An ability stands on one key: a job that could only cast what earlier jobs already have waits
-- (shared = true: it stands all the same, as an attack key named for a strike). early = a key (asdfEarly: for
-- ASDF): the easy key it stands on until that key's own job arrives (it made way there for the stop, which
-- comes later). stay = true: it never stands in on an easy key (a summon, a long buff on the number row).
-- A job's by = { [build id] = job } is what its key does for that talent build instead (no key of
-- its own); a macro made for a job the build doesn't have is deleted, so a class stays within a character's
-- macros. builds = { [build id] = true }: the job is there for those builds alone, and with no build it isn't (a
-- talent one build takes, whose key another build's job or a racial has).
-- On the gamepad (a surface of its own, laid only when you ask for it): pad = a spot ("RT+FBOTTOM", "2:LT+DUP":
-- Keys.PAD), or false for no button; without one the job takes its keyboard key's spot (Keys.PadOf). upkeep = true:
-- that derived spot is on page 2 (what you keep up, out of a fight). padEarly = a spot: as early, on the gamepad
-- (without it, early's own spot). A build's own job may name its own (pad, padEarly; false for none), else the job's.
-- opts: build (a function: the build's id and name; Shy.Keys.Build asks ShyCore), forms (the stances whose
-- page of the main bar gets the job too) with plain (and the bar's own page: a class not always in a form),
-- knows (a spell the class always has, to ask whether macros can tell what is learned), stances (what 1 2 3
-- are, in words), list (the command that lists the keys), keep (what to stay in on the stance bar, by build: { plain =
-- { spell, ... }, [build id] = { spell, ... } }, the first of a list you have counts; any rank, by name) and keeps
-- (what one is called: "aura", "stance", "form").
--
-- Laid out, the keys are yours: a key's ability you move to another button (or take off the bars) stays where
-- you put it from then on, and is moved no more; put it back where it was and it follows the layout again. An
-- ability the layout tidied away and you put back on a bar stays too. Putting the keys back leaves what you put
-- on a button since, and a key you bound to something else since.
--
-- Nothing of yours is lost to a layout: your own button for an ability or a kind of item a key now holds is
-- taken off and remembered; anything else a job takes a button from (a racial, a trinket, a macro of yours)
-- moves to a free button, and goes back where it was when the keys are put back.
--
-- addon.db holds, by character: keysMade (the macros made here), keysBuild (the build last laid out) and
-- keysBefore (what was on each button and key before, and where each macro was put and where you moved it).
-- Name the three in the addon's `keep`.
--
-- Your hotkeys are a choice of their own (Keys.Mode: "shy" or "own"), made before anything changes:
--   Keys.Board(opts, scheme)         the keys a layout is made for: key -> binding, and the keys in order
--   Keys.Hotkeys.Plan(opts)          what setting them would change now, with nothing done
--   Keys.Hotkeys.Take / Back / On    set them, put every one back as it was, whether they are set
--   Keys.Lay(addon, jobs, opts)      the hotkeys as picked, then Apply; Keys.Unlay(addon): Revert, then the hotkeys back
--                                    (Lay(..., "pad"), Unlay(addon, "pad"): the gamepad alone, no hotkey touched;
--                                    Unlay(addon, "all"): both)
--   Keys.SetMode(mode)               picks; with keys laid out it is done at once
-- See "Your hotkeys" below.

local ADDON, ns = ...
local Shy = Shy
local UI = Shy.UI

local Keys = {}
Shy.Keys = Keys

-- What this addon keeps, account-wide and by profile: hotkeys (the board's state, the keys you keep and what
-- you picked), keysMove (how you move), keysGuide (the guide left on screen), keysLog (the bindings' log), and
-- by character keysBefore/keysMade/keysBuild, which are the class addon's own. Asked for as it is used: the
-- saved settings are only there from this addon's own load.
local function DB() return ns.T and ns.T.db end

local ICON = 134400          -- the question mark: the game then shows what the macro will cast or use
local LONGEST = 255          -- characters a macro holds
local FORM_KEYS = 3          -- the stance bar's buttons that get a key: 1 2 3
local SOON = 1               -- seconds after spells change before the keys are looked at again
local LAYOUT = 4             -- a layout's make (keysBefore.layout): 2 puts macros by their names; 3 has a key for each
                             -- thing in the bags, what you stay in on 1 2 3 and your people's abilities; 4 has the
                             -- number row on the two flyouts, and what you stay in there as the spell itself
local NAMED = 2              -- the make from which a macro off its button was moved by you

local watched = {}           -- { addon, jobs, opts, waiting }: the class whose keys are followed (Keys.Watch)

-- Your hotkeys: the two side bars the number row presses (the left flyout's with a plain key, the right flyout's
-- with Shift: their bindings), the board's rows as a hand meets them, and what moves you sideways (a side key that
-- turns you is left turning you).
local HOT = {
	plain = "MULTIACTIONBAR4BUTTON", bar = "MULTIACTIONBAR3BUTTON",
	rows = { "1234567890-=", "QWERT", "ASDFG", "ZXCVB" }, mouse = { "BUTTON4", "BUTTON5" },
	sides = { STRAFELEFT = true, STRAFERIGHT = true, TURNLEFT = true, TURNRIGHT = true },
	never = 9,               -- a place no stance bar has: a macro's "[stance:9]" is never so
	feeds = 15,              -- levels under a pet's that food still feeds it well
	stories = {}, told = 0, tells = 4,   -- the stories kept (Keys.Story), how many, and the most
	-- What a hand reaches for without looking: a key of yours that does one of these is listed first, and in gold,
	-- before the hotkeys take it (so is one that casts, uses or clicks something of yours).
	musts = { TOGGLEAUTORUN = true, STARTAUTORUN = true, JUMP = true, TOGGLERUN = true, MOVEANDSTEER = true,
		MOVEFORWARD = true, MOVEBACKWARD = true, STRAFELEFT = true, STRAFERIGHT = true, TURNLEFT = true, TURNRIGHT = true,
		SITORSTAND = true, OPENALLBAGS = true, TOGGLEBACKPACK = true, TOGGLEWORLDMAP = true, TOGGLEMINIMAP = true,
		TOGGLECHARACTER0 = true, TOGGLESPELLBOOK = true, TOGGLETALENTS = true, TOGGLEQUESTLOG = true,
		INTERACTTARGET = true, INTERACTMOUSEOVER = true, TARGETNEARESTENEMY = true, TARGETNEARESTFRIEND = true,
		TOGGLEGAMEMENU = true, OPENCHAT = true, REPLY = true },
	named = 10,              -- the most of those named in a chat line before "and N more"
	-- What moves you: the board's keys do that, so nothing of it moves to Ctrl + its key (Hot.HomeOf).
	moving = { MOVEFORWARD = true, MOVEBACKWARD = true, STRAFELEFT = true, STRAFERIGHT = true, TURNLEFT = true,
		TURNRIGHT = true, MOVEANDSTEER = true },
	home = "CTRL-",          -- where what a key did goes: Ctrl + that key
	homeElse = "ALT-",       -- or Alt + it, where Ctrl + it does something already (Ctrl + V: all nameplates)
	step = 22, stepGap = 10, -- a step of the keys' page: its number's plate, and the room after it
	followGap = 12, buttons = 12 + 24 + 12 + 20,   -- the button under the choices, and Follow my talents under it
	steer = { STRAFELEFT = "TURNLEFT", STRAFERIGHT = "TURNRIGHT" },   -- the turn each side key did before it strafed
	-- Keys the hand on the board can't reach: strafing there is no strafing for it, so the side keys strafe anyway.
	away = { LEFT = true, RIGHT = true, UP = true, DOWN = true },
	-- Picking a key in the list: a key held with another is no key of its own; the mouse's other buttons are keys.
	metas = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, LMETA = true, RMETA = true },
	mice = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" },
}

-- The bars a key can press a button of: the binding's name -> the bar's page (the main bar has none of its own).
local PAGES = {
	MULTIACTIONBAR1BUTTON = BOTTOMLEFT_ACTIONBAR_PAGE,
	MULTIACTIONBAR2BUTTON = BOTTOMRIGHT_ACTIONBAR_PAGE,
	MULTIACTIONBAR3BUTTON = RIGHT_ACTIONBAR_PAGE,
	MULTIACTIONBAR4BUTTON = LEFT_ACTIONBAR_PAGE,
}

-- What is in the bags, by the spell it casts: a kind -> spells of that name (any rank of food is "Food").
local SUPPLIES = {
	food = { 433, 1248377 },
	drink = { 430, 1249906 },
	potion = { 439, 21393 },
	mana = { 437 },
	rage = { 6612, 6613, 17528 },
	energy = { 9512 },
	bandage = { 746 },
	healthstone = { 6262, 6263, 5720, 5723, 11732 },
	soulstone = { 20707 },
	managem = { 5405 },
	-- A rogue's poisons: the quick one for the main hand, the others for the off hand.
	instant = { 8679, 8686, 8688, 11338, 11339, 11340 },
	venom = { 2823, 2824, 11355, 11356, 25351, 3408, 5761, 8693, 11399, 13219, 439465, 439464, 458821, 1214171, 439462 },
	-- What a hunter's pet eats (told by the pet's diet, not by a spell: this one is the key's picture).
	petfood = { 6991 },
}
local EMPTY = {}
local kinds              -- spell name -> kind
local loading = {}       -- item -> true: asked of the game, its answer still to come (Keys.Watch looks again then)

local function Kinds()
	if kinds then return kinds end
	kinds = {}
	for kind, spells in pairs(SUPPLIES) do
		for _, id in ipairs(spells) do
			local name = C_Spell.GetSpellName(id)
			if name then kinds[name] = kind end
		end
	end
	return kinds
end

-- The kind an item is (food, drink, ...), or nil: something you use up, told by the spell it casts (a belt
-- that casts "Rage" is no rage potion). One the game hasn't loaded yet is asked for.
local function Kind(item)
	local _, _, _, _, _, class = C_Item.GetItemInfoInstant(item)
	if class ~= Enum.ItemClass.Consumable then return nil end
	local spell = C_Item.GetItemSpell(item)
	if not spell then
		if not loading[item] and not C_Item.IsItemDataCachedByID(item) then
			loading[item] = true
			C_Item.RequestLoadItemDataByID(item)
		end
		return nil
	end
	return Kinds()[spell]
end
Keys.Kind = Kind

-- The best of each kind in the bags that the character is of a level to use: kind -> item. The best is the one
-- that asks the highest level, where what was conjured counts CONJURED levels higher: it costs nothing and is
-- gone when you log out, so a mage's water goes first against what you bought a tier up (Conjured Fresh Water
-- before Melon Juice), and what you bought is left for when it runs out. Two tiers down it is too weak to.
-- Of two the same, the better made.
local CONJURED = 10
local function Bags()
	local best, rank = {}, {}
	local level = UnitLevel("player")
	local conjured = Shy.KeyConjured or EMPTY
	-- What your pet eats (a hunter's, with its pet out): the diets the game says it has, by their place. Only
	-- once you know Feed Pet: a hunter has a pet a quest or two before the trainer teaches it, and till then
	-- there is nothing to feed it with.
	local food, eats = Shy.KeyPetFood, nil
	local feed = food and C_Spell.GetSpellName(SUPPLIES.petfood[1])
	local diets = feed and SecureCmdOptionParse("[known:" .. feed .. "] 1; 0") == "1" and C_PetInfo.GetPetFoodTypes()
	if diets and #diets > 0 then
		eats = {}
		for id, name in ipairs(food.names) do
			for _, diet in ipairs(diets) do
				if diet == name then eats[id] = true end
			end
		end
	end
	local enough = (tonumber(UnitLevel("pet")) or 0) - HOT.feeds
	for bag = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local item = C_Container.GetContainerItemID(bag, slot)
			if item and eats and eats[food.items[item] or 0] then
				local _, _, _, _, need = C_Item.GetItemInfo(item)
				need = need or 0
				if need <= level then
					-- (the plainest food that still feeds a pet of its level well: the good food is yours; else the best)
					local value = need >= enough and -need or need - 1000
					if not rank.petfood or value > rank.petfood then best.petfood, rank.petfood = item, value end
				end
			end
			local kind = item and Kind(item)
			if kind then
				local _, _, _, worth, need = C_Item.GetItemInfo(item)
				need = need or 0
				if need <= level then
					local value = (need + (conjured[item] and CONJURED or 0)) * 10000 + (conjured[item] and 5000 or 0) + (worth or 0)
					if not rank[kind] or value > rank[kind] then best[kind], rank[kind] = item, value end
				end
			end
		end
	end
	return best
end
Keys.Bags = Bags

-- A spell that waits for an item out of your bags (Feed Pet waits for the food): a button of the game's own
-- secure make that casts it and then gives it the item where it lies, as a click on the item in your bags would.
-- A macro's "/use" won't do: with the spell waiting it uses the item on you all the same (you ate the pet's
-- food), and with the spell not cast it does too. This gives the item only to a spell that is waiting for one.
-- Returns the button's name for a macro's "/click". The item's place is found again whenever the bags change,
-- out of a fight (in one its place is kept: the game lets nothing here change then).
local hands = {}
local function Lies(item)
	for bag = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			if C_Container.GetContainerItemID(bag, slot) == item then return bag, slot end
		end
	end
end
local function Handed(hand)
	if InCombatLockdown() then return end
	local bag, slot
	if hand.item then bag, slot = Lies(hand.item) end
	hand:SetAttribute("target-bag", bag)
	hand:SetAttribute("target-slot", slot)
end
function Keys.Hand(spell, item)
	local name = "ShyKeysHand" .. spell
	local hand = hands[spell]
	if not hand then
		if InCombatLockdown() then return name end   -- (made after the fight: the keys are written again then)
		hand = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
		-- (A macro's click is a release: it counts whatever "cast on key down" is set to.)
		hand:RegisterForClicks("AnyUp", "AnyDown")
		hand:SetAttribute("useOnKeyDown", false)
		hand:SetAttribute("type", "spell")
		hand:SetAttribute("spell", spell)
		hand:RegisterEvent("BAG_UPDATE_DELAYED")
		hand:RegisterEvent("PLAYER_REGEN_ENABLED")
		hand:SetScript("OnEvent", Handed)
		hands[spell] = hand
	end
	hand.item = item
	Handed(hand)
	return name
end

-- A macro's text: its spells named, or its supplies as the bags hold them. nil when the game can't name a
-- spell yet or the text is longer than a macro holds.
function Keys.Text(job, best)
	local lines = job
	if job.make then
		lines = job.make()
		if not lines then return nil end
	elseif job.supply then
		best = best or Bags()
		local use = job.friend and ("/use " .. Keys.FRIEND .. " item:%d") or job.over and "/use [@mouseover,help,nodead][@player] item:%d"
			or job.me and "/use [@player] item:%d" or "/use item:%d"
		lines = { job.show or "#showtooltip" }
		local held = {}
		for _, kind in ipairs(job.supply) do
			if best[kind] and not (job.only and #held > 0) then held[#held + 1] = best[kind] end
		end
		if job.hand then
			-- (handed to its spell, never used: with none in the bags the spell is cast and waits for you to pick)
			lines[#lines + 1] = "/click " .. Keys.Hand(job.hand, held[1])
		elseif job.turns and #held > 1 then
			-- One a press, in turn (a healthstone, then the potion: each has its own cooldown, and one press
			-- shouldn't spend both); the end of the fight starts it over.
			for i, item in ipairs(held) do held[i] = "item:" .. item end
			lines[#lines + 1] = "/castsequence reset=combat " .. table.concat(held, ", ")
		else
			for _, item in ipairs(held) do lines[#lines + 1] = use:format(item) end
		end
		-- Its own lines come after: what makes one when the bags hold none (a warlock's stones).
		for _, line in ipairs(job) do lines[#lines + 1] = line end
	end
	local whole = true
	-- A stance named by its spell ("[stance:{768}]") is written as its place on your stance bar, so the macro
	-- asks for the form you have there whatever you skipped; one the bar doesn't hold is a place it never has.
	-- ("{9634|5487}": whichever of them the bar holds, a form and the one that replaces it.)
	local at
	local function Place(ids)
		at = at or Keys.Stances() or HOT.stances or EMPTY
		for id in ids:gmatch("%d+") do
			local name = C_Spell.GetSpellName(tonumber(id))
			if name and at[name] then return tostring(at[name]) end
		end
		return tostring(HOT.never)
	end
	local text = table.concat(lines, "\n"):gsub("(stance:)([%d/{}|]+)", function(word, places)
		return word .. (places:gsub("{([%d|]+)}", Place))
	end)
	text = text:gsub("{(%d+)}", function(id)
		local name = C_Spell.GetSpellName(tonumber(id))
		if not name then whole = false end
		return name or ""
	end)
	if whole and #text <= LONGEST then return text end
end

-- Lines a class's jobs are written with.
-- A heal or a blessing's target: the friend the mouse is on, else the friend targeted, else you.
Keys.FRIEND = "[@mouseover,help,nodead][help,nodead][@player]"
Keys.OTHER = "[@mouseover,help,nodead][help,nodead]"   -- (a friend, never you)
-- A raise's target: the dead friend the mouse is on, else the one targeted, else nobody, so the game gives you its
-- glowing hand and you click who to raise (a body whose owner has let go of it is reached no other way).
Keys.DEAD = "[@mouseover,help,dead][help,dead][@none]"

-- A spell for a friend, and the one it stands in for until it is learned: "/cast (friend) New; (friend) Old".
function Keys.Grows(new, old)
	local known = ("[known:{%d},@mouseover,help,nodead][known:{%d},help,nodead][known:{%d},@player]"):format(new, new, new)
	return ("/cast %s {%d}; %s {%d}"):format(known, new, Keys.FRIEND, old)
end

-- Whichever one of several spells is known (asked by ID, so a long list fits a macro).
function Keys.Either(spells)
	local parts = {}
	for i, id in ipairs(spells) do
		parts[i] = (i < #spells and "[known:%d] {%d}" or "{%d}"):format(id, id)
	end
	return "/cast " .. table.concat(parts, "; ")
end

-- The bags' keys, the same on every class: with Shift on the bottom row, Eat, Drink, Bandage, Healing, and the
-- class's own potion. Added to a class's jobs, after its own.
--   spec.drink    a class with mana drinks: one without has nothing on Shift + X, so the row reads the same on
--                 every character
--   spec.stone    a healthstone someone gave you comes before the potion (not for the class that makes them on
--                 a key of its own)
--   spec.potion   { name, kind, what }: the class's own (mana, rage, energy)
--   spec.with     { [job name] = { field = value } }: a class's own fields on one of these (a gamepad spot, upkeep)
-- Eat and Drink stand on page 2's d-pad on the gamepad: out of a fight.
function Keys.Carried(jobs, spec)
	local function Add(job)
		job.asdf = job.key
		for field, value in pairs(spec.with and spec.with[job.name] or EMPTY) do job[field] = value end
		jobs[#jobs + 1] = job
	end
	Add({ name = "Eat", key = "SHIFT-Z", pad = "2:DUP", what = "Eat your best food", supply = { "food" }, item = true })
	if spec.drink then
		Add({ name = "Drink", key = "SHIFT-X", pad = "2:DRIGHT", what = "Drink your best water", supply = { "drink" }, item = true })
	end
	Add({ name = "Bandage", key = "SHIFT-C", what = "Bandage the friend under your mouse, or yourself", supply = { "bandage" }, over = true })
	if spec.stone then
		Add({ name = "Healing", key = "SHIFT-V", what = "A healthstone if you carry one, then your best healing potion",
			supply = { "healthstone", "potion" }, turns = true })
	else
		Add({ name = "Healing", key = "SHIFT-V", what = "Drink your best healing potion", supply = { "potion" }, item = true })
	end
	if spec.potion then
		Add({ name = spec.potion.name, key = "SHIFT-B", what = spec.potion.what, supply = { spec.potion.kind }, item = true })
	end
	return jobs
end
Keys.MANA = { name = "Mana", kind = "mana", what = "Drink your best mana potion" }

-- Who you are, for what your people alone can do: the race's ID (two peoples share a name in the game's files).
local function Race()
	local _, _, id = UnitRace("player")
	return id
end

-- Your mount, as a macro's lines, and its picture: a favorite first, and of those one you can ride here; nil with
-- none. Pressed again it gets you off. (A job's make = a function that gives its lines so: it stands once it has any.)
-- Mounts are the account's: another class's own (a paladin's warhorse) is collected on every character, and the
-- game doesn't hide it. Data/ClassMounts.lua says whose each such mount is. Only one you can ride counts: here, or
-- once you're out of doors. Below riding level none is, and the key waits (the keys look again as you level).
-- Cache the selected mount macro until mount collection, usability, level, zone, spells, or key layout changes.
local mountCache = { dirty = true }
local function InvalidateMount()
	mountCache.dirty = true
end
do
	local watch = CreateFrame("Frame")
	for _, event in ipairs({ "NEW_MOUNT_ADDED", "MOUNT_JOURNAL_USABILITY_CHANGED", "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA" }) do
		watch:RegisterEvent(event)
	end
	watch:SetScript("OnEvent", InvalidateMount)
	Shy:On("SHY_SPELLS", InvalidateMount)
end

local function Mount()
	local class = select(2, UnitClass("player"))
	local level = UnitLevel("player")
	local gen = Keys.gen or 0
	if not mountCache.dirty and mountCache.class == class and mountCache.level == level and mountCache.gen == gen then
		return mountCache.lines, mountCache.icon
	end
	local pick, name, icon, worth
	for i, id in ipairs(C_MountJournal.GetMountIDs()) do
		if i % 32 == 0 then
			if ns.Pause then ns.Pause() elseif Shy.HubTurn then Shy.HubTurn() end
		end
		local called, _, picture, _, usable, _, favorite, _, _, hidden, collected = C_MountJournal.GetMountInfoByID(id)
		if collected and not hidden then
			local whose = ns.ClassMounts and ns.ClassMounts[id]
			if not whose or whose[class] then
				local value = (favorite and 2 or 0) + (usable and 1 or 0)
				if not worth or value > worth then
					local rides = usable or C_MountJournal.GetMountUsabilityByID(id, false) == true
					if rides then
						pick, name, icon, worth = id, called, picture, value
						if worth == 3 then break end
					end
				end
			end
		end
	end
	local lines
	if pick then
		lines = { "#showtooltip " .. name, ("/run if IsMounted() then Dismount() else C_MountJournal.SummonByID(%d) end"):format(pick) }
	else
		icon = nil
	end
	mountCache.dirty, mountCache.class, mountCache.level, mountCache.gen = false, class, level, gen
	mountCache.lines, mountCache.icon = lines, icon
	return lines, icon
end

-- Your people's two abilities, and your mount on Shift + 3 (page 1's d-pad left on the gamepad). Added to a class's
-- jobs; a job's race = { [race ID] = job } is what its key does for that people (a people with none has no job).
-- Shy.KeyRacials: race -> its two, each { spell, its name on a key, kind = "answer" | "burst" | "utility", and a
-- class's own spell where it has one: CLASS = spell }.
--   Keys.People(jobs, spots)   spots: where this class puts each kind of racial, and any one racial by its spell
--     (the first ID, or the class's own), and the mount. Each entry has a job's fields: key, asdf, pad, early,
--     asdfEarly, padEarly; by = { [build] = the same fields | false } (a build's own place, or none);
--     over = "Job": this race's racial takes that job's key (for every other people the job is as it was).
--     A racial goes to its spell's entry if there is one, else its kind's; a kind's spot taken already (two of one
--     kind) or not given: the first free of answer, burst, utility; none: its place with no spots at all (the first
--     on Shift + 1, the second on Shift + 2). spots.mount: the mount's own fields.
-- One job a spot, its race table holding each people's racial there (a people has at most one racial on a spot):
-- with no spots, the two of today ("Racial" on Shift + 1, "Racial 2" on Shift + 2). Laid out, a job takes its
-- people's racial's own name. A racial always stays on its own key (stay = true, whatever the spot says): it never
-- stands in on an easy key and then moves.
Keys.KINDS = { "answer", "burst", "utility" }
local FALLBACK = { { key = "SHIFT-1", asdf = "SHIFT-1", stay = true }, { key = "SHIFT-2", asdf = "SHIFT-2", stay = true } }
local SPOT_FIELDS = { "key", "asdf", "pad", "early", "asdfEarly", "padEarly", "stay", "upkeep" }
function Keys.People(jobs, spots)
	spots = spots or EMPTY
	local mount = { name = "Mount", key = "SHIFT-3", asdf = "SHIFT-3", stay = true,
		what = "Your mount, a favorite first. Press again to dismount", make = Mount }
	for field, value in pairs(spots.mount or EMPTY) do mount[field] = value end
	jobs[#jobs + 1] = mount
	local class = select(2, UnitClass("player"))
	local byName = {}
	for _, job in ipairs(jobs) do byName[job.name] = job end
	local made, order = {}, {}   -- entry -> its job; and the jobs in the order made
	local races = {}
	for id in pairs(Shy.KeyRacials or EMPTY) do races[#races + 1] = id end
	table.sort(races)
	-- (each people's two placed first, the first of each pair before any second, so the jobs keep that order)
	local placed = {}            -- race -> n -> entry
	for _, id in ipairs(races) do
		local pair, taken = Shy.KeyRacials[id], {}
		placed[id] = {}
		for n = 1, 2 do
			local racial = pair[n]
			local cast = racial[class] or racial[1]
			local entry = spots[cast] or spots[racial[1]]
			if not entry or taken[entry] then
				entry = nil
				local first = spots[racial.kind]
				if first and not taken[first] then entry = first end
				for _, kind in ipairs(Keys.KINDS) do
					if not entry and spots[kind] and not taken[spots[kind]] then entry = spots[kind] end
				end
			end
			entry = entry or FALLBACK[n]
			taken[entry] = true
			placed[id][n] = entry
		end
	end
	for n = 1, 2 do
		for _, id in ipairs(races) do
			local racial, entry = Shy.KeyRacials[id][n], placed[id][n]
			local cast = racial[class] or racial[1]
			-- (the spell itself on its button, no macro: its lines say what it casts, for what is learned and shown)
			local own = { name = racial[2], what = racial[2], spell = cast, "#showtooltip", ("/cast {%d}"):format(cast) }
			local over = entry.over and byName[entry.over]
			if over then
				over.race = over.race or {}
				over.race[id] = own
				for _, by in pairs(over.by or EMPTY) do
					if by then
						by.race = by.race or {}
						by.race[id] = own
					end
				end
			else
				local job = made[entry]
				if not job then
					-- (named by its people's racial as it is laid out; this name only tells the spots apart)
					job = { name = #order == 0 and "Racial" or ("Racial " .. (#order + 1)), what = "Your racial ability", race = {} }
					for _, field in ipairs(SPOT_FIELDS) do job[field] = entry[field] end
					-- (a racial never stands in on an easy key: it would move once that key's job is learned)
					job.stay = true
					if entry.by then
						job.by = {}
						for build, fields in pairs(entry.by) do
							if fields then
								local copy = { race = job.race }
								for _, field in ipairs(SPOT_FIELDS) do copy[field] = fields[field] end
								copy.stay = true
								job.by[build] = copy
							else
								job.by[build] = false
							end
						end
					end
					made[entry] = job
					order[#order + 1] = job
				end
				job.race[id] = own
			end
		end
	end
	for _, job in ipairs(order) do jobs[#jobs + 1] = job end
	return jobs
end

-- What you stay in (a stance, a form, an aura) on 1 2 3: the spell itself on the left flyout's first buttons,
-- a second place for what the game's own bar of them holds. Added to a class's jobs. modes = { plain = { mode,
-- ... }, [build id] = { ... } }: a mode is { name = "Bear Form", spell, ... } (the first of its spells you know
-- stands there), a build's list is what it has on 1 2 3 instead, and a build with none says {}.
-- A class whose stances the game keeps on its class wheel on the gamepad (Keys.WHEEL: the two shoulder buttons
-- held with) has no gamepad button for them: the wheel holds every one.
Keys.WHEEL = { DRUID = "LB+LT", PALADIN = "LB+LT", WARRIOR = "RB+RT" }
function Keys.Stays(jobs, modes)
	local wheel = Keys.WHEEL[select(2, UnitClass("player"))] ~= nil
	local function Job(mode)
		local casts, spells = {}, {}
		for i, spell in ipairs(mode) do
			casts[i] = (i < #mode and "[known:{%d}] {%d}" or "{%d}"):format(spell, spell)
			spells[i] = spell
		end
		-- (shared among themselves alone: a key that also takes you into a stance doesn't keep the stance off its
		-- own button, while of two that come to the same aura the second waits)
		return { name = mode.name, what = mode.what or mode.name, spell = #spells == 1 and spells[1] or spells, shared = "stays",
			stay = true, "#showtooltip", "/cast " .. table.concat(casts, "; ") }
	end
	local builds = {}
	for build in pairs(modes) do
		if build ~= "plain" then builds[#builds + 1] = build end
	end
	table.sort(builds)
	for i = 1, FORM_KEYS do
		local first = modes.plain and modes.plain[i]
		for _, build in ipairs(builds) do first = first or modes[build][i] end
		if first then
			local job = Job(first)
			job.key, job.asdf, job.by = tostring(i), tostring(i), {}
			if wheel then job.pad = false end
			for _, build in ipairs(builds) do
				local mode = modes[build][i]
				if not mode then
					job.by[build] = false
				elseif mode ~= first then
					job.by[build] = Job(mode)
				end
			end
			jobs[#jobs + 1] = job
		end
	end
	return jobs
end

-- What a class teaches one people alone (Shy.KeyGifts: class -> race -> its two, each { spell, name, on a
-- friend }): the nth of each, as a job's `race`. One for a friend goes to the friend under the mouse, else the
-- friend you target, else you; one the game won't cast on yourself ("other") waits for a friend, and shows
-- itself all the same (with no friend its cast is no spell, and the button would be a question mark).
function Keys.Gifts(class, n)
	local race = {}
	for id, pair in pairs(Shy.KeyGifts and Shy.KeyGifts[class] or EMPTY) do
		local gift = pair[n]
		if gift then
			local other = gift[3] == "other"
			race[id] = { name = gift[2], what = gift[2], other and ("#showtooltip {%d}"):format(gift[1]) or "#showtooltip",
				("/cast %s{%d}"):format(other and (Keys.OTHER .. " ") or gift[3] and (Keys.FRIEND .. " ") or "", gift[1]) }
		end
	end
	return race
end

local function Lines(text)
	return select(2, text:gsub("\n", "\n"))
end

-- Whether the game's macros can ask what you have learned: the keys that change as you level need it.
local function Learns(spell)
	local name = spell and C_Spell.GetSpellName(spell)
	return name ~= nil and SecureCmdOptionParse("[known:" .. name .. "] 1; 0") == "1"
end

-- The best rank of a spell in your spellbook (by the level it is learned at), else the spell as given.
local function Highest(spell)
	local name = C_Spell.GetSpellName(spell)
	if not name then return spell end
	local best, top = spell, -1
	local bank = Enum.SpellBookSpellBank.Player
	for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		for slot = info and info.itemIndexOffset + 1 or 1, info and info.itemIndexOffset + info.numSpellBookItems or 0 do
			local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
			local id = item and item.itemType == Enum.SpellBookItemType.Spell and item.name == name and (item.spellID or item.actionID)
			local level = id and C_Spell.GetSpellLevelLearned(id) or -1
			if id and level >= top then best, top = id, level end
		end
	end
	return best
end

-- Whether a spell is known, asked as a macro asks: its name, or nil. `known` keeps the answers of one layout.
local function Known(id, known)
	if known[id] == nil then
		local name = C_Spell.GetSpellName(tonumber(id))
		known[id] = name ~= nil and SecureCmdOptionParse("[known:" .. name .. "] 1; 0") == "1" and name or false
	end
	return known[id] or nil
end

-- Parsed macro #showtooltip / /cast chains, cached by chain string so Does never re-runs regexes or table.sort.
local parsedChains = {}
local doesMet = {}

local function ParseChain(chain)
	local parsed = parsedChains[chain]
	if parsed then return parsed end
	parsed = {}
	for clause in (chain .. ";"):gmatch("%s*(.-);") do
		local groups = {}
		for group in clause:gmatch("%b[]") do
			local checks, rest = {}, {}
			for cond in group:sub(2, -2):gmatch("[^,]+") do
				local no, id = cond:match("^%s*(n?o?)known:{?(%d+)}?%s*$")
				if id then
					checks[#checks + 1] = id
					checks[#checks + 1] = (no == "no")
				elseif not cond:match("^%s*@") then   -- (whom it is cast on is no condition)
					rest[#rest + 1] = strtrim(cond)
				end
			end
			table.sort(rest)
			groups[#groups + 1] = { checks = checks, others = table.concat(rest, ",") }
		end
		local id = clause:match("{(%d+)}%s*$")
		parsed[#parsed + 1] = {
			clause = clause,
			id = id,
			numId = id and tonumber(id) or nil,
			groups = #groups > 0 and groups or false,
		}
	end
	parsedChains[chain] = parsed
	return parsed
end

-- What a job can cast now, as names: the spells its macro could come to (the line its button shows: a written
-- "#showtooltip ...", else its first /cast), with what is learned decided and every other condition (a stance,
-- a fight, a target) left open; a spell not known yet, and one in `shifts` (a stance the key only passes
-- through), is no part of it. nil for a job that casts nothing by name.
local function Does(job, known, shifts, every)
	-- (a job that stands as the spell itself is for that spell, whatever other keys only pass through)
	if job.spell ~= nil then shifts = nil end
	-- (every: all it casts, on any of its lines, as a Charge that ends in Bloodrage does.)
	if every then
		local all = {}
		for _, line in ipairs(job) do
			if line:match("^/cast%s") then
				for _, name in ipairs(Does({ line }, known, shifts) or {}) do all[#all + 1] = name end
			end
		end
		return all
	end
	local chain
	for i, line in ipairs(job) do
		chain = (i == 1 and line:match("^#showtooltip%s+(.+)")) or line:match("^/cast%s+(.+)")
		if chain then break end
	end
	if not chain then return nil end
	local parsed = ParseChain(chain)
	local does, ids, whens = {}, {}, {}   -- (and each one's spell, by ID, and the clause it comes from)
	wipe(doesMet)           -- the other conditions an earlier clause already answers: the same again is never come to
	for ci = 1, #parsed do
		local entry = parsed[ci]
		local open, sure = false, false
		local groups = entry.groups
		if not groups then
			open, sure = true, true
		else
			for gi = 1, #groups do
				local group = groups[gi]
				local checks = group.checks
				local holds = true
				for ki = 1, #checks, 2 do
					if (Known(checks[ki], known) ~= nil) == checks[ki + 1] then
						holds = false
						break
					end
				end
				if holds then
					local others = group.others
					if others == "" then
						open, sure = true, true
					elseif not doesMet[others] then
						doesMet[others] = true
						open = true
					end
				end
			end
		end
		if open then
			local id = entry.id
			local name = id and Known(id, known)
			if name and not (shifts and shifts[entry.numId]) then
				does[#does + 1] = name
				ids[#ids + 1] = entry.numId
				whens[#whens + 1] = entry.clause
			end
			if sure then break end
		end
	end
	return does, ids, whens
end

Keys.Does = Does

-- Whether a job has something to do now: the bags hold what it uses, or its macro could cast a spell that is
-- known. Where macros can't ask what is known, every job is taken to.  -> ready, and what it can cast
local function Ready(job, best, learns, known, shifts)
	if job.make then return job.make() ~= nil end   -- (a job that writes its own lines: when it has any)
	if job.supply then
		for _, kind in ipairs(job.supply) do
			if best[kind] then return true end
		end
		-- (with none in the bags it has something to do only when its own lines make one: a warlock's stones)
		local makes = false
		for _, line in ipairs(job) do
			if line:find("^/cast") then makes = true end
		end
		if not makes then return false end
	end
	if not learns then return true end
	local does, ids, whens = Does(job, known, shifts)
	if not does then return true end
	return #does > 0, does, ids, whens
end

-- The action slots a binding's button holds: one, or the main bar's on each stance's page.  -> { slot, ... } or nil
local function Slots(command, opts)
	local n = tonumber(command:match("^ACTIONBUTTON(%d+)$"))
	if n then
		local forms = opts.forms or 0
		local slots = {}
		if forms == 0 or opts.plain then slots[1] = n end
		for form = 1, forms do
			slots[#slots + 1] = (NUM_ACTIONBAR_PAGES + form - 1) * NUM_ACTIONBAR_BUTTONS + n
		end
		return slots
	end
	local bar, button = command:match("^(MULTIACTIONBAR%dBUTTON)(%d+)$")
	local page = bar and PAGES[bar]
	if page then return { (page - 1) * NUM_ACTIONBAR_BUTTONS + tonumber(button) } end
end

-- A macro's text as it was written. The game keeps macros in a file a line each, and one read back from it can
-- end in a line's end that it wasn't written with: the same text then looks like another.
local function Body(text)
	if not text then return nil end
	text = text:gsub("\r", "")
	return (text:gsub("%s+$", ""))
end

-- A macro by that name: this character's (its index and text); with `any` true the account's too, after it;
-- with "account" the account's alone (one made here that had no room among the character's).
local function Find(name, any)
	local account, own = GetNumMacros()
	local base = Constants.MacroConsts.MAX_ACCOUNT_MACROS
	for index = base + 1, any ~= "account" and base + own or 0 do
		local found, _, text = GetMacroInfo(index)
		if found == name then return index, Body(text) end
	end
	for index = 1, any and account or 0 do
		local found, _, text = GetMacroInfo(index)
		if found == name then return index, Body(text) end
	end
end

-- What the addon keeps for this character under a name: a table, made when first asked for.
local function Mine(addon, field)
	local db = addon.db
	db[field] = db[field] or {}
	local who = UnitGUID("player")
	db[field][who] = db[field][who] or {}
	return db[field][who]
end

local function Made(addon) return Mine(addon, "keysMade") end

-- What stood on each button and key before a job took it: slots[slot] = { kind, id } (a macro by its name) or
-- false for an empty one; keys[key] = the binding given to a key that pressed nothing. And each macro's
-- buttons: placed[name] = { slot, ... } where the layout put it, pinned[name] = { slot, ... } where you moved it.
-- And the macros: account[name] = true for one made here among the account's (the character's were full), and
-- theirs = { account = { name = true }, character = { ... } }, every macro you had before the first layout:
-- none of those is ever deleted here, whatever its name.
-- last[name] = the item a job that stands as its item holds (or last held: its button then shows what to buy),
-- or the spell one stands as (sorts[name] = "spell").
-- homes[slot] = the button something of yours stood on before a job took it and it moved to `slot`.
-- The gamepad keeps its own book beside the keyboard's: pad = { placed, pinned, spots, at (name -> its spot) };
-- slots, homes, last and sorts are shared (the two surfaces' buttons never overlap). surfaces = { keys = true,
-- pad = true }: the ones you asked for, each on its own. None written (an older save): the keyboard alone.
local function Before(addon)
	local before = Mine(addon, "keysBefore")
	if before.placed == nil then before.ranked = true end   -- (a new layout knows a spell at any rank: Moved)
	before.slots, before.keys = before.slots or {}, before.keys or {}
	before.placed, before.pinned = before.placed or {}, before.pinned or {}
	before.account = before.account or {}
	before.last, before.homes, before.sorts = before.last or {}, before.homes or {}, before.sorts or {}
	local pad = before.pad or {}
	pad.placed, pad.pinned, pad.spots, pad.at = pad.placed or {}, pad.pinned or {}, pad.spots or {}, pad.at or {}
	before.pad = pad
	return before
end

-- The surfaces laid out for this character: { keys = true, pad = true }. An older save, or keys laid out with no
-- word of which: the keyboard alone.
local function Surfaces(before)
	return before and before.surfaces or { keys = true }
end

-- What a job that stands as the thing itself stands as: "item" (a bags' job), or "spell".
local function Sort(name, before)
	return before.sorts[name] or "item"
end

-- What a button holds (kind, id), as such a job is known by: an item by itself, a spell by its name, so any rank
-- of it is the same job's (the game puts a new rank in an old one's place).
local function Ident(kind, id)
	local name = kind == "spell" and C_Spell.GetSpellName(id)
	return name and ("spell:" .. name) or (tostring(kind) .. ":" .. tostring(id))
end

-- Whether a button holding (kind, id) holds what the job `name` stands as.
local function Owns(name, before, kind, id)
	local item = before.last[name]
	return item ~= nil and kind == Sort(name, before) and Ident(kind, id) == Ident(kind, item)
end

-- Whether a job stands as the thing itself, with no macro: its item (job.item), or the spell (job.spell).
local function Solid(job)
	return job.item == true or job.spell ~= nil
end

-- Where a macro made here is: among the account's, or (nil) the character's.
local function Where(name, before)
	return before.account[name] and "account" or nil
end

-- The character's macros made here, by name, in the character's own file (ShyKeysCharDB). The game keeps that file
-- and the character's macros in one place, under its name: a new character with the name of one that is gone finds
-- both there. What we know of a character goes by who it is, so without this the macros made for the old one would
-- be taken for yours, and the jobs by those names would never get a key.
local function Ours()
	ShyKeysCharDB = ShyKeysCharDB or {}
	ShyKeysCharDB.macros = ShyKeysCharDB.macros or {}
	return ShyKeysCharDB.macros
end

-- Every macro you have that wasn't made here, by name: the account's and the character's.
local function Theirs(made)
	local theirs = { account = {}, character = {} }
	local account, own = GetNumMacros()
	local base = Constants.MacroConsts.MAX_ACCOUNT_MACROS
	local ours = Ours()
	for index = 1, account do
		local name = GetMacroInfo(index)
		if name then theirs.account[name] = true end
	end
	for index = base + 1, base + own do
		local name = GetMacroInfo(index)
		if name and not made[name] and not ours[name] then theirs.character[name] = true end
	end
	return theirs
end

-- The character's macros a layout made before that file was kept are written into it: each made here that stands
-- among the character's and wasn't yours before the first layout.
local function Owned(made, before)
	local ours = Ours()
	local theirs = before.theirs and before.theirs.character or EMPTY
	for name in pairs(made) do
		if not ours[name] and not before.account[name] and not theirs[name] and Find(name) then ours[name] = true end
	end
end

-- A macro made here goes: deleted where it was made, unless one by that name there was yours before the first layout.
local function Remove(name, made, before)
	local where = Where(name, before)
	local index = Find(name, where)
	local yours = before.theirs and before.theirs[where or "character"][name]
	if index and not yours then DeleteMacro(index) end
	if not where and not yours then Ours()[name] = nil end
	-- (a job that stood as its item or its spell: off the buttons it was put on, or you moved it to, on either surface)
	local item = before.last[name]
	local pad = before.pad or EMPTY
	if item then
		for _, slots in ipairs({ before.placed[name] or EMPTY, before.pinned[name] or EMPTY,
			pad.placed and pad.placed[name] or EMPTY, pad.pinned and pad.pinned[name] or EMPTY }) do
			for _, slot in ipairs(slots) do
				if Owns(name, before, GetActionInfo(slot)) then
					PickupAction(slot)
					ClearCursor()
				end
			end
		end
	end
	made[name], before.placed[name], before.pinned[name], before.account[name], before.last[name] = nil, nil, nil, nil, nil
	before.sorts[name] = nil
	if pad.placed then pad.placed[name], pad.pinned[name], pad.at[name] = nil, nil, nil end
end

-- Whether this character's keys are laid out: on the keyboard (surface nil or "keys"), the gamepad ("pad"), or
-- either ("any").
function Keys.Has(addon, surface)
	local who = UnitGUID("player")
	local made = addon.db and addon.db.keysMade and addon.db.keysMade[who]
	if not (made ~= nil and next(made) ~= nil) then return false end
	local on = Surfaces(addon.db.keysBefore and addon.db.keysBefore[who])
	if surface == "any" then return on.keys == true or on.pad == true end
	return on[surface or "keys"] == true
end

-- Whether a character's keys were laid out by an earlier make of the layout: they stay exactly as they are (nothing
-- follows the bags, the spells or the build) until the player takes the new one, from the keys' panel or setup.
function Keys.Old(addon)
	if not Keys.Has(addon, "any") then return false end
	local before = addon.db.keysBefore and addon.db.keysBefore[UnitGUID("player")]
	return not before or before.layout ~= LAYOUT
end

-- The job's macro as it should be: its index, or nil and why ("yours": a macro of the player's has the name;
-- "full": no room for another; "name": a spell the game can't name yet), and true when it was made just now.
-- A job from the bags keeps what it last held of a kind the bags have run out of: its button then shows what
-- to buy.
-- A new macro is one of the character's while they have room, else one of the account's (before.account
-- says so; never beside one of yours by that name there, which a look by name couldn't tell from it).
-- One among the character's that was made here for a character of this name before (Ours) is this one's now.
local function Macro(job, made, best, before)
	local text = Keys.Text(job, best)
	if not text then return nil, "name" end
	local where = Where(job.name, before)
	local index, old = Find(job.name, where)
	if index then
		if old == text then
			made[job.name] = made[job.name] or true
			return index
		end
		local left = not made[job.name] and not where and Ours()[job.name]
		if not made[job.name] and not left then return nil, "yours" end
		-- (What is handed to a spell isn't named in the macro: its text is one, whatever the bags hold.)
		if job.supply and not job.hand and not left and Lines(text) < Lines(old) then return index end
		EditMacro(index, job.name, ICON, text)
		made[job.name] = made[job.name] or true
		return (Find(job.name, where)), nil, left or nil
	end
	before.account[job.name] = nil
	local account, own = GetNumMacros()
	local character = own < Constants.MacroConsts.MAX_CHARACTER_MACROS
	if not character then
		if account >= Constants.MacroConsts.MAX_ACCOUNT_MACROS then return nil, "full" end
		if Find(job.name, "account") then return nil, "yours" end
		before.account[job.name] = true
	end
	CreateMacro(job.name, ICON, text, character)
	made[job.name] = true
	-- (No macro had the name there: one of yours that did is gone, and this one is ours.)
	if before.theirs then before.theirs[character and "character" or "account"][job.name] = nil end
	if character then Ours()[job.name] = true end
	return (Find(job.name, Where(job.name, before))), nil, true
end

-- The item a job that stands as its item (job.item) should hold now: the best of the first of its kinds the
-- bags hold, else what it last held (its button then shows what to buy), or nil.
local function Pick(job, best, before)
	-- (the spell itself, at the best rank you have: a people's ability, or the first you know of what you stay in)
	if type(job.spell) == "table" then
		for _, spell in ipairs(job.spell) do
			if Learns(spell) then return Highest(spell) end
		end
		return before.last[job.name]
	elseif job.spell then
		return Highest(job.spell)
	end
	for _, kind in ipairs(job.supply) do
		if best[kind] then return best[kind] end
	end
	return before.last[job.name]
end

-- Such a job as it should be: its item (kept as what the job holds), or nil and why ("none": the bags never held
-- one), and true when the job is new here. A macro an earlier layout made for the job goes.
local function Held(job, made, best, before)
	local item = Pick(job, best, before)
	if not item then return nil, "none" end
	local new = made[job.name] == nil
	if not new and before.last[job.name] == nil then
		local where = Where(job.name, before)
		local index = Find(job.name, where)
		local yours = before.theirs and before.theirs[where or "character"][job.name]
		if index and not yours then DeleteMacro(index) end
		before.account[job.name] = nil
	end
	before.last[job.name] = item
	before.sorts[job.name] = job.spell and "spell" or nil
	made[job.name] = made[job.name] or true
	return item, nil, new
end

-- The room a layout's macros have. A layout comes to one macro a job: those not made yet need a place, the
-- character's first, then the account's.
--   -> { need, character, account (free places), spill (how many go among the account's), short (how many have no place) }
-- (scheme: "pad" for the gamepad's jobs; nil: the keyboard's)
function Keys.Space(addon, jobs, opts, scheme)
	opts = opts or {}
	local made = addon.db and addon.db.keysMade and addon.db.keysMade[UnitGUID("player")] or {}
	local need = 0
	for _, job in ipairs(Keys.Jobs(jobs, opts.build and (opts.build()), scheme)) do
		if job.key and not made[job.name] and not Solid(job) then need = need + 1 end   -- (the thing itself needs no macro)
	end
	local account, own = GetNumMacros()
	local character = Constants.MacroConsts.MAX_CHARACTER_MACROS - own
	local shared = Constants.MacroConsts.MAX_ACCOUNT_MACROS - account
	return { need = need, character = character, account = shared,
		spill = math.max(0, math.min(need - character, shared)), short = math.max(0, need - character - shared) }
end

-- What the files after this one use.
ns.Bags, ns.Before, ns.Does, ns.EMPTY = Bags, Before, Does, EMPTY
ns.FORM_KEYS, ns.Find, ns.HOT, ns.Held = FORM_KEYS, Find, HOT, Held
ns.ICON, ns.Ident, ns.Kind, ns.LAYOUT = ICON, Ident, Kind, LAYOUT
ns.Learns, ns.Lines, ns.Macro, ns.Made = Learns, Lines, Macro, Made
ns.Mine, ns.NAMED, ns.Owns, ns.PAGES = Mine, NAMED, Owns, PAGES
ns.Pick, ns.Race, ns.Ready, ns.Remove = Pick, Race, Ready, Remove
ns.SOON, ns.SUPPLIES, ns.Slots, ns.Solid = SOON, SUPPLIES, Slots, Solid
ns.Sort, ns.Theirs, ns.Where, ns.loading = Sort, Theirs, Where, loading
ns.Owned, ns.Surfaces = Owned, Surfaces
ns.watched, ns.DB = watched, DB
