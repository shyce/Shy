-- Works out which key and button each job gets, and puts things on buttons and takes them off again.
-- Apply.lua calls these in the right order. Keep has to run before a button is changed, because it saves what the
-- player had there. Jobs.lua explains the words used here, and Before() there lists what's saved.

local ADDON, ns = ...

local Shy = Shy
local Keys = Shy.Keys
local DB = ns.DB
local Button, EMPTY, Find, HOT = ns.Button, ns.EMPTY, ns.Find, ns.HOT
local Hot, HotBook, HotState, Ident = ns.Hot, ns.HotBook, ns.HotState, ns.Ident
local NAMED, Owns, PAGES, Race = ns.NAMED, ns.Owns, ns.PAGES, ns.Race
local Ready, Scheme, Slots, Solid = ns.Ready, ns.Scheme, ns.Slots, ns.Solid
local Sort, Where, watched = ns.Sort, ns.Where, ns.watched

---------------------------------------------------------------------------
-- Which button a key presses
---------------------------------------------------------------------------

ns.live = false   -- true while keys are being set up. Previews are ignored then.

-- The bindings to draw in a preview, key -> command, or nil to show the real ones. That's the new hotkeys before you
-- take them, or your old ones while the new ones are set.
-- The answer is kept for the frame, because this runs for every key at every level.
local function Coming()
	if ns.live then return nil end
	local at, move = GetTime(), DB() and DB().keysMove
	if HOT.at ~= at or HOT.gen ~= Keys.gen or HOT.look ~= Keys.look or HOT.move ~= move then
		HOT.at, HOT.gen, HOT.look, HOT.move = at, Keys.gen, Keys.look, move
		local mine = watched[1]
		local shown = HOT.pretend or Keys.Mode()
		local map = false
		if shown == "shy" then
			if not Hot.On() and (HOT.pretend or not (mine and Keys.Has(mine.addon))) then map = Keys.Board(mine and mine.opts) end
		elseif Hot.On() then
			map = Hot.Was()
		end
		HOT.coming = map
	end
	return HOT.coming or nil
end

-- A key's binding command, from the preview if there is one.
local function Action(key)
	local coming = Coming()
	local command = coming and coming[key]
	if command ~= nil then return command end
	return GetBindingAction(key)
end
Keys.Doing = Action

-- A key other than `except` that presses a button, or nil. button: its binding command.
function Hot.Pressed(button, except)
	local coming = Coming()
	for k, command in pairs(coming or EMPTY) do
		if command == button and k ~= except then return k end
	end
	for _, k in ipairs({ GetBindingKey(button) }) do
		if k ~= except and (not coming or coming[k] == nil or coming[k] == button) then return k end
	end
end

-- The binding command of the button a key presses, or nil. The second result is true if the key does nothing yet and
-- has to be bound to that button first.
-- A key you kept or changed yourself is never bound again. Its ability still goes on the button it would have had,
-- but only if another key presses that button.
local function Pressable(key, opts, spare)
	local command = Action(key)
	if command ~= "" and Slots(command, opts) then return command end
	local own = Hot.ButtonOf(key)
	if own and Keys.Mode() == "shy" and (Hot.Keeps(key) or Hot.Mine(key)) then
		return Hot.Pressed(own, key) and Slots(own, opts) and own or nil
	end
	if command ~= "" then return nil end
	if Keys.Moving(key) or Hot.Keeps(key) then return nil end   -- you kept a key that does nothing
	local want = Button(key) or spare
	if want and not GetBindingKey(want) then return want, true end
end

-- The same, with the real bindings and never binding anything. "" for none.
function Hot.Pressing(key, opts)
	local command = GetBindingAction(key)
	if command ~= "" and Slots(command, opts) then return command end
	local own = Hot.ButtonOf(key)
	if own and Keys.Mode() == "shy" and (Hot.Keeps(key) or Hot.Mine(key)) and Hot.Pressed(own, key) then return own end
	return ""
end

-- The key that really presses an ability meant for `seat`. It's another key if you kept or changed that one.
function Hot.KeyFor(seat, opts)
	local own = Hot.Pressing(seat, opts)
	if own ~= "" and own ~= GetBindingAction(seat) then return Hot.Pressed(own, seat) or seat end
	return seat
