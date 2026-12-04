-- Attaches a plate to each nameplate, hides Blizzard's unit frame, and routes global events to every plate.
--
-- Blizzard's UnitFrame is reparented to a hidden frame and otherwise untouched (it sets its own alpha, so
-- fading won't hold; its events stay on, so it is correct when put back). WidgetContainer and SoftTargetFrame
-- stay on the nameplate. Never write a field on a Blizzard frame or call a Blizzard nameplate function: taint.
-- Left to Blizzard: forbidden nameplates (friends in instances), the player's own, widget-only and object plates.
-- The hit test uses plate.bounds, set again after each Blizzard UpdateHitTestArea; the stacking bounds are
-- plate.berth, the whole plate, so the game's stacking keeps one plate's debuffs and cast row off the next.

local ADDON, ns = ...
local T, L, U, P = ns.T, ns.Layout, ns.Units, ns.Plate
local Secret = ns.Secret

local D = {}
ns.Driver = D

local SPARES = 12          -- plates built ahead of need
local HOVER_TICK = 0.1     -- there is an event for mouseover gained, none for lost

local active = {}          -- nameplate -> our plate on it
local byUnit = {}          -- unit token -> our plate
local spares = {}          -- plates in the store, never on a nameplate yet
-- A plate let go stays on its nameplate, hidden. The game hands its few nameplates round, so the next unit there
-- takes it as it stands: nothing moves. A unit back in sight (a turn of the camera) takes the plate it had,
-- dressed as it was.
local idle, idling = {}, 0 -- plates let go, each still on the nameplate it had (plate.home)
local seated = {}          -- nameplate -> a plate let go there
local parked = {}          -- GUID -> the plate let go that last showed it
-- A unit come up while plates hide behind walls is unseen until the first look anyway. Its plate is dressed at that
-- look, not before: while the camera turns most are gone again by then, and cost nothing.
local waiting = {}         -- unit token -> the nameplate it came on, its plate not dressed yet
local waitingOn = {}       -- nameplate -> the unit waiting on it
local stood = {}           -- nameplate -> the Blizzard UnitFrame hidden on it
local owner = setmetatable({}, { __mode = "k" })    -- Blizzard UnitFrame -> its nameplate
local hooked = setmetatable({}, { __mode = "k" })   -- Blizzard UnitFrames with our UpdateHitTestArea hook
local hidden, store        -- never shown: parents for hidden Blizzard frames and for spares
local hoverTicker
local started = false

-- Spares

local builtAt   -- the frame (GetTime) a plate was last built on
local function NewPlate()
	builtAt = GetTime()
	local plate = P.Create(store, U)
	plate.root:Hide()
	return plate
end

