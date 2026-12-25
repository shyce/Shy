-- Puts a plate on each nameplate, passes events on to the plates, and sets the game settings plates need.
--
-- Blizzard's UnitFrame is moved to a hidden parent. Hiding or fading it wouldn't last, since Blizzard sets its alpha. It
-- keeps its events, so it's up to date when we give it back. Its WidgetContainer and SoftTargetFrame stay on the
-- nameplate. Don't write fields on Blizzard's frames or call their nameplate functions, that causes taint.
--
-- Some nameplates stay Blizzard's: forbidden ones (friends in instances), your own, objects, and widget-only ones.
--
-- Two frames on each plate are for the game: `bounds` is the area you can click, `berth` the space it takes up when
-- the game stacks nameplates.

local ADDON, ns = ...
local T, L, U, P = ns.T, ns.Layout, ns.Units, ns.Plate
local Secret = ns.Secret

local D = {}
ns.Driver = D

local SPARES = 12          -- plates built before they're needed
-- Out of combat we build more spares in busy places. Spares and plates in use together reach the most plates seen at
-- once this session (`most`) plus `margin`, up to `ceiling`, the most nameplates the game has. Plates are never
-- freed, because the game can't free a frame.
local CROWD = { margin = SPARES, ceiling = 40, most = 0 }
local HOVER_TICK = 0.1     -- seconds between checks for the mouse leaving a plate. The game has no event for that

local active = {}          -- [nameplate] = our plate on it
local byUnit = {}          -- [unit token] = our plate
local spares = {}          -- built plates that aren't on a nameplate
-- A released plate stays on its nameplate, hidden. The game reuses its nameplates, so the next unit there can often
-- take it without moving anything. A unit that comes back gets the plate it had.
local idle, idling = {}, 0 -- [plate] = true for every released plate, and how many. plate.home is its nameplate
local seated = {}          -- [nameplate] = the plate released there
local loose = {}           -- [plate] = true for released plates whose nameplate has another plate now
local parked = {}          -- [GUID] = the released plate that last showed it
-- While plates hide behind walls, a new unit's plate isn't visible until the first wall check (Look). We wait to set it
-- up until then. When you turn the camera, most are gone again by that time.
local waiting = {}         -- [unit token] = its nameplate
local waitingOn = {}       -- [nameplate] = the unit
local stood = {}           -- [nameplate] = the Blizzard UnitFrame we hid
local owner = setmetatable({}, { __mode = "k" })    -- [Blizzard UnitFrame] = its nameplate
local hooked = setmetatable({}, { __mode = "k" })   -- [Blizzard UnitFrame] = true once we hooked UpdateHitTestArea
local hidden, store        -- hidden parents, for Blizzard's frames and for spares
local hoverTicker
local started = false
local hadTarget   -- if you had a target at the last change. nil before the first

-- Spares

local building          -- coroutine building the next spare across frames
-- Spares are built without a debuff row. A plate gets its row the first time it shows one (Auras.Attach).
local function NewPlate()
	local plate = P.Create(store, U)
	plate.root:Hide()
	return plate
end

-- Building a plate is slow, so spares are built bit by bit in a coroutine, at most `slice` ms per frame. P.Create calls
-- P.Pace between the parts of a plate, and P.Pace yields when the next part might not fit.
--
-- `part` is how long the slowest recent part took, `whole` the slowest recent plate. Both shrink by `forget` each time,
-- so one slow build doesn't count forever.
local BUILD = { slice = 1, part = 0, whole = 0, forget = 0.9 }
-- `stocking` is true while Stock has work left. `refused` is true once a build failed in combat: spares are only built
-- out of combat after that.
local stocking, refused = false, false
local soon = false          -- Later runs next frame. Spares wait for it
local turn                  -- when this step began
local paced                 -- when the current part began
local share = BUILD.slice   -- ms this step may take
local onScreen = 0          -- our plates currently on nameplates
local Restock
function P.Pace()
	if not building or coroutine.running() ~= building then return end
	local now = debugprofilestop()
	BUILD.part = math.max(now - (paced or turn), BUILD.part * BUILD.forget)
	paced = now
	if now - turn + BUILD.part >= share then
		coroutine.yield()
		paced = debugprofilestop()
	end
