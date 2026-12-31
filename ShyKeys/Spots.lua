-- Finds keys for the abilities you seldom press, such as tracking. Also finds free buttons for the things of yours
-- that a job replaces. (A job is one ability on a key: see Jobs.lua.)

local ADDON, ns = ...

local Shy = Shy
local Keys = Shy.Keys
local Base, EMPTY, GRID, HOT = ns.Base, ns.EMPTY, ns.GRID, ns.HOT
local Hot, PAGES, Pressable, Scheme = ns.Hot, ns.PAGES, ns.Pressable, ns.Scheme
local Holds, OnPad, Slots, watched = ns.Holds, ns.OnPad, ns.Slots, ns.watched

---------------------------------------------------------------------------
-- Seldom-pressed abilities
---------------------------------------------------------------------------

-- These jobs have job.spot instead of a key. Each takes the first key of HOT.spots with a free button and keeps it
-- (saved in keysBefore.spots, by job name). A button with something of yours on it is never taken.
--   You put it on another of these keys: that becomes its key.
--   You take it off your bars: it stays off, unless you then fill its old button. Then it gets the next free key.
HOT.spots = { "SHIFT-6", "SHIFT-7", "SHIFT-8", "SHIFT-9", "SHIFT-0", "SHIFT--", "SHIFT-=", "6", "7", "8", "9", "0", "-", "=" }

