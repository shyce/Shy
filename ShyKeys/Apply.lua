-- Sets your keys up and puts everything back.
--   Keys.Lay, Keys.Unlay      what a button or command calls. They set your hotkeys and bars too.
--   Keys.Apply, Keys.Revert   only the macros, the buttons, and the keys that had nothing on them
--   Keys.Run, Keys.Back       Lay and Unlay, with a chat message
-- None of it works in combat. The order inside Pass and Revert matters: see the comments there. Jobs.lua explains the
-- words used here, and Before() there lists what's saved.

local ADDON, ns = ...

local Shy = Shy
local Keys = Shy.Keys
local Bags, Base, Before, BindingCalled = ns.Bags, ns.Base, ns.Before, ns.BindingCalled
local Does, EMPTY, Empty, HOT = ns.Does, ns.EMPTY, ns.Empty, ns.HOT
local Held, Holds, Hot = ns.Held, ns.Holds, ns.Hot
local HotBook, HotState, JobButton, KeyAt = ns.HotBook, ns.HotState, ns.JobButton, ns.KeyAt
local Kind, LAYOUT, Learns, Macro = ns.Kind, ns.LAYOUT, ns.Learns, ns.Macro
local Made, Owns, Press = ns.Made, ns.Owns, ns.Press
local Put, Remove, Restore = ns.Put, ns.Remove, ns.Restore
local Seat, Several, Solid = ns.Seat, ns.Several, ns.Solid
local Spots, Theirs, watched = ns.Spots, ns.Theirs, ns.watched
local Housed, Keep, Mend, Owned = ns.Housed, ns.Keep, ns.Mend, ns.Owned

local SURFACE = ns.SURFACE

-- What Pass did on one surface. The numbers count buttons or jobs. "Yours" is something the player put on a button.
--   placed, kept      jobs that have a button, and how many of those the player moved
--   waiting, waits    jobs with nothing to do yet, and their names
--   cleared, gone     jobs taken off their key, and the ones whose spell was lost
--   new, moved, at    jobs that are new or changed key, and the key of every job by name
--   left              { { job, why }, ... }: jobs that got no button. why is a key of WHY.
--   bound             keys that were bound
--   tidied            yours, removed because a key does the same now
--   rehomed           { { held, from, to }, ... }: yours, moved to a free button
--   homeless          yours, with no free button to move to
--   shared            macros that are account macros
--   unpinned, back, untidied, blanked, doubles   only set when it happened: see Pass and Mend
local function Result(learns, build, buildName, surface)
	return { surface = surface, placed = 0, waiting = 0, waits = {}, cleared = 0, gone = {}, bound = 0, tidied = 0, kept = 0, left = {}, new = {},
		moved = {}, at = {}, learns = learns, build = build, buildName = buildName, shared = 0, rehomed = {}, homeless = 0 }
end

-- Whether the same ability, item or macro as `held` was already moved to a free button of the surface S.
local function Rehomed(held, before, S)
	for home in pairs(before.homes) do
		if S.Owns(home) and Holds(home, held) then return true end
	end
	return false
end

-- Finds what the player moved on from the free button the setup gave it. before.homes then has the new button instead,
-- and so has the fourth value in before.slots. Call it before a job takes or leaves a button.
local function Follow(before, S)
	local loose = {}         -- home -> the slot its thing came from, if that thing isn't on the home any more
	for home, from in pairs(before.homes) do
		local held = before.slots[from]
		if S.Owns(home) and held and not held[3] and not Holds(home, held) then loose[home] = from end
	end
	if next(loose) == nil then return end
	local book = S.Book(before)
	local ours = {}          -- slot -> the jobs that were put there, or that the player moved there
	for _, slots in ipairs({ book.placed, book.pinned }) do
		for name, at in pairs(slots) do
			for _, slot in ipairs(at) do
				ours[slot] = ours[slot] or {}
				table.insert(ours[slot], name)
			end
		end
	end
	local range = S.Range()
	for n = 1, range and #range or MULTIBAR_7_ACTIONBAR_PAGE * NUM_ACTIONBAR_BUTTONS do
		local slot = range and range[n] or n
		local kind, id = GetActionInfo(slot)
		local saved = before.slots[slot]
		-- Not the original of this slot, and not another thing that was moved here.
		local free = kind ~= nil and not (saved and Holds(slot, saved)) and (before.homes[slot] == nil or loose[slot] ~= nil)
		for _, name in ipairs(free and ours[slot] or EMPTY) do
			if Owns(name, before, kind, id) then free = false end
		end
		for home, from in pairs(free and loose or EMPTY) do
			local held = before.slots[from]
			if Holds(slot, held) then
				if before.homes[home] == from then before.homes[home] = nil end
				before.homes[slot], held[4] = from, slot
				loose[home] = nil
				break
			end
		end
	end
end