end
-- Builds spares until there are enough.
local function Stock()
	-- In combat, keep as many spares as there are plates on screen, in case of another pull that size.
	-- PLAYER_REGEN_DISABLED fires just before the lockdown starts, so check UnitAffectingCombat too.
	local fighting = InCombatLockdown() or UnitAffectingCombat("player")
	local want = SPARES
	if fighting then want = math.min(math.max(SPARES, onScreen), SPARES * 2) end
	local held = #spares + idling
	local short = held < want
	if not fighting and not short then
		short = onScreen + held < math.min(CROWD.most + CROWD.margin, CROWD.ceiling)
	end
	if not building and not short then
		stocking = false
		return
	end
	stocking = true
	if fighting and refused then
		C_Timer.After(0.1, Restock)
		return
	end
	if soon or ns.Auras.Busy() then
		C_Timer.After(0, Restock)
		return
	end
	-- P.Left is the time plates may still use this frame. If there's none left, try again next frame.
	share = math.min(BUILD.slice, P.Left())
	if share <= 0 or not P.Fits(BUILD.part) then
		C_Timer.After(0, Restock)
		return
	end
	if not building then building = coroutine.create(NewPlate) end
	turn = debugprofilestop()
	paced = turn
	local ok, plate = coroutine.resume(building)
	P.Spend(turn)
	if not ok then
		building = nil
		geterrorhandler()(plate)
		if not fighting then
			stocking = false
			return
		end
		refused = true
	elseif coroutine.status(building) == "dead" then
		building = nil
		spares[#spares + 1] = plate
	end
	C_Timer.After(0, Restock)
end
Restock = Shy.Clocked("plates: spare plates", Stock)
-- Returns a new plate right away, for when there are no spares. Finishes a half-built one if there is one.
local function Built()
	local thread = building
	if thread then
		building, turn = nil, math.huge   -- P.Pace won't yield now
		paced = debugprofilestop()
		local ok, plate = coroutine.resume(thread)
		if ok and coroutine.status(thread) == "dead" then return plate end
		if not ok then geterrorhandler()(plate) end
	end
	return NewPlate()
end
D.Built = Shy.Clocked("plates: one comes, built on the spot", function()
	local from = debugprofilestop()
	local plate = Built()
	BUILD.whole = math.max(debugprofilestop() - from, BUILD.whole * BUILD.forget)
	P.Spend(from)
	return plate
end)

-- Takes a released plate off the lists of free ones.
local function Wake(plate)
	idle[plate] = nil
	idling = idling - 1
	loose[plate] = nil
	if seated[plate.home] == plate then seated[plate.home] = nil end
	if plate.parked and parked[plate.parked] == plate then parked[plate.parked] = nil end
	plate.parked = nil
end

-- The debuff icons are the slowest part of a plate to build (the game makes ten buttons per group), and a plate keeps
-- them forever. So we try to give enemies plates that have them already, and friends plates that don't. `rowed` means
-- a unit needs them.
local function Matches(plate, rowed)
	return ((plate.auras or plate.auraMaking) ~= nil) == rowed
end
local function Matching(set, rowed)
	for plate in pairs(set) do
		if Matches(plate, rowed) then return plate end
	end
end
-- Spares have no debuff icons.
local function MatchingSpare(rowed)
	if not rowed then return table.remove(spares) end
end
-- If a unit's plate will need debuff icons. Same rule as Plate:IsFriend, for a unit that has no plate yet.
local function Rowed(unit)
	if not ns.Auras.Any() then return false end
	return not ((U.Stance(unit) == "friendly" and not U.CanAttack(unit)) or U.Bystander(unit))
end

-- Picks a plate for a unit that appeared on `nameplate`, in this order:
--   1. the plate that last showed this unit
--   2. if the plate released here doesn't match (Matches): a matching loose, idle or spare plate
--   3. the plate released here
--   4. a matching loose, spare or idle plate
--   5. any loose plate, spare, idle plate, or a newly built one
-- If plate.home is another nameplate, the caller has to move it.
local function Acquire(nameplate, guid, rowed)
	local plate = guid and parked[guid]
	local here, spare = seated[nameplate], nil
	if not plate and here and not Matches(here, rowed) then
		-- The plate released here is better for another unit. Look for a free one that matches.
		plate = Matching(loose, rowed) or Matching(idle, rowed)
		if not plate then spare = MatchingSpare(rowed) end
	end
	local taken = plate or spare
	if taken and here and taken ~= here and taken.home ~= nameplate then
		-- Another plate takes this nameplate, so the one released here becomes loose.
		seated[nameplate] = nil
		loose[here] = true
	end
	if not taken then
		plate = here or Matching(loose, rowed)
		if not plate then
			spare = MatchingSpare(rowed)
			if not spare then plate = Matching(idle, rowed) or next(loose) end
		end
	end
	if plate then
		Wake(plate)
		return plate
	end
	plate = spare or table.remove(spares)
	if not plate then
		plate = Matching(idle, rowed) or next(idle)
		if plate then Wake(plate) else plate = D.Built() end
	end
	-- We took a spare or built a plate, so build more spares, starting next frame.
	if not stocking then
		stocking = true
		C_Timer.After(0, Restock)
	end
	return plate
end

-- byGuid[GUID] is the plate on screen for that unit, so a change to one unit updates one plate. blind[plate] is true
-- for plates whose GUID is secret. Any change could be theirs, so they're always updated too.
local byGuid, blind = {}, {}
local function Index(plate)
	onScreen = onScreen + 1
	if onScreen > CROWD.most then
		CROWD.most = onScreen
		if not stocking then
			stocking = true
			C_Timer.After(0, Restock)
		end
	end
	if plate.guid then byGuid[plate.guid] = plate else blind[plate] = true end
end
local function Unindex(plate)
	if plate.nameplate then onScreen = math.max(0, onScreen - 1) end
	if plate.guid and byGuid[plate.guid] == plate then byGuid[plate.guid] = nil end
	blind[plate] = nil
end

-- Hides a plate and leaves it on its nameplate, to use again. Your pet's plate isn't parented to its nameplate
-- (Plate:Layer), so that one becomes a spare.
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
	local was = seated[plate.home]
	if was and was ~= plate then loose[was] = true end
	seated[plate.home] = plate
	if guid then
		parked[guid] = plate
		plate.parked = guid
	end
end

-- Blizzard's frame

-- Makes our plate the clickable area.
local function Claim(nameplate, plate)
	if nameplate:CanChangeHitTestPoints() then nameplate:SetAllHitTestPoints(plate.bounds) end
end

-- Hides Blizzard's frame on a nameplate. Returns false if we can't.
local function StandDown(nameplate)
	local frame = nameplate.UnitFrame
	if not frame or frame:IsForbidden() then return false end
	-- Move these two off before hiding the frame. Otherwise they'd be hidden and shown again, running their scripts twice.
	frame.WidgetContainer:SetParent(nameplate)
	frame.SoftTargetFrame:SetParent(nameplate)
	frame:SetParent(hidden)
	stood[nameplate] = frame
	owner[frame] = nameplate
	if not hooked[frame] then
		hooked[frame] = true
		-- Blizzard resets the clickable area here, so set ours again.
		hooksecurefunc(frame, "UpdateHitTestArea", function(self)
			local plate = active[owner[self]]
			if plate then Claim(plate.nameplate, plate) end
		end)
	end
	return true
end

-- Undoes StandDown. Leave `back` false when the game is removing the nameplate, as it then takes care of the UnitFrame.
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

-- A nameplate keeps our stacking frame after we leave it. If its next unit stays Blizzard's, set theirs again.
local claimed = setmetatable({}, { __mode = "k" })
local function Unclaim(nameplate)
	if not claimed[nameplate] then return end
	claimed[nameplate] = nil
	local frame = nameplate.UnitFrame
	if frame and not frame:IsForbidden() then nameplate:SetStackingBoundsFrame(frame) end
end

-- Units added and removed

-- Defined below.
local Watch, Hurry, Soon

-- If this unit gets a plate from us. Your own nameplate is compared by frame because UnitIsUnit can be secret.
local function Ours(unit, nameplate)
	if nameplate == C_NamePlate.GetNamePlateForUnit("player") then return false end
	if UnitNameplateShowsWidgetsOnly(unit) or UnitIsGameObject(unit) then return false end
	return true
end

-- The steps of adding and removing a plate, timed separately for the task manager.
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
		nameplate:SetStackingBoundsFrame(plate:Stake())
	end),
	back = Shy.Clocked("plates: one goes, the game's pieces given back", StandUp),
	away = Shy.Clocked("plates: one goes, put away", Release),
	-- For a unit that left while it was waiting, so it never had a plate.
	unworn = Shy.Clocked("plates: one goes before it was dressed", StandUp),
}

