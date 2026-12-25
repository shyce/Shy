-- Quest items in your bank and mailbox. Status sorts every item into one of these:
--   now    a quest needs it before you're next at a bank
--   later  a quest will need it, but it can wait in the bank
--   over   no quest needs it anymore
-- From that come the "bank" and "mailbox" errands, the moves at the open bank (Stash.Move), the quest marks in your
-- bags (Bags.lua) and a line in item tooltips (Hover.lua).
--
-- How it's worked out, each step kept until something it depends on changes:
--   Way     the items the guide's next steps need. nil without a guide
--   Ledger  those, plus what the quests in your log need. Also which of them are in the bank or mailbox (`banked`)
--   Plan    what to fetch: what `banked` has that your bags are short of
--
-- The game may not know what's in the bank until you open it, so quest items seen there are saved per character
-- (ns.char.banked, and ns.char.mailed for the mailbox). Before the first visit, ShyBags' records are used.
-- "/shy quest bank" copies a report of all this.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, G = ns.Data, ns.World, ns.Log, ns.Route, ns.Guide
local UI = Shy.UI
local lib = G.lib
local Ids, Step, Wanted, Saved, Place, Applies = lib.Ids, lib.Step, lib.Wanted, lib.Saved, lib.Place, lib.Applies
local Side, Following = lib.Side, lib.Following

local Stash = {}
ns.Stash = Stash

T.defaults.stash = {
	take = true,             -- the errands for quest items in the bank or mailbox
	away = true,             -- the errand to put items away when you pass a banker
	auto = true,             -- take out what your quests need when you open the bank
	autoAway = false,        -- put away what can wait when you open the bank
}

local LOOK = 200             -- the most guide steps to read ahead
local HOPS = 3               -- how many of the guides after this one to read into
local BY_BANK = 500          -- yards: a guide step this close to a banker counts as a visit to the bank
local AWHILE = 30            -- steps: items needed sooner than this stay in your bags
local NEAR = 300             -- yards: how close a banker must be to offer putting things away
local WORTH = 400            -- yards a banker may be out of your way when there's something to take out
local AGAIN = 30             -- seconds before Quicker compares again
local AT_BANK = 20           -- seconds to allow for using the bank
-- In yards. bank, mail: within this of the place, you're in its town (Leaving, Waits). box: a mailbox this close to a
-- friendly innkeeper or banker is one you can use.
local TOWN = { bank = 600, mail = 300, box = 250 }
local FAR = math.huge        -- a need's `at` when it's further ahead than the steps that were read
local NONE = {}

-- Bankers and mailboxes

-- Every friendly banker: { npc, map, x, y, continent, north, west }. Also returns [map] = true for maps with one.
local bankers, bankMaps, bankersFor
local stood = setmetatable({}, { __mode = "k" })   -- [guide step] = the result of Stands
local function Bankers()
	local side = L.Side()
	if bankersFor ~= side then
		bankers, bankMaps, bankersFor = {}, {}, side
		wipe(stood)
		for _, id in ipairs(D.Town("bank")) do
			local npc = D.Npc(id)
			for _, place in ipairs(npc and L.Friendly(npc) and npc.places or NONE) do
				for i = 1, place.dungeon and 0 or #place.points, 2 do
					local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
					if north then
						bankMaps[place.map] = true
						bankers[#bankers + 1] = { npc = npc, map = place.map, x = place.points[i], y = place.points[i + 1],
							continent = continent, north = north, west = west }
					end
				end
			end
		end
	end
	return bankers, bankMaps
end