end

-- Your keys were set up with the new hotkeys, but those aren't in the key bindings you use now. You reset them, or
-- switched between account and character bindings. Nothing is moved or bound until you set the hotkeys up again.
function Keys.Paused(addon)
	return Keys.Has(addon) and HotBook().mode == "shy" and not Hot.On()
end

-- Whether a key that does nothing may be bound: only in key bindings the player chose to change. That's when the new
-- hotkeys are set in them, the mode is "own", or the keys were first set up in them (before.set).
function Hot.MayBind(before)
	if Hot.On() or HotBook().mode == "own" then return true end
	local _, id = HotState()
	return before ~= nil and before.set ~= nil and before.set == id
end

-- Pressable, but it also binds the key if needed and allowed. The second result is true if it did.
local function Press(key, opts, before, spare)
	local command, unbound = Pressable(key, opts, spare)
	if not unbound then return command end
	if not Hot.MayBind(before) then return nil end
	if SetBinding(key, command) then
		before.keys[key] = command
		return command, true
	end
end

local function JobButton(job, opts, before)
	return Press(job.key, opts, before, job.spare)
end

---------------------------------------------------------------------------
-- Putting things on buttons and saving what was there
---------------------------------------------------------------------------

-- Whether a slot has exactly `held`: { kind, id }, or { "macro", name }.
local function Holds(slot, held)
	local kind, id = GetActionInfo(slot)
	if kind ~= held[1] then return false end
	if kind == "macro" then return C_ActionBar.GetActionText(slot) == held[2] end
	return id == held[2]
end

-- Call this before a job takes a button. It returns what the player has there, so it can be moved to a free button.
--   nothing         the button is empty, or what's there was put by this addon
--   held            what was there before the first setup. It's saved in before.slots.
--   held, true      something the player put there later. The button's saved original stays as it was.
--   held, false, from   something that was moved here from slot `from` earlier. It's still saved under `from`.
local function Keep(slot, before, made)
	local from = before.homes[slot]
	if from ~= nil then
		before.homes[slot] = nil
		local was = before.slots[from]
		if was and Holds(slot, was) then
			if before.slots[slot] == nil then before.slots[slot] = false end   -- this slot was empty originally
			return was, false, from
		end
	end
	local kind, id = GetActionInfo(slot)
	if before.slots[slot] ~= nil then
		if kind == "macro" then
			local text = C_ActionBar.GetActionText(slot)
			if text and not made[text] then return { kind, text }, true end
		elseif kind then
			for name in pairs(before.last) do
				if made[name] and Owns(name, before, kind, id) then return nil end
			end
			return { kind, id }, true
		end
		return nil
	end
	local held = false
	if kind == "macro" then
		local text = C_ActionBar.GetActionText(slot)
		if text and not made[text] then held = { kind, text } end
	elseif kind then
		held = { kind, id }
	end
	before.slots[slot] = held
	return held or nil
end