local function Removed(unit)
	local waited = waiting[unit]
	if waited then
		waiting[unit], waitingOn[waited] = nil, nil
		STEPS.unworn(waited, false)
		if not next(waiting) and not next(active) then Watch() end   -- nothing left to watch
		return
	end
	local plate = byUnit[unit]
	if not plate then return end
	byUnit[unit] = nil
	local nameplate = plate.nameplate
	active[nameplate] = nil
	-- Before the plate is detached, so addons with frames anchored to it (ShyHits) can remove them.
	Shy:Fire("SHY_NAMEPLATE_GONE", nameplate, unit)
	STEPS.back(nameplate, false)
	STEPS.away(plate)
	if not next(active) then Watch() end
end

-- If a unit's plate must show at once, without waiting for a wall check: your own pets and totems, and players who can
-- attack you.
local function Urgent(unit)
	if T.db.walls ~= "hide" then return true end
	local minion = UnitIsMinion(unit)
	if not Secret(minion) and minion then
		local mine = UnitIsOwnerOrControllerOfUnit("player", unit)
		if not Secret(mine) and mine then return true end
	end
	return T.db.wallFoes and U.Threatens(unit)
end

-- Gives a unit its plate.
local function Dress(unit, nameplate)
	local rowed = Rowed(unit)
	local plate = Acquire(nameplate, U.Guid(unit), rowed)
	plate.nameplate = nameplate
	active[nameplate], byUnit[unit] = plate, plate
	if plate.home ~= nameplate then
		plate.home = nameplate
		STEPS.move(plate, nameplate)
	end
	-- Invisible until the first wall check, so a plate behind a wall doesn't flash up. Same exceptions as in Urgent.
	plate.unseen = T.db.walls == "hide"
	STEPS.dress(plate, unit)
	if plate.unseen and (plate.minion == "mine" or (T.db.wallFoes and plate.read.Threatens(unit))) then
		plate.unseen, plate.veil = false, false   -- `veil` false means no fade in
		plate:Fade()
	end
	Index(plate)
	STEPS.place(plate, nameplate)
	Shy:Fire("SHY_NAMEPLATE", unit)
	Watch()
end

-- Plates may only use so many ms per frame, so a crowd that appears at once gets its plates over a few frames.
-- Plate.lua keeps count (P.Room, P.Fits, P.Spend).

-- If there's time this frame to give this unit a plate. It takes longer when no built plate is free.
local function Fits(nameplate, guid)
	if (guid and parked[guid]) or seated[nameplate] or next(loose) or spares[1] or next(idle) then return P.Room() end
	return P.Fits(BUILD.whole)
end

-- Dress, with its time counted. `was` keeps a plate built along the way from counting twice.
local function Put(unit, nameplate)
	local from, was = debugprofilestop(), P.Spent()
	Dress(unit, nameplate)
	P.Spend(from, was)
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
	-- Anything that isn't urgent or doesn't fit waits: for the next frame, or for a wall check while plates hide.
	local hide = T.db.walls == "hide"
	if Urgent(unit) and (hide or Fits(nameplate, U.Guid(unit))) then return Put(unit, nameplate) end
	waiting[unit], waitingOn[nameplate] = nameplate, unit
	if not hide then Soon() end
	Watch()
