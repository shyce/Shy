-- The raid: every member a cell, forty at most, and their pets if you ask. Off until picked (T.db.raid.on): the
-- game's own raid frames stay as they are until then, and come back when it is switched off (Blizzard.lua).
--
-- The cells are the game's to hand out. Each is a button made by one of the game's group headers, which gives it
-- a member, moves it and shows it in a fight, where nothing of ours may. By group there is a header a group, so
-- each group keeps a line of its own; by role or class one header holds everyone and lays the lines itself. All a
-- header's buttons are made at once, out of a fight, so none is ever made in one. We follow who a button holds
-- (its `unit`) and draw them with the plate every frame wears (Plate.lua, the "raid" layout).
--
-- The headers hang in one holder, and the holder alone is shown and hidden by the game's rule: a header told
-- anything reads the whole raid again, and a rule on the header itself would tell it five times a second.
--
-- It stands where the game's raid frames stood and at their size, read from the game's layout in use. In a console
-- layout it has a room (Dock:GroupRoom) and never leaves it: as the raid grows its cells get smaller, down to the
-- least that reads. Its box hangs from its top (Shy.HUD's `hang`), or stands on its foot where its room is a roof:
-- a group that joins makes it longer, and one that joins in a fight stands on past its end until the fight is over.
-- Every corner and side makes the cells wider or taller, taken as the handle is let go; the size is kept with the
-- box's place (`w`, `h`, `cell`), as the party's is.
--
-- The test raid: sample members in the cells, at any size a raid comes in, with what a fight brings on some of
-- them. On while the screen is being arranged and while asked for, never kept, and put away by the game itself in a
-- fight. It stands only while you are in no raid.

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
local GAME = { w = 72, h = 36 }   -- the game's raid frame at its sliders' least: its layout's settings count from it
local HOME = { "TOPLEFT", "TOPLEFT", 30, -150 }   -- where it hangs while the game's layout can't be read
local ALL = RAID.group * RAID.groups
local PETS = 20                   -- the most pets shown
local ROLES = "TANK,HEALER,DAMAGER,NONE"
local CLASSES = "WARRIOR,ROGUE,HUNTER,MAGE,WARLOCK,DRUID,SHAMAN,PALADIN,PRIEST"
-- When the game shows the holder: while you're in a raid; with the test raid, out of a fight.
local RULE = { raid = "[group:raid] show; hide", sample = "[combat] hide; show" }
local NO_HANDLES, NONE = {}, {}

local started = false
local box, holder                 -- the HUD box, and what the headers hang in
local groups, flow, pets = {}, nil, nil
local cellOf = {}                 -- a button -> its cell
local testing = 0                 -- the test raid's size asked for; 0: none
local sampling = 0                -- the size it stands at now, as the frames were last laid
local worn                        -- the cells' own size the box was last laid with ("w h"), or false
local held                        -- a handle's drag (Reshape)
local housed = false              -- the raid stands in its box (House)
local gone = false                -- away by its "when it shows" rule: hidden outright
local driven = false              -- the holder follows the game's rule (the raid is ours and laid)
local fitting, scaled = false, 1  -- we are placing the box ourselves; its scale when last laid
local homed = {}                  -- the home the box was last given: its four parts
local owed = false                -- the cells wait for the UI to be in sight

function R.On()
	return T.db.raid.on == "ours"
end

---------------------------------------------------------------------------
-- The test raid's members
---------------------------------------------------------------------------

-- Forty, group by group, so any size's first groups read as a raid: a tank and a healer early, most hurt a little,
-- and on some what a fight brings. { name, class ("H": your side's own healing class), role, health, the rest }:
--   threat, far, dead, ghost, offline, away, rez, leads, mark    as a member's
--   shield, heal (on its way from others), mine (from you), hots    shares of their health
--   mana    the share of their mana left
--   seats, harm, cure    ShyBuffs' marks: your heals' seats lit (the share of each one's time left), a debuff's
--                        kind, whether you could remove it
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

local members = {}   -- made once each: whoever shows one may keep what it made for it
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

-- The first `size` of them, in the order the raid stands in: as they come by group, else by role or class as the
-- game's header sorts a raid (ties as they come). `pets`: their pets. Made once a size and order.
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

-- The size the test raid should stand at now: the one asked for, or while the screen is being arranged the one
-- picked there (R.SampleSize; twenty until one is). 0: none (the raid isn't ours, or you're in a raid).
local arranged
local SAMPLE = 20                 -- a raid as most are: four groups, enough to see how the groups are laid
function R.SampleWanted()
	if not R.On() or IsInRaid() then return 0 end
	if testing > 0 then return testing end
	return HUD.Sampling(box) and (arranged or SAMPLE) or 0
end

-- The size the sample raid stands at while the screen is arranged (one of R.SIZES; nil: twenty). Kept for the
-- session only. Returns the size it stands at there.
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
		local plate = rawget(cell, "plate")   -- (one still to be built takes its sample as it is)
		if plate then plate:Sample(s) end
	end
end

---------------------------------------------------------------------------
-- Where it stands and how big its cells are
---------------------------------------------------------------------------

-- The game's raid frames as its layout in use has them: a frame's size, whether each group is a row, and where
-- they hang from (`anchor`: nil where the layout can't be read).
-- (One table, filled again at every asking: read it before the next.)
local gamePlan = {}
local function GamePlan()
	local plan = gamePlan
	plan.w, plan.h, plan.rows, plan.anchor = RAID.cell[1] + RAID.seam, RAID.cell[2] + RAID.seam, true, nil
	local layout = P.GameLayout()
	local index = Enum.EditModeUnitFrameSystemIndices and Enum.EditModeUnitFrameSystemIndices.Raid
	if not (layout and index) then return plan end
	local info
	for _, system in ipairs(layout.systems or NONE) do
		if system.system == Enum.EditModeSystem.UnitFrame and system.systemIndex == index then info = system end
	end
	if not info then return plan end
	local S, D = Enum.EditModeUnitFrameSetting, Enum.RaidGroupDisplayType
	plan.w, plan.h, plan.rows, plan.anchor = GAME.w, GAME.h, false, info.anchorInfo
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

-- Where the box hangs from: the top of the game's raid frames, all eight groups of them. Planned in the screen's
-- middle (a healer's layout stands the raid under your character), it keeps to the middle however many groups
-- there are; anywhere else it starts at the plan's left, as the game's own fills up.
local function Home(plan, room)
	-- (In a room of the console's: from its top, or on its foot; by the side it is on, or in the middle.)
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

-- A cell's width and height within what one may be, in whole units.
local function Within(width, height)
	return floor(max(RAID.least[1], min(RAID.most[1], width)) + 0.5), floor(max(RAID.least[2], min(RAID.most[2], height)) + 0.5)
end

-- A cell as the game's layout plans it: its raid frame, less the seam ours keep, so five stand in the room of five.
local function Planned(plan)
	return Within(plan.w - RAID.seam, plan.h - RAID.seam)
end

function R.Planned()
	return Planned(GamePlan())
end

-- A cell's size now: the one you gave them, else the one they were last laid at (the plan's, or smaller where
-- the raid outgrew its room). Third: whether it is your own.
local laid = {}
function R.Cell()
	local kept = Kept()
	if kept and kept.w and kept.h and kept.cell == "raid" then return kept.w, kept.h, true end
	if laid.w and R.On() then return laid.w, laid.h, false end
	local width, height = Planned(GamePlan())
	return width, height, false
end

-- The raid's room in the console's layout in use (Dock:GroupRoom): { left, bottom, right, top } from the screen's
-- middle and its foot, `rows` (each group a row there), `foot` (it stands on its foot). nil with no console, or
-- once you moved the box: the game's layout has its place then, and its frames' size.
local function Room()
	if box and HUD.IsPlaced(box) then return nil end
	local room = Shy.Console.GroupRoom()
	if room and room[3] - room[1] > 0 and room[4] - room[2] > 0 then return room end
	return nil
end

-- How many of the raid stand in each group, and in all: the test raid's `size`, else the raid's own. A raid the
-- game won't tell of counts as full.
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

-- What the frames were laid by that a roster can change: whether you're in a raid, the test raid's size, and how
-- many stand in each group and in all. -> whether they stand as Fit last laid them (`seats`); `keep`: kept now as it
-- lays them. (The roster asks at every change: compared in place, nothing made.)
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

-- How many cells stand across and down: by group each one that holds someone is a line of its own; by role or
-- class everyone stands in lines of T.db.raid.line.
local function Span(rows, each, all)
	if T.db.raid.order == "group" then
		local filled = 0
		for g = 1, RAID.groups do
			if each[g] > 0 then filled = filled + 1 end
		end
		filled = max(1, filled)
		if rows then return RAID.group, filled end
		return filled, RAID.group
	end
	local line = max(2, min(10, floor(T.db.raid.line + 0.5)))
	local count = max(1, all)
	local long, lines = min(count, line), ceil(count / line)
	if rows then return long, lines end
	return lines, long
end

-- The biggest cell that lets so many across and down (and `lines` of pets) stand in a room `wide` by `tall`.
local function Roomed(wide, tall, across, down, lines)
	local seam = RAID.seam
	return floor((wide + seam) / across - seam), floor((tall + seam) / (down + (lines or 0) * RAID.pet) - seam)
end

-- Whether forty stand in `room` that way in cells that read.
local function Fits(room, rows)
	local across, down = Span(rows, Count(ALL))
	local width, height = Roomed(room[3] - room[1], room[4] - room[2], across, down)
	return width >= RAID.least[1] and height >= RAID.least[2]
end

-- Whether each group is a row (T.db.raid.shape). "auto": as the layout has its group; in a room forty can't stand
-- in that way and can the other, the other.
local function Rows(plan, room)
	local shape = T.db.raid.shape
	if shape == "rows" then return true end
	if shape == "columns" then return false end
	if not room then return plan.rows end
	local rows = room.rows ~= false
	if not Fits(room, rows) and Fits(room, not rows) then return not rows end
	return rows
end

-- How a raid of `size` stands (the test raid's; 0: the raid as it is) with `petCount` pets under it: what Fit lays.
--   plan, room     the game's layout, the console's room
--   rows           each group a row
--   each, all      how many in each group, and in all (Count's own table: read it before the next Count)
--   across, down   cells across and down;  lines: lines of pets
--   width, height  a cell;  own: the size is yours
--   home           where the box hangs from
local reckoned = {}
-- Where a raid reckoned so stands at its home: left, bottom, right, top from the screen's middle and its foot.
local function Extent(r)
	local s, seam = box and box:GetScale() or 1, RAID.seam
	local W, H = (r.across * (r.width + seam) - seam) * s, (r.down * (r.height + seam) - seam) * s
	local point, x, y = r.home[1], r.home[3], r.home[4]
	-- (Hung from another point of the screen than its foot's middle, as the home it keeps while the game's layout
	-- can't be read: from the middle and the foot all the same.)
	if r.home[2] ~= "BOTTOM" then
		local UW, UH = UIParent:GetWidth(), UIParent:GetHeight()
		local ax, ay = P.Spot(0, 0, UW, UH, r.home[2])
		x, y = ax - UW / 2 + x, ay + y
	end
	local left = point:find("LEFT") and x or point:find("RIGHT") and x - W or x - W / 2
	local bottom = point:find("^BOTTOM") and y or y - H
	return left, bottom, left + W, bottom + H
end

-- Out of a console's room (where the game's layout has it, or our own corner), a raid that would reach into your
-- character's room (ShyDock's Dock:Character) is made narrower, its cells never under their least.
local function OutOfYou(r)
	local zl, zb, zr, zt = Shy.Console.Character()
	if not zl then return end
	local half = UIParent:GetWidth() / 2
	zl, zr = zl - half, zr - half
	local l, b, rr, t = Extent(r)
	if rr <= zl or l >= zr or b >= zt or t <= zb then return end
	local s, seam = box and box:GetScale() or 1, RAID.seam
	-- (From its left end to the room's, a seam short; or from the room's right end to its right, the mirror.)
	local span = (l < zl) and (zl - seam - l) or (rr - zr - seam)
	local w = (span / s + seam) / r.across - seam
	r.width = Within(min(r.width, w), r.height)
	r.home = Home(r.plan, nil)
end

local function Reckon(size, petCount)
	local r = reckoned
	local plan = GamePlan()
	local room = Room()
	r.plan, r.room = plan, room
	r.rows = Rows(plan, room)
	r.each, r.all = Count(size)
	r.across, r.down = Span(r.rows, r.each, r.all)
	r.lines = petCount and max(1, ceil(petCount / r.across)) or 0
	local kept = Kept()
	r.own = (kept and kept.w and kept.h and kept.cell == "raid") and true or false
	if r.own then
		r.width, r.height = kept.w, kept.h
	else
		r.width, r.height = Planned(plan)
		if room then
			local s = box and box:GetScale() or 1
			local w, h = Roomed((room[3] - room[1]) / s, (room[4] - room[2]) / s, r.across, r.down, r.lines)
			r.width, r.height = Within(min(r.width, w), min(r.height, h))
		end
	end
	r.home = Home(plan, room)
	if not (room or r.own) then OutOfYou(r) end
	return r
end

-- Where a raid of `size` stands at its home, its pets aside: left, bottom, right, top from the screen's middle and
-- its foot, then a cell's width and height. For whoever plans the screen round it.
function R.Stand(size)
	local r = Reckon(size or 0)
	local s = box and box:GetScale() or 1
	local l, b, rr, t = Extent(r)
	return l, b, rr, t, r.width * s, r.height * s
end

---------------------------------------------------------------------------
-- The cells
---------------------------------------------------------------------------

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

-- The game gave the cell someone else, or nobody. It tells every cell at every change of the raid: one that keeps
-- who it had does nothing. (A cell still to be built takes who it holds as it is.)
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

-- A cell's plate is built as the frames' are (Frames.lua): when first asked for (it shows: someone is in it), else
-- in its turn after it is made. A fight's start builds what is left.
local function Grow(cell)
	local plate = rawget(cell, "plate")
	if plate then return plate end
	plate = Plate.Create(cell.button, cell.pet and "raidpet" or "raid")
	rawset(cell, "plate", plate)
	if cell.unit then plate:SetUnit(cell.unit) end
	if cell.fw and plate:ArrangeSeen() then plate:Update() end   -- (sized before it was built)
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
	if housed then button:EnableMouse(false) end   -- (made while the screen is arranged: House)
	-- (The game gave it someone as it made it.)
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

-- A header's cells, all it will ever hold: in sight once with that many seats and nobody to seat, it makes a button
-- for each. (It reads nothing out of sight, so the holder shows for it.) Out of a fight only.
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

-- A header's cells that size, drawn again for it.
local function Size(header, width, height, stamp)
	if header.w == width and header.h == height and header.stamp == stamp and header.sized == #header.cells then return end
	header.w, header.h, header.stamp, header.sized = width, height, stamp, #header.cells
	for _, cell in ipairs(header.cells) do
		cell.fw, cell.fh = width, height
		cell.button:SetSize(width, height)
		-- (A cell out of sight is laid as it shows; one still to be built, as it is.)
		local plate = rawget(cell, "plate")
		if plate and plate:ArrangeSeen() then plate:Update() end
	end
end

-- A header laid as told and standing in the holder. Told while hidden: it reads the raid once, as it shows.
-- (It places its buttons again but never lets go of how one hung before: we do, for another shape.)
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

-- The game's rule for the holder, as things stand: away by its "when it shows" rule, it is hidden outright, so a
-- click where the raid stood reaches the world.
local function Drive()
	RegisterStateDriver(holder, "visibility", gone and "hide" or (sampling > 0 and RULE.sample or RULE.raid))
end

-- The holder in its box while the screen is arranged, so the raid is one frame and a picked piece is lifted whole;
-- on the screen itself in play, for a box of secure buttons is hidden in a fight. A new parent gives it its layer
-- and level. Out of a fight only (a fight closes Edit Mode before it locks anything).
local function House(on)
	if on == nil then on = HUD.IsUnlocked() and true or false end
	if not holder or housed == on then return end
	housed = on
	local parent = on and box or UIParent
	holder:SetParent(parent)
	if not on then holder:SetFrameStrata(F.STRATA) end
	holder:SetFrameLevel(parent:GetFrameLevel() + 1)
	holder:SetScale(on and 1 or scaled)   -- (in its box it wears the box's scale already)
	-- (In its box a cell is a picture of itself: a press there is Edit Mode's, to pick the raid and move it.)
	for i = 1, #R.cells do R.cells[i].button:EnableMouse(not on) end
end

-- The raid out of its box, whatever Edit Mode says: a fight is beginning (ShyFrames.lua). Out of combat only.
function R.Out()
	if housed then House(false) end
end

-- In or out as Edit Mode says: a fight is over (ShyFrames.lua).
function R.House()
	House()
end

-- The box and the holder, the first time the raid is ours.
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
		-- (A click on a cell is a target taken: the raid rises only when carried.)
		layer = { raiseOnPress = false },
		width = RAID.group * width, height = height,
		point = home,
		shown = function() return R.On() and (IsInRaid() or sampling > 0) end,
		away = function() return not R.On() end,
		-- (Its own setting, under Raid: the game's raid frames, or these.)
		switch = {
			get = R.On,
			set = function(on) Shy.Settings.Change("Frames", "raid.on", on and "ours" or "game") end,
		},
		-- The test raid stands while the screen is being arranged.
		sample = function() R.Reseat() end,
		-- When it shows (Shy.Visible): the holder is faded, and hidden while it is all the way gone. Never asked
		-- in a fight.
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
		-- Held by every corner and side while the screen is being arranged, and only then: in play its cells are
		-- clicked right to their edges.
		grip = {
			shape = function(...) return Reshape(...) end, corners = "slim",
			points = function() return not HUD.IsUnlocked() and NO_HANDLES or nil end,
			tip = "Drag to make the raid's frames wider or taller.",
		},
	})
	box.panel = function(...) return Panel(...) end
	local immersion = Shy.Immersion
	if immersion and immersion.Watch then immersion.Watch("group", box) end
	-- Layout mode sizes a box by its scale: the cells follow. (Not our own placing of it.)
	hooksecurefunc(box, "SetScale", function()
		if not fitting and box:GetScale() ~= scaled then R.Apply() end
	end)
	-- The UI was hidden when the cells were to be made: made as it comes back.
	local eye = CreateFrame("Frame", nil, UIParent)
	eye:SetScript("OnShow", function()
		if not owed then return end
		owed = false
		R.Apply()
	end)
end

-- The block's cells across and down, as the frames were last laid.
local block = { across = RAID.group, down = 1 }
-- The headers that hold someone, as Fit laid them: a step that only sizes the cells goes by them (Flow).
local standing = {}

-- How many pets stand under the raid as it is now (`size`: the test raid's), or nil with no pets shown.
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

-- What Fit last laid the raid by, of what the console can change (Reckon): the cells' size, how they stand, the
-- box's home and scale. A raid reckoned the same as that stands as it is (R.Replan).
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

-- (Fit's own tables, filled again each time: how a header lays its cells, where each group stands, the pets' line.)
local along, slot, petsAlong = {}, {}, {}
local PREFIX = {}
for g = 1, RAID.groups do PREFIX[g] = "g" .. g .. "-" end

-- Everything laid out: which headers stand, where, their cells' size, the box round them. Out of a fight only.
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
	-- (A header makes and seats its buttons only in sight: with the UI hidden, all of it waits.)
	if not UIParent:IsVisible() then
		owed = true
		return
	end
	sampling = R.SampleWanted()
	local petCount = Pets(sampling)
	local r = Reckon(sampling, petCount)
	local width, height, rows, each = r.width, r.height, r.rows, r.each
	local across, down = r.across, r.down
	worn = r.own and (width .. " " .. height) or false
	laid.w, laid.h = width, height
	L.RaidCell(width, height)
	local stamp = L.LAYOUTS.raid.stamp
	local seam, order = RAID.seam, T.db.raid.order
	-- Its home first: standing by its foot, it fills from its foot.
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
		-- The groups with someone in them first, in their order; the empty ones on past the end.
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
		local line = max(2, min(10, floor(T.db.raid.line + 0.5)))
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
	if T.db.raid.pets then
		if not pets then pets = Header("ShyFramesRaidPets", true) end
		Make(pets, PETS, "p", true)
		local tall = L.LAYOUTS.raidpet.height
		Size(pets, width, tall, stamp)
		local count = petCount
		-- (In lines as wide as the raid, under it: over it where it stands by its foot.)
		local a = petsAlong
		a.point, a.xOffset, a.yOffset, a.unitsPerColumn, a.maxColumns = "LEFT", seam, 0, across, max(1, floor(PETS / across))
		a.columnAnchorPoint, a.columnSpacing, a.startingIndex = V, seam, sampling > 0 and 1 - count or 1
		Lay(pets, a, corner, 0, sign * (H + seam))
		pets.pets = true
		standing[#standing + 1] = pets
		laid.petLines = max(1, ceil(count / across))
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
	-- ShyBuffs marks the cells that stand now.
	Shy:Fire("SHY_FRAMES_FIT", "raid")
end

-- Every setting taken. After the fight, in one.
-- (Ours or the game's, wherever that was picked: the piece is told, so Edit Mode has it up or down.)
local switched, later
function R.Apply()
	if not started then return end
	local on = R.On()
	if box and switched ~= nil and switched ~= on then HUD.Switched(box) end
	switched = on
	-- (Ours with no raid to show: made in its turn after the first screen's frames, not with them. A raid formed or
	-- Edit Mode opened before that makes it at once.)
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

-- Someone came or went, or the test raid was asked for: laid out again if who stands where changed.
function R.Reseat()
	if not started or not R.On() then return end
	if not holder or not Seating() then R.Apply() end
end

-- Every cell that stands drawn again: now where it is in sight, else as it shows (forty cells laid for nobody to see
-- is most of a look's change). Only our own regions are told anything: safe at any time.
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

---------------------------------------------------------------------------
-- The test raid
---------------------------------------------------------------------------

-- The test raid at `size` (one of R.SIZES; 0 or nil: off). Returns the size it is asked for at now.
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

---------------------------------------------------------------------------
-- The cells' size, yours to give
---------------------------------------------------------------------------

-- A size for the raid's cells kept. The size the plan gives is kept as no size of your own, so another layout's plan
-- is followed again.
local function Keep(width, height)
	local kept = HUD.Act.Keep(box)
	local pw, ph = Planned(GamePlan())
	if width == pw and height == ph then
		kept.w, kept.h, kept.cell = nil, nil, nil
	else
		kept.w, kept.h, kept.cell = width, height, "raid"
	end
end

-- The raid's cells are that wide and tall from now on: the raid is laid again by them (after the fight, in one).
function R.SetCell(width, height)
	width, height = Within(width, height)
	if not box then Build() end
	Keep(width, height)
	R.Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- The block of cells at that size, in the box's own units.
local function Block(width, height)
	local seam = RAID.seam
	return block.across * width + (block.across - 1) * seam, block.down * height + (block.down - 1) * seam
end

-- Before a handle sizes the cells: which cells are in sight, and how many cells across and down the game made each
-- header for (from the size it gave it), so a step can size it as the game would. Read once, as the handle is taken.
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

-- The cells that wide and tall and nothing else another: each cell in sight sized and its plate told its frame's
-- new size (Plate:Flow), each header as large as the game would make it and where Fit would stand it, the holder
-- and the box round them. The game's headers hang each cell from the one before it, so the cells keep their places
-- untold. A cell and a header are told only what is another. Out of combat only.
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

-- A handle of the box dragged (Shy.HUD.Grip's shape): the box so much wider and taller, shared out among the cells
-- across it and down it. The cells follow the mouse, a whole unit at a time: a step sizes them and what holds them
-- and nothing more (Flow). As the handle is let go the size is kept and the raid laid whole, once. No drag begins
-- in a fight, and a fight ends one with nothing kept.
function Reshape(wider, taller, phase, point)
	if phase == "start" then
		held = nil
		if InCombatLockdown() then return end
		local width, height = R.Cell()
		held = { w = width, h = height, hold = HUD.Hold(box, point), placed = HUD.IsPlaced(box) }
		Measure(width, height)
	end
	local s = held
	if not s then return end
	local width, height = Within(s.w + (wider or 0) / block.across, s.h + (taller or 0) / block.down)
	local free = not InCombatLockdown()
	if free and ((s.width or s.w) ~= width or (s.height or s.h) ~= height) then
		s.width, s.height = width, height   -- (the panel's Width and Height read them as the handle goes)
		Flow(width, height)
		s.hold()
	end
	if phase ~= "stop" then return end
	held = nil
	if not (free and s.width) then return end   -- (it never moved, or a fight took it)
	if width ~= s.w or height ~= s.h then Keep(width, height) end
	R.Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
	-- A box you placed keeps the edges the handle never moved; one at its home stands there at its new size.
	if s.placed then s.hold(true) else HUD.Apply(box) end
end

-- The box's own controls on the layout editor's panel: its cells' width and height, each taken as its knob is let
-- go, and the ready-made arrangements.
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
		own.width = Knob("Cell width", 1, "How wide each raid member's frame is.")
		own.height = Knob("Cell height", 2, "How tall each raid member's frame is.")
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

---------------------------------------------------------------------------
-- Ready-made arrangements
---------------------------------------------------------------------------

-- Each is settings of ours picked to go together, by what you do in a raid: the order, what a cell's health says,
-- whose power shows, the health's color, and a cell's size (nil: as the game's layout plans it).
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

-- The arrangement in use (its key), or nil while what you have is your own.
function R.Arranged()
	local db = T.db
	local width, height, own = R.Cell()
	-- (Not your own: the plan's, however small its room made them.)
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

-- Puts one on: each part through the settings' own list, so the Settings room holds what it picked.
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

-- The arrangements as cards, under what you do in a raid: each a small raid drawn as it would stand, its name and
-- a line. A click puts it on; the one in use wears your color round it and says so. Drawn once, as blocks.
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
		local color = C_ClassColor.GetClassColor(s.class)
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
		-- (A number where one would stand: a hurt member's, at the cell's right.)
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

-- The cards in a window of their own, with the test raid up behind it while you're in no raid: what you pick
-- shows on the real frames.
local win, picking, testedBefore = nil, false, 0
function R.Pick()
	if not R.On() then
		T:Print("the raid frames are the game's own. Pick Ours under Raid in the settings first.")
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

---------------------------------------------------------------------------

function R.Start()
	started = true
	local events = CreateFrame("Frame")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	-- The screen is being arranged, or no longer: the test raid comes and goes with it, and the box's handles.
	Shy:On("SHY_HUD_LAYOUT", function()
		ns.AfterCombat("raid-house", House)
		R.Reseat()
		local grip = box and HUD.Grip and HUD.Grip(box)
		if grip then grip:Follow() end
	end)
	-- Edit Mode is closing: the raid leaves its box while that still stands, before anything is put away.
	Shy:On("SHY_HUD_CLOSING", function() ns.AfterCombat("raid-house", House) end)
	-- The console moved, another layout of the game's came into use, the screen changed size: the plan may be another.
	local function Replan()
		if holder and R.On() then R.Apply() end
	end
	-- (The console says so at every change of its own: a raid it would stand the same is left as it is. In a fight
	-- the change waits for its end, as before.)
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
		-- (Next frame, once the game has laid its own frames out.)
		if holder and R.On() then C_Timer.After(0, again) end
	end)
	-- The box let go of somewhere else (by its foot, low on the screen), or placed again with its size forgotten:
	-- its cells as they are kept for it now, filled from the edge it stands by.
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
		T:Print("the raid frames are the game's own. Pick Ours under Raid in the settings first.")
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
