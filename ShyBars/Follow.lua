-- Keeps bars 2 to 8 the same as the game's "Action Bar 2" to "Action Bar 8" settings. The game's settings decide:
--
--   changed in the game     ours is turned on or off with it, also if that happened while ShyBars was off
--   changed in ShyBars      the game's setting is changed too, so the same bars are there without ShyBars
--
-- A bar that has no place yet stays hidden until the game's bar is on, because the game only places a bar that is on.
-- Then ours is put in that place (Import.PlaceNeeded).
--
-- The game keeps the settings per character, and ours can be shared by all of them. So the first time on a character,
-- the game gets ours (T.db.followed), and no bar changes on the screen.
--
--   Follow.Start()     once the game's settings and Edit Mode's layout are there: reads the game's, then applies ours
--   Follow.Send()      changes the game's settings to ours and places the bars that need it. T:Apply calls it.
--   Follow.Waits(id)   whether the bar is hidden until it has its place
--   Follow.Want(set)   turns our bars on or off: set = { bar2 = true, bar4 = false }. Doesn't apply it.

local ADDON, ns = ...
local T = ns.T

local Follow = {}
ns.Follow = Follow

local NAME = "shybars"     -- opts.by of our changes
local ready = false        -- Follow.Start ran
local waits = {}           -- id -> true

local function On(id) return T.db.bars[id].on == true end

-- Whether the game's bar is off in Edit Mode ("Bar Visible: Hidden") while its setting is on.
local function HiddenThere(id)
	if Shy.Bars.GameOn(id) ~= true then return false end
	local read = ns.Import.Read(id)
	return read ~= nil and not read.on
end

function Follow.Waits(id) return waits[id] == true end

function Follow.Want(set)
	for id, on in pairs(set) do
		local mine = T.db.bars[id]
		if mine then
			mine.on = on and true or false
			-- See Follow.Start.
			if mine.on and mine.guessed then mine.unplaced = true end
			mine.guessed = nil
		end
	end
end

function Follow.Send()
	if not (ready and T:IsOn() and T.db.imported) then return end
	local set, any, late = {}, false, false
	for i = 2, #ns.IDS do
		local id = ns.IDS[i]
		local on = On(id)
		if on ~= (Shy.Bars.GameOn(id) == true) and (on or not HiddenThere(id)) then set[id], any = on, true end
		if on and T.db.bars[id].unplaced == true and not ns.Import.Laid() then waits[id], any = true, true end
	end
	if not any then return end
	Shy.Bars.Switch(set, { by = NAME, done = function(ok)
		-- The server didn't take it. The next login sends it again instead of turning our bars off.
		if not ok then T.db.followed[UnitGUID("player")] = nil end
		ns.Safe("follow", function()
			ns.Import.PlaceNeeded()
			wipe(waits)
			if late then ns.Bar.ApplyAll() end
		end)
	end })
	late = true   -- `done` already ran if nothing had to be sent; T:Apply lays the bars out then
end

function Follow.Start()
	ready = true
	if not T:IsOn() then return end
	local db, who = T.db, UnitGUID("player")
	if not db.imported then return T:Apply() end
	ns.Import.Repin()
	if db.followed[who] then
		for i = 2, #ns.IDS do
			local id = ns.IDS[i]
			local there = Shy.Bars.GameOn(id) == true
			if there ~= On(id) and not HiddenThere(id) then db.bars[id].on = there end
		end
	elseif not ns.Import.Laid() then
		-- Older versions guessed the place of a bar that was off in the game. The bar stays there until it's turned on
		-- again, by ShyKeys for example, and then gets the game's place.
		for i = 2, #ns.IDS do
			local id = ns.IDS[i]
			if On(id) and Shy.Bars.GameOn(id) ~= true then db.bars[id].guessed = true end
		end
	end
	db.followed[who] = true
	T:Apply()
	if ns.RefreshOptions then ns.RefreshOptions() end
end