end

-- Gives waiting units their plates, as many as fit in this frame. The rest get theirs next frame.
-- `which` is a unit token like "target". With it, only that unit gets its plate, always at once.
function Hurry(which)
	if which then
		-- By frame first, since UnitIsUnit can be secret.
		local nameplate = C_NamePlate.GetNamePlateForUnit(which)
		local unit = nameplate and waitingOn[nameplate]
		if not unit then
			for other in pairs(waiting) do
				local same = UnitIsUnit(other, which)
				if not Secret(same) and same then unit, nameplate = other, waiting[other] break end
			end
		end
		if unit then
			waiting[unit], waitingOn[nameplate] = nil, nil
			Put(unit, nameplate)
		end
		return
	end
	local left = false
	for unit, nameplate in pairs(waiting) do
		if not P.Room() then
			left = true
			break
		end
		if Fits(nameplate, U.Guid(unit)) then
			waiting[unit], waitingOn[nameplate] = nil, nil
			Put(unit, nameplate)
		else
			left = true
		end
	end
	if left then Soon() end
end
D.Hurry = Hurry
-- Runs the frame after Soon. While plates hide behind walls, new ones also need their first wall check here.
local First
local Later = Shy.Clocked("plates: those still waiting dressed", function()
	soon = false
	Hurry()
	if T.db.walls ~= "hide" then return end
	for nameplate, plate in pairs(active) do
		if plate.unseen then First(nameplate, plate) end
	end
end)
function Soon()
	if soon then return end
	soon = true
	C_Timer.After(0, Later)
end

-- Adds or removes all plates to match the on/off setting. Turning off gives the clickable areas back, which isn't
-- allowed in combat, so that waits until it's over.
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
	if not T:IsOn() then P.Deafen() end   -- stops listening for unit events
	D.Walls()
	-- ShyTweaks takes back or gives up its name settings on this event. Those aren't your changes.
	ns.Game.Quiet(function() Shy:Fire("SHY_NAMEPLATES") end)
end

-- The game's settings
--
-- The game doesn't let addons change nameplate settings in combat, so changes wait until it's over.
--
-- While plates are on we need some of these at a certain value. db.cvars keeps what they were, and we put that back
-- when plates go off. Settings that mean the same as one of ours are in Game.lua instead.

-- Nameplates for friendly players' pets, totems and guardians. The game has no separate setting for your own pet, so
-- this is on for "Friendly pets" (db.pets) and also while your pet is out and gets a health bar (db.ownPet). Otherwise
-- it's off, because the game only has 40 nameplates. Changing it in the game's options changes "Friendly pets" too.
local PET_PLATES = "nameplateShowFriendlyPlayerMinions"
-- The setting above only works while this is on.
local FRIEND_PLATES = "nameplateShowFriendlyPlayers"
local GUILD_LINE = "UnitNamePlayerGuild"
-- Who stacks. We turn it on for everyone until you pick (db.stack), here or in the game's options.
local STACK = "nameplateStackingTypes"
-- The choices, as the game's two switches: enemies, friends.
local STACKS = { all = { true, true }, enemies = { true, false }, friends = { false, true }, none = { false, false } }
-- [cvar] = value, for changes you made in combat. STACK's value is a key of STACKS.
local wishes = {}
-- The same for settings that hold several switches: [cvar] = { [index] = true or false }.
local flagWishes = {}
-- D.Reveal turns these on. The texts are for its chat message.
local REVEAL = { nameplateShowEnemies = "for enemies", nameplateShowFriendlyNpcs = "for friendly NPCs",
	nameplateShowAll = "out of combat too" }
local REVEAL_ORDER = { "nameplateShowEnemies", "nameplateShowFriendlyNpcs", "nameplateShowAll" }
-- The size of far nameplates. We keep it at full size, as thin lines flicker when a plate changes size with the camera.
local MIN_SCALE = "nameplateMinScale"
-- Which units the game draws small and without a name. We turn it off for friendly players and NPCs, since ours can
-- show just a name. If you change it in the game's options we leave it alone (db.simplePick).
local SIMPLE = "nameplateSimplifiedTypes"
-- The settings we may keep in db.cvars. Settings puts back any other it finds there.
local HELD = { [PET_PLATES] = true, [FRIEND_PLATES] = true, [STACK] = true, [MIN_SCALE] = true,
	[SIMPLE] = true }
for name in pairs(L.WALL.cvars) do HELD[name] = true end
local NPC_PLATES = "nameplateShowFriendlyNpcs"
local settingsWaiting = false
local revealWaiting = false   -- D.Reveal was called in combat and has something to show
local revealDone              -- its `done`, kept until then

-- Sets a cvar to `value` ("1" if nil) while `wanted`. After that, puts back what it was.
local function Hold(db, name, wanted, value)
	value = value or "1"
	if wanted then
		local now = GetCVar(name)
		if now == nil then return end
		if db.cvars[name] == nil then db.cvars[name] = now end
		if now ~= value then SetCVar(name, value) end
	elseif db.cvars[name] ~= nil then
		SetCVar(name, db.cvars[name])
		db.cvars[name] = nil
	end
end

-- Who stacks right now, as a key of STACKS. nil if the game doesn't have the setting.
local function Stacks()
	local kinds = Enum.NamePlateStackType
	local enemies, friends = Shy.Flag(STACK, kinds.Enemy), Shy.Flag(STACK, kinds.Friendly)
	if enemies == nil then return nil end
	if enemies then return friends and "all" or "enemies" end
	return friends and "friends" or "none"
