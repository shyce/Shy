-- Changing your key bindings to match the class layout, and putting them back.
--
-- The "board" is the full set of bindings the layout wants. Keys.Mode() is your choice: "shy" binds the board, "own"
-- leaves your bindings alone. Every binding we change is saved first, so Hot.Back can undo all of it. A key you bind
-- to something else afterwards is yours, and we don't touch it again.
--
-- What a key did before moves to its "home": Ctrl + that key if it's free, else Alt + it. The letter stays the same,
-- so it's easy to find.
--
-- ShyKeysDB.hotkeys, shared by the whole account and kept through a settings reset:
--   mode               "shy", "own" or nil for not picked
--   sets[id]           what we changed, for each set of bindings. id is "account", or the GUID of a character with its
--                      own bindings.
--     was[key]           what the key did before, "" for nothing
--     set[key]           what we bound it to, "" for nothing
--     homes[key]         the home of what the key did
--     on                 true while the board is bound
--     homed              the version of the one-time fixes it has (HOT.fixed)
--     at                 when the board was first bound
--   keep[key]          true: you keep this key. false: a turn key you told to strafe.
--   standIn[kept key]  the key its ability goes on instead
--   homeAt[binding]    the home you picked for a binding
--   over[key]          what a key did when you agreed to replace it
--   took[key]          true: you want us to use this key again. Only until you save.
--   held[id]           every binding when last saved (see Hot.Unturn)

local ADDON, ns = ...

local Shy = Shy
local Keys = Shy.Keys
local DB = ns.DB
local Button, EMPTY, GRID, HOT = ns.Button, ns.EMPTY, ns.GRID, ns.HOT
local Scheme, Shape = ns.Scheme, ns.Shape
local Laid, ROW = ns.Laid, ns.ROW
local watched = ns.watched

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local Hot = {}
Keys.Hotkeys = Hot
Hot.ButtonOf = Button        -- Button(key) returns the binding for the key's action button in the layout
HOT.fixed = 2                -- one-time fixes for bindings from older versions. 1: gives every old action a home.
                             -- 2: makes the turn keys strafe if no other key does.
HOT.lines, HOT.least = 4, 6  -- most lines and fewest buttons a bar can have in Edit Mode
HOT.rowed = 6                -- number keys that must fit an older bar shape before Rowed believes it

