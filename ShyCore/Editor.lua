-- The layout editor around Shy.HUD: Shy's pieces kept per Edit Mode layout, and Edit Mode's Save, Revert and
-- "exit without saving" carrying them. Edit Mode itself is dressed as the editor by ShySkin. The picked piece's
-- panel is PiecePanel.lua.
--
-- Positions live in ShyCoreDB.hud, which is the active Edit Mode layout's table in
-- ShyCoreDB.layouts (by layout: "preset:2", "account:Name", "character:Name-Realm:Name"). A layout
-- seen for the first time starts as the screen stood: places saved before layouts were kept apart become the
-- set of the layout you are on. Windows keep their places in every layout. A layout renamed takes its set
-- along, one deleted loses it, and a preset's changes go to the layout the game makes of it (a preset can't
-- be saved).
--
-- A visit (HUD.Editor.Begin to End): what you change is pending until Save, and Revert puts every layout you
-- changed back as it was last saved. Bus: "SHY_HUD_PENDING" (pending); "SHY_HUD_SET" (key, true) as a layout
-- with no places of ours yet gets its set while you arrange.

local HUD = Shy.HUD
local core = Shy.core
local Act = HUD.Act

local E = {}
HUD.Editor = E

local current          -- the layout ShyCoreDB.hud belongs to
local editing = false  -- Edit Mode is open
local snaps = {}       -- layout -> its table as last saved, while Edit Mode is open
local UNKNOWN = ""     -- the snap's key while the game's layout isn't known yet (no realm name, no layouts)

-- Shy's pieces per Edit Mode layout

local function KeyOf(layout)
	if layout.layoutType == Enum.EditModeLayoutType.Character then
		-- (Not before the realm's name is known: a key without it would be a second layout of this character's.)
		local realm = Shy.Realm(true)
		if not realm then return nil end
		return "character:" .. UnitName("player") .. "-" .. realm .. ":" .. layout.layoutName
	end
	return "account:" .. layout.layoutName
end
E.KeyOf = KeyOf   -- the one name a layout's set is kept under, for whoever keeps something by layout

-- The game's layouts as Shy.Layouts last read them (a whole copy at each asking otherwise).
local function Store()
	local layouts = Shy.Layouts
	if layouts and layouts.Store then return layouts.Store() end
	return C_EditMode.GetLayouts()
end

local function LayoutKey()
	local info = Store()
	local index = info and info.activeLayout
	if not index then return nil end
	local presets = Enum.EditModePresetLayoutsMeta.NumValues
	if index <= presets then return "preset:" .. index end
	local layout = info.layouts[index - presets]
	if not layout then return nil end
	return KeyOf(layout)
end