end

-- Sets who stacks. Returns true if the game accepted it. `writing` tells the CVAR_UPDATE handler it's not your change.
local writing = false
local function Stack(who)
	local kinds, want = Enum.NamePlateStackType, STACKS[who]
	writing = true
	local took = Shy.SetFlags(STACK, { [kinds.Enemy] = want[1], [kinds.Friendly] = want[2] })
	writing = false
	return took
end

-- Applies your choice if you just made one. Without one, everyone stacks while plates are on.
local function Stacking(db)
	if Stacks() == nil then return end
	local wish = wishes[STACK]
	if wish then
		wishes[STACK] = nil
		db.stack = false
		db.cvars[STACK] = nil   -- it's your choice now, so don't undo it later
		if Stacks() ~= wish and not Stack(wish) then
			T:Print("the game wouldn't change who stacks. You can set it under Options, Nameplates, Stack Nameplates.")
		end
	elseif db.on and db.stack then
		if Stacks() == "all" then return end
		local was = GetCVar(STACK)
		if Stack("all") and db.cvars[STACK] == nil then db.cvars[STACK] = was end
	elseif db.cvars[STACK] ~= nil then
		SetCVar(STACK, db.cvars[STACK])
		db.cvars[STACK] = nil
	end
end

-- Writes the other changes from `wishes`, and those from `flagWishes`.
local function Numbers()
	-- Shared settings go first. One cvar can hold both kinds of switch, and after a write here Game.Heard reads it all
	-- back. That would undo a change you made to a shared one in the same fight.
	if next(flagWishes) then ns.Game.Sync(T.db) end
	for name, switches in pairs(flagWishes) do
		flagWishes[name] = nil
		Shy.SetFlags(name, switches)
	end
	for name, value in pairs(wishes) do
		if name ~= STACK then
			wishes[name] = nil
			SetCVar(name, value)
		end
	end
end

-- The game's keys for hiding nameplates leave friendly NPCs' showing. So we hide those once all others are hidden, and
-- show them again with the rest.
local function AllOff(db)
	if db.on and not Shy.PlatesShown() then
		if GetCVar(NPC_PLATES) == "1" then
			SetCVar(NPC_PLATES, "0")
			db.npcsAway = true
		end
	elseif db.npcsAway then
		db.npcsAway = nil
		-- If our plates were turned off meanwhile and there's a saved value, Settings puts that back instead.
		if (db.on or db.cvars[NPC_PLATES] == nil) and GetCVar(NPC_PLATES) == "0" then SetCVar(NPC_PLATES, "1") end
	end
end

-- Turns the game's Simplify Nameplates off for friends (see SIMPLE).
local function Unsimplified(db)
	local kinds = Enum.NamePlateSimplifiedType
	if db.on and not db.simplePick then
		local now = GetCVar(SIMPLE)
		if now == nil or not kinds then return end
		if db.cvars[SIMPLE] == nil then db.cvars[SIMPLE] = now end
		Shy.SetFlags(SIMPLE, { [kinds.FriendlyPlayer] = false, [kinds.FriendlyNpc] = false })
	elseif db.cvars[SIMPLE] ~= nil then
		SetCVar(SIMPLE, db.cvars[SIMPLE])
		db.cvars[SIMPLE] = nil
	end
end

-- True while Settings runs, so the CVAR_UPDATE handler can tell our changes from yours.
local holding = false

-- Writes all the game settings above. Also runs when you enter or leave an instance.
local function Settings()
	if ns.left then return end   -- you went back to the game's UI, see Shy.Leave below
	if InCombatLockdown() then
		settingsWaiting = true
		return
	end
	settingsWaiting = false
	holding = true
	local db = T.db
	local minions = db.pets or (db.ownPet and UnitExists("pet") and not db.petAway)
	Hold(db, PET_PLATES, db.on and not IsInInstance(), minions and "1" or "0")
	-- If you turn friendly players' nameplates off (Shift + V, or the game's options), they stay off until you turn them
	-- on again. Your pet's goes with them.
	local friends, held = GetCVar(FRIEND_PLATES), db.on and not IsInInstance() and minions and true or false
	if held and db.cvars[FRIEND_PLATES] ~= nil and friends == "0" then
		db.friendsOff = true
		db.cvars[FRIEND_PLATES] = nil
	elseif db.friendsOff and friends == "1" and db.cvars[FRIEND_PLATES] == nil then
		db.friendsOff = nil
	end
	Hold(db, FRIEND_PLATES, held and not db.friendsOff, "1")
	Hold(db, MIN_SCALE, db.on, "1")
	for name, value in pairs(L.WALL.cvars) do Hold(db, name, db.on and db.walls ~= "full", value) end
	Stacking(db)
	Numbers()
	Unsimplified(db)
	AllOff(db)
	D.Guilds()
	for name in pairs(db.cvars) do
		if not HELD[name] and not (db.on and REVEAL[name]) then Hold(db, name, false) end
	end
	holding = false
	ns.Game.Sync(db)
end

-- You changed Friendly Players > Minions in the game's options. That's our "Friendly pets", and off hides your own
-- pet's plate too (db.petAway).
local function Minions(db)
	local on = GetCVar(PET_PLATES) == "1"
	db.pets = on
	db.petAway = (not on) or nil
	if db.cvars[PET_PLATES] ~= nil then db.cvars[PET_PLATES] = on and "1" or "0" end
	Settings()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- You changed Simplify Nameplates in the game's options.
