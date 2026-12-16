-- The unit frames: one SecureUnitButtonTemplate button per unit, each carrying a plate.
-- Visibility is the game's: RegisterUnitWatch for single units, a state driver for party and party pets.
-- In play a button stands on the screen itself (a box of secure buttons is hidden in a fight); while the screen is
-- arranged it stands in its box, so a picked piece is lifted whole (F.House).

local ADDON, ns = ...
local T, L, Plate = ns.T, ns.Layout, ns.Plate

local F = {}
ns.Frames = F

F.list = {}    -- every frame: { key, unit, kind, group, button, plate }
F.byKey = {}
F.STRATA = "LOW"   -- a frame's layer on the screen itself

local UNITS = {
	{ key = "player", unit = "player", kind = "player" },
	{ key = "target", unit = "target", kind = "target" },
	{ key = "targettarget", unit = "targettarget", kind = "targettarget" },
	{ key = "pet", unit = "pet", kind = "pet" },
	{ key = "focus", unit = "focus", kind = "focus" },
}
for i = 1, 4 do
	UNITS[#UNITS + 1] = { key = "party" .. i, unit = "party" .. i, kind = "party", index = i }
	UNITS[#UNITS + 1] = { key = "partypet" .. i, unit = "partypet" .. i, kind = "partypet", index = i }
end
-- You, as a cell among your party's: only the healing grid has it (seat 0).
F.SELF = "partyself"
UNITS[#UNITS + 1] = { key = F.SELF, unit = "player", kind = "party", index = 0 }

-- Which bar of the hovered frame the mouse stands over (Plate:SyncHover), under its own clock. Unit frames show no
-- floating unit tooltip: the frame and its hovered bar already say who it is and what their numbers are.
local function SyncHover()
	local button = F.hovered
	if not button then
		if F.hoveredPlate then
			F.hoveredPlate:SetHoveredBar(nil)
			F.hoveredPlate = nil
		end
		return
	end
	local plate = button.shyPlate
	if not plate and button.shyFrame then plate = button.shyFrame.plate end
	if F.hoveredPlate and F.hoveredPlate ~= plate then F.hoveredPlate:SetHoveredBar(nil) end
	F.hoveredPlate = plate
	if plate and plate.SyncHover then plate:SyncHover() end
end
F.SyncHover = SyncHover

local OnEnter = Shy.Clocked("frames: bar hover", function(self)
	F.hovered = self
	SyncHover()
end)

local function OnLeave()
	F.hovered = nil
	SyncHover()
end
F.OnEnter, F.OnLeave = OnEnter, OnLeave   -- the raid's cells answer the mouse the same way (Raid.lua)

-- What a frame draws itself with, its plate, is built when it is first needed. At login only the frames the first
-- screen shows have theirs (F.Start); the rest are built in turn, a few a frame, likeliest needed first (Later). A
-- frame asked for its plate before its turn (it came on screen: you took a target) has it built then and there, so
-- nothing shows bare. The secure buttons themselves are all made at login: the game shows them, and a fight locks them.
-- Whoever walks every frame and only redraws asks F.Built(frame) and passes over one that waits.
local Build   -- (below)
local WAITS = { __index = function(frame, key)
	if key == "plate" then return Build(frame) end
end }
function F.Built(frame)
	return rawget(frame, "plate")
end

local function Make(def)
	local button = CreateFrame("Button", "ShyFrames_" .. def.key, UIParent, "SecureUnitButtonTemplate, PingableUnitFrameTemplate")
	button:Hide()
	-- LOW, like the default unit frames: under windows.
	button:SetFrameStrata(F.STRATA)
	button:SetAttribute("unit", def.unit)
	button:SetAttribute("*type1", "target")
	button:SetAttribute("*type2", "togglemenu")
	-- On release only: a menu toggled on press and release would open and close.
	button:RegisterForClicks("AnyUp")
	button:SetScript("OnEnter", OnEnter)
	button:SetScript("OnLeave", OnLeave)

	local frame = setmetatable({ key = def.key, unit = def.unit, kind = def.kind, index = def.index, button = button,
		watched = false }, WAITS)
	button.shyFrame = frame
	-- A party member's pet is a bar at the end of its owner's cell, over it.
	if not L.Of(def.kind).bars then
		frame.raise = Plate.LEVELS.texts + 2
		button:SetFrameLevel(button:GetFrameLevel() + frame.raise)
	end
	-- ShyDock listens for "SHY_PLATE" (kind, shown).
	-- On screen its plate listens to its unit; off it, to nothing.
	button:HookScript("OnShow", Shy.Clocked("frames: a frame comes or goes", function()
		-- The fader first: a party member's plate then fades itself by reach.
		ns.Fader.Shown(frame)
		local plate = frame.plate   -- (built now if it was still waiting its turn)
		local laid = plate:Seen()
		local due = plate.due
		plate.due = nil
		plate:Wake()
		plate:Update(true)
		-- (Laid or filled as it came: an empty seat's test member drawn on it.)
		if (laid or due) and plate.sample then plate:Sample(plate.sample) end
		plate:Shown()
		Shy:Fire("SHY_PLATE", def.kind, true)
	end))
	button:HookScript("OnHide", Shy.Clocked("frames: a frame comes or goes", function()
		local plate = F.Built(frame)
		if plate then plate:Sleep() end
		Shy:Fire("SHY_PLATE", def.kind, false)
	end))
	F.list[#F.list + 1] = frame
	F.byKey[def.key] = frame
end

-- A frame's plate, built now: laid for its unit and drawn as the frames stand.
function Build(frame)
	local plate = F.Built(frame)
	if plate then return plate end
	if L.Of(frame.kind).bars then
		plate = Plate.Create(frame.button, frame.kind)
	else
		plate = Plate.CreateSliver(frame.button)
	end
	rawset(frame, "plate", plate)
	plate:SetUnit(frame.unit)
	if F.started then F.Draw(frame) end
	-- (What its sample wears and nobody else may, made in its turn: the screen arranged makes nothing then.)
	local s = frame.kind == "party" and F.SAMPLES[frame.index]
	if s and (s.hots or s.mine) and plate.SampleAhead then
		F.Later("sample " .. frame.key, function() plate:SampleAhead(s) end)
	end
	return plate
end
F.Build = Build

-- A frame in its box (the screen is being arranged), or on the screen itself again. A new parent gives a frame its
-- layer and level: in a box it wears the box's, so it rises and falls with it; back on the screen it has its own
-- again. Out of a fight only.
function F.House(frame, parent)
	local button = frame.button
	if button:GetParent() == parent then return end
	button:SetParent(parent)
	-- (In its box it is a picture of itself: a press there is Edit Mode's, to pick the piece and move it.)
	button:EnableMouse(parent == UIParent)
	if parent == UIParent then button:SetFrameStrata(F.STRATA) end
	button:SetFrameLevel(parent:GetFrameLevel() + 1 + (frame.raise or 0))
end

-- Your health's color picked (or the accent it may be): your frame takes it at once.
local function Retone()
	Plate.ForgetTone()
	local plate = F.byKey.player and F.Built(F.byKey.player)
	if plate and plate.UpdateTone then plate:UpdateTone() end
end
Shy:On("SHY_HEALTH", Retone)
-- ShyBuffs' rows came or went: your target's combo points' housing may stand under them (ns.Plinth), and what rises
-- over the frames may be another height. ShyBuffs says so at every change of its settings: laid again only when one
-- of those is another.
-- (`rows`: those as the frames were last laid, F.Redraw.)
local rows = {}
Shy:On("SHY_BUFFS_ROWS", function()
	if not F.list then return end
	if rows.plinth == ns.Plinth() and rows.rise == ns.Rise() and rows.cell == ns.CellRise() then return end
	F.Redraw()
end)
Shy:On("SHY_THEME", function()
	-- (Your color, or what a color of your own takes from the theme: read again, told only where it changed.)
	Retone()
	-- (Another look may letter names its own way, in its own ink: each name inked again.)
	if F.list then
		for _, frame in ipairs(F.list) do
			local plate = F.Built(frame)
			local name = plate and plate.texts and plate.texts.name
			if name and plate.unit and UnitExists(plate.unit) then ns.Texts.InkName(name, plate.unit) end
		end
	end
end)

function F.On(frame)
	if frame.index == 0 and not ns.YouIn() then return false end
	-- A party member's pet stands in its owner's cell: without the party's frames it has nowhere to be.
	if frame.kind == "partypet" and not T.db.units.party then return false end
	return T.db.units[frame.kind] == true
end

-- The test party's members, for the seats nobody holds (ns.Sampling): one by the party's own numbers. The first
-- is its tank, who leads and wears a shield. The second heals. Rage, mana and energy among them, and a role each.
-- Healing to come as it would stand: your healing over time (`hots`: what each spell still has to heal) on the
-- health's end, a heal on its way after it (`mine`: yours; `heal`: others'). The second is full, so hers stands back
-- over the bar's end; the last has room for some of hers.
-- What a fight brings, as the frames say it: the third has an enemy on them (`threat`: their edge red), the last
-- is out of your reach (`far`: faded).
F.SAMPLES = {
	{ name = "Borin", class = "WARRIOR", role = "TANK", leads = true, hp = 2900, max = 6100, power = 40, powerMax = 100, powerType = 1, shield = 1500, mine = 900, hots = { 700 } },
	{ name = "Clara", class = "PRIEST", role = "HEALER", hp = 3000, max = 3000, power = 4000, powerMax = 5000, powerType = 0, hots = { 450 } },
	{ name = "Dara", class = "ROGUE", role = "DAMAGER", hp = 1250, max = 3600, power = 60, powerMax = 100, powerType = 3, heal = 800, threat = true },
	{ name = "Elwenna", class = "HUNTER", role = "DAMAGER", hp = 2850, max = 3900, power = 2500, powerMax = 4000, powerType = 0, hots = { 700, 600 }, far = true },
}

-- When the game shows a party cell: its member is there, and you aren't in a raid. Your own, whenever you're in
-- a party. With the test party, any cell out of a fight too: the rule is the game's to follow, so a fight
-- puts the samples away and its end brings them back with nothing of ours touching a frame.
local function Shows(frame)
	-- (Away by the party's "when it shows" rule, F.away: hidden outright, so a click there reaches the world.)
	if F.away then return "hide" end
	-- (Two rules a frame, with the test party and without: each written once, as it is first asked.)
	local sampled = (frame.kind == "party" and ns.Sampling()) and true or false
	local rules = frame.rules
	if not rules then
		rules = {}
		frame.rules = rules
	end
	if rules[sampled] then return rules[sampled] end
	local sample = sampled and " [nocombat] show;" or ""
	local rule
	if frame.index == 0 then
		rule = "[group:raid] hide; [group:party] show;" .. sample .. " hide"
	else
		rule = ("[group:raid] hide; [@%s,exists] show;%s hide"):format(frame.unit, sample)
	end
	rules[sampled] = rule
	return rule
end

-- Whether frame `key` (player, target...) is on screen. A secret IsShown counts as shown.
function F.Shown(key)
	local frame = F.byKey[key]
	if not frame or not F.On(frame) then return false end
	local shown = frame.button:IsShown()
	if issecretvalue(shown) then return true end
	return shown
end

-- Registers or unregisters the frame's visibility driver. Out of combat only; the caller checks.
function F.Watch(frame)
	local on = F.On(frame)
	-- A party cell's rule changes with the test party: told again when it does.
	local rule = on and frame.index and Shows(frame) or nil
	if frame.watched == on and frame.rule == rule then return end
	frame.watched, frame.rule = on, rule
	local button = frame.button
	if frame.index then
		if on then
			RegisterStateDriver(button, "visibility", rule)
		else
			UnregisterStateDriver(button, "visibility")
			button:Hide()
		end
	elseif on then
		RegisterUnitWatch(button)
	else
		UnregisterUnitWatch(button)
		button:Hide()
	end
end

-- The party box's cells that hold someone, in the order they stand: you first where you have a cell (ns.YouIn),
-- then the party's four as the game numbers them, or in the healing grid the tanks first and then the rest, so the
-- two you heal most are always the first two. Seats past the last one hold whoever isn't there (they stand on past
-- the box's end).
-- `grid`: as the grid seats them; `sample`: with the test party, whose members hold every empty seat (its first is
-- the tank). Both by default as the frames stand now.
--   -> keys in order (every seat), how many of them hold someone
-- `into`: a list of the caller's to fill instead of a new one (the roster asks at every change).
local PARTY_UNITS = { "party1", "party2", "party3", "party4" }
local empty, rest = {}, {}
local function Seat(held, key, sample)
	if sample or UnitExists(key) then
		held[#held + 1] = key
	else
		empty[#empty + 1] = key
	end
end
function F.Seats(grid, sample, into)
	if grid == nil then grid = ns.Grid() end
	if sample == nil then sample = ns.Sampling() end
	local held = into and wipe(into) or {}
	wipe(empty)
	if ns.YouIn(grid) then held[#held + 1] = F.SELF end
	if not grid then
		for i = 1, 4 do Seat(held, PARTY_UNITS[i], sample) end
	else
		wipe(rest)
		for i = 1, 4 do
			local unit = PARTY_UNITS[i]
			local tank
			if UnitExists(unit) then
				local role = UnitGroupRolesAssigned(unit)
				tank = not issecretvalue(role) and role == "TANK"
			else
				tank = sample and i == 1
			end
			if tank then Seat(held, unit, sample) else rest[#rest + 1] = unit end
		end
		for i = 1, #rest do Seat(held, rest[i], sample) end
	end
	local count = #held
	for i = 1, #empty do held[#held + 1] = empty[i] end
	return held, count
end

-- Lays out one frame's plate again: now if it is on screen, else as it comes (Plate:Seen). Only our own regions move,
-- so it is safe in combat.
function F.Draw(frame)
	local plate = F.Built(frame)
	if not plate then return end   -- (drawn as it is built)
	-- An empty seat of the test party shows its sample member.
	local sample = frame.kind == "party" and plate.Sample and (ns.Sampling() and F.SAMPLES[frame.index] or nil)
	if not plate:ArrangeSeen() then
		if frame.kind == "party" then plate.sample = sample or nil end
		return
	end
	plate:Update()
	if frame.kind == "party" and plate.Sample then plate:Sample(sample or nil) end
end

-- Draws who one frame holds, its plate kept as it is laid: for a frame whose size, scale and look are the same and
-- only its unit or its test member may be another. Now if it is on screen, else as it comes (`due`, its OnShow).
function F.Fill(frame)
	local plate = F.Built(frame)
	if not plate then return end
	local sample = frame.kind == "party" and plate.Sample and (ns.Sampling() and F.SAMPLES[frame.index] or nil)
	local shown = frame.button:IsVisible()
	if not issecretvalue(shown) and not shown then
		if frame.kind == "party" then plate.sample = sample or nil end
		plate.due = true
		return
	end
	plate:Update()
	if frame.kind == "party" and plate.Sample then plate:Sample(sample or nil) end
end

-- Every plate again. `alone`: these frames only, the raid's cells not with them.
function F.Redraw(alone)
	rows.plinth, rows.rise, rows.cell = ns.Plinth(), ns.Rise(), ns.CellRise()
	for _, frame in ipairs(F.list) do F.Draw(frame) end
	if ns.Raid and not alone then ns.Raid.Redraw() end   -- the raid's cells with them
end

---------------------------------------------------------------------------
-- Built in turn
---------------------------------------------------------------------------

-- What waits to be built, a few a frame out of a fight, each under a stopwatch. A fight beginning builds the rest at
-- once: the game says so before it locks anything (PLAYER_REGEN_DISABLED). The frames after login first, likeliest
-- needed first; then whatever else was given its turn (F.Later: the raid, its cells).
local LATER = { MS = 3, MOST = 3,
	ORDER = { "target", "targettarget", "party1", "party2", "party3", "party4", F.SELF, "focus", "pet",
		"partypet1", "partypet2", "partypet3", "partypet4" } }
local turns = {}   -- what waits: frames, and the jobs F.Later was given ({ job, fn }), in order
local holding = false
local driver

-- Whether something still waits its turn.
function F.Holding()
	return holding
end

-- `fn` run in its turn, after whatever waits already (`job`: one a name; given again, the one waiting is the new).
function F.Later(job, fn)
	for i = 1, #turns do
		if turns[i].job == job then
			turns[i].fn = fn
			return
		end
	end
	turns[#turns + 1] = { job = job, fn = fn }
	holding = true
	if driver then driver:Wake() end
end

-- The next one done. -> whether something was.
local function Next()
	local turn = table.remove(turns, 1)
	if not turn then return false end
	if rawget(turn, "job") then turn.fn() else Build(turn) end
	return true
end

-- Everything left, now.
function F.Finish()
	while Next() do end
	holding = false
end

local runner = CreateFrame("Frame")
local function Turn()
	if not holding then return false end
	local start, done = debugprofilestop(), 0
	repeat
		if not Next() then
			holding = false
			return false
		end
		done = done + 1
	until done >= LATER.MOST or debugprofilestop() - start >= LATER.MS
	return true
end

-- Whether a frame is on the first screen: its unit is there, and its frame is on.
local function Seen(frame)
	if not F.On(frame) then return false end
	if frame.index == 0 then return ns.YouIn() end
	if frame.index and IsInRaid() then return false end
	return UnitExists(frame.unit) and true or false
end

function F.Start()
	for _, def in ipairs(UNITS) do Make(def) end
	-- A reload in a fight: every plate now, as nothing can wait for the fight's start.
	local now = InCombatLockdown()
	for _, frame in ipairs(F.list) do
		if now or frame.key == "player" or Seen(frame) then Build(frame) end
	end
	for _, key in ipairs(LATER.ORDER) do
		local frame = F.byKey[key]
		if frame and not F.Built(frame) then turns[#turns + 1] = frame end
	end
	holding = #turns > 0
	F.started = true
	driver = Shy.Driver(runner, "frames: built in turn", Turn)
	if Shy.Hover and Shy.Hover.OnCursor then
		Shy.Hover.OnCursor(Shy.Clocked("frames: bar under the mouse", function()
			if F.hovered then SyncHover() end
		end))
	end
end

-- A fight begins: nothing may wait for its turn any longer.
runner:RegisterEvent("PLAYER_REGEN_DISABLED")
runner:SetScript("OnEvent", function()
	if holding then F.Finish() end
end)
