-- The raid: a cell per member, forty at most, plus pets if asked. Off until picked (T.db.raid.on). The game's raid
-- frames stay until then and come back when it's off (Blizzard.lua).
--
-- The game hands out the cells. Each is a button made by one of the game's group headers. The header gives it a
-- member, moves it and shows it in combat, where we can't. By group there's one header per group, so each keeps its
-- own line. By role or class one header holds everyone and lays out the lines. A header makes all its buttons at once
-- out of combat, so none is ever made in combat. We follow each button's `unit` and draw it with the plate every
-- frame uses (Plate.lua, the "raid" layout).
--
-- The headers hang in one holder, and only the holder takes the game's show rule. Any attribute set on a header
-- makes it read the whole raid again, and a rule on the header would set one five times a second.
--
-- It sits where the game's raid frames sat, at their size, read from the game's layout in use. In a console layout it
-- has a room (Dock:GroupRoom) and never leaves it. As the raid grows its cells shrink, down to the least that reads.
-- Its box hangs from its top (Shy.HUD's `hang`), or sits on its foot where its room is a roof. A group that joins in
-- combat sits past its end until combat ends. Handles resize the cells on release. The size is kept with the box's
-- place (`w`, `h`, `cell`), as the party's is.
--
-- The test raid fills the cells with sample members, some with combat effects. It shows while the screen is arranged
-- or when asked, only while you're in no raid. It's never saved, and the game hides it in combat.

local ADDON, ns = ...
local T, L, F, P, Plate = ns.T, ns.Layout, ns.Frames, ns.Place, ns.Plate
local HUD, UI, Theme = Shy.HUD, Shy.UI, Shy.Theme
local RAID = L.RAID
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local Secret = ns.Units.Secret

local R = {}
ns.Raid = R

R.cells = {}                      -- every cell made: { key, index, group, button, plate, header, unit, pet, live, sample }
R.SIZES = { 5, 10, 20, 25, 40 }   -- the sizes a raid comes in here, and a party's

local BOX = "shyframes-raid"
local TEMPLATE = "SecureUnitButtonTemplate, PingableUnitFrameTemplate"
local GAME = { w = 72, h = 36 }   -- the game's raid frame at its sliders' least. Its layout's settings count from it
local HOME = { "TOPLEFT", "TOPLEFT", 30, -150 }   -- where it hangs while the game's layout can't be read
local ALL = RAID.group * RAID.groups
local PETS = 20                   -- the most pets shown
local ROLES = "TANK,HEALER,DAMAGER,NONE"
local CLASSES = "WARRIOR,ROGUE,HUNTER,MAGE,WARLOCK,DRUID,SHAMAN,PALADIN,PRIEST"
-- The game's show rule for the holder: in a raid, or with the test raid out of combat.
local RULE = { raid = "[group:raid] show; hide", sample = "[combat] hide; show" }
local NO_HANDLES, NONE = {}, {}

local started = false
local box, holder                 -- the HUD box, and what the headers hang in
local groups, flow, pets = {}, nil, nil
local cellOf = {}                 -- a button -> its cell
local testing = 0                 -- the test raid's size asked for; 0: none
local sampling = 0                -- the size it shows at now, as last laid
local worn                        -- the cell size you set, as the box was last laid with it ("w h"), or false
local held                        -- a handle's drag (Reshape)
local housed = false              -- the raid sits in its box (House)
local gone = false                -- away by its "when it shows" rule: hidden outright
local driven = false              -- the holder follows the game's rule (the raid is ours and laid)
local fitting, scaled = false, 1  -- we are placing the box ourselves; its scale when last laid
local homed = {}                  -- the home the box was last given: its four parts
local owed = false                -- the cells wait for the UI to be in sight

function R.On()
	return T.db.raid.on == "ours"
end

-- Forty, group by group, so any size's first groups read as a raid: a tank and a healer early, most a little hurt,
-- some with combat effects. { name, class ("H": your faction's healing class), role, health, extras }:
--   threat, far, dead, ghost, offline, away, rez, leads, mark    as a member's
--   shield, heal (incoming from others), mine (from you), hots    shares of their health
--   mana    the share of their mana left
--   seats, harm, cure    ShyBuffs' marks: your heal seats lit (share of each one's time left), a debuff's kind,
--                        whether you can remove it
local ROSTER = {
	{ "Borin", "WARRIOR", "TANK", 0.62, { threat = true, leads = true, shield = 0.15, mine = 0.12, seats = { 0.8, 0.35 } } },
	{ "Clara", "PRIEST", "HEALER", 1, { mana = 0.7 } },
	{ "Dara", "ROGUE", "DAMAGER", 0.35, { heal = 0.2, harm = "Poison", cure = true } },
	{ "Elwen", "MAGE", "DAMAGER", 0.85, { far = true } },
	{ "Garrik", "HUNTER", "DAMAGER", 0, { dead = true } },

	{ "Thessa", "DRUID", "TANK", 0.8, { threat = true, mark = 6, hots = 0.1, seats = { 0.5 } } },
	{ "Maro", "H", "HEALER", 0.95, { mana = 0.35 } },
	{ "Ilse", "WARLOCK", "DAMAGER", 0.7, { threat = true } },
	{ "Jorn", "WARRIOR", "DAMAGER", 0.9 },
	{ "Kael", "MAGE", "DAMAGER", 1 },

	{ "Lysa", "PRIEST", "HEALER", 0.55, { mana = 0.5, hots = 0.15, seats = { 0.6, false, 0.9 } } },
	{ "Bram", "ROGUE", "DAMAGER", 1 },
	{ "Nessa", "HUNTER", "DAMAGER", 0.9, { far = true } },
	{ "Orin", "WARLOCK", "DAMAGER", 1 },
	{ "Perla", "H", "DAMAGER", 0.75, { harm = "Magic", cure = true } },

	{ "Quill", "WARRIOR", "TANK", 1 },
	{ "Rhea", "DRUID", "HEALER", 1, { mana = 0.9 } },
	{ "Soren", "MAGE", "DAMAGER", 0, { dead = true, ghost = true } },
	{ "Tovi", "ROGUE", "DAMAGER", 0.6, { harm = "None" } },
	{ "Una", "HUNTER", "DAMAGER", 1, { offline = true } },

	{ "Varn", "WARRIOR", "DAMAGER", 0.8 },
	{ "Wren", "PRIEST", "HEALER", 1, { mana = 0.8 } },
	{ "Yara", "MAGE", "DAMAGER", 0.95 },
	{ "Zed", "WARLOCK", "DAMAGER", 0.5, { heal = 0.25 } },
	{ "Alba", "H", "HEALER", 1, { mana = 1, away = true } },

	{ "Brom", "WARRIOR", "DAMAGER", 1 },
	{ "Cyra", "DRUID", "DAMAGER", 0.9 },
	{ "Dain", "HUNTER", "DAMAGER", 1 },
	{ "Edda", "MAGE", "DAMAGER", 0.7 },
	{ "Finn", "ROGUE", "DAMAGER", 1 },

	{ "Gwen", "PRIEST", "HEALER", 0.9, { mana = 0.6 } },
	{ "Hale", "WARLOCK", "DAMAGER", 1, { far = true } },
	{ "Ivo", "H", "DAMAGER", 0.85 },
	{ "Juna", "MAGE", "DAMAGER", 1 },
	{ "Kord", "WARRIOR", "TANK", 0.7, { threat = true } },

	{ "Lena", "DRUID", "HEALER", 1, { mana = 0.75 } },
	{ "Milo", "ROGUE", "DAMAGER", 0.9 },
	{ "Nyx", "WARLOCK", "DAMAGER", 1 },
	{ "Odo", "HUNTER", "DAMAGER", 0.8 },
	{ "Pia", "MAGE", "DAMAGER", 0, { dead = true, rez = true } },
}
local SAMPLE = {
	health = { WARRIOR = 5600, ROGUE = 4400, HUNTER = 4800, MAGE = 3900, WARLOCK = 4900, DRUID = 5000, SHAMAN = 5200,
		PALADIN = 5200, PRIEST = 4300, tank = 8200, pet = 3200 },
	power = { WARRIOR = 1, ROGUE = 3 },   -- rage, energy; mana for the rest
	mana = 6000,
	pets = { HUNTER = true, WARLOCK = true },
	names = { "Fang", "Grub", "Talon", "Mist", "Jhuk", "Rip", "Zhar", "Dusk", "Kreel", "Snap" },
}

local members = {}   -- built once each, so whoever shows one can keep what it built for it
local function Member(i)
	if members[i] then return members[i] end
	local def = ROSTER[i]
	local class, role, x = def[2], def[3], def[5] or NONE
	if class == "H" then class = UnitFactionGroup("player") == "Horde" and "SHAMAN" or "PALADIN" end
	local most = role == "TANK" and SAMPLE.health.tank or SAMPLE.health[class]
	local kind = SAMPLE.power[class] or 0
	if class == "DRUID" and role == "TANK" then kind = 1 end
	local s = { index = i, name = def[1], class = class, role = role, max = most, hp = floor(most * def[4] + 0.5),
		powerType = kind, powerMax = kind == 0 and SAMPLE.mana or 100 }
	s.power = floor(s.powerMax * (x.mana or (kind == 0 and 0.8 or 0.4)))
	s.threat, s.far, s.dead, s.ghost, s.offline, s.away, s.rez = x.threat, x.far, x.dead, x.ghost, x.offline, x.away, x.rez
	s.leads, s.mark = x.leads, x.mark
	for _, part in ipairs({ "shield", "heal", "mine" }) do
		if x[part] then s[part] = floor(most * x[part]) end
	end
	if x.hots then s.hots = { floor(most * x.hots) } end
	if x.seats or x.harm then s.marks = { seats = x.seats or NONE, harm = x.harm, cure = x.cure } end
	members[i] = s
	return s
end

-- The first `size` members in the raid's order: by group as listed, else by role or class as the game's header sorts
-- (ties as listed). `pets` holds their pets. Built once per size and order.
local rosters = {}
function R.Roster(size, order)
	local key = size .. order
	local list = rosters[key]
	if list then return list end
	list = { pets = {} }
	for i = 1, min(size, #ROSTER) do
		local s = Member(i)
		list[i] = s
		if SAMPLE.pets[s.class] and not s.dead and #list.pets < #SAMPLE.names then
			list.pets[#list.pets + 1] = { name = SAMPLE.names[#list.pets + 1], class = s.class, max = SAMPLE.health.pet,
				hp = floor(SAMPLE.health.pet * (0.7 + (i % 4) * 0.1)) }
		end
	end
	if order ~= "group" then
		local rank, n = {}, 0
		for word in (order == "role" and ROLES or CLASSES):gmatch("[^,]+") do
			n = n + 1
			rank[word] = n
		end
		table.sort(list, function(a, b)
			local ra, rb = rank[order == "role" and a.role or a.class], rank[order == "role" and b.role or b.class]
			if ra ~= rb then return ra < rb end
			return a.index < b.index
		end)
	end
	rosters[key] = list
	return list
end

-- The size the test raid should show at now: the one asked for, or while the screen is arranged the one picked there
-- (R.SampleSize, twenty by default). 0 when the raid isn't ours or you're in a raid.
local arranged
local SAMPLE = 20                 -- four groups, enough to see how groups lay out
function R.SampleWanted()
	if not R.On() or IsInRaid() then return 0 end
	if testing > 0 then return testing end
	return HUD.Sampling(box) and (arranged or SAMPLE) or 0
end

-- Sets the sample raid's size for arranging the screen (one of R.SIZES, else twenty). nil only reads. Session only.
-- Returns the size in use.
function R.SampleSize(size)
	if size ~= nil then
		arranged = nil
		for _, each in ipairs(R.SIZES) do
			if each == size then arranged = size end
		end
		if started then R.Reseat() end
	end
	return arranged or SAMPLE
end

-- The sample member a cell shows just now, or nil.
function R.SampleOf(key)
	for i = 1, #R.cells do
		if R.cells[i].key == key then return R.cells[i].sample end
	end
	return nil
end

local function Samples()
	local list = sampling > 0 and R.Roster(sampling, T.db.raid.order) or nil
	for i = 1, #R.cells do
		local cell = R.cells[i]
		local s = nil
		if list and cell.live then
			if cell.pet then
				s = list.pets[cell.index]
			elseif cell.group then
				s = list[(cell.group - 1) * RAID.group + cell.index]
			else
				s = list[cell.index]
			end
		end
		cell.sample = s
		local plate = rawget(cell, "plate")   -- an unbuilt plate reads cell.sample when built
		if plate then plate:Sample(s) end
	end
end

-- The game's raid frames as its layout in use has them: frame size, whether each group is a row, `anchor` (nil where the
-- layout can't be read), and `default`: whether they're where the game puts them. One reused table, so read it before the
-- next call.
local gamePlan = {}
local function GamePlan()
	local plan = gamePlan
	plan.w, plan.h, plan.rows, plan.anchor, plan.default = RAID.cell[1] + RAID.seam, RAID.cell[2] + RAID.seam, true, nil, true
	local layout = P.GameLayout()
	local index = Enum.EditModeUnitFrameSystemIndices and Enum.EditModeUnitFrameSystemIndices.Raid
	if not (layout and index) then return plan end
	local info
	for _, system in ipairs(layout.systems or NONE) do
		if system.system == Enum.EditModeSystem.UnitFrame and system.systemIndex == index then info = system end
	end
	if not info then return plan end
	local S, D = Enum.EditModeUnitFrameSetting, Enum.RaidGroupDisplayType
	plan.w, plan.h, plan.rows, plan.anchor, plan.default = GAME.w, GAME.h, false, info.anchorInfo, info.isInDefaultPosition == true
	for _, entry in ipairs(info.settings or NONE) do
		if entry.setting == S.FrameWidth then
			plan.w = GAME.w + entry.value
		elseif entry.setting == S.FrameHeight then
			plan.h = GAME.h + entry.value
		elseif entry.setting == S.RaidGroupDisplayType then
			plan.rows = entry.value == D.SeparateGroupsHorizontal or entry.value == D.CombineGroupsHorizontal
		end
	end
	return plan
end

-- Where the box hangs from: the top of the game's raid frames, all eight groups. Centered on the screen (a healer's
-- layout puts the raid under your character), it stays centered whatever the group count. Elsewhere it starts at the
-- plan's left, as the game's fills up.
local function Home(plan, room)
	if room then
		local V, y = room.foot and "BOTTOM" or "TOP", room.foot and room[2] or room[4]
		local middle = (room[1] + room[3]) / 2
		if math.abs(middle) <= RAID.seam then return { V, "BOTTOM", middle, y } end
		if middle > 0 then return { V .. "RIGHT", "BOTTOM", room[3], y } end
		return { V .. "LEFT", "BOTTOM", room[1], y }
	end
	local a = plan.anchor
	if not a then return HOME end
	local across, down = plan.rows and RAID.group or RAID.groups, plan.rows and RAID.groups or RAID.group
	local width, height = across * plan.w, down * plan.h
	local rl, rb, rr, rt = 0, 0, UIParent:GetWidth(), UIParent:GetHeight()
	if a.relativeTo and a.relativeTo ~= "UIParent" then rl, rb, rr, rt = P.GameRect(a.relativeTo) end
	if not rl then return HOME end
	local ax, ay = P.Spot(rl, rb, rr - rl, rt - rb, a.relativePoint or a.point)
	local px, py = P.Spot(0, 0, width, height, a.point)
	local left, top = ax + (a.offsetX or 0) - px, ay + (a.offsetY or 0) - py + height
	local half = UIParent:GetWidth() / 2
	local middle = left + width / 2
	if math.abs(middle - half) <= plan.w then return { "TOP", "BOTTOM", middle - half, top } end
	return { "TOPLEFT", "BOTTOM", left - half, top }
end

local function Kept()
	local hud = Shy.core and Shy.core.db and Shy.core.db.hud
	return hud and hud[BOX]
end

-- Clamps a cell's size. written: the raid is in a room with `written`, where cells may be RAID.tight wide.
local function Within(width, height, written)
	local least = written and RAID.tight or RAID.least[1]
	return floor(max(least, min(RAID.most[1], width)) + 0.5), floor(max(RAID.least[2], min(RAID.most[2], height)) + 0.5)
end

-- A cell as the game's layout plans it: its raid frame less our seam, so five fit in the room of five.
local function Planned(plan)
	return Within(plan.w - RAID.seam, plan.h - RAID.seam)
end

function R.Planned()
	return Planned(GamePlan())
end

-- The cell size in the settings: the saved one, else the last laid one (the plan's, or smaller if the raid needs it to fit
-- its room). The third return is true for a saved size. A saved size is the most a cell gets: in a room that is too small
-- for it the cells are laid out smaller (Reckon), and `laid` has their size.
local laid = {}
function R.Cell()
	local kept = Kept()
	if kept and kept.w and kept.h and kept.cell == "raid" then return kept.w, kept.h, true end
	if laid.w and R.On() then return laid.w, laid.h, false end
	local width, height = Planned(GamePlan())
	return width, height, false
end

-- The raid's room: { left, bottom, right, top } from the screen's bottom middle, `rows` (each group a row) and `foot` (it
-- sits on its foot). It comes from the console layout in use (Dock:GroupRoom). Without one it's the planned room on the
-- game's layouts (P.GameRoom), as long as the raid frames weren't moved in Edit Mode. nil if they were, if the player
-- moved the box, or on the game's layouts before P.NewPlaces.
local gameRoom = {}
local function Room(plan)
	if box and HUD.IsPlaced(box) then return nil end
	local room = Shy.Console.GroupRoom()
	if room and room[3] - room[1] > 0 and room[4] - room[2] > 0 then return room end
	if not (plan.default and P.NewPlaces()) then return nil end
	room = gameRoom
	room[1], room[2], room[3], room[4] = P.GameRoom()
	room.rows, room.foot = plan.rows, false
	return room
end

-- How many are in each group and in all: the test raid's `size`, else the real raid's. A raid the game won't report
-- counts as full.
local counts = {}
local function Count(size)
	local all = 0
	for g = 1, RAID.groups do counts[g] = 0 end
	if size > 0 then
		for i = 1, size do
			local g = ceil(i / RAID.group)
			counts[g] = counts[g] + 1
		end
		return counts, size
	end
	if not IsInRaid() then return counts, 0 end
	for i = 1, GetNumGroupMembers() do
		local name, _, group = GetRaidRosterInfo(i)
		if not Secret(name, group) and name and counts[group] then
			counts[group] = counts[group] + 1
			all = all + 1
		end
	end
	if all == 0 then
		for g = 1, RAID.groups do counts[g] = RAID.group end
		all = ALL
	end
	return counts, all
end

-- What a roster change can alter: whether you're in a raid, the test raid's size, and the counts per group and in
-- all. Returns whether they match what Fit last laid (`seats`). With `keep`, stores the current state. The roster
-- asks on every change, so it compares in place and builds nothing.
local seats = {}
local function Seating(keep)
	local size = R.SampleWanted()
	local each, all = Count(size)
	local raid = IsInRaid() and true or false
	local same = seats.raid == raid and seats.size == size and seats.all == all
	for g = 1, RAID.groups do
		if seats[g] ~= each[g] then same = false end
		if keep then seats[g] = each[g] end
	end
	if keep then seats.raid, seats.size, seats.all = raid, size, all end
	return same
end

-- How many cells across and down. By group, each group with someone in it is a line. By role or class everyone sits
-- in lines of `line` cells (T.db.raid.line if nil).
local function Span(rows, each, all, line)
	if T.db.raid.order == "group" then
		local filled = 0
		for g = 1, RAID.groups do
			if each[g] > 0 then filled = filled + 1 end
		end
		filled = max(1, filled)
		if rows then return RAID.group, filled end
		return filled, RAID.group
	end
	line = line or max(2, min(10, floor(T.db.raid.line + 0.5)))
	local count = max(1, all)
	local long, lines = min(count, line), ceil(count / line)
	if rows then return long, lines end
	return lines, long
end

-- The biggest cell that fits so many across and down (plus `lines` of pets) in a room `wide` by `tall`. A pet's height is
-- rounded and has a least (L.PetHeight). Half a unit for each of their lines is kept free for the rounding. Before
-- P.NewPlaces neither counts: the cells keep the size they had, and the pets may be a little past the room.
local function Roomed(wide, tall, across, down, lines)
	local seam = RAID.seam
	if not P.NewPlaces() then
		return floor((wide + seam) / across - seam), floor((tall + seam) / (down + lines * RAID.pet) - seam)
	end
	local free = tall + seam - (down + lines) * seam
	local height = floor((free - lines / 2) / (down + lines * RAID.pet))
	if lines > 0 and height * RAID.pet < L.PET_LEAST then height = floor((free - lines * L.PET_LEAST) / down) end
	return floor((wide + seam) / across - seam), height
end

-- How many cells of the least size fit `room` across and down. s: the box's scale.
local function Holds(room, s)
	local seam = RAID.seam
	local width = room.written and RAID.tight or RAID.least[1]
	local hair = seam + 0.01   -- a room that fits them exactly may be a rounding error short
	return floor(((room[3] - room[1]) / s + hair) / (width + seam)), floor(((room[4] - room[2]) / s + hair) / (RAID.least[2] + seam))
end

-- The cells in a line for `all` by role or class: the setting, but no more than fit the room, and enough that the lines
-- fit it, too. nil by group, without a room, or before P.NewPlaces.
local function Line(room, rows, all, s)
	if not room or T.db.raid.order == "group" or not P.NewPlaces() then return nil end
	local across, down = Holds(room, s)
	local long, lines = rows and across or down, rows and down or across
	local line = max(2, min(10, floor(T.db.raid.line + 0.5)))
	return max(1, min(long, max(line, ceil(max(1, all) / max(1, lines)))))
end

-- Whether a raid fits `room` that way in cells of the least size or more.
local function Fits(room, rows, each, all, s)
	local across, down = Span(rows, each, all, Line(room, rows, all, s))
	local most, deep = Holds(room, s)
	return across <= most and down <= deep
end

-- Whether each group is a row. T.db.raid.shape is used if the raid fits its room that way. "auto" follows the layout. In a
-- room that isn't `written`, it takes the other way if a raid of forty only fits like that.
local function Rows(plan, room, each, all, s)
	local shape = T.db.raid.shape
	if not room then
		if shape == "auto" then return plan.rows end
		return shape == "rows"
	end
	local rows = room.rows ~= false
	if shape == "rows" or shape == "columns" then
		rows = shape == "rows"
		if not P.NewPlaces() then return rows end
	elseif room.written then
		return rows
	else
		each, all = Count(ALL)
	end
	if not Fits(room, rows, each, all, s) and Fits(room, not rows, each, all, s) then return not rows end
	return rows
end

-- How a raid of `size` sits (the test raid's; 0: the real raid) with `petCount` pets under it. Fit lays out by it.
--   plan, room     the game's layout, the console's room
--   rows           each group a row
--   each, all      count per group and in all (Count reuses the table: read it before the next Count)
--   across, down   cells across and down;  line: the most in a line, nil by group or without a room
--   lines          lines of pets. 0 with no pets shown, or if the room has no space for any
--   width, height  a cell;  own: a size is saved. It may be larger than width and height
--   home           where the box hangs from
local reckoned = {}
-- Where a reckoned raid sits at its home: left, bottom, right, top from the screen's bottom middle.
local function Extent(r)
	local s, seam = box and box:GetScale() or 1, RAID.seam
	local pets = r.lines * (L.PetHeight(r.height) + seam)
	local W, H = (r.across * (r.width + seam) - seam) * s, (r.down * (r.height + seam) - seam + pets) * s
	local point, x, y = r.home[1], r.home[3], r.home[4]
	-- HOME hangs from another screen point when the game's layout can't be read. Convert to bottom middle anyway.
	if r.home[2] ~= "BOTTOM" then
		local UW, UH = UIParent:GetWidth(), UIParent:GetHeight()
		local ax, ay = P.Spot(0, 0, UW, UH, r.home[2])
		x, y = ax - UW / 2 + x, ay + y
	end
	local left = point:find("LEFT") and x or point:find("RIGHT") and x - W or x - W / 2
	local bottom = point:find("^BOTTOM") and y or y - H
	return left, bottom, left + W, bottom + H
end

-- Without a room (the raid frames were moved in Edit Mode), a raid that would reach into your character's room
-- (Dock:Character) is narrowed. Its cells never go under their least.
local function OutOfYou(r)
	local zl, zb, zr, zt = Shy.Console.Character()
	if not zl then return end
	local half = UIParent:GetWidth() / 2
	zl, zr = zl - half, zr - half
	local l, b, rr, t = Extent(r)
	if rr <= zl or l >= zr or b >= zt or t <= zb then return end
	local s, seam = box and box:GetScale() or 1, RAID.seam
	local span = (l < zl) and (zl - seam - l) or (rr - zr - seam)
	local w = (span / s + seam) / r.across - seam
	r.width = Within(min(r.width, w), r.height)
	r.home = Home(r.plan, nil)
end

local function Reckon(size, petCount)
	local r = reckoned
	local plan = GamePlan()
	local room = Room(plan)
	local s = box and box:GetScale() or 1
	r.plan, r.room = plan, room
	r.each, r.all = Count(size)
	r.rows = Rows(plan, room, r.each, r.all, s)
	r.each, r.all = Count(size)   -- again: Rows may have counted a raid of forty into the same table
	r.line = Line(room, r.rows, r.all, s)
	r.across, r.down = Span(r.rows, r.each, r.all, r.line)
	r.lines = petCount and max(1, ceil(petCount / r.across)) or 0
	local kept = Kept()
	r.own = (kept and kept.w and kept.h and kept.cell == "raid") and true or false
	if r.own then
		r.width, r.height = kept.w, kept.h
	else
		r.width, r.height = Planned(plan)
	end
	if room and (not r.own or P.NewPlaces()) then
		local wide, tall = (room[3] - room[1]) / s, (room[4] - room[2]) / s
		local w, h = Roomed(wide, tall, r.across, r.down, r.lines)
		-- The members come first. Pets get the lines that are left.
		while r.lines > 0 and h < RAID.least[2] and P.NewPlaces() do
			r.lines = r.lines - 1
			w, h = Roomed(wide, tall, r.across, r.down, r.lines)
		end
		r.width, r.height = Within(min(r.width, w), min(r.height, h), room.written)
	end
	r.home = Home(plan, room)
	if not (room or r.own) then OutOfYou(r) end
	return r
end

-- Where a raid of `size` with `petCount` pets (nil: none) sits at its home: left, bottom, right, top from the screen's
-- bottom middle, then a cell's width and height. For whoever plans the screen round it.
function R.Stand(size, petCount)
	local r = Reckon(size or 0, petCount)
	local s = box and box:GetScale() or 1
	local l, b, rr, t = Extent(r)
	return l, b, rr, t, r.width * s, r.height * s
end

local OnShow = Shy.Clocked("frames: a raid cell comes or goes", function(button)
	local cell = cellOf[button]
	local plate = cell.plate
	plate:Seen()
	plate:Wake()
	plate:Update(true)
	plate:Shown()
	if cell.sample then plate:Sample(cell.sample) end
end)

local function OnHide(button)
	local plate = rawget(cellOf[button], "plate")
	if plate then plate:Sleep() end
end

-- The game gave the cell someone else, or nobody. It fires on every cell at every raid change, so a cell that keeps
-- its unit does nothing. An unbuilt plate reads cell.unit when built.
local OnAttribute = Shy.Clocked("frames: who a raid cell holds", function(button, name, unit)
	if name ~= "unit" then return end
	local cell = cellOf[button]
	if unit == cell.unit then return end
	cell.unit = unit
	local plate = rawget(cell, "plate")
	if plate then
		plate:SetUnit(unit)
		if cell.sample then plate:Sample(cell.sample) end
	end
	Shy:Fire("SHY_FRAMES_CELL", cell.key, unit)
end)

-- A cell's plate is built as the frames' are (Frames.lua): when first needed (someone shows in it), else in turn
-- after the cell is made. Combat's start builds the rest.
local function Grow(cell)
	local plate = rawget(cell, "plate")
	if plate then return plate end
	plate = Plate.Create(cell.button, cell.pet and "raidpet" or "raid")
	rawset(cell, "plate", plate)
	if cell.unit then plate:SetUnit(cell.unit) end
	if cell.fw and plate:ArrangeSeen() then plate:Update() end   -- sized before it was built
	if cell.sample then plate:Sample(cell.sample) end
	return plate
end
local WAITS = { __index = function(cell, key)
	if key == "plate" then return Grow(cell) end
end }

local function Dress(header, button, key, index, pet)
	local kind = pet and "raidpet" or "raid"
	button:SetSize(L.Size(kind))
	button:SetAttribute("*type1", "target")
	button:SetAttribute("*type2", "togglemenu")
	-- On release only: a menu toggled on press and release would open and close.
	button:RegisterForClicks("AnyUp")
	button:SetScript("OnEnter", F.OnEnter)
	button:SetScript("OnLeave", F.OnLeave)
	local cell = setmetatable({ key = key, index = index, group = header.group, button = button, header = header,
		pet = pet or nil, live = false }, WAITS)
	F.Later("raid " .. key, function() Grow(cell) end)
	cellOf[button] = cell
	header.cells[#header.cells + 1] = cell
	R.cells[#R.cells + 1] = cell
	button:HookScript("OnShow", OnShow)
	button:HookScript("OnHide", OnHide)
	button:HookScript("OnAttributeChanged", OnAttribute)
	if housed then button:EnableMouse(false) end   -- made while the screen is arranged (House)
	-- The header may have set a unit before our hook.
	local unit = button:GetAttribute("unit")
	if unit then OnAttribute(button, "unit", unit) end
end

local function Header(name, pet)
	local header = CreateFrame("Frame", name, holder, pet and "SecureGroupPetHeaderTemplate" or "SecureGroupHeaderTemplate")
	header:Hide()
	header:SetAttribute("template", TEMPLATE)
	header:SetAttribute("showRaid", true)
	header.cells = {}
	return header
end

-- Makes all of a header's cells up front. Shown once with that many seats and nobody to seat, it makes a button for
-- each. It reads nothing while hidden, so the holder shows for it. Out of combat only.
local made = false
local function Make(header, count, prefix, pet)
	if #header.cells >= count then return end
	header:Hide()
	header:SetAttribute("unitsPerColumn", count)
	header:SetAttribute("maxColumns", 1)
	header:SetAttribute("startingIndex", 1 - count)
	holder:Show()
	header:Show()
	header:Hide()
	holder:Hide()
	for i = #header.cells + 1, count do
		local button = header:GetAttribute("child" .. i)
		if not button then break end
		Dress(header, button, prefix .. i, i, pet)
		made = true
	end
end

local function Size(header, width, height, stamp)
	if header.w == width and header.h == height and header.stamp == stamp and header.sized == #header.cells then return end
	header.w, header.h, header.stamp, header.sized = width, height, stamp, #header.cells
	for _, cell in ipairs(header.cells) do
		cell.fw, cell.fh = width, height
		cell.button:SetSize(width, height)
		-- A hidden cell lays out when it shows, an unbuilt one when it's built.
		local plate = rawget(cell, "plate")
		if plate and plate:ArrangeSeen() then plate:Update() end
	end
end

-- Sets a header's attributes and anchors it in the holder. Set while hidden, it reads the raid once on show. It
-- re-places its buttons but keeps their old anchors, so we clear them for a new shape.
local function Lay(header, attributes, corner, x, y)
	header:Hide()
	for name, value in pairs(attributes) do header:SetAttribute(name, value) end
	header:ClearAllPoints()
	header:SetPoint(corner, holder, corner, x, y)
	header.fx, header.fy = x, y
	for _, cell in ipairs(header.cells) do
		cell.button:ClearAllPoints()
		cell.live = true
	end
	header:Show()
end

local Reshape, Panel   -- (below)

-- The game's show rule for the holder. When its "when it shows" rule hides it, it's hidden outright, so a click where
-- the raid was reaches the world.
local function Drive()
	RegisterStateDriver(holder, "visibility", gone and "hide" or (sampling > 0 and RULE.sample or RULE.raid))
end

-- The holder sits in its box while the screen is arranged, so the raid moves as one frame. In play it's on UIParent,
-- since a box of secure buttons is hidden in combat. A new parent sets its strata and level. Out of combat only.
-- Combat closes Edit Mode before it locks anything.
local function House(on)
	if on == nil then on = HUD.IsUnlocked() and true or false end
	if not holder or housed == on then return end
	housed = on
	local parent = on and box or UIParent
	holder:SetParent(parent)
	if not on then holder:SetFrameStrata(F.STRATA) end
	holder:SetFrameLevel(parent:GetFrameLevel() + 1)
	holder:SetScale(on and 1 or scaled)   -- in its box it inherits the box's scale
	-- In its box a cell is only a picture. Clicks go to Edit Mode to pick and move the raid.
	for i = 1, #R.cells do R.cells[i].button:EnableMouse(not on) end
end

-- Takes the raid out of its box as combat starts (ShyFrames.lua), whatever Edit Mode says. Out of combat only.
function R.Out()
	if housed then House(false) end
end

-- In or out as Edit Mode says, after combat (ShyFrames.lua).
function R.House()
	House()
end

local function Build()
	holder = CreateFrame("Frame", "ShyFramesRaid", UIParent, "SecureFrameTemplate")
	holder:SetFrameStrata(F.STRATA)   -- like the default unit frames: under windows
	holder:Hide()
	local faded = { holder }
	local plan = GamePlan()
	local width, height = R.Cell()
	local home = Home(plan)
	homed[1], homed[2], homed[3], homed[4] = home[1], home[2], home[3], home[4]
	box = HUD.Create({
		id = BOX, title = "Raid frames", secure = true, hang = true,
		group = "raid",
		-- A click targets the unit, so the raid rises only when dragged.
		layer = { raiseOnPress = false },
		width = RAID.group * width, height = height,
		point = home,
		shown = function() return R.On() and (IsInRaid() or sampling > 0) end,
		away = function() return not R.On() end,
		switch = {
			get = R.On,
			set = function(on) Shy.Settings.Change("Frames", "raid.on", on and "ours" or "game") end,
		},
		sample = function() R.Reseat() end,
		-- When it shows (Shy.Visible): faded, and hidden outright when fully faded. Never asked in combat.
		shows = {
			frames = function() return faded end,
			shown = R.On,
			mouse = function(on)
				gone = not on
				ns.AfterCombat("raid-away", function()
					if driven then Drive() end
				end)
			end,
		},
		-- Handles on every corner and side only while the screen is arranged. In play the cells are clickable to their
		-- edges.
		grip = {
			shape = function(...) return Reshape(...) end, corners = "slim",
			points = function() return not HUD.IsUnlocked() and NO_HANDLES or nil end,
			tip = "Drag to make the raid's frames wider or taller.",
		},
	})
	box.panel = function(...) return Panel(...) end
	box.parts = function() return faded end
	local immersion = Shy.Immersion
	if immersion and immersion.Watch then immersion.Watch("group", box) end
	-- Edit Mode sizes a box by its scale, and the cells follow. Scales set by our layout code are ignored.
	hooksecurefunc(box, "SetScale", function()
		if not fitting and box:GetScale() ~= scaled then R.Apply() end
	end)
	-- The UI was hidden when the cells were due. They're made when it comes back.
	local eye = CreateFrame("Frame", nil, UIParent)
	eye:SetScript("OnShow", function()
		if not owed then return end
		owed = false
		R.Apply()
	end)
end

local block = { across = RAID.group, down = 1 }
-- The headers holding someone, as Fit laid them. Flow, which only resizes cells, goes by them.
local standing = {}

-- How many pets show under the raid (`size`: the test raid's), or nil with pets off.
local function Pets(size)
	if not T.db.raid.pets then return nil end
	local petCount = 0
	if size > 0 then
		petCount = #R.Roster(size, T.db.raid.order).pets
	elseif IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			if UnitExists("raidpet" .. i) then petCount = petCount + 1 end
		end
	end
	return petCount
end

-- What Fit last laid out by, among what the console can change (Reckon): cell size, shape, the box's home and scale.
-- A raid that reckons the same is left as it is (R.Replan).
local fitted = {}
local function Fitted(r)
	local f, home = fitted, r.home
	f.width, f.height, f.rows, f.across, f.down, f.lines = r.width, r.height, r.rows, r.across, r.down, r.lines
	f[1], f[2], f[3], f[4], f.scale, f.kept = home[1], home[2], home[3], home[4], box:GetScale(), true
end
local function StandsAsFitted(r)
	local f, home = fitted, r.home
	return f.kept == true and f.width == r.width and f.height == r.height and f.rows == r.rows and f.across == r.across
		and f.down == r.down and f.lines == r.lines and f[1] == home[1] and f[2] == home[2] and f[3] == home[3]
		and f[4] == home[4] and f.scale == box:GetScale()
end

-- Tables Fit refills each time: a header's layout attributes, each group's spot, the pets' line.
local along, slot, petsAlong = {}, {}, {}
local PREFIX = {}
for g = 1, RAID.groups do PREFIX[g] = "g" .. g .. "-" end

-- Lays out everything: which headers show, where, their cell size and the box round them. Out of combat only.
local function Fit()
	if not holder then
		if not R.On() then return end
		Build()
	end
	fitted.kept = false
	House()
	driven = false
	UnregisterStateDriver(holder, "visibility")
	holder:Hide()
	for i = 1, #R.cells do R.cells[i].live = false end
	if not R.On() then
		for g = 1, RAID.groups do
			if groups[g] then groups[g]:Hide() end
		end
		if flow then flow:Hide() end
		if pets then pets:Hide() end
		sampling = 0
		Seating(true)
		Samples()
		HUD.Update(box)
		Shy:Fire("SHY_FRAMES_FIT")
		return
	end
	-- A header makes and seats buttons only while visible. With the UI hidden, everything waits.
	if not UIParent:IsVisible() then
		owed = true
		return
	end
	sampling = R.SampleWanted()
	local petCount = Pets(sampling)
	local r = Reckon(sampling, petCount)
	local width, height, rows, each = r.width, r.height, r.rows, r.each
	local across, down = r.across, r.down
	local kept = r.own and Kept()
	worn = kept and (kept.w .. " " .. kept.h) or false
	laid.w, laid.h = width, height
	L.RaidCell(width, height)
	local stamp = L.LAYOUTS.raid.stamp
	local seam, order = RAID.seam, T.db.raid.order
	-- Set the home first. HUD.OpensUp reads it, and a box on its foot fills up from its foot.
	fitting = true
	local home = r.home
	if home[1] ~= homed[1] or home[2] ~= homed[2] or home[3] ~= homed[3] or home[4] ~= homed[4] then
		homed[1], homed[2], homed[3], homed[4] = home[1], home[2], home[3], home[4]
		HUD.SetHome(box, home, nil)
	end
	fitting = false
	local up = HUD.OpensUp(box)
	local V, sign = up and "BOTTOM" or "TOP", up and 1 or -1
	local corner = V .. "LEFT"
	laid.rows, laid.sign, laid.corner, laid.petLines = rows, sign, corner, nil
	wipe(standing)
	Seating(true)
	wipe(along)
	along.point, along.xOffset, along.yOffset = rows and "LEFT" or V, rows and seam or 0, rows and 0 or sign * seam
	if order == "group" then
		if flow then flow:Hide() end
		local filled = 0
		for g = 1, RAID.groups do
			if each[g] > 0 then
				filled = filled + 1
				slot[g] = filled
			end
		end
		local n = filled
		for g = 1, RAID.groups do
			if each[g] == 0 then
				n = n + 1
				slot[g] = n
			end
		end
		for g = 1, RAID.groups do
			local header = groups[g]
			if not header then
				header = Header("ShyFramesRaidGroup" .. g)
				header.group = g
				header:SetAttribute("groupFilter", tostring(g))
				groups[g] = header
			end
			Make(header, RAID.group, PREFIX[g])
			Size(header, width, height, stamp)
			along.unitsPerColumn, along.maxColumns = RAID.group, 1
			along.startingIndex = sampling > 0 and 1 - each[g] or 1
			local at = slot[g] - 1
			header.slot = at
			if each[g] > 0 then standing[#standing + 1] = header end
			if rows then
				Lay(header, along, corner, 0, sign * at * (height + seam))
			else
				Lay(header, along, corner, at * (width + seam), 0)
			end
		end
	else
		for g = 1, RAID.groups do
			if groups[g] then groups[g]:Hide() end
		end
		if not flow then flow = Header("ShyFramesRaidFlow") end
		Make(flow, ALL, "f")
		Size(flow, width, height, stamp)
		local line = r.line or max(2, min(10, floor(T.db.raid.line + 0.5)))
		along.groupBy = order == "role" and "ASSIGNEDROLE" or "CLASS"
		along.groupingOrder = order == "role" and ROLES or CLASSES
		along.unitsPerColumn, along.maxColumns = line, ceil(ALL / line)
		along.columnAnchorPoint, along.columnSpacing = rows and V or "LEFT", seam
		along.startingIndex = sampling > 0 and 1 - sampling or 1
		flow.slot = 0
		standing[#standing + 1] = flow
		Lay(flow, along, corner, 0, 0)
	end
	block.across, block.down = across, down
	local W, H = across * width + (across - 1) * seam, down * height + (down - 1) * seam
	if T.db.raid.pets and r.lines > 0 then
		if not pets then pets = Header("ShyFramesRaidPets", true) end
		Make(pets, PETS, "p", true)
		local tall = L.LAYOUTS.raidpet.height
		Size(pets, width, tall, stamp)
		local count = petCount
		-- Pets in lines as wide as the raid, under it, or over it when it sits on its foot.
		local a = petsAlong
		a.point, a.xOffset, a.yOffset, a.unitsPerColumn, a.maxColumns = "LEFT", seam, 0, across, r.room and r.lines or max(1, floor(PETS / across))
		a.columnAnchorPoint, a.columnSpacing, a.startingIndex = V, seam, sampling > 0 and 1 - count or 1
		Lay(pets, a, corner, 0, sign * (H + seam))
		pets.pets = true
		standing[#standing + 1] = pets
		laid.petLines = r.lines
		H = H + laid.petLines * (tall + seam)
	elseif pets then
		pets:Hide()
	end
	fitting = true
	HUD.Resize(box, W, H)
	fitting = false
	scaled = box:GetScale()
	holder:SetScale(housed and 1 or scaled)
	holder:ClearAllPoints()
	holder:SetPoint(corner, box, corner, 0, 0)
	holder:SetSize(W, H)
	driven = true
	Drive()
	Samples()
	HUD.Update(box)
	if made then
		made = false
		if ns.Clicks then ns.Clicks.Apply() end   -- the new cells wear your clicks
	end
	Fitted(r)
	-- ShyBuffs marks the cells that show now.
	Shy:Fire("SHY_FRAMES_FIT", "raid")
end

-- Applies every setting, after combat, once. HUD.Switched tells Edit Mode when ours or the game's was picked.
local switched, later
function R.Apply()
	if not started then return end
	local on = R.On()
	if box and switched ~= nil and switched ~= on then HUD.Switched(box) end
	switched = on
	-- Ours with no raid to show is built in turn after the first screen's frames, not with them. A raid forming or Edit
	-- Mode opening first builds it at once.
	if not holder and on and (F.first or later) and F.Holding() and not IsInRaid() and testing == 0 and not HUD.IsUnlocked() then
		later = true
		F.Later("raid", function()
			later = false
			ns.AfterCombat("raid", Fit)
		end)
		return
	end
	later = false
	ns.AfterCombat("raid", Fit)
end

-- Someone came or went, or the test raid was asked for. Lays out again if who sits where changed.
function R.Reseat()
	if not started or not R.On() then return end
	if not holder or not Seating() then R.Apply() end
end

-- Redraws every live cell, now if visible, else when it shows. Forty unseen cells would be most of a look change's
-- cost. Only our regions change, so it's safe at any time.
function R.Redraw()
	for i = 1, #R.cells do
		local cell = R.cells[i]
		local plate = cell.live and rawget(cell, "plate")
		if plate then
			if plate:ArrangeSeen() then
				plate:Update()
				if cell.sample then plate:Sample(cell.sample) end
			end
		end
	end
end

-- Sets the test raid to `size` (one of R.SIZES; 0 or nil: off). Returns the size now asked for.
function R.Test(size)
	size = tonumber(size) or 0
	local fits = false
	for _, each in ipairs(R.SIZES) do
		if each == size then fits = true end
	end
	testing = fits and size or 0
	R.Reseat()
	if ns.RefreshOptions then ns.RefreshOptions() end
	return testing
end

function R.Testing()
	return testing
end

-- Saves a size for the raid's cells. A size equal to the plan's is saved as nil, so another layout's plan still
-- applies.
local function Keep(width, height)
	local kept = HUD.Act.Keep(box)
	local pw, ph = Planned(GamePlan())
	if width == pw and height == ph then
		kept.w, kept.h, kept.cell = nil, nil, nil
	else
		kept.w, kept.h, kept.cell = width, height, "raid"
	end
end

-- Sets the raid cell size from now on. The raid is laid out again by it, after combat. The box is protected and can't be
-- made in combat, so a size set before there is one is only saved after combat.
function R.SetCell(width, height)
	width, height = Within(width, height)
	if not box then
		if InCombatLockdown() then
			ns.AfterCombat("raid.cell", function() R.SetCell(width, height) end)
			return
		end
		Build()
	end
	Keep(width, height)
	R.Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- The block of cells at that size, in the box's units.
local function Block(width, height)
	local seam = RAID.seam
	return block.across * width + (block.across - 1) * seam, block.down * height + (block.down - 1) * seam
end

-- Read once when a handle is grabbed: which cells are visible, and how many cells across and down the game made each
-- header for. So a step can size headers as the game would.
local function Measure(width, height)
	local seam, tall = RAID.seam, L.LAYOUTS.raidpet.height
	for i = 1, #standing do
		local header = standing[i]
		local w, h = header:GetWidth(), header:GetHeight()
		header.nx, header.ny = nil, nil
		if not issecretvalue(w) and not issecretvalue(h) and w > 0 and h > 0 then
			header.nx = max(1, floor((w + seam) / (width + seam) + 0.5))
			header.ny = max(1, floor((h + seam) / ((header.pets and tall or height) + seam) + 0.5))
		end
		for _, cell in ipairs(header.cells) do
			local up = cell.button:IsVisible()
			cell.up = issecretvalue(up) or up
		end
	end
end

-- Resizes the cells and nothing else. Each visible cell gets its size and its plate's (Plate:Flow). Each header gets
-- the size the game would give it, where Fit would put it. Then the holder and the box. The game's headers hang each
-- cell from the one before, so cells keep their places without anchoring. Only what changed is set. Out of combat only.
local function Flow(width, height)
	L.RaidCell(width, height)
	local seam, tall = RAID.seam, L.LAYOUTS.raidpet.height
	local W, H = Block(width, height)
	for i = 1, #standing do
		local header = standing[i]
		local w, h = width, header.pets and tall or height
		for _, cell in ipairs(header.cells) do
			if cell.up then
				if cell.fw ~= w or cell.fh ~= h then
					cell.fw, cell.fh = w, h
					cell.button:SetSize(w, h)
				end
				local plate = rawget(cell, "plate")
				if plate then plate:Flow() end
			end
		end
		if header.nx then header:SetSize(header.nx * w + (header.nx - 1) * seam, header.ny * h + (header.ny - 1) * seam) end
		local x, y = 0, 0
		if header.pets then
			y = laid.sign * (H + seam)
		elseif laid.rows then
			y = laid.sign * header.slot * (height + seam)
		else
			x = header.slot * (width + seam)
		end
		if header.fx ~= x or header.fy ~= y then
			header.fx, header.fy = x, y
			header:SetPoint(laid.corner, holder, laid.corner, x, y)
		end
	end
	if laid.petLines then H = H + laid.petLines * (tall + seam) end
	holder:SetSize(W, H)
	box:SetSize(W, H)
end

-- A box handle is dragged (Shy.HUD.Grip's shape). The growth is shared among the cells across and down. Cells follow
-- the mouse a whole unit at a time. A step resizes only them and what holds them (Flow). On release the size is kept
-- and the raid is laid out whole, once. No drag starts in combat, and combat ends one with nothing kept.
function Reshape(wider, taller, phase, point)
	if phase == "start" then
		held = nil
		if InCombatLockdown() then return end
		local width, height = laid.w, laid.h
		if not width then width, height = R.Cell() end
		held = { w = width, h = height, hold = HUD.Hold(box, point), placed = HUD.IsPlaced(box) }
		Measure(width, height)
	end
	local s = held
	if not s then return end
	local width, height = Within(s.w + (wider or 0) / block.across, s.h + (taller or 0) / block.down)
	local free = not InCombatLockdown()
	if free and ((s.width or s.w) ~= width or (s.height or s.h) ~= height) then
		s.width, s.height = width, height   -- the panel's Width and Height read these during the drag
		Flow(width, height)
		s.hold()
	end
	if phase ~= "stop" then return end
	held = nil
	if not (free and s.width) then return end   -- it never moved, or combat ended it
	local placed = s.placed
	if width ~= s.w or height ~= s.h then
		Keep(width, height)
		-- Dragged larger than its room: the place is saved as the player's, too, so the raid keeps this size.
		if not placed then
			local r = Reckon(sampling, Pets(sampling))
			placed = r.room ~= nil and (r.width < width or r.height < height)
			if placed then
				-- "auto" follows the room's shape, and a placed raid has no room. Save the shape that was dragged.
				if T.db.raid.shape == "auto" then T.db.raid.shape = r.rows and "rows" or "columns" end
				HUD.Act.Remember(box)
			end
		end
	end
	R.Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
	-- A placed box keeps the edges the handle didn't move. One at its home stays there at its new size.
	if placed then s.hold(true) else HUD.Apply(box) end
end

-- The raid box's controls on the Edit Mode panel: cell width and height, each applied on slider release, and
-- the arrangements.
function Panel(panel, Put, group, width)
	local own = panel.raidCells
	if not own then
		own = {}
		local function Knob(label, index, desc)
			local pending
			return group:Slider(panel, label, RAID.least[index], RAID.most[index], 1,
				function()
					if pending then return pending end
					if held and held.width then return index == 1 and held.width or held.height end
					return (select(index, R.Cell()))
				end,
				function(v) pending = v end,
				{ width = width, desc = desc,
					settle = function(v)
						pending = nil
						local w, h = R.Cell()
						if v == (index == 1 and w or h) then return end
						if index == 1 then w = v else h = v end
						R.SetCell(w, h)
					end })
		end
		own.width = Knob("Cell width", 1, "The widest each raid member's frame gets.")
		own.height = Knob("Cell height", 2, "The tallest each raid member's frame gets.")
		own.pick = UI.Button(panel, "Arrangements", width, function() R.Pick() end)
		local sizes = {}
		for _, size in ipairs(R.SIZES) do sizes[#sizes + 1] = { value = size, text = size .. " players" } end
		own.sample = group:Dropdown(panel, "Sample raid", sizes, function() return R.SampleSize() end, function(v) R.SampleSize(v) end,
			{ width = width, desc = "How many sample players fill the raid while you arrange it. They leave when you close Edit Mode." })
		panel.raidCells = own
	end
	Put(own.width, 38)
	Put(own.height, 38)
	Put(own.sample, 44)
	Put(own.pick, 28)
end

-- Settings of ours that go together, by your raid job: order, health text, whose power shows, health color, and cell
-- size (nil: as the game's layout plans it).
R.ARRANGEMENTS = {
	{ key = "healer", under = "Healing", title = "Healer's", line = "Groups stay together. Roomy cells say what each one is missing.",
		order = "group", text = "missing", power = "auto", fill = "class", size = { 92, 46 } },
	{ key = "dark", under = "Healing", title = "Lit when hurt", line = "Full health stays dark. What's missing lights up in class color.",
		order = "group", text = "missing", power = "auto", fill = "dark", size = { 92, 46 } },
	{ key = "tank", under = "Tanking", title = "Tank's", line = "Tanks first, then healers with their mana, then everyone else.",
		order = "role", text = "none", power = "auto", fill = "class" },
	{ key = "compact", under = "Damage", title = "Compact", line = "Small cells with no numbers. Who's alive, and where.",
		order = "group", text = "none", power = "none", fill = "class", size = { 64, 30 } },
}

local function ArrangedSize(a)
	if a.size then return Within(a.size[1], a.size[2]) end
	return Planned(GamePlan())
end

-- The arrangement in use (its key), or nil when your settings are your own.
function R.Arranged()
	local db = T.db
	local width, height, own = R.Cell()
	-- Not your own size: compare the plan's, however small its room made the cells.
	if not own then width, height = Planned(GamePlan()) end
	for _, a in ipairs(R.ARRANGEMENTS) do
		local w, h = ArrangedSize(a)
		if db.raid.order == a.order and db.cell.text == a.text and db.cell.power == a.power and db.cell.fill == a.fill
			and width == w and height == h then
			return a.key, a
		end
	end
	return nil
end

-- Applies one. Each part goes through Shy.Settings.Change so the Settings room shows what it picked.
function R.Arrange(key)
	for _, a in ipairs(R.ARRANGEMENTS) do
		if a.key == key then
			local w, h = ArrangedSize(a)
			Shy.Settings.Batch(function()
				local Change = Shy.Settings.Change
				Change("Frames", "raid.order", a.order)
				Change("Frames", "cell.text", a.text)
				Change("Frames", "cell.power", a.power)
				Change("Frames", "cell.fill", a.fill)
				Change("Frames", "raid.width", w)
				Change("Frames", "raid.height", h)
			end)
			Shy.Settings.Refresh()
			return true
		end
	end
	return false
end

-- The arrangements as cards, grouped by raid job. Each draws a small raid as it would look, with its name and a line.
-- A click applies it. The one in use gets your color round it and says so. Drawn once, as blocks.
local CARD = { width = 176, pad = 8, gap = 10, picture = 74, title = 14, line = 26, caption = 20, members = 20, seam = 1,
	dark = Plate.DARK, missing = 0.28, power = Theme.POWER[0] }

local function Picture(card, a)
	local list = R.Roster(CARD.members, a.order)
	local w, h = ArrangedSize(a)
	local across, down = RAID.group, CARD.members / RAID.group
	local room = CARD.width - 2 * CARD.pad
	local k = min((room - (across - 1) * CARD.seam) / (across * w), (CARD.picture - (down - 1) * CARD.seam) / (down * h))
	local cw, ch = floor(w * k), max(3, floor(h * k))
	local left = CARD.pad + (room - (across * cw + (across - 1) * CARD.seam)) / 2
	for i, s in ipairs(list) do
		local x = left + ((i - 1) % across) * (cw + CARD.seam)
		local y = CARD.pad + floor((i - 1) / across) * (ch + CARD.seam)
		local color = Shy.ClassColor(s.class)
		local healer = a.power == "auto" and s.role == "HEALER"
		local line = (a.power ~= "none" and healer and ch >= 6) and 1 or 0
		local share = s.hp / s.max
		local back = card:CreateTexture(nil, "ARTWORK")
		back:SetPoint("TOPLEFT", x, -y)
		back:SetSize(cw, ch - line)
		local fill = card:CreateTexture(nil, "ARTWORK", nil, 1)
		fill:SetPoint("TOPLEFT", x, -y)
		fill:SetSize(max(0.01, cw * share), ch - line)
		if a.fill == "dark" then
			back:SetColorTexture(color.r, color.g, color.b, 1)
			fill:SetColorTexture(CARD.dark[1], CARD.dark[2], CARD.dark[3], 1)
		else
			back:SetColorTexture(color.r * CARD.missing, color.g * CARD.missing, color.b * CARD.missing, 1)
			fill:SetColorTexture(color.r, color.g, color.b, 1)
		end
		fill:SetShown(share > 0)
		if line > 0 then
			local power = card:CreateTexture(nil, "ARTWORK")
			power:SetPoint("TOPLEFT", x, -(y + ch - line))
			power:SetSize(cw * s.power / s.powerMax, line)
			UI.Paint(power, CARD.power, 1)
		end
		if a.text ~= "none" and share > 0 and share < 1 and cw >= 12 then
			local number = card:CreateTexture(nil, "ARTWORK", nil, 2)
			number:SetPoint("TOPRIGHT", card, "TOPLEFT", x + cw - 2, -(y + 2))
			number:SetSize(5, 1)
			number:SetColorTexture(1, 1, 1, 0.8)
		end
	end
end

function R.Picker(parent)
	local f = CreateFrame("Frame", nil, parent)
	f.cards = {}
	local y, x, under = 0, 0, nil
	local tall = CARD.pad + CARD.picture + 6 + CARD.title + CARD.line + CARD.pad
	for _, a in ipairs(R.ARRANGEMENTS) do
		if a.under ~= under then
			if under then y = y + tall + CARD.gap end
			under, x = a.under, 0
			local caption = UI.Text(f, a.under, UI.TYPE.body, true, UI.colors.dim)
			caption:SetPoint("TOPLEFT", 0, -y)
			y = y + CARD.caption
		end
		local card = CreateFrame("Button", nil, f)
		card:SetSize(CARD.width, tall)
		card:SetPoint("TOPLEFT", x, -y)
		UI.Panel(card, { brackets = false, line = false, mini = true })
		Picture(card, a)
		card.title = UI.Text(card, a.title, UI.TYPE.label, true)
		card.title:SetPoint("TOPLEFT", CARD.pad, -(CARD.pad + CARD.picture + 6))
		card.used = UI.Text(card, "In use", UI.TYPE.note, false)
		card.used:SetPoint("TOPRIGHT", -CARD.pad, -(CARD.pad + CARD.picture + 7))
		card.used:SetTextColor(Theme.Accent())
		local line = UI.Text(card, a.line, UI.TYPE.note, false, UI.colors.dim)
		line:SetPoint("TOPLEFT", CARD.pad, -(CARD.pad + CARD.picture + 6 + CARD.title + 2))
		line:SetSize(CARD.width - 2 * CARD.pad, CARD.line)
		line:SetJustifyH("LEFT")
		line:SetJustifyV("TOP")
		line:SetWordWrap(true)
		card.key = a.key
		card:SetScript("OnClick", function()
			R.Arrange(a.key)
			f:Refresh()
		end)
		f.cards[#f.cards + 1] = card
		x = x + CARD.width + CARD.gap
		f.width = max(f.width or 0, x - CARD.gap)
	end
	f.height = y + tall
	f:SetSize(f.width, f.height)
	function f:Refresh()
		local now = R.Arranged()
		for _, card in ipairs(self.cards) do
			local on = card.key == now
			card.used:SetShown(on)
			if on then card.used:SetTextColor(Theme.Accent()) end
			UI.SetBorder(card, on and UI.colors.hot or UI.colors.border)
		end
	end
	f:Refresh()
	return f
end

-- The cards in a separate window. While you're in no raid the test raid shows behind it, so your pick shows on the
-- real frames.
local win, picking, testedBefore = nil, false, 0
function R.Pick()
	if not R.On() then
		T:Print("you're using the game's raid frames. Pick Ours under Raid in the settings first.")
		return
	end
	if not win then
		local top = UI.HEAD.window.line + UI.LINE
		local pad = 14
		local picker = R.Picker(UIParent)
		local width, height = picker.width + 2 * pad, top + pad + picker.height + pad
		win = UI.Window({
			id = "shyframes.raid", name = "ShyFramesRaidWindow", title = "Raid arrangements",
			width = width, height = height,
			point = { "CENTER", "CENTER", 0, 80 },
			shown = function() return picking end,
			grip = { flow = function() end, min = { width, height } },
			strata = "HIGH",
			onClose = function()
				picking = false
				if testing > 0 and testedBefore == 0 then R.Test(0) end
			end,
			head = { size = "window", icon = T.mark, title = "Raid arrangements" },
		})
		win.picker = picker
		picker:SetParent(UI.Body(win))
		picker:SetPoint("TOPLEFT", pad, -(top + pad))
		HUD.Made(win, width, height)
	end
	picking = true
	testedBefore = testing
	if testing == 0 and not IsInRaid() then R.Test(CARD.members) end
	HUD.Update(win)
	win:Raise()
	win.picker:Refresh()
end

function R.Start()
	started = true
	local events = CreateFrame("Frame")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	-- The screen is arranged, or no longer. The test raid and the box's handles come and go with it.
	Shy:On("SHY_HUD_LAYOUT", function()
		ns.AfterCombat("raid-house", House)
		R.Reseat()
		local grip = box and HUD.Grip and HUD.Grip(box)
		if grip then grip:Follow() end
	end)
	-- Edit Mode is closing. The raid leaves its box while the box still exists, before anything is put away.
	Shy:On("SHY_HUD_CLOSING", function() ns.AfterCombat("raid-house", House) end)
	local function Replan()
		if holder and R.On() then R.Apply() end
	end
	-- The console fires this on every change it makes. A raid that would sit the same is left alone. In combat the
	-- change waits for combat to end.
	Shy:On("SHY_CONSOLE", function()
		if not (holder and R.On()) then return end
		if not InCombatLockdown() and not owed and fitted.kept then
			local size = R.SampleWanted()
			if size == sampling and StandsAsFitted(Reckon(size, Pets(size))) then return end
		end
		R.Apply()
	end)
	events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	events:RegisterEvent("UI_SCALE_CHANGED")
	events:RegisterEvent("DISPLAY_SIZE_CHANGED")
	local again = Shy.Clocked("frames: the raid's place", Replan)
	local reseat = Shy.Clocked("frames: who is in your raid", R.Reseat)
	events:SetScript("OnEvent", function(_, event)
		if event == "GROUP_ROSTER_UPDATE" then return reseat() end
		-- Wait a frame for the game to lay out its frames.
		if holder and R.On() then C_Timer.After(0, again) end
	end)
	-- The box was dropped somewhere else (by its foot, low on the screen), or placed again with its size forgotten. Its
	-- cells take their kept size, filled from the edge it sits by.
	Shy:On("SHY_HUD_MOVED", function(moved)
		if moved == box and box then R.Apply() end
	end)
	hooksecurefunc(HUD, "Apply", function(applied)
		if applied ~= box or not box or held then return end
		local width, height, own = R.Cell()
		if (own and (width .. " " .. height) or false) ~= worn then R.Apply() end
	end)
end

T:Command("raid", "show a sample raid of 5, 10, 20, 25 or 40, to set the raid frames up without one", function(rest)
	if not R.On() then
		T:Print("you're using the game's raid frames. Pick Ours under Raid in the settings first.")
		return
	end
	local size = tonumber((rest or ""):match("%d+"))
	if not size then size = testing > 0 and 0 or ALL end
	if R.Test(size) > 0 then
		T:Print(("the test raid is on: %d sample members. /shy frames raid again turns it off."):format(testing))
	else
		T:Print("the test raid is off.")
	end
end)