-- Builds two spares a tenth of a second out of a fight until the store is full. In one, a pull that brings more
-- plates than the store holds would build each on the spot, several on one frame: so the store is filled again a
-- plate a frame, and never on a frame that has built one already. A build the game refuses in a fight waits for
-- its end, as it always did, and is said once.
local stocking, refused = false, false
local onScreen = 0   -- plates of ours on nameplates now
local Restock        -- Stock under its clock, for its timers
local function Stock()
	-- In a fight the store grows toward what is on screen (a second pull as large as this one), up to twice its size.
	-- (PLAYER_REGEN_DISABLED comes a moment before the lockdown does: the fight is yours already.)
	local fighting = InCombatLockdown() or UnitAffectingCombat("player")
	local want = SPARES
	if fighting then want = math.min(math.max(SPARES, onScreen), SPARES * 2) end
	if #spares + idling >= want then
		stocking = false
		return
	end
	stocking = true
	if not fighting then
		for _ = 1, 2 do spares[#spares + 1] = NewPlate() end
		C_Timer.After(0.1, Restock)
	elseif refused then
		C_Timer.After(0.1, Restock)
	else
		if builtAt ~= GetTime() then
			local ok, plate = pcall(NewPlate)
			if ok then
				spares[#spares + 1] = plate
			else
				refused = true
				geterrorhandler()(plate)
			end
		end
		C_Timer.After(0, Restock)
	end
end
Restock = Shy.Clocked("plates: spare plates", Stock)

-- A plate let go no longer: off the lists that find one.
local function Wake(plate)
	idle[plate] = nil
	idling = idling - 1
	if seated[plate.home] == plate then seated[plate.home] = nil end
	if plate.parked and parked[plate.parked] == plate then parked[plate.parked] = nil end
	plate.parked = nil
end

-- The plate for a unit come on `nameplate`: the one that last showed it, then the one let go there, then a spare,
-- then any let go elsewhere. The caller moves it onto the nameplate where plate.home says it is elsewhere.
local function Acquire(nameplate, guid)
	local plate = guid and parked[guid] or seated[nameplate]
	if plate then
		Wake(plate)
		return plate
	end
	plate = table.remove(spares)
	if not plate then
		plate = next(idle)
		if plate then Wake(plate) else plate = NewPlate() end
	end
	-- Stocked from the next frame: this one is already busy with the plate that came.
	if not stocking then
		stocking = true
		C_Timer.After(0, Restock)
	end
	return plate
end

-- Plates on screen by GUID, and those whose GUID the game kept from us: a change named by GUID (your target,
-- the mouse, ShyDots' word) goes to the one plate it is about, and to those that can't be told apart.
local byGuid, blind = {}, {}
local function Index(plate)
	onScreen = onScreen + 1
	if plate.guid then byGuid[plate.guid] = plate else blind[plate] = true end
end
local function Unindex(plate)
	if plate.nameplate then onScreen = math.max(0, onScreen - 1) end
	if plate.guid and byGuid[plate.guid] == plate then byGuid[plate.guid] = nil end
	blind[plate] = nil
end

-- Let go: hidden where it stands, kept for the next unit on that nameplate and for this unit's return. Your pet's,
-- lifted off its nameplate (Plate:Layer), goes back to the store.
local function Release(plate)
	local guid = plate.guid
	Unindex(plate)
	plate:Clear()
	plate.nameplate = nil
	if plate.lifted then
		plate.home = nil
		plate.root:SetParent(store)
		plate.root:ClearAllPoints()
		spares[#spares + 1] = plate
		return
	end
	idle[plate] = true
	idling = idling + 1
	seated[plate.home] = plate
	if guid then
		parked[guid] = plate
		plate.parked = guid
	end
end

-- Blizzard's frame

local function Claim(nameplate, plate)
	if nameplate:CanChangeHitTestPoints() then nameplate:SetAllHitTestPoints(plate.bounds) end
end

local function StandDown(nameplate)
	local frame = nameplate.UnitFrame
	if not frame or frame:IsForbidden() then return false end
	-- (Its two pieces come off first: hidden with it, they would be shown again at once, their scripts run twice.)
	frame.WidgetContainer:SetParent(nameplate)
	frame.SoftTargetFrame:SetParent(nameplate)
	frame:SetParent(hidden)
	stood[nameplate] = frame
	owner[frame] = nameplate
	if not hooked[frame] then
		hooked[frame] = true
		-- Blizzard just reset the hit test area: set ours again.
		hooksecurefunc(frame, "UpdateHitTestArea", function(self)
			local plate = active[owner[self]]
			if plate then Claim(plate.nameplate, plate) end
		end)
	end
	return true
end

-- Returns the two children to the UnitFrame; with `back`, also the UnitFrame to the nameplate.
local function StandUp(nameplate, back)
	local frame = stood[nameplate]
	if not frame then return end
	stood[nameplate] = nil
	owner[frame] = nil
	frame.WidgetContainer:SetParent(frame)
	frame.SoftTargetFrame:SetParent(frame)
	if back and nameplate.UnitFrame == frame then
		frame:SetParent(nameplate)
		nameplate:SetStackingBoundsFrame(frame)
		if nameplate:CanChangeHitTestPoints() then nameplate:SetAllHitTestPoints(frame) end
	end
end

-- A nameplate we used that now holds a unit left to Blizzard still has our stacking bounds: reset them.
local claimed = setmetatable({}, { __mode = "k" })
local function Unclaim(nameplate)
	if not claimed[nameplate] then return end
	claimed[nameplate] = nil
	local frame = nameplate.UnitFrame
	if frame and not frame:IsForbidden() then nameplate:SetStackingBoundsFrame(frame) end
end

-- Units added and removed

local Watch   -- what runs only while a plate is up (below)

-- The player's own nameplate is found by frame, as Blizzard does: UnitIsUnit can be secret.
local function Ours(unit, nameplate)
	if nameplate == C_NamePlate.GetNamePlateForUnit("player") then return false end
	if UnitNameplateShowsWidgetsOnly(unit) or UnitIsGameObject(unit) then return false end
	return true
end

-- A plate's coming and going, each step under its own clock: the monitor says which of them costs (the steps' own
-- clocks are inside "nameplates come and go").
local STEPS = {
	stand = Shy.Clocked("plates: one comes, the game's frame stood down", StandDown),
	move = Shy.Clocked("plates: one comes, moved onto its nameplate", function(plate, nameplate)
		plate.root:SetParent(nameplate)
		plate.root:ClearAllPoints()
		plate.root:SetPoint("BOTTOM", nameplate, "BOTTOM", 0, L.LIFT)
	end),
	dress = Shy.Clocked("plates: one comes, dressed for its unit", function(plate, unit) plate:SetUnit(unit) end),
	place = Shy.Clocked("plates: one comes, its room among the others", function(plate, nameplate)
		Claim(nameplate, plate)
		nameplate:SetStackingBoundsFrame(plate.berth)
	end),
	back = Shy.Clocked("plates: one goes, the game's pieces given back", StandUp),
	away = Shy.Clocked("plates: one goes, put away", Release),
	-- (Its calls a second: how many plates were never dressed at all.)
	unworn = Shy.Clocked("plates: one goes before it was dressed", StandUp),
}

local function Removed(unit)
	local waited = waiting[unit]
	if waited then
		waiting[unit], waitingOn[waited] = nil, nil
		STEPS.unworn(waited, false)
		return
	end
	local plate = byUnit[unit]
	if not plate then return end
	byUnit[unit] = nil
	local nameplate = plate.nameplate
	active[nameplate] = nil
	-- Fired before the plate detaches, so listeners anchored to it (ShyHits) can let go first.
	Shy:Fire("SHY_NAMEPLATE_GONE", nameplate, unit)
	STEPS.back(nameplate, false)   -- Blizzard is releasing the frame itself
	STEPS.away(plate)
	if not next(active) then Watch() end   -- (nothing left to look at: the look rests)
end

-- What shows the moment it comes, behind a wall or not: your own minion, and a player who can attack you.
local function Urgent(unit)
	if T.db.walls ~= "hide" then return true end
	local minion = UnitIsMinion(unit)
	if not Secret(minion) and minion then
		local mine = UnitIsOwnerOrControllerOfUnit("player", unit)
		if not Secret(mine) and mine then return true end
	end
	return T.db.wallFoes and U.Threatens(unit)
end

-- The plate put on: found, moved onto the nameplate, dressed for its unit and given its room.
local function Dress(unit, nameplate)
	local plate = Acquire(nameplate, U.Guid(unit))
	plate.nameplate = nameplate
	active[nameplate], byUnit[unit] = plate, plate
	if plate.home ~= nameplate then
		plate.home = nameplate
		STEPS.move(plate, nameplate)
	end
	-- Hidden behind walls, a new plate is unseen until the look's first read (Look), so one that comes up behind a
	-- wall never flashes first. Your own pet's shows at once, and so does a player who can attack you.
	plate.unseen = T.db.walls == "hide" or nil
	STEPS.dress(plate, unit)
	if plate.unseen and (plate.minion == "mine" or (T.db.wallFoes and plate.read.Threatens(unit))) then
		plate.unseen, plate.veil = nil, nil   -- (at once, no fade in)
		plate:Fade()
	end
	Index(plate)
	STEPS.place(plate, nameplate)
	Shy:Fire("SHY_NAMEPLATE", unit)
	Watch()
end

local function Added(unit)
	if Secret(unit) or type(unit) ~= "string" then return end
	if byUnit[unit] or waiting[unit] then Removed(unit) end
	local nameplate = C_NamePlate.GetNamePlateForUnit(unit)
	if not nameplate or nameplate:IsForbidden() then return end
	if not T:IsOn() or not Ours(unit, nameplate) or not STEPS.stand(nameplate) then
		Unclaim(nameplate)
		return
	end
	claimed[nameplate] = true
	if Urgent(unit) then return Dress(unit, nameplate) end
	waiting[unit], waitingOn[nameplate] = nameplate, unit
	Watch()
end

-- Every plate still waiting dressed now (`which`: only the one that is this unit, your new target).
local function Hurry(which)
	for unit, nameplate in pairs(waiting) do
		local same = not which or UnitIsUnit(unit, which)
		if Secret(same) or same then
			waiting[unit], waitingOn[nameplate] = nil, nil
			Dress(unit, nameplate)
		end
	end
end
D.Hurry = Hurry

-- Brings every nameplate in line with the on/off switch. Switching off resets hit test points,
-- which can't be done in combat, so it waits for PLAYER_REGEN_ENABLED.
local syncWaiting = false
local function Sync()
	if not T:IsOn() and InCombatLockdown() and (next(active) or next(waiting)) then
		syncWaiting = true
		return
	end
	syncWaiting = false
	for _, nameplate in ipairs(C_NamePlate.GetNamePlates()) do
		if not nameplate:IsForbidden() then
			local unit = nameplate.unitToken   -- set by NamePlateBaseMixin:SetUnit
			local plate = active[nameplate]
			local waited = waitingOn[nameplate]
			if T:IsOn() then
				if unit and not plate and not waited then Added(unit) end
			elseif waited then
				waiting[waited], waitingOn[nameplate] = nil, nil
				claimed[nameplate] = nil
				StandUp(nameplate, true)
			elseif plate then
				byUnit[plate.unit] = nil
				active[nameplate] = nil
				claimed[nameplate] = nil
				Shy:Fire("SHY_NAMEPLATE_GONE", nameplate)
				StandUp(nameplate, true)
				Release(plate)
			end
		end
	end
	if not T:IsOn() then P.Deafen() end   -- (no plate of ours left: no unit is listened to)
	D.Walls()
	Shy:Fire("SHY_NAMEPLATES")
end

-- CVars. Friendly nameplates in instances are forbidden, so Blizzard draws them. To match `friendPlayers` ("name")
-- there, these two CVars are held while it is on and restored after: names alone, in class colors where
-- `classColors` has them. Nameplate CVars can't change in combat.
-- (Settings runs at every PLAYER_ENTERING_WORLD: going into an instance and coming out of one.)

local CLASS_NAMES = "nameplateUseClassColorForFriendlyPlayerUnitNames"
local FRIEND_NAMES = { "nameplateShowOnlyNameForFriendlyPlayerUnits", CLASS_NAMES }
-- The game gives out 40 nameplates and no more, the nearest first; past them it writes a name over the unit itself
-- (in our font: ShyPlates.lua). A friendly player's pet, totem or guardian has a nameplate only where the game is
-- told to give its kind one: outdoors, while pets are ours to name (db.pets) this is on, so it is a small name with
-- its owner under it; otherwise off, so the plates go to players, NPCs and enemies. It is on as well while you
-- have a pet of your own out and it is to have its plate (db.ownPet): the game has one setting for every friend's
-- minion, yours among them. In an instance a friend's nameplate is the game's own to draw, and the setting is as
-- it was.
local PET_PLATES = "nameplateShowFriendlyPlayerMinions"
-- The game gives minions plates only under friendly players' (its settings nest the one in the other): held on with
-- it, so your pet has its plate. Friends are names on our plates (db.friendNames), so it adds names, not bars.
local FRIEND_PLATES = "nameplateShowFriendlyPlayers"
-- Guild names: the game's own setting, yours. The plates write a player's guild while it's on, as the game does under
-- the names it writes (with the plates hidden, and past their 40).
local GUILD_LINE = "UnitNamePlayerGuild"
-- Whether plates push apart or pile up: one switch per kind (enemies, friends) in one setting (db.stack).
local STACK = "nameplateStackingTypes"
-- Every setting held; one saved that is not among them is put back as it was.
-- What turning the plates on makes sure the game shows (D.Reveal), and how chat says it.
-- (Friendly NPCs too: the game ships with theirs off, and our plates show them as a name.)
local REVEAL = { nameplateShowEnemies = "for enemies", nameplateShowFriendlyNpcs = "for friendly NPCs",
	nameplateShowAll = "out of combat too" }
local REVEAL_ORDER = { "nameplateShowEnemies", "nameplateShowFriendlyNpcs", "nameplateShowAll" }   -- (as chat says them)
-- How small a far plate gets: held at its full size while the plates are on, so a plate keeps one size as the camera
-- moves and the art's fine lines never come and go between pixels.
local MIN_SCALE = "nameplateMinScale"
-- Kinds the game draws "simplified": scaled well down, the name hidden unless targeted. A friend is a name already
-- on our plates, so friendly players and NPCs are held off it while the plates are on (minions stay the game's).
local SIMPLE = "nameplateSimplifiedTypes"
local HELD = { [PET_PLATES] = true, [FRIEND_PLATES] = true, [STACK] = true, [MIN_SCALE] = true,
	[SIMPLE] = true }
for _, name in ipairs(FRIEND_NAMES) do HELD[name] = true end
-- The game's fades held at none, its fade behind walls at a known share, while plates fade behind walls (L.WALL).
for name in pairs(L.WALL.cvars) do HELD[name] = true end
-- Friendly NPCs' plates, which the plates turned on (D.Reveal), go off with every nameplate (the game's key for all
-- of them) and come back with them (db.npcsAway).
local NPC_PLATES = "nameplateShowFriendlyNpcs"
local settingsWaiting = false

-- A game setting held at `value` ("1" unless given) while `wanted`, and put back as it was after (db.cvars).
local function Hold(db, name, wanted, value)
	value = value or "1"
	if wanted then
		local now = GetCVar(name)
		if now == nil then return end   -- (no such setting: nothing to hold)
		if db.cvars[name] == nil then db.cvars[name] = now end
		if now ~= value then SetCVar(name, value) end
	elseif db.cvars[name] ~= nil then
		SetCVar(name, db.cvars[name])
		db.cvars[name] = nil
	end
end

-- Stacking as db.stack has it: enemies always, friends with "all". The whole setting is kept as it was before, and
-- put back once the plates are off or the choice is the game's again.
local function Stacking(db)
	local kinds = Enum.NamePlateStackType
	if db.on and db.stack ~= "game" then
		local now = GetCVar(STACK)
		if now == nil or not kinds then return end   -- (no such setting here)
		if db.cvars[STACK] == nil then db.cvars[STACK] = now end
		local friends = db.stack == "all"
		if C_CVar.GetCVarBitfield(STACK, kinds.Enemy) ~= true then C_CVar.SetCVarBitfield(STACK, kinds.Enemy, true) end
		if (C_CVar.GetCVarBitfield(STACK, kinds.Friendly) == true) ~= friends then
			C_CVar.SetCVarBitfield(STACK, kinds.Friendly, friends)
		end
	elseif db.cvars[STACK] ~= nil then
		SetCVar(STACK, db.cvars[STACK])
		db.cvars[STACK] = nil
	end
end

-- Every nameplate turned off: friendly NPCs' too. Back on with the rest, as they were.
local function AllOff(db)
	if db.on and not Shy.PlatesShown() then
		if GetCVar(NPC_PLATES) == "1" then
			SetCVar(NPC_PLATES, "0")
			db.npcsAway = true
		end
	elseif db.npcsAway then
		db.npcsAway = nil
		-- (Plates switched off meanwhile: the setting goes back to what you had, below.)
		if db.on and GetCVar(NPC_PLATES) == "0" then SetCVar(NPC_PLATES, "1") end
	end
end

-- Friends never simplified while the plates are on; the whole setting kept as it was, and put back once they are off.
local function Unsimplified(db)
	local kinds = Enum.NamePlateSimplifiedType
	if db.on then
		local now = GetCVar(SIMPLE)
		if now == nil or not kinds then return end   -- (no such setting here)
		if db.cvars[SIMPLE] == nil then db.cvars[SIMPLE] = now end
		for _, kind in ipairs({ kinds.FriendlyPlayer, kinds.FriendlyNpc }) do
			if C_CVar.GetCVarBitfield(SIMPLE, kind) == true then C_CVar.SetCVarBitfield(SIMPLE, kind, false) end
		end
	elseif db.cvars[SIMPLE] ~= nil then
		SetCVar(SIMPLE, db.cvars[SIMPLE])
		db.cvars[SIMPLE] = nil
	end
end

local function Settings()
	if ns.left then return end   -- (given back for good: Shy.Leave)
	if InCombatLockdown() then
		settingsWaiting = true
		return
	end
	settingsWaiting = false
	local db = T.db
	local wanted = db.on and db.friendPlayers == "name"
	-- ShyTweaks' classNames feature sets the same two CVars and saves their old values. While it holds
	-- one, it owns the restore value, and ours (the older one) is handed over to it.
	local tweaks = Shy.addons.Tweaks
	local theirs = tweaks and tweaks.db and tweaks.db.options and tweaks.db.options.classNames
	local held = theirs and theirs.restore
	for _, name in ipairs(FRIEND_NAMES) do
		if held and held[name] ~= nil then
			if db.cvars[name] ~= nil then
				held[name] = db.cvars[name]
				db.cvars[name] = nil
			end
		else
			Hold(db, name, wanted, (name == CLASS_NAMES and not db.classColors) and "0" or "1")
		end
	end
	local minions = db.pets or (db.ownPet and UnitExists("pet"))
	Hold(db, PET_PLATES, db.on and not IsInInstance(), minions and "1" or "0")
	-- (Held on only while a minion is to have its plate; else as you had it.)
	-- Friendly players' plates turned off since they were held on (Shift + V, or the game's settings): yours to hide,
	-- so they stay off until you show them again. (Your pet's plate goes with them: the game nests the one in the other.)
	local friends, held = GetCVar(FRIEND_PLATES), db.on and not IsInInstance() and minions and true or false
	if held and db.cvars[FRIEND_PLATES] ~= nil and friends == "0" then
		db.friendsOff = true
		db.cvars[FRIEND_PLATES] = nil   -- (nothing to put back: off is how you want them)
	elseif db.friendsOff and friends == "1" and db.cvars[FRIEND_PLATES] == nil then
		db.friendsOff = nil
	end
	Hold(db, FRIEND_PLATES, held and not db.friendsOff, "1")
	Hold(db, MIN_SCALE, db.on, "1")
	for name, value in pairs(L.WALL.cvars) do Hold(db, name, db.on and db.walls ~= "full", value) end
	Stacking(db)
	Unsimplified(db)
	AllOff(db)
	D.Guilds()
	for name in pairs(db.cvars) do
		if not HELD[name] and not (db.on and REVEAL[name]) then Hold(db, name, false) end
	end
end

-- The game counts two stacked plates as side by side once they are a share of their width apart (the client's
-- nameplateOverlapH, 0.8 unless changed: their ends may overlap by a fifth). A plate's room is made that much
-- wider (L.BERTH.wide), so plates meet at their true ends. Read only; left alone where the game has no such
-- setting or stacks more widely already. True when it changed.
local function Sideways()
	local share = tonumber(GetCVar("nameplateOverlapH"))
	local pad = L.BERTH
	local wide = (share and share > 0 and share < 1) and math.min(1 / share, pad.widest) or 1
	if wide == pad.wide then return false end
	pad.wide = wide
	return true
end

-- Events for every plate

local function Each(method, ...)
	for _, plate in pairs(active) do plate[method](plate, ...) end
end

-- Your own pet's plate, or nil. (P.mine: the plates of what is yours, kept as each learns it.)
local function Own()
	for plate in pairs(P.mine) do
		if active[plate.nameplate] == plate then return plate end
	end
end
D.Own = Own

-- A new target or focus changes only the plates it was or is now, and every plate's alpha when a target comes
-- or goes. A plate is the new one only if its GUID is the token's; one whose GUID the game kept, or one marked
-- before (Plate.aimed: your target, your focus, or a secret answer), is always told. A secret GUID tells all.
-- The plates a change concerns, gathered once (a plate is told once however many reasons it has): those in
-- `set` that are on screen, the one `guid` names, and the blind.
local picked, order = {}, {}
local function Add(plate)
	if plate and not picked[plate] and active[plate.nameplate] == plate then
		picked[plate] = true
		order[#order + 1] = plate
	end
end
local function Pick(set, guid)
	wipe(picked)
	wipe(order)
	if set then
		for plate in pairs(set) do Add(plate) end
	end
	if guid ~= nil then Add(byGuid[guid]) end
	for plate in pairs(blind) do Add(plate) end
	return order
end

local hadTarget
local function Retarget(token)
	if next(waiting) then Hurry(token) end   -- (what you pick out shows at once)
	local exists = UnitExists("target") and true or false
	local guid = UnitGUID(token)
	if Secret(guid) or hadTarget == nil then
		hadTarget = exists
		Each("UpdateTarget")
		return
	end
	local list = Pick(P.aimed, guid)
	for _, plate in ipairs(list) do plate:UpdateTarget() end
	-- A target come or gone: every other plate only steps back or forward.
	if exists ~= hadTarget then
		hadTarget = exists
		local dim = exists and T.db.dim or 1
		for _, plate in pairs(active) do
			if not picked[plate] then plate:Redim(dim) end
		end
	end
end

-- Combo points show only on your target's plate: the others' rows are already hidden.
local function Combos()
	for plate in pairs(P.aimed) do
		if active[plate.nameplate] == plate then plate:UpdateCombo() end
	end
end

-- UPDATE_MOUSEOVER_UNIT doesn't fire when the mouse leaves a unit (Blizzard's own frames follow the event
-- alone, so no other exists), so the plates hovered (P.hovered) are polled while there are any. The event names
-- the one gained: by GUID as for the target, every plate when that can't be told.
local Hover
local Poll = Shy.Clocked("plates: under the mouse", function() Hover(true) end)
function Hover(polled)
	local list
	if polled then
		list = Pick(P.hovered)
		for i = #list, 1, -1 do
			if blind[list[i]] and not P.hovered[list[i]] then table.remove(list, i) end
		end
	else
		local guid = UnitGUID("mouseover")
		if Secret(guid) then
			wipe(picked)
			wipe(order)
			for _, plate in pairs(active) do order[#order + 1] = plate end
			list = order
		else
			list = Pick(P.hovered, guid)
		end
	end
	local any = false
	for _, plate in ipairs(list) do
		if plate:UpdateHover() then any = true end
	end
	if any and not hoverTicker then
		hoverTicker = C_Timer.NewTicker(HOVER_TICK, Poll)
	elseif not any and hoverTicker then
		hoverTicker:Cancel()
		hoverTicker = nil
	end
end

-- Behind walls (L.WALL): every nameplate's alpha read a few times a second, while there are plates and they fade.
local wallTicker
local function Look()
	local wall = L.WALL
	-- (The plates still waiting are dressed first: this look is their first.)
	if next(waiting) then Hurry() end
	for nameplate, plate in pairs(active) do
		local alpha = nameplate:GetAlpha()
		-- (Your own pet's plate stands over the rest wherever it is. An alpha the game keeps reads as in sight.)
		local behind = plate.minion ~= "mine" and not Secret(alpha) and alpha < wall.cut
		if plate.unseen then
			-- (Just come up: the first look says. In sight it fades in; behind a wall the wall has it.)
			plate.unseen, plate.wallReads = nil, nil
			if behind then plate:Wall(true) else plate:Fade() end
		elseif behind == (plate.behind == true) then
			plate.wallReads = nil
		else
			plate.wallReads = (plate.wallReads or 0) + 1
			-- (A hidden plate waits longer to show again: the game's test flickers at a wall's edge.)
			if plate.wallReads >= (plate.gone and wall.reveal or wall.reads) then
				plate.wallReads = nil
				plate:Wall(behind)
			end
		end
	end
end

-- What runs only while a plate is up: the look behind walls, and your combo points on your target's plate (the
-- game says every change of your energy or mana with them). With no plate on screen nothing is listened for.
local Looked = Shy.Clocked("plates: behind walls", Look)
local combos, listening
function Watch()
	local db = T.db
	local any = db.on and (next(active) ~= nil or next(waiting) ~= nil)
	local want = any and db.walls ~= "full"
	if want and not wallTicker then
		wallTicker = C_Timer.NewTicker(L.WALL.tick, Looked)
	elseif not want and wallTicker then
		wallTicker:Cancel()
		wallTicker = nil
	end
	want = any and db.combo and true or false
	if combos and want ~= listening then
		listening = want
		if want then
			combos:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
			combos:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
		else
			combos:UnregisterAllEvents()
		end
	end
end

-- The settings changed, or every nameplate did: the same, and no plate stays faded once walls are off. One behind
-- a wall is told again: hidden or faded, as the setting now says.
function D.Walls()
	local look = T.db.on and T.db.walls ~= "full"
	if T.db.walls ~= "hide" then Hurry() end   -- (seen at once now: nothing waits for a look)
	Watch()
	for _, plate in pairs(active) do
		if plate.unseen and T.db.walls ~= "hide" then
			plate.unseen = nil
			plate:Fade()
		end
		if not look then
			plate.wallReads = nil
			plate:Wall(false)
		elseif plate.behind then
			plate:Wall(true, true)
		end
	end
end

-- Settings changed: lay out every plate again, spares included.
local function Rearrange()
	ns.Auras.waiting = false
	for _, plate in pairs(active) do
		plate:Arrange()
		plate:Update()
	end
	for _, plate in ipairs(spares) do plate:Arrange() end
	for plate in pairs(idle) do plate:Arrange() end
end

-- The plate's parts or the game's style changed: the housing's height again (P.Measure: every plate laid out again
-- where it changed), and every plate painted.
function D.Restyle()
	if P.Measure() then Rearrange() end
	for plate in pairs(P.all) do plate:Paint() end
end

-- Enemies' or friendly players' plates shown or hidden (the game's keys, its settings): friendly NPCs' follow, and
-- friendly players' stay as you put them. A frame later, once the key has written both. Guild names told at once.
local SWITCHES = { nameplateShowEnemies = true, [FRIEND_PLATES] = true }
local switching = false
local function Switched()
	switching = false
	Settings()
end

local HANDLERS = {
	CVAR_UPDATE = function(name)
		P.Styled(name)
		if name == GUILD_LINE then return D.Guilds() end
		-- Minions drawn smaller by the game or not: their names take the size that goes with it (Plate:UpdateName).
		if name == SIMPLE then return Each("UpdateName") end
		if switching or not SWITCHES[name] then return end
		switching = true
		C_Timer.After(0, Switched)
	end,
	NAME_PLATE_UNIT_ADDED = function(unit) Added(unit) end,
	NAME_PLATE_UNIT_REMOVED = function(unit)
		if not Secret(unit) and type(unit) == "string" then Removed(unit) end
	end,
	PLAYER_TARGET_CHANGED = function() Retarget("target") end,
	PLAYER_FOCUS_CHANGED = function() Retarget("focus") end,
	RAID_TARGET_UPDATE = function() Each("UpdateMark") end,
	UPDATE_MOUSEOVER_UNIT = function() Hover() end,
	UNIT_POWER_FREQUENT = function(_, kind)
		if kind == "COMBO_POINTS" then Combos() end
	end,
	UNIT_DISPLAYPOWER = Combos,
	-- Someone joined or left a guild, you among them: the line under a player's name, and whether it is yours.
	PLAYER_GUILD_UPDATE = function() Each("UpdateName") end,
	-- Threat colors depend on group and role. (Told at the frame's end with the rest of a burst: Plate:ColorSoon.)
	GROUP_ROSTER_UPDATE = function() Each("ColorSoon") end,
	-- A pet come or gone (yours: the only one listened for): the game's setting for minions' nameplates goes with
	-- it (out of a fight).
	UNIT_PET = function() Settings() end,
	-- How your pet stands with what it fights moves with that unit's threat list and with your own standing: no
	-- event of the pet's plate says so. Its bar is looked at again whenever anyone's does: once a frame, however
	-- many lists moved in it. (Listened for only while something of yours has a plate: Mine.)
	UNIT_THREAT_LIST_UPDATE = function()
		for plate in pairs(P.mine) do
			if active[plate.nameplate] == plate then plate:ColorSoon() end
		end
	end,
	PLAYER_ROLES_ASSIGNED = function() Each("ColorSoon") end,
	-- A fight begins: the store grows toward what is on screen, a plate a frame.
	PLAYER_REGEN_DISABLED = function()
		if not stocking then
			stocking = true
			C_Timer.After(0.5, Stock)   -- past the fight's first moments, which are busy enough
		end
	end,
	-- Work deferred by combat lockdown.
	PLAYER_REGEN_ENABLED = function()
		if settingsWaiting then Settings() end
		if syncWaiting then Sync() end
		-- Your pet's plate, come in the fight, goes over the rest now.
		if P.layering then
			P.layering = false
			Each("Layer")
		end
		-- A plate given another kind of unit in the fight takes that kind's sizes now.
		if P.fitting then
			P.fitting = false
			Each("Fit")
		end
		-- Only the plates whose aura groups waited (built in the fight, or a setting changed in it).
		if ns.Auras.waiting and not ns.Auras.Restricted() then ns.Auras.CatchUp() end
	end,
	ADDON_RESTRICTION_STATE_CHANGED = function()
		if ns.Auras.waiting and not ns.Auras.Restricted() then ns.Auras.CatchUp() end
	end,
	PLAYER_ENTERING_WORLD = function()
		if Sideways() then Each("Berth") end
		Sync()
		Settings()
	end,
}
HANDLERS.UNIT_THREAT_SITUATION_UPDATE = HANDLERS.UNIT_THREAT_LIST_UPDATE

-- The game's events by what they are about, each lot under its own clock. Your pet's (`player`) are yours alone.
local HEARD = {
	{ clock = "plates: nameplates come and go", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" },
	{ clock = "plates: target, focus and mouse", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UPDATE_MOUSEOVER_UNIT",
		"RAID_TARGET_UPDATE" },
	{ clock = "plates: the game's settings and your group", "CVAR_UPDATE", "PLAYER_GUILD_UPDATE", "GROUP_ROSTER_UPDATE",
		"PLAYER_ROLES_ASSIGNED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED",
		"PLAYER_ENTERING_WORLD" },
	{ clock = "plates: your pet comes or goes", player = true, "UNIT_PET" },
}
local function Heard(_, event, ...) HANDLERS[event](...) end

-- The plates of what is yours came or went (Plate.lua): anyone's threat is listened to only while there is one.
local threats, minding
local function Mine()
	local want = next(P.mine) ~= nil
	if not threats or want == minding then return end
	minding = want
	if want then
		threats:RegisterEvent("UNIT_THREAT_LIST_UPDATE")
		threats:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
	else
		threats:UnregisterAllEvents()
	end
end

function D.Start()
	if started then return end
	started = true
	P.Measure()   -- (the housing's height before the first plate is made)
	hidden = CreateFrame("Frame")
	hidden:Hide()
	store = CreateFrame("Frame")
	store:Hide()

	for _, lot in ipairs(HEARD) do
		local events = CreateFrame("Frame")
		for _, event in ipairs(lot) do
			if lot.player then events:RegisterUnitEvent(event, "player") else events:RegisterEvent(event) end
		end
		events:SetScript("OnEvent", Shy.Clocked(lot.clock, Heard))
	end
	-- Registered only while they are read: your combo points (Watch), your own minions' threat (Mine).
	combos = CreateFrame("Frame")
	combos:SetScript("OnEvent", Shy.Clocked("plates: combo points", Heard))
	threats = CreateFrame("Frame")
	threats:SetScript("OnEvent", Shy.Clocked("plates: your pet's threat", Heard))
	P.Mine = Mine
	Mine()

	-- A new scale for the screen: every plate laid on its new whole pixels (its bar, its look's frame).
	local rescaled = CreateFrame("Frame")
	rescaled:RegisterEvent("UI_SCALE_CHANGED")
	rescaled:RegisterEvent("DISPLAY_SIZE_CHANGED")
	rescaled:SetScript("OnEvent", Shy.Clocked("plates: laid again for the screen's scale", Rearrange))
	-- Plates set colors directly (restricted regions), so repaint on a theme change. The spares too.
	-- The target's mark follows the look too, when the look picks it.
	Shy:On("SHY_THEME", function()
		D.Restyle()   -- (a look that wears the game's art may change the housing's height)
		if ns.T.db.target == "look" then
			for _, plate in pairs(active) do plate:UpdateTarget() end
		end
	end)
	-- What your damage over time still has to deal on a mob changed (ShyDots).
	Shy:On("SHY_DOTS", function(guid)
		if not ns.Doom or guid == nil or Secret(guid) then return end
		local plate = byGuid[guid]
		if plate and active[plate.nameplate] == plate then ns.Doom.Update(plate) end
	end)
	-- A tank's or healer's layout put on or taken off: threat colors read by your role (Shy.Role).
	Shy:On("SHY_ROLE", function() Each("UpdateColor") end)
-- How you are read, picked here or on the threat meter: the same colors at once.
Shy:On("SHY_THREAT_ROLE", function() Each("UpdateColor") end)
	-- A quest dialog has the screen: the plates in the world fade with the rest (Shy.Immersion).
	Shy:On("SHY_IMMERSION_QUIET", function(level)
		ns.quiet = level
		for _, plate in pairs(active) do
			if plate.Fade then plate:Fade() end
		end
	end)
	-- Settings goes after Sync: Sync's SHY_NAMEPLATES lets ShyTweaks hand over or take back the two name settings.
	ns.OnApply(function()
		Sideways()
		Sync()
		Settings()
		Rearrange()
	end)
	Sideways()
	Sync()
	Settings()
	Stock()
end

function D.PlateOn(nameplate)
	return active[nameplate]
end

-- One setting changed: only what it touches.
--   D.Tell(...)   every plate on screen runs these: a plate's method by name, or a function given the plate
--   D.Relay()     sizes, fonts and debuff rows: every plate laid out again, the spares too
--   D.Game()      the game's settings held while the plates are on
function D.Tell(...)
	local steps = select("#", ...)
	for _, plate in pairs(active) do
		if plate.unit and plate.read.Exists(plate.unit) then
			for i = 1, steps do
				local step = select(i, ...)
				if type(step) == "function" then step(plate) else plate[step](plate) end
			end
		end
	end
end
D.Relay = Rearrange
D.Game = Settings

--   D.Guilds()    guild names as the game's setting has them: the names told again when it changed
function D.Guilds()
	local on = GetCVar(GUILD_LINE) ~= "0"
	if on == ns.guilds then return end
	ns.guilds = on
	D.Tell("UpdateName", "Berth")
end

-- Turned on while the game shows no nameplates (enemies' hidden with V, or shown only in a fight, which the game does
-- unless "always show" is on), nothing would show: they come on, and chat says so. What they were is kept
-- (db.cvars), given back when the plates go off or you leave. Only as they're turned on: hidden again later, they
-- stay hidden. Not in a fight (the game refuses then).
function D.Reveal()
	if InCombatLockdown() then return end
	local db, told = T.db, {}
	for _, name in ipairs(REVEAL_ORDER) do
		local now = GetCVar(name)
		if now == "0" then
			if db.cvars[name] == nil then db.cvars[name] = now end
			SetCVar(name, "1")
			told[#told + 1] = REVEAL[name]
		end
	end
	if #told == 0 then return end
	local said = #told == 1 and told[1] or (table.concat(told, ", ", 1, #told - 1) .. " and " .. told[#told])
	T:Print(("nameplates now show %s."):format(said))
end

-- Public API (see ShyPlates.lua).
function T:Tag(nameplate, info)
	local plate = active[nameplate]
	-- (A plate still waiting takes its tag as it's put on: SHY_NAMEPLATE asks again.)
	if not plate then return waitingOn[nameplate] ~= nil end
	plate:SetTag(info)
	return true
end

function T:Room(nameplate)
	local plate = active[nameplate]
	if not plate then return nil end
	return plate.root, plate:Room()
end

-- Going back to the game's UI (Shy.Leave): every nameplate setting held here as you had it, and left alone after.
if Shy.Leave then
	Shy.Leave.Part({ id = "plates", order = 33, title = Shy.Leave.OPTIONS,
		has = function() return T.db ~= nil and next(T.db.cvars) ~= nil end,
		back = function()
			ns.left = true
			for name, was in pairs(T.db.cvars) do
				if GetCVar(name) ~= nil then SetCVar(name, was) end
			end
			wipe(T.db.cvars)
		end })
end
