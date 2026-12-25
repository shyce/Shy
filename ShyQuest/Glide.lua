-- Tips for the tricky parts of the trail to a place: slow your fall off a cliff, walk on water, jump down, or find a
-- way up. Shown under the first step on the card, on the arrow and in the step's hover. A long swim also gets a note,
-- because a line over the sea looks like a boat ride.
--
-- When a spell you know is out of its reagent, an auction house on your way becomes a stop.
--
-- All of these take (continent, north, west [, level, up]). Get level and up from W.Prefer(stop), or you'll read a
-- different trail than the maps draw.
--   Glide.Ahead   -> the next drop, jump or water: { kind = "fall" | "water" | "jump", spell, yards }, or nil.
--                    yards: how far to where it starts
--   Glide.End     -> "climb" or "ledge", and the yards to it, near the end of the trail
--   Glide.Cue     -> what to do now, when one is close: { kind, text, yards, spell, name, icon, on, saves }, or nil.
--                    on: nothing left to cast. "climb" and "ledge" have no spell.
--   Glide.Coming  -> a spell further ahead that saves at least WORTH: the same fields, or nil
--   Glide.Saves   -> seconds those spells save on the way there, or nil (no level or up)
--   Glide.Swim    -> seconds of swimming left, and its share of the time left. nil if you can walk on water.

local ADDON, ns = ...
local T = ns.T
local D, W, R = ns.Data, ns.World, ns.Route
local UI = Shy.UI
local C = UI.colors

local Glide = {}
ns.Glide = Glide

-- How close you must be, in yards.
local NEAR = 60              -- to a drop or water, to cast
local JUMP_NEAR = 30         -- to an edge or a ledge, to jump
local CLIMB_NEAR = 20        -- to where the trail ends below a place it can't reach
local HERE = 8               -- "Jump down here" instead of "ahead"

local RUN = 7                -- yards a second
local SWIM = 4.7222          -- yards a second
local SWIM_SAID = 90         -- shortest swim worth a note, in seconds
local SWIM_MOST = 0.5        -- share of the time left that makes it "to get there" instead of "on the way"
local LASTS = 0.4            -- most of a spell's duration you may spend running to the edge
local WORTH = 30             -- smallest saving worth showing, in seconds
local AGAIN = 10             -- seconds before asking again about a place that saved nothing
local KEPT = 40              -- places cached

local saved, savedCount = {}, 0   -- [place] = { seconds or false, time }
local ledges, ledgeCount = {}, 0  -- [place] = result of Shy.Way.Ledge
local moves                  -- the abilities `saved` was worked out with
local put                    -- the reagent you clicked "Not now" for