-- Puts a job on a slot.
--   taken   a list that gets what the player had there: { slot, held, later, origin }, as Keep returned it
--   owned   slot -> the job that was there before. What that job left there isn't the player's.
local function Put(job, slot, before, made, taken, owned)
	local name = job.name
	if Solid(job) then
		local item = before.last[name]
		if not item then return end
		local kind, id = GetActionInfo(slot)
		local same = kind == Sort(name, before) and id == item
		if not same then
			if job.spell then C_Spell.PickupSpell(item) else C_Item.PickupItem(item) end
			-- The cursor stays empty if you have none of the item. The button then keeps what it has.
			if not GetCursorInfo() then return end
		end
		if not (owned and owned[slot] == name) then
			-- Save it even if it's the same item, so it comes back when the keys are put back.
			local held, later, origin = Keep(slot, before, made)
			if held and taken and not same then taken[#taken + 1] = { slot = slot, held = held, later = later, origin = origin } end
			-- The player's button is the job's button now. Remove takes it when the job leaves, so mark it as removed.
			-- Then it comes back like a button that a key does the same as.
			if same and held and not later then held[3] = true end
		end
		if same then return end
		PlaceAction(slot)
		ClearCursor()
		return
	end
	if C_ActionBar.GetActionText(slot) == name then return end
	-- Look the macro up now. The game sorts macros by name, so making one changes the index of the others.
	local index = Find(name, Where(name, before))
	if not index then return end
	local held, later, origin = Keep(slot, before, made)
	if held and taken then taken[#taken + 1] = { slot = slot, held = held, later = later, origin = origin } end
	PickupMacro(index)
	PlaceAction(slot)
	ClearCursor()
end

-- Clears the free button that the player's thing from `slot` was moved to, before it goes back to `slot`.
local function Unhome(slot, before)
	local held = before.slots[slot]
	for home, from in pairs(before.homes) do
		if from == slot then
			if held and Holds(home, held) then
				PickupAction(home)
				ClearCursor()
			end
			before.homes[home] = nil
		end
	end
end

-- How to put each kind of thing on the cursor. The kinds and ids are GetActionInfo's, except that a macro's id is its
-- name.
local PICKUP = {
	spell = function(id) C_Spell.PickupSpell(id) end,
	item = function(id) C_Item.PickupItem(id) end,
	macro = function(name)
		local index = Find(name, true)
		if index then PickupMacro(index) end
	end,
	-- A mount can only be picked up by its place in the journal, so one the journal's filters hide isn't found.
	summonmount = function(id)
		for i = 1, C_MountJournal.GetNumDisplayedMounts() do
			if C_MountJournal.GetDisplayedMountID(i) == id then return C_MountJournal.Pickup(i) end
		end
	end,
	summonpet = function(id) C_PetJournal.PickupPet(id) end,
	flyout = function(id)
		local bank = Enum.SpellBookSpellBank.Player
		for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
			local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
			for i = 1, info and info.numSpellBookItems or 0 do
				local place = info.itemIndexOffset + i
				local item = C_SpellBook.GetSpellBookItemInfo(place, bank)
				if item and item.itemType == Enum.SpellBookItemType.Flyout and item.actionID == id then
					return C_SpellBook.PickupSpellBookItem(place, bank)
				end
			end
		end
	end,
}

-- Puts something of the player's on a slot. Returns false if it can't be picked up any more.
local function Restore(slot, held)
	local Pickup = PICKUP[held[1]]
	if Pickup and held[2] ~= nil then Pickup(held[2]) end
	local found = GetCursorInfo() ~= nil
	if found then PlaceAction(slot) end
	ClearCursor()
	return found
end

-- The gamepad's action slots come after all of the keyboard's bars.
local function OnPad(slot)
	return slot > MULTIBAR_7_ACTIONBAR_PAGE * NUM_ACTIONBAR_BUTTONS
end

-- Fixes saves from an older version that could copy a player's button. It saved the same thing for several slots,
-- and then put back one more copy each time. This leaves each thing one saved slot (the lowest) and one button.
-- It runs once for each character. With `forced` it runs every time and also removes copies from all keyboard bars.
-- The keyboard and gamepad are separate, so the same thing on both isn't a copy.
-- Returns how many buttons it cleared.
local MENDED = 1
local function Mend(before, forced)
	if not forced and (before.mended or 0) >= MENDED then return 0 end
	before.mended = MENDED
	local cleared = 0
	local bars = {}              -- with `forced`: every slot of the keyboard's bars
	if forced then
		for n = 1, NUM_ACTIONBAR_BUTTONS do bars[#bars + 1] = n end
		for _, page in pairs(PAGES) do
			for n = 1, NUM_ACTIONBAR_BUTTONS do bars[#bars + 1] = (page - 1) * NUM_ACTIONBAR_BUTTONS + n end
		end
		table.sort(bars)
	end
	local jobs = {}              -- slots a job is on. A solid job's item there isn't a copy.
	local pad = before.pad or EMPTY
	for _, slots in ipairs({ before.placed, before.pinned, pad.placed or EMPTY, pad.pinned or EMPTY }) do
		for _, at in pairs(slots) do
			for _, slot in ipairs(at) do jobs[slot] = true end
		end
	end
	local firsts = {}            -- "kind:id" (with "pad:" for the gamepad) -> the slots it's saved for
	for slot, held in pairs(before.slots) do
		if held then
			local id = (OnPad(slot) and "pad:" or "") .. held[1] .. ":" .. tostring(held[2])
			firsts[id] = firsts[id] or {}
			table.insert(firsts[id], slot)
		end
	end
	for _, slots in pairs(firsts) do
		table.sort(slots)
		local first, held = slots[1], before.slots[slots[1]]
		local mine, copies = {}, {}
		for _, slot in ipairs(slots) do mine[slot] = true end
		-- Look on the saved slots, on the free buttons it was moved to, and with `forced` on every bar.
		local looked = {}
		local function Look(slot)
			if looked[slot] or jobs[slot] then return end
			looked[slot] = true
			if Holds(slot, held) then copies[#copies + 1] = slot end
		end
		for _, slot in ipairs(slots) do Look(slot) end
		for home, from in pairs(before.homes) do
			if mine[from] then
				before.homes[home] = nil
				Look(home)
			end
		end
		if not OnPad(first) then
			for _, slot in ipairs(bars) do Look(slot) end
		end
		for n = 2, #slots do before.slots[slots[n]] = false end
		table.sort(copies)
		local kept = copies[1]
		for _, slot in ipairs(copies) do
			if slot == first then kept = first end
		end
		if kept and kept ~= first then
			before.homes[kept] = first
			held[3] = nil            -- it's on the bars, so it wasn't removed
		end
		for _, slot in ipairs(copies) do
			if slot ~= kept then
				PickupAction(slot)
				ClearCursor()
				cleared = cleared + 1
			end
		end
	end
	return cleared
end

---------------------------------------------------------------------------
-- Which key each job is on now
---------------------------------------------------------------------------

local KeyOf   -- defined below

-- Returns seats (job -> key) and waits (a list of the jobs that aren't ready).
--   1. Every job with something to do gets the key it lists. A job whose spells are all on earlier jobs' keys waits.
--   2. An easy key whose ability isn't learned yet is used for a job from a harder key: first the one on Shift + the
--      same letter, then in list order. That job goes back once the easy key's ability is learned.
--   3. If you moved an ability onto another job's key, that job gets the key you left.
-- Jobs that use items never move to an easier key.
--   made, pinned, last   from Made and Before
--   best                 what Bags() found
--   learns, known        see Ready
--   surface              ns.SURFACE.pad, or nil for the keyboard
--   cache                optional { does, ids, whens }: gets what Does returned, by job
local function Seat(jobs, opts, made, best, learns, known, pinned, last, surface, cache)
	pinned = pinned or {}
	local Can, Beside, KeyAtSlots = Pressable, nil, KeyOf
	if surface then Can, Beside, KeyAtSlots = surface.Pressable, surface.Sibling, surface.KeyOf end
	local seats, waits, abilities, stays = {}, {}, {}, {}
	-- Spell jobs go in the second pass. If a macro still uses the same spell until you learn a better one, the macro
	-- keeps it and the job with the plain spell waits.
	local readies = {}
	for pass = 1, 2 do
		for i, job in ipairs(jobs) do
			if (job.spell ~= nil) == (pass == 2) then
				local ready, does, ids, whens = Ready(job, best, learns, known, opts.shifts)
				if cache and does then
					cache.does[job], cache.ids[job], cache.whens[job] = does, ids, whens
				end
				if ready and does and not job.supply and job.shared ~= true then
					local taken = job.shared == "stays" and stays or abilities
					local own = false
					for _, name in ipairs(does) do
						if not taken[name] then own = true end
					end
					if own then
						for _, name in ipairs(does) do taken[name] = true end
					else
						ready = false
					end
				end
				readies[job] = ready or false
			end
			if i % 2 == 0 then
				if ns.Pause then ns.Pause() elseif Shy.HubTurn then Shy.HubTurn() end
			end
		end
	end
	for _, job in ipairs(jobs) do
		local ready = readies[job]
		-- You ran out of an item. The key stays, and its button shows what to buy.
		if not ready and job.supply and made[job.name] then
			if job.item then
				ready = last ~= nil and last[job.name] ~= nil
			else
				local index, text = Find(job.name)
				if not index then index, text = Find(job.name, "account") end
				ready = index ~= nil and (text:find("/use ", 1, true) ~= nil or text:find("/castsequence ", 1, true) ~= nil)
			end
		end
		if not job.key then
			-- It has no key for the way you move. Apply reports it.
		elseif ready then
			seats[job] = job.key
		else
			waits[#waits + 1] = job
		end
	end
	local prime, home = {}, {}
	local PRIME = (surface and surface.scheme() or Scheme()).prime
	for _, key in ipairs(PRIME) do prime[key] = true end
	for _, job in ipairs(jobs) do
		if job.key then home[job.key] = job end
	end
	-- The easy keys that can be lent, in order. A key that no job was made for stays empty.
	local free = {}
	for _, key in ipairs(PRIME) do
		if home[key] and not seats[home[key]] and Can(key, opts) then free[#free + 1] = key end
	end
	local function Take(job, at)
		seats[job] = table.remove(free, at)
	end
	-- Jobs with an `early` key get that one first. It doesn't have to be an easy key.
	local early = {}
	for _, job in ipairs(jobs) do
		if job.early and seats[job] == job.key and not job.supply and not pinned[job.name] then
			for at, key in ipairs(free) do
				if key == job.early then
					Take(job, at)
					break
				end
			end
			local key = job.early
			local owner = home[key]
			if seats[job] == job.key and not prime[key] and not early[key] and owner and owner ~= job and not seats[owner]
				and Can(key, opts) then
				seats[job], early[key] = key, true
			end
		end
	end
	-- Pass 1: from Shift + the same key. Pass 2: any free key.
	for pass = 1, 2 do
		for _, job in ipairs(jobs) do
			if #free > 0 and job.key and seats[job] == job.key and not prime[job.key] and not job.supply and not job.stay and not pinned[job.name] then
				local letter
				if Beside then letter = Beside(job.key) else letter = job.key:match("^SHIFT%-(.+)$") end
				for at, key in ipairs(free) do
					if pass == 2 or key == letter then
						Take(job, at)
						break
					end
				end
			end
		end
	end
	-- You moved an ability onto another job's key, so swap them. Without this the other job would have no key.
	for _, job in ipairs(jobs) do
		local at = pinned[job.name]
		local key = at and #at > 0 and seats[job] and KeyAtSlots(at, opts)
		if key and key ~= seats[job] then
			local left, free = seats[job], true
			for other, seat in pairs(seats) do
				if other ~= job and seat == left then free = false end
			end
			for other, seat in pairs(seats) do
				if free and other ~= job and seat == key and not pinned[other.name] then
					seats[other], free = left, false
				end
			end
		end
	end
	return seats, waits
end

---------------------------------------------------------------------------
-- Clearing buttons, and what the player moved
---------------------------------------------------------------------------

-- Whether the player's thing from `slot` is still on the free button it was moved to.
local function Housed(slot, before, held)
	for home, from in pairs(before.homes) do
		if from == slot and Holds(home, held) then return true end
	end
	return false
end

-- Takes a job off a slot and puts back what the player had there. It never touches something that is the player's.
-- The slot stays empty if the player's thing is on a free button, or if a key does the same.
--   covered   function(held): whether one of the new keys does the same as `held`
--   taken     Put's list. What's in it is still being moved, so it isn't put back here.
local function Empty(slot, before, made, covered, taken)
	local text = C_ActionBar.GetActionText(slot)
	if text then
		if not made[text] then return end
		PickupAction(slot)
		ClearCursor()
	else
		local kind, id = GetActionInfo(slot)
		local ours = false
		-- The same item or spell on a slot no job ever used was put there by the player.
		if (kind == "item" or kind == "spell") and before.slots[slot] ~= nil then
			for name in pairs(before.last) do
				if made[name] and Owns(name, before, kind, id) then ours = true end
			end
		end
		if ours then
			-- It can also be the player's, moved here from another slot. It's removed because the job does the same.
			local from = before.homes[slot]
			local first = from and before.slots[from]
			if first and Holds(slot, first) then first[3], before.homes[slot] = true, nil end
			PickupAction(slot)
			ClearCursor()
		elseif kind then
			return
		end
	end
	local held = before.slots[slot]
	if held and held[3] then return end        -- a key does the same, so it only comes back with Revert
	if held and Housed(slot, before, held) then return end
	for _, entry in ipairs(held and taken or EMPTY) do
		if entry.origin == slot then return end
	end
	if held and covered and covered(held) then
		held[3] = true
		return
	end
	if held then
		Unhome(slot, before)
		-- It can't be picked up now, such as an item you've run out of. It stays saved for the next layout or Revert.
		if not Restore(slot, held) then return end
	end
	before.slots[slot] = nil
end

-- The slots each job is on now: name -> { slot, ... }.
-- range: the slots to look at, such as the gamepad's. nil for all of the keyboard's bars.
local function Standing(made, before, range)
	local at, items = {}, nil
	for name, item in pairs(before and before.last or EMPTY) do
		if made[name] then
			items = items or {}
			items[Ident(Sort(name, before), item)] = name
		end
	end
	local count = range and #range or MULTIBAR_7_ACTIONBAR_PAGE * NUM_ACTIONBAR_BUTTONS
	for n = 1, count do
		local slot = range and range[n] or n
		local text = C_ActionBar.GetActionText(slot)
		local name = text and made[text] and text or nil
		if not name and items and not text then
			local kind, id = GetActionInfo(slot)
			name = (kind == "item" or kind == "spell") and items[Ident(kind, id)] or nil
		end
		if name then
			at[name] = at[name] or {}
			table.insert(at[name], slot)
		end
	end
	return at
end

-- Whether two lists have the same slots, in any order.
local function Same(a, b)
	if #a ~= #b then return false end
	local set = {}
	for _, slot in ipairs(a) do set[slot] = true end
	for _, slot in ipairs(b) do
		if not set[slot] then return false end
	end
	return true
end

-- Finds what the player moved since the keys were set up, and saves it in before.pinned. A job that's back on the slot
-- it was put on is no longer pinned.
local function Moved(made, before, opts)
	local at = Standing(made, before)
	if next(at) == nil then return end   -- the game hasn't loaded the bars yet, right after login
	-- Older versions could put a macro on the wrong button, so a wrong place doesn't mean the player moved it.
	if (before.layout or 1) < NAMED then
		wipe(before.pinned)
		return
	end
	for name, seat in pairs(made) do
		local placed = before.placed[name]
		if not placed and type(seat) == "string" then   -- an older save has only the key
			local command = GetBindingAction(seat)
			placed = command ~= "" and Slots(command, opts) or nil
		end
		if placed then
			local now = at[name] or {}
			before.pinned[name] = not Same(now, placed) and now or nil
		end
	end
	-- Older versions didn't recognize another rank of a spell and took it as removed. Undo that once.
	if not before.ranked then
		before.ranked = true
		for name, slots in pairs(before.pinned) do
			if #slots == 0 and Sort(name, before) == "spell" then before.pinned[name] = nil end
		end
	end
	-- If you unbound a job's key and no other key presses its button, the ability stays on that button. If you bound the
	-- key to another button, the ability follows the key there.
	for name, seat in pairs(made) do
		local placed = before.placed[name]
		if type(seat) == "string" and placed and #placed > 0 and not before.pinned[name] and at[name] then
			local command = Hot.Pressing(seat, opts)
			if command == "" or not Slots(command, opts) then before.pinned[name] = placed end
		end
	end
end

---------------------------------------------------------------------------
-- Key names
---------------------------------------------------------------------------

-- The key that presses one of these slots, such as "SHIFT-W", or nil.
function KeyOf(slots, opts)
	for _, slot in ipairs(slots) do
		local page = math.floor((slot - 1) / NUM_ACTIONBAR_BUTTONS) + 1
		local n = (slot - 1) % NUM_ACTIONBAR_BUTTONS + 1
		local command
		if page == 1 or (page > NUM_ACTIONBAR_PAGES and page <= NUM_ACTIONBAR_PAGES + (opts.forms or 0)) then
			command = "ACTIONBUTTON" .. n
		else
			for bar, at in pairs(PAGES) do
				if at == page then command = bar .. n end
			end
		end
		local key = command and GetBindingKey(command)
		if key then return key end
	end
end

-- The same as text, such as "Shift + W".
local function KeyAt(slots, opts)
	local key = KeyOf(slots, opts)
	return key and Keys.Key(key)
end

local SAID = {
	LEFT = "Left Arrow", RIGHT = "Right Arrow", UP = "Up Arrow", DOWN = "Down Arrow",
	PAGEUP = "Page Up", PAGEDOWN = "Page Down", PRINTSCREEN = "Print Screen",
	SCROLLLOCK = "Scroll Lock", NUMLOCK = "Num Lock", CAPSLOCK = "Caps Lock",
	BACKSPACE = "Backspace", ESCAPE = "Escape", INSERT = "Insert", DELETE = "Delete",
	HOME = "Home", END = "End", SPACE = "Space", TAB = "Tab", ENTER = "Enter",
}

-- A key as text, such as "Shift + Mouse 4" or "Left Arrow". Works for gamepad spots too.
function Keys.Key(key)
	if Keys.IsPad(key) and Keys.PadSaid then return Keys.PadSaid(key) end
	local said = (key:gsub("ALT%-", "Alt + "):gsub("CTRL%-", "Ctrl + "):gsub("SHIFT%-", "Shift + "):gsub("BUTTON(%d)", "Mouse %1"))
	local tail = said:match("([%u%d]+)$")
	if tail and SAID[tail] then said = said:sub(1, #said - #tail) .. SAID[tail] end
	return said
end

-- The short form for a keycap: "Ctrl C".
function Hot.Plate(key)
	return (Keys.Key(key):gsub(" %+ ", " "))
end

-- A key with the modifiers held right now, the way the game writes it: "CTRL-SHIFT-B".
function Hot.Chord(key)
	return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

---------------------------------------------------------------------------
-- The jobs of a build
---------------------------------------------------------------------------

-- The id and name of the talent build you play, or nil.
function Keys.Build()
	local build = Shy.Build and Shy.Build.Played()
	if build then return build.id, build.name end
end

local laidOut = setmetatable({}, { __mode = "k" })   -- Base's cache: jobs -> "build|scheme|race" -> the result

-- Every spot of page 1, the easiest first: a trigger and a face button, a trigger and the d-pad, the d-pad alone.
local EASIEST = {}
do
	local PAD = Keys.PAD
	for _, spot in ipairs(Keys.SCHEMES.pad.prime) do EASIEST[#EASIEST + 1] = spot end
	for _, spot in ipairs(Keys.SCHEMES.pad.prime) do
		local _, layer, button = PAD.Parse(spot)
		EASIEST[#EASIEST + 1] = PAD.Spot(1, layer, button - PAD.FACE + 1)
	end
	for button = 1, PAD.FACE - 1 do EASIEST[#EASIEST + 1] = PAD.Spot(1, 1, button) end
end

local function ByRank(a, b)
	if a.rank ~= b.rank then return a.rank < b.rank end
	return a.at < b.at
end

-- Brings page 2's `near` jobs to page 1 (Keys.Pages). They get its free spots. When those run out, page 1's `far` jobs
-- trade places with them. A spot counts as taken even if you haven't learned its ability yet, so nothing moves later
-- when you learn it.
-- near, far: lists of { job = a job in `out`, at = its place there, rank }.
local function Nearer(out, near, far)
	table.sort(near, ByRank)
	table.sort(far, ByRank)
	local used, free, open = {}, {}, 0
	for _, job in ipairs(out) do
		if job.key then used[job.key] = true end
	end
	for _, spot in ipairs(EASIEST) do
		if not used[spot] then free[spot], open = true, open + 1 end
	end
	local needs = 0
	for _, entry in ipairs(near) do
		if entry.rank < HOT.also then needs = needs + 1 end
	end
	local leaving = {}
	for i = 1, math.min(#far, needs - open) do
		leaving[i] = far[i].job
		free[far[i].job.key] = true
	end
	local n = 0
	for i, entry in ipairs(near) do
		repeat n = n + 1 until not EASIEST[n] or free[EASIEST[n]]
		if not EASIEST[n] then break end
		-- The job that leaves page 1 gets the page 2 spot this one had.
		if leaving[i] then leaving[i].key = entry.job.key end
		entry.job.key = EASIEST[n]
	end
end

-- The jobs for a build, your race and the way you move, each with its real key. A job that differs from the class's
-- list is a copy. The result is cached and shared, so don't change it.
-- A job can end up with no key, if it only names one that you move with.
-- out.spot is true if there are jobs that Spots.lua still has to find a key for.
local function Base(jobs, build, scheme)
	scheme = scheme or Keys.Scheme()
	local race = Race()
	local mine = laidOut[jobs]
	if not mine then
		mine = {}
		laidOut[jobs] = mine
	end
	local id = tostring(build) .. "|" .. scheme .. "|" .. tostring(race)
	local cached = mine[id]
	if cached then
		-- A class addon changes a `live` job's lines in its list (the hunter's pet key), so the copies are updated here.
		for _, pair in ipairs(cached.live or EMPTY) do
			for i, line in ipairs(pair.from) do pair.job[i] = line end
		end
		return cached
	end
	local out = {}
	mine[id] = out
	local near, far   -- for Nearer
	for _, job in ipairs(jobs) do
		local own = job   -- the build's version. nil or false: no job here.
		if build and job.by and job.by[build] ~= nil then own = job.by[build] end
		if job.builds and not (build and job.builds[build]) then own = nil end
		local yours = own and own.race and own.race[race]
		local does = yours or own
		-- A job with only a race table does nothing for the other races.
		if own and (yours or not own.race or #own > 0 or own.supply) then
			-- The build's version of a field, or else the job's. false counts as nil here, but not in Raw.
			local function Own(field)
				local value
				if own ~= job then value = own[field] end
				if value == nil then value = job[field] end
				return value or nil
			end
			local asdf = Own("asdf")
			local key = scheme == "asdf" and asdf or Own("key")
			if scheme == "asdf" and not asdf and Keys.SCHEMES.asdf.move[key] then key = nil end
			local early, closer, further = nil, nil, nil   -- the last two: its `near` and `far`
			if scheme == "asdf" then early = Own("asdfEarly") else early = Own("early") end
			if scheme == "pad" then
				local function Raw(field)
					local value
					if own ~= job then value = own[field] end
					if value == nil then value = job[field] end
					return value
				end
				local pad = Raw("pad")
				if pad == nil then
					local from = Own("key")
					pad = from and Keys.PadOf(from) or Keys.PadOf(asdf, "asdf")
				end
				key = Keys.IsPad(pad) and pad or nil
				local page = key and Keys.PAD.Parse(key)
				closer, further = page == 2 and Raw("near"), page == 1 and Raw("far")
				local padEarly = Raw("padEarly")
				if padEarly == nil then padEarly = early and Keys.PadOf(early) end
				early = Keys.IsPad(padEarly) and padEarly or nil
			end
			if does ~= job or key ~= job.key or early ~= job.early then
				local copy = {}
				for field, value in pairs(does) do copy[field] = value end
				copy.key, copy.spare, copy.asdf = key, key == job.key and job.spare or nil, asdf
				copy.early, copy.asdfEarly, copy.stay = early, Own("asdfEarly"), copy.stay or job.stay
				copy.by, copy.race = nil, nil
				if copy.live then
					out.live = out.live or {}
					table.insert(out.live, { job = copy, from = does })
				end
				out[#out + 1] = copy
			else
				out[#out + 1] = job
			end
			-- A job on the gamepad is always a copy here, so Nearer can change its key.
			if closer then
				near = near or {}
				near[#near + 1] = { job = out[#out], at = #out, rank = closer }
			elseif further then
				far = far or {}
				far[#far + 1] = { job = out[#out], at = #out, rank = further }
			end
			if does.spot then out.spot = true end
		end
	end
	if near then Nearer(out, near, far or EMPTY) end
	return out
end

-- For the files after this one.
ns.Action, ns.Base, ns.Empty, ns.Holds = Action, Base, Empty, Holds
ns.Housed, ns.Mend, ns.OnPad, ns.Same = Housed, Mend, OnPad, Same
ns.JobButton, ns.Keep, ns.KeyAt, ns.Moved = JobButton, Keep, KeyAt, Moved
ns.Press, ns.Pressable, ns.Put, ns.Restore = Press, Pressable, Put, Restore
ns.Seat, ns.Standing, ns.KeyOf = Seat, Standing, KeyOf
