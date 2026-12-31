-- What your keys are at each level, the How to play guide, and what you can train now.
-- Working out every level is slow, so Keys.Story keeps its answers. Keys.gen and Keys.bars say when they're outdated.

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local DB = ns.DB
local Action, Does, HOT, Hot = ns.Action, ns.Does, ns.HOT, ns.Hot
local Learns, Pressable, SUPPLIES, Scheme = ns.Learns, ns.Pressable, ns.SUPPLIES, ns.Scheme
local Seat, watched, KeyOf = ns.Seat, ns.watched, ns.KeyOf

---------------------------------------------------------------------------
-- Your keys at any level
---------------------------------------------------------------------------

-- The first level you can have a spell, and true if it's a talent. With a build, that's the level the build takes the
-- talent (Shy.KeyBuilds), or NEVER if it doesn't. Without one, it's when the talent's row opens (Shy.KeyTalents).
local NEVER = math.huge
local learnt = {}            -- class -> build -> spell -> { level, talent }
local function Learned(spell, build)
	local class = select(2, UnitClass("player")) or false
	local byClass = learnt[class]
	if not byClass then
		byClass = {}
		learnt[class] = byClass
	end
	local bkey = build or false
	local mine = byClass[bkey]
	if not mine then
		mine = {}
		byClass[bkey] = mine
	end
	local kept = mine[spell]
	if not kept then
		local talent = Shy.KeyTalents and Shy.KeyTalents[spell]
		if talent then
			local own = build and Shy.KeyBuilds and Shy.KeyBuilds[class] and Shy.KeyBuilds[class][build]
			kept = { own and (own[spell] or NEVER) or talent, true }
		else
			kept = { C_Spell.GetSpellLevelLearned(spell), false }
		end
		mine[spell] = kept
	end
	return kept[1], kept[2]
end
Keys.Learned = Learned

-- The spells you'd know at a level, as the `known` table that Does and Seat take: spell ID -> name or false.
-- real: { learns, known }. If given, a spell also has to be one you really know. Used for your own level and below, so
-- a spell you haven't trained yet doesn't show up. real.known is a cache.
local function KnownAt(level, build, real)
	return setmetatable({}, { __index = function(known, id)
		local spell = tonumber(id)
		local name = spell and C_Spell.GetSpellName(spell)
		local learned = name and Learned(spell, build)
		local value = name ~= nil and learned ~= nil and math.max(learned, 1) <= level and name or false
		if value and real and real.learns then
			local cache = real.known
			local knownNow = cache and cache[name]
			if knownNow == nil then
				knownNow = SecureCmdOptionParse("[known:" .. name .. "] 1; 0") == "1"
				if cache then cache[name] = knownNow end
			end
			if not knownNow then value = false end
		end
		rawset(known, id, value)
		return value
	end })
end

-- Whether a build can ever use a job. False if all its spells are talents the build doesn't take.
function Keys.Ever(job, opts, build)
	if job.supply then return true end
	local does = Does(job, KnownAt(GetMaxLevelForPlayerExpansion(), build), opts and opts.shifts)
	return does == nil or #does > 0
end

-- Stands in for Bags() here, as if you had every kind of item. So item keys show from level 1.
local CARRIED = {}
for kind in pairs(SUPPLIES) do CARRIED[kind] = true end

-- kind -> the item whose icon a key shows while you carry nothing of that kind. Not the icon of the kind's spell, because
-- the client has only a placeholder for some, such as Restore Mana.
local SAMPLES = {
	food = 4540, drink = 159, potion = 13446, mana = 13444, rage = 13442, energy = 7676, bandage = 14530,
	healthstone = 9421, soulstone = 16892, managem = 8008, instant = 6947, venom = 2892,
}

-- What Keys.Bags returned: { bars, level, best }. bars and level are Keys.bars and your level at that time.
local found = {}
local function Found()
	local level = UnitLevel("player")
	if found.bars ~= Keys.bars or found.level ~= level then
		found.bars, found.level, found.best = Keys.bars, level, Keys.Bags()
	end
	return found.best
