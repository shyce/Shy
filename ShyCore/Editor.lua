-- Shy.HUD.Editor: keeps the positions of our pieces separately for each Edit Mode layout, and makes Save, Revert and
-- "exit without saving" work on them too.
--
-- ShyCoreDB.layouts holds a table of positions for each layout, by key: "preset:2", "account:Name" or
-- "character:Name Surname-Realm:Name", with the realm's number if it has no name. ShyCoreDB.hud is the active layout's
-- table. A layout you just made starts from the positions on screen, and one you haven't been on before from the default
-- positions. Windows have the same position in every layout. Renaming a layout keeps its table, deleting it deletes the
-- table. A switch in combat is followed when combat ends.
--
-- A "visit" is the time Edit Mode is open, ours or the game's. What you change in it is pending until Save. Revert puts
-- every layout you changed back as it was last saved.
--
--   E.KeyOf(layout) -> key     the key of one of the game's saved layouts. nil while neither the realm's name nor its
--                              number is known. Follow tries again every second then
--   E.Follow()                 switches to the active layout's positions. Does nothing if they're already in use
--   E.Shown(info, pad) -> info the layouts, with the one your pieces are placed for as the active one. It differs from
--                              the game's active layout from a switch in combat until combat ends
--   E.Begin()   E.End()        starts and ends a visit. Changes that are pending at the end stay
--   E.Save() -> n, why         saves what's pending. In our Edit Mode that includes the game's frames: n and why are
--                              what HUD.Theirs.Write returns
--   E.Revert()
--   E.Pending() -> bool        whether something is pending
--   E.Waiting() -> n           how many changes are pending
--   E.Light()                  call it when Pending may have changed
--   E.Own() -> bool            whether the visit is in our Edit Mode, not the game's
--   E.Hold(on, info)           ignore layout changes for a moment (see below)
--   E.Passing() -> info        the layouts passed to E.Hold, or nil
--   E.Skips(key, left)         set by an addon: returns true for a layout that it replaces in a moment. Follow does
--                              nothing then, until it's called again
-- Bus: "SHY_HUD_PENDING" (pending) when that changes. "SHY_HUD_SET" (key, true) when a layout without a table gets one
-- during a visit. "SHY_LAYOUT_LEAVE" (key, coming) and "SHY_LAYOUT_ARRIVE" (key, left, fresh) for every switch of the
-- Edit Mode layout, whoever made it, but not at login. The first is sent while our pieces are still where they were in
-- the old layout, the second when they have the new one's positions. fresh: "new" or "copy" for a layout without saved
-- positions, "copy" when it started from the old one's.

local HUD = Shy.HUD
local core = Shy.core
local Act = HUD.Act

local E = {}
HUD.Editor = E

local current          -- the key of the layout ShyCoreDB.hud belongs to
local editing = false  -- a visit is on
local snaps = {}       -- during a visit: [layout key] = its table as last saved
local UNKNOWN = ""     -- the key in snaps while the active layout isn't known yet

-- This character's name for its keys, surname included: first names aren't unique. Also returns the first name, which is
-- all older saves used, or nil for a character without a surname.
local function Owner()
	local name, surname = UnitName("player")
	if not surname or surname == "" then return name, nil end
	return name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname, name
end
-- The realm part of a character's keys. The live game has no realm names (GetRealmName returns ""), so the realm's number
-- from the character's GUID is used there.
local function RealmPart() return Shy.Realm(true) or Shy.RealmOf(UnitGUID("player")) end
local function KeyOf(layout)
	if layout.layoutType == Enum.EditModeLayoutType.Character then
		local realm = RealmPart()
		if not realm then return nil end
		return "character:" .. Owner() .. "-" .. realm .. ":" .. layout.layoutName
	end
	return "account:" .. layout.layoutName