local function Simplified(db)
	db.simplePick = true
	db.cvars[SIMPLE] = nil
end

-- Works out L.BERTH.wide. Returns true if it changed.
--
-- Two nameplates don't stack if they're nameplateOverlapH of their width apart. At the default 0.8 their ends can still
-- overlap by a fifth. Reporting plates 1 / 0.8 times as wide prevents that.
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

-- Your own pet's plate, or nil.
local function Own()
	for plate in pairs(P.mine) do
		if active[plate.nameplate] == plate then return plate end
	end
end
D.Own = Own

-- Lists the plates to update when your target, focus or mouseover changes: the ones in `set` (the old ones), the one
-- with `guid` (the new one), and all in `blind`. The next call reuses the list.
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

-- `token` is "target" or "focus".
local function Retarget(token)
	if next(waiting) then Hurry(token) end
	local exists = UnitExists("target") and true or false
	local guid = UnitGUID(token)
	if Secret(guid) or hadTarget == nil then
		hadTarget = exists
		Each("UpdateTarget")
		return
	end
	local list = Pick(P.aimed, guid)
	for _, plate in ipairs(list) do plate:UpdateTarget() end
	-- The other plates are dimmed while you have a target.
	if exists ~= hadTarget then
		hadTarget = exists
		local dim = exists and T.db.dim or 1
		for _, plate in pairs(active) do
			if not picked[plate] then plate:Redim(dim) end
		end
	end
end

-- Only your target's plate shows combo points.
local function Combos()
	for plate in pairs(P.aimed) do
		if active[plate.nameplate] == plate then plate:UpdateCombo() end
	end
end

-- UPDATE_MOUSEOVER_UNIT doesn't fire when the mouse leaves a unit, so while a plate is under the mouse we keep
-- checking. `polled` is true for those checks.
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

-- Behind walls (see L.WALL)

local wallTicker, wallEvery, wallSoon
-- The game fades nameplates it can't see. Your own pet's plate always counts as in sight.
local function Behind(nameplate, plate)
	local alpha = nameplate:GetAlpha()
	return plate.minion ~= "mine" and not Secret(alpha) and alpha < L.WALL.cut
end
-- A new plate's first check. Leave `behind` nil to work it out.
function First(nameplate, plate, behind)
	if behind == nil then behind = Behind(nameplate, plate) end
	plate.unseen, plate.wallReads = false, nil
	if behind then plate:Wall(true) else plate:Fade() end
end
-- Checks every plate. One already checked only changes after several checks in a row agree.
local function Look()
	local wall = L.WALL
	for nameplate, plate in pairs(active) do
		local behind = Behind(nameplate, plate)
		if plate.unseen then
			First(nameplate, plate, behind)
		elseif behind == (plate.behind == true) then
			plate.wallReads = nil
		else
			plate.wallReads = (plate.wallReads or 0) + 1
			if plate.wallReads >= (plate.gone and wall.reveal or wall.reads) then
				plate.wallReads = nil
				plate:Wall(behind)
			end
		end
	end
end

local Looked = Shy.Clocked("plates: behind walls", Look)
-- Runs on wallTicker, and once soon after a new plate appears. Skips a check that comes right after another, since
-- checks only count if some time passed between them.
local wallLast = -math.huge
local Beat = Shy.Clocked("plates: the walls' beat", function()
	wallSoon = false
	local now = GetTime()
	if not wallTicker or now - wallLast < L.WALL.tick / 2 then return end
	wallLast = now
	if next(waiting) then Hurry() end
	Looked()
end)
local combos, listening
-- Starts or stops the wall checks and the combo point events. Neither runs with no plates on screen.
--
-- UNIT_POWER_FREQUENT also fires for every change of energy or mana, so it's only registered while needed.
function Watch()
	local db = T.db
	local any = db.on and (next(active) ~= nil or next(waiting) ~= nil)
	local every = (any and db.walls ~= "full") and (Shy.Moving() and L.WALL.tick or L.WALL.rest) or nil
	if every ~= wallEvery then
		if wallTicker then wallTicker:Cancel() end
		wallEvery = every
		wallTicker = every and C_Timer.NewTicker(every, Beat) or nil
	end
	-- Checks are slower while you stand still. A new plate shouldn't have to wait for that.
	if every == L.WALL.rest and next(waiting) and not wallSoon then
		wallSoon = true
		C_Timer.After(L.WALL.tick, Beat)
	end
	local combo = any and db.combo and true or false
	if combos and combo ~= listening then
		listening = combo
		if combo then
			combos:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
			combos:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
		else
			combos:UnregisterAllEvents()
		end
	end
end
D.Watch = Watch

-- Call after a change to the wall settings.
function D.Walls()
	local look = T.db.on and T.db.walls ~= "full"
	if T.db.walls ~= "hide" then Hurry() end   -- units only wait for a wall check while plates hide
	Watch()
	for _, plate in pairs(active) do
		if plate.unseen and T.db.walls ~= "hide" then
			plate.unseen = false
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

-- Settings and theme changes
--
-- P.arranged and P.styled count changes to the layout and to the art. Each plate remembers the counts it was last
-- updated for. Hidden plates catch up when they get a unit (P.Fresh).

