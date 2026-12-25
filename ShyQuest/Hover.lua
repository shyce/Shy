-- Quest lines on the tooltips of creatures, objects and items, and a warning on dangerous elites.
--
-- The game already shows quest progress on creatures that count for a quest. There we only add the drop chance to
-- its line, and your party's progress. We read the tooltip's data, not its text. Any of it can be secret, so check
-- issecretvalue before comparing or using it.

local ADDON, ns = ...
local T = ns.T
local D, L, I, Tips = ns.Data, ns.Log, ns.Index, ns.Tips
local C = Shy.UI.colors

local WHITE, DIM, HOT, GOLD, GOOD = C.text, C.dim, C.hot, C.alert, C.good
local MARK = 12              -- mark size in a line of text
local ROW_MARK = 16          -- mark size when it leads a row of our hovers
local MOST_OFFERS = 4        -- the most quests listed for one quest giver
local NONE = {}

local H = {}
ns.Hover = H

local STEEP = 3              -- warn about elites this many levels above you
local ELITES = { [1] = "elite", [2] = "rare elite", [3] = "boss" }   -- by the creature's rank

-- Returns the danger of a creature by NPC ID, or nil if it's safe. `why` is the text to show.
function H.Danger(id)
	local npc = id and D.Npc(id)
	local kind = npc and ELITES[npc.rank]
	if not kind or npc.maxLevel <= 0 then return nil end
	local above = npc.maxLevel - L.Level()
	if above < STEEP then return nil end
	return { kind = kind, low = npc.minLevel > 0 and npc.minLevel or npc.maxLevel, high = npc.maxLevel,
		why = ("%s, %d levels above you"):format(kind, above) }
end

local HOSTILE = 2            -- UnitReaction at or below this is hostile. 4 is neutral.

-- Neutral creatures can be attacked but won't attack you, so they need both checks.
local function Foe(unit)
	if issecretvalue(unit) or type(unit) ~= "string" then return false end
	local can = UnitCanAttack("player", unit)
	if issecretvalue(can) or can ~= true then return false end
	local reaction = UnitReaction(unit, "player")
	return not issecretvalue(reaction) and reaction ~= nil and reaction <= HOSTILE
end

-- "elite, 3 levels above you, level 15-16"
local function DangerWords(danger)
	return danger.why .. ", level " .. (danger.low == danger.high and danger.high or (danger.low .. "-" .. danger.high))
end

-- Warnings only show in careful play: the hardcore route or a hardcore realm.
local function Warns()
	return T.db.hover.careful and ns.Safety ~= nil and ns.Safety.Careful()
end

local function Careful(tip, id)
	-- ShyTip already marks dangerous mobs.
	if Shy.Tip and Shy.Tip.MarksDanger() then return end
	local danger = Warns() and H.Danger(id)
	if not danger then return end
	Tips.Line(tip, "Careful", GOLD)
	Tips.Line(tip, DangerWords(danger), DIM, true)
end

local function Percent(chance)
	return chance and (chance .. "%") or ""
end

local function GoalText(tie)
	local goal = tie.goal
	if goal and goal.text and goal.text ~= "" then return goal.text end
	return tie.item and tie.item.name or tie.title
end

-- The picture before an objective. Shy.Hover turns a line with a picture and a count into a row with pips
-- (Shy.Hover.Tally).
local GLYPH = { kill = "kill", use = "use" }
local function Lead(tie)
	return Shy.Hover.GlyphText(GLYPH[tie.kind] or "loot", ns.ToneColor(ns.TieTone(tie))) .. " "
end

-- A "tie" is one reason a quest involves a creature, object or item (Index.lua).
local function Tone(ties)
	for _, tie in ipairs(ties) do
		if not tie.done and tie.kind ~= "turnin" and tie.kind ~= "pickup" then return ns.TieTone(tie) end
	end
end