end
-- The key an older save has for one of this character's layouts, or nil if it's the same.
local function Short(key)
	local name, first = Owner()
	local mine = "character:" .. name .. "-"
	if not first or key:sub(1, #mine) ~= mine then return nil end
	return "character:" .. first .. "-" .. key:sub(#mine + 1)
end
E.KeyOf = KeyOf

-- C_EditMode.GetLayouts copies everything on each call, so this uses the copy Shy.Layouts keeps.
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

local PRESET, CHARACTER = "preset:", "character:"
local known            -- the keys of your saved layouts, in the game's order

-- The tables of ShyCoreDB that have an entry for each layout key.
local function ByKey()
	local db = core.db
	return { db.layouts, type(db.docks) == "table" and db.docks.sets or nil, type(db.pad) == "table" and db.pad.arranged or nil }
end
-- Everything saved for the layout `from` is copied to `to`, or deleted from it if `from` is nil.
local function CopyKey(from, to)
	for _, by in pairs(ByKey()) do
		local kept = from and by[from]
		by[to] = type(kept) == "table" and Shy.CopyTable(kept) or nil
	end
end

-- Changes a layout's key in everything saved by key. If the new key has data already, only the layout in use replaces it.
local function MoveKey(old, new)
	for _, by in pairs(ByKey()) do
		if by[new] == nil or (old == current and by[old] ~= nil) then by[new] = by[old] end
		by[old] = nil
	end
	for moment, key in pairs(core.db.moments or {}) do
		if key == old then core.db.moments[moment] = new end
	end
	for i, key in ipairs(known or {}) do
		if key == old then known[i] = new end
	end
	if snaps[old] then snaps[new], snaps[old] = snaps[old], nil end
	if current == old then current, core.db.layoutKey = new, new end
	Shy:Fire("SHY_LAYOUTS", "renamed", old, new)
end

-- Moves what's saved for this character's layouts under a key without a realm, or under the realm's number when its name
-- is known by now, to the key KeyOf gives.
local function Fold()
	local part = RealmPart()
	if not part then return end
	local mine = CHARACTER .. (Owner()) .. "-"
	local number = Shy.RealmOf(UnitGUID("player"))
	local found = {}
	for _, stray in ipairs({ mine .. ":", number and number ~= part and mine .. number .. ":" or nil }) do
		local function Look(key)
			if type(key) == "string" and key:sub(1, #stray) == stray then found[key] = mine .. part .. key:sub(#stray) end
		end
		for key in pairs(core.db.layouts) do Look(key) end
		Look(current)
	end
	for old, new in pairs(found) do MoveKey(old, new) end
end

-- Remembers a layout's table as last saved, the first time you're on it in a visit.
local function Snap(key, data)
	key = key or UNKNOWN
	if editing and not snaps[key] then snaps[key] = Shy.CopyTable(data) end
end

local carry            -- the key of a preset you saved, until the game has made a new layout of it (Saved)
local keeps = {}       -- during a visit: [keeper id] = its state as last saved (HUD.Undo.Keeper)

-- Makes a layout's table equal to `kept`, except for windows. Keeps the table itself, since it can be ShyCoreDB.hud.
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

-- Finds out which layouts you renamed or deleted, and moves or deletes their tables. The game only tells us the list
-- changed. If one name is different and the list is as long as before, that layout was renamed.
local function Lives()
	local info = Store()
	if not (info and info.layouts) then return end
	local now, has = {}, {}
	for i, layout in ipairs(info.layouts) do
		local key = KeyOf(layout)
		if not key then return end
		now[i], has[key] = key, true
	end
	local was = known
	known = now[1] and now or nil   -- an empty list may only mean the layouts aren't loaded yet
	local layouts = core.db.layouts
	if not was then
		-- Older saves had only the first name in the key, so characters with the same first name shared a table. Each
		-- takes a copy. This is done once at login, so that a layout you make later with the same name doesn't get it.
		local moments = core.db.moments or {}
		for _, key in ipairs(now) do
			local short = Short(key)
			if short then
				if layouts[key] == nil and layouts[short] then layouts[key] = Shy.CopyTable(layouts[short]) end
				-- Moments.lua saves layouts by key too.
				for moment, kept in pairs(moments) do
					if kept == short then moments[moment] = key end
				end
			end
		end
		return
	end
	local had = {}
	for _, key in ipairs(was) do had[key] = true end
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

-- Whether a layout's key belongs to another character.
local function Another(key)
	if type(key) ~= "string" or key:sub(1, 10) ~= "character:" then return false end
	local name, first = Owner()
	local function Of(who) return who ~= nil and key:sub(11, 11 + #who) == who .. "-" end
	return not (Of(name) or Of(first))
end

-- The active layout's key when Follow last ran this session, so nil at login. A layout that differs from the saved
-- `current` then isn't a switch you made: the profile may have been used by another character since.
local seen
E.late = false   -- the layout was switched in combat, and Follow waits for its end

-- Whether `key` is a layout that didn't exist when `had`, an older value of `known`, was read.
local function Made(key, had)
	if key:sub(1, #PRESET) == PRESET then return false end
	for _, old in ipairs(had) do
		if old == key then return false end
	end
	return true
end

-- Up to version 6.2.6 a character's layouts had no key in the live game, which has no realm names. Follow did nothing on
-- them, so every character on a profile used one table, saved under the key of a preset. The first login after that
-- copies what's saved under that key to OLD. Characters without a table for their layout start from the copy, so that
-- nothing moves for them.
-- ShyCoreDB.unkeyed: false when there was nothing to copy. Otherwise:
--   seen[character]   true once this character has logged in since
--   by[key]           a layout whose positions may be meant for another one: the character that has used it since, or
--                     "" if none has. For everyone else it's as if nothing was saved for it.
local OLD = "before"
local function KeepOld()
	if core.db.unkeyed ~= nil then return end
	core.db.unkeyed = false
	if Shy.Realm(true) or not current or current:sub(1, #CHARACTER) == CHARACTER then return end
	for key in pairs(core.db.layouts) do
		if type(key) == "string" and key:sub(1, #CHARACTER) == CHARACTER then return end
	end
	CopyKey(current, OLD)
	core.db.unkeyed = { seen = {}, by = { [current] = "" } }
end

-- The active layout's index while its key isn't known, for the first Follow that has one. nil otherwise.
local blind
local again = false
local Again = Shy.Clocked("Editor: layout key", function()
	again = false
	if core.db.layouts and not E.Passing() then E.Follow() end
end)

function E.Follow()
	if not core.db.layouts then return end
	-- Protected pieces can't move in combat. Everything waits, so that the screen changes as a whole.
	if (seen or blind) and InCombatLockdown() then
		E.late = LayoutKey() ~= current
		return
	end
	E.late = false
	Fold()
	local had = known or {}
	Lives()
	local key = LayoutKey()
	local info = Store()
	local index = info and info.activeLayout
	if not key then
		if index and info.layouts[index - Enum.EditModePresetLayoutsMeta.NumValues] then
			if not seen then blind = blind or index end
			if not again then
				again = true
				C_Timer.After(1, Again)
			end
		end
		return
	end
	local switched = seen ~= nil or (blind ~= nil and blind ~= index)
	seen, blind = key, nil
	local old, me = core.db.unkeyed, (Owner())
	local first = old and not switched and not old.seen[me]
	if first then
		old.seen[me] = true
		if old.by[key] == "" then old.by[key] = me end
		-- Their other layouts used the same table, so each takes the copy too, before any of them counts as new.
		for _, layout in ipairs(info and info.layouts or {}) do
			local other = layout.layoutType == Enum.EditModeLayoutType.Character and KeyOf(layout)
			if other and other ~= key and core.db.layouts[other] == nil then CopyKey(OLD, other) end
		end
	end
	if key == current then return end
	if switched and E.Skips and E.Skips(key, current) then return end
	local left = current
	if switched and left then Shy:Fire("SHY_LAYOUT_LEAVE", left, key) end
	local layouts = core.db.layouts
	if old and switched and old.by[key] and old.by[key] ~= me then
		CopyKey(nil, key)
		old.by[key] = nil
	end
	local was = core.db.hud
	if current then layouts[current] = was end
	local now = layouts[key]
	local fresh = now == nil
	if fresh and first then
		CopyKey(OLD, key)
		now, fresh = layouts[key] or {}, "copy"
		layouts[key] = now
		if key:sub(1, #CHARACTER) ~= CHARACTER then old.by[key] = me end
	elseif fresh then
		-- A layout that already existed starts with every piece at its default. One you just made is a copy of the
		-- layout you were on.
		-- On a profile several characters share, the last places may be another character's. Those aren't yours to
		-- start from, unless you copied that profile (Shy.Profiles.CopyFrom).
		local copy = (core.db.copied or not Another(current)) and (not switched or carry ~= nil or Made(key, had))
		now = copy and Shy.CopyTable(was) or {}
		fresh = copy and "copy" or "new"
		layouts[key] = now
	end
	HUD.Each(function(box)
		if box.window then now[box.id] = was[box.id] end
	end)
	-- This is the layout the game made when you saved a preset. It has your changes, so the preset loses them.
	if carry and carry == current and fresh and snaps[carry] then
		PutSet(was, snaps[carry])
		snaps[carry] = nil
	end
	carry, core.db.copied = nil, nil
	current = key
	core.db.layoutKey = key
	Snap(key, now)
	if now ~= was then
		core.db.hud = now
		Act.ApplyAll()
	end
	if fresh and editing then Shy:Fire("SHY_HUD_SET", key, true) end
	if switched and left then Shy:Fire("SHY_LAYOUT_ARRIVE", key, left, fresh or nil) end
	if E.Light then E.Light() end
end

-- pad: whether gamepad mode is on. A layout for the other input mode is never returned as the active one.
local held = {}   -- info: the layouts `view` was made from. key: the layout that is active in `view`
function E.Shown(info, pad)
	if not (E.late and info and current) then
		held.info, held.view = nil, nil
		return info
	end
	if held.info == info and held.key == current and held.pad == pad then return held.view end
	local presets = Enum.EditModePresetLayoutsMeta.NumValues
	local index = tonumber(current:match("^preset:(%d+)$"))
	local forPad = index == Enum.EditModePresetLayouts.Gamepad + 1
	for i, layout in ipairs(index and {} or info.layouts) do
		if KeyOf(layout) == current then
			index, forPad = presets + i, layout.interfaceStyle == Enum.InputDeviceInterfaceType.Gamepad
			break
		end
	end
	local view = info
	if index and forPad == (pad == true) then
		view = {}
		for field, value in pairs(info) do view[field] = value end
		view.activeLayout = index
	end
	held.info, held.key, held.pad, held.view = info, current, pad, view
	return view
end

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

-- Puts back layouts and keepers. from, kept: tables like `snaps` and `keeps`.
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
	-- The picked piece stays picked if it's still shown. Its panel moves with it.
	local picked = Act.Selected()
	Act.ApplyAll()
	if picked and not Act.Showing(picked) then
		Act.Select(nil)
	elseif picked and HUD.Panel and HUD.Panel.Refresh then
		HUD.Panel.Refresh()
	end
end

function E.Revert()
	-- Undo can take this back, but only for the active layout.
	local undo = HUD.Undo
	if undo and undo.Whole then
		undo.Whole(undo.WORDS.reverted, function() Back(snaps, keeps) end)
	else
		Back(snaps, keeps)
	end
	carry = nil
	if E.Light then E.Light() end
end

-- A piece's saved entry. An empty one counts as none.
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

-- From now on, Revert goes back to how things are now.
local function Kept()
	carry = nil
	wipe(snaps)
	Snap(current, core.db.hud)
	Keep()
	E.Light()
end

-- The game's Edit Mode saved.
local function Saved()
	-- A preset can't be changed, so the game makes a new layout and switches to it. Follow moves your changes there.
	-- Until then they're still pending.
	if current and current:sub(1, #PRESET) == PRESET and snaps[current] and Differs(snaps[current], core.db.hud) then
		carry = current
		for key in pairs(snaps) do
			if key ~= current then snaps[key] = nil end
		end
		return
	end
	Kept()
end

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

local own = false   -- the visit is in our Edit Mode

-- On a preset, our positions are saved for the preset itself. Only the game's Save makes a new layout (Saved).
function E.Save()
	local wrote, why = 0, nil
	if own and HUD.Theirs then wrote, why = HUD.Theirs.Write() end
	Kept()
	return wrote, why
end

-- Theirs.lua switches to another layout and straight back, to make the game place its frames again. Our code must ignore
-- the layout in between. So it calls E.Hold(true, info) before the first switch and E.Hold(false) before the second.
-- The game fires EDIT_MODE_LAYOUTS_UPDATED inside each call. Handlers check E.Passing() and do nothing for the first.
-- info: the layouts as they'll be afterwards, like C_EditMode.GetLayouts. A hold ends by itself after a second.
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
		-- Combat closes Edit Mode without asking about unsaved changes.
		local kept = InCombatLockdown() and E.Pending()
		E.End()
		if kept then core:Print("Edit Mode closed for the fight. Your changes are kept.") end
	end
end)
function E.Own() return own end

-- Counts the changed pieces on every layout of this visit, the game's frames with a position to save, and the changed
-- keepers.
-- Pieces of the active layout that are already counted, so a game frame or a keeper with a piece's id isn't counted twice.
local counted = {}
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
				if now[id] == nil and Entry(saved) and not (box and box.window) then
					n = n + 1
					if now == core.db.hud then counted[id] = true end
				end
			end
		end
	end
	if own and HUD.Theirs and HUD.Theirs.Waiting then
		for _, box in ipairs(HUD.Theirs.Waiting()) do
			if not counted[box.id] then n = n + 1 end
		end
	end
	for id, keeper in pairs(Keepers()) do
		if counted[id] and keeper.like then counted[keeper.like] = true end
	end
	for id, keeper in pairs(Keepers()) do
		local like = keeper.like
		if keeps[id] ~= nil and not counted[id] and not (like and counted[like]) and not Same(keeper.take(), keeps[id]) then
			n = n + 1
			if like then counted[like] = true end
		end
	end
	return n
end

local function Start()
	core.db.layouts = core.db.layouts or {}
	current = core.db.layoutKey
	-- Saving and loading made two tables of what was one.
	if current then core.db.layouts[current] = core.db.hud end
	-- What was read before the login may be out of date.
	known, seen, blind = nil, nil, nil
	local layouts = Shy.Layouts
	if layouts and layouts.Stale then layouts.Stale() end
	KeepOld()
	E.Follow()
end

Shy:On("SHY_LOGIN", Start)
local events = CreateFrame("Frame")
events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")   -- the realm's name may not be known before
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" and not E.late then return end
	-- This handler runs before the one in Layouts.lua that drops its cache.
	if event == "EDIT_MODE_LAYOUTS_UPDATED" and Shy.Layouts and Shy.Layouts.Stale then Shy.Layouts.Stale() end
	if not core.db.layouts or E.Passing() then return end
	E.Follow()
end)

EventRegistry:RegisterCallback("EditMode.Enter", E.Begin, E)
EventRegistry:RegisterCallback("EditMode.Exit", E.End, E)
EventRegistry:RegisterCallback("EditMode.SavedLayouts", Saved, E)
EditModeManagerFrame.RevertAllChangesButton:HookScript("OnClick", E.Revert)
-- Closing Edit Mode or switching layouts without saving.
EditModeUnsavedChangesDialog.ProceedButton:HookScript("OnClick", E.Revert)
-- Selecting a game frame deselects our piece.
hooksecurefunc(EditModeManagerFrame, "SelectSystem", function() Act.Select(nil) end)