-- Returns { spell, seconds it lasts, level, reagent (0: none), cooldown, waivers, 1 if it's a glide } or nil.
local function Row(spell)
	local falls = Shy.Way.data.falls
	if not (falls and spell) then return nil end
	for _, list in ipairs({ falls.spells or {}, falls.water or {} }) do
		for _, row in ipairs(list) do
			if row[1] == spell then return row end
		end
	end
	return nil
end

-- A way is flat: north, west and swum for each point, so point i is at i * 3 - 2, i * 3 - 1 and i * 3.
local function Wet(way, point)
	local swum = way[point * 3]
	return swum ~= nil and swum ~= false and swum ~= 0
end

-- Returns the kind, spell and yards of the first drop, jump or water from point `at` on. 0 yards: you're on that
-- stretch already.
local function Find(way, at, north, west)
	local jump = Shy.Way.Jumps and Shy.Way.Jumps(way)
	if not (way.drop or way.water or jump) then return nil end
	local _, fallSpell, _, waterSpell = Shy.Way.Moves()
	local yards = 0
	for i = math.max(2, at), way.n do
		local starts = i == at and 0 or yards
		if way.drop and way.drop[i] then return "fall", way.fall or fallSpell, starts end
		if jump and jump[i] then return "jump", nil, starts end
		if way.water and Wet(way, i) and (not Wet(way, i - 1) or i == at) then return "water", way.water or waterSpell, starts end
		local toNorth, toWest = way[i * 3 - 2], way[i * 3 - 1]
		if i == at then
			yards = W.Between(north, west, toNorth, toWest)
		else
			yards = yards + W.Between(way[i * 3 - 5], way[i * 3 - 4], toNorth, toWest)
		end
	end
	return nil
end

-- Returns the trail, the point you're walking toward, and your position. nil if there's no trail yet, or you're dead or
-- on a ride. ShyWay caches the trail, so this is cheap.
local function Trail(continent, north, west, level, up)
	if not (north and W.Known()) or continent ~= W.continent then return nil end
	if ns.Carried() or UnitIsDeadOrGhost("player") then return nil end
	local way, at = W.Way(continent, north, west, level, up)
	if not (way and type(at) == "number") then return nil end
	local hereNorth, hereWest = W.Here()
	return way, at, hereNorth, hereWest
end

-- Yards left along the way from your position.
local function ToEnd(way, at, north, west)
	local yards, fromNorth, fromWest = 0, north, west
	for i = math.max(2, at), way.n do
		yards = yards + W.Between(fromNorth, fromWest, way[i * 3 - 2], way[i * 3 - 1])
		fromNorth, fromWest = way[i * 3 - 2], way[i * 3 - 1]
	end
	return yards
end

function Glide.Ahead(continent, north, west, level, up)
	local way, at, hereNorth, hereWest = Trail(continent, north, west, level, up)
	if not way then return nil end
	local kind, spell, yards = Find(way, at, hereNorth, hereWest)
	if kind == "jump" or (kind and spell) then return { kind = kind, spell = spell, yards = yards } end
	return nil
end

-- "climb": the trail ends below the place because ShyWay knows no way up. "ledge": the place is on a ledge below the
-- trail's end.
function Glide.End(continent, north, west, level, up)
	if not (north and W.Known()) or continent ~= W.continent then return nil end
	if ns.Carried() or UnitIsDeadOrGhost("player") then return nil end
	local way, at, short = W.Way(continent, north, west, level, up)
	if short and short.stop then return nil end
	local hereNorth, hereWest = W.Here()
	-- With no way but a `short`, you're already below the climb.
	local yards
	if way and type(at) == "number" then
		yards = ToEnd(way, at, hereNorth, hereWest)
	elseif short and short.north then
		yards = W.Between(hereNorth, hereWest, short.north, short.west)
	else
		return nil
	end
	if short then
		if yards > CLIMB_NEAR then return nil end
		return "climb", yards
	end
	if yards > JUMP_NEAR then return nil end
	if not Shy.Way.Ledge then return nil end
	local key = continent .. ":" .. math.floor(north) .. ":" .. math.floor(west)
	local ledge = ledges[key]
	if ledge == nil then
		if ledgeCount >= KEPT then
			wipe(ledges)
			ledgeCount = 0
		end
		ledge = Shy.Way.Ledge(continent, north, west) and true or false
		ledges[key], ledgeCount = ledge, ledgeCount + 1
	end
	if ledge then return "ledge", yards end
	return nil
end

-- A stretch with only one end in water counts as half swum, the same as the maps draw it.
function Glide.Swim(continent, north, west, level, up)
	local way, at, hereNorth, hereWest = Trail(continent, north, west, level, up)
	if not way or way.water then return nil end
	local swum, dry = 0, 0
	local fromNorth, fromWest, fromWet = hereNorth, hereWest, Wet(way, math.max(1, at - 1))
	for i = math.max(2, at), way.n do
		local toNorth, toWest, toWet = way[i * 3 - 2], way[i * 3 - 1], Wet(way, i)
		local yards = W.Between(fromNorth, fromWest, toNorth, toWest)
		local wet = (fromWet and toWet) and 1 or (fromWet or toWet) and 0.5 or 0
		swum, dry = swum + yards * wet, dry + yards * (1 - wet)
		fromNorth, fromWest, fromWet = toNorth, toWest, toWet
	end
	local seconds = swum / SWIM
	local whole = seconds + dry / RUN
	if seconds <= 0 or whole <= 0 then return nil end
	return seconds, seconds / whole
end

-- Cached per place until your fall or water abilities change.
function Glide.Saves(continent, north, west)
	local ground = Shy.Way
	if not (north and W.Known()) or continent ~= W.continent then return nil end
	local deep, _, water = ground.Moves()
	local now = (deep or 0) .. (water and "+" or "")
	if moves ~= now then
		moves = now
		wipe(saved)
		savedCount = 0
	end
	local key = continent .. ":" .. math.floor(north) .. ":" .. math.floor(west)
	local kept = saved[key]
	if kept and (kept[1] or GetTime() - kept[2] < AGAIN) then return kept[1] or nil end
	if savedCount >= KEPT then
		wipe(saved)
		savedCount = 0
	end
	-- Both searches are spread over frames. Finishing them here would freeze the game for seconds.
	local with, state = ground.Ask(continent, W.north, W.west, north, west)
	if state == "working" then return nil end
	local without
	if with then
		without, state = ground.Without(continent, W.north, W.west, north, west, true)
		if state == "working" then return nil end
	end
	local seconds = (with and without and without > with) and without - with or false
	if not kept then savedCount = savedCount + 1 end
	saved[key] = { seconds, GetTime() }
	return seconds or nil
end

function Glide.SavesText(seconds)
	if seconds < 90 then return ("Saves %d sec"):format(math.floor(seconds / 5 + 0.5) * 5) end
	return ("Saves %d min"):format(math.floor(seconds / 60 + 0.5))
end

-- Whether the spell is on you. False in combat, where auras are secret.
local function On(spell)
	local aura = C_UnitAuras.GetPlayerAuraBySpellID(spell)
	if issecretvalue(aura) then return false end
	return aura ~= nil
end

-- Returns its name, icon, verb and row. One with no reagent is a racial, which you "use".
local function Spell(spell)
	local row = Row(spell)
	return C_Spell.GetSpellName(spell), C_Spell.GetSpellTexture(spell), (row and row[4] > 0) and "Cast" or "Use", row
end

-- How many yards from the edge to cast it. Closer for a short spell, so it's still up when you land.
local function Reach(row)
	return math.min(NEAR, (row and row[2] or NEAR) * RUN * LASTS)
end

function Glide.Cue(continent, north, west, level, up)
	local ahead = Glide.Ahead(continent, north, west, level, up)
	if ahead and ahead.kind == "jump" then
		if ahead.yards > JUMP_NEAR then ahead = nil
		else return { kind = "jump", text = ahead.yards <= HERE and "Jump down here" or "Jump down ahead", on = true, yards = ahead.yards } end
	end
	if not ahead then
		local kind, yards = Glide.End(continent, north, west, level, up)
		if kind == "climb" then return { kind = kind, text = "Find a way up: a ladder, a cart or rocks", yards = yards } end
		if kind == "ledge" then return { kind = kind, text = "It's over the edge. Jump down to it", on = true, yards = yards } end
		return nil
	end
	local name, icon, verb, row = Spell(ahead.spell)
	if not name or ahead.yards > Reach(row) then return nil end
	local on = On(ahead.spell)
	local text
	if ahead.kind == "fall" then
		text = on and "Jump down" or ("%s %s, then jump"):format(verb, name)
	elseif on then
		return nil
	else
		text = ("%s %s"):format(verb, name)
	end
	local saves = Glide.Saves(continent, north, west)
	return { kind = ahead.kind, spell = ahead.spell, name = name, icon = icon, text = text, on = on,
		saves = saves and saves >= WORTH and saves or nil, yards = ahead.yards }
end

function Glide.Coming(continent, north, west, level, up)
	local ahead = Glide.Ahead(continent, north, west, level, up)
	if not ahead or not ahead.spell then return nil end
	local saves = Glide.Saves(continent, north, west)
	if not saves or saves < WORTH then return nil end
	local name, icon = Spell(ahead.spell)
	if not name then return nil end
	local text = ahead.kind == "fall" and ("Jump down a cliff with %s"):format(name) or ("Walk across water with %s"):format(name)
	return { kind = ahead.kind, spell = ahead.spell, name = name, icon = icon, text = text, saves = saves, yards = ahead.yards }
end

-- An icon for a line of text, with its border cropped off.
function Glide.IconText(icon, size)
	if not icon then return "" end
	return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t"):format(tostring(icon), size, size)
end

-- The card's note: what to do now, else what's coming, else a long swim.
local function Note(stop)
	if stop.sample or not stop.north then return nil end
	local level, up = W.Prefer(stop)
	local cue = Glide.Cue(stop.continent, stop.north, stop.west, level, up)
	if cue then
		return { text = cue.text, color = cue.on and C.good or C.alert, icon = cue.icon,
			right = cue.saves and Glide.SavesText(cue.saves), rightColor = C.dim }
	end
	local coming = Glide.Coming(stop.continent, stop.north, stop.west, level, up)
	if coming then
		return { text = coming.text, color = C.dim, icon = coming.icon, right = Glide.SavesText(coming.saves), rightColor = C.good }
	end
	local swim, share = Glide.Swim(stop.continent, stop.north, stop.west, level, up)
	if swim and swim >= SWIM_SAID then
		local minutes = math.floor(swim / 60 + 0.5)
		return { text = (share >= SWIM_MOST and "A %d min swim to get there" or "A %d min swim on the way"):format(minutes), color = C.text }
	end
	return nil
end

-- A section for the step's hover, or nil.
function Glide.Section(stop)
	if not (stop and stop.north) or stop.sample then return nil end
	local level, up = W.Prefer(stop)
	local found = Glide.Cue(stop.continent, stop.north, stop.west, level, up) or Glide.Coming(stop.continent, stop.north, stop.west, level, up)
	if not found then return nil end
	return { title = "On the way", rows = { { icon = found.icon, text = found.text,
		right = found.saves and Glide.SavesText(found.saves) or nil, rightColor = C.good } } }
end

-- Reagents

-- Whether you have a passive that lets you cast without the reagent.
local function Waived(waivers)
	for _, waiver in ipairs(waivers or {}) do
		if C_SpellBook.IsSpellKnown(waiver) then return true end
		local aura = C_UnitAuras.GetPlayerAuraBySpellID(waiver)
		if not issecretvalue(aura) and aura ~= nil then return true end
	end
	return false
end

-- The first spell you know but have no reagent for: { spell, reagent, seconds, glides, water }, or nil.
function Glide.Lacking()
	local falls = Shy.Way.data.falls
	if not falls then return nil end
	for _, list in ipairs({ falls.spells or {}, falls.water or {} }) do
		for _, row in ipairs(list) do
			local spell, reagent = row[1], row[4]
			if reagent > 0 and C_SpellBook.IsSpellKnown(spell) and C_Item.GetItemCount(reagent) == 0 and not Waived(row[6]) then
				return { spell = spell, reagent = reagent, seconds = row[2], glides = row[7] == 1, water = list == falls.water }
			end
		end
	end
	return nil
end

-- Whether the reagent is worth buying for the way to `lead`: the spell saves WORTH_IT seconds or is the only way there.
-- Cached for KEEP_WORTH seconds. While it's being worked out, returns the last answer, or true without one.
--   lack   from Glide.Lacking
local WORTH_IT, KEEP_WORTH = 60, 120
local worth, worthCount = {}, 0
function Glide.Worth(lack, lead)
	local ground, falls = Shy.Way, Shy.Way.data.falls
	if not (falls and lead and lead.north and lead.continent == W.continent and W.Known()) then
		return true
	end
	local key = ("%d:%d:%d"):format(lack.spell, math.floor(lead.north), math.floor(lead.west))
	local kept = worth[key]
	if kept and GetTime() - kept.at < KEEP_WORTH then return kept.yes end
	-- Yards you can drop: what the spell covers, with 10% to spare, plus a fall that doesn't hurt.
	local deep = math.floor(falls.speed * lack.seconds * 0.9 + falls.safe)
	-- Spread over frames, like Saves.
	local now, state = ground.Ask(lead.continent, W.north, W.west, lead.north, lead.west)
	if state == "working" then return kept == nil or kept.yes end
	local with
	with, state = ground.With(lead.continent, W.north, W.west, lead.north, lead.west, lack.water and 0 or deep, (lack.glides and not lack.water) and deep or 0,
		lack.water, true)
	if state == "working" then return kept == nil or kept.yes end
	local yes = with ~= nil and (now == nil or now - with >= WORTH_IT)
	if not kept then
		if worthCount >= 40 then
			wipe(worth)
			worthCount = 0
		end
		worthCount = worthCount + 1
	end
	worth[key] = { at = GetTime(), yes = yes }
	return yes
end

-- Returns how many are in your bank (from the game or ShyBags, whichever is more), and your other characters' as a list
-- of { name, count, where }.
function Glide.Held(reagent)
	local bank = math.max(0, C_Item.GetItemCount(reagent, true) - C_Item.GetItemCount(reagent))
	local others = {}
	local bags = Shy.addons.Bags
	if bags and bags.Count then
		local mine = UnitGUID("player")
		local _, places = bags:Count(reagent)
		for _, place in ipairs(places or {}) do
			if place.guid == mine then
				bank = math.max(bank, place.bank or 0)
			elseif place.char then
				local count = (place.bags or 0) + (place.bank or 0) + (place.mail or 0)
				local where = (place.bank or 0) > 0 and "bank" or (place.mail or 0) > 0 and "mail" or "bags"
				if count > 0 then others[#others + 1] = { name = place.char.name, count = count, where = where } end
			end
		end
	end
	return bank, others
end

local function ItemName(id)
	return C_Item.GetItemNameByID(id) or D.Name("items", id) or "reagent"
end

-- Whether restocking reagents is on (Supplies.lua's settings).
local function Stocking()
	local supplies = T.db.supplies
	return supplies ~= nil and supplies.on and supplies.carry.reagents ~= 0
end

-- The errand for R.AddErrand (see there for the fields), or nil. No vendor sells these reagents, so it's always an
-- auction house, and only one you'd pass anyway.
local function Errand(lead)
	if not Stocking() or not ns.Stock.UsesAuctions() then return nil end
	local lack = Glide.Lacking()
	if not lack or put == lack.reagent then return nil end
	local bank, others = Glide.Held(lack.reagent)
	if bank > 0 then return nil end
	if not Glide.Worth(lack, lead) then return nil end
	local at = ns.Stock.Auctioneer()
	if not at or not R.Passing("glide", at.map, at.x, at.y, lead) then return nil end
	local item, spell = ItemName(lack.reagent), C_Spell.GetSpellName(lack.spell) or ""
	return {
		title = ("Auction house: %s"):format(item),
		lines = { at.npc.title and ("%s, %s"):format(at.npc.name, at.npc.title) or at.npc.name, ("For %s"):format(spell) },
		caption = ("FOR %s  \194\183  BUY AT AUCTION"):format(spell:upper()),
		map = at.map, x = at.x, y = at.y, thing = at.npc, who = at.npc.name,
		mark = "buy",
		first = true,
		hover = function()
			local sections = { { title = "To buy", rows = { { icon = C_Item.GetItemIconByID(lack.reagent), glyph = "coin", text = item,
				right = spell, rightColor = UI.colors.dim } } } }
			if #others > 0 then
				local rows = {}
				for i, other in ipairs(others) do
					rows[i] = { glyph = "bag", text = ("%s: %d"):format(other.name, other.count), right = other.where, rightColor = UI.colors.dim }
				end
				sections[2] = { title = "Your other characters", rows = rows }
			end
			return sections
		end,
		tip = function(tip)
			tip:AddLine(item, 1, 1, 1)
		end,
		menu = function(root)
			ns.NotNow(root, "until you carry one", function()
				put = lack.reagent
				ns.Refresh()
			end)
		end,
	}
end

R.AddErrand("glide", Errand, "Travel spell reagents")

ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, Note)

local events = CreateFrame("Frame")
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED" }) do events:RegisterEvent(event) end
local function Seen(_, event)
	if not ns.char then return end
	local lack = Glide.Lacking()
	if event == "BANKFRAME_OPENED" then
		local bank = lack and C_Item.GetItemCount(lack.reagent, true) - C_Item.GetItemCount(lack.reagent) or 0
		if bank > 0 then
			T:Print(("you have |cffffffff%d %s|r in your bank for %s."):format(bank, ItemName(lack.reagent), C_Spell.GetSpellName(lack.spell) or ""))
		end
		return
	end
	if put and (not lack or lack.reagent ~= put) then put = nil end
	-- ShyQuest.lua already updates the route when your bags change.
	if event == "BAG_UPDATE_DELAYED" then return end
	ns.RefreshErrands()
end
events:SetScript("OnEvent", Seen)
Shy:On("SHY_SPELLS", function() Seen(nil, "SHY_SPELLS") end)
