-- What the game says about the threat on one mob, for everyone in your group.
--
-- The mob: the nameplate under the mouse in combat (db.hover), else your target, else your friendly target's target,
-- else your pet's target. Each member and pet is asked UnitDetailedThreatSituation(member, mob):
--   scaled    how close they are to pulling it, 100 at the pull. The holder is at 100.
--   raw       their threat as a share of the holder's. Melee pulls at 110, ranged at 130.
--   status    the game's state, 0 to 3 (UnitThreatSituation)
-- On a boss the numbers are secret (SecretWhenUnitThreatValuesRestricted). They still go to the bars and the words,
-- but nothing can sort by them. So the rows sort by status, then group order. Status stays readable for a group
-- member (SecretWhenUnitThreatStateRestricted), and so does the holder's lead in steps (UnitThreatLeadSituation).
-- In a dungeon the mob's name and GUID may be secret too, so nothing compares them. Rd.key is the GUID where
-- readable. Otherwise it's the unit token plus how often that unit changed, counted from events.
--
--   Rd.Look()     reads the game: Rd.mob, Rd.key, Rd.name (may be secret), Rd.rows (shown order), Rd.sorted
--                 (false: group order), Rd.margin (Shy.Threat for you on the mob, which lights the header)
--   Rd.Key(unit)  which mob a unit is, as a plain string, or nil
--   Rd.Sample()   a made-up fight's rows, for Edit Mode and the settings' Show button
--   Rd.Report()   what the game answers, for a copy box

local ADDON, ns = ...
local T = ns.T

local Rd = { rows = {}, sorted = true }
ns.Read = Rd

local function Secret(v) return issecretvalue(v) end
local function Readable(v) return not issecretvalue(v) and v ~= nil end

-- Counts how often each unit changed mob, for Rd.Key when the GUID is secret.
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

-- Built once per turn, not once per look.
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

-- False when the game won't say.
local function Hostile(unit)
	if not UnitExists(unit) then return false end
	local can = UnitCanAttack("player", unit)
	if Secret(can) or not can then return false end
	local dead = UnitIsDeadOrGhost(unit)
	return not Secret(dead) and not dead
end

-- With no enemy targeted, falls back to your pet's target.
function Rd.Mob()
	if T.db.hover and UnitAffectingCombat("player") and Hostile("mouseover") and C_NamePlate.GetNamePlateForUnit("mouseover") then
		return "mouseover"
	end
	if Hostile("target") then return "target" end
	if UnitExists("target") and not Hostile("target") and Hostile("targettarget") then return "targettarget" end
	if Hostile("pettarget") then return "pettarget" end
	return nil
end

-- The raid's units include you and your pet. The list is asked for every look, so it's kept until the group's
-- size or kind changes (`listed`).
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

local function IsMe(unit)
	if unit == "player" then return true end
	local a, b = UnitGUID(unit), UnitGUID("player")
	return Readable(a) and Readable(b) and a == b
end

-- Writes every field of `row`, so a reused row keeps nothing from the last look. Returns nil when the unit isn't
-- on the mob's list.
local function Standing(unit, owner, mob, order, row)
	if not UnitExists(unit) then return nil end
	local status = UnitThreatSituation(unit, mob)
	if not Secret(status) and status == nil then return nil end   -- not on the list
	local tanking, _, scaled, raw = UnitDetailedThreatSituation(unit, mob)
	local _, class = UnitClass(owner or unit)
	row.unit, row.owner, row.pet, row.order = unit, owner, owner ~= nil, order
	row.name, row.surname = UnitName(unit)
	row.class = class
	if owner then row.surname = nil end   -- a pet has none
	row.status, row.tanking, row.scaled, row.raw = status, tanking, scaled, raw
	row.me = not owner and IsMe(unit)
	row.astray, row.lead, row.step = nil, nil, nil
	row.readable = Readable(raw) and Readable(scaled)
	-- With `tanking` secret, status 2 or 3 means they hold it.
	if Readable(tanking) then
		row.holder = tanking == true
	else
		row.holder = Readable(status) and status >= 2
	end
	-- A holder whose role isn't tank has pulled it (`astray`). Your own role comes from T:IsTank().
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
	-- UnitThreatPercentageOfLead is the holder's threat as a share of the next player's. Where that's secret, the lead
	-- in steps: 0 well ahead .. 3 level or behind.
	if row.holder then
		local lead = UnitThreatPercentageOfLead(unit, mob)
		if Readable(lead) then
			-- 0 means nobody else has threat. Without a lead the row shows the holder's share, 100%.
			if lead ~= 0 then row.lead = lead end
		else
			local step = UnitThreatLeadSituation(unit, mob)
			if Readable(step) then row.step = step end
		end
	end
	-- The holder sorts first, the others by the share the row shows. Someone at range needs 130% of the holder's threat to
	-- pull and someone in melee 110%, so the raw share sorts differently.
	if row.readable then
		row.rank = scaled + (row.holder and 1000 or 0)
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

-- Solo, the meter would have one row and nothing to say.
function Rd.Alone()
	return not IsInGroup() and not UnitExists("pet")
end

-- Two row tables swap. A look writes into the one not shown, so the shown one stays whole while it lingers.
local EMPTY = {}
local spare = { list = {}, pool = {} }
local shown = { list = {}, pool = {} }

-- Returns whether there is anything to show.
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
	-- Out of a group, the nameplate already says it all.
	if T.db.when == "group" and not IsInGroup() then n = 0 end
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

-- Your row takes the last place when it would be cut. `out` is the caller's table for the cut list.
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

local SAMPLE = {
	{ name = "Brannoc", surname = "Hale", class = "WARRIOR", status = 3, tanking = true, scaled = 100, raw = 100, lead = 128 },
	{ name = "Ysolde", surname = "Marsh", class = "MAGE", status = 1, scaled = 86, raw = 112 },
	{ name = "You", class = nil, status = 0, scaled = 61, raw = 79, me = true },
	{ name = "Thessaly", surname = "Dawes", class = "ROGUE", status = 0, scaled = 48, raw = 53 },
	{ name = "Wolf", class = "HUNTER", pet = true, status = 0, scaled = 30, raw = 39 },
	{ name = "Merrow", surname = "Finch", class = "PRIEST", status = 0, scaled = 22, raw = 29 },
	{ name = "Odric", surname = "Vane", class = "HUNTER", status = 0, scaled = 17, raw = 22 },
}
-- Built once per pets setting, because it's painted every look.
local samples = {}
function Rd.Sample()
	local made = samples[T.db.pets and true or false]
	if made then return made, "Defias Overseer" end
	local _, class = UnitClass("player")
	local rows = {}
	samples[T.db.pets and true or false] = rows
	for i, s in ipairs(SAMPLE) do
		if T.db.pets or not s.pet then
			local row = {}
			for k, v in pairs(s) do row[k] = v end
			if row.me then
				row.class = not Secret(class) and class or "PALADIN"
				local name, surname = UnitName("player")
				if Readable(name) then row.name, row.surname = name, surname end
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