end

-- The icon of a key for items: the item it uses now, else the kind's sample.
-- spell: what the key casts while you carry none, such as Create Healthstone. Then this returns nil instead of a sample.
local function SupplyIcon(job, spell)
	if not job.supply then return nil end
	if job.hand then return C_Spell.GetSpellTexture(job.hand) end   -- the button shows the spell that takes the item
	local best = Found()
	for _, kind in ipairs(job.supply) do
		if best[kind] then return C_Item.GetItemIconByID(best[kind]) end
	end
	local sample = not spell and SAMPLES[job.supply[1]]
	return sample and C_Item.GetItemIconByID(sample) or nil
end

-- Lets the game draw a frame if a coroutine is running this, so long work doesn't freeze it.
local function YieldTurn()
	if ns.Pause then ns.Pause() elseif Shy.HubTurn then Shy.HubTurn() end
end

-- The keys at a level: job -> { key, spell, name, icon, does, ids, whens }. The last three are what Does returned.
-- key is nil if you moved the ability to a button with no key.
--   jobs     from Keys.Jobs, for the same scheme
--   real     see KnownAt
--   scheme   "pad" for the gamepad's spots
local seatCache = { does = {}, ids = {}, whens = {} }   -- reused by every call

function Keys.At(jobs, opts, level, addon, real, scheme)
	opts = opts or {}
	local surface = scheme == "pad" and ns.SURFACE.pad or nil
	local before = addon and addon.db.keysBefore and addon.db.keysBefore[UnitGUID("player")]
	local book = before and (surface and before.pad or before)
	local pinned = book and book.pinned or {}
	local known = KnownAt(level, opts.build and (opts.build()), real)
	wipe(seatCache.does)
	wipe(seatCache.ids)
	wipe(seatCache.whens)
	local seats = Seat(jobs, opts, {}, CARRIED, true, known, pinned, nil, surface, seatCache)
	local Where = surface and surface.KeyOf or KeyOf
	local at = {}
	for i, job in ipairs(jobs) do
		local seat = seats[job]
		if seat then
			local does, ids, whens = seatCache.does[job], seatCache.ids[job], seatCache.whens[job]
			if not does then does, ids, whens = Does(job, known, opts.shifts) end
			local spell = ids and ids[1]
			if pinned[job.name] then seat = Where(pinned[job.name], opts) end
			at[job] = { key = seat, spell = spell, name = does and does[1], does = does or {}, ids = ids or {}, whens = whens or {},
				icon = SupplyIcon(job, spell) or spell and C_Spell.GetSpellTexture(spell) or job.make and select(2, job.make()) or nil }
		end
		if i % 4 == 0 then YieldTurn() end
	end
	return at
end

-- The levels where the keys can change: level 1, and every level that brings a spell of a job. level -> true.
local function Turning(jobs, build, top)
	local at = { [1] = true }
	for i, job in ipairs(jobs) do
		for _, line in ipairs(job) do
			for id in line:gmatch("(%d+)") do
				local level = Learned(tonumber(id), build)
				if level and level >= 1 and level <= top then at[level] = true end
			end
		end
		if i % 8 == 0 then YieldTurn() end
	end
	return at
end

-- Two counters. Whatever you work out from the keys is outdated once one of them has changed.
-- Keys.gen goes up when the keys are set up or put back, or when your spells, talents or way of moving change.
-- Keys.bars goes up when a button, macro, key binding or bag may have changed, or when the game has loaded an item in a bag.
Keys.gen = 0
Keys.bars = 0
do
	local bars = CreateFrame("Frame")
	for _, event in ipairs({ "ACTIONBAR_SLOT_CHANGED", "UPDATE_MACROS", "UPDATE_BINDINGS", "BAG_UPDATE_DELAYED" }) do
		bars:RegisterEvent(event)
	end
	bars:SetScript("OnEvent", function() Keys.bars = Keys.bars + 1 end)
