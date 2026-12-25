-- Shy.HUD.Editor: keeps the positions of our pieces separately for each Edit Mode layout, and makes Save, Revert and
-- "exit without saving" work on them too.
--
-- ShyCoreDB.layouts holds a table of positions for each layout, by key: "preset:2", "account:Name" or
-- "character:Name Surname-Realm:Name". ShyCoreDB.hud is the active layout's table. A new layout starts from the
-- positions on screen. Windows have the same position in every layout. Renaming a layout keeps its table, deleting it
-- deletes the table.
--
-- A "visit" is the time Edit Mode is open, ours or the game's. What you change in it is pending until Save. Revert puts
-- every layout you changed back as it was last saved.
--
--   E.KeyOf(layout) -> key     the key of one of the game's saved layouts. nil while the realm's name isn't known yet
--   E.Follow()                 switches to the active layout's positions. Does nothing if they're already in use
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
-- Bus: "SHY_HUD_PENDING" (pending) when that changes. "SHY_HUD_SET" (key, true) when a layout without a table gets one
-- during a visit.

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
local function KeyOf(layout)
	if layout.layoutType == Enum.EditModeLayoutType.Character then
		local realm = Shy.Realm(true)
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

-- Older versions could save a layout of this character without the realm in its key. Moves those tables to the full
-- key, or drops them if that has one already.
local function Fold()
	local realm = Shy.Realm(true)
	if not realm then return end
	local layouts, name = core.db.layouts, (Owner())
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

-- Remembers a layout's table as last saved, the first time you're on it in a visit.
local function Snap(key, data)
	key = key or UNKNOWN
	if editing and not snaps[key] then snaps[key] = Shy.CopyTable(data) end
end

local PRESET = "preset:"
local carry            -- the key of a preset you saved, until the game has made a new layout of it (Saved)
local known            -- the keys of your saved layouts, in the game's order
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
		-- On a profile several characters share, the last places may be another character's. Those aren't yours to
		-- start from, unless you copied that profile (Shy.Profiles.CopyFrom).
		now = (core.db.copied or not Another(current)) and Shy.CopyTable(was) or {}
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
	Fold()
	if fresh and editing then Shy:Fire("SHY_HUD_SET", key, true) end
	if E.Light then E.Light() end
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
local counted = {}   -- pieces of the active layout that are already counted, so a game frame isn't counted twice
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

local function Start()
	core.db.layouts = core.db.layouts or {}
	current = core.db.layoutKey
	-- Saving and loading made two tables of what was one.
	if current then core.db.layouts[current] = core.db.hud end
	-- What was read before the login may be out of date.
	known = nil
	local layouts = Shy.Layouts
	if layouts and layouts.Stale then layouts.Stale() end
	E.Follow()
end

Shy:On("SHY_LOGIN", Start)
local events = CreateFrame("Frame")
events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")   -- the realm's name may not be known before
events:SetScript("OnEvent", function()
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
