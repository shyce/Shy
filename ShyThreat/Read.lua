-- What the game says about the threat on one mob, for everyone in your group.
--
-- The mob: the nameplate under the mouse in a fight (db.hover), else your target, else (your target a friend, as a
-- healer's is) your target's target, else your pet's target. Each member and pet is asked UnitDetailedThreatSituation(member, mob):
--   scaled    how close they are to pulling it, 100 at the pull; the one holding it is at 100
--   raw       their threat as a share of the holder's (a melee attacker pulls at 110, a ranged one at 130)
--   status    the game's own state, 0 to 3, as its aggro display colors it (UnitThreatSituation)
-- On a boss the numbers are secret (SecretWhenUnitThreatValuesRestricted): they still go straight to the bars and
-- the words, but nothing can sort by them, so the rows stand by the game's state, then in group order. The state
-- is readable there (SecretWhenUnitThreatStateRestricted spares a group member against a boss), and so is how far
-- the holder leads in steps (UnitThreatLeadSituation), which colors the holder's row.
-- In a dungeon the mob's name and GUID may be secret too: nothing compares them. Which mob it is (Rd.key) is its
-- GUID where the game tells it, else the unit it is read through and how often that unit changed (the target, the
-- mouseover, the target's target), which the game's events say.
--
--   Rd.Look()     reads the game: Rd.mob, Rd.key, Rd.name (may be secret), Rd.rows (shown order), Rd.sorted
--                 (false: in group order), Rd.margin (Shy.Threat's for you on the mob: what the header's light says)
--   Rd.Key(unit)  which mob a unit is, as a plain string, or nil
--   Rd.Sample()   a made-up fight's rows, for layout mode and the settings' made-up fight
--   Rd.Report()   what the game answers, for a copy box

local ADDON, ns = ...
local T = ns.T

local Rd = { rows = {}, sorted = true }
ns.Read = Rd

local function Secret(v) return issecretvalue(v) end
local function Readable(v) return not issecretvalue(v) and v ~= nil end

-- How often each unit the mob is read through came to stand for another (Rd.Key, where the GUID is secret).
local turns = { target = 0, targettarget = 0, mouseover = 0, pettarget = 0 }
local watch = CreateFrame("Frame")
watch:RegisterEvent("PLAYER_TARGET_CHANGED")
watch:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
watch:RegisterEvent("UNIT_TARGET")
watch:SetScript("OnEvent", function(_, event, unit)
	if event == "PLAYER_TARGET_CHANGED" then
		turns.target, turns.targettarget = turns.target + 1, turns.targettarget + 1
	elseif event == "UPDATE_MOUSEOVER_UNIT" then
		turns.mouseover = turns.mouseover + 1
	elseif unit == "target" then
		turns.targettarget = turns.targettarget + 1
	elseif unit == "pet" then
		turns.pettarget = turns.pettarget + 1
	end
end)

-- (A unit's key where the GUID is secret: made once a turn, not once a look.)
local keyed = {}   -- unit -> { turn, key }
function Rd.Key(unit)
	if not unit then return nil end
	local guid = UnitGUID(unit)
	if Readable(guid) then return guid end
	local turn = turns[unit] or 0
	local k = keyed[unit]
	if not k then
		k = {}
		keyed[unit] = k
	end
	if k[1] ~= turn then k[1], k[2] = turn, unit .. "#" .. turn end
	return k[2]
end

-- A unit we can fight: it exists, is no friend and is alive. False when the game won't say.
local function Hostile(unit)
	if not UnitExists(unit) then return false end
	local can = UnitCanAttack("player", unit)
	if Secret(can) or not can then return false end
	local dead = UnitIsDeadOrGhost(unit)
	return not Secret(dead) and not dead
end

-- The mob the meter reads. With no enemy of your own targeted, the one your pet is fighting (sent in with no
-- target, or at its own).
function Rd.Mob()
	if T.db.hover and UnitAffectingCombat("player") and Hostile("mouseover") and C_NamePlate.GetNamePlateForUnit("mouseover") then
		return "mouseover"
	end
	if Hostile("target") then return "target" end
	if UnitExists("target") and not Hostile("target") and Hostile("targettarget") then return "targettarget" end
	if Hostile("pettarget") then return "pettarget" end
	return nil
end

-- Everyone who may be on its list, each once: the raid's units hold you and your pet too. The list is kept while
-- the group is the same size and kind (`listed`): it is asked for at every look.
local kept, listed
local function Members()
	local raid = IsInRaid()
	local shape = (raid and GetNumGroupMembers() or 0) * 4 + (raid and 2 or 0) + (T.db.pets and 1 or 0)
	if shape == listed then return kept end
	local list = {}
	kept, listed = list, shape
	if raid then
		for i = 1, GetNumGroupMembers() do
			list[#list + 1] = { "raid" .. i }
			if T.db.pets then list[#list + 1] = { "raidpet" .. i, "raid" .. i } end
		end
	else
		list[1] = { "player" }
		if T.db.pets then list[2] = { "pet", "player" } end
		for i = 1, 4 do
			list[#list + 1] = { "party" .. i }
			if T.db.pets then list[#list + 1] = { "partypet" .. i, "party" .. i } end
		end
	end
	return list
end

-- Whether a group unit is you: by GUID, where the game tells it.
local function IsMe(unit)
	if unit == "player" then return true end
	local a, b = UnitGUID(unit), UnitGUID("player")
	return Readable(a) and Readable(b) and a == b
end

-- One member's standing on the mob, written into `row` (every field, so a row reused says nothing of the last
-- look), or nil when they aren't on its list.
local function Standing(unit, owner, mob, order, row)
	if not UnitExists(unit) then return nil end
	local status = UnitThreatSituation(unit, mob)
	if not Secret(status) and status == nil then return nil end   -- not on the list
	local tanking, _, scaled, raw = UnitDetailedThreatSituation(unit, mob)
	local _, class = UnitClass(owner or unit)
	row.unit, row.owner, row.pet, row.order = unit, owner, owner ~= nil, order
	row.name, row.class = UnitName(unit), class
	row.status, row.tanking, row.scaled, row.raw = status, tanking, scaled, raw
	row.me = not owner and IsMe(unit)
	row.astray, row.lead, row.step = nil, nil, nil
	row.readable = Readable(raw) and Readable(scaled)
	-- Whether they hold it: the game's word, else its state (2 and 3: it is on them).
	if Readable(tanking) then
		row.holder = tanking == true
	else
		row.holder = Readable(status) and status >= 2
	end
	-- Held by one who is no tank (their group role says so; yours is your view's): it has gone astray.
	if row.holder and not owner then
		local tank
		if row.me then
			tank = T:IsTank()
		else
			local role = UnitGroupRolesAssigned(unit)
			if Readable(role) and role ~= "NONE" then tank = role == "TANK" end
		end
		row.astray = tank == false
	end
	-- The holder's lead over the next player (UnitThreatPercentageOfLead: their threat as a share of the next one's);
	-- where that is secret, how far ahead in steps (0 well ahead .. 3 level or behind).
	if row.holder then
		local lead = UnitThreatPercentageOfLead(unit, mob)
		if Readable(lead) then
			row.lead = lead
		else
			local step = UnitThreatLeadSituation(unit, mob)
			if Readable(step) then row.step = step end
		end
	end
	-- Where it stands: the holder first, then by share where the game tells it, else by the game's state.
	if row.readable then
		row.rank = raw + (row.holder and 1000 or 0)
	elseif Readable(status) then
		row.rank = status * 25 + (row.holder and 1000 or 0)
	else
		row.rank = 0
	end
	return row
end

local function Order(a, b)
	if a.rank ~= b.rank then return a.rank > b.rank end
	return a.order < b.order
end

-- Whether you fight alone: in no group, with no pet. A threat meter then has one row and nothing to say.
function Rd.Alone()
	return not IsInGroup() and not UnitExists("pet")
end

-- Two tables of rows, read into by turns: a look reads into the one not shown, so the table shown last (which the
-- meter keeps while it lingers) stands as it was. Each keeps its row tables, a look's rows written over them.
local EMPTY = {}
local spare = { list = {}, pool = {} }
local shown = { list = {}, pool = {} }

-- Reads the game. Returns whether there is anything to show.
function Rd.Look()
	local mob = Rd.Mob()
	local rows, pool = spare.list, spare.pool
	local n = 0
	local sorted = true
	if mob then
		for i, m in ipairs(Members()) do
			local row = pool[n + 1]
			if not row then
				row = {}
				pool[n + 1] = row
			end
			if Standing(m[1], m[2], mob, i, row) then
				n = n + 1
				rows[n] = row
				if not row.readable then sorted = false end
			end
		end
	end
	for i = #rows, n + 1, -1 do rows[i] = nil end
	if n > 1 then table.sort(rows, Order) end
	-- Only you (and your pet) on the list, out of a group: nothing a meter says that the plate doesn't, unless asked.
	if T.db.when == "group" and not IsInGroup() then n = 0 end
	-- You alone on it (no group, no pet): there is nobody to be ahead of or behind, so no table at all, unless
	-- the meter is asked to stand always.
	if n < 2 and T.db.when ~= "always" and Rd.Alone() then n = 0 end
	if n > 0 then
		spare, shown = shown, spare
		Rd.mob, Rd.rows, Rd.sorted = mob, rows, sorted
	else
		for i = #rows, 1, -1 do rows[i] = nil end
		Rd.mob, Rd.rows, Rd.sorted = nil, EMPTY, sorted
	end
	Rd.key, Rd.name = nil, nil
	if Rd.mob then Rd.key, Rd.name = Rd.Key(mob), UnitName(mob) end
	Rd.margin = Rd.mob and Shy.Threat(mob, T:IsTank() and "tank" or "dps") or nil
	return n > 0
end

-- The rows to draw: the first `most`, your own in the last place when it would fall out. `out`: a table to write
-- them into when they are cut (the caller's own, kept).
function Rd.Shown(rows, most, out)
	if #rows <= most then return rows end
	out = out or {}
	for i = #out, most + 1, -1 do out[i] = nil end
	for i = 1, most do out[i] = rows[i] end
	for i = most + 1, #rows do
		if rows[i].me then
			out[most] = rows[i]
			break
		end
	end
	return out
end

-- A made-up fight: a warrior holds it with a good lead, a mage creeps up on the pull, you in the middle.
local SAMPLE = {
	{ name = "Brannoc", class = "WARRIOR", status = 3, tanking = true, scaled = 100, raw = 100, lead = 128 },
	{ name = "Ysolde", class = "MAGE", status = 1, scaled = 86, raw = 112 },
	{ name = "You", class = nil, status = 0, scaled = 61, raw = 79, me = true },
	{ name = "Thessaly", class = "ROGUE", status = 0, scaled = 48, raw = 53 },
	{ name = "Wolf", class = "HUNTER", pet = true, status = 0, scaled = 30, raw = 39 },
	{ name = "Merrow", class = "PRIEST", status = 0, scaled = 22, raw = 29 },
	{ name = "Odric", class = "HUNTER", status = 0, scaled = 17, raw = 22 },
}
-- (Made once for each way pets are set: it is painted at every look while it shows.)
local samples = {}
function Rd.Sample()
	local made = samples[T.db.pets and true or false]
	if made then return made, "Defias Overseer" end
	local _, class = UnitClass("player")
	local rows = {}
	samples[T.db.pets and true or false] = rows
	for i, s in ipairs(SAMPLE) do
		-- (Pets switched off: none here either, so the switch shows on it.)
		if T.db.pets or not s.pet then
			local row = {}
			for k, v in pairs(s) do row[k] = v end
			if row.me then
				row.class = not Secret(class) and class or "PALADIN"
				local name = UnitName("player")
				if Readable(name) then row.name = name end
			end
			row.readable, row.order, row.holder = true, i, row.tanking == true
			rows[#rows + 1] = row
		end
	end
	return rows, "Defias Overseer"
end

function Rd.Report()
	local function Say(...)
		local out = {}
		for i = 1, select("#", ...) do
			local v = (select(i, ...))
			out[i] = Secret(v) and "secret" or tostring(v)
		end
		return table.concat(out, ", ")
	end
	local mob = Rd.Mob()
	local lines = { "ShyThreat", "reading: " .. tostring(mob) .. "; in a group: " .. tostring(IsInGroup())
		.. "; raid: " .. tostring(IsInRaid()) .. "; tank: " .. tostring(T:IsTank()) .. " (setting " .. Shy.ThreatRolePick() .. ")" }
	if mob then
		lines[#lines + 1] = "you, Shy.Threat: " .. Say(Shy.Threat(mob, T:IsTank() and "tank" or "dps"))
		for i, m in ipairs(Members()) do
			if UnitExists(m[1]) then
				lines[#lines + 1] = ("%s: situation %s; detailed (tanking, status, scaled, raw, threat) %s; lead %s"):format(
					m[1], Say(UnitThreatSituation(m[1], mob)), Say(UnitDetailedThreatSituation(m[1], mob)),
					Say(UnitThreatPercentageOfLead(m[1], mob)))
			end
		end
	end
	return table.concat(lines, "\n")
end
