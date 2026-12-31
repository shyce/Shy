-- The unit frames: one SecureUnitButtonTemplate button per unit, each carrying a plate.
-- Visibility is the game's: RegisterUnitWatch for single units, a state driver for party and party pets.
-- In play a button sits on UIParent, because a box of secure buttons is hidden in combat. While Edit Mode is open it
-- sits in its box, so the whole piece moves together (F.House).

local ADDON, ns = ...
local T, L, Plate = ns.T, ns.Layout, ns.Plate

local F = {}
ns.Frames = F

F.list = {}    -- every frame: { key, unit, kind, group, button, plate }
F.byKey = {}
F.STRATA = "LOW"   -- like the default unit frames: under windows

local UNITS = {
	{ key = "player", unit = "player", kind = "player" },
	{ key = "target", unit = "target", kind = "target" },
	{ key = "targettarget", unit = "targettarget", kind = "targettarget" },
	{ key = "pet", unit = "pet", kind = "pet" },
	{ key = "focus", unit = "focus", kind = "focus" },
}
F.BOSSES = {}   -- the boss frames' keys, top to bottom. The keys are also their units
for i = 1, L.BOSS.seats do
	F.BOSSES[i] = "boss" .. i
	UNITS[#UNITS + 1] = { key = F.BOSSES[i], unit = F.BOSSES[i], kind = "boss" }
end
for i = 1, 4 do
	UNITS[#UNITS + 1] = { key = "party" .. i, unit = "party" .. i, kind = "party", index = i }
	UNITS[#UNITS + 1] = { key = "partypet" .. i, unit = "partypet" .. i, kind = "partypet", index = i }
end
-- Your own party cell. Only the healing grid has it (seat 0).
F.SELF = "partyself"
UNITS[#UNITS + 1] = { key = F.SELF, unit = "player", kind = "party", index = 0 }

-- Tracks which bar of the hovered frame is under the mouse (Plate:SyncHover). Unit frames show no unit tooltip.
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
	-- A party pet's plate (Plate.CreateSliver) has no hover methods, so it counts as no plate here.
	if plate and not plate.SyncHover then plate = nil end
	if F.hoveredPlate and F.hoveredPlate ~= plate then F.hoveredPlate:SetHoveredBar(nil) end
	F.hoveredPlate = plate
	if plate then plate:SyncHover() end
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
F.OnEnter, F.OnLeave = OnEnter, OnLeave   -- raid cells use them too (Raid.lua)

-- Plates are built on first use. At login only the frames on the first screen get one (F.Start). The rest are built
-- a few per frame, likeliest first (Later). A frame that needs its plate early gets it built on the spot. The secure
-- buttons are all made at login, since combat locks them. Code that only redraws checks F.Built and skips the rest.
local Build
local WAITS = { __index = function(frame, key)
	if key == "plate" then return Build(frame) end
end }
function F.Built(frame)
	return rawget(frame, "plate")
end

local function Make(def)
	local button = CreateFrame("Button", "ShyFrames_" .. def.key, UIParent, "SecureUnitButtonTemplate, PingableUnitFrameTemplate")
	button:Hide()
	button:SetFrameStrata(F.STRATA)
	button:SetAttribute("unit", def.unit)
	button:SetAttribute("*type1", "target")
	button:SetAttribute("*type2", "togglemenu")
	-- Up only. A menu toggled on both down and up would open and close.
	button:RegisterForClicks("AnyUp")
	button:SetScript("OnEnter", OnEnter)
	button:SetScript("OnLeave", OnLeave)

	local frame = setmetatable({ key = def.key, unit = def.unit, kind = def.kind, index = def.index, button = button,
		watched = false }, WAITS)
	button.shyFrame = frame
	-- A party pet is a sliver over the end of its owner's cell, so it sits above the cell's texts.
	if not L.Of(def.kind).bars then
		frame.raise = Plate.LEVELS.texts + 2
		button:SetFrameLevel(button:GetFrameLevel() + frame.raise)
	end
	-- Fires "SHY_PLATE" (kind, shown) for ShyDock. A plate listens to its unit only while shown.
	button:HookScript("OnShow", Shy.Clocked("frames: a frame comes or goes", function()
		-- The fader first, so a party plate can then fade itself by range.
		ns.Fader.Shown(frame)
		local plate = frame.plate   -- builds it now if it was still waiting
		local laid = plate:Seen()
		local due = plate.due
		plate.due = nil
		plate:Wake()
		plate:Update(true)
		-- A test member is drawn once the plate is laid or filled.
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

-- Builds a frame's plate now, set to its unit and drawn as the frames stand.
function Build(frame)
	local plate = F.Built(frame)
	if plate then return plate end
	local defer = not F.started
	if L.Of(frame.kind).bars then
		plate = Plate.Create(frame.button, frame.kind, defer)
	else
		plate = Plate.CreateSliver(frame.button)
	end
	rawset(frame, "plate", plate)
	plate:SetUnit(frame.unit, defer)
	if F.started then
		F.Draw(frame)
		-- Pre-warm the portrait's cover and 3D head strips across post-login turns so first OnShow stays fast.
		if ns.Portrait and ns.Portrait.Warm and plate.portrait then
			ns.Portrait.Warm(plate, frame.key)
		end
	end
	-- Sample-only extras wait their turn. Edit Mode builds nothing extra then.
	local s = frame.kind == "party" and F.SAMPLES[frame.index]
	if s and (s.hots or s.mine) and plate.SampleAhead then
		F.Later("sample " .. frame.key, function() plate:SampleAhead(s) end)
	end
	return plate
end
F.Build = Build

-- Moves a frame into its Edit Mode box, or back to UIParent. In a box it takes the box's strata and level, so it
-- moves with it. Out of combat only.
function F.House(frame, parent)
	local button = frame.button
	if button:GetParent() == parent then return end
	button:SetParent(parent)
	-- In its box a click belongs to Edit Mode, to pick the piece and move it.
	button:EnableMouse(parent == UIParent)
	if parent == UIParent then button:SetFrameStrata(F.STRATA) end
	button:SetFrameLevel(parent:GetFrameLevel() + 1 + (frame.raise or 0))
end

-- Your health color changed. Your frame updates at once.
local function Retone()
	Plate.ForgetTone()
	local plate = F.byKey.player and F.Built(F.byKey.player)
	if plate and plate.UpdateTone then plate:UpdateTone() end
end
Shy:On("SHY_HEALTH", Retone)
-- ShyBuffs fires this on every settings change. Rows may change the target's combo housing (ns.Stacked) or the rise
-- over the frames. Redraw only when one of those changed. `rows` holds them as of the last F.Redraw.
local rows = {}
Shy:On("SHY_BUFFS_ROWS", function()
	if not F.list then return end
	if rows.stacked == ns.Stacked() and rows.rise == ns.Rise() and rows.cell == ns.CellRise() then return end
	F.Redraw()
end)
Shy:On("SHY_THEME", function()
	-- Another unit frame style has other sizes, so every frame is laid out again. In a fight that waits for its end.
	if Shy.Theme.StyleKey("frames") ~= L.styled then T:Apply() end
	-- Your color or a theme-derived color may have changed. Only changes are applied.
	Retone()
	-- A new look may style names differently. Ink every name again.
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
	-- A party pet sits in its owner's cell, so it needs the party frames.
	if frame.kind == "partypet" and not T.db.units.party then return false end
	return T.db.units[frame.kind] == true
end

-- The test party's samples for empty seats (ns.Sampling), one per party index. The first is the tank, leads and has
-- a shield. The second heals. `hots` is what each of your HoTs still has to heal. `mine` is your incoming heal and
-- `heal` is others'. The second is at full health, so its HoT overflows past the bar's end. `threat` reddens the
-- third's edge. `far` fades the last as out of range.
F.SAMPLES = {
	{ name = "Borin", class = "WARRIOR", role = "TANK", leads = true, hp = 2900, max = 6100, power = 40, powerMax = 100, powerType = 1, shield = 1500, mine = 900, hots = { 700 } },
	{ name = "Clara", class = "PRIEST", role = "HEALER", hp = 3000, max = 3000, power = 4000, powerMax = 5000, powerType = 0, hots = { 450 } },
	{ name = "Dara", class = "ROGUE", role = "DAMAGER", hp = 1250, max = 3600, power = 60, powerMax = 100, powerType = 3, heal = 800, threat = true },
	{ name = "Elwenna", class = "HUNTER", role = "DAMAGER", hp = 2850, max = 3900, power = 2500, powerMax = 4000, powerType = 0, hots = { 700, 600 }, far = true },
}

-- The visibility rule for a party cell: its member exists and you aren't in a raid. Your own cell shows whenever you're
-- in a party. With the test party, any cell shows out of combat. The game applies the rule, so combat hides the samples
-- and its end brings them back with no code of ours.
local function Shows(frame)
	-- F.away hides the party outright, so a click there reaches the world.
	if F.away then return "hide" end
	-- Two rules per frame, with and without the test party. Each is built once, on first use.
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

function F.Watch(frame)
	local on = F.On(frame)
	-- A party cell's rule changes with the test party, so it's set again then.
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

-- The party box's seats in order. You first if you have a cell (ns.YouIn). Then party1 to party4, or in the grid
-- tanks first, so the two you heal most come first. Empty seats come last.
-- `grid` and `sample` default to the current state. With `sample`, test members fill every empty seat.
-- `into` is a list to fill instead of a new one. Returns the keys for every seat and how many are held.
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

-- Lays out one plate again: now if it's shown, else when it shows (Plate:Seen). Only our regions move, so it's
-- safe in combat.
function F.Draw(frame)
	local plate = F.Built(frame)
	if not plate then return end   -- it is drawn when built
	local sample = frame.kind == "party" and plate.Sample and (ns.Sampling() and F.SAMPLES[frame.index] or nil)
	if not plate:ArrangeSeen() then
		if frame.kind == "party" then plate.sample = sample or nil end
		return
	end
	plate:Update()
	if frame.kind == "party" and plate.Sample then plate:Sample(sample or nil) end
end

-- Updates who a plate shows without laying it out again, for when only the unit or test member changed. Now if
-- it's shown, else on its OnShow (`due`).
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

-- Redraws every plate. `alone` skips the raid cells.
function F.Redraw(alone)
	rows.stacked, rows.rise, rows.cell = ns.Stacked(), ns.Rise(), ns.CellRise()
	for _, frame in ipairs(F.list) do F.Draw(frame) end
	if ns.Raid and not alone then ns.Raid.Redraw() end
end

-- Builds waiting plates a few per frame out of combat, timed. Combat start builds the rest, since the game sends
-- PLAYER_REGEN_DISABLED before it locks anything. Frames go first in ORDER, then F.Later jobs (the raid and its cells).
-- The bosses aren't in ORDER: most players see none in a session (see Bosses).
local LATER = { MS = 3, MOST = 3,
	ORDER = { "target", "targettarget", "party1", "party2", "party3", "party4", F.SELF, "focus", "pet",
		"partypet1", "partypet2", "partypet3", "partypet4" } }
local turns = {}   -- waiting frames and F.Later jobs ({ job, fn }), in order
local holding = false
local driver

function F.Holding()
	return holding
end

-- Runs `fn` after whatever already waits. A repeat `job` replaces the waiting one's fn.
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

-- Runs the next turn. Returns whether there was one.
local function Next()
	local turn = table.remove(turns, 1)
	if not turn then return false end
	if rawget(turn, "job") then turn.fn() else Build(turn) end
	return true
end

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

-- Whether a frame is on the first screen: its unit exists and its frame is on.
local function Seen(frame)
	if not F.On(frame) then return false end
	if frame.index == 0 then return ns.YouIn() end
	if frame.index and IsInRaid() then return false end
	return UnitExists(frame.unit) and true or false
end

-- Queues the boss plates in an instance, where bosses are likely. Elsewhere a boss's plate is built when its button
-- first shows, which is allowed in combat: a plate is regions and unprotected frames.
local function Bosses()
	if not (F.started and IsInInstance()) then return end
	for _, key in ipairs(F.BOSSES) do
		local frame = F.byKey[key]
		if F.On(frame) and not F.Built(frame) then
			F.Later(key, function() Build(frame) end)
		end
	end
end

function F.Start()
	for _, def in ipairs(UNITS) do Make(def) end
	-- A reload in combat builds every plate now, since nothing can wait for combat start.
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
	Bosses()
	if Shy.Hover and Shy.Hover.OnCursor then
		local SyncCursor = Shy.Clocked("frames: bar under the mouse", SyncHover)
		Shy.Hover.OnCursor(function()
			if F.hovered then SyncCursor() end
		end)
	end
end

runner:RegisterEvent("PLAYER_REGEN_DISABLED")
runner:RegisterEvent("PLAYER_ENTERING_WORLD")
runner:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" then
		Bosses()
	elseif holding then
		F.Finish()
	end
end)
