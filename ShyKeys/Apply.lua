-- ShyKeys: Laying the keys out, and putting every one of them back
-- (Shy.Keys is written across this folder's files, in the order the TOC lists them.)

local ADDON, ns = ...

local Shy, UI = Shy, Shy.UI
local Keys = Shy.Keys
local DB = ns.DB
local Bags, Base, Before, BindingCalled = ns.Bags, ns.Base, ns.Before, ns.BindingCalled
local Does, EMPTY, Empty, HOT = ns.Does, ns.EMPTY, ns.Empty, ns.HOT
local Held, Holds, Homes, Hot = ns.Held, ns.Holds, ns.Homes, ns.Hot
local HotBook, HotState, JobButton, KeyAt = ns.HotBook, ns.HotState, ns.JobButton, ns.KeyAt
local Kind, LAYOUT, Learns, Macro = ns.Kind, ns.LAYOUT, ns.Learns, ns.Macro
local Made, Moved, Owns, Press = ns.Made, ns.Moved, ns.Owns, ns.Press
local Pressable, Put, Remove, Restore = ns.Pressable, ns.Put, ns.Remove, ns.Restore
local Seat, Several, Slots, Solid = ns.Seat, ns.Several, ns.Slots, ns.Solid
local Spots, Standing, Theirs, watched = ns.Spots, ns.Standing, ns.Theirs, ns.watched
local Keep, Mend, Owned = ns.Keep, ns.Mend, ns.Owned

local SURFACE = ns.SURFACE

-- What a layout says it did, on one surface.
local function Result(learns, build, buildName, surface)
	return { surface = surface, placed = 0, waiting = 0, waits = {}, cleared = 0, gone = {}, bound = 0, tidied = 0, kept = 0, left = {}, new = {},
		moved = {}, at = {}, learns = learns, build = build, buildName = buildName, shared = 0, rehomed = {}, homeless = 0 }
end

-- One surface laid out: the keyboard (SURFACE.keys) or the gamepad (SURFACE.pad), every job on its own key there.
-- Only that surface's buttons and keys are written. ctx: what the surfaces share in one layout (made, before, the
-- build, whether macros can ask what is learned, and Drop: a job's macro let go of on this surface).
local function Pass(S, jobs, opts, ctx)
	local made, before, build, learns = ctx.made, ctx.before, ctx.build, ctx.learns
	local book = S.Book(before)
	local board = S.binds and Hot.On() and Keys.Board(opts) or {}   -- the keys the hotkeys hold: a layout lets none of them go
	jobs = Base(jobs, build, S.schemeId())   -- (what you seldom press is given its key once what you moved is read: below)
	local result = Result(learns, build, ctx.buildName, S.id)
	local pinned = book.pinned
	local function Drop(name)
		ctx.Drop(name, S)
	end
	-- A macro made here for another build's job goes: a character holds few. So does one whose job has no key the
	-- way you move (said), or no gamepad button (the class wheel's stances said once).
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
		if not wanted[name] then Drop(name) end
	end
	S.Moved(made, before, opts)
	-- Forced (Keys.Run): a key you moved goes back to its own button, and leaves the ones you put it on.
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
	-- Asked for by you (Keys.Run: the command, the button): a key you took off every bar comes back. One you moved
	-- to another button stays there. (Laid out on its own, at a level or a talent, it stays off as you left it.)
	if Keys.asked then
		for name, slots in pairs(pinned) do
			if #slots == 0 then
				pinned[name] = nil
				result.back = (result.back or 0) + 1
			end
		end
	end
	-- (the key bindings it is first laid out on: the ones you chose it for, where a key that does nothing may be bound)
	if S.binds and before.layout == nil and before.set == nil then before.set = select(2, HotState()) end
	before.layout = LAYOUT   -- (from here on, a macro off its button was moved by you)
	-- What you seldom press, on the key it has or the next free one (none free: it is left, said so).
	if jobs.spot then
		local spotted = Spots(jobs, build, opts, made, before, true, not S.binds and S or nil)
		jobs = {}
		for _, job in ipairs(spotted) do
			if job.key then
				jobs[#jobs + 1] = job
			elseif Keys.Ever(job, opts, build) then
				result.left[#result.left + 1] = { job, S.binds and "spots" or "padspots" }
				if made[job.name] then Drop(job.name) end
			end
		end
	end
	local owned = {}         -- the buttons each job stands on as this layout begins: slot -> its name
	for _, slots in ipairs({ book.placed, book.pinned }) do
		for name, at in pairs(slots) do
			for _, slot in ipairs(at) do owned[slot] = name end
		end
	end
	local best, known = ctx.best, ctx.known
	local seats, waits = Seat(jobs, opts, made, best, learns, known, pinned, before.last, not S.binds and S or nil)
	-- A job with no seat has no macro: one left by an earlier layout goes, and with it leaves its buttons.
	for _, job in ipairs(waits) do
		result.waiting = result.waiting + 1
		result.waits[#result.waits + 1] = job.name
		if made[job.name] then
			Drop(job.name)
			result.cleared = result.cleared + 1
			-- (one that casts nothing you know now: a talent dropped, a spell unlearned)
			if not job.supply and not job.make and #(Does(job, known, nil, true) or EMPTY) == 0 then result.gone[#result.gone + 1] = job end
		end
	end
	local taken = {}         -- what of yours stood on a button a job took just now: { slot, held }
	-- A job you moved stays where you put it, its macro (or its item) kept up there; the buttons it left are yours too.
	local held, keep = {}, {}   -- the buttons you put a key on; and those, with the ones it left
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
	-- Each other seated job's macro (or item), on the buttons of its seat.
	local wants = {}         -- slot -> the job
	local stood = {}         -- the jobs that got their buttons: job -> true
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
			-- (on the gamepad a job is new there the first time it stands there, whoever made its macro)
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
				-- (made keeps the keyboard's key; the gamepad's spot is in its own book)
				if S.binds then made[job.name] = seat else book.at[job.name] = seat end
				result.at[job.name] = seat
				stood[job] = true
			else
				result.left[#result.left + 1] = { job, why }
			end
		end
	end
	-- What the keys do now: every spell a seated job can cast (a Feed Pet's food handed to it counts its spell),
	-- and every kind of item one uses. Only for a job that got its button: one left without (its macro's name is
	-- yours, its key is kept) casts nothing, and what it would have cast stays on your bars.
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
	local function Covered(held)
		if held[1] == "spell" then
			local name = C_Spell.GetSpellName(held[2])
			return name ~= nil and tidy[name] == true
		elseif held[1] == "item" then
			local sort = Kind(held[2])
			return sort ~= nil and carried[sort] == true
		end
		return false
	end
	-- Every button of the layout: the macro that stands there now, or (one of ours no longer does) blank while
	-- what stood there before is safe elsewhere. A key bound for a job that isn't on it is let go.
	local occupied = {}
	local reserved = {}      -- every button a key of the layout presses: slot -> true
	for job, seat in pairs(seats) do occupied[seat] = job end
	for _, job in ipairs(jobs) do
		local command = job.key and S.Pressing(job.key, opts) or ""
		-- (a key bound to nothing yet keeps its own button blank for its job to come)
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
		-- (a key the layout bound, still as it bound it; or on the job's own spare button: one an older layout bound)
		local given = job.key and before.keys[job.key]
		local ours = (type(given) == "string" and command == given) or (job.spare ~= nil and command == job.spare)
		if S.binds and job.key and ours and not occupied[job.key] and board[job.key] ~= command then
			SetBinding(job.key)
			before.keys[job.key] = nil
			result.unbound = true
		end
	end
	-- A macro made here that stands on a button no key of the layout presses any more (its key was bound to
	-- another button since: the hotkeys set, or put back) leaves it, and what stood there before comes back.
	for _, slots in pairs(S.Standing(made, before)) do
		for _, slot in ipairs(slots) do
			if not wants[slot] and not keep[slot] then Empty(slot, before, made, Covered, taken) end
		end
	end
	-- Forced (Keys.Run): a key whose job hasn't come yet presses a blank button. Whatever else stands there
	-- (yours, or the game's own when you learn a spell) moves to a free button, or goes while a key does it.
	-- It's remembered, and comes back when the keys are put back.
	if Keys.forced then
		for slot in pairs(reserved) do
			if not wants[slot] and not keep[slot] and GetActionInfo(slot) then
				local was, held, later, origin = before.slots[slot], nil, nil, nil
				if was and Holds(slot, was) then
					held, later = was, false   -- (what stood there first: Keep would take it for one put there since)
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
	-- The player's own buttons for what a key now does are tidied away, wherever on any bar they stand: an
	-- ability stands in one place. What a key does is everything its macro can cast now, on any of its lines
	-- (a stance it passes through, the Bloodrage a Charge ends in), not what it would only fall back to.
	-- Each button is remembered, and comes back when the keys are put back. An ability tidied once and put on a
	-- bar again by you stays, and so do those of a key you moved: where those stand is yours.
	-- (each surface on its own: what was tidied off the keyboard's bars says nothing of the gamepad's)
	local done = {}
	for slot, was in pairs(before.slots) do
		local name = was and was[3] and S.Owns(slot) and C_Spell.GetSpellName(was[2])
		if name then done[name] = true end
	end
	-- The same for what the bags hold: a kind of item a key now uses (your water, once Drink has it) stands on that
	-- key alone. (An item one of our jobs stands as is on a button the layout wants, or one you moved it to.)
	local used = {}
	for slot, was in pairs(before.slots) do
		local kind = was and was[3] and was[1] == "item" and S.Owns(slot) and Kind(was[2])
		if kind then used[kind] = true end
	end
	local range = S.Range()
	for n = 1, range and #range or MULTIBAR_7_ACTIONBAR_PAGE * NUM_ACTIONBAR_BUTTONS do
		local slot = range and range[n] or n
		local kind, id = GetActionInfo(slot)
		local name = not wants[slot] and kind == "spell" and C_Spell.GetSpellName(id)
		local sort = not wants[slot] and not keep[slot] and kind == "item" and Kind(id)
		if (name and tidy[name] and not done[name]) or (sort and carried[sort] and not used[sort]) then
			local from = before.homes[slot]
			local first = from and before.slots[from]
			if from then before.homes[slot] = nil end
			if first and Holds(slot, first) then
				-- (moved here by a layout: tidied as the button it came from, which comes back when no key does it)
				first[3] = true
			elseif not before.slots[slot] then
				before.slots[slot] = { kind, id, true }
			end
			PickupAction(slot)
			ClearCursor()
			result.tidied = result.tidied + 1
		end
	end
	-- One tidied for a job that stands on no key now (it left, or never got its button) comes back to its button,
	-- while that is still free. (What a key you moved casts stays off: that key is where it stands.) A button a
	-- key presses stays blank for its job to come: it goes to a free button instead.
	local moved = {}         -- what the keys you moved cast and use: a spell's name or a kind of item -> true
	for job in pairs(seats) do
		if pinned[job.name] then
			for _, name in ipairs(learns and Does(job, known, nil, true) or EMPTY) do moved[name] = true end
			for _, kind in ipairs(job.supply or EMPTY) do moved[kind] = true end
		end
	end
	local homes
	for slot, was in pairs(before.slots) do
		if was and was[3] and S.Owns(slot) and not wants[slot] and not GetActionInfo(slot) then
			local name = learns and was[1] == "spell" and C_Spell.GetSpellName(was[2])
			local sort = was[1] == "item" and Kind(was[2])
			if (name and not tidy[name] and not moved[name]) or (sort and not carried[sort] and not moved[sort]) then
				if not reserved[slot] then
					if Restore(slot, was) then
						before.slots[slot] = nil
						result.untidied = (result.untidied or 0) + 1
					end
				else
					homes = homes or S.Homes(jobs, opts, wants, keep)
					local home = table.remove(homes, 1)
					if home and Restore(home, was) then
						was[3] = nil          -- (on a free button now, and back here when the keys are put back)
						before.homes[home] = slot
						result.untidied = (result.untidied or 0) + 1
					end
				end
			end
		end
	end
	-- Nothing of yours disappears: what a job took a button from just now, and no key does, moves to a free button
	-- (and goes back where it stood when the keys are put back, or the job leaves).
	for _, entry in ipairs(taken) do
		local was = entry.held
		local covered
		if was[1] == "spell" then
			local name = C_Spell.GetSpellName(was[2])
			covered = name ~= nil and tidy[name] == true
		elseif was[1] == "item" then
			local sort = Kind(was[2])
			covered = sort ~= nil and carried[sort] == true
		end
		local first = entry.origin
		if covered and first then
			was[3] = true   -- (moved here by a layout, and a key does it now: tidied, as it would be where it first stood)
		elseif first and not reserved[first] and not wants[first] and not keep[first] and not GetActionInfo(first) then
			-- (moved here by a layout, and the button it first stood on is free again: back there)
			if Restore(first, was) then before.slots[first] = nil end
		elseif not covered then
			homes = homes or S.Homes(jobs, opts, wants, keep)
			local home = table.remove(homes, 1)
			if home and Restore(home, was) then
				-- (what you put there after the layout stays on its new button: the one it left goes back to what
				-- stood there first. One a layout had moved already is still known by the button it first stood on.)
				if not entry.later then before.homes[home] = entry.origin or entry.slot end
				result.rehomed[#result.rehomed + 1] = { held = was, from = entry.slot, to = home }
			else
				result.homeless = result.homeless + 1
			end
		end
	end
	if S.binds and (result.bound > 0 or result.unbound) then SaveBindings(GetCurrentBindingSet()) end
	return result
end

-- A job's macro let go of on one surface while the other is laid out too: off this surface's buttons and out of
-- its book. The macro itself goes once no surface holds it (Apply's end).
local function Let(name, S, made, before)
	local book = S.Book(before)
	local at = S.Standing(made, before)[name]
	for _, slot in ipairs(at or EMPTY) do Empty(slot, before, made) end
	book.placed[name], book.pinned[name] = nil, nil
	if S.binds then
		if made[name] then made[name] = true end   -- (no key of its own on the keyboard now)
	else
		book.at[name] = nil
	end
end

-- Every surface laid out for this character, or only one of them (only: "keys", "pad"), each on its own buttons.
-- (Turned off with no reload, nothing here lays a key: they stay as you have them. "off" says why.)
--   -> the keyboard's result (with pad: the gamepad's), or the gamepad's when only that is laid out
function Keys.Apply(addon, jobs, opts, only)
	opts = opts or {}
	if ns.T.asleep then return nil, "off" end
	if InCombatLockdown() then return nil, "combat" end
	ns.live = true               -- (the keys as they are bound, whatever is drawn of the keys to come)
	Keys.gen = Keys.gen + 1   -- (what the keys show is worked out again)
	local made, before = Made(addon), Before(addon)
	before.surfaces = before.surfaces or { keys = true }
	local on = before.surfaces
	local build, buildName
	if opts.build then build, buildName = opts.build() end
	addon.db.keysBuild = addon.db.keysBuild or {}
	addon.db.keysBuild[UnitGUID("player")] = build or ""
	local learns = Learns(opts.knows)
	if not before.theirs then before.theirs = Theirs(made) end   -- (your macros, before the first layout: never deleted here)
	Owned(made, before)
	local doubles = Mend(before, Keys.forced)
	local list = {}
	for _, id in ipairs({ "keys", "pad" }) do
		if on[id] and (only == nil or only == id) then list[#list + 1] = SURFACE[id] end
	end
	-- (one surface laid out: a macro let go of goes at once; two: once neither holds it)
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
		if entry.addon == addon then entry.waiting = waiting end   -- whether a job still waits for a spell
	end
	for _ in pairs(before.account) do result.shared = result.shared + 1 end   -- (how many of its macros are the account's)
	ns.live = false
	return result
end

-- Laid out as a player asks for it: the hotkeys first, when the board is the pick, so every job's key presses
-- its own button; then every job on its key.  -> Apply's result, with hot (Take's) when the hotkeys were set
-- Your keys stand on every bar: rows 2 and 3 and both side bars (the game's switches 1 to 4) come on with them,
-- wherever your layout stands its bars; nothing else of it changes. What the switches were is kept for this
-- character (keysMade.barsWere), and putting your keys back puts them back (BarsBack).
-- (barsWere keeps the game's seven switches in its order, bars 2 to 8. SHY_BARS says who switched them: a layout of the
-- console's takes them in.)
local KEYED = { bar2 = true, bar3 = true, bar4 = true, bar5 = true }
local function BarsOn(addon)
	local Bars = Shy.Bars
	local on = Bars.Switches()
	if on.bar2 and on.bar3 and on.bar4 and on.bar5 then return end
	local made = ns.Made(addon)
	if made.barsWere == nil then
		made.barsWere = {}
		for i = 1, 7 do made.barsWere[i] = on["bar" .. (i + 1)] and true or false end
	end
	Bars.Want(KEYED, { by = "keys" })
end

local function BarsBack(addon)
	local made = ns.Made(addon)
	local was = made.barsWere
	if not was then return end
	made.barsWere = nil
	Shy.Bars.Want(Shy.Bars.FromSwitches(was), { by = "keys" })
end

-- surface: "pad" lays the gamepad's buttons alone (no hotkey, key or keyboard button changes; "ready": the game
-- has no gamepad bars); nil or "keys" the keyboard alone. The other stays as it is, laid out or not.
function Keys.Lay(addon, jobs, opts, surface)
	if ns.T.asleep then return nil, "off" end
	if InCombatLockdown() then return nil, "combat" end
	local pad = surface == "pad"
	if pad and not Keys.PadReady() then return nil, "ready" end
	-- (no room for its macros: nothing is begun, so nothing is left half laid out)
	local space = Keys.Space(addon, jobs, opts, pad and "pad" or nil)
	if space.short > 0 then return nil, "macros", space end
	local before = Before(addon)
	-- (which surfaces were laid out before this one: an older save's keys, or none)
	local was = before.surfaces or (Keys.Has(addon) and { keys = true }) or {}
	local hot
	if pad then
		before.surfaces = { keys = was.keys, pad = true }
		ns.Char().padNo = nil
	else
		if Keys.Mode() == "shy" then hot = Hot.Take(opts) end
		BarsOn(addon)
		-- (the key bindings it is first laid out on, when the gamepad was laid out first)
		if not was.keys and before.layout ~= nil then before.set = select(2, HotState()) end
		before.surfaces = { keys = true, pad = was.pad }
	end
	local result = Keys.Apply(addon, jobs, opts, pad and "pad" or "keys")
	if result then result.hot = hot end
	Shy:Fire("SHY_KEYS_MODE", Keys.Mode())   -- (laid out: what shows how your keys stand follows)
	return result
end

-- The keyboard laid out again just after Revert(addon, "keys"), on the hotkeys as they are now (they changed in
-- between). The gamepad stays as it is.  -> Apply's result
function ns.Relay(addon, jobs, opts)
	local before = Before(addon)
	local on = before.surfaces or {}
	if not on.keys and before.layout ~= nil then before.set = select(2, HotState()) end
	before.surfaces = { keys = true, pad = on.pad }
	return Keys.Apply(addon, jobs, opts, "keys")
end

-- Put back as a player asks for it: every button as it was, then every hotkey.  -> Revert's result, with hot (Back's)
-- surface: "pad" the gamepad's buttons alone; nil or "keys" the keyboard's with the hotkeys (the gamepad stays as
-- it is); "all" both.
function Keys.Unlay(addon, surface)
	if InCombatLockdown() then return nil, "combat" end
	local result = Keys.Revert(addon, surface ~= "all" and (surface or "keys") or nil)
	if surface ~= "pad" then
		result.hot = Hot.Back()
		BarsBack(addon)
	end
	-- (the gamepad put back: the switch to its screen stops offering to lay it out)
	if surface == "pad" or surface == "all" then ns.Char().padNo = true end
	Shy:Fire("SHY_KEYS_MODE", Keys.Mode())   -- (put back: the same)
	return result
end

-- Picks whose hotkeys a layout uses. With keys laid out (or the hotkeys set) it is done now: the keys put
-- back, the hotkeys set or returned, and the keys laid out again on what the keyboard then presses.
--   -> true, or false in a fight
function Keys.SetMode(mode)
	if ns.T.asleep or (mode ~= "shy" and mode ~= "own") then return false end
	local mine = watched[1]
	local laid = mine ~= nil and Keys.Has(mine.addon)
	local stands = mode == Keys.Mode() and (Hot.On() == (mode == "shy") or not laid)
	if not stands and (laid or Hot.On()) then
		if InCombatLockdown() then return false end
		-- (the keyboard alone: the gamepad's buttons stay as they are)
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

-- Whether this character's keys are laid out, or the open setup window means to lay them out: every bar of
-- the layout is wanted on screen then, the flyout with them.
function Keys.Wanted()
	local mine = watched[1]
	if not mine then return false end
	local plan = Shy.Setup and Shy.Setup.Current and Shy.Setup.Current()
	local pick = plan and plan.keys and plan.keys.pick
	if pick then return pick ~= "off" and pick ~= "skip" end   -- (No, or nothing laid out: no bars wanted for it)
	return Keys.Has(mine.addon)
end

-- Every button and key as it was before the first layout, and the macros made here gone.  -> { put, lost }
-- surface: "keys" or "pad" puts back that one alone while the other stays laid out: its buttons as they were (and
-- the keyboard's keys), and only the macros the other doesn't use go. Nil, or the other not laid out: everything.
function Keys.Revert(addon, surface)
	if InCombatLockdown() then return nil, "combat" end
	Keys.gen = Keys.gen + 1
	local who = UnitGUID("player")
	local made, before = Made(addon), Before(addon)
	local on = before.surfaces or { keys = true }
	local other = surface == "keys" and "pad" or surface == "pad" and "keys" or nil
	if not (other and on[other]) then surface = nil end
	Mend(before)
	-- The surfaces put back, and the one that stays (its book keeps the macros it uses).
	local back, stays = {}, surface and SURFACE[other] or nil
	if surface then back[1] = SURFACE[surface] else back[1], back[2] = SURFACE.keys, SURFACE.pad end
	local keep = stays and stays.Book(before) or nil
	local function Kept(name) return keep ~= nil and (keep.placed[name] ~= nil or keep.pinned[name] ~= nil) end
	local ours = {}          -- the buttons our macros and items stand on: empty once they go
	for _, S in ipairs(back) do
		local book = S.Book(before)
		for name, slots in pairs(S.Standing(made, before)) do
			for _, slot in ipairs(slots) do ours[slot] = true end
			-- (an item you moved, or that stands where the layout didn't put it: off that button too)
			if before.last[name] then book.pinned[name] = slots end
		end
	end
	local names = {}
	for name in pairs(made) do
		if not Kept(name) then names[#names + 1] = name end
	end
	for _, name in ipairs(names) do
		Remove(name, made, before)             -- deleted, it leaves every button it stood on
	end
	for slot in pairs(ours) do                 -- (one that was yours before, or the other surface's: off these buttons all the same)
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
	-- What a job moved to a free button leaves it: it goes back where it stood.
	for home, from in pairs(before.homes) do
		local held = before.slots[from]
		if Mine(home) and held and Holds(home, held) then
			PickupAction(home)
			ClearCursor()
		end
	end
	local result = { put = 0, lost = 0 }
	for slot, held in pairs(before.slots) do
		-- (what you have put on a button since stays)
		if Mine(slot) and held and (ours[slot] or not GetActionInfo(slot)) then
			if Restore(slot, held) then
				result.put = result.put + 1
			else
				result.lost = result.lost + 1
			end
		end
	end
	local unbound = false
	if on.keys and (surface == nil or surface == "keys") then
		for key, command in pairs(before.keys) do
			-- (a key you have bound to something else since stays yours)
			if command == true or GetBindingAction(key) == command then
				SetBinding(key)
				unbound = true
			end
		end
	end
	if unbound then SaveBindings(GetCurrentBindingSet()) end
	if not surface then
		addon.db.keysBefore[who], addon.db.keysMade[who] = nil, nil
		if addon.db.keysBuild then addon.db.keysBuild[who] = nil end
		return result
	end
	-- One put back, the other laid out still: what of this one's is kept goes, the rest stays as it is.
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
			if type(seat) == "string" then made[name] = true end   -- (no key on the keyboard now)
		end
	else
		before.pad = nil
	end
	before.surfaces = { [other] = true }
	return result
end

local WHY = {
	key = "its key does something else: have your hotkeys set up in /shy keys, or bind it to an action button",
	kept = "you kept its key as you had it. Untick it in /shy keys to give it the key",
	yours = "you have a macro of your own by that name: rename yours, then lay them out again",
	full = "there is no room for another macro, this character's or the account's",
	name = "the game can't name one of its spells yet: lay them out again in a moment",
	taken = "you put another key's ability on its button",
	move = "it has no key yet for the way you move",
	spots = "Shift + 6 to = all hold something of yours: free one, then lay them out again",
	none = "your bags hold none",
	pad = "it has no gamepad button",
	padspots = "page 2's free buttons all hold something of yours: free one, then lay them out again",
	ready = "the game has no gamepad bars to put it on",
}

-- What a button held, as it is said: a spell's or an item's name, a macro's.
local function Called(held)
	if held[1] == "spell" then return C_Spell.GetSpellName(held[2]) or "a spell" end
	if held[1] == "item" then return C_Item.GetItemNameByID(held[2]) or "an item" end
	return tostring(held[2])
end

-- What a layout would take a button from that no key then does, with nothing done: your own buttons that would
-- move to a free one, by name (a spell, an item, a macro of yours). Read for the keys as they are drawn (the
-- hotkeys looked at), once a frame and state.
-- (surface: "pad" for the gamepad's buttons; nil the keyboard's)
--   -> names, and a row for everything of yours a job's button holds: { key, slot, job, held, name, icon,
--      covered (a key casts or uses it then: taken off, not moved) }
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
					if made[name] and Owns(name, before, kind, id) then held = nil end   -- (one of ours)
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

-- asked: the choice was made where every key it changes is shown (the keys' panel, setup). Not asked (a chat
-- command), hotkeys that would take a key of yours lay nothing out: the keys' page opens to show each one.
-- typed: the words after the command. "force" lays out every key as it comes: keys you kept or bound yourself
-- are the hotkeys' again, and keys you moved go back to their own buttons. Put back still brings back yours.
-- surface: "pad" lays out the gamepad's buttons (said on its own); nil the keyboard.
function Keys.Run(addon, jobs, opts, asked, typed, surface)
	opts = opts or {}
	if surface == "pad" then return ns.RunPad(addon, jobs, opts, typed) end
	if ns.T.asleep then
		addon:Print("your keys are off, so nothing is changed. Turn Keys on in /shy to set them up.")
		return
	end
	local word = strtrim(tostring(typed or "")):lower():gsub("^%-+", "")
	if word ~= "" and word ~= "force" then
		addon:Print(("nothing is changed: \"%s\" isn't a word the keys know. Add force to set up every key, even ones you kept or moved."):format(
			strtrim(tostring(typed))))
		return
	end
	local force = word == "force"
	if not asked and not force and Keys.Mode() == "shy" and not Hot.On() and not InCombatLockdown() then
		-- (every one a hand relies on said by name, the rest counted)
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
			addon:Print(("nothing is changed yet. Setting up your keys would change %d of your keys%s. /shy keys lists each one, so you can keep any you want before you press Set up my keys."):format(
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
		print(("  %d keys you bound to something else yourself stay as you have them."):format(result.hot.kept))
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
		print(result.unpinned == 1 and "  A key you'd moved is back on its own button."
			or ("  %d keys you'd moved are back on their own buttons."):format(result.unpinned))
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
	return result
end

-- What a gamepad layout did, said in chat.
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
		print(("  %d of your own gamepad buttons for abilities that are on a button now were taken off. They come back if you put them back."):format(result.tidied))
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
		print(("  Your %ss are on the game's own wheel: hold %s."):format(opts.keeps or "stance", (at:gsub("%+", " + "))))
	end
end

function ns.RunPad(addon, jobs, opts, typed)
	if ns.T.asleep then
		addon:Print("your keys are off, so nothing is changed. Turn Keys on in /shy to set them up.")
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

-- surface: as Unlay's ("pad", nil or "keys", "all").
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
		print(("  %d keys you have bound to something else since stay as you have them."):format(hot.kept))
	end
	if hot and hot.lost > 0 then
		print(("  %d keys the game wouldn't take back yet are still kept: put your keys back again in a moment."):format(hot.lost))
	end
	return result
end

function Keys.List(jobs, opts, addon)
	local lines = {}
	-- Where each job stands for this character now (one you moved, where you put it); then what is still to
	-- come, on the key it will have.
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
	if #waits > 0 then
		lines[#lines + 1] = ""
		lines[#lines + 1] = "Still to come, as you learn them:"
		for _, job in ipairs(waits) do
			lines[#lines + 1] = ("%s   %s"):format(Keys.Key(job.key), job.what)
		end
	end
	return table.concat(lines, "\n")
end
