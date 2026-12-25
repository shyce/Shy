-- Hunter and warlock pets as stops: the pet's trainer, Beast Training and the class's pet quests. The player does
-- the buying, teaching and taming.
--   Pet trainer (hunter): a stop when it has ranks for levels gained since the last visit, by its saved window.
--   Beast Training (hunter): a row when the pet out has the points for a new skill. Read per pet from the trainer
--     window of type Pet. A secure button over the row casts it (Spec.KeyOver).
--   Demon trainer (warlock): really a vendor who sells grimoires, so it isn't in D.Town's trainer lists.
--   Pet quests: the hunter's taming and the warlock's binding quests, plus those leading to them (see Bound).
--   Pets.Lead: when one of those quests opens, its chain replaces the guide until it's done (Chain.lua). This
--     happens once per chain, so ending it early doesn't bring it back.

local ADDON, ns = ...
local T = ns.T
local D, L, W, R = ns.Data, ns.Log, ns.World, ns.Route
local UI = Shy.UI
local C = UI.colors

local Pets = {}
ns.Pets = Pets

-- on: the stops and rows. lead: pet quests come before the guide (Pets.Lead).
T.defaults.pets = { on = true, lead = true }

local PET_TRAINER, DEMON_TRAINER = "Pet Trainer", "Demon Trainer"   -- their NPC titles in the data
local CLASSES = { HUNTER = 4, WARLOCK = 256 }                       -- the class's bit in a quest's `classes` mask
local BOUND = 30                     -- warlock quests above this level aren't about a pet
local CHAIN = 8                      -- most quests followed along a chain
local TRAINING = { 5149, 5300 }      -- Beast Training's spell IDs
local TAME = { 1515 }                -- Tame Beast
local LEVEL = 10                     -- pets start at this level
local LISTED = 1500                  -- yards: within this, a trainer or quest giver gets a row even off the route
local WORTH = 900                    -- yards of detour new ranks or a pet quest are worth (R.Passing)
local MOST_SHOWN = 6                 -- skills listed in a hover
local LEAD = { level = 1, login = 3, taken = 0.5 }   -- seconds to wait after each before Pets.Lead, so quest data is in

local stale, state = true, nil

local function Class()
	local class = UnitClassBase("player")
	return CLASSES[class] and class or nil
end

-- Saved per character. `visited` is the level at the last visit: the pet's level for a pet.
--   trainer   { visited, spells, open }: the pet trainer's list, and what was for sale
--   demons    { visited, goods }: the demon trainer's grimoires
--   pets      [PetKey] = { visited, skills, open, used, at, fresh }. at: the NPC whose window showed it.
--             fresh: ranks were bought since, so there is something new to teach
--   skip      the level at which the player chose "not now"
--   led       chains Pets.Lead has already started, by first quest
local function Mine()
	if not ns.char then return nil end
	local mine = ns.char.pets or {}
	mine.pets = mine.pets or {}
	ns.char.pets = mine
	return mine
end

-- "Name:Family" of the pet that's out, or nil.
local function PetKey()
	if not UnitExists("pet") then return nil end
	local name, family = UnitName("pet"), UnitCreatureFamily("pet")
	if name == nil or issecretvalue(name) or issecretvalue(family) then return nil end
	return name .. ":" .. (family or "")
end

local function Key(name, rank)
	return (name or "") .. "|" .. (rank or "")
end

local function Named(key)
	local name, rank = key:match("^(.-)|(.*)$")
	return (rank and rank ~= "") and ("%s (%s)"):format(name, rank) or name
end

local function Talker()
	local guid = UnitGUID("npc")
	if guid == nil or issecretvalue(guid) then return nil end
	local kind, _, _, _, _, id = strsplit("-", guid)
	return kind == "Creature" and tonumber(id) or nil
end

-- The Beast Training spell the character knows, or nil.
local function Training()
	for _, spell in ipairs(TRAINING) do
		if C_SpellBook.IsSpellKnown(spell) then return spell end
	end
end

local function Coins(copper)
	return UI.Money(copper, false, 11)