-- Lays out every plate on screen again.
local function Rearrange()
	ns.Auras.waiting = false
	P.arranged = P.arranged + 1
	for _, plate in pairs(active) do
		plate.arranged = P.arranged
		plate:Arrange()
		plate:Update()
	end
end

local function RestyleOne(plate)
	if not plate.root:IsShown() then return end
	if plate.arranged ~= P.arranged then
		plate.arranged = P.arranged
		plate:Arrange()
		if plate.unit then plate:Update() end
	end
	if plate.styled ~= P.styled then
		plate.styled = P.styled
		plate:Paint()
	end
end

-- Redraws art and colors, a few plates per frame. P.Measure returns true if the housing's height changed, and then the
-- layout has to be done again too.
function D.Restyle()
	P.styled = P.styled + 1
	if P.Measure() then
		ns.Auras.waiting = false
		P.arranged = P.arranged + 1
	end
	local turns = Shy.Turns
	local rank = turns and turns.RANK.piece or nil
	for plate in pairs(P.all) do
		if plate.root:IsShown() then
			if turns then turns.Do(RestyleOne, plate, rank) else RestyleOne(plate) end
		end
	end
end

-- You showed or hid nameplates with the game's keys or options. Settings handles that, but a frame later, because one
-- key can change both of these.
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
		if ns.Game.Heard(name) then return end
		-- This also changes the size of pets' names.
		if name == SIMPLE then
			if not holding and T.db.on and not ns.left then Simplified(T.db) end
			return Each("UpdateName")
		end
		if name == PET_PLATES then
			if not holding and T.db.on and not IsInInstance() and not ns.left then Minions(T.db) end
			return
		end
		-- If you changed it in the game's options, stop making everyone stack.
		if name == STACK then
			local db = T.db
			if not writing and db.on and db.stack == true and Stacks() ~= "all" then
				db.stack = false
				db.cvars[STACK] = nil
			end
			return
		end
		if name == "nameplateOverlapH" then
			if Sideways() then Each("Berth") end
			return
		end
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
	PLAYER_GUILD_UPDATE = function() Each("UpdateName") end,
	-- Level colors depend on your level. PLAYER_LEVEL_UP is too early: the client still returns the old level then.
	-- Hidden plates too, since one keeps its seal if the same unit comes back.
	PLAYER_LEVEL_CHANGED = function()
		for plate in pairs(P.all) do
			plate.seal.said = nil
			if plate.unit then plate:UpdateName() end
		end
	end,
	-- Threat colors depend on your group and role. ColorSoon updates once per frame, however often these fire.
	GROUP_ROSTER_UPDATE = function() Each("ColorSoon") end,
	-- The setting for pets' nameplates depends on whether you have one out.
	UNIT_PET = function() Settings() end,
	PLAYER_ROLES_ASSIGNED = function() Each("ColorSoon") end,
	-- More spares are needed in combat. The start of a fight is busy, so wait a moment.
	PLAYER_REGEN_DISABLED = function()
		if not stocking then
			stocking = true
			C_Timer.After(0.5, Restock)
		end
	end,
	-- Everything that couldn't be done in combat.
	PLAYER_REGEN_ENABLED = function()
		if settingsWaiting then Settings() end
		if syncWaiting then Sync() end
		if revealWaiting then
			if T.db.on then D.Reveal() else revealWaiting, revealDone = false, nil end
		end
		-- Your pet's plate goes above the others.
		if P.layering then
			P.layering = false
			Each("Layer")
		end
		-- Plates that got another kind of unit take that kind's size.
		if P.fitting then
			P.fitting = false
			Each("Fit")
		end
		if ns.Auras.waiting and not ns.Auras.Restricted() then ns.Auras.CatchUp() end
		if not stocking then
			stocking = true
			C_Timer.After(0, Restock)
		end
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