-- This character's layouts kept with the realm left off (a session's first moment, before the game said it): each
-- moved under its whole key. Where both are kept, the whole key's stands.
local function Fold()
	local realm = Shy.Realm(true)
	if not realm then return end
	local layouts, name = core.db.layouts, UnitName("player")
	local stray = "character:" .. name .. "-:"
	local found = {}
	for key in pairs(layouts) do
		if type(key) == "string" and key:sub(1, #stray) == stray then found[#found + 1] = key end
	end
	for _, key in ipairs(found) do
		local whole = "character:" .. name .. "-" .. realm .. ":" .. key:sub(#stray + 1)
		if key ~= current then
			if layouts[whole] == nil then layouts[whole] = layouts[key] end
			layouts[key] = nil
		end
	end
end

local function Snap(key, data)
	key = key or UNKNOWN
	if editing and not snaps[key] then snaps[key] = Shy.CopyTable(data) end
end

local PRESET = "preset:"
local carry            -- a preset whose changes wait for the layout made of it (Saved)
local known            -- your own layouts as the game last listed them: their keys, in its order
local keeps = {}       -- a keeper's id -> what it kept as last saved (HUD.Undo.Keeper), while Edit Mode is open

-- A layout's table put back as `kept` has it, in place. Windows stay where they are: they aren't arranged here.
local function PutSet(target, kept)
	for id in pairs(target) do
		local box = HUD.Find(id)
		if not (box and box.window) then target[id] = nil end
	end
	for id, saved in pairs(kept) do
		local box = HUD.Find(id)
		if not (box and box.window) then target[id] = Shy.CopyTable(saved) end
	end
end

-- The game keys a layout by its place in the list, which shifts. Its name and kind are what last: a layout renamed
-- takes its set along, one deleted loses it. Told apart by the list before and after: one name gone and one new at
-- the same place is a rename, a name gone with the list shorter is a delete.
local function Lives()
	local info = Store()
	if not (info and info.layouts) then return end
	local now, has = {}, {}
	for i, layout in ipairs(info.layouts) do
		local key = KeyOf(layout)
		if not key then return end   -- (the realm isn't known yet: nothing is told apart)
		now[i], has[key] = key, true
	end
	local was = known
	known = now
	if not was then return end
	local had = {}
	for _, key in ipairs(was) do had[key] = true end
	local layouts = core.db.layouts
	if #now == #was then
		local at
		for i = 1, #now do
			if now[i] ~= was[i] then
				if at then return end
				at = i
			end
		end
		if not at or has[was[at]] or had[now[at]] then return end
		local old, new = was[at], now[at]
		if layouts[new] == nil then layouts[new] = layouts[old] end
		layouts[old] = nil
		snaps[new], snaps[old] = snaps[old], nil
		if current == old then
			current = new
			core.db.layoutKey = new
		end
	elseif #now < #was then
		for _, key in ipairs(was) do
			if not has[key] then
				layouts[key], snaps[key] = nil, nil
				if current == key then current = nil end
			end
		end
	end
end

-- (Asked by the layout's news and by whoever switched it: the second asking finds nothing to do.)
function E.Follow()
	if not core.db.layouts then return end
	Lives()
	local key = LayoutKey()
	if key == current then Fold() end
	if not key or key == current then return end
	local layouts = core.db.layouts
	local was = core.db.hud
	if current then layouts[current] = was end
	local now = layouts[key]
	local fresh = now == nil
	if fresh then
		now = Shy.CopyTable(was)
		layouts[key] = now
	end
	HUD.Each(function(box)
		if box.window then now[box.id] = was[box.id] end
	end)
	-- A preset saved: the game made this layout of it and put the preset back. The new one keeps what you changed.
	if carry and carry == current and fresh and snaps[carry] then
		PutSet(was, snaps[carry])
		snaps[carry] = nil
	end
	carry = nil
	current = key
	core.db.layoutKey = key
	Snap(key, now)
	if now ~= was then
		core.db.hud = now
		Act.ApplyAll()
	end
	Fold()
	-- (A layout with no places of ours yet, a pasted one too: they start where the pieces stood.)
	if fresh and editing then Shy:Fire("SHY_HUD_SET", key, true) end
	if E.Light then E.Light() end
end

-- Puts back every layout changed since Edit Mode last saved, as Edit Mode does with its own.
local function TableOf(key)
	if key == (current or UNKNOWN) then return core.db.hud end
	return core.db.layouts and core.db.layouts[key] or nil
end

local function Keepers()
	return HUD.Undo and HUD.Undo.keepers or {}
end

local function Keep()
	wipe(keeps)
	for id, keeper in pairs(Keepers()) do
		local kept = keeper.take()
		if type(kept) == "table" then kept = Shy.CopyTable(kept) end
		keeps[id] = kept
	end
end

local function Back(from, kept)
	for key, data in pairs(from) do
		local target = TableOf(key)
		if target then PutSet(target, data) end
	end
	for id, value in pairs(kept) do
		local keeper = Keepers()[id]
		if keeper then
			if type(value) == "table" then value = Shy.CopyTable(value) end
			keeper.put(value)
		end
	end
	-- (The piece you were on stays picked if it still stands: its panel reads it again, beside where it is now.)
	local picked = Act.Selected()
	Act.ApplyAll()
	if picked and not Act.Showing(picked) then
		Act.Select(nil)
	elseif picked and HUD.Panel and HUD.Panel.Refresh then
		HUD.Panel.Refresh()
	end
end

function E.Revert()
	-- (One step for the layout you're on, which Undo takes back. Another layout put back is not in it.)
	local undo = HUD.Undo
	if undo and undo.Whole then
		undo.Whole(undo.WORDS.reverted, function() Back(snaps, keeps) end)
	else
		Back(snaps, keeps)
	end
	carry = nil
	if E.Light then E.Light() end
end

-- An entry with nothing in it is no entry.
local function Entry(saved)
	if type(saved) ~= "table" or next(saved) == nil then return nil end
	return saved
end

local function Same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 0.001 end
		return a == b
	end
	for key, value in pairs(a) do
		if not Same(value, b[key]) then return false end
	end
	for key in pairs(b) do
		if a[key] == nil then return false end
	end
	return true
end

local function Differs(kept, now)
	for id, saved in pairs(now) do
		local box = HUD.Find(id)
		if not (box and box.window) and not Same(Entry(saved), Entry(kept[id])) then return true end
	end
	for id, saved in pairs(kept) do
		local box = HUD.Find(id)
		if now[id] == nil and Entry(saved) and not (box and box.window) then return true end
	end
	return false
end

-- Whether something of ours stands otherwise than Edit Mode last saved it: a move, a size, a stick or a match made
-- in this visit, on any layout you were on. Like the game's own, it waits for Save.
function E.Pending()
	if not editing then return false end
	for key, kept in pairs(snaps) do
		local now = TableOf(key)
		if now and Differs(kept, now) then return true end
	end
	for id, keeper in pairs(Keepers()) do
		if keeps[id] ~= nil and not Same(keeper.take(), keeps[id]) then return true end
	end
	return false
end

-- Said on the bus when that changes: "SHY_HUD_PENDING" (pending). Nothing of the game's is told or lit from here.
function E.Light()
	if not editing then return end
	local ours = E.Pending()
	if E.pending ~= ours then
		E.pending = ours
		Shy:Fire("SHY_HUD_PENDING", ours)
	end
end

local soon = false
local function LightSoon()
	if soon or not editing then return end
	soon = true
	C_Timer.After(0, function()
		soon = false
		E.Light()
	end)
end
Shy:On("SHY_HUD_MOVED", LightSoon)
Shy:On("SHY_HUD_UNDO", LightSoon)

-- What stands now is what Revert goes back to.
local function Kept()
	carry = nil
	wipe(snaps)
	Snap(current, core.db.hud)
	Keep()
	E.Light()
end

-- The game's Edit Mode saved.
local function Saved()
	-- A preset can't be saved. The game makes a new layout of it and puts the preset back: ours wait for that one
	-- (Follow), and until it comes they are still unsaved.
	if current and current:sub(1, #PRESET) == PRESET and snaps[current] and Differs(snaps[current], core.db.hud) then
		carry = current
		for key in pairs(snaps) do
			if key ~= current then snaps[key] = nil end
		end
		return
	end
	Kept()
end

-- A visit: what stands as it begins is what Revert goes back to, until a Save. Edit Mode's own open, close and Save
-- drive it (below); anything else that arranges the screen may, the same way.
--   E.Begin()   E.End()        a visit opens (nothing pending), and closes (what is pending stays as it stands)
--   E.Save()                   what is pending is kept: Revert goes back to here from now on
--   E.Revert()                 every layout changed in the visit, as it was last saved
--   E.Pending() -> bool        Bus: "SHY_HUD_PENDING" (pending)
--   E.Own() -> bool            the visit is our own Edit Mode's, not one beside the game's
--   E.Hold(on)                 a layout is only passed through until it is let go: our sets stay
function E.Begin()
	editing = true
	wipe(snaps)
	carry = nil
	if core.db.layouts then E.Follow() end
	Snap(current, core.db.hud)
	Keep()
	E.pending = false
end

function E.End()
	local was = E.pending
	editing = false
	wipe(snaps)
	wipe(keeps)
	carry = nil
	E.pending = false
	if was then Shy:Fire("SHY_HUD_PENDING", false) end
end

-- Our own Edit Mode is a visit too: it opens as the movers come out with the game's Edit Mode shut, and closes with
-- them. A fight closes it without asking: what you changed is kept, and said.
local own = false

-- Save. In a visit of our own, the game's pieces you placed go into the game's layout first (Theirs.lua), and a
-- preset keeps what you changed as its own set of ours: no layout is made of it from here. Beside the game's Edit
-- Mode, ours are kept the same way and the game's pieces are its own to save: its Save tells us by itself (Saved,
-- which on a preset waits for the layout the game makes of it). Returns how many of the game's pieces were written,
-- and why none ("preset").
function E.Save()
	local wrote, why = 0, nil
	if own and HUD.Theirs then wrote, why = HUD.Theirs.Write() end
	Kept()
	return wrote, why
end

-- Theirs.lua goes to another layout and straight back, so the game lays its own pieces out. That layout is only
-- passed through, and nothing of ours follows it: E.Hold(true, info) before the call that leaves, E.Hold(false)
-- before the call that comes back. The game says each change inside the call that makes it (measured), so the
-- news of leaving falls within the hold and the news of coming back after it, heard by everyone as ever.
-- E.Passing(): while held, the layouts as they will stand (`info`, the active one yours), else nil. Whoever follows
-- the game's layouts asks it first. (A hold nobody ended is over after a second: a hop is one call.)
local passing
function E.Hold(on, info)
	passing = on and { info = info or true, at = GetTime() } or nil
end
function E.Passing()
	if passing and GetTime() - passing.at > 1 then passing = nil end
	return passing and passing.info or nil
end

Shy:On("SHY_HUD_LAYOUT", function(on)
	if on then
		if HUD.IsAlongside() or not HUD.Ours() then return end
		own = true
		E.Begin()
	elseif own then
		own = false
		local kept = InCombatLockdown() and E.Pending()
		E.End()
		if kept then core:Print("Edit Mode closed for the fight. What you changed is kept.") end
	end
end)
function E.Own() return own end

-- How many changes wait for Save: each piece that stands otherwise than it was last saved, on any layout you were
-- on; each of the game's with a place of ours still to write into its layout; each keeper that holds otherwise than
-- it did.
local counted = {}   -- (the pieces of the layout you are on counted already, while Waiting counts)
function E.Waiting()
	if not editing then return 0 end
	local n = 0
	wipe(counted)
	for key, kept in pairs(snaps) do
		local now = TableOf(key)
		if now then
			for id, saved in pairs(now) do
				local box = HUD.Find(id)
				if not (box and box.window) and not Same(Entry(saved), Entry(kept[id])) then
					n = n + 1
					if now == core.db.hud then counted[id] = true end
				end
			end
			for id, saved in pairs(kept) do
				local box = HUD.Find(id)
				if now[id] == nil and Entry(saved) and not (box and box.window) then n = n + 1 end
			end
		end
	end
	if own and HUD.Theirs and HUD.Theirs.Waiting then
		for _, box in ipairs(HUD.Theirs.Waiting()) do
			if not counted[box.id] then n = n + 1 end
		end
	end
	for id, keeper in pairs(Keepers()) do
		if keeps[id] ~= nil and not Same(keeper.take(), keeps[id]) then n = n + 1 end
	end
	return n
end

-- The saved variables are read back as separate tables: the active layout's is ShyCoreDB.hud again.
local function Start()
	core.db.layouts = core.db.layouts or {}
	current = core.db.layoutKey
	if current then core.db.layouts[current] = core.db.hud end
	-- (The game's layouts read afresh: nothing kept from before the login stands.)
	local layouts = Shy.Layouts
	if layouts and layouts.Stale then layouts.Stale() end
	E.Follow()
end

Shy:On("SHY_LOGIN", Start)
local events = CreateFrame("Frame")
events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")   -- (the realm's name may come only now: LayoutKey)
events:SetScript("OnEvent", function()
	if not core.db.layouts or E.Passing() then return end
	E.Follow()
end)

EventRegistry:RegisterCallback("EditMode.Enter", E.Begin, E)
EventRegistry:RegisterCallback("EditMode.Exit", E.End, E)
EventRegistry:RegisterCallback("EditMode.SavedLayouts", Saved, E)
-- Edit Mode's own Revert, and leaving or switching layouts without saving.
EditModeManagerFrame.RevertAllChangesButton:HookScript("OnClick", E.Revert)
EditModeUnsavedChangesDialog.ProceedButton:HookScript("OnClick", E.Revert)
-- A frame of the game's picked in Edit Mode: Shy's piece lets go.
hooksecurefunc(EditModeManagerFrame, "SelectSystem", function() Act.Select(nil) end)