-- Adds such jobs to a class's list: Keys.Utility(jobs, { { name = "Track Beasts", spells = { 1494 } }, ... })
-- The key casts the first of `spells` you know. `by` and `what` are the same as in any job.
function Keys.Utility(jobs, list)
	for _, one in ipairs(list) do
		local casts = {}
		for i, spell in ipairs(one.spells) do
			casts[i] = (i < #one.spells and "[known:{%d}] {%d}" or "{%d}"):format(spell, spell)
		end
		jobs[#jobs + 1] = { name = one.name, what = one.what or one.name, spot = true, stay = true, by = one.by,
			spell = #one.spells == 1 and one.spells[1] or one.spells, "#showtooltip", "/cast " .. table.concat(casts, "; ") }
	end
end

-- What's on a key's button now, for a job that may take it:
--   "none"    the key has no button and can't get one
--   "empty"
--   "own"     this job's macro or spell
--   "ours"    another job's macro
--   "yours"   something the player put there
-- surface: ns.SURFACE.pad for the gamepad, nil for the keyboard.
local function Holder(key, job, opts, made, surface)
	local command = (surface and surface.Pressable or Pressable)(key, opts)
	local slots = command and (surface and surface.Slots or Slots)(command, opts)
	if not slots then return "none" end
	local state = "empty"
	for _, slot in ipairs(slots) do
		local kind, id = GetActionInfo(slot)
		if kind then
			local text = C_ActionBar.GetActionText(slot)
			local mine = false
			if text and made[text] then
				mine = text == job.name and "own" or "ours"
			elseif kind == "spell" and job.spell then
				local name = C_Spell.GetSpellName(id)
				if type(job.spell) == "table" then
					for _, spell in ipairs(job.spell) do
						if name and C_Spell.GetSpellName(spell) == name then mine = "own" end
					end
				elseif name and C_Spell.GetSpellName(job.spell) == name then
					mine = "own"
				end
			end
			if not mine then return "yours" end
			if state == "empty" or mine == "own" then state = mine end
		end
	end
	return state
end

-- Whether the player moved a button with this job's spell after the setup. It stays there, so the job gets no key. That's
-- also so while it's removed because another key casts the spell, since it comes back to that button.
-- pad: look on the gamepad's buttons, not the keyboard's.
local function Settled(job, before, pad)
	for from, held in pairs(before and before.slots or EMPTY) do
		local home = held and held[1] == "spell" and held[4]
		if home and OnPad(home) == pad and (before.homes[home] == from and Holds(home, held) or held[3] == true and not GetActionInfo(home)) then
			local name = C_Spell.GetSpellName(held[2])
			for _, spell in ipairs(type(job.spell) == "table" and job.spell or { job.spell }) do
				if name and C_Spell.GetSpellName(spell) == name then return true end
			end
		end
	end
	return false
end

-- Returns the jobs with a key for each seldom-pressed one. The jobs passed in aren't changed.
-- One without a key has settled = true if the player has the spell on a button they moved: see Settled.
-- record: save the chosen keys in `before`. Only true when your keys are really being set up.
local function Spots(jobs, build, opts, made, before, record, surface)
	if not jobs.spot then return jobs end
	local saved = before
	if before and surface then before = surface.Book(before) end
	local list = surface and surface.spots or HOT.spots
	local Press, Held = surface and surface.Pressable or Pressable, surface and surface.Slots or Slots
	local kept = before and before.spots or {}
	local pinned = before and before.pinned or EMPTY
	local used, want, settled = {}, {}, {}
	for i, job in ipairs(jobs) do
		if job.key then used[job.key] = true end
		-- One that has a key already keeps it.
		if job.spot and not kept[job.name] and Settled(job, saved, surface ~= nil) then
			settled[job] = true
		elseif job.spot and Keys.Ever(job, opts, build) then
			want[#want + 1] = job
		end
		if i % 4 == 0 then
			if ns.Pause then ns.Pause() elseif Shy.HubTurn then Shy.HubTurn() end
		end
	end
	-- One you moved to another of these keys keeps that key and no longer counts as moved.
	if record then
		for _, job in ipairs(want) do
			local at = pinned[job.name]
			if at and #at == 1 then
				for _, key in ipairs(list) do
					local command = not used[key] and Press(key, opts)
					local slots = command and Held(command, opts)
					if slots and #slots == 1 and slots[1] == at[1] then
						kept[job.name], before.placed[job.name], pinned[job.name] = key, at, nil
						break
					end
				end
			end
		end
	end
	local chosen, filled = {}, {}
	for i, job in ipairs(want) do
		local key = kept[job.name]
		if key and not used[key] then
			local holds = Holder(key, job, opts, made, surface)
			if holds == "yours" then
				filled[job] = true
			elseif holds ~= "none" then
				chosen[job], used[key] = key, true
			end
		end
		if i % 4 == 0 then
			if ns.Pause then ns.Pause() elseif Shy.HubTurn then Shy.HubTurn() end
		end
	end
	-- For the rest, a button that already has the ability comes first, then the first empty one.
	for _, wanted in ipairs({ "own", "empty" }) do
		for i, job in ipairs(want) do
			if not chosen[job] then
				for _, key in ipairs(list) do
					if not used[key] and Holder(key, job, opts, made, surface) == wanted then
						chosen[job], used[key] = key, true
						break
					end
				end
			end
			if i % 4 == 0 then
				if ns.Pause then ns.Pause() elseif Shy.HubTurn then Shy.HubTurn() end
			end
		end
	end
	if record then
		for _, job in ipairs(want) do
			-- You took it off your bars and filled its button, so it goes on its new key.
			local at = pinned[job.name]
			if filled[job] and chosen[job] and at and #at == 0 then pinned[job.name] = nil end
			kept[job.name] = chosen[job]
		end
		before.spots = kept
	end
	local out = {}
	for _, job in ipairs(jobs) do
		if job.spot then
			local copy = {}
			for field, value in pairs(job) do copy[field] = value end
			copy.key, copy.asdf, copy.spot, copy.settled = chosen[job], chosen[job], nil, settled[job]
			out[#out + 1] = copy
		else
			out[#out + 1] = job
		end
	end
	return out
end

-- A build's jobs, each with its key. This only reads: it saves and places nothing.
-- build: a talent build's id or nil. scheme: "wasd", "asdf" or "pad", the way you move if nil.
function Keys.Jobs(jobs, build, scheme)
	local out = Base(jobs, build, scheme)
	if not out.spot then return out end
	local surface = scheme == "pad" and ns.SURFACE.pad or nil
	local who = UnitGUID("player")
	for _, entry in ipairs(watched) do
		if entry.jobs == jobs then
			local db = entry.addon.db
			local before = db.keysBefore and db.keysBefore[who]
			-- Without before.pad, surface.Book would create it, and this mustn't change anything.
			if surface and before and not before.pad then before = nil end
			return Spots(out, build, entry.opts or EMPTY, db.keysMade and db.keysMade[who] or EMPTY, before, false, surface)
		end
	end
	return Spots(out, build, EMPTY, EMPTY, nil, false, surface)
end

---------------------------------------------------------------------------
-- Free buttons
---------------------------------------------------------------------------

-- The action slots something of yours can move to when a job takes its button, best first:
--   1. flyout buttons that have a key
--   2. buttons of the moving keys, and bottom right buttons with no key
--   3. the other flyout buttons
-- A button that belongs to any job's key is left out, even if you haven't learned that ability yet.
-- wants, keep: slots to leave alone (slot -> true).
local function Homes(jobs, opts, wants, keep)
	local reserved = {}
	for _, job in ipairs(jobs) do
		local command = job.key and Hot.Pressing(job.key, opts) or ""
		for _, slot in ipairs(command ~= "" and Slots(command, opts) or EMPTY) do reserved[slot] = true end
	end
	local out, seen = {}, {}
	local function Add(slot)
		if slot and not seen[slot] and not reserved[slot] and not wants[slot] and not keep[slot] and not GetActionInfo(slot) then
			seen[slot] = true
			out[#out + 1] = slot
		end
	end
	local function At(command)
		local bar, button = command:match("^(MULTIACTIONBAR%dBUTTON)(%d+)$")
		return bar and PAGES[bar] and (PAGES[bar] - 1) * NUM_ACTIONBAR_BUTTONS + tonumber(button) or nil
	end
	for _, bar in ipairs({ HOT.plain, HOT.bar }) do
		for n = 1, NUM_ACTIONBAR_BUTTONS do
			if GetBindingKey(bar .. n) then Add(At(bar .. n)) end
		end
	end
	local way = Scheme()
	for _, row in ipairs(HOT.rows) do
		for key in row:gmatch(".") do
			if way.move[key] and GRID[key] then Add(At(GRID[key])) end
		end
	end
	for n = 1, NUM_ACTIONBAR_BUTTONS do
		local command = "MULTIACTIONBAR2BUTTON" .. n
		if not GetBindingKey(command) then Add(At(command)) end
	end
	for n = 1, NUM_ACTIONBAR_BUTTONS do Add(At(HOT.bar .. n)) end
	for n = 1, NUM_ACTIONBAR_BUTTONS do Add(At("MULTIACTIONBAR4BUTTON" .. n)) end
	return out
end

-- For the files after this one.
ns.Homes, ns.Spots = Homes, Spots