end

-- The last story: { stamp, levels, changes, story, jobs, current, could, scheme, plays }.
--   current   your level
--   could     the keys at your level if you had trained everything
--   plays     Keys.Play's cache, by level
local told = {}

-- What Keys.Story was last called with. If it's all the same, the last story is returned without making a stamp.
local asked = {}
local function Asked(jobs, opts, addon, build, scheme)
	return asked.jobs == jobs and asked.opts == opts and asked.addon == addon and asked.build == build
		and asked.gen == Keys.gen and asked.bars == Keys.bars and asked.look == Keys.look and asked.scheme == scheme
		and asked.level == UnitLevel("player") and asked.told == told and asked.live == ns.live
end
local function Ask(jobs, opts, addon, build, scheme)
	asked.jobs, asked.opts, asked.addon, asked.build = jobs, opts, addon, build
	asked.gen, asked.bars, asked.look, asked.scheme = Keys.gen, Keys.bars, Keys.look, scheme
	asked.level, asked.told, asked.live = UnitLevel("player"), told, ns.live
end

-- A string of everything a story depends on: the same string means the same story. It uses the jobs' names and keys,
-- because Keys.Jobs can return a new table each time. Gamepad spots have no bindings to include.
local function Stamp(jobs, build, addon, scheme)
	local pad = scheme == "pad"
	local parts = { tostring(build), scheme, Keys.gen, tostring(addon), UnitLevel("player"), tostring(pad and Keys.PadReady()) }
	for _, job in ipairs(jobs) do
		parts[#parts + 1] = tostring(job.name)
		parts[#parts + 1] = tostring(job.key)
		if job.key and not pad then parts[#parts + 1] = Action(job.key) end
		if job.supply then parts[#parts + 1] = tostring(SupplyIcon(job, true)) end
	end
	if not pad then
		for _, key in ipairs(Scheme().prime) do parts[#parts + 1] = Action(key) end
	end
	return table.concat(parts, "|")
end

local NONE = {}   -- read only

-- The keys at every level. scheme: "pad" for the gamepad. Anything else means the keyboard, the way you move.
-- Returns the cached tables, so don't change them:
--   levels    [level] = what Keys.At returns
--   changes   [level] = { { job, kind, key, name, icon }, ... }. kind: "new", "moved", or "grows" for a new ability on
--             the same key.
--   story     [job] = { { level, name, icon, talent }, ... }: every ability its key gets
--   jobs      the jobs from Keys.Jobs
function Keys.Story(jobs, opts, addon, scheme)
	opts = opts or {}
	scheme = scheme == "pad" and "pad" or Keys.Scheme()
	local pad = scheme == "pad" and scheme or nil
	local build = opts.build and (opts.build())
	if told.stamp and Asked(jobs, opts, addon, build, scheme) then return told.levels, told.changes, told.story, told.jobs end
	local given = jobs
	jobs = Keys.Jobs(jobs, build, pad)
	YieldTurn()
	local stamp = Stamp(jobs, build, addon, scheme)
	if told.stamp == stamp then
		Ask(given, opts, addon, build, scheme)
		return told.levels, told.changes, told.story, told.jobs
	end
	-- HOT.stories has the last few, for a player who switches between two previews.
	local kept = HOT.stories[stamp]
	if kept then
		told = kept
		Ask(given, opts, addon, build, scheme)
		return told.levels, told.changes, told.story, told.jobs
	end
	local top = GetMaxLevelForPlayerExpansion()
	local turning = Turning(jobs, build, top)
	YieldTurn()
	local current = math.max(1, math.min(top, UnitLevel("player")))
	local real = { learns = Learns(opts.knows), known = {} }
	turning[current], turning[math.min(top, current + 1)] = true, true
	local levels, changes, story = {}, {}, {}
	local was = {}
	for level = 1, top do
		if not turning[level] then
			levels[level], changes[level] = was, NONE
		else
			YieldTurn()
			local at = Keys.At(jobs, opts, level, addon, level <= current and real or nil, pad)
			local here = {}
			for j, job in ipairs(jobs) do
				local now, before = at[job], was[job]
				local kind
				if now and not before then
					kind = "new"
				elseif now and now.key ~= before.key then
					kind = "moved"
				elseif now and now.name ~= before.name then
					kind = "grows"
				end
				if kind then here[#here + 1] = { job = job, kind = kind, key = now.key, name = now.name, icon = now.icon } end
				if now then
					story[job] = story[job] or {}
					local steps = story[job]
					if #now.does == 0 and #steps == 0 then steps[1] = { level = level, icon = now.icon } end
					for i, name in ipairs(now.does) do
						local seen = false
						for _, step in ipairs(steps) do
							if step.name == name then seen = true end
						end
						if not seen then
							steps[#steps + 1] = { level = level, name = name, icon = C_Spell.GetSpellTexture(now.ids[i]),
								talent = select(2, Learned(now.ids[i], build)) }
						end
					end
				end
				if j % 4 == 0 then YieldTurn() end
			end
			levels[level], changes[level], was = at, here, at
		end
	end
	YieldTurn()
	told = { stamp = stamp, levels = levels, changes = changes, story = story, jobs = jobs, current = current,
		could = Keys.At(jobs, opts, current, addon, nil, pad), scheme = scheme }
	if HOT.told >= HOT.tells then HOT.stories, HOT.told = {}, 0 end
	HOT.stories[stamp], HOT.told = told, HOT.told + 1
	Ask(given, opts, addon, build, scheme)
	return levels, changes, story, jobs
end

---------------------------------------------------------------------------
-- How to play
---------------------------------------------------------------------------

-- The part of a class's guide for a level. opts.play is a list of brackets:
-- { from = level, build, tip, single = { { job name, when to press it, as }, ... }, cleave = { ... } }.
-- A bracket for the build comes first, then one with no build. In both cases the latest one by that level.
local function Bracket(play, build, level)
	local plain, own
	for _, bracket in ipairs(play or {}) do
		if bracket.from <= level then
			if bracket.build == nil then
				if not plain or bracket.from > plain.from then plain = bracket end
			elseif bracket.build == build then
				if not own or bracket.from > own.from then own = bracket end
			end
		end
	end
	return own or plain
end

-- The name and spell ID a guide step means, because a key can cast several. as: a part of the macro condition to look
-- for, such as "stance:3". Without it, the first ability that doesn't need stealth. info: from Keys.At.
local function Fighting(info, as)
	local first
	for i, clause in ipairs(info.whens or NONE) do
		if as then
			if clause:find(as, 1, true) then return info.does[i], info.ids[i] end
		elseif not clause:find("[%[,]%s*stealth") then
			return info.does[i], info.ids[i]
		end
		first = first or i
	end
	if first then return info.does[first], info.ids[first] end
end

-- The key of 1 2 3 that has a stance's spell, or nil. laid: the jobs from Keys.Jobs, if you already have them.
local function StayKey(opts, spell, laid)
	for _, entry in ipairs(watched) do
		if entry.opts == opts then
			for _, job in ipairs(laid or Keys.Jobs(entry.jobs, opts.build and (opts.build()))) do
				local stands = job.spell
				for _, id in ipairs(type(stands) == "table" and stands or { stands }) do
					if id == spell then return job.key end
				end
			end
		end
	end
end

-- The stance, form or aura to stay in at a level, as a guide step, or nil: { name, spell, icon, key, when, alert, word,
-- on, index }. It's the first one of opts.keep that you have.
--   on      whether it's active now. nil at another level, or when the game keeps that secret.
--   index   its place on the stance bar
--   word    "stance", "form" or "aura"
function Keys.Keep(opts, level, laid, scheme)
	local pad = scheme == "pad"
	local lists = opts and opts.keep
	if not lists then return nil end
	local build = opts.build and (opts.build())
	local list = lists[build] or lists.plain
	if not list then return nil end
	local current = math.max(1, math.min(GetMaxLevelForPlayerExpansion(), UnitLevel("player")))
	level = level or current
	local known = KnownAt(level, build, level <= current and { learns = Learns(opts.knows) } or nil)
	local spell, name
	for _, id in ipairs(list) do
		if known[id] then
			spell, name = id, known[id]
			break
		end
	end
	if not spell then return nil end
	local step = { name = name, spell = spell, job = true, icon = C_Spell.GetSpellTexture(spell), word = opts.keeps or "stance" }
	step.key = StayKey(opts, spell, laid)
	local wheel = pad and not step.key and Keys.WHEEL[select(2, UnitClass("player"))]
	for i = 1, GetNumShapeshiftForms() do
		local _, active, _, id = GetShapeshiftFormInfo(i)
		local found = id ~= nil and not issecretvalue(id) and C_Spell.GetSpellName(id)
		if found == name then
			step.index = i
			if not pad then step.key = step.key or GetBindingKey("SHAPESHIFTBUTTON" .. i) end
			if level == current and not issecretvalue(active) then step.on = active and true or false end
			break
		end
	end
	if step.on == true then
		step.when = "it's on"
	elseif step.on == false then
		step.alert = true
		step.when = step.key and ("it's off: press " .. Keys.Key(step.key))
			or wheel and "it's off: pick it on the class wheel" or "it's off: click its button"
	else
		step.when = "keep it on"
	end
	return step
end

-- The How to play guide for a level, or nil:
--   { tip, from, build, keep, single = { { job, key, name, spell, icon, when, untrained }, ... }, cleave = { ... } }
-- Abilities you can't have yet at that level are left out. At your own level, ones you could train by now are included
-- with untrained = true and no key.
-- The answer is kept with the story, all but `keep`.
function Keys.Play(jobs, opts, level, addon, scheme)
	opts = opts or {}
	local build = opts.build and (opts.build())
	local bracket = Bracket(opts.play, build, level)
	if not bracket then return nil end
	local levels, _, _, laid = Keys.Story(jobs, opts, addon, scheme)
	local plays = told.plays
	if not plays then
		plays = {}
		told.plays = plays
	end
	local kept = plays[level]
	if kept and kept.bracket == bracket then
		-- Your stance can change without a new story, so this part is read every time.
		kept.play.keep = Keys.Keep(opts, level, laid, told.scheme)
		return kept.play
	end
	local at = levels[level] or NONE
	local named = {}
	for _, job in ipairs(laid) do named[job.name] = job end
	local function Steps(list)
		local out = {}
		for i, step in ipairs(list or {}) do
			local job = named[step[1]]
			local info = job and at[job]
			local could = not (info and info.key) and level == told.current and job and told.could and told.could[job]
			if info and info.key then
				local name, spell = Fighting(info, step.as)
				out[#out + 1] = { job = job, key = info.key, name = name or info.name or job.name, spell = spell or info.spell,
					icon = spell and C_Spell.GetSpellTexture(spell) or info.icon, when = step[2] }
			elseif could then
				local name, spell = Fighting(could, step.as)
				out[#out + 1] = { job = job, name = name or could.name or job.name, spell = spell or could.spell,
					icon = spell and C_Spell.GetSpellTexture(spell) or could.icon, when = "learn it at your trainer", untrained = true }
			end
			if i % 2 == 0 then YieldTurn() end
		end
		return out
	end
	local play = { tip = bracket.tip, from = bracket.from, build = bracket.build, single = Steps(bracket.single), cleave = Steps(bracket.cleave),
		keep = Keys.Keep(opts, level, laid, told.scheme) }
	plays[level] = { bracket = bracket, play = play }
	return play
end

---------------------------------------------------------------------------
-- What you can train
---------------------------------------------------------------------------

-- Whether a job would have an ability now if you visited your trainer. Reads the last story.
function Keys.CouldTrain(job)
	return told.could ~= nil and told.could[job] ~= nil and told.levels ~= nil
		and told.levels[told.current] ~= nil and told.levels[told.current][job] == nil
end

-- What you can train now, in the order to buy it: new abilities from the guide, then new ranks of the ones it uses,
-- then the rest. play: Keys.Play at your level. Each untrained step in it gets its price as its `when` text.
-- Returns { { name, rank, cost, key, new }, ... } and what it all costs, in copper. A cost is nil until ShyQuest has
-- read it at your trainer, and the total is nil if any cost is.
function Keys.Training(play)
	local quest = Shy.addons.Quest
	local due = quest and quest.Training and quest:Training() or NONE
	local priced = {}            -- name -> { cost = all its ranks together, or nil, rank = the highest }
	for _, spell in ipairs(due) do
		local entry = priced[spell.name]
		if not entry then
			entry = { cost = 0, level = 0 }
			priced[spell.name] = entry
		end
		entry.cost = entry.cost and spell.cost and entry.cost + spell.cost or nil
		if (spell.level or 0) >= entry.level then entry.rank, entry.level = spell.rank, spell.level or 0 end
	end
	local out, taken = {}, {}
	local function Add(name, key, new, rank)
		if taken[name] then return end
		taken[name] = true
		local entry = priced[name]
		out[#out + 1] = { name = name, key = key, new = new, rank = not new and entry and entry.rank or rank,
			cost = entry and entry.cost or nil }
	end
	local steps = {}
	for _, kind in ipairs({ "single", "cleave" }) do
		for _, step in ipairs(play and play[kind] or NONE) do steps[#steps + 1] = step end
	end
	for _, step in ipairs(steps) do
		if step.untrained then Add(step.name, step.job.key, true) end
	end
	for _, step in ipairs(steps) do
		if not step.untrained and priced[step.name] then Add(step.name, step.key, false) end
	end
	for _, spell in ipairs(due) do
		if not taken[spell.name] then Add(spell.name, nil, false) end
	end
	local sum = 0
	for _, entry in ipairs(out) do sum = sum and entry.cost and sum + entry.cost or nil end
	local gold, most = Shy.Money(), #out > 0 and sum or 0
	for _, step in ipairs(steps) do
		local entry = step.untrained and priced[step.name]
		if entry and entry.cost then
			step.when = entry.cost <= gold and ("train it: %s"):format(UI.Money(entry.cost, true, 10))
				or ("train it: %s short"):format(UI.Money(entry.cost - gold, true, 10))
			if entry.cost > most then most = entry.cost end
		end
	end
	-- With this much gold or more, none of the texts change, so Tips.lua can skip updates.
	Keys.goldMost = most > 0 and most or nil
	return out, #out > 0 and sum or nil
end

-- What to train first with the gold you have, as text. nil if there's nothing to train. Takes what Keys.Training
-- returned.
function Keys.TrainingSays(list, sum)
	if not list or #list == 0 then return nil end
	-- all: add "and N more" for the names after `to`.
	local function Named(from, to, all)
		local names = {}
		for i = from, math.min(to, #list) do names[#names + 1] = list[i].name end
		local more = all and #list > to and (" and %d more"):format(#list - to) or ""
		if #names > 1 and more == "" then
			return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
		end
		return table.concat(names, ", ") .. more
	end
	if not sum then return ("At your trainer: %s."):format(Named(1, 3, true)) end
	local gold = Shy.Money()
	if sum <= gold then return ("At your trainer: %s, %s. You can afford it all."):format(Named(1, 3, true), UI.Money(sum, true, 11)) end
	-- How many of the first three you can afford. Only those are named, so only those are priced.
	local can, spent = 0, 0
	for i = 1, math.min(3, #list) do
		if spent + list[i].cost > gold then break end
		can, spent = i, spent + list[i].cost
	end
	if can == 0 then
		return ("Train %s first, %s: you're %s short."):format(list[1].name, UI.Money(list[1].cost, true, 11),
			UI.Money(list[1].cost - gold, true, 11))
	end
	return ("Train %s first, %s. You're %s short of the rest."):format(Named(1, can), UI.Money(spent, true, 11),
		UI.Money(sum - gold, true, 11))
end

function Keys.TrainingHover(owner, list)
	local rows, gold = {}, Shy.Money()
	for _, entry in ipairs(list or NONE) do
		local can = entry.cost and entry.cost <= gold
		if entry.cost then gold = gold - entry.cost end
		rows[#rows + 1] = { text = entry.name .. (entry.rank and entry.rank ~= "" and (" (" .. entry.rank .. ")") or "")
			.. (entry.new and entry.key and ("  on " .. Keys.Key(entry.key)) or ""),
			right = entry.cost and UI.Money(entry.cost, true, 10) or "at your trainer",
			rightColor = entry.cost and (can and UI.colors.good or UI.colors.bad) or UI.colors.dim }
	end
	Shy.Hover.Show(owner, { title = "At your trainer", note = UI.Money(GetMoney(), true, 10),
		sections = { { rows = rows } } }, { side = "RIGHT" })
end

-- The levels where the guide for your build changes: level -> true.
function Keys.PlayLevels(opts)
	local out = {}
	local build = opts and opts.build and (opts.build())
	for _, bracket in ipairs(opts and opts.play or {}) do
		if bracket.build == nil or bracket.build == build then out[bracket.from] = true end
	end
	return out
end

-- If a job can't use its key: what that key does now, or "nothing". nil if the job can use it.
function Keys.Busy(job, opts)
	if not job.key then return nil end
	opts = opts or {}
	if Pressable(job.key, opts, job.spare) then return nil end
	local command = Action(job.key)
	if command == "" then return "nothing" end
	return GetBindingName(command)
end

---------------------------------------------------------------------------
-- Changing how you move
---------------------------------------------------------------------------

-- Sets your keys up again for the way you move now. Abilities you moved go back to their default keys.
-- Returns false if it can't, such as in combat.
function Keys.Rescheme()
	if ns.T.asleep then return false end
	local mine = watched[1]
	local laid = mine ~= nil and Keys.Has(mine.addon)
	if not laid and not Hot.On() then return true end
	if laid and Keys.Paused(mine.addon) then return true end
	if InCombatLockdown() then return false end
	if laid then Keys.Revert(mine.addon, "keys") end
	if Hot.On() then Hot.Take(mine and mine.opts) end
	local result = laid and ns.Relay(mine.addon, mine.jobs, mine.opts)
	if result then
		mine.waiting = result.waiting
		mine.addon:Print(("your keys are set up for %s now."):format(Scheme().name))
	end
	return true
end

-- Picks "wasd" or "asdf", or nil to go by your forward key again. If your keys are set up, they change with it.
-- Returns false if it can't, such as in combat.
function Keys.SetScheme(scheme)
	if Keys.SCHEMES[scheme] and Keys.SCHEMES[scheme].pad then return false end
	if not Keys.SCHEMES[scheme] or scheme == Keys.Scheme() then
		DB().keysMove = Keys.SCHEMES[scheme] and scheme or nil
		return true
	end
	if InCombatLockdown() and (Hot.On() or (watched[1] and Keys.Has(watched[1].addon))) then return false end
	DB().keysMove = scheme
	Keys.Rescheme()
	Shy:Fire("SHY_KEYS_SCHEME", scheme)
	return true
end

-- For the files after this one.
ns.NONE, ns.KnownAt = NONE, KnownAt