-- The slots of bars 2 to 5.
local SHOWN = {}
for _, page in ipairs({ BOTTOMLEFT_ACTIONBAR_PAGE, BOTTOMRIGHT_ACTIONBAR_PAGE, RIGHT_ACTIONBAR_PAGE, LEFT_ACTIONBAR_PAGE }) do
	for n = 1, NUM_ACTIONBAR_BUTTONS do SHOWN[#SHOWN + 1] = (page - 1) * NUM_ACTIONBAR_BUTTONS + n end
end

-- Saves `held`, which is about to be removed from `slot`, though before.slots has something else for that slot. It's
-- saved for the first of `homes` with nothing saved, and Revert puts it there. Returns false if there's none.
local function Refile(held, slot, before, homes)
	local kind, id = held[1], held[2]
	for _, home in ipairs(homes) do
		if before.slots[home] == nil then
			before.slots[home] = { kind, id, true, slot }
			return true
		end
	end
	return false
end

-- Whether any of a surface's buttons has `held`.
local function OnBars(held, S)
	local range = S.Range()
	for n = 1, range and #range or MULTIBAR_7_ACTIONBAR_PAGE * NUM_ACTIONBAR_BUTTONS do
		if Holds(range and range[n] or n, held) then return true end
	end
	return false
end

-- Sets up one surface. S is SURFACE.keys or SURFACE.pad, and only its buttons and keys are changed.
-- ctx is shared by both surfaces: made, before, build, buildName, learns, best, known, and Drop(name, S), which takes
-- a job off a surface.
-- Keys.asked and Keys.forced are set by Keys.Run.
local function Pass(S, jobs, opts, ctx)
	local made, before, build, learns = ctx.made, ctx.before, ctx.build, ctx.learns
	local book = S.Book(before)
	local board = S.binds and Hot.On() and Keys.Board(opts) or {}   -- the hotkeys. These are never unbound here.
	jobs = Base(jobs, build, S.schemeId())   -- seldom-pressed jobs get their key further down
	local result = Result(learns, build, ctx.buildName, S.id)
	local pinned = book.pinned
	local function Drop(name)
		ctx.Drop(name, S)
	end
	-- Drop the jobs this build doesn't have, because a character can only have a few macros.
	local wanted = {}
	for _, job in ipairs(jobs) do
		if job.key or job.spot then
			wanted[job.name] = true
		elseif S.binds then
			result.left[#result.left + 1] = { job, "move" }
		else
			result.left[#result.left + 1] = { job, (job.pad == false and job.shared == "stays") and "wheel" or "pad" }
		end
	end
	for name in pairs(made) do
		if name ~= "barsWere" and not wanted[name] then Drop(name) end
	end
	S.Moved(made, before, opts)
	Follow(before, S)
	-- done and used: spells and kinds of item that an earlier update removed. If the player puts one back on a bar, it
	-- stays. Before any button changes, because what this update removes doesn't count.
	local done, used = {}, {}
	for slot, was in pairs(before.slots) do
		if was and was[3] == true and S.Owns(slot) then
			local name = was[1] == "spell" and C_Spell.GetSpellName(was[2])
			local kind = was[1] == "item" and Kind(was[2])
			if name then done[name] = true end
			if kind then used[kind] = true end
		end
	end
	-- "force": put every job the player moved back on its default button.
	if Keys.forced then
		for name, slots in pairs(pinned) do
			for _, slot in ipairs(slots) do
				if C_ActionBar.GetActionText(slot) == name or Owns(name, before, GetActionInfo(slot)) then
					PickupAction(slot)
					ClearCursor()
				end
			end
			result.unpinned = (result.unpinned or 0) + 1
		end
		wipe(pinned)
	end
	-- The player asked for this, so jobs they took off their bars come back. Jobs they moved stay. In an automatic
	-- update, both stay as they are.
	if Keys.asked then
		for name, slots in pairs(pinned) do
			if #slots == 0 then
				pinned[name] = nil
				result.back = (result.back or 0) + 1
			end
		end
	end
	-- The key bindings (account or character) the keys were first set up in. See Hot.MayBind.
	if S.binds and before.layout == nil and before.set == nil then before.set = select(2, HotState()) end
	-- After S.Moved, which reads the old version. Setting up the gamepad doesn't make the keyboard's layout a new one.
	if S.binds or before.layout == nil then before.layout = LAYOUT end
	-- After S.Moved too, because Spots reads what the player moved.
	if jobs.spot then
		local spotted = Spots(jobs, build, opts, made, before, true, not S.binds and S or nil)
		jobs = {}
		for _, job in ipairs(spotted) do
			if job.key then
				jobs[#jobs + 1] = job
			elseif Keys.Ever(job, opts, build) then
				if not job.settled then result.left[#result.left + 1] = { job, S.binds and "spots" or "padspots" } end
				if made[job.name] then Drop(job.name) end
			end
		end
	end
	local owned = {}         -- slot -> the job on it before this update
	for _, slots in ipairs({ book.placed, book.pinned }) do
		for name, at in pairs(slots) do
			for _, slot in ipairs(at) do owned[slot] = name end
		end
	end
	local best, known = ctx.best, ctx.known
	local seats, waits = Seat(jobs, opts, made, best, learns, known, pinned, before.last, not S.binds and S or nil)
	-- An item you ran out of keeps its key only while its button still has it. The item can't be put on a button again
	-- until you carry one, so without the button the job waits like one you never had.
	for _, job in ipairs(jobs) do
		if job.item and seats[job] and not pinned[job.name] then
			local command = S.Pressing(job.key, opts) or ""
			local slots = command ~= "" and S.Slots(command, opts) or EMPTY
			local has = false
			for _, kind in ipairs(job.supply or EMPTY) do has = has or best[kind] ~= nil end
			for _, slot in ipairs(slots) do has = has or Owns(job.name, before, GetActionInfo(slot)) end
			if not has then
				seats[job] = nil
				waits[#waits + 1] = job
			end
		end
	end
	for _, job in ipairs(waits) do
		result.waiting = result.waiting + 1
		result.waits[#result.waits + 1] = job.name
		if made[job.name] then
			Drop(job.name)
			result.cleared = result.cleared + 1
			-- It casts nothing you know now, for example after a talent reset.
			if not job.supply and not job.make and #(Does(job, known, nil, true) or EMPTY) == 0 then result.gone[#result.gone + 1] = job end
		end
	end
	local taken = {}         -- the player's things that were on a button a job took. See Put.
	-- Jobs the player moved stay there. Only what's on the button is updated.
	-- held: the slots they're on. keep: those, and the slots they came from. Nothing else may change these.
	local held, keep = {}, {}
	for _, job in ipairs(jobs) do
		local at = seats[job] and pinned[job.name]
		if at then
			if Solid(job) then
				Held(job, made, best, before)
				for _, slot in ipairs(at) do Put(job, slot, before, made, nil, owned) end
			else
				Macro(job, made, best, before)
			end
			for _, slot in ipairs(at) do held[slot], keep[slot] = true, true end
			for _, slot in ipairs(book.placed[job.name] or {}) do keep[slot] = true end
			result.placed, result.kept = result.placed + 1, result.kept + 1
		end
	end
	-- Write the macros of the other jobs and decide on their slots. Nothing goes on a button yet.
	local wants = {}         -- slot -> the job that goes there
	local stood = {}         -- job -> true if it got a button
	for _, job in ipairs(jobs) do
		local seat = seats[job]
		if seat and not pinned[job.name] then
			local command, bound
			if not S.binds then
				command = S.Press(seat, opts)
			elseif seat == job.key then
				command, bound = JobButton(job, opts, before)
			else
				command, bound = Press(seat, opts, before)
			end
			if bound then result.bound = result.bound + 1 end
			local was
			if S.binds then was = made[job.name] else was = book.at[job.name] end
			local index, why, new
			if not command then
				why = not S.binds and "ready" or Hot.Keeps(seat) and "kept" or "key"
			elseif Solid(job) then
				index, why, new = Held(job, made, best, before)
			else
				index, why, new = Macro(job, made, best, before)
			end
			-- The keyboard may have made the macro already, but the job is still new on the gamepad.
			if index and not S.binds and was == nil then new = true end
			local slots = {}
			for _, slot in ipairs(index and S.Slots(command, opts) or {}) do
				if not held[slot] then
					slots[#slots + 1] = slot
					wants[slot] = job
				end
			end
			if index and #slots == 0 then index, why = nil, "taken" end
			if index then
				book.placed[job.name] = slots
				result.placed = result.placed + 1
				if new then
					result.new[#result.new + 1] = job
				elseif type(was) == "string" and was ~= seat then
					result.moved[#result.moved + 1] = job
				end
				if S.binds then made[job.name] = seat else book.at[job.name] = seat end
				result.at[job.name] = seat
				stood[job] = true
			else
				result.left[#result.left + 1] = { job, why }
			end
		end
	end
	-- What the keys do now: tidy has the spell names and carried the kinds of item. Only jobs that got a button count.
	-- Otherwise the player's button could be removed with nothing in its place.
	local tidy, carried = {}, {}
	for job in pairs(learns and stood or {}) do
		for _, name in ipairs(Does(job, known, nil, true)) do tidy[name] = true end
		local hand = job.hand and C_Spell.GetSpellName(job.hand)
		if hand then tidy[hand] = true end
	end
	for job in pairs(stood) do
		if job.supply then
			for _, kind in ipairs(job.supply) do carried[kind] = true end
		end
	end
	-- moved: spells and kinds of item on jobs the player moved. A key still does those.
	-- elsewhere: the ones of them that are on a button. The others are off the bars, because the player took the job away.
	local moved, elsewhere = {}, {}
	for job in pairs(seats) do
		local at = pinned[job.name]
		if at then
			for _, name in ipairs(learns and Does(job, known, nil, true) or EMPTY) do
				moved[name], elsewhere[name] = true, elsewhere[name] or #at > 0
			end
			for _, kind in ipairs(job.supply or EMPTY) do
				moved[kind], elsewhere[kind] = true, elsewhere[kind] or #at > 0
			end
		end
	end
	-- Older versions left the player's buttons alone when only a moved job did the same. The ones a character has at the
	-- first update after that stay: their spells and kinds of item are saved in book.stays.
	if not book.stays then
		book.stays = {}
		local range = S.Range()
		for n = 1, range and #range or MULTIBAR_7_ACTIONBAR_PAGE * NUM_ACTIONBAR_BUTTONS do
			local slot = range and range[n] or n
			local kind, id = GetActionInfo(slot)
			local what = not held[slot] and (kind == "spell" and C_Spell.GetSpellName(id) or kind == "item" and Kind(id))
			if what and elsewhere[what] then book.stays[what] = true end
		end
	end
	for what in pairs(book.stays) do elsewhere[what] = nil end
	-- Whether one of the new keys, or a job the player moved to another button, does the same as something of the player's.
	-- A job that's off the bars doesn't count: the player's button is then the only one with that spell or item.
	local function Covered(held)
		if held[1] == "spell" then
			local name = C_Spell.GetSpellName(held[2])
			return name ~= nil and (tidy[name] or elsewhere[name]) == true
		elseif held[1] == "item" then
			local sort = Kind(held[2])
			return sort ~= nil and (carried[sort] or elsewhere[sort]) == true
		end
		return false
	end
	-- Put the jobs on their buttons, clear the buttons that lost their job, and unbind the keys that were only bound for
	-- a job that isn't there now.
	local occupied = {}      -- key -> the job on it
	local reserved = {}      -- slot -> true for the button of every job's key, even a job you don't have yet
	for job, seat in pairs(seats) do occupied[seat] = job end
	for _, job in ipairs(jobs) do
		local command = job.key and S.Pressing(job.key, opts) or ""
		-- The button this key will get once its job arrives.
		local coming = job.key and command == "" and S.Pressable(job.key, opts, job.spare)
		for _, slot in ipairs(coming and S.Slots(coming, opts) or EMPTY) do reserved[slot] = true end
		for _, slot in ipairs(command ~= "" and S.Slots(command, opts) or {}) do
			reserved[slot] = true
			local want = wants[slot]
			if want then
				Put(want, slot, before, made, taken, owned)
			elseif not keep[slot] then
				Empty(slot, before, made, Covered, taken)
			end
		end
		-- ours: this addon bound the key and the player hasn't changed it. An older version bound keys to job.spare
		-- without saving it.
		local given = job.key and before.keys[job.key]
		local ours = (type(given) == "string" and command == given) or (job.spare ~= nil and command == job.spare)
		if S.binds and job.key and ours and not occupied[job.key] and board[job.key] ~= command then
			SetBinding(job.key)
			before.keys[job.key] = nil
			result.unbound = true
		end
	end
	-- Clear the jobs still on buttons that no key presses any more, because the key bindings changed.
	for _, slots in pairs(S.Standing(made, before)) do
		for _, slot in ipairs(slots) do
			if not wants[slot] and not keep[slot] then Empty(slot, before, made, Covered, taken) end
		end
	end
	-- "force": also empty the buttons that wait for a job you don't have yet. What was there is saved and moved like
	-- everything else. (The game puts new spells on empty buttons by itself.)
	if Keys.forced then
		for slot in pairs(reserved) do
			if not wants[slot] and not keep[slot] and GetActionInfo(slot) then
				local was, held, later, origin = before.slots[slot], nil, nil, nil
				if was and Holds(slot, was) then
					held, later = was, false   -- it's the original. Keep would say the player put it there later.
				else
					held, later, origin = Keep(slot, before, made)
				end
				PickupAction(slot)
				ClearCursor()
				if held then taken[#taken + 1] = { slot = slot, held = held, later = later, origin = origin } end
				result.blanked = (result.blanked or 0) + 1
			end
		end
	end
	-- Remove the player's buttons that do the same as a key or a job the player moved, on every bar. They're saved with
	-- held[3] = true and come back with Revert.
	local range = S.Range()
	for n = 1, range and #range or MULTIBAR_7_ACTIONBAR_PAGE * NUM_ACTIONBAR_BUTTONS do
		local slot = range and range[n] or n
		local kind, id = GetActionInfo(slot)
		-- The button of a job the player moved isn't a copy of what the job does. It stays.
		local name = not wants[slot] and not held[slot] and kind == "spell" and C_Spell.GetSpellName(id)
		local sort = not wants[slot] and not keep[slot] and kind == "item" and Kind(id)
		if (name and (tidy[name] or elsewhere[name]) and not done[name]) or (sort and (carried[sort] or elsewhere[sort]) and not used[sort]) then
			local from = before.homes[slot]
			local first = from and before.slots[from]
			local was = before.slots[slot]
			if from then before.homes[slot] = nil end
			local saved = true
			if first and Holds(slot, first) then
				-- It was moved here earlier, so mark the slot it came from.
				first[3] = true
			elseif not was then
				before.slots[slot] = { kind, id, true }
			elseif Holds(slot, was) then
				was[3] = true
			elseif was[3] or Housed(slot, before, was) then
				-- What's saved for this slot was removed, or it's on another button.
				saved = Refile({ kind, id }, slot, before, S.Homes(jobs, opts, wants, keep))
			else
				saved = false   -- something else is saved for this slot, so this couldn't come back
			end
			if saved then
				PickupAction(slot)
				ClearCursor()
				result.tidied = result.tidied + 1
			end
		end
	end
	-- The next free button for something of the player's, or nil. One that got something since the list was made is
	-- skipped, because placing on it would remove what's there.
	local homes
	local function Free()
		homes = homes or S.Homes(jobs, opts, wants, keep)
		local home
		repeat home = table.remove(homes, 1) until home == nil or not GetActionInfo(home)
		if home then return home end
		-- None is left. Clear one whose thing can go back to its old slot, because the job there is gone.
		for at, from in pairs(before.homes) do
			local held = before.slots[from]
			if S.Owns(at) and held and held[4] ~= at and Holds(at, held) and not wants[at] and not wants[from] and not keep[from]
				and not GetActionInfo(from) and Restore(from, held) then
				PickupAction(at)
				ClearCursor()
				before.homes[at], before.slots[from] = nil, nil
				return at
			end
		end
	end
	-- Put a removed button back if no key does the same any more. It goes to the button the player moved it to, else to
	-- its old slot, or to a free one if that slot has or waits for something else.
	for slot, was in pairs(before.slots) do
		if was and was[3] and S.Owns(slot) then
			local name = learns and was[1] == "spell" and C_Spell.GetSpellName(was[2])
			local sort = was[1] == "item" and Kind(was[2])
			local other = was[3] == true and was[1] ~= "spell" and not sort   -- no key does the same as this. It had no free button.
			local back = was[3] == true and was[4] or nil
			-- Not if the player has put it on another button since.
			if back and (reserved[back] or wants[back] or keep[back] or GetActionInfo(back) or OnBars(was, S)) then back = nil end
			local empty = not wants[slot] and not GetActionInfo(slot)
			if (name and not tidy[name] and not moved[name]) or (sort and not carried[sort] and not moved[sort]) or other then
				if not back and empty and not reserved[slot] then
					if Restore(slot, was) then
						before.slots[slot] = nil
						result.untidied = (result.untidied or 0) + 1
					end
				elseif was[3] ~= "copy" and (back or empty or not OnBars(was, S)) then
					-- With no other button free, it goes to its old slot, though that waits for a job.
					local home = back or Free() or empty and slot
					if home and Restore(home, was) then
						if home == slot then
							before.slots[slot] = nil
						else
							was[3] = nil
							before.homes[home] = slot
						end
						result.untidied = (result.untidied or 0) + 1
					elseif not home and not OnBars(was, S) then
						result.homeless = result.homeless + 1   -- the next update tries again
					end
				end
			end
		end
	end
	-- Last, move what the jobs replaced to free buttons, unless a key does the same. An ability that was on several
	-- stance or form pages goes on one button.
	for _, entry in ipairs(taken) do
		local was = entry.held
		local covered = Covered(was)
		local first = entry.origin
		if covered and entry.later ~= true then
			was[3] = true
		elseif first and not reserved[first] and not wants[first] and not keep[first] and not GetActionInfo(first) then
			-- The slot it came from originally is free again.
			if Restore(first, was) then before.slots[first] = nil end
		elseif not covered and entry.later ~= true and Rehomed(was, before, S) then
			was[3] = "copy"
		elseif not covered then
			local home = Free()
			if home and Restore(home, was) then
				-- Something the player added later stays on its new button for good. The rest goes back with Revert.
				if not entry.later then before.homes[home] = entry.origin or entry.slot end
				result.rehomed[#result.rehomed + 1] = { held = was, from = entry.slot, to = home }
			else
				if entry.later then
					Refile(was, entry.slot, before, S.Range() or SHOWN)
				elseif not home and (learns or was[1] ~= "spell") then
					was[3] = true   -- as if a key did the same, so that it comes back once a button is free
				end
				result.homeless = result.homeless + 1
			end
		end
	end
	if S.binds and (result.bound > 0 or result.unbound) then SaveBindings(GetCurrentBindingSet()) end
	return result
end

-- Takes a job off one surface but keeps its macro, because the other surface may still use it.
local function Let(name, S, made, before)
	local book = S.Book(before)
	local at = S.Standing(made, before)[name]
	for _, slot in ipairs(at or EMPTY) do Empty(slot, before, made) end
	book.placed[name], book.pinned[name] = nil, nil
	if S.binds then
		if made[name] then made[name] = true end   -- no key on the keyboard now
	else
		book.at[name] = nil
	end
end

-- The work of Keys.Apply, below.
local function Update(addon, jobs, opts, only)
	Keys.gen = Keys.gen + 1
	local made, before = Made(addon), Before(addon)
	before.surfaces = before.surfaces or { keys = true }
	local on = before.surfaces
	local build, buildName
	if opts.build then build, buildName = opts.build() end
	addon.db.keysBuild = addon.db.keysBuild or {}
	addon.db.keysBuild[UnitGUID("player")] = build or ""
	local learns = Learns(opts.knows)
	if not before.theirs then before.theirs = Theirs(made) end   -- before any macro is made
	Owned(made, before)
	local doubles = Mend(before, Keys.forced)
	local list = {}
	for _, id in ipairs({ "keys", "pad" }) do
		-- A gamepad set up with an older layout stays as it is. Keys.Lay marks it as new before it gets here.
		if on[id] and (only == nil or only == id) and not (id == "pad" and Keys.Old(addon, "pad")) then list[#list + 1] = SURFACE[id] end
	end
	-- With both surfaces set up, a dropped macro is only deleted at the end, if neither uses it.
	local two = on.keys and on.pad
	local dropped = {}
	local ctx = { made = made, before = before, build = build, buildName = buildName, learns = learns, best = Bags(), known = {} }
	function ctx.Drop(name, S)
		if two then
			Let(name, S, made, before)
			dropped[name] = true
		else
			Remove(name, made, before)
		end
	end
	local results = {}
	for _, S in ipairs(list) do results[S.id] = Pass(S, jobs, opts, ctx) end
	for name in pairs(dropped) do
		local held = false
		for _, id in ipairs({ "keys", "pad" }) do
			local book = on[id] and SURFACE[id].Book(before)
			if book and (book.placed[name] or book.pinned[name]) then held = true end
		end
		if made[name] and not held then Remove(name, made, before) end
	end
	local result = results.keys or results.pad or Result(learns, build, buildName, only)
	if results.keys then result.pad = results.pad end
	result.doubles = doubles
	local waiting = 0
	for _, each in pairs(results) do waiting = waiting + each.waiting end
	for _, entry in ipairs(watched) do
		if entry.addon == addon then entry.waiting = waiting end   -- read by Grow in Watch.lua
	end
	for _ in pairs(before.account) do result.shared = result.shared + 1 end
	return result
end

-- Updates every surface that's set up, or only one (only: "keys" or "pad").
-- Returns the keyboard's Result, with the gamepad's as .pad, or the gamepad's Result if only that one was updated.
-- Returns nil and "off" or "combat" if it can't.
function Keys.Apply(addon, jobs, opts, only)
	if ns.T.asleep then return nil, "off" end
	if InCombatLockdown() then return nil, "combat" end
	ns.live = true
	local ok, result = pcall(Update, addon, jobs, opts or {}, only)
	ns.live = false   -- after an error too, or previews would be ignored until a reload
	if not ok then error(result, 0) end
	return result
end

-- The keys use bars 2 to 5, so those are turned on. keysMade.barsWere has which of bars 2 to 8 were on before, in that
-- order. by = "keys" goes into the SHY_BARS message, to say who changed them.
local KEYED = { bar2 = true, bar3 = true, bar4 = true, bar5 = true }
local function BarsOn(addon)
	local Bars = Shy.Bars
	local on = Bars.Switches()
	local made = Made(addon)
	if made.barsWere == nil and not (on.bar2 and on.bar3 and on.bar4 and on.bar5) then
		made.barsWere = {}
		for i = 1, 7 do made.barsWere[i] = on["bar" .. (i + 1)] and true or false end
	end
	-- Also when they're on already: ShyBars then moves one whose place it only guessed to the game's place.
	Bars.Want(KEYED, { by = "keys" })
end

-- Turns off the bars that BarsOn turned on. The other bars are the player's choice.
local function BarsBack(addon)
	local made = Made(addon)
	local was = made.barsWere
	if not was then return end
	made.barsWere = nil
	local off = {}
	for id, on in pairs(Shy.Bars.FromSwitches(was)) do
		if KEYED[id] and not on then off[id] = false end
	end
	Shy.Bars.Want(off, { by = "keys" })
end

-- Sets up one surface: "pad", or the keyboard (nil or "keys"). The other one doesn't change. The keyboard also gets its
-- hotkeys first (if they're your pick) and its bars.
-- Returns Apply's result, with what Hot.Take returned as .hot. If it can't, it returns nil and why: "off", "combat",
-- "ready" (the game has no gamepad bars), or "macros" and what Keys.Space returned.
function Keys.Lay(addon, jobs, opts, surface)
	if ns.T.asleep then return nil, "off" end
	if InCombatLockdown() then return nil, "combat" end
	local pad = surface == "pad"
	if pad and not Keys.PadReady() then return nil, "ready" end
	-- Check for room before changing anything, so the keys are never half set up.
	local space = Keys.Space(addon, jobs, opts, pad and "pad" or nil)
	if space.short > 0 then return nil, "macros", space end
	local before = Before(addon)
	-- An older save has keys set up but no `surfaces`.
	local was = before.surfaces or (Keys.Has(addon) and { keys = true }) or {}
	local hot
	if pad then
		before.surfaces = { keys = was.keys, pad = true }
		before.pad.layout = HOT.padLayout
		ns.Char().padNo = nil
	else
		if Keys.Mode() == "shy" then hot = Hot.Take(opts) end
		BarsOn(addon)
		-- Pass doesn't set before.set if the gamepad was set up first.
		if not was.keys and before.layout ~= nil then before.set = select(2, HotState()) end
		before.surfaces = { keys = true, pad = was.pad }
	end
	local result = Keys.Apply(addon, jobs, opts, pad and "pad" or "keys")
	if result then result.hot = hot end
	Shy:Fire("SHY_KEYS_MODE", Keys.Mode())   -- the windows that show your keys refresh
	return result
end

-- Sets the keyboard up again after Keys.Revert(addon, "keys"), for a caller that changed the hotkeys in between.
-- Returns what Apply returned.
function ns.Relay(addon, jobs, opts)
	local before = Before(addon)
	local on = before.surfaces or {}
	if not on.keys and before.layout ~= nil then before.set = select(2, HotState()) end
	before.surfaces = { keys = true, pad = on.pad }
	return Keys.Apply(addon, jobs, opts, "keys")
end

-- Puts back the buttons, hotkeys and bars the player had. surface: "pad", "all", or the keyboard (nil or "keys").
-- Returns Revert's result, with what Hot.Back returned as .hot, or nil and "combat".
function Keys.Unlay(addon, surface)
	if InCombatLockdown() then return nil, "combat" end
	local result = Keys.Revert(addon, surface ~= "all" and (surface or "keys") or nil)
	if surface ~= "pad" then
		result.hot = Hot.Back()
		BarsBack(addon)
	end
	-- padNo: don't offer to set up the gamepad again when you switch to it.
	if surface == "pad" or surface == "all" then ns.Char().padNo = true end
	Shy:Fire("SHY_KEYS_MODE", Keys.Mode())
	return result
end

-- Picks the hotkeys to use: "shy" for the new ones or "own" for yours. If your keys are set up, it changes them now.
-- Returns false if it can't, such as in combat.
function Keys.SetMode(mode)
	if ns.T.asleep or (mode ~= "shy" and mode ~= "own") then return false end
	local mine = watched[1]
	local laid = mine ~= nil and Keys.Has(mine.addon)
	local stands = mode == Keys.Mode() and (Hot.On() == (mode == "shy") or not laid)
	if not stands and (laid or Hot.On()) then
		if InCombatLockdown() then return false end
		if laid then Keys.Revert(mine.addon, "keys") end
		HotBook().mode = mode
		if mode == "own" then Hot.Back() elseif laid then Hot.Take(mine.opts) end
		if laid then ns.Relay(mine.addon, mine.jobs, mine.opts) end
	end
	HotBook().mode = mode
	Keys.gen = Keys.gen + 1
	Shy:Fire("SHY_KEYS_MODE", mode)
	return true
end

-- Whether the bars the keys use should be on screen: your keys are set up, or you picked that in the setup window.
function Keys.Wanted()
	local mine = watched[1]
	if not mine then return false end
	local plan = Shy.Setup and Shy.Setup.Current and Shy.Setup.Current()
	local pick = plan and plan.keys and plan.keys.pick
	if pick then return pick ~= "off" and pick ~= "skip" end
	return Keys.Has(mine.addon)
end

-- Deletes the macros made here and puts back what the player had on their buttons and keys. What the player changed
-- since then stays. surface: "keys" or "pad" for one of them, nil for both.
-- Returns { put, lost }: how many buttons came back, and how many couldn't be found any more. In combat it returns nil
-- and "combat".
function Keys.Revert(addon, surface)
	if InCombatLockdown() then return nil, "combat" end
	Keys.gen = Keys.gen + 1
	local who = UnitGUID("player")
	local made, before = Made(addon), Before(addon)
	local on = before.surfaces or { keys = true }
	local other = surface == "keys" and "pad" or surface == "pad" and "keys" or nil
	if not (other and on[other]) then surface = nil end   -- it's the only one, so everything goes
	Mend(before)
	-- back: the surfaces to put back. stays: the other one, which keeps the macros it uses.
	local back, stays = {}, surface and SURFACE[other] or nil
	if surface then back[1] = SURFACE[surface] else back[1], back[2] = SURFACE.keys, SURFACE.pad end
	local keep = stays and stays.Book(before) or nil
	local function Kept(name) return keep ~= nil and (keep.placed[name] ~= nil or keep.pinned[name] ~= nil) end
	-- Find these slots before the macros are deleted. After that nothing says a job was there.
	local ours = {}          -- slot -> true if a job is on it
	for _, S in ipairs(back) do
		local book = S.Book(before)
		for name, slots in pairs(S.Standing(made, before)) do
			for _, slot in ipairs(slots) do ours[slot] = true end
			-- Remove clears the pinned slots, so this also covers items and spells the player moved.
			if before.last[name] then book.pinned[name] = slots end
		end
	end
	local names = {}
	for name in pairs(made) do
		if name ~= "barsWere" and not Kept(name) then names[#names + 1] = name end
	end
	for _, name in ipairs(names) do
		Remove(name, made, before)
	end
	-- Clear what's left on those slots: macros that weren't deleted because the other surface uses them.
	for slot in pairs(ours) do
		if C_ActionBar.GetActionText(slot) or (surface and GetActionInfo(slot)) then
			PickupAction(slot)
			ClearCursor()
		end
	end
	local function Mine(slot)
		for _, S in ipairs(back) do
			if S.Owns(slot) then return true end
		end
		return false
	end
	-- Take the player's things off the free buttons first, or they'd be on two buttons.
	for home, from in pairs(before.homes) do
		local held = before.slots[from]
		if Mine(home) and held and Holds(home, held) then
			PickupAction(home)
			ClearCursor()
		end
	end
	local result = { put = 0, lost = 0 }
	local late = {}          -- slots that have something else now, with a button the player moved after the setup saved
	for slot, held in pairs(before.slots) do
		-- Not if the player has put something else there since.
		if Mine(slot) and held and (ours[slot] or not GetActionInfo(slot)) then
			if Restore(slot, held) then
				result.put = result.put + 1
			else
				result.lost = result.lost + 1
			end
		elseif Mine(slot) and held and held[4] and not Holds(slot, held) then
			late[#late + 1] = slot
		end
	end
	-- Those go where the player had them, or to a free button. Last, when every other button is back.
	for _, slot in ipairs(late) do
		local held = before.slots[slot]
		for _, S in ipairs(back) do
			if S.Owns(slot) and not OnBars(held, S) then
				local home = not GetActionInfo(held[4]) and held[4] or S.Homes(EMPTY, EMPTY, EMPTY, EMPTY)[1]
				-- Bars 2 to 5 are full, so it goes to bar 1.
				for n = 1, home == nil and S.binds and NUM_ACTIONBAR_BUTTONS or 0 do
					if not home and not GetActionInfo(n) then home = n end
				end
				if home and Restore(home, held) then result.put = result.put + 1 end
			end
		end
	end
	local unbound = false
	if on.keys and (surface == nil or surface == "keys") then
		for key, command in pairs(before.keys) do
			-- Not if the player has changed the key since. Older saves have true instead of a command.
			if command == true or GetBindingAction(key) == command then
				SetBinding(key)
				unbound = true
			end
		end
	end
	if unbound then SaveBindings(GetCurrentBindingSet()) end
	if not surface then
		-- barsWere stays for BarsBack, or for the next setup when the keys are only being changed.
		addon.db.keysBefore[who] = nil
		addon.db.keysMade[who] = made.barsWere and { barsWere = made.barsWere } or nil
		if addon.db.keysBuild then addon.db.keysBuild[who] = nil end
		return result
	end
	-- The other surface is still set up, so forget only this one's.
	for slot in pairs(before.slots) do
		if Mine(slot) then before.slots[slot] = nil end
	end
	for home in pairs(before.homes) do
		if Mine(home) then before.homes[home] = nil end
	end
	if surface == "keys" then
		wipe(before.placed)
		wipe(before.pinned)
		wipe(before.keys)
		before.set, before.spots = nil, nil
		for name, seat in pairs(made) do
			if type(seat) == "string" then made[name] = true end   -- no key on the keyboard now
		end
	else
		before.pad = nil
	end
	before.surfaces = { [other] = true }
	return result
end

---------------------------------------------------------------------------
-- Telling the player
---------------------------------------------------------------------------

-- Why a job got no button, for chat.
local WHY = {
	key = "its key does something else. Set up your hotkeys in /shy keys, or bind it to an action button",
	kept = "you kept its key for yourself. Untick it in /shy keys to change that",
	yours = "you have a macro with that name. Rename it, then set up your keys again",
	full = "there's no room for another macro, on this character or the account",
	name = "one of its spells hasn't loaded yet. Set up your keys again in a moment",
	taken = "you put another key's ability on its button",
	move = "it has no key for the way you move",
	spots = "Shift + 6 to = are all in use. Free one, then set up your keys again",
	none = "none in your bags",
	pad = "it has no gamepad button",
	padspots = "page 2's spare buttons are all in use. Free one, then set them up again",
	ready = "the game has no gamepad bars to put it on",
}

-- The name of something that was on a button. held: { kind, id }.
local function Called(held)
	local kind, id = held[1], held[2]
	if kind == "spell" then return C_Spell.GetSpellName(id) or "a spell" end
	if kind == "item" then return C_Item.GetItemNameByID(id) or "an item" end
	if kind == "macro" then return id end
	if kind == "summonmount" then return id and C_MountJournal.GetMountInfoByID(id) or "a mount" end
	if kind == "summonpet" then return "a pet" end
	return "a button"
end

-- What setting up the keys would do to the player's buttons. It changes nothing. surface: "pad" or nil.
-- Returns two lists:
--   names   what would move to a free button
--   rows    everything of the player's on a job's button: { key, slot, job, held, name, icon, covered }
--           covered: a key does the same, so it would be removed instead of moved
-- It uses the previewed hotkeys. The result is kept for the frame.
function Keys.Displaces(addon, jobs, opts, surface)
	opts = opts or {}
	local pad = surface == "pad"
	local S = pad and SURFACE.pad or SURFACE.keys
	local kept = HOT.moves
	if kept and kept.at == GetTime() and kept.gen == Keys.gen and kept.look == Keys.look and kept.addon == addon and kept.pad == pad then return kept.list, kept.rows end
	local who = UnitGUID("player")
	local made = addon.db.keysMade and addon.db.keysMade[who] or EMPTY
	local before = addon.db.keysBefore and addon.db.keysBefore[who]
	local book = before and (pad and before.pad or before)
	local pinned, last = book and book.pinned or EMPTY, before and before.last or EMPTY
	jobs = Keys.Jobs(jobs, opts.build and (opts.build()), pad and "pad" or nil)
	if Shy.HubTurn then Shy.HubTurn() end
	local best, known = Bags(), {}
	if Shy.HubTurn then Shy.HubTurn() end
	local learns = Learns(opts.knows)
	local seats = Seat(jobs, opts, made, best, learns, known, pinned, last, pad and S or nil)
	if Shy.HubTurn then Shy.HubTurn() end
	local does, carried = {}, {}
	local nSeats = 0
	for job in pairs(seats) do
		for _, name in ipairs(learns and Does(job, known, nil, true) or EMPTY) do does[name] = true end
		for _, kind in ipairs(job.supply or EMPTY) do carried[kind] = true end
		nSeats = nSeats + 1
		if nSeats % 4 == 0 and Shy.HubTurn then Shy.HubTurn() end
	end
	local names, seen, rows = {}, {}, {}
	for ji, job in ipairs(jobs) do
		local seat = seats[job]
		local command = seat and not pinned[job.name] and S.Pressable(seat, opts, seat == job.key and job.spare or nil)
		for _, slot in ipairs(command and S.Slots(command, opts) or EMPTY) do
			local kind, id = GetActionInfo(slot)
			local held
			if kind == "macro" then
				local text = C_ActionBar.GetActionText(slot)
				held = text and not made[text] and { kind, text } or nil
			elseif kind then
				held = { kind, id }
				for name in pairs(last) do
					if made[name] and Owns(name, before, kind, id) then held = nil end
				end
			end
			local covered = held and ((kind == "spell" and does[C_Spell.GetSpellName(id) or ""]) or (kind == "item" and carried[Kind(id) or ""]))
			local name = held and not covered and Called(held)
			if name and not seen[name] then
				seen[name] = true
				names[#names + 1] = name
			end
			if held then
				rows[#rows + 1] = { key = seat, slot = slot, job = job, held = held, name = Called(held), covered = covered and true or false,
					icon = C_ActionBar.GetActionTexture(slot) }
			end
		end
		if ji % 4 == 0 and Shy.HubTurn then Shy.HubTurn() end
	end
	HOT.moves = { at = GetTime(), gen = Keys.gen, look = Keys.look, addon = addon, pad = pad, list = names, rows = rows }
	return names, rows
end

-- Sets up the keys and says in chat what changed.
--   asked     true if the player has already seen every change, in the /shy window or setup. Without it, nothing is set
--             up if it would change one of their hotkeys. The Keys page opens instead and lists them.
--   typed     the words after the slash command. "force" also takes the keys the player kept or changed, and puts the
--             abilities they moved back on their default buttons.
--   surface   "pad", or nil for the keyboard
function Keys.Run(addon, jobs, opts, asked, typed, surface)
	opts = opts or {}
	if surface == "pad" then return ns.RunPad(addon, jobs, opts, typed) end
	if ns.T.asleep then
		addon:Print("your keys are off, so nothing changed. Turn Keys on in /shy to set them up.")
		return
	end
	local word = strtrim(tostring(typed or "")):lower():gsub("^%-+", "")
	if word ~= "" and word ~= "force" then
		addon:Print(("nothing changed: \"%s\" isn't a command here. Add force to set up every key, even ones you kept or moved."):format(
			strtrim(tostring(typed))))
		return
	end
	local force = word == "force"
	if not asked and not force and Keys.Mode() == "shy" and not Hot.On() and not InCombatLockdown() then
		-- musts: the ones to list by name (HOT.musts).
		local taking, musts = 0, {}
		for _, entry in ipairs(Hot.Yours(opts)) do
			if not entry.kept then
				taking = taking + 1
				if entry.must then
					musts[#musts + 1] = ("%s (%s%s)"):format(Keys.Key(entry.key), BindingCalled(entry.from),
						entry.home and (", to " .. Keys.Key(entry.home)) or "")
				end
			end
		end
		if taking > 0 then
			addon:Print(("nothing changed yet. Setting up your keys would change %d of your keys%s. /shy keys lists each one, so you can keep any you want before you press Set up my keys."):format(
				taking, #musts > 0 and (", among them " .. Several(musts, HOT.named)) or ""))
			Shy.Hub.Open("keys")
			return
		end
	end
	Keys.asked, Keys.forced = true, force or nil
	local ok, result, why, space = pcall(Keys.Lay, addon, jobs, opts)
	Keys.asked, Keys.forced = nil, nil
	if not ok then error(result, 0) end
	if why == "macros" then
		addon:Print(("your keys aren't set up: they need %d macros and there's room for %d. Delete %d you don't use, on this character or the account, then try again. Nothing changed."):format(
			space.need, space.need - space.short, space.short))
		return
	end
	if not result then
		addon:Print("you can set up your keys once the fight is over.")
		return
	end
	addon:Print(("%d keys set up%s%s.%s"):format(result.placed,
		result.buildName and (" for " .. result.buildName) or "", result.bound > 0 and (", %d bound"):format(result.bound) or "",
		result.waiting > 0 and (" %d more come as you learn what they do."):format(result.waiting) or ""))
	local changed = result.hot and (result.hot.bound + result.hot.cleared) or 0
	if changed > 0 then
		print(("  %d of your hotkeys were set to match. Each old one is saved and comes back if you put your keys back."):format(changed))
	end
	if result.hot and result.hot.kept > 0 then
		print(("  %d keys you bound yourself stay as they are."):format(result.hot.kept))
	end
	if result.shared > 0 then
		print(("  This character's macros are full, so %d of your keys' macros are among the account's. They're removed when you put your keys back. Yours are never touched."):format(result.shared))
	end
	if result.tidied > 0 then
		print(("  %d of your own buttons for abilities that are on a key now were taken off. They come back if you put your keys back."):format(result.tidied))
	end
	if #result.rehomed > 0 then
		local names = {}
		for i, entry in ipairs(result.rehomed) do names[i] = Called(entry.held) end
		print(("  %d of your own buttons moved to a free button: %s. They go back where they were if you put your keys back."):format(
			#names, table.concat(names, ", ")))
	end
	if result.homeless > 0 then
		print(("  %d of your own buttons had no free button to move to. They come back if you put your keys back."):format(result.homeless))
	end
	if result.cleared > 0 then
		print(("  %d keys that had nothing to do yet were taken off again."):format(result.cleared))
	end
	if (result.blanked or 0) > 0 then
		print(result.blanked == 1 and "  A button waiting for its key's ability is blank again."
			or ("  %d buttons waiting for their key's ability are blank again."):format(result.blanked))
	end
	if (result.doubles or 0) > 0 then
		print(result.doubles == 1 and "  A doubled button of yours is gone. One copy stays."
			or ("  %d doubled buttons of yours are gone. One copy of each stays."):format(result.doubles))
	end
	if (result.back or 0) > 0 then
		print(result.back == 1 and "  A key you'd taken off your bars is back."
			or ("  %d keys you'd taken off your bars are back."):format(result.back))
	end
	if result.kept > 0 then
		print(("  %d keys you moved stay where you put them."):format(result.kept))
	end
	if (result.unpinned or 0) > 0 then
		print(result.unpinned == 1 and "  A key you'd moved is back on its usual button."
			or ("  %d keys you'd moved are back on their usual buttons."):format(result.unpinned))
	end
	local freed = result.hot and result.hot.freed or 0
	if freed > 0 then
		print(freed == 1 and "  A key you'd kept for yourself is one of your hotkeys again."
			or ("  %d keys you'd kept for yourself are your hotkeys again."):format(freed))
	end
	for _, entry in ipairs(result.left) do
		local job = entry[1]
		print(("  %s%s was left: %s."):format(job.name, job.key and (" (" .. Keys.Key(job.key) .. ")") or "", WHY[entry[2]]))
	end
	if not result.learns then
		print("  This game's macros can't check what you've learned, so a key keeps its first ability.")
	end
	print("  /shy keys  - what each key does, and how to put yours back")
	-- On a gamepad, "force" means the buttons in your hands too.
	if force and Keys.Viewing() == "pad" then
		if Keys.Has(addon, "pad") then
			ns.RunPad(addon, jobs, opts, typed)
		else
			print("  Your gamepad's buttons aren't set up yet. /shy keys has them.")
		end
	end
	return result
end

local function SayPad(addon, result, why, space, opts)
	if why == "macros" then
		addon:Print(("your gamepad buttons aren't set up: they need %d macros and there's room for %d. Delete %d you don't use, then try again. Nothing changed."):format(
			space.need, space.need - space.short, space.short))
		return
	end
	if why == "ready" then
		addon:Print("the game has no gamepad bars to set up. Nothing changed.")
		return
	end
	if not result then
		addon:Print("you can set up your gamepad buttons once the fight is over.")
		return
	end
	addon:Print(("%d gamepad buttons set up%s.%s"):format(result.placed, result.buildName and (" for " .. result.buildName) or "",
		result.waiting > 0 and (" %d more come as you learn what they do."):format(result.waiting) or ""))
	if result.tidied > 0 then
		print(("  %d of your own gamepad buttons did the same as a new one and were taken off. They come back if you put yours back."):format(result.tidied))
	end
	if #result.rehomed > 0 then
		local names = {}
		for i, entry in ipairs(result.rehomed) do names[i] = Called(entry.held) end
		print(("  %d of your own gamepad buttons moved to a free one: %s."):format(#names, table.concat(names, ", ")))
	end
	if result.kept > 0 then
		print(("  %d buttons you moved stay where you put them."):format(result.kept))
	end
	local wheel
	for _, entry in ipairs(result.left) do
		local job = entry[1]
		if entry[2] == "wheel" then
			wheel = true
		else
			print(("  %s was left: %s."):format(job.name, WHY[entry[2]] or entry[2]))
		end
	end
	local _, class = UnitClass("player")
	local at = wheel and Keys.WHEEL and Keys.WHEEL[class]
	if at then
		print(("  Your %ss are on the game's wheel: hold %s."):format(opts.keeps or "stance", (at:gsub("%+", " + "))))
	end
end

function ns.RunPad(addon, jobs, opts, typed)
	if ns.T.asleep then
		addon:Print("your keys are off, so nothing changed. Turn Keys on in /shy to set them up.")
		return
	end
	local force = strtrim(tostring(typed or "")):lower():gsub("^%-+", "") == "force"
	Keys.asked, Keys.forced = true, force or nil
	local ok, result, why, space = pcall(Keys.Lay, addon, jobs, opts, "pad")
	Keys.asked, Keys.forced = nil, nil
	if not ok then error(result, 0) end
	SayPad(addon, result, why, space, opts)
	return result
end

-- Puts everything back and says so in chat. surface: the same as for Unlay.
function Keys.Back(addon, surface)
	local result = Keys.Unlay(addon, surface)
	if surface == "pad" then
		if not result then
			addon:Print("you can put your gamepad buttons back once the fight is over.")
		else
			addon:Print("your gamepad buttons are as they were.")
		end
		return result
	end
	if not result then
		addon:Print("you can put your keys back once the fight is over.")
		return
	end
	addon:Print(("your keys are as they were%s."):format(result.lost > 0
		and (", but for %d buttons whose old ability couldn't be found"):format(result.lost) or ""))
	local hot = result.hot
	if hot and hot.put > 0 then
		print(("  %d hotkeys are as they were before, too."):format(hot.put))
	end
	if hot and hot.kept > 0 then
		print(("  %d keys you've changed since stay as they are."):format(hot.kept))
	end
	if hot and hot.lost > 0 then
		print(("  %d keys couldn't go back yet. Put your keys back again in a moment."):format(hot.lost))
	end
	return result
end

-- Every key and what it does, as text: the ones you have now, then the ones still to come. With `addon`, abilities the
-- player moved are listed where they are.
function Keys.List(jobs, opts, addon)
	local lines = {}
	opts = opts or {}
	jobs = Keys.Jobs(jobs, opts.build and (opts.build()))
	local before = addon and addon.db.keysBefore and addon.db.keysBefore[UnitGUID("player")]
	local pinned = before and before.pinned or {}
	local seats, waits = Seat(jobs, opts, {}, Bags(), Learns(opts.knows), {}, pinned)
	for _, job in ipairs(jobs) do
		if seats[job] then
			local at = pinned[job.name]
			local where = at and (KeyAt(at, opts) or "No key") or Keys.Key(Hot.KeyFor(seats[job], opts))
			lines[#lines + 1] = ("%s   %s"):format(where, job.what)
		end
	end
	-- Whether all a job waits for is an item. A job that makes its item (/cast), or uses it with a spell (hand), waits for
	-- the spell first.
	local function Bare(job)
		if not job.supply then return false end
		for _, line in ipairs(job) do
			if line:find("^/cast") then return false end
		end
		local spell = job.hand and C_Spell.GetSpellName(job.hand)
		return not job.hand or (spell ~= nil and SecureCmdOptionParse("[known:" .. spell .. "] 1; 0") == "1")
	end
	local function Waiting(heading, bare)
		local headed = false
		for _, job in ipairs(waits) do
			if Bare(job) == bare then
				if not headed then
					headed = true
					lines[#lines + 1] = ""
					lines[#lines + 1] = heading
				end
				lines[#lines + 1] = ("%s   %s"):format(Keys.Key(job.key), job.what)
			end
		end
	end
	Waiting("Still to come, as you learn them:", false)
	Waiting("None in your bags:", true)
	return table.concat(lines, "\n")
end