-- Every mailbox in your faction's towns: { map, x, y, continent, north, west }. The data doesn't say whose a mailbox
-- is, so it needs a friendly innkeeper or banker nearby.
local boxes, boxesFor
local function Boxes()
	local side = L.Side()
	if boxesFor ~= side then
		boxes, boxesFor = {}, side
		local friends = {}
		for _, kind in ipairs({ "inn", "bank" }) do
			for _, id in ipairs(D.Town(kind)) do
				local npc = D.Npc(id)
				for _, place in ipairs(npc and L.Friendly(npc) and npc.places or NONE) do
					for i = 1, place.dungeon and 0 or #place.points, 2 do
						local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
						if north then friends[#friends + 1] = { continent, north, west } end
					end
				end
			end
		end
		for _, id in ipairs(D.Town("mail")) do
			local object = D.Object(id)
			for _, place in ipairs(object and object.places or NONE) do
				for i = 1, place.dungeon and 0 or #place.points, 2 do
					local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
					for _, friend in ipairs(north and friends or NONE) do
						if friend[1] == continent and W.Between(north, west, friend[2], friend[3]) <= TOWN.box then
							boxes[#boxes + 1] = { map = place.map, x = place.points[i], y = place.points[i + 1], continent = continent,
								north = north, west = west }
							break
						end
					end
				end
			end
		end
	end
	return boxes
end

-- The nearest place in one of those lists on your continent, and its distance in yards (a straight line).
local function NearestOf(list)
	if not W.Known() then return nil end
	local best, least
	for _, at in ipairs(list) do
		if at.continent == W.continent then
			local yards = W.Between(W.north, W.west, at.north, at.west)
			if not least or yards < least then best, least = at, yards end
		end
	end
	return best, least
end

local function Nearest()
	return NearestOf(Bankers())
end

-- What the guide needs next

-- Whether a guide step is near a bank, away from one, or has no place.
local BY, AWAY, NOWHERE = 1, 2, 3
local function Stands(step)
	local where = stood[step]
	if where then return where end
	where = NOWHERE
	for _, element in ipairs(step.elements) do
		local at = element.command == "goto" and Place(element)
		if at and at.north then
			where = AWAY
			for _, banker in ipairs(Bankers()) do
				if banker.continent == at.continent and W.Between(at.north, at.west, banker.north, banker.west) <= BY_BANK then
					stood[step] = BY
					return BY
				end
			end
		end
	end
	stood[step] = where
	return where
end

-- Adds the items a guide step needs you to have, three entries each: item, quest (or false), count (or false).
-- Turning in a quest needs its objective items and any item it gave you. Working on an objective needs that
-- objective's item and the item the quest gave you.
local READ = { collect = true, complete = true, turnin = true }
local function AddFact(fact, item, quest, count)
	local n = #fact
	fact[n + 1], fact[n + 2], fact[n + 3] = item, quest or false, count or false
end

local function Read(step, fact)
	for _, element in ipairs(step.elements) do
		local command = element.command
		if READ[command] and (not element.cond or Applies(element.cond)) then
			local ids = Ids(element)
			if command == "collect" then
				if ids[1] and ids[1] > 0 then AddFact(fact, ids[1], ids[3] and ids[3] > 0 and ids[3] or nil, ids[2]) end
			elseif ids[1] and ids[1] > 0 then
				local quest = ids[1]
				local counts = command == "complete" and element.counts
				if counts and counts.kind == "i" then AddFact(fact, counts.id, quest) end
				local data = D.Quest(quest)
				for _, token in ipairs(data and data.goals or NONE) do
					if token.kind == "s" or (token.kind == "i" and command == "turnin") then AddFact(fact, token.id, quest) end
				end
			end
		end
	end
end

-- What Way needs to know about a guide step, worked out once per step. The items from Read are the list part.
--   key     your level and settings when it was made. They decide which parts of a step apply to you
--   wanted  whether the step applies to you
--   side    whether it's a side step
--   hands   the quests it turns in
local applied = 0            -- goes up when a setting changes
local facts = setmetatable({}, { __mode = "k" })
local function Key()
	return applied * 1000 + L.Level()
end
local function Facts(step, key)
	local fact = facts[step]
	if fact and fact.key == key then return fact end
	fact = { key = key, wanted = Wanted(step) }
	if fact.wanted then
		fact.side = Side(step) and true or false
		Read(step, fact)
		for _, element in ipairs(step.elements) do
			local quest = element.command == "turnin" and (not element.cond or Applies(element.cond)) and Ids(element)[1]
			if quest and quest > 0 then
				fact.hands = fact.hands or {}
				fact.hands[#fact.hands + 1] = quest
			end
		end
	end
	facts[step] = fact
	return fact
end

-- Calls add(item, quest, count) for each item a step needs, except for quests you've turned in.
local function Asks(step, add)
	local fact = Facts(step, Key())
	for i = 1, #fact, 3 do
		local quest = fact[i + 1]
		if not (quest and L.Done(quest)) then add(fact[i], quest or nil, fact[i + 2] or nil) end
	end
end

-- Way(over) reads the guide's next steps, and returns nil without a guide or:
--   needs    [item] = { item, at, quest, count, quests }. at: how many steps ahead it's first needed. quest: the quest
--            that needs it there. count: how many, if the step says. quests: [quest] = true for all of them
--   bank     how many steps ahead the guide next visits a bank. nil if not in the steps that were read
--   turnins  [quest] = how many steps ahead it's turned in
--   hands    [quest] = whether the guide turns it in at all. Ledger fills this in
--   steps    how many steps were read
-- Nothing changes `needs` later, so others may keep them.
-- With `over` (see R.AddWarm) it works in turns, and returns false until it's done.
local way, wayJob
local function Way(over)
	local guide, main = G.current, G.active and G.active[1]
	if not (ns.Following() and guide and main and not main.side and Side and Following) then
		way, wayJob = nil, nil
		return nil
	end
	local saved = Saved(guide)
	local from = main.first and saved.floor or main.step.index
	if way and way.guide == guide and way.from == from and way.version == L.version and way.applied == applied then return way end
	local job = wayJob
	if not (job and job.guide0 == guide and job.from0 == from and job.version == L.version and job.applied == applied) then
		job = {
			guide0 = guide, from0 = from, version = L.version, applied = applied,
			guide = guide, index = from, done = saved.done, dropped = saved.dropped,
			ordinal = 0, left = false, hops = 0, key = Key(),
			out = { guide = guide, from = from, version = L.version, applied = applied, needs = {}, hands = {}, turnins = {} },
		}
		wayJob = job
	end
	local out = job.out
	local needs, turnins, key = out.needs, out.turnins, job.key
	local checked = 0
	while job.guide and job.ordinal < LOOK do
		local cur = job.guide
		local raw = cur.raw
		while job.index <= #raw do
			if over and checked >= 8 then
				checked = 0
				if over() then return false end
			end
			checked = checked + 1
			local index = job.index
			job.index = index + 1
			local step = Step(cur, index)
			local fact = step and Facts(step, key)
			if fact and fact.wanted and not (job.done and job.done[index]) then
				if not fact.side then
					-- The bank you may be at now isn't the next one, so the guide has to leave it first.
					local where = Stands(step)
					if where == AWAY then
						job.left = true
					elseif where == BY and job.left and not out.bank then
						out.bank = job.ordinal
					end
				end
				for i = 1, #fact, 3 do
					local item, quest = fact[i], fact[i + 1]
					-- The first step that needs it counts. Skip quests you've turned in or dropped from this guide.
					if not needs[item] and not (quest and (L.Done(quest) or (job.dropped and job.dropped[quest]))) then
						needs[item] = { item = item, at = job.ordinal, quest = quest or nil, count = fact[i + 2] or nil,
							quests = quest and { [quest] = true } or NONE }
					end
				end
				for _, quest in ipairs(fact.hands or NONE) do
					turnins[quest] = turnins[quest] or job.ordinal
				end
				if not fact.side then
					job.ordinal = job.ordinal + 1
					if job.ordinal >= LOOK then break end
				end
			end
		end
		if job.ordinal >= LOOK then break end
		job.hops = job.hops + 1
		job.guide = job.hops <= HOPS and Following(cur) or nil
		job.done, job.dropped, job.index = nil, nil, 1
	end
	out.steps = job.ordinal
	way, wayJob = out, nil
	return way
end

-- Whether an item is needed before the guide's next visit to a bank. `road` is Way's result everywhere below.
local function Due(need, road)
	return need.at ~= FAR and (not (road and road.bank) or need.at < road.bank)
end

-- Whether to carry an item instead of leaving it in the bank. If it's needed soon after the next bank, storing it
-- isn't worth the trouble. The marks, taking out and putting away all have to use this, so they agree.
local function With(need, road)
	return Due(need, road) or need.at < AWHILE
end

local function Sooner(a, b)
	if a.at ~= b.at then return a.at < b.at end
	return a.item < b.item
end

-- What the bank and mailbox have

-- banks: [item] = how many are in the bank, kept until the bank changes. bankEpoch goes up when the bank or mailbox
-- changes, bagEpoch when your bags do.
local banks, bankEpoch, bagEpoch = {}, 0, 0

-- [item] = count, from ShyBags' records of this character. `what` is "Banked" or "Mailed".
local function Seen(what)
	local bags = Shy.addons.Bags
	return bags and bags[what] and bags[what](bags) or NONE
end

-- The game's count or the one from your last visit, whichever is higher.
local function Banked(item)
	local count = banks[item]
	if not count then
		local kept = ns.char.banked or Seen("Banked")
		count = math.max(C_Item.GetItemCount(item, true) - C_Item.GetItemCount(item), kept[item] or 0, 0)
		banks[item] = count
	end
	return count
end

-- Saves the quest items in the open bank.
local function ReadBank()
	local kept = {}
	for _, tab in ipairs(C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character) or NONE) do
		for slot = 1, C_Container.GetContainerNumSlots(tab) or 0 do
			local id = C_Container.GetContainerItemID(tab, slot)
			if id and not issecretvalue(id) then
				local item = D.Item(id)
				if item and (item.asks or item.begins) then
					local info = C_Container.GetContainerItemInfo(tab, slot)
					kept[id] = (kept[id] or 0) + (info and info.stackCount or 1)
				end
			end
		end
	end
	ns.char.banked = kept
end

-- How many of an item are in the mailbox: from your last visit or ShyBags' records, whichever is more. ShyBags also
-- knows about mail your other characters sent.
local mails = {}             -- [item] = that count
local function Mailed(item)
	local count = mails[item]
	if not count then
		count = math.max(ns.char.mailed and ns.char.mailed[item] or 0, Seen("Mailed")[item] or 0)
		mails[item] = count
	end
	return count
end

-- Items in the bank or mailbox that a quest gave you to deliver: [item] = quest, or false. No objective and no guide
-- step names them, so nothing else here would find them.
local CARRIED = { held = true, ready = true, failed = true }
local given, givenAt, givenLog
local function Given()
	if givenAt == bankEpoch and givenLog == L.version then return given end
	given, givenAt, givenLog = {}, bankEpoch, L.version
	for _, held in ipairs({ ns.char.banked or Seen("Banked"), ns.char.mailed or NONE, Seen("Mailed") }) do
		for item in pairs(held) do
			if given[item] == nil then
				given[item] = false
				for _, quest in ipairs(ns.Index.Quests(item, true) or NONE) do
					if CARRIED[quest.state] then
						given[item] = quest.id
						break
					end
				end
			end
		end
	end
	return given
end

local function SameCounts(a, b)
	if a == b then return true end
	a, b = a or NONE, b or NONE
	for k, v in pairs(a) do if b[k] ~= v then return false end end
	for k, v in pairs(b) do if a[k] ~= v then return false end end
	return true
end

-- Saves the quest items in the open mailbox, except COD mail. Returns whether the counts changed, and whether there
-- are any.
local function ReadMail()
	local kept, any = {}, false
	for index = 1, GetInboxNumItems() or 0 do
		local _, _, _, _, _, cod, _, count = GetInboxHeaderInfo(index)
		if count and count > 0 and not (cod and cod > 0) then
			for slot = 1, ATTACHMENTS_MAX_RECEIVE do
				local _, id, _, stack = GetInboxItem(index, slot)
				if id and not issecretvalue(id) then
					local item = D.Item(id)
					if item and (item.asks or item.begins) then
						kept[id] = (kept[id] or 0) + (stack or 1)
						any = true
					end
				end
			end
		end
	end
	local had = ns.char.mailed
	local changed = had == nil or not SameCounts(kept, had)
	if changed then ns.char.mailed = kept end
	return changed, any
end

-- Whether First Aid uses this item. Those stay in your bags for Aid.lua.
local mats
local function Mat(item)
	if not mats then
		mats = {}
		for _, text in pairs(ns.data.aid or NONE) do
			for id in (text:match("[^%^]*$") or ""):gmatch("(%d+):%d+") do mats[tonumber(id)] = true end
		end
	end
	return mats[item] == true
end

-- The ledger

-- The guide's needs you should carry that are in the bank or mailbox, soonest first.
local function WayBanked(road)
	if road.bankedAt ~= bankEpoch then
		local banked = {}
		for item, need in pairs(road.needs) do
			if With(need, road) and (Banked(item) > 0 or Mailed(item) > 0) then banked[#banked + 1] = need end
		end
		table.sort(banked, Sooner)
		road.bankedAt, road.banked = bankEpoch, banked
	end
	return road.banked
end

-- Only set while Ledger runs: its `over` table, and Way's result.
local over, under

-- Adds a need from your log or an active guide step, `at` steps ahead. It starts from a copy of Way's need for the
-- item, if there is one.
local function Merge(item, quest, count, at)
	local need = over[item]
	if not need then
		local base = under and under.needs[item]
		need = { item = item, at = base and base.at or at, quest = base and base.quest or quest, count = base and base.count, quests = {} }
		for known in pairs(base and base.quests or NONE) do need.quests[known] = true end
		over[item] = need
	end
	if at < need.at then need.at, need.quest = at, quest or need.quest end
	if count and count > (need.count or 0) then need.count = count end
	if quest then need.quests[quest] = true end
end

local function Now(item, quest, count)
	Merge(item, quest, count, 0)
end

-- Everything you need, from the guide and your log:
--   way     Way's result
--   over    [item] = need, for your log's quests and the active guide steps. Use these before way.needs
--   banked  the needs you should carry that are in the bank or mailbox, soonest first
local ledger
local wrote = 0              -- goes up when the needed items change, but not when only their counts do
local function Ledger()
	if ledger and ledger.stamp == L.stamp and ledger.guide == G.stamp and ledger.bank == bankEpoch and ledger.applied == applied then
		return ledger
	end
	local road = Way()
	local live = road and #G.active or 0
	if ledger and ledger.stamp == L.stamp and ledger.way == road and ledger.live == live and ledger.bank == bankEpoch
		and ledger.applied == applied then
		ledger.guide = G.stamp
		return ledger
	end
	over, under = {}, road
	-- Active side steps can be from earlier in the guide, where Way doesn't look.
	for _, entry in ipairs(road and G.active or NONE) do
		if entry.step then Asks(entry.step, Now) end
	end
	for _, entry in ipairs(L.order) do
		if not entry.failed then
			local far
			for _, goal in ipairs(L.Goals(entry.id)) do
				for _, token in ipairs(goal.tokens) do
					if token.kind == "i" or token.kind == "s" then
						-- When the guide needs it for this quest. If the steps it read don't say, it's FAR when the
						-- guide turns the quest in later on, and now when it never does.
						local base = road and road.needs[token.id]
						local at = base and base.quests[entry.id] and base.at
						if not at then
							if far == nil and road then
								far = road.hands[entry.id]
								if far == nil then
									far = G.HandsIn(entry.id)
									road.hands[entry.id] = far
								end
							end
							at = far and FAR or 0
						end
						Merge(token.id, entry.id, token.kind == "i" and goal.need or 1, at)
					end
				end
			end
		end
	end
	for item, quest in pairs(Given()) do
		if quest and not over[item] then Merge(item, quest, nil, 0) end
	end
	local banked = {}
	for item, need in pairs(over) do
		if With(need, road) and (Banked(item) > 0 or Mailed(item) > 0) then banked[#banked + 1] = need end
	end
	for _, need in ipairs(road and WayBanked(road) or NONE) do
		if not over[need.item] then banked[#banked + 1] = need end
	end
	if #banked > 1 then table.sort(banked, Sooner) end
	local same = ledger ~= nil and ledger.way == road
	for item in pairs(same and over or NONE) do
		if not ledger.over[item] then same = false end
	end
	for item in pairs(same and ledger.over or NONE) do
		if not over[item] then same = false end
	end
	if not same then wrote = wrote + 1 end
	ledger = { stamp = L.stamp, guide = G.stamp, bank = bankEpoch, applied = applied, way = road, live = live, over = over,
		banked = banked }
	over, under = nil, nil
	return ledger
end

-- What to fetch, or { take, quests, post, postQuests, way }:
--   take, quests      from the bank: rows { item, count, quest, at }, soonest first, and [quest] = its rows
--   post, postQuests  the same from the mailbox
-- An item can be in both. Taking it from one makes the other's row smaller or removes it.
local plan
local function Plan()
	local book = Ledger()
	if plan and plan.ledger == book and plan.bags == bagEpoch then return plan end
	local take, quests, post, postQuests = NONE, NONE, NONE, NONE
	local function Row(need, count, rows, by)
		local row = { item = need.item, count = count, quest = need.quest, at = need.at }
		rows[#rows + 1] = row
		for quest in pairs(need.quests) do
			by[quest] = by[quest] or {}
			table.insert(by[quest], row)
		end
	end
	for _, need in ipairs(book.banked) do
		local bank, mail = Banked(need.item), Mailed(need.item)
		local short = need.count and need.count - C_Item.GetItemCount(need.item) or math.max(bank, mail)
		if short > 0 and bank > 0 then
			if take == NONE then take, quests = {}, {} end
			Row(need, math.min(short, bank), take, quests)
		end
		if short > 0 and mail > 0 then
			if post == NONE then post, postQuests = {}, {} end
			Row(need, math.min(short, mail), post, postQuests)
		end
	end
	if plan and take == NONE and post == NONE and plan.take == NONE and plan.post == NONE then
		plan.ledger, plan.bags, plan.way = book, bagEpoch, book.way
	else
		plan = { ledger = book, bags = bagEpoch, take = take, quests = quests, post = post, postQuests = postQuests, way = book.way }
	end
	return plan
end
Stash.Plan = Plan

-- Every need as [item] = need, and the ledger. It builds a new table, so don't call it often.
local function Needs()
	local book = Ledger()
	local needs = {}
	for item, need in pairs(book.way and book.way.needs or NONE) do needs[item] = need end
	for item, need in pairs(book.over) do needs[item] = need end
	return needs, book
end
Stash.Needs = Needs

-- Stash.Status(item) returns:
--   1. "now"    carry it: a quest in your log needs it, or the guide does soon
--      "later"  it can wait in the bank: the guide needs it later, or a quest you haven't taken does
--      "over"   every quest it was for is done, dropped or not worth doing
--      nil      it isn't for a quest
--   2. the quest it's for
--   3. a number to sort by, lower for sooner. It combines guide steps, quest level and quest id, so one quest's items
--      stay together
local status, because, soon, statusAt = {}, {}, {}, {}
local SOON = { step = 2 ^ 28, level = 2 ^ 20, levels = 255 }

local function Soon(at, quest)
	local data = quest and D.Quest(quest)
	local level = math.max(0, math.min(data and data.level or 0, SOON.levels))
	return math.min(at or FAR, LOOK + 1) * SOON.step + level * SOON.level + (quest or 0) % SOON.level
end

local function Judge(item, book)
	local need = book.over[item] or (book.way and book.way.needs[item])
	if need then return With(need, book.way) and "now" or "later", need.quest, need.at end
	local quests, behind = ns.Index.Quests(item, true)
	local ahead
	for _, quest in ipairs(quests or NONE) do
		local state = quest.state
		-- An item the quest gave you.
		if CARRIED[state] then return "now", quest.id, 0 end
		if not ahead and (state == "open" or ((state == "outgrown" or state == "far") and book.way and G.Uses(quest.id))) then
			ahead = quest.id
		end
	end
	if ahead then return "later", ahead end
	if behind then return "over" end
end

local function Status(item)
	if not ns.char then return nil end
	local book = Ledger()
	if statusAt[1] ~= wrote or statusAt[2] ~= L.version or statusAt[3] ~= applied then
		wipe(status)
		wipe(because)
		wipe(soon)
		statusAt[1], statusAt[2], statusAt[3] = wrote, L.version, applied
	end
	local known = status[item]
	if known == nil then
		local quest, at
		known, quest, at = Judge(item, book)
		known = known or false
		status[item], because[item] = known, quest
		if known == "now" or known == "later" then soon[item] = Soon(at, quest) end
	end
	return known or nil, because[item], soon[item]
end
Stash.Status = Status

-- How many of an item to take out of the bank, and out of the mailbox.
function Stash.Fetch(item)
	if not ns.char then return 0, 0 end
	local found = Plan()
	local bank, mail = 0, 0
	for _, row in ipairs(found.take) do
		if row.item == item then bank = row.count end
	end
	for _, row in ipairs(found.post) do
		if row.item == item then mail = row.count end
	end
	return bank, mail
end

-- A number that changes when any item's Status may have.
function Stash.Stamp()
	Ledger()
	return (wrote % 4096) * 16777216 + (L.version % 4096) * 4096 + applied % 4096
end

-- Two numbers that change with your bags and with your bank or mailbox. Stash.Fetch depends on both.
function Stash.Epochs() return bagEpoch, bankEpoch end

-- [item] = how many of it are in these containers, for the items that pass test(id, bag, slot).
local function Walk(containers, test)
	local found = {}
	for _, bag in ipairs(containers) do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local id = C_Container.GetContainerItemID(bag, slot)
			if id and not issecretvalue(id) and (found[id] or test(id, bag, slot)) then
				local info = C_Container.GetContainerItemInfo(bag, slot)
				found[id] = (found[id] or 0) + (info and info.stackCount or 1)
			end
		end
	end
	return found
end

local function Carried()
	local bags = {}
	for bag = Enum.BagIndex.Backpack, NUM_TOTAL_EQUIPPED_BAG_SLOTS do bags[#bags + 1] = bag end
	return bags
end

-- Turns [item] = count into rows { item, count, quest, at }, sorted by item.
local function Rows(found)
	local out = {}
	for item, count in pairs(found) do
		local _, quest = Status(item)
		out[#out + 1] = { item = item, count = count, quest = quest, at = 0 }
	end
	table.sort(out, Sooner)
	return out
end

-- Whether an item may be put away. Never things you use, like food, potions, gear or ammo, even if a quest needs
-- them later.
local function Stows(item)
	local class = select(6, C_Item.GetItemInfoInstant(item))
	local kinds = Enum.ItemClass
	return (class == kinds.Tradegoods or class == kinds.Questitem or class == kinds.Miscellaneous or class == kinds.Gem) and not Mat(item)
end

-- Rows for what to put away from your bags. It scans your bags, so only call it near a banker.
local later
local function Later()
	local stamp = Stash.Stamp()
	if later and later.stamp == stamp and later.bags == bagEpoch then return later.rows end
	local rows = Rows(Walk(Carried(), function(item)
		return Status(item) == "later" and Stows(item)
	end))
	later = { stamp = stamp, bags = bagEpoch, rows = rows }
	return rows
end
Stash.Later = Later

-- Rows for the quest items in the open bank that no quest needs anymore. Only items the game itself marks as quest
-- items.
local function Leftovers()
	return Rows(Walk(C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character) or NONE, function(item, bag, slot)
		if Status(item) ~= "over" then return false end
		local quest = C_Container.GetContainerItemQuestInfo(bag, slot)
		return quest ~= nil and (quest.isQuestItem or quest.questID ~= nil) and true or false
	end))
end

-- Words

local function ItemName(id)
	return C_Item.GetItemNameByID(id) or D.Name("items", id) or "item"
end

local function QuestName(id)
	local entry, quest = L.entries[id], D.Quest(id)
	return entry and entry.title or quest and quest.name or "a quest"
end

local function Counted(row)
	return ("%d %s"):format(row.count, ItemName(row.item))
end

-- "4 Goretusk Liver, 3 Okra and 2 more"
local function Listed(rows, most)
	local out = {}
	for i = 1, math.min(#rows, most or 3) do out[i] = Counted(rows[i]) end
	local text = table.concat(out, ", ")
	if #rows > #out then text = ("%s and %d more"):format(text, #rows - #out) end
	return text
end

local function Them(rows)
	return (#rows == 1 and rows[1].count == 1) and "it" or "them"
end

-- What some rows are for: the quest's name, "3 quests", or nil if they're for none.
local function For(rows)
	local seen, count, one = {}, 0, nil
	for _, row in ipairs(rows) do
		if row.quest and not seen[row.quest] then seen[row.quest], count, one = true, count + 1, row.quest end
	end
	if count == 1 then return QuestName(one) end
	return count > 1 and ("%d quests"):format(count) or nil
end

-- A stop's title, short enough that the card doesn't cut it: "Bank: Okra", or "Bank: 3 quest items".
local FITS = 24                       -- letters
local SHOWN = { take = 3, put = 2 }   -- how many items the card lists before "and n more"
local function Title(name, take, put)
	if #take > 0 and #put > 0 then return ("%s: take %d, put away %d"):format(name, #take, #put) end
	local rows, verb, things = take, "", "quest item"
	if #take == 0 then rows, verb, things = put, "put away ", "" end
	local one = #rows == 1 and ("%s: %s%s"):format(name, verb, ItemName(rows[1].item))
	if one and #one <= FITS then return one end
	if things == "" then return ("%s: put away %d"):format(name, #rows) end
	return ("%s: %d %s%s"):format(name, #rows, things, #rows == 1 and "" or "s")
end

-- The errands
--
-- Stop decides whether the bank or mailbox is worth a stop, and why. The functions before it are its rules. In them,
-- `lead` is the route's first stop, `rows` what the place has that you need, and `quests` those rows by quest.

-- Whether you can't get an item again: nothing drops, sells or contains it.
local function Unfound(item)
	local record = D.Item(item)
	return not record or (#record.sources == 0 and not record.more)
end

-- Whether you can't do the lead stop without these items. Returns the quest that needs them, true if a guide step
-- needs one for no quest, or nil.
local function Blocked(lead, rows, quests)
	if not lead then return nil end
	for _, action in ipairs(lead.actions or NONE) do
		local its = quests[action.id]
		if its and action.kind == "turnin" then return action.id end
		for _, row in ipairs(action.kind == "goal" and its or NONE) do
			if Unfound(row.item) then return action.id end
		end
	end
	local step = lead.kind == "guide" and lead.view and lead.view.step
	for _, element in ipairs(step and step.elements or NONE) do
		if element.command == "collect" then
			local item = Ids(element)[1]
			for _, row in ipairs(rows) do
				if row.item == item then return row.quest or true end
			end
		end
	end
end

-- Whether some of the lead stop can be done without these items.
local function Free(lead, rows, quests)
	if not lead or Blocked({ kind = lead.kind, view = lead.view }, rows, quests) then return false end
	for _, action in ipairs(lead.actions or NONE) do
		if not action.done and not quests[action.id] then return true end
	end
	return false
end

-- Whether the trip should wait until you've done what's right here: the bank is out of town, and the lead stop is
-- close with something to do first.
-- near: yards. stay: once it waits, that distance is multiplied by this, so it doesn't flicker at the edge.
local HERE = { near = 100, stay = 1.5 }
local function Waits(place, lead, yards, rows, quests)
	local reach = HERE.near * (place.waited and HERE.stay or 1)
	local on = yards > place.town and lead ~= nil and lead.yards ~= nil and lead.yards <= reach
		and Free(lead, rows, quests)
	place.waited = on
	return on
end

-- The rows the guide needs before its next visit to a bank, even if the lead stop doesn't.
local function Ahead(rows, road)
	local out = NONE
	for _, row in ipairs(road and rows or NONE) do
		local hand = row.quest and road.turnins[row.quest]
		if (road.needs[row.item] and Due(row, road)) or (hand and (not road.bank or hand < road.bank)) then
			if out == NONE then out = {} end
			out[#out + 1] = row
		end
	end
	return out
end

-- Whether any of the rows can't be gotten again.
local function Must(rows)
	for _, row in ipairs(rows) do
		if Unfound(row.item) then return true end
	end
	return false
end

-- Whether going to the bank is faster than farming the items again, for the lead stop's objectives and the `ahead`
-- rows. The answer is kept in the place's `weighed` for AGAIN seconds. While you're `busy` (in combat, flying or
-- dead) the last one is reused, so the stop doesn't change with every pull.
local function Quicker(lead, quests, ahead, at, weighed, busy)
	if not (lead and lead.north and lead.continent == at.continent) then return false end
	local rows, key, seen = {}, nil, {}
	local function Add(row)
		if seen[row.item] then return end
		seen[row.item] = true
		rows[#rows + 1] = row
		key = (key or R.Ident(lead)) .. ":" .. row.item .. "x" .. row.count
	end
	for _, action in ipairs(lead.actions or NONE) do
		for _, row in ipairs(action.kind == "goal" and quests[action.id] or NONE) do Add(row) end
	end
	for _, row in ipairs(ahead) do Add(row) end
	if not key then return false end
	if weighed.key == key and (busy or GetTime() - weighed.at < AGAIN) then return weighed.yes end
	if busy then return false end
	local saved = 0
	for _, row in ipairs(rows) do saved = saved + R.EffortOf(row.item, row.count) end
	local there, _, _, p1 = R.Travel(W.continent, W.north, W.west, at.north, at.west)
	local on, _, _, p2 = R.Travel(at.continent, at.north, at.west, lead.north, lead.west)
	local straight, _, _, p3 = R.Travel(W.continent, W.north, W.west, lead.north, lead.west)
	-- R.Travel's fourth result means it ran out of time. Compare again on the next build then.
	weighed.key, weighed.at, weighed.yes = key, (p1 or p2 or p3) and -math.huge or GetTime(), there + on - straight + AT_BANK < saved
	return weighed.yes
end

-- Whether you're in the place's town and the lead stop is somewhere else.
local function Leaving(lead, at, yards, town)
	if yards > town or not (lead and lead.north) then return false end
	return lead.continent ~= at.continent or W.Between(lead.north, lead.west, at.north, at.west) > town
end

local open = false           -- the bank is open
local off = {}               -- [item] = true after "Not now", until you open the bank or the mailbox

-- The rows you haven't pressed "Not now" on, or every row with `all`.
local function Still(rows, all)
	if all or next(off) == nil then return rows end
	local out = {}
	for _, row in ipairs(rows) do
		if not off[row.item] then out[#out + 1] = row end
	end
	return out
end

-- town: yards (TOWN). weighed: Quicker's last answer. Waits also saves `waited` here.
local PLACES = {
	bank = { errand = "bank", mark = "bank", name = "Bank", held = "IN YOUR BANK", strip = "In your bank", note = "In your bank: %s",
		next = "bank", town = TOWN.bank, weighed = { at = 0, yes = false } },
	mail = { errand = "mailbox", mark = "mail", name = "Mailbox", held = "IN YOUR MAILBOX", strip = "In your mailbox",
		note = "In your mailbox: %s", next = "bank or mailbox", town = TOWN.mail, weighed = { at = 0, yes = false } },
}

-- The errand at a place, or nil. `put` is what to put away there (only at the bank). The reason for the stop is the
-- first of these that's true:
--   blocked   you can't do the lead stop without the items. "Not now" doesn't hide it
--   ahead     the guide needs them before its next visit to a bank, and you can't get them again
--   quicker   fetching them is faster than farming them again
--   leaving   you're in town and about to leave
-- Without a reason it's only a stop when it's on your way (R.Passing).
local function Stop(place, lead, at, yards, rows, quests, put, road)
	local blocked = #rows > 0 and Blocked(lead, rows, quests) or nil
	local take = Still(rows, blocked ~= nil)
	put = put and Still(put) or NONE
	if #take == 0 and #put == 0 then return nil end
	local busy = InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
	local why = blocked and "blocked" or nil
	if not why and #take > 0 then
		local ahead = Ahead(take, road)
		if Must(ahead) then
			why = "ahead"
		elseif Quicker(lead, quests, ahead, at, place.weighed, busy) then
			why = "quicker"
		elseif not busy and Leaving(lead, at, yards, place.town) then
			why = "leaving"
		end
	end
	local passing = why ~= nil or (not busy and R.Passing(place.errand, at.map, at.x, at.y, lead, nil, #take > 0 and WORTH or nil))
	if not passing then return nil end
	local waits = Waits(place, lead, yards, rows, quests)

	local it = Them(take)
	local lines = {}
	local who = at.npc and (at.npc.title and ("%s, %s"):format(at.npc.name, at.npc.title) or at.npc.name) or nil
	lines[1] = who
	local caption, pressing       -- pressing: the line that says why it can't wait
	if #take > 0 then
		local quest = For(take)
		lines[#lines + 1] = ("Take out %s"):format(Listed(take))
		if why == "blocked" then
			pressing = type(blocked) == "number" and ("You can't turn in %s without %s"):format(QuestName(blocked), it)
				or ("This step needs %s"):format(it)
		elseif why == "ahead" then
			pressing = ("You need %s before your next %s"):format(it, place.next)
		elseif why == "quicker" then
			pressing = ("Quicker than getting %s again"):format(it)
		end
		lines[#lines + 1] = pressing or (quest and ("For %s"):format(quest)) or nil
		if #put > 0 then lines[#lines + 1] = ("Put away %s"):format(Listed(put)) end
		caption = ("%s  \194\183  %s"):format(#take == 1 and "QUEST ITEM" or "QUEST ITEMS", place.held)
	else
		lines[#lines + 1] = ("Put away %s"):format(Listed(put))
		lines[#lines + 1] = ("You won't need %s for a while"):format(Them(put))
		caption = "PUT AWAY  \194\183  NOT NEEDED YET"
	end
	local db = T.db.stash
	local auto = place == PLACES.bank and ((#take > 0 and db.auto) or (#take == 0 and db.autoAway))
	local done = auto and "Open your bank and it's done for you. Hold Shift to do it yourself." or nil
	if auto then lines[#lines + 1] = "Open your bank and it's done for you" end
	-- What the card shows instead of `lines` when this stop leads: the items with icons. Card.lua calls it only then.
	local rows
	local function Rows()
		if rows then return rows end
		local C = UI.colors
		rows = {}
		if who then rows[1] = { text = who, color = C.dim } end
		local function Items(list, most, right)
			for i = 1, math.min(#list, most) do
				local row = list[i]
				rows[#rows + 1] = { icon = C_Item.GetItemIconByID(row.item), text = Counted(row), right = right, rightColor = C.dim }
			end
			if #list > most then rows[#rows + 1] = { text = ("and %d more"):format(#list - most), color = C.dim } end
		end
		Items(take, SHOWN.take)
		Items(put, SHOWN.put, "can wait")
		if pressing then rows[#rows + 1] = { text = pressing, color = why == "quicker" and C.dim or C.alert } end
		return rows
	end

	return {
		title = Title(place.name, take, put),
		lines = lines,
		rows = Rows,
		caption = caption,
		strip = #take > 0 and place.strip or nil,
		map = at.map, x = at.x, y = at.y, thing = at.npc, who = at.npc and at.npc.name or place.name,
		mark = place.mark,
		first = not waits or nil,
		waits = waits or nil,
		-- Only these two may lead without you taking the errand. The rest are suggestions.
		route = (why == "blocked" or why == "ahead") or nil,
		hover = function()
			local sections = {}
			local function Section(title, list, said)
				local out = {}
				for i, row in ipairs(list) do
					out[i] = { icon = C_Item.GetItemIconByID(row.item), glyph = "bag", text = Counted(row) }
				end
				if said then out[#out + 1] = { quiet = true, indent = 2, text = said } end
				sections[#sections + 1] = { title = title, rows = out }
			end
			local order, by = {}, {}
			for _, row in ipairs(take) do
				local quest = row.quest or false
				if not by[quest] then
					by[quest] = {}
					order[#order + 1] = quest
				end
				table.insert(by[quest], row)
			end
			for _, quest in ipairs(order) do
				Section(quest and ("Take out for %s"):format(QuestName(quest)) or "Take out", by[quest])
			end
			if #put > 0 then Section("Put away", put, "You'll be by a bank again before you need them.") end
			if done then
				local last = sections[#sections].rows
				last[#last + 1] = { quiet = true, indent = 2, text = done }
			end
			return sections
		end,
		tip = function(tip)
			for _, row in ipairs(take) do tip:AddLine(("Take out %s"):format(Counted(row)), 1, 1, 1) end
			for _, row in ipairs(put) do tip:AddLine(("Put away %s"):format(Counted(row)), 1, 1, 1) end
			if done then tip:AddLine(done, 0.6, 0.6, 0.6, true) end
		end,
		menu = function(root)
			ns.NotNow(root, "for these items", function()
				for _, row in ipairs(take) do off[row.item] = true end
				for _, row in ipairs(put) do off[row.item] = true end
				ns.Refresh()
			end)
		end,
	}
end

-- The "bank" errand.
local function Find(lead)
	local db = T.db.stash
	if not ns.char or not (db.take or db.away) then return nil end
	local found = Plan()
	local wanted = db.take and found.take or NONE
	-- Most of the time there's nothing to do. Find that out before doing any real work.
	local _, maps = Bankers()
	local by = db.away and (open or maps[W.map]) or false
	if #wanted == 0 and not by then return nil end
	local at, yards = Nearest()
	if not at then return nil end
	return Stop(PLACES.bank, lead, at, yards, wanted, found.quests, by and (open or yards <= NEAR) and Later() or nil, found.way)
end
Stash.Find = Find

-- The "mailbox" errand.
local function FindMail(lead)
	if not ns.char or not T.db.stash.take then return nil end
	local found = Plan()
	if #found.post == 0 then return nil end
	local at, yards = NearestOf(Boxes())
	if not at then return nil end
	return Stop(PLACES.mail, lead, at, yards, found.post, found.postQuests, nil, found.way)
end
Stash.FindMail = FindMail

-- The card's note under a turn-in whose items are in the bank or mailbox (ns.cardNotes).
local function Note(stop)
	if stop.kind == "errand" or not ns.char or not T.db.stash.take then return nil end
	local found
	for _, action in ipairs(stop.view and stop.view.actions or stop.actions or NONE) do
		if not action.done and action.kind == "turnin" then
			found = found or Plan()
			local rows = found.quests[action.id]
			if rows then return PLACES.bank.note:format(Listed(rows)), nil, "bank" end
			rows = found.postQuests[action.id]
			if rows then return PLACES.mail.note:format(Listed(rows)), nil, "mail" end
		end
	end
end
Stash.Note = Note

-- Status for other addons (ShySkin's mailbox). "over" is only for real quest items: water is still useful after the
-- quest that wanted some.
function T:ItemStanding(item)
	if type(item) ~= "number" then return nil end
	local how, quest = Status(item)
	if how == "over" and select(6, C_Item.GetItemInfoInstant(item)) ~= Enum.ItemClass.Questitem then return nil end
	return how, quest
end

-- At the bank

local function Room()
	if ns.Bags and ns.Bags.Free then return (ns.Bags.Free()) end
	local free = 0
	for bag = Enum.BagIndex.Backpack, NUM_BAG_SLOTS do
		local slots, family = C_Container.GetContainerNumFreeSlots(bag)
		if family == 0 then free = free + (slots or 0) end
	end
	return free
end

-- Takes the rows' items out of the bank, in whole stacks. Returns what moved ([item] = count), and whether your bags
-- got full.
local function TakeOut(rows)
	local want, moved, full = {}, {}, false
	if #rows == 0 then return moved, full end
	for _, row in ipairs(rows) do want[row.item] = row.count end
	local room = Room()
	for _, tab in ipairs(C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character) or NONE) do
		for slot = 1, C_Container.GetContainerNumSlots(tab) or 0 do
			local id = C_Container.GetContainerItemID(tab, slot)
			if id and not issecretvalue(id) and (want[id] or 0) > 0 then
				local info = C_Container.GetContainerItemInfo(tab, slot)
				if room <= 0 then
					full = true
				elseif info and not info.isLocked then
					C_Container.UseContainerItem(tab, slot)
					want[id] = want[id] - (info.stackCount or 1)
					moved[id] = (moved[id] or 0) + (info.stackCount or 1)
					room = room - 1
				end
			end
		end
	end
	return moved, full
end

-- Puts every stack of the rows' items in the bank. Returns what moved ([item] = count).
local function PutAway(rows)
	local want, moved = {}, {}
	if #rows == 0 then return moved end
	for _, row in ipairs(rows) do want[row.item] = true end
	for bag = Enum.BagIndex.Backpack, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local id = C_Container.GetContainerItemID(bag, slot)
			if id and not issecretvalue(id) and want[id] then
				local info = C_Container.GetContainerItemInfo(bag, slot)
				if info and not info.isLocked then
					C_Container.UseContainerItem(bag, slot, nil, Enum.BankType.Character)
					moved[id] = (moved[id] or 0) + (info.stackCount or 1)
				end
			end
		end
	end
	return moved
end

-- Warns you, once per item and visit, when you put something in the bank that you should carry.
-- carried: [item] = how many were in your bags at the last check. warned: [item] = true.
local carried, warned = {}, {}

local function Watch(say)
	local needs, book = Needs()
	local now = {}
	for item, need in pairs(needs) do
		if With(need, book.way) then now[item] = C_Item.GetItemCount(item) end
	end
	for _, row in ipairs(say and Plan().take or NONE) do
		-- nil: an item a quest gave you to deliver, which only counts as needed once it's in the bank (Given).
		local was = carried[row.item]
		if now[row.item] and (was == nil or was > now[row.item]) and not warned[row.item] then
			warned[row.item] = true
			T:Print(("you'll need |cffffffff%s|r%s before you're next at a bank."):format(ItemName(row.item),
				row.quest and (" for " .. QuestName(row.quest)) or ""))
		end
	end
	carried = now
end

-- The result of Leftovers, kept until something changes. Empty while the bank is closed.
local left
local function Left()
	local stamp = Stash.Stamp()
	if not (left and left.stamp == stamp and left.bank == bankEpoch) then
		left = { stamp = stamp, bank = bankEpoch, rows = open and Leftovers() or NONE }
	end
	return left.rows
end

-- Moves items at the open bank and says so in chat. what: "take" out what you need, "put" away what can wait, or
-- "clear" out what no quest needs. Returns the rows that moved, and whether your bags got full.
function Stash.Move(what)
	if not open then return NONE end
	local moved, full = NONE, false
	if what == "take" then
		moved, full = TakeOut(Plan().take)
		moved = Rows(moved)
		if #moved > 0 then
			T:Print(("took |cffffffff%s|r out of your bank for %s."):format(Listed(moved, 4), For(moved) or "this step"))
		end
		if full then T:Print("your bags are full: some of what your quests need is still in your bank.") end
	elseif what == "put" then
		moved = Rows(PutAway(Later()))
		if #moved > 0 then
			T:Print(("put |cffffffff%s|r in your bank: you won't need %s for a while."):format(Listed(moved, 4), Them(moved)))
		end
	elseif what == "clear" then
		moved, full = TakeOut(Left())
		moved = Rows(moved)
		if #moved > 0 then
			T:Print(("took |cffffffff%s|r out of your bank: no quest needs %s anymore."):format(Listed(moved, 4), Them(moved)))
		end
		if full then T:Print("your bags are full: the rest is still in your bank.") end
	end
	-- The game's item counts take a moment to update.
	if #moved > 0 then C_Timer.After(0.5, function() ns.Refresh() end) end
	return moved, full
end

-- Runs when the bank opens. Moves items if the settings say so, unless you hold Shift or turned the errand off.
-- Right after opening, the bank's slots may not be ready or nothing may move yet, so it tries a few times.
local RETRY = { after = 0.4, times = 3 }   -- seconds between tries, and how many
local visit = 0                            -- goes up each time the bank opens
local function AtBank()
	Watch(false)
	visit = visit + 1
	if IsShiftKeyDown() or R.Hushed("bank") then return end
	local db = T.db.stash
	local this, tries = visit, 0
	local function Go()
		if not open or this ~= visit then return end
		tries = tries + 1
		local took, full = NONE, false
		if db.auto then took, full = Stash.Move("take") end
		local put = db.autoAway and Stash.Move("put") or NONE
		if #took > 0 or #put > 0 or full or tries >= RETRY.times then return end
		if (db.auto and #Plan().take > 0) or (db.autoAway and #Later() > 0) then C_Timer.After(RETRY.after, Go) end
	end
	Go()
end

-- A bank job's tooltip, with the items grouped by quest.
local function Says(title, rows, said)
	local sections, by = {}, {}
	for _, row in ipairs(rows) do
		local quest = row.quest or false
		local section = by[quest]
		if not section then
			section = { title = quest and QuestName(quest) or nil, rows = {} }
			by[quest] = section
			sections[#sections + 1] = section
		end
		section.rows[#section.rows + 1] = { icon = C_Item.GetItemIconByID(row.item), text = Counted(row) }
	end
	return { title = title, text = said, sections = sections }
end

-- The buttons for ShyBags' bank window (its T:RegisterBankJob has the fields). Bags.lua registers them.
function Stash.BankJobs()
	local function Job(id, order, pin, words, title, said, rows, what)
		return { id = id, order = order, pin = pin,
			look = function()
				if ns.T.asleep then return nil end   -- this addon is switched off
				local list = rows()
				if #list == 0 then return nil end
				return words:format(#list), Says(title, list, said)
			end,
			run = function() Stash.Move(what) end }
	end
	return {
		Job("quest-take", 1, "quest", "Take out %d", "Take out", "Your quests need these with you.",
			function() return Plan().take end, "take"),
		Job("quest-put", 2, "ahead", "Put away %d", "Put away", "No quest needs these for a while. They can wait here.", Later, "put"),
		Job("quest-clear", 3, "over", "Clear out %d", "Clear out", "No quest needs these anymore. Sell them or drop them.", Left, "clear"),
	}
end

-- At the mailbox

local mailOpen, mailSaid = false, false   -- mailSaid: the chat line was printed this visit
-- MAIL_INBOX_UPDATE comes in bursts. The first one scans right away, and the rest wait for one more scan.
-- mailTimer: the visit whose timer is running, or 0. mailPending: another scan is needed.
local mailVisit, mailTimer, mailPending = 0, 0, false

local function ScanMail()
	if not ns.char then return end
	local changed, any = ReadMail()
	if changed then
		wipe(mails)
		bankEpoch = bankEpoch + 1
	end
	if (any or next(Seen("Mailed")) ~= nil) and not mailSaid and T.db.stash.take then
		local post = Plan().post
		if #post > 0 then
			mailSaid = true
			T:Print(("your mailbox has |cffffffff%s|r for %s."):format(Listed(post, 4), For(post) or "your guide"))
		end
	end
	if changed then ns.RefreshErrands() end
end

local function FlushMail()
	mailTimer = 0
	if not mailPending then return end
	mailPending = false
	if mailOpen then ScanMail() end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED", "BANKFRAME_OPENED",
	"BANKFRAME_CLOSED", "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED" }) do
	events:RegisterEvent(event)
end
Shy.Entered(events)
events:SetScript("OnEvent", Shy.Clocked("stash: bank and mail", function(_, event)
	if not ns.char then return end
	if event == "MAIL_SHOW" then
		mailVisit = mailVisit + 1
		mailOpen, mailSaid, mailPending = true, false, false
		wipe(off)
		return
	elseif event == "MAIL_CLOSED" then
		if mailPending then
			mailPending = false
			ScanMail()
		end
		mailOpen, mailSaid = false, false
		return
	elseif event == "MAIL_INBOX_UPDATE" then
		if not mailOpen then return end
		if mailTimer == mailVisit then
			mailPending = true
			return
		end
		ScanMail()
		mailTimer = mailVisit
		C_Timer.After(0.25, FlushMail)
		return
	end
	bagEpoch = bagEpoch + 1
	-- The bank can't change while it's closed. ShyQuest.lua rebuilds the errands for the bags.
	if event == "BAG_UPDATE_DELAYED" and not open then return end
	wipe(banks)
	bankEpoch = bankEpoch + 1
	if event == "BANKFRAME_OPENED" then
		open = true
		wipe(off)
		wipe(warned)
		ReadBank()
		AtBank()
	elseif event == "BANKFRAME_CLOSED" or event == "PLAYER_ENTERING_WORLD" then
		open = false
	elseif open then
		ReadBank()
		Watch(true)
	end
	if event ~= "BAG_UPDATE_DELAYED" and event ~= "PLAYER_ENTERING_WORLD" then ns.RefreshErrands() end
	-- ShyBags may have drawn its bank window before this ran.
	local shy = Shy.addons.Bags
	if shy and shy.RefreshBank then shy:RefreshBank() end
end))

ns.OnApply(function()
	applied = applied + 1
end)

-- ShyBags updated its records.
Shy:On("SHY_BAGS_SCANNED", function(guid, source)
	if not ns.char or guid ~= UnitGUID("player") then return end
	-- Its bank records only matter until your first visit (Banked).
	if source == "mail" or source == "sent" then
		if next(Seen("Mailed")) == nil and next(mails) == nil then return end
		wipe(mails)
	elseif source == "bank" and not ns.char.banked then
		wipe(banks)
	else
		return
	end
	bankEpoch = bankEpoch + 1
	ns.RefreshErrands()
end)

-- The text for "/shy quest bank".
function Stash.Report()
	local out = {}
	local needs, book = Needs()
	local road = book.way
	if road then
		out[#out + 1] = ("guide: %d steps read ahead from step %d; next by a bank: %s"):format(road.steps, road.from,
			road.bank and (road.bank .. (road.bank == 1 and " step on" or " steps on")) or "not in them")
	else
		out[#out + 1] = "no guide followed: the quest log alone"
	end
	local at, yards = Nearest()
	out[#out + 1] = at and ("nearest banker: %s, %d yards"):format(at.npc.name, math.floor(yards + 0.5)) or "no banker known on this continent"
	local list = {}
	for _, need in pairs(needs) do list[#list + 1] = need end
	table.sort(list, Sooner)
	out[#out + 1] = ("%d items needed:"):format(#list)
	for _, need in ipairs(list) do
		out[#out + 1] = ("  %s (%d): %s%s, %s; bags %d, bank %d, mailbox %d"):format(ItemName(need.item), need.item,
			need.at == FAR and "farther on than was read" or need.at == 0 and "now" or (need.at .. (need.at == 1 and " step on" or " steps on")),
			need.count and (", " .. need.count .. " of them") or "", need.quest and QuestName(need.quest) or "no quest",
			C_Item.GetItemCount(need.item), Banked(need.item), Mailed(need.item))
	end
	local take, put, clear, post = Plan().take, Later(), Left(), Plan().post
	out[#out + 1] = "take out: " .. (#take > 0 and Listed(take, 99) or "nothing")
	out[#out + 1] = "out of the mailbox: " .. (#post > 0 and Listed(post, 99) or "nothing")
	out[#out + 1] = "put away: " .. (#put > 0 and Listed(put, 99) or "nothing")
	out[#out + 1] = "clear out: " .. (open and (#clear > 0 and Listed(clear, 99) or "nothing") or "only known with the bank open")
	return table.concat(out, "\n")
end

ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, Note)

-- The last argument keeps these switches in the list when levelling help is off.
ns.CardSwitch("quests", function(root)
	root:CreateCheckbox("Stored quest items", function() return T.db.stash.take end, function()
		Shy.Settings.Change("Quest", "stash.take", not T.db.stash.take)
	end):SetDetail("from your bank and mailbox")
end, true)
ns.CardSwitch("town", function(root)
	root:CreateCheckbox("Store for later", function() return T.db.stash.away end, function()
		Shy.Settings.Change("Quest", "stash.away", not T.db.stash.away)
	end):SetDetail("what quests need later on")
end, true)

R.AddErrand("bank", Find, "Quest items in your bank")
R.AddErrand("mailbox", FindMail, "Quest items in your mailbox")
R.AddWarm(function(over)
	if not ns.char or not (T.db.stash.take or T.db.stash.away) then return true end
	return Way(over) ~= false
end)