end

-- The NPC IDs of every demon trainer.
local demons
local function DemonTrainers()
	if demons then return demons end
	demons = {}
	for id, text in D.Each("npcs", DEMON_TRAINER) do
		if text:find(DEMON_TRAINER, 1, true) then
			local npc = D.Npc(id)
			if npc and npc.title == DEMON_TRAINER then demons[#demons + 1] = id end
		end
	end
	table.sort(demons)
	return demons
end

-- Reading the windows

local function ReadTrainer(mine)
	local rec = { visited = UnitLevel("player"), spells = {}, open = {} }
	for index = 1, GetNumTrainerServices() do
		local name, kind, icon, needs, rank = GetTrainerServiceInfo(index)
		if name and (kind == "available" or kind == "unavailable" or kind == "used") then
			local key = Key(name, rank)
			rec.spells[key] = { needs or 0, GetTrainerServiceCost(index) or 0, icon }
			if kind == "available" then rec.open[key] = true end
		end
	end
	-- A rank that is no longer for sale was bought, so every pet has something new to learn.
	local before = mine.trainer
	for key in pairs(before and before.open or {}) do
		if not rec.open[key] and rec.spells[key] then
			for _, kept in pairs(mine.pets) do kept.fresh = true end
			break
		end
	end
	mine.trainer = rec
end

local function ReadPet(mine, npc)
	local key = PetKey()
	if not key then return end
	local rec = { visited = UnitLevel("pet"), skills = {}, open = {}, used = {}, at = npc }
	for index = 1, GetNumTrainerServices() do
		local name, kind, icon, needs, rank = GetTrainerServiceInfo(index)
		if name then
			local skill = Key(name, rank)
			rec.skills[skill] = { needs or 0, GetTrainerServiceCost(index) or 0, icon }
			if kind == "available" then rec.open[skill] = true elseif kind == "used" then rec.used[skill] = true end
		end
	end
	mine.pets[key] = rec
end

local function ReadTrainers()
	local mine = Mine()
	if not mine or Class() ~= "HUNTER" then return end
	local npc = Talker()
	if C_Trainer.GetTrainerType() == Enum.TrainerType.Pet then
		ReadPet(mine, npc)
	elseif C_Trainer.GetTrainerType() == Enum.TrainerType.General and not IsTradeskillTrainer() then
		local who = npc and D.Npc(npc)
		if who and who.title == PET_TRAINER then ReadTrainer(mine) end
	end
end

-- goods[item] = { level needed, copper }.
local function ReadDemons()
	local mine, npc = Mine(), Talker()
	local who = npc and D.Npc(npc)
	if not mine or Class() ~= "WARLOCK" or not (who and who.title == DEMON_TRAINER) then return end
	local rec = { visited = UnitLevel("player"), goods = {} }
	for index = 1, GetMerchantNumItems() do
		local id = GetMerchantItemID(index)
		local info = id and C_MerchantFrame.GetItemInfo(index)
		if info then rec.goods[id] = { select(5, C_Item.GetItemInfo(id)) or 0, info.price or 0 } end
	end
	mine.demons = rec
end

-- What there is to learn

-- New ranks or grimoires at the trainer, or nil: { list = { { key, cost, icon, id } }, cost, least }. Costs are in
-- copper; least is the cheapest one's.
local function AtTrainer(mine)
	local level, list, cost, least = UnitLevel("player"), {}, 0, nil
	local function Add(entry)
		list[#list + 1] = entry
		cost = cost + entry.cost
		if not least or entry.cost < least then least = entry.cost end
	end
	local rec = mine.trainer
	for key, entry in pairs(rec and rec.spells or {}) do
		if rec.open[key] or (entry[1] > rec.visited and entry[1] <= level) then Add({ key = key, cost = entry[2], icon = entry[3] }) end
	end
	local goods = mine.demons
	for id, entry in pairs(goods and goods.goods or {}) do
		if entry[1] > goods.visited and entry[1] <= level then
			Add({ key = (C_Item.GetItemNameByID(id) or ("Item " .. id)) .. "|", cost = entry[2], icon = C_Item.GetItemIconByID(id), id = id })
		end
	end
	if #list == 0 then return nil end
	table.sort(list, function(a, b) return a.key < b.key end)
	return { list = list, cost = cost, least = least }
end

-- What the pet that's out can learn now, or nil: { list, free, fresh, at }. Costs and `free` are training points.
-- fresh: there are new ranks, but not yet known which this pet can learn.
local function ForPet(mine)
	local key = PetKey()
	local rec = key and mine.pets[key]
	if not rec or not rec.visited then return nil end
	local total, used = C_PetInfo.GetPetTrainingPoints()
	local free = math.max(0, (total or 0) - (used or 0))
	local level, list = UnitLevel("pet"), {}
	for skill, entry in pairs(rec.skills) do
		local open = rec.open[skill] or (not rec.used[skill] and entry[1] > rec.visited)
		if open and not rec.used[skill] and entry[1] <= level and entry[2] <= free then
			list[#list + 1] = { key = skill, cost = entry[2], icon = entry[3] }
		end
	end
	if #list == 0 and not (rec.fresh and free > 0) then return nil end
	table.sort(list, function(a, b) return a.key < b.key end)
	return { list = list, free = free, fresh = rec.fresh and #list == 0, at = rec.at }
end

local function Work()
	stale, state = false, nil
	Pets.workedLevel = UnitLevel("player")
	local mine, class = Mine(), Class()
	if not mine or not class or UnitLevel("player") < LEVEL then return end
	state = { class = class, trainer = AtTrainer(mine), pet = class == "HUNTER" and ForPet(mine) or nil,
		visited = (class == "HUNTER" and mine.trainer or mine.demons) ~= nil }
end

-- { class, trainer (AtTrainer), pet (ForPet), visited: the trainer's list has been seen }, or nil.
function Pets.Now()
	if stale or Pets.workedLevel ~= UnitLevel("player") then Work() end
	return state
end

local function Busy()
	return InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
end

local function Rows(list, right)
	local rows = {}
	for i = 1, math.min(MOST_SHOWN, #list) do
		local skill = list[i]
		rows[i] = { icon = skill.icon, glyph = "book", text = Named(skill.key), right = right(skill), rightColor = C.dim }
	end
	if #list > MOST_SHOWN then rows[#rows + 1] = { glyph = "note", quiet = true, text = ("and %d more"):format(#list - MOST_SHOWN) } end
	return rows
end

local function Skipped()
	local mine = Mine()
	return mine ~= nil and (mine.skip or 0) >= UnitLevel("player")
end

local function Skip(root)
	ns.NotNow(root, "until next level", function()
		Mine().skip = UnitLevel("player")
		stale = true
		ns.Refresh()
	end)
end

-- The errands (R.AddErrand). Each returns nil when there is nothing to do.

-- The pet trainer or the demon trainer.
local function Trainer(lead)
	local weighs = ns.Weighed("pettrainer")
	if not T.db.pets.on or Skipped() then return nil end
	local now = Pets.Now()
	if not now then return nil end
	local hunter = now.class == "HUNTER"
	if hunter and not UnitExists("pet") then return nil end
	local due, pet = now.trainer, now.pet
	-- The pet learns at the trainer when the character has no Beast Training spell.
	local there = pet and pet.at and not Training()
	if due and due.least > 0 then weighs[1] = due.least end
	if not due and not there and now.visited then return nil end
	local at = ns.Train and ns.Train.Nearest and ns.Train.Nearest(PET_TRAINER, not hunter and DemonTrainers() or nil)
	if not at then return nil end
	local passing = not Busy() and R.Passing("pettrainer", at.map, at.x, at.y, lead, nil, (due or there) and WORTH or nil)
	if not passing and at.yards > LISTED then return nil end
	local count = (due and #due.list or 0) + (there and #pet.list or 0)
	local word = hunter and "skill" or "grimoire"
	local lines = { at.npc.name }
	if due and due.cost > 0 then lines[2] = "Costs " .. Coins(due.cost) end
	return {
		title = count > 0 and ("%s: %d new %s%s"):format(hunter and "Pet trainer" or "Demon trainer", count, word, count == 1 and "" or "s")
			or (hunter and "Pet trainer" or "Demon trainer"),
		lines = lines,
		caption = ("LEVEL %d  \194\183  YOUR PET"):format(UnitLevel("player")),
		map = at.map, x = at.x, y = at.y, thing = at.npc, who = at.npc.name,
		mark = "pet",
		first = (due or there) and passing or nil,
		-- Route.lua greys the row while the player has less than this.
		cost = due and due.least > 0 and due.least or nil,
		hover = function()
			local sections = {}
			if due then
				sections[#sections + 1] = { title = hunter and "To learn" or "To buy", rows = Rows(due.list, function(skill)
					return skill.cost > 0 and Coins(skill.cost) or nil
				end) }
			end
			if there then
				sections[#sections + 1] = { title = "For your pet", rows = Rows(pet.list, function(skill)
					return ("%d TP"):format(skill.cost)
				end) }
			end
			return sections
		end,
		menu = Skip,
	}
end

-- Beast Training. It has no place on the map. The secure button from `over` takes the click, except in combat.
local function Teach()
	if not T.db.pets.on then return nil end
	local now = Pets.Now()
	local pet = now and now.pet
	local spell = Training()
	if not pet or not spell or Busy() then return nil end
	local name = UnitName("pet")
	if name == nil or issecretvalue(name) then name = "your pet" end
	local count = #pet.list
	local function Open()
		local window = rawget(_G, "ClassTrainerFrame")
		return window ~= nil and window:IsShown()
	end
	return {
		title = pet.fresh and ("Teach %s new skills"):format(name)
			or ("Teach %s: %d skill%s"):format(name, count, count == 1 and "" or "s"),
		lines = { ("%d training point%s free"):format(pet.free, pet.free == 1 and "" or "s") },
		caption = ("PET LEVEL %d  \194\183  BEAST TRAINING"):format(UnitLevel("pet")),
		mark = "pet",
		first = IsResting() or nil,
		over = function(row) ns.Spec.KeyOver(row, nil, "teach", Open(), spell) end,
		click = function()
			if InCombatLockdown() then T:Print("can't open Beast Training from the card in combat.") end
		end,
		hover = function()
			if pet.fresh then
				return { { title = "For your pet", rows = { { glyph = "note", quiet = true, text = "New ranks from the pet trainer" } } } }
			end
			return { { title = "For your pet", rows = Rows(pet.list, function(skill) return ("%d TP"):format(skill.cost) end) } }
		end,
	}
end

-- Pet quests

-- The classes mask from a quest's packed record, without unpacking the rest.
local function ClassBit(text)
	return tonumber(text:match("^[^%^]*%^[^%^]*%^[^%^]*%^[^%^]*%^[^%^]*%^(%d*)")) or 0
end

-- Whether the quest counts a creature: the beast to tame, or the demon to defeat.
local function Counts(quest)
	for _, token in ipairs(quest.goals or {}) do
		if token.kind == "c" then return true end
	end
	return false
end

-- Whether this is the quest that gives the pet: a hunter's taming or a warlock's binding.
local function Bound(quest, bit)
	if quest.classes ~= bit or not Counts(quest) then return false end
	return bit == CLASSES.HUNTER or quest.level <= BOUND
end

local quests, questsFor = nil, nil   -- [id] = true, and the class it's for
local after = {}                     -- [id] = true for those that come after a taming or binding
local function PetQuests(class)
	if questsFor == class then return quests end
	quests, questsFor = {}, class
	wipe(after)
	local bit = CLASSES[class]
	if not bit then return quests end
	local class = {}
	for id, text in D.Each("quests") do
		if ClassBit(text) == bit then
			class[#class + 1] = id
			local quest = D.Quest(id)
			for _ = 1, CHAIN do
				if not quest then break end
				if Bound(quest, bit) then
					quests[id] = true
					break
				end
				quest = quest.next and D.Quest(quest.next)
			end
		end
	end
	-- And the quest right after one, like the hunter's Training the Beast.
	for _, id in ipairs(class) do
		local quest = D.Quest(id)
		for _, before in ipairs(quest.preSingle or {}) do
			local was = D.Quest(before)
			if was and Bound(was, bit) and not quests[id] then
				quests[id], after[id] = true, true
			end
		end
	end
	return quests
end

-- [spell] = whether it was known when L.Taught last asked. Relearned compares it.
local knew = {}
local function Knows(spells)
	local any = nil
	for _, spell in ipairs(spells) do
		local known = C_SpellBook.IsSpellKnown(spell)
		knew[spell] = known
		if known and not any then any = spell end
	end
	return any
end

-- The spell a hunter's pet quest teaches if it's already known, else nil. There is a taming chain per race, and
-- the game offers none of them once you know the spell.
function L.Taught(quest)
	if quest.classes ~= CLASSES.HUNTER or Class() ~= "HUNTER" or not PetQuests("HUNTER")[quest.id] then return nil end
	return Knows(after[quest.id] and TRAINING or TAME)
end

local function Relearned()
	for spell, known in pairs(knew) do
		if C_SpellBook.IsSpellKnown(spell) ~= known then return true end
	end
	return false
end

-- Whether it's one of the class's pet quests. class nil: the player's.
function Pets.Quest(id, class)
	return PetQuests(class or Class() or "") [id] == true
end

function Pets.Taming(id)
	local quest = D.Quest(id)
	return quest ~= nil and Bound(quest, CLASSES.HUNTER) and quest.classes == CLASSES.HUNTER
end

-- The lowest level pet quest that can be taken now, at its nearest giver: { quest, npc, map, x, y, yards }, or nil.
-- A breadcrumb quest is skipped when the one it leads to can be taken too.
local function Offered()
	local class = Class()
	if not class then return nil end
	local best, open = nil, {}
	for id in pairs(PetQuests(class)) do
		local quest = D.Quest(id)
		if quest and not L.Has(id) and L.CanStart(quest) then open[id] = quest end
	end
	for _, quest in pairs(open) do
		if not (quest.breadcrumbFor and open[quest.breadcrumbFor]) then
			for _, token in ipairs(quest.starts) do
				local npc = token.kind == "n" and D.Npc(token.id)
				if npc and not L.Friendly(npc) then npc = nil end
				local map, x, y, yards, dungeon = W.Nearest(npc and npc.places or {})
				if map and not dungeon and (not best or quest.level < best.quest.level
					or (quest.level == best.quest.level and (yards or math.huge) < (best.yards or math.huge))) then
					best = { quest = quest, npc = npc, map = map, x = x, y = y, yards = yards }
				end
			end
		end
	end
	return best
end

-- Whether the route already has a stop to pick it up.
local function Taken(id)
	for _, stop in ipairs(R.stops or {}) do
		for _, action in ipairs(stop.actions or {}) do
			if action.kind == "pickup" and action.id == id then return true end
		end
	end
	return false
end

-- The errand for the next pet quest, or nil.
local function Quest(lead)
	if not T.db.pets.on or Skipped() or Busy() then return nil end
	local offered = Offered()
	if not offered or Taken(offered.quest.id) then return nil end
	local quest, npc = offered.quest, offered.npc
	local passing = R.Passing("petquest", offered.map, offered.x, offered.y, lead, nil, WORTH, true)
	if not passing and (offered.yards or math.huge) > LISTED then return nil end
	return {
		title = "Pet quest: " .. quest.name,
		lines = { npc.name },
		caption = ("LEVEL %d  \194\183  YOUR PET"):format(UnitLevel("player")),
		map = offered.map, x = offered.x, y = offered.y, thing = npc, who = npc.name,
		mark = "pet",
		first = passing or nil,
		menu = Skip,
	}
end

-- Starts following the chain of the pet quest in the log, or else of the next one on offer. Not during a dungeon run
-- or another chain. Returns whether it started one.
function Pets.Lead()
	local class = Class()
	if not (class and ns.char and T.db.pets.on and T.db.pets.lead ~= false and ns.Chain and ns.Run) then return false end
	if ns.Run.Doing() then return false end
	if InCombatLockdown() then
		LEAD.inCombat = true     -- try again when combat ends
		return false
	end
	local id
	for quest in pairs(PetQuests(class)) do
		if L.Has(quest) and (not id or quest < id) then id = quest end
	end
	if not id then
		local offered = Offered()
		id = offered and offered.quest.id
	end
	local quest = id and D.Quest(id)
	if not quest then return false end
	local ids = ns.Chain.Of(id)
	local first = ids[1] or id
	local mine = Mine()
	mine.led = mine.led or {}
	if mine.led[first] then return false end
	mine.led[first] = true
	local color = Shy.ClassColor(class)
	return ns.Chain.Start({ words = quest.name, quests = ids, color = color and { color.r, color.g, color.b } or nil })
end

-- A line under the card's first stop while it works on a taming quest (ns.cardNotes).
local function Note(stop)
	if Class() ~= "HUNTER" or stop.kind == "errand" then return nil end
	for _, action in ipairs(stop.view and stop.view.actions or stop.actions or {}) do
		if action.kind == "goal" and not action.done and action.id and Pets.Taming(action.id) and L.Has(action.id)
			and not C_QuestLog.IsComplete(action.id) then
			return "Tame it, don't kill it"
		end
	end
end

-- Events

-- PLAYER_LEVEL_CHANGED, because UnitLevel is still the old level during PLAYER_LEVEL_UP.
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_CHANGED", "PLAYER_REGEN_ENABLED", "TRAINER_SHOW",
	"TRAINER_UPDATE", "MERCHANT_SHOW", "UNIT_PET_TRAINING_POINTS", "QUEST_TURNED_IN", "QUEST_ACCEPTED" }) do
	events:RegisterEvent(event)
end
Shy.Entered(events)
events:RegisterUnitEvent("UNIT_PET", "player")
events:RegisterUnitEvent("UNIT_LEVEL", "pet")
local function Seen(_, event)
	if not ns.char or not Class() then return end
	if event == "PLAYER_REGEN_ENABLED" then
		if LEAD.inCombat then
			LEAD.inCombat = nil
			Pets.Lead()
		end
		return
	end
	if event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
		ReadTrainers()
	elseif event == "MERCHANT_SHOW" then
		ReadDemons()
	elseif event == "SHY_SPELLS" and Relearned() then
		-- Learning Tame Beast or Beast Training changes which quests are on offer (L.Taught).
		wipe(knew)
		ns.RefreshOffers()
	end
	stale = true
	ns.RefreshErrands()
	local wait = (event == "PLAYER_LEVEL_CHANGED" and LEAD.level) or (event == "PLAYER_ENTERING_WORLD" and LEAD.login)
		or (event == "QUEST_ACCEPTED" and LEAD.taken)
	if wait then C_Timer.After(wait, Pets.Lead) end
end
events:SetScript("OnEvent", Seen)
Shy:On("SHY_SPELLS", function() Seen(nil, "SHY_SPELLS") end)

ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, Note)

ns.CardSwitch("town", function(root)
	if not Class() then return end
	root:CreateCheckbox("Pet trainer and quests", function() return T.db.pets.on end, function()
		Shy.Settings.Change("Quest", "pets.on", not T.db.pets.on)
	end)
	root:CreateCheckbox("Pet quests first", function() return T.db.pets.lead ~= false end, function()
		Shy.Settings.Change("Quest", "pets.lead", T.db.pets.lead == false)
	end):SetDetail("before your other quests")
end)

ns.OnApply(function() stale = true end)

R.AddErrand("pettrainer", Trainer, "Pet trainer", { bags = false })
R.AddErrand("teach", Teach, "Teaching your pet", { bags = false })
R.AddErrand("petquest", Quest, "Pet quests", { bags = false })