-- The events in groups, timed separately for the task manager. `player` registers them for you only.
local HEARD = {
	{ clock = "plates: nameplates come and go", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" },
	{ clock = "plates: target, focus and mouse", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UPDATE_MOUSEOVER_UNIT",
		"RAID_TARGET_UPDATE" },
	{ clock = "plates: the game's settings and your group", "CVAR_UPDATE", "PLAYER_GUILD_UPDATE", "GROUP_ROSTER_UPDATE",
		"PLAYER_LEVEL_CHANGED", "PLAYER_ROLES_ASSIGNED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
		"ADDON_RESTRICTION_STATE_CHANGED", "PLAYER_ENTERING_WORLD" },
	{ clock = "plates: your pet comes or goes", player = true, "UNIT_PET" },
}
local function Heard(_, event, ...) HANDLERS[event](...) end

function D.Start()
	if started then return end
	started = true
	P.Measure()   -- before the first plate is made
	hadTarget = UnitExists("target") and true or false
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
	-- Watch registers its events.
	combos = CreateFrame("Frame")
	combos:SetScript("OnEvent", Shy.Clocked("plates: combo points", Heard))

	-- Sizes are rounded to screen pixels, so they change with the UI scale.
	local rescaled = CreateFrame("Frame")
	rescaled:RegisterEvent("UI_SCALE_CHANGED")
	rescaled:RegisterEvent("DISPLAY_SIZE_CHANGED")
	rescaled:SetScript("OnEvent", Shy.Clocked("plates: laid again for the screen's scale", function()
		ns.Auras.Rescaled()
		Rearrange()
	end))
	Shy:On("SHY_THEME", D.Restyle)
	-- From ShyDots, when the damage your DoTs have left on a mob changes.
	Shy:On("SHY_DOTS", function(guid)
		if not ns.Doom or guid == nil or Secret(guid) then return end
		local plate = byGuid[guid]
		if plate and active[plate.nameplate] == plate then ns.Doom.Update(plate) end
	end)
	-- Wall checks are faster while you move.
	Shy:On("SHY_MOVING", function() Watch() end)
	-- Threat colors depend on your role.
	Shy:On("SHY_ROLE", function() Each("UpdateColor") end)
	Shy:On("SHY_THREAT_ROLE", function() Each("UpdateColor") end)
	Shy:On("SHY_FINISHER", Shy.Clocked("plates: your finisher learned", Rearrange))
	-- Plates fade with the rest of the screen during a quest dialog. `level` is their opacity.
	Shy:On("SHY_IMMERSION_QUIET", function(level)
		ns.quiet = level
		for _, plate in pairs(active) do
			if plate.Fade then plate:Fade() end
		end
	end)
	-- Sync must come before Settings. It lets ShyTweaks change the name settings first.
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

-- For the settings (Options.lua):
--   D.Tell(...)   runs these on every plate on screen. Each is a Plate method's name, or a function that gets the plate
--   D.Relay()     lays every plate out again, for sizes, fonts and debuffs
--   D.Game()      updates the game's settings
--   D.Watch()     starts or stops the combo point events (see Watch)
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

--   D.Stacks()                 who stacks: "all" | "enemies" | "friends" | "none"
--   D.Stack(who)               changes it
--   D.Number(name)             a number from one of the game's settings, or nil if the game doesn't have it
--   D.SetNumber(name, value)   changes it
--   D.Flag(name, index)        one switch of a setting that holds several, or nil if the game doesn't have it
--   D.SetFlag(name, index, on)   changes it
-- A change made in combat is written after it. Until then, reading already returns the new value.
function D.Stacks()
	return wishes[STACK] or Stacks() or "none"
end
function D.Stack(who)
	if not STACKS[who] then return end
	wishes[STACK] = who
	Settings()
end
function D.Number(name)
	return tonumber(wishes[name] or GetCVar(name))
end
function D.SetNumber(name, value)
	if GetCVar(name) == nil then return end
	wishes[name] = value
	Settings()
end
function D.Flag(name, index)
	local wish = flagWishes[name]
	if wish and wish[index] ~= nil then return wish[index] end
	return Shy.Flag(name, index)
end
function D.SetFlag(name, index, on)
	if GetCVar(name) == nil then return end
	flagWishes[name] = flagWishes[name] or {}
	flagWishes[name][index] = on == true
	Settings()
end

-- Updates names if the game's guild name setting changed.
function D.Guilds()
	local on = GetCVar(GUILD_LINE) ~= "0"
	if on == ns.guilds then return end
	ns.guilds = on
	D.Tell("UpdateName", "Berth")
end

-- Makes the game show nameplates, and says so in chat. Otherwise turning our plates on might show nothing, because you
-- hid them with V or the game only shows them in combat. Only call it when plates are turned on, so ones you hide later
-- stay hidden. In combat it waits until it's over. done() is called once none are left to show.
-- quiet: no chat message about what it turned on.
function D.Reveal(done, quiet)
	local db, told = T.db, {}
	local fighting = InCombatLockdown()
	done = done or revealDone
	revealWaiting, revealDone = false, nil
	for _, name in ipairs(REVEAL_ORDER) do
		local now = GetCVar(name)
		if now == "0" and fighting then
			revealWaiting = true
		elseif now == "0" then
			if name == NPC_PLATES and db.npcsAway then
				db.npcsAway = nil   -- AllOff hid these, so "0" isn't what you had
			elseif db.cvars[name] == nil then
				db.cvars[name] = now
			end
			SetCVar(name, "1")
			told[#told + 1] = REVEAL[name]
		end
	end
	if revealWaiting then
		revealDone = done
		T:Print("some nameplates are hidden. They'll show after the fight.")
	elseif done then
		done()
	end
	if quiet or #told == 0 then return end
	local said = #told == 1 and told[1] or (table.concat(told, ", ", 1, #told - 1) .. " and " .. told[#told])
	T:Print(("nameplates now show %s."):format(said))
end

-- For other addons (see ShyPlates.lua).
function T:Tag(nameplate, info)
	local plate = active[nameplate]
	-- A unit that's still waiting has no plate to tag yet. The caller gets another chance on SHY_NAMEPLATE.
	if not plate then return waitingOn[nameplate] ~= nil end
	plate:SetTag(info)
	return true
end

function T:Room(nameplate)
	local plate = active[nameplate]
	if not plate then return nil end
	return plate.root, plate:Room()
end

-- When you go back to the game's UI, puts its nameplate settings back. `ns.left` keeps us from changing them again.
if Shy.Leave then
	Shy.Leave.Part({ id = "plates", order = 33, title = Shy.Leave.OPTIONS,
		has = function() return T.db ~= nil and (next(T.db.cvars) ~= nil or next(T.db.gameWas) ~= nil) end,
		back = function()
			ns.left = true
			for name, was in pairs(T.db.cvars) do
				if GetCVar(name) ~= nil then SetCVar(name, was) end
			end
			wipe(T.db.cvars)
			ns.Game.Restore(T.db)
		end })
end