-- order: every key of the board, plain ones first, then with Shift.
-- boards, orders: what Keys.Board already worked out. These tables are shared, so never change them.
HOT.order, HOT.boards, HOT.orders = {}, {}, {}
for _, shift in ipairs({ "", "SHIFT-" }) do
	for _, row in ipairs(HOT.rows) do
		for key in row:gmatch(".") do HOT.order[#HOT.order + 1] = shift .. key end
	end
	for _, key in ipairs(HOT.mouse) do HOT.order[#HOT.order + 1] = shift .. key end
end

-- Returns each stance bar spell's position by name. Nil when the game hides them in combat. Then keep using the last
-- known positions.
local function Stances()
	local at = {}
	for i = 1, GetNumShapeshiftForms() do
		local _, _, _, id = GetShapeshiftFormInfo(i)
		if id ~= nil and issecretvalue(id) then return nil end
		local name = id and C_Spell.GetSpellName(id)
		if name then at[name] = at[name] or i end
	end
	HOT.stances = at
	return at
end
Keys.Stances = Stances

-- Returns the keep table, or nil if it's empty.
local function Keeping()
	local book = DB() and DB().hotkeys
	local keep = book and book.keep
	return keep and next(keep) ~= nil and keep or nil
end

-- Returns "a, b and c", or "a, b and 3 more" if there are more than `most`.
local function Several(names, most)
	local shown = {}
	for i = 1, math.min(most, #names) do shown[i] = names[i] end
	local more = #names - #shown
	if more > 0 then return table.concat(shown, ", ") .. (" and %d more"):format(more) end
	if #shown < 2 then return shown[1] or "" end
	return table.concat(shown, ", ", 1, #shown - 1) .. " and " .. shown[#shown]
end

-- Returns a binding's name for the player. "SPELL Fireball", "MACRO x" and "CLICK button:x" are bindings too, and the
-- game has no name for those.
local function BindingCalled(command)
	local kind, name = command:match("^(%u+) (.+)$")
	if kind == "MACRO" then return "Macro " .. name end
	if kind == "CLICK" then return (name:gsub(":.*$", "")) end
	if kind then return name end
	return GetBindingName(command)
end
Keys.BindingCalled = BindingCalled

-- True for bindings you'd miss most: the common ones in HOT.musts, and your own spells, items and macros.
local function Must(command)
	return HOT.musts[command] == true or command:find("^%u+ ") ~= nil
end

-- True if you'd still have a key to strafe with once the board is bound. The arrow keys (HOT.away) don't count,
-- because they're too far from the other keys.
local function Strafes(command, way, keep)
	for _, key in ipairs({ GetBindingKey(command) }) do
		if not way.move[key] and not HOT.away[key] and (not GRID[key] or (keep and keep[key])) then return true end
	end
	return false
end

-- Returns the stand-in keys that can still be used, by kept key, or nil for none. A key that does something else now
-- is left out. The second result is the same as text, for the cache in Keys.Board.
local function StandIns(way, keep)
	local book = keep and DB() and DB().hotkeys
	local picked = book and book.standIn
	if not picked or not next(picked) then return nil, "" end
	local out, said, over = {}, {}, book.over or EMPTY
	for key, at in pairs(picked) do
		local button = keep[key] and GRID[key] and not way.move[key] and Button(key)
		local now = button and not GRID[at] and not way.move[at] and GetBindingAction(at)
		if now == "" or (now and (now == button or over[at] == now)) then
			out[key] = at
			said[#said + 1] = key .. ">" .. at
		end
	end
	table.sort(said)
	return #said > 0 and out or nil, table.concat(said, " ")
end
Hot.StandIns = StandIns

---------------------------------------------------------------------------
-- The board
---------------------------------------------------------------------------

-- Returns the bindings the layout wants, by key, and the keys in order. whole: also include the keys you keep.
-- The side keys (A and D in WASD) are special. If they turn you now, they only become strafe keys if you'd have no
-- other key to strafe with, or if you told them to.
function Keys.Board(opts, scheme, whole)
	scheme = scheme or Keys.Scheme()
	local way = Keys.SCHEMES[scheme]
	local keeping = Keeping()
	local sides = {}
	for i, side in ipairs({ way.left, way.right }) do
		local strafe = i == 1 and "STRAFELEFT" or "STRAFERIGHT"
		local now = GetBindingAction(side)
		local told = keeping and keeping[side]
		sides[i] = (HOT.sides[now] and (now == strafe or told == true or (told ~= false and Strafes(strafe, way, keeping))))
			and now or strafe
	end
	local left, right = sides[1], sides[2]
	-- Leave out the keys you keep. You can't keep a key you move with.
	local keep, kept = not whole and keeping, ""
	if keep then
		local list = {}
		for key, on in pairs(keep) do
			if on and GRID[key] and not way.move[key] then list[#list + 1] = key end
		end
		table.sort(list)
		kept = table.concat(list, " ")
	end
	local ins, said = StandIns(way, keep)
	local id = scheme .. "|" .. left .. "|" .. right .. "|" .. Shape(HOT.plain).id .. "|" .. Shape(HOT.bar).id .. "|" .. kept .. "|" .. said
	local want = HOT.boards[id]
	if not want then
		want = {}
		for key in pairs(GRID) do
			if not way.move[key] and not (keep and keep[key]) then want[key] = Button(key) end
		end
		want[way.forward], want[way.back], want[way.left], want[way.right] = "MOVEFORWARD", "MOVEBACKWARD", left, right
		local order = HOT.order
		if ins then
			order = {}
			for i, key in ipairs(HOT.order) do order[i] = key end
			for _, key in ipairs(HOT.order) do
				if ins[key] then
					want[ins[key]] = Button(key)
					order[#order + 1] = ins[key]
				end
			end
		end
		HOT.boards[id], HOT.orders[id] = want, order
	end
	return want, HOT.orders[id]
end

-- True if both side bars are on.
local function Flyouts()
	return Keys.FlyoutOn(HOT.plain) and Keys.FlyoutOn(HOT.bar)
end

---------------------------------------------------------------------------
-- What's saved
---------------------------------------------------------------------------

-- Returns ShyKeysDB.hotkeys, or an empty stand-in before the saved settings have loaded.
local function HotBook()
	local db = DB()
	if not db then return { sets = {} } end
	db.hotkeys = db.hotkeys or {}
	db.hotkeys.sets, db.hotkeys.off = db.hotkeys.sets or {}, nil
	return db.hotkeys
end

-- True if none of the keys we bound still have our binding. You reset your key bindings, so forget what we saved.
-- Putting it back would overwrite what you have now.
local function Lapsed(state)
	if not (state and state.on and next(state.set)) then return false end
	-- While you log in, the game uses its default bindings until yours load. That isn't a reset.
	if GetCurrentBindingSet() == Enum.BindingSet.Default then return false end
	for key, ours in pairs(state.set) do
		if GetBindingAction(key) == ours then return false end
	end
	return true
end

-- Returns sets[id] for the bindings in use, and the id. Nil if we changed nothing there, unless make is true.
local function HotState(make)
	local book = HotBook()
	local id = GetCurrentBindingSet() == Enum.BindingSet.Character and UnitGUID("player") or "account"
	local state = book.sets[id]
	if Lapsed(state) then
		book.sets[id], state = nil, nil
		Keys.gen = (Keys.gen or 0) + 1
	end
	if not state and make then
		state = { was = {}, set = {} }
		book.sets[id] = state
	end
	return state, id
end

-- True if the board is bound.
function Hot.On()
	local state = HotState()
	return state ~= nil and state.on == true
end

-- Once per character, the game itself swaps the turn and strafe keys at login (A and D strafe, Q and E turn). That
-- would replace the abilities on Q and E. So every time bindings are saved we copy them (Hot.Hold), and if the game
-- makes that swap, Hot.Unturn puts the swapped keys back.
local function Held()
	local held = {}
	for _, key in ipairs(HOT.order) do held[key] = GetBindingAction(key) end
	for command in pairs(HOT.sides) do
		for _, key in ipairs({ GetBindingKey(command) }) do held[key] = command end
	end
	return held
end
function Hot.Hold()
	if GetCurrentBindingSet() == Enum.BindingSet.Default then return end   -- yours haven't loaded yet
	local book = HotBook()
	local _, id = HotState()
	book.held = book.held or {}
	book.held[id] = Held()
end

-- Returns how many keys it put back, or nil and "combat". It then runs again after combat.
function Hot.Unturn()
	if ns.T.asleep then return 0 end
	if InCombatLockdown() then
		HOT.unturn = true
		return nil, "combat"
	end
	HOT.unturn = nil
	local state, id = HotState()
	local held = HotBook().held
	held = held and held[id]
	if not (state and state.on and held) then return 0 end
	local put = 0
	for key, was in pairs(held) do
		local now = GetBindingAction(key)
		if now ~= was and (HOT.sides[now] or HOT.sides[was]) and SetBinding(key, was ~= "" and was or nil) then put = put + 1 end
	end
	if put > 0 then
		SaveBindings(GetCurrentBindingSet())
		Keys.gen = Keys.gen + 1
		Shy.core:Print("the game moved your turn and strafe keys. They're back as you had them.")
	end
	return put
end
hooksecurefunc("SaveBindings", function() Hot.Hold() end)
do
	local game = CreateFrame("Frame")
	game:RegisterEvent("NOTIFY_TURN_STRAFE_CHANGE")
	game:RegisterEvent("PLAYER_LOGOUT")
	game:RegisterEvent("PLAYER_REGEN_ENABLED")
	game:SetScript("OnEvent", function(_, event)
		if event == "NOTIFY_TURN_STRAFE_CHANGE" then
			C_Timer.After(0, Hot.Unturn)   -- once the game is done
		elseif event == "PLAYER_LOGOUT" then
			Hot.Hold()
		elseif HOT.unturn then
			Hot.Unturn()
		end
	end)
end

function Hot.State()
	return (HotState())
end

-- Returns how many of your keys we changed, without the homes, and when.
function Hot.Kept()
	local state = HotState()
	local homed = {}
	for _, home in pairs(state and state.homes or EMPTY) do homed[home] = true end
	local n = 0
	for key in pairs(state and state.set or EMPTY) do
		if not homed[key] then n = n + 1 end
	end
	return n, state and state.at
end

-- Binds a key ("" unbinds it) and saves what it did before, but only the first time. If it's now back to what it did
-- before, nothing is saved for it any more. Returns true if the binding changed.
local function HotSet(state, key, command)
	local now = GetBindingAction(key)
	if now == command then return false end
	if not SetBinding(key, command ~= "" and command or nil) then return false end
	local was = state.was[key]
	if was == nil then was = now end
	if was == command then
		state.was[key], state.set[key] = nil, nil
	else
		state.was[key], state.set[key] = was, command
	end
	return true
end

-- True if you picked "Changes" for a key you had bound to something else, and haven't saved yet.
local function Took(key)
	local book = DB() and DB().hotkeys
	return book ~= nil and book.took ~= nil and book.took[key] == true
end

-- True if we bound this key and you've bound it to something else since. It's yours then, unless you want it changed
-- again (Took).
local function TheirKey(state, key)
	return state ~= nil and state.on == true and state.set[key] ~= nil and GetBindingAction(key) ~= state.set[key]
		and not Took(key)
end

-- True if a binding presses an action bar button.
local function Pictured(command)
	return command:find("^ACTIONBUTTON%d") ~= nil or command:find("^MULTIACTIONBAR%dBUTTON%d") ~= nil
end

-- True if a binding changes the main bar's page. The layout needs the bar to stay on its page, so these get no home.
function Hot.Paging(command)
	return command:find("ACTIONPAGE") ~= nil
end

-- Returns the home for what a key did, or nil. The key you picked comes first, then Ctrl + the key, then Alt + it.
-- A home must be free, or already do the same thing. Movement only gets a home if you picked one. Action bar buttons
-- and page keys never do.
-- taken: pass the same table while finding homes for several keys, so no two get the same one.
function Hot.HomeOf(key, command, taken)
	if command == "" or Pictured(command) or Hot.Paging(command) then return nil end
	if taken and taken[command] then return nil end
	local book = DB() and DB().hotkeys
	local picked = book and book.homeAt and book.homeAt[command]
	if HOT.moving[command] and not picked then return nil end
	local over = book and book.over
	local free = not HOT.moving[command]
	for _, home in ipairs({ picked or false, free and HOT.home .. key, free and HOT.homeElse .. key }) do
		local now = home and not (taken and taken[home]) and not Keys.Moving(home) and GetBindingAction(home)
		-- A key you picked can be in use, if it still does what you agreed to replace.
		if now == "" or now == command or (now and home == picked and over and over[home] == now) then
			if taken then taken[home], taken[command] = true, true end
			return home
		end
	end
end

---------------------------------------------------------------------------
-- Checking a key you pick
---------------------------------------------------------------------------

-- Returns the saved table with all the pick tables in it.
function Hot.Choices()
	local book = HotBook()
	book.homeAt, book.standIn, book.over = book.homeAt or {}, book.standIn or {}, book.over or {}
	book.took = book.took or {}
	return book
end

-- True if you've bound this key to something else since we bound it.
function Hot.Mine(key)
	return TheirKey(HotState(), key)
end

-- Checks a key you picked for `does`, a binding that needs a home. If it's for an ability instead, kept is the key
-- you keep and does is that key's button in the layout.
-- Returns true, or false and the reason. If you can still have the key, the third result is the question to ask, for
-- Hot.TakeOver: { text, yes }, plus what gives way:
--   homeAt    a binding you already picked it for
--   standIn   a kept key you already picked it for
--   over      what the key does now
function Hot.Free(key, does, kept)
	if not key or key == "" then return false, "" end
	local said = Keys.Key(key)
	if key == "BUTTON1" or key == "BUTTON2" then return false, "Your left and right mouse buttons stay as they are." end
	if Keys.Moving(key) then return false, said .. " moves you. Pick another key." end
	if Keys.Board(nil, nil, true)[key] and not Hot.Keeps(key) then
		return false, said .. " is one of your new keys. Try Ctrl + a key instead."
	end
	local book = Hot.Choices()
	local here = kept and ("%s's ability"):format(Keys.Key(kept)) or BindingCalled(does)
	local yes = "Use " .. said
	for command, at in pairs(book.homeAt) do
		if at == key and command ~= does then
			local why = ("%s is picked for %s already."):format(said, BindingCalled(command))
			return false, why, { text = ("%s Use it for %s instead?"):format(why, here), yes = yes, homeAt = command }
		end
	end
	for other, at in pairs(book.standIn) do
		if at == key and other ~= kept then
			local why = ("%s is picked for %s's ability already."):format(said, Keys.Key(other))
			return false, why, { text = ("%s Use it for %s instead?"):format(why, here), yes = yes, standIn = other }
		end
	end
	local now = GetBindingAction(key)
	if now ~= "" and now ~= does and book.over[key] ~= now then
		local name = BindingCalled(now)
		local left = false            -- true if another key does it too
		for _, other in ipairs({ GetBindingKey(now) }) do
			if other ~= key then left = true end
		end
		-- A key that gets an ability joins the board, so what it did gets a home too.
		local home = not left and kept and Hot.HomeOf(key, now)
		local text = ("%s does %s. Use it for %s instead?"):format(said, name, here)
		if left then
			text = ("%s %s stays on its other key."):format(text, name)
		elseif home then
			text = ("%s %s moves to %s."):format(text, name, Keys.Key(home))
		else
			text = ("%s %s is left without a key."):format(text, name)
		end
		return false, ("%s does %s. Pick a key that does nothing yet."):format(said, name),
			{ text = text, yes = yes, over = now }
	end
	return true
end

-- You said yes to Hot.Free's question. This only frees the key, so make the pick again afterwards.
-- Returns true, or false and the reason. defer: only note it (see Hot.Keep).
function Hot.TakeOver(key, ask, defer)
	if InCombatLockdown() then return false, "You can change your keys once the fight is over." end
	if ask.over then
		Hot.Choices().over[key] = ask.over
	elseif ask.standIn then
		return Hot.SetStandIn(ask.standIn, nil, defer)
	elseif ask.homeAt then
		-- Drop the picked home, so it goes back to Ctrl + the key it was on.
		local mine = Keys.Mine()
		for _, entry in ipairs(mine and Hot.Yours(mine.opts) or EMPTY) do
			if entry.from == ask.homeAt then return Hot.SetHome(entry.key, ask.homeAt, nil, defer) end
		end
		Hot.Choices().homeAt[ask.homeAt] = nil
		Keys.gen = Keys.gen + 1
	end
	return true
end

-- Returns "A strafes" or "A and D strafe" for a list of key names.
function Hot.Strafing(names)
	return table.concat(names, " and ") .. (#names == 1 and " strafes" or " strafe")
end

-- Returns a list of homes as text: "Character Info (Ctrl + C) and Open All Bags (Ctrl + B)".
function Hot.Homes(homes)
	local names = {}
	for i, entry in ipairs(homes) do names[i] = ("%s (%s)"):format(BindingCalled(entry.command), Keys.Key(entry.home)) end
	return Several(names, HOT.named)
end

---------------------------------------------------------------------------
-- Binding the board
---------------------------------------------------------------------------

-- Calls fn(key, binding) for every other key that presses one of the board's buttons. Those get unbound, or the game
-- could show the wrong key on the button. Keys you keep are skipped.
local function Others(want, keep, command, fn, ...)
	for i = 1, select("#", ...) do
		local other = select(i, ...)
		if want[other] == nil and not keep[other] then fn(other, command) end
	end
end
local function Strays(want, order, fn)
	local seen, keep = {}, Keeping() or EMPTY
	for _, key in ipairs(order) do
		local command = want[key]
		if command and Pictured(command) and not seen[command] then
			seen[command] = true
			Others(want, keep, command, fn, GetBindingKey(command))
		end
	end
end

-- The number keys go on the side bars, and which button each one gets depends on the bar's shape (its rows and
-- columns). If the shape changes, the keys must follow. Usually `set` tells us a key is ours. But it can be missing,
-- for example if you set up on another PC, because the game copies bindings and not our saved data. Rowed then finds
-- number keys that fit some other shape of the bar and treats them as ours.

-- True if one bar shape matches every key in `off`, and at least `most` keys once the matching ones in `kept` are
-- counted. off and kept: button number by position in the row.
local function Fits(off, kept, most)
	-- Only the usual ways to lay out a bar: a column going down, or rows stacked down or up.
	for way = 1, 3 do
		local across, right, up = way > 1, true, way == 3
		for lines = 1, HOT.lines do
			for shown = HOT.least, NUM_ACTIONBAR_BUTTONS do
				local shape, n = Laid(across, lines, shown, right, up), 0
				for place, button in pairs(off) do
					if shape[place] ~= button then
						n = nil
						break
					end
					n = n + 1
				end
				if n then
					for place, button in pairs(kept) do
						if shape[place] == button then n = n + 1 end
					end
					if n >= most then return true end
				end
			end
		end
	end
	return false
end

-- Returns { [key] = true } for those keys, or nil.
local function Rowed(state, want)
	local out
	for _, bar in ipairs({ HOT.plain, HOT.bar }) do
		-- Keys on the wrong button now. off: nothing saved for them. kept: saved, and still what we bound.
		local off, kept, keys = {}, {}, {}
		for key, row in pairs(ROW) do
			local now = want[key] and row[1] == bar and GetBindingAction(key)
			local button = now and now ~= want[key] and tonumber(now:match("^" .. bar .. "(%d+)$"))
			if button and state.set[key] == nil then
				off[row[2]], keys[#keys + 1] = button, key
			elseif button and state.set[key] == now then
				kept[row[2]] = button
			end
		end
		if #keys > 0 and Fits(off, kept, HOT.rowed) then
			out = out or {}
			for _, key in ipairs(keys) do out[key] = true end
		end
	end
	return out
end

-- Returns what binding the board would change, without doing it. Kept for the frame, because several places ask.
--   changes   { key, from, to } for each key. to is "" if it's unbound. home is set if the key is a home.
--   lose      bindings that would be left without a key
--   freed     keys that get unbound because they press the button of another key
--   homes     { key, home, command } for each old action that moves
--   bar       true if both side bars are on
function Hot.Plan(opts)
	local want, order = Keys.Board(opts)
	local kept = HOT.plan
	if kept and kept.want == want and kept.at == GetTime() and kept.gen == Keys.gen then
		kept.bar = Flyouts()   -- turning a bar on or off doesn't change Keys.gen, so ask again
		return kept
	end
	local plan = { changes = {}, lose = {}, freed = {}, homes = {}, want = want, order = order, at = GetTime(), gen = Keys.gen }
	HOT.plan = plan
	local after = {}             -- after[key] = its new binding, for keys that change
	local state = HotState()
	local taken, homed = {}, {}
	for _, key in ipairs(order) do
		local to = want[key]
		local from = to and GetBindingAction(key)
		if to and from ~= to and not TheirKey(state, key) then
			plan.changes[#plan.changes + 1] = { key = key, from = from, to = to }
			after[key] = to
			local home = Hot.HomeOf(key, from, taken)
			if home then
				plan.homes[#plan.homes + 1] = { key = key, home = home, command = from }
				homed[from] = true
			end
		end
	end
	Strays(want, order, function(key, command)
		plan.changes[#plan.changes + 1] = { key = key, from = command, to = "" }
		plan.freed[#plan.freed + 1] = key
		after[key] = ""
	end)
	for _, entry in ipairs(plan.homes) do
		if GetBindingAction(entry.home) ~= entry.command then
			plan.changes[#plan.changes + 1] = { key = entry.home, from = GetBindingAction(entry.home), to = entry.command, home = entry.key }
			after[entry.home] = entry.command
		end
	end
	-- lose: skip what the board binds, what gets a home or still has another key, and action bar buttons.
	local held, asked = {}, {}
	for _, command in pairs(want) do held[command] = true end
	for _, change in ipairs(plan.changes) do
		local from = change.from
		if from ~= "" and not held[from] and not homed[from] and not asked[from] and not Pictured(from) then
			asked[from] = true
			local left = false
			for _, key in ipairs({ GetBindingKey(from) }) do
				if after[key] == nil then left = true end
			end
			if not left then plan.lose[#plan.lose + 1] = from end
		end
	end
	plan.bar = Flyouts()
	return plan
end

-- Binds the board. quiet: only updates keys we already bound, like the stance keys when you log in on another class.
-- Returns counts (bound, cleared, kept, freed), or nil and "combat".
-- Keys.forced (set by Keys.Run) also takes the keys you keep and the ones you've changed since.
function Hot.Take(opts, quiet)
	if InCombatLockdown() then return nil, "combat" end
	local result = { bound = 0, cleared = 0, kept = 0, freed = 0 }
	local state = HotState(not quiet)
	if not state or (quiet and not state.on) then return result end
	local forced = Keys.forced and not quiet
	if forced then
		local book = HotBook()
		for _ in pairs(book.keep or EMPTY) do result.freed = result.freed + 1 end
		book.keep = nil
		if book.standIn then wipe(book.standIn) end
	end
	local want, order = Keys.Board(opts)
	local homes, taken, strafe = {}, {}, {}
	-- True if the bindings come from an older version and need the one-time fixes. See HOT.fixed.
	local fixing = state.on == true and (tonumber(state.homed) or (state.homed and 1) or 0) < HOT.fixed
	local way = Scheme()
	local book = HotBook()
	local picked = {}            -- picked[stand-in key] = the key you keep
	for kept, at in pairs(book.standIn or EMPTY) do picked[at] = kept end
	local rowed = quiet and Rowed(state, want) or EMPTY
	for _, key in ipairs(order) do
		local command = want[key]
		if command and forced and TheirKey(state, key) then
			-- Forget the old save, so HotSet saves what you have on the key now.
			state.was[key], state.set[key] = nil, nil
			result.freed = result.freed + 1
		end
		if command and not quiet and TheirKey(state, key) then
			if picked[key] then
				-- It was a stand-in, and you use it for something else now. Drop that pick.
				book.standIn[picked[key]], state.was[key], state.set[key] = nil, nil, nil
				if book.over then book.over[key] = nil end
			else
				-- You bound it to something else, so from now on it's a key you keep.
				book.keep = book.keep or {}
				book.keep[key], state.was[key], state.set[key] = true, nil, nil
			end
			result.kept = result.kept + 1
		else
			-- When quiet, only touch a key that still has our binding, a turn key that needs the fix, or a number key
			-- that Rowed found.
			local side = fixing and (key == way.left or key == way.right) and HOT.sides[GetBindingAction(key)]
			local ours = not quiet or side or rowed[key] or (state.set[key] ~= nil and GetBindingAction(key) == state.set[key])
			local now = GetBindingAction(key)
			if command and ours and HotSet(state, key, command) then
				result.bound = result.bound + 1
				local home = not quiet and Hot.HomeOf(key, now, taken)
				if home then homes[#homes + 1] = { key = key, home = home, command = now } end
				-- Tell the player about a turn key that strafes now, unless turning got a home.
				if HOT.steer[command] and HOT.steer[command] == now and not home then
					strafe[#strafe + 1] = Keys.Key(key)
				end
			end
		end
	end
	if fixing then
		for _, key in ipairs(order) do
			local was = state.was[key]
			if state.set[key] ~= nil and GetBindingAction(key) == state.set[key] and was and was ~= "" then
				local home = Hot.HomeOf(key, was, taken)
				if home then homes[#homes + 1] = { key = key, home = home, command = was } end
			end
		end
	end
	if not quiet then
		-- Keys you now keep are off the board, so get it again. If the board was already bound, a key we didn't bind is
		-- one you added yourself, so it stays.
		if result.kept > 0 then want, order = Keys.Board(opts) end
		local before = state.on == true
		Strays(want, order, function(key)
			if before and state.set[key] == nil and not forced then return end
			if HotSet(state, key, "") then result.cleared = result.cleared + 1 end
		end)
		state.on, state.at = true, state.at or time()
		-- A side key that keeps turning isn't on the board. Bind the key picked to strafe with instead, unless the key
		-- that strafed before already gave it above.
		for _, key in ipairs({ way.left, way.right }) do
			local side = key == way.left and "STRAFELEFT" or "STRAFERIGHT"
			local at = book.homeAt and book.homeAt[side]
			if at and Hot.Keeps(key) and GetBindingAction(key) == HOT.steer[side] and GetBindingAction(at) ~= side then
				local home = Hot.HomeOf(key, side, taken)
				if home then homes[#homes + 1] = { key = key, home = home, command = side } end
			end
		end
	end
	-- Bind the homes.
	local made, homed = {}, 0
	if state.on then
		state.homes, state.homed = state.homes or {}, HOT.fixed
		for _, entry in ipairs(homes) do
			local there = GetBindingAction(entry.home) == entry.command
			if there or HotSet(state, entry.home, entry.command) then
				state.homes[entry.key] = entry.home
				made[#made + 1] = entry
				if not there then homed = homed + 1 end
			end
		end
		if #made > 0 then
			Shy.core:Print(("you haven't lost anything. On new keys now: %s. /shy keys lists every key that changed."):format(Hot.Homes(made)))
		end
		if #strafe > 0 then
			Shy.core:Print(("%s now, since the keys you strafed with hold abilities. Hold the right mouse button to turn, or change it back in /shy keys."):format(Hot.Strafing(strafe)))
		end
	end
	result.homes = made
	if result.bound + result.cleared + homed > 0 then SaveBindings(GetCurrentBindingSet()) end
	Keys.gen = Keys.gen + 1
	return result
end

-- Puts back every key we changed, unless you've bound it to something else since. Returns counts: put (back), kept
-- (yours now) and lost (the game refused). Or nil and "combat".
function Hot.Back()
	if InCombatLockdown() then return nil, "combat" end
	local result = { put = 0, kept = 0, lost = 0 }
	local state, id = HotState()
	if not state then return result end
	local left = { was = {}, set = {} }   -- the keys that failed stay saved, to try again later
	for key, ours in pairs(state.set) do
		local was = state.was[key] or ""
		if GetBindingAction(key) ~= ours then
			result.kept = result.kept + 1
		elseif SetBinding(key, was ~= "" and was or nil) then
			result.put = result.put + 1
		else
			result.lost = result.lost + 1
			left.was[key], left.set[key] = was, ours
		end
	end
	HotBook().sets[id] = result.lost > 0 and left or nil
	if result.put > 0 then SaveBindings(GetCurrentBindingSet()) end
	Keys.gen = Keys.gen + 1
	return result
end

---------------------------------------------------------------------------
-- Your picks for each key
---------------------------------------------------------------------------

function Hot.Keeps(key)
	local keep = Keeping()
	return keep ~= nil and keep[key] == true
end

-- Keeps a key as you have it (on), or gives it to the board. If the board is bound, this takes effect at once and
-- your keys are laid out again. Returns false in combat.
-- defer: only note the pick and bind nothing. Hot.Settle does it later.
function Hot.Keep(key, on, defer)
	local way = Scheme()
	if on then
		on = true
	elseif key == way.left or key == way.right then
		on = false   -- tells Keys.Board to make it strafe, even if another key strafes too
	else
		on = nil
	end
	local had = HotBook().keep
	local state = HotState()
	-- drifted: you bound the key to something else after we did. The list shows it as kept, but it isn't in `keep`, so
	-- don't return early when you want it changed again.
	local drifted = not on and TheirKey(state, key)
	if (had and had[key]) == on and not drifted then return true end
	local set = not defer and state ~= nil and state.on == true and Keys.Mode() == "shy"
	if set and InCombatLockdown() then return false end
	local book = Hot.Choices()
	book.keep = book.keep or {}
	book.keep[key] = on
	-- For the same reason, that pick is also kept in book.took until you save.
	book.took[key] = (drifted and defer) and true or nil
	if not on then book.standIn[key] = nil end
	local mine = watched[1]
	local laid = set and mine ~= nil and Keys.Has(mine.addon)
	if laid then Keys.Revert(mine.addon, "keys") end   -- "keys": leave the gamepad alone
	if not on and TheirKey(state, key) then
		state.was[key], state.set[key] = nil, nil   -- so what you have on it now is saved instead
	end
	if set and on and state.set[key] ~= nil and GetBindingAction(key) == state.set[key] then
		local was = state.was[key] or ""
		if SetBinding(key, was ~= "" and was or nil) then
			state.was[key], state.set[key] = nil, nil
			-- The old action is back on its key, so clear its home.
			local home = state.homes and state.homes[key]
			if home then
				state.homes[key] = nil
				if state.set[home] ~= nil and GetBindingAction(home) == state.set[home] then
					local before = state.was[home] or ""
					if SetBinding(home, before ~= "" and before or nil) then state.was[home], state.set[home] = nil, nil end
				end
			end
			SaveBindings(GetCurrentBindingSet())
		end
	elseif set and not on then
		Hot.Take(mine and mine.opts)
	end
	Keys.gen = Keys.gen + 1
	if laid then
		local result = ns.Relay(mine.addon, mine.jobs, mine.opts)
		if result then mine.waiting = result.waiting end
	end
	Shy:Fire("SHY_KEYS_MODE", Keys.Mode())
	return true
end

-- Puts one key back, if it still has our binding. Returns true if it did.
local function HotUnset(state, key)
	if not (state and state.set[key] ~= nil and GetBindingAction(key) == state.set[key]) then return false end
	local was = state.was[key] or ""
	if not SetBinding(key, was ~= "" and was or nil) then return false end
	state.was[key], state.set[key] = nil, nil
	return true
end

-- Picks a home (at) for command, which `key` did before. Nil goes back to the suggested one. Bound at once if the
-- board is bound, unless defer is true.
-- Returns true, or the same as Hot.Free if the key can't be used.
function Hot.SetHome(key, command, at, defer)
	-- Picking the suggested key is the same as no pick, as long as it's free.
	if at == HOT.home .. key and not HOT.moving[command] then
		local now = GetBindingAction(at)
		if now == "" or now == command then at = nil end
	end
	if at then
		local free, why, ask = Hot.Free(at, command)
		if not free then return false, why, ask end
	end
	local state = HotState()
	local set = not defer and state ~= nil and state.on == true and Keys.Mode() == "shy"
	if set and InCombatLockdown() then return false, "You can change your keys once the fight is over." end
	local book = Hot.Choices()
	local was = book.homeAt[command]
	if was and was ~= at then book.over[was] = nil end   -- ask again if you pick it another time
	book.homeAt[command] = at
	if set then
		state.homes = state.homes or {}
		local old = state.homes[key]
		if old then HotUnset(state, old) end
		state.homes[key] = nil
		local home = Hot.HomeOf(key, command, {})
		if home and (GetBindingAction(home) == command or HotSet(state, home, command)) then state.homes[key] = home end
		SaveBindings(GetCurrentBindingSet())
	end
	Keys.gen = Keys.gen + 1
	Shy:Fire("SHY_KEYS_MODE", Keys.Mode())
	return true
end

-- Picks a stand-in (at) for the ability of a key you keep. Nil leaves the ability off. Works like Hot.SetHome.
function Hot.SetStandIn(key, at, defer)
	local button = Hot.ButtonOf(key)
	if not button then return false, "" end
	if at then
		local free, why, ask = Hot.Free(at, button, key)
		if not free then return false, why, ask end
	end
	local state = HotState()
	local set = not defer and state ~= nil and state.on == true and Keys.Mode() == "shy"
	if set and InCombatLockdown() then return false, "You can change your keys once the fight is over." end
	-- Only a key you keep can have a stand-in.
	if not Hot.Keeps(key) and not Hot.Keep(key, true, defer) then return false, "You can change your keys once the fight is over." end
	local book = Hot.Choices()
	local mine = watched[1]
	local laid = set and mine ~= nil and Keys.Has(mine.addon)
	if laid then Keys.Revert(mine.addon, "keys") end
	local old = book.standIn[key]
	if old and old ~= at then book.over[old] = nil end
	book.standIn[key] = at
	if set and old and old ~= at and HotUnset(state, old) then SaveBindings(GetCurrentBindingSet()) end
	Keys.gen = Keys.gen + 1
	if set then Hot.Take(mine and mine.opts) end
	if laid then
		local result = ns.Relay(mine.addon, mine.jobs, mine.opts)
		if result then mine.waiting = result.waiting end
	end
	Shy:Fire("SHY_KEYS_MODE", Keys.Mode())
	return true
end

---------------------------------------------------------------------------
-- The list of your keys that change
---------------------------------------------------------------------------

-- Returns an entry for each key that changes, or would. Keys that did nothing or pressed an action bar button aren't
-- listed. The ones you'd miss most come first, page keys last.
--   key, from, to   the key, what it did before, and what the board binds it to
--   kept            you keep it as it is
--   move            you move with it, so it can't be kept
--   must            you'd miss it most
--   also            another key that still does `from`
--   home            where `from` goes or went
--   standIn         for a kept key: where its ability goes
--   paging          it changed the main bar's page
--   pending         you picked this but haven't saved yet
--   at              its place on the keyboard, for sorting
--   steer           a side key that turned you. side is the strafe binding it gets, strafeAt the key you strafe with
--                   while it keeps turning, and strafeFrom the key that strafed before.
function Hot.Yours(opts)
	local whole, order = Keys.Board(opts, nil, true)
	local way = Scheme()
	local keep, state, move = Keeping() or EMPTY, HotState(), way.move
	local on = state ~= nil and state.on == true
	local homes, taken = state and state.homes or EMPTY, {}
	local book = DB() and DB().hotkeys
	-- The only movement keys you can keep are the two side keys.
	local function Side(key) return (key == way.left and "STRAFELEFT") or (key == way.right and "STRAFERIGHT") or nil end
	local function Kept(key) return keep[key] == true and (not move[key] or Side(key) ~= nil) end
	-- True if the board still has to change this key.
	local function Changes(key)
		local to = whole[key]
		return not on and to ~= nil and GetBindingAction(key) ~= to and not Kept(key)
	end
	local out = {}
	for i, key in ipairs(order) do
		local to, now = whole[key], GetBindingAction(key)
		local from, kept
		local pending
		local took = Took(key) and not Kept(key)
		if on and state.set[key] ~= nil and now == state.set[key] then
			from = state.was[key] or ""
			if Kept(key) then kept, pending = true, true end
		elseif took then
			from, pending = now, true
		elseif Kept(key) or TheirKey(state, key) then
			from, kept = now, true
		elseif Side(key) and to == now and now == HOT.steer[Side(key)] then
			-- The board leaves this key turning, because you strafe with another key. List it as kept, so you can
			-- still make it strafe.
			from, kept = now, true
		elseif not on and now ~= to then
			from = now
		end
		local side = Side(key)
		local steer = side ~= nil and from ~= nil and from == HOT.steer[side]
		if steer and kept then to = side end
		if from and from ~= to and from ~= "" and not Pictured(from) then
			local also
			for _, other in ipairs({ GetBindingKey(from) }) do
				-- The home of `key` doesn't count.
				if other ~= key and other ~= homes[key] and not Changes(other) then
					also = other
					break
				end
			end
			-- Or the board binds it to another key, like strafe from Q to A.
			for _, other in ipairs(order) do
				if not also and other ~= key and whole[other] == from and not Kept(other) then also = other end
			end
			local home
			if took then
				home = Hot.HomeOf(key, from, taken)
			elseif on and not kept then
				home = homes[key]
				if home and GetBindingAction(home) ~= from then home = nil end
				-- You picked another home but haven't saved yet. Show that one.
				local picked = book and book.homeAt and book.homeAt[from]
				if picked and picked ~= home and (GetBindingAction(picked) == "" or GetBindingAction(picked) == from) then
					home, pending = picked, true
				end
			elseif not kept then
				home = Hot.HomeOf(key, from, taken)
			end
			local ins = kept and StandIns(way, keep)
			local strafeAt
			if steer and kept then
				strafeAt = book and book.homeAt and book.homeAt[side]
				for _, other in ipairs({ GetBindingKey(side) }) do
					if not strafeAt and other ~= key and not move[other] and not Changes(other) then strafeAt = other end
				end
			end
			out[#out + 1] = { key = key, from = from, to = to, kept = kept == true, move = move[key] == true,
				must = Must(from), also = also, home = home, standIn = ins and ins[key] or nil,
				paging = Hot.Paging(from), pending = pending, at = i,
				steer = steer or nil, side = steer and side or nil, strafeAt = strafeAt }
		end
	end
	-- strafeFrom needs the whole list.
	for _, entry in ipairs(out) do
		if entry.steer then
			for _, other in ipairs(out) do
				if other.from == entry.side and not other.move then entry.strafeFrom = other.key end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.paging ~= b.paging then return b.paging end
		if a.must ~= b.must then return a.must end
		return a.at < b.at
	end)
	return out
end

---------------------------------------------------------------------------
-- Which hotkeys: yours or the board's
---------------------------------------------------------------------------

-- Returns "shy" or "own". If you never picked, it's "own" when your keys are set up without our hotkeys, else "shy".
function Keys.Mode()
	local picked = HotBook().mode
	if picked == "shy" or picked == "own" then return picked end
	local mine = watched[1]
	if mine and Keys.Has(mine.addon) and not Hot.On() then return "own" end
	return "shy"
end

-- Previews a choice: until this is called with nil, key lookups answer as if "shy" or "own" were in use. No bindings
-- change.
function Keys.Pretend(mode)
	if HOT.pretend == mode then return end
	HOT.pretend = mode
	Keys.look = Keys.look + 1   -- makes everything redraw
end
Keys.look = 0

-- Returns the choice being shown, and whether it's the one in use.
function Keys.Shown()
	local shown = HOT.pretend or Keys.Mode()
	return shown, (shown == "shy") == Hot.On()
end

-- Returns what each key we changed did before, by key. Skips the ones you've changed since.
function Hot.Was()
	local state = HotState()
	local was = {}
	for key, ours in pairs(state and state.set or {}) do
		if GetBindingAction(key) == ours then was[key] = state.was[key] or "" end
	end
	return was
end

---------------------------------------------------------------------------
-- Saving or dropping your picks together
---------------------------------------------------------------------------

-- Picks made with defer go straight into the saved table. To be able to undo them, copy the table before the first
-- pick.
--   Hot.Picks()        returns the copy
--   Hot.Unpick(was)    goes back to it, dropping every pick since
--   Hot.Changed(was)   true if you picked something since
--   Hot.Settle(was)    applies the picks since. They're bound now if the board is bound, or later with it.
local PICKED = { "keep", "homeAt", "standIn", "over", "took" }

function Hot.Picks()
	local book = Hot.Choices()
	local copy = {}
	for _, name in ipairs(PICKED) do
		copy[name] = {}
		for k, v in pairs(book[name] or EMPTY) do copy[name][k] = v end
	end
	return copy
end

function Hot.Unpick(was)
	local book = Hot.Choices()
	for _, name in ipairs(PICKED) do
		book[name] = {}
		for k, v in pairs(was[name] or EMPTY) do book[name][k] = v end
	end
	Keys.gen = Keys.gen + 1
end

-- `over` doesn't count: it only allows another pick.
function Hot.Changed(was)
	if not was then return false end
	local book = Hot.Choices()
	for _, name in ipairs(PICKED) do
		if name ~= "over" then
			local now, before = book[name] or EMPTY, was[name] or EMPTY
			for k, v in pairs(now) do
				if before[k] ~= v then return true end
			end
			for k, v in pairs(before) do
				if now[k] ~= v then return true end
			end
		end
	end
	return false
end

function Hot.Settle(was)
	if not was then return end
	local now = Hot.Picks()
	Hot.Unpick(was)
	Hot.Choices().over = now.over   -- first, because the picks below need it
	local mine = Keys.Mine()
	local from = {}              -- from[binding] = the key it was on
	local yours = mine and Hot.Yours(mine.opts) or EMPTY
	for _, entry in ipairs(yours) do from[entry.from] = from[entry.from] or entry.key end
	-- If no listed key strafed, a key picked for strafing belongs to the side key that keeps turning (as in Choice.lua).
	for _, entry in ipairs(yours) do
		if entry.steer then from[entry.side] = from[entry.side] or entry.key end
	end
	local seen = {}
	for _, list in ipairs({ now.keep, was.keep }) do
		for key in pairs(list) do
			if not seen[key] and now.keep[key] ~= was.keep[key] then Hot.Keep(key, now.keep[key]) end
			seen[key] = true
		end
	end
	-- Before the homes: a key must be on the board again before what it did can get a home.
	for key in pairs(now.took) do
		if not was.took[key] then Hot.Keep(key, nil) end
	end
	seen = {}
	for _, list in ipairs({ now.homeAt, was.homeAt }) do
		for command in pairs(list) do
			if not seen[command] and now.homeAt[command] ~= was.homeAt[command] then
				if from[command] then
					Hot.SetHome(from[command], command, now.homeAt[command])
				else
					Hot.Choices().homeAt[command] = now.homeAt[command]
				end
			end
			seen[command] = true
		end
	end
	for key, at in pairs(now.standIn) do
		if was.standIn[key] ~= at then Hot.SetStandIn(key, at) end
	end
	for key in pairs(was.standIn) do
		if now.standIn[key] == nil and Hot.Choices().standIn[key] ~= nil then Hot.SetStandIn(key, nil) end
	end
end

-- Used by later files.
ns.BindingCalled, ns.Hot, ns.HotBook, ns.HotState = BindingCalled, Hot, HotBook, HotState
ns.Keeping, ns.Several, ns.StandIns = Keeping, Several, StandIns