-- Groups ties by quest, one per objective.
local function ByQuest(ties)
	local order, by = {}, {}
	for _, tie in ipairs(ties) do
		local group = by[tie.id]
		if not group then
			group = { id = tie.id, title = tie.title, level = tie.level, ties = {}, seen = {} }
			by[tie.id] = group
			order[#order + 1] = group
		end
		local key = tie.kind .. (tie.index or 0)
		if not group.seen[key] then
			group.seen[key] = true
			group.ties[#group.ties + 1] = tie
		end
	end
	return order
end

-- Puts the drop chance on the right of the game's line for that item. Returns false if there's no such line, or
-- its right side is taken.
local function OnOwnLine(tip, lines, tie)
	local name, have = tie.item.name, tie.goal and tie.goal.have
	local at
	for _, line in ipairs(lines) do
		local counts = type(line.have) ~= "number" or type(have) ~= "number" or line.have == have
		-- L.Names matches the whole name: "Big Bear Meat" isn't "Bear Meat".
		if counts and not at and L.Names(line.text, name) then at = line.at end
	end
	local right = at and tip:GetRightLine(at)
	if type(right) ~= "table" then return false end
	local shown, said = right:IsShown(), right:GetText()
	if issecretvalue(shown) or issecretvalue(said) or (shown and said and said ~= "") then return false end
	right:SetText(Percent(tie.chance))
	right:SetTextColor(HOT[1], HOT[2], HOT[3])
	right:Show()
	return true
end

-- Lines for a creature or object. `named` holds the quests the game already shows on it (see Named).
function H.Thing(tip, ties, named)
	local offers, more = 0, 0
	for _, group in ipairs(ByQuest(ties)) do
		local titled = false
		local function Head()
			if titled then return end
			titled = true
			Tips.Line(tip, ns.MarkText("goal", MARK, Tone(group.ties)) .. " " .. group.title, WHITE)
		end
		for _, tie in ipairs(group.ties) do
			if tie.kind == "turnin" then
				Tips.Double(tip, ns.MarkText("turnin", MARK) .. " " .. tie.title, "Turn in", GOLD, DIM)
				Tips.Under(tip, tie.id, nil, true)
			elseif tie.kind == "pickup" then
				offers = offers + 1
				if offers <= MOST_OFFERS then
					local color = GetQuestDifficultyColor(tie.level > 0 and tie.level or L.Level())
					tip:AddDoubleLine(ns.MarkText("pickup", MARK) .. " " .. tie.title, tie.level > 0 and ("Level " .. tie.level) or "",
						color.r, color.g, color.b, DIM[1], DIM[2], DIM[3])
					-- An item it drops or sells starts the quest. `from` is "v" when it's a vendor.
					if tie.from and tie.item then
						Tips.Double(tip, (tie.from == "v" and "Sells " or "Drops ") .. tie.item.name .. ", which starts it",
							Percent(tie.chance), DIM, HOT, true)
					end
				else
					more = more + 1
				end
			elseif not tie.done then
				if tie.kind == "sells" then
					Head()
					Tips.Line(tip, "Sells " .. tie.item.name, DIM, true)
				elseif named[tie.id] then
					if tie.chance and not OnOwnLine(tip, named[tie.id], tie) then
						Tips.Double(tip, "Drops " .. tie.item.name, Percent(tie.chance), DIM, HOT, true)
					end
					Tips.Under(tip, tie.id, tie.index, true)
				else
					Head()
					Tips.Double(tip, Lead(tie) .. GoalText(tie), Percent(tie.chance), WHITE, HOT, true)
					Tips.Under(tip, tie.id, tie.index, true)
				end
			end
		end
	end
	if more > 0 then Tips.Line(tip, ("and %d more quest%s"):format(more, more == 1 and "" or "s"), DIM, true) end
end

-- For a creature that shares its spawn with one you need (I.Blocks).
function H.Room(tip, id)
	if not (I and I.Blocks) then return end
	local wanted, tie = I.Blocks(id)
	if not wanted then return end
	local tone = ns.TieTone(tie)
	Tips.Line(tip, ns.MarkText("goal", MARK, tone) .. " " .. tie.title, WHITE)
	Tips.Double(tip, Shy.Hover.GlyphText("kill", ns.ToneColor(tone)) .. " Kill it to make room for " .. Shy.Plural(wanted.name),
		"Shared spawn", WHITE, DIM, true)
end

-- Whether the other quest addon shows this already (Yield.lua). If it adds quest lines we don't, except for drop
-- chances when it has those off.
local function Theirs(what)
	return ns.Yield ~= nil and ns.Yield.To(what)
end
H.Theirs = Theirs

function H.Chances(tip, ties, named)
	if Theirs("drops") then return end
	for _, tie in ipairs(ties) do
		if not tie.done and tie.chance and tie.item and named[tie.id] then OnOwnLine(tip, named[tie.id], tie) end
	end
end

-- Gives ShyTip the same mark the creature's nameplate has.
local function Glance(tip, unit)
	local say = Shy.Tip and Shy.Tip.Glance
	if not say or not ns.UnitTag or issecretvalue(unit) or type(unit) ~= "string" then return end
	say(tip, { tag = ns.UnitTag(unit) })
end

-- Text for each quest state from I.Quests.
local STANDS = { held = "In your log", ready = "Ready to turn in", failed = "Failed", open = "Not accepted yet",
	done = "Turned in", dropped = "Abandoned", outgrown = "Outgrown", far = "Too high for now" }
local UNTAKEN = { open = true, outgrown = true, far = true }
-- When several quests share a name, the lowest number is shown.
local LEADS = { ready = 1, failed = 2, held = 3, open = 4, far = 5, outgrown = 6, dropped = 7, done = 8 }

-- Picks which of an item's quests to list. Parts of a chain often share a name, so each name gets one line.
-- `behind` is true when every quest is behind you. Otherwise those are left out. `said` and `named` are quests
-- that already have a line. Returns a shared table that the next call overwrites.
local ITEM = { said = {}, named = {}, lead = {}, out = {} }
local function Told(quests, behind, said, named)
	local lead, out = ITEM.lead, ITEM.out
	wipe(lead)
	wipe(out)
	for _, quest in ipairs(quests) do
		if not said[quest.id] then
			said[quest.id] = true
			if not named[quest.title] and (behind or not quest.behind) then
				local first = lead[quest.title]
				if not first then
					lead[quest.title] = quest
					out[#out + 1] = quest.title
				elseif (LEADS[quest.state] or 9) < (LEADS[first.state] or 9) then
					lead[quest.title] = quest
				end
			end
		end
	end
	for i, title in ipairs(out) do out[i] = lead[title] end
	return out
end

-- Lines for an item: quests that need it, the quest it starts, and whether to keep or bank it.
function H.Item(tip, ties, id)
	local said, named = ITEM.said, ITEM.named
	wipe(said)
	wipe(named)
	for _, tie in ipairs(ties or NONE) do
		said[tie.id] = true
		if tie.kind ~= "pickup" then named[tie.title] = true end
		if tie.kind == "pickup" then
			local color = GetQuestDifficultyColor(tie.level > 0 and tie.level or L.Level())
			tip:AddDoubleLine(ns.MarkText("pickup", MARK) .. " Starts " .. tie.title, tie.level > 0 and ("Level " .. tie.level) or "",
				color.r, color.g, color.b, DIM[1], DIM[2], DIM[3])
		elseif tie.kind == "collect" or tie.kind == "needs" then
			local goal = tie.goal
			local count = (tie.kind == "collect" and goal.need and goal.need > 0) and (goal.have .. "/" .. goal.need) or "Needed"
			Tips.Double(tip, ns.MarkText("goal", MARK, ns.TieTone(tie)) .. " " .. tie.title, count, WHITE, tie.done and GOOD or HOT)
			Tips.Under(tip, tie.id, tie.index, true)
		end
	end
	local quests, behind
	if id then quests, behind = I.Quests(id) end
	for _, quest in ipairs(Told(quests or NONE, behind, said, named)) do
		local state = quest.state
		local name = (quest.starts and (UNTAKEN[state] and "Starts " or "Started ") or "") .. quest.title
		if state == "ready" then
			Tips.Double(tip, ns.MarkText("turnin", MARK) .. " " .. name, STANDS[state], GOLD, DIM)
		elseif state == "held" or state == "failed" then
			Tips.Double(tip, ns.MarkText("goal", MARK, id and ns.ItemKind(id)) .. " " .. name, STANDS[state], WHITE, state == "failed" and GOLD or DIM)
		else
			Tips.Double(tip, name, STANDS[state], state == "open" and WHITE or DIM, DIM)
		end
	end
	if behind then Tips.Line(tip, "No quest needs this anymore.", DIM) end
	-- Stash.lua knows about quests you don't have yet and guide steps that need the item.
	local stash = ns.Stash
	if id and stash and stash.Status then
		local when, quest = stash.Status(id)
		if (when == "now" or when == "later") and not (quest and said[quest]) then
			-- No quest means a guide step asks for the item itself.
			local entry, data = quest and L.entries[quest], quest and ns.Data.Quest(quest)
			Tips.Double(tip, entry and entry.title or data and data.name or "Your guide", when == "later" and "Needed later" or "Needed soon", WHITE, DIM)
		end
		if when == "later" then Tips.Line(tip, "It can wait in your bank.", DIM) end
		if when == "now" and stash.Fetch then
			local bank, mail = stash.Fetch(id)
			if bank > 0 then Tips.Line(tip, bank == 1 and "Take it out of your bank." or ("Take %d out of your bank."):format(bank), GOLD) end
			if mail > 0 then Tips.Line(tip, mail == 1 and "Take it out of your mailbox." or ("Take %d out of your mailbox."):format(mail), GOLD) end
		end
	end
end

-- Tooltip data

-- "Creature-0-4170-0-41-442-00003A1B2C" is 442.
local function CreatureID(guid)
	if type(guid) ~= "string" then return nil end
	local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
	if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end
H.CreatureID = CreatureID

-- Returns the quests the game's lines name, by ID, each with its objective lines. `at` is the tooltip line number,
-- or nil if the data hasn't been drawn. Returns nil if anything is secret, because Learn treats a missing line as
-- a fact.
local function Named(data)
	local named = {}
	local lines = data.lines
	if issecretvalue(lines) or type(lines) ~= "table" then return nil end
	local LINE = Enum.TooltipDataLineType
	local own
	for _, line in ipairs(lines) do
		local kind, id = line.type, line.id
		if issecretvalue(kind) or issecretvalue(id) then return nil end
		if kind == LINE.QuestTitle then
			own = nil
			if id then
				own = named[id] or {}
				named[id] = own
			end
		elseif kind == LINE.QuestObjective and own then
			local text, have, at = line.leftText, line.numFulfilled, line.lineIndex
			if issecretvalue(text) or issecretvalue(have) or issecretvalue(at) then return nil end
			if type(text) == "string" then
				own[#own + 1] = { text = text, have = have, at = type(at) == "number" and at or nil }
			end
		end
	end
	return named
end

-- Corrects our drop data from the game's lines. When the game names a quest on a creature, it lists every objective
-- the creature counts for. So if our data says it drops an item but the game has no line for that objective, it
-- doesn't drop it. This only works for objectives whose text names the item.
local function Learn(id, named)
	local changed = false
	for quest, lines in pairs(named) do
		if #lines > 0 and L.entries[quest] then
			for _, goal in ipairs(L.Goals(quest)) do
				for _, token in ipairs(goal.finished and NONE or goal.tokens) do
					local item = token.kind == "i" and D.ListsDropper(token.id, id) and D.Item(token.id)
					if item and L.Names(goal.text, item.name) then
						local shown = false
						for _, line in ipairs(lines) do
							if L.Names(line.text, item.name) then shown = true end
						end
						if D.NoteDrop(id, item.id, shown) then changed = true end
					end
				end
			end
		end
	end
	if changed then ns.Refresh() end
end

-- True for the main tooltip's primary data, not a comparison or something added to it.
local function Ours(tip, data)
	if tip ~= GameTooltip then return false end
	if tip:IsForbidden() or issecretvalue(data) or type(data) ~= "table" then return false end
	return tip:GetPrimaryTooltipData() == data
end

local function OnUnit(tip, data)
	if not Ours(tip, data) then return end
	local guid = data.guid
	if issecretvalue(guid) then return end
	local id = CreatureID(guid)
	local _, unit = tip:GetUnit()
	local named = id and Named(data)
	if named then Learn(id, named) end
	if T.db.hover.units then
		local ties = id and I.Npc(id)
		if ties and named then
			if Theirs("tooltips") then H.Chances(tip, ties, named) else H.Thing(tip, ties, named) end
		end
		if id and named then H.Room(tip, id) end
		if id then Glance(tip, unit) end
	end
	if id and Foe(unit) then Careful(tip, id) end
end

-- Runs Learn when a nameplate appears, so wrong drops are fixed before you hover the creature. Each creature is read
-- once until your quests change (L.version).
local read, readAt = {}, nil
local function Glimpse(_, _, unit)
	if issecretvalue(unit) or type(unit) ~= "string" then return end
	local guid = UnitGUID(unit)
	if issecretvalue(guid) then return end
	local id = CreatureID(guid)
	if not id then return end
	if readAt ~= L.version then
		wipe(read)
		readAt = L.version
	end
	if read[id] then return end
	local asks = false
	for _, tie in ipairs(I.Npc(id) or NONE) do
		if tie.kind == "drop" and not tie.done then asks = true end
	end
	if not asks then return end
	read[id] = true
	local data = C_TooltipInfo.GetUnit(unit)
	if issecretvalue(data) or type(data) ~= "table" then return end
	local named = Named(data)
	if named then Learn(id, named) end
end

if Shy.Memory then
	Shy.Memory.Cache("Quest hover: creatures read off their plates", function() wipe(read) end, function()
		local n = 0
		for _ in pairs(read) do n = n + 1 end
		return n
	end)
end

-- Warn in chat once per kind of creature.
local warned = {}
local function OnTarget()
	if not Warns() or UnitIsPlayer("target") or UnitIsDead("target") or not Foe("target") then return end
	local guid = UnitGUID("target")
	if issecretvalue(guid) then return end
	local id = CreatureID(guid)
	if not id or warned[id] then return end
	local danger = H.Danger(id)
	if not danger then return end
	warned[id] = true
	local name = UnitName("target")
	if issecretvalue(name) or name == nil then name = D.Name("npcs", id) or "that one" end
	T:Print(("careful, |cffffffff%s|r is %s."):format(name, DangerWords(danger)))
end

local function OnObject(tip, data)
	if not T.db.hover.objects or not Ours(tip, data) then return end
	local lines = data.lines
	if issecretvalue(lines) or type(lines) ~= "table" then return end
	local name = lines[1] and lines[1].leftText
	if issecretvalue(name) or type(name) ~= "string" or name == "" then return end
	local ties = I.Object(name)
	local named = ties and Named(data)
	if named then
		if Theirs("tooltips") then H.Chances(tip, ties, named) else H.Thing(tip, ties, named) end
	end
end

-- Items go through Shy.Tips, which keeps our lines until H.ItemStamp changes.
local function OnItem(about, out)
	local id = about.id
	if type(id) ~= "number" then return end
	H.Item(out, I.Item(id), id)
end
-- Combines numbers into one stamp, like a hash. Below 2^40 the sum stays exact in a double.
local STAMP = 2 ^ 40
local function Fold(stamp, part) return (stamp * 131 + part) % STAMP end
-- A number that changes when an item's lines would. It runs on every tooltip, so it creates no tables. Items nothing
-- wants return 0, so buying and selling doesn't rebuild their lines.
function H.ItemStamp(about)
	local id = about and about.id
	if type(id) ~= "number" then return false end
	local stash, party = ns.Stash, ns.Party
	-- These are the same conditions as in I.Quests: it starts a quest, or it's a quest item one asks for.
	local when = stash and stash.Status and stash.Status(id)
	if when ~= "now" and when ~= "later" and not I.Item(id) then
		local item = D.Item(id)
		if not (item and (item.begins or (item.asks and select(6, C_Item.GetItemInfoInstant(id)) == Enum.ItemClass.Questitem))) then
			return 0
		end
	end
	local stamp = Fold(Fold(Fold(L.stamp, L.version), D.dropsVersion), stash and stash.Stamp and stash.Stamp() or 0)
	stamp = Fold(stamp, party and party.Version and party.Version() or 0)
	-- Only items needed now say how many to take out of the bank or mailbox.
	if when == "now" and stash.Epochs then
		local _, bank = stash.Epochs()
		stamp = Fold(Fold(stamp, bank), C_Item.GetItemCount(id))
	end
	return stamp
end

Shy:On("SHY_LOGIN", function()
	Shy.OnTip(Enum.TooltipDataType.Unit, "a quest's creature", OnUnit)
	Shy.OnTip(Enum.TooltipDataType.Object, "a quest's object", OnObject)
	Shy.Tips.Add({ id = "a quest's item", order = 20, on = function() return T.db.hover.items and not Theirs("tooltips") end,
		build = OnItem, stamp = H.ItemStamp })
	-- Tells Shy.Hover to draw these marks as a real icon at the start of the row, not as small text icons.
	for _, kind in ipairs({ "goal", "pickup", "turnin" }) do
		Shy.Hover.Mark(ns.MarkText(kind, MARK) .. " ", ns.MarkSeat(kind, ROW_MARK))
	end
	for tone in pairs(ns.KIND) do
		Shy.Hover.Mark(ns.MarkText("goal", MARK, tone) .. " ", ns.MarkSeat("goal", ROW_MARK, nil, tone))
	end
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_TARGET_CHANGED")
	events:SetScript("OnEvent", OnTarget)
	local plates = CreateFrame("Frame")
	plates:RegisterEvent("NAME_PLATE_UNIT_ADDED")
	plates:SetScript("OnEvent", Shy.Clocked("plates: what creatures drop", Glimpse))
end)
