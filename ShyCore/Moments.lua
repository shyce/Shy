-- Switches your layout by itself in a battleground, raid, dungeon or party ("moments"), and back again afterwards.
-- Off until you give a moment a layout.
--
-- A moment has one layout. A layout can have several moments. When two moments apply, the earlier one in LIST wins.
-- It never switches in combat or while Edit Mode is open (ours or Blizzard's), but waits until that's over.
-- A layout you pick yourself stays until the current moment changes. So does one the game picks with your spec.
--
-- Saved: ShyCoreDB.moments = { [moment] = layoutKey }, and ShyCoreCharDB.momentAway = what Away returns. It's saved so
-- you still go back when the moment ended while you were logged out.
--
--   Shy.Moments.LIST                        { { key, text, short }, ... }, most important first
--   Shy.Moments.Of(layoutKey) -> moment     the first moment that uses the layout, or nil
--   Shy.Moments.Holder(moment) -> layoutKey
--   Shy.Moments.Give(moment, layoutKey)     sets a moment's layout (nil: none)
--   Shy.Moments.Set(layoutKey, moment)      gives the layout this moment and takes its others away (nil: all of them)
--   Shy.Moments.Says(layoutKey) -> "comes up in a raid, a party"   nil when it has no moment
--   Shy.Moments.Now() -> moment, layoutKey  the moment that applies now, or nil. Skips layouts that don't exist.
--   Shy.Moments.Away() -> { base, to, moment }   while on a moment's layout. base: the layout to go back to.
--   Shy.Moments.Back()                      goes back now, and stops switching until you log in again
--   Shy.Moments.Paused() -> bool            whether Back stopped it
--   Shy.Moments.Resume()                    starts switching again
--   Shy.Moments.Short(moment) -> "in a raid"     Shy.Moments.Known(moment) -> bool
--   Shy.Moments.Sync()                      starts or stops watching your group and zone. Call it after changing
--                                           ShyCoreDB.moments directly.
-- Bus: SHY_MOMENTS when a moment's layout changes, and on Back and Resume.

local Shy = Shy
local HUD = Shy.HUD
local core = Shy.core
local Lay, V = Shy.Layouts, Shy.Visible

local M = {}
Shy.Moments = M

M.LIST = {
	{ key = "battleground", text = "In a battleground", short = "in a battleground", left = "You left the battleground." },
	{ key = "raid", text = "In a raid", short = "in a raid", left = "You left the raid." },
	{ key = "dungeon", text = "In a dungeon", short = "in a dungeon", left = "You left the dungeon." },
	{ key = "party", text = "In a party", short = "in a party", left = "You left the party." },
}
local KNOWN = {}
for _, moment in ipairs(M.LIST) do KNOWN[moment.key] = moment end
local WATCHED = { "group", "raid", "battleground", "dungeon" }
local NOTICE = { id = "moments", stay = 30, order = 45 }
local EMPTY = {}

local started = false   -- setup has been started on this character
local paused = false    -- Back was used this session
local left = false      -- our addons are being turned off

function M.Known(moment) return KNOWN[moment] ~= nil end
function M.Short(moment) return KNOWN[moment] and KNOWN[moment].short or "" end

local function Map() return core.db and core.db.moments or EMPTY end
local function Mine()
	ShyCoreCharDB = ShyCoreCharDB or {}
	return ShyCoreCharDB
end

function M.Away() return ShyCoreCharDB and ShyCoreCharDB.momentAway or nil end

function M.Of(key)
	if not key then return nil end
	local map = Map()
	for _, moment in ipairs(M.LIST) do
		if map[moment.key] == key then return moment.key end
	end
	return nil
end

function M.Says(key)
	if not key then return nil end
	local map, words = Map(), nil
	for _, moment in ipairs(M.LIST) do
		if map[moment.key] == key then
			words = words and (words .. ", " .. moment.short:gsub("^in ", "")) or ("comes up " .. moment.short)
		end
	end
	return words
end

function M.Holder(moment) return Map()[moment] end

local function Holds(moment)
	if moment == "party" then return V.Is("group") and not V.Is("raid") end
	return V.Is(moment)
end

function M.Now()
	local map = Map()
	for _, moment in ipairs(M.LIST) do
		local key = map[moment.key]
		if key and Holds(moment.key) and Lay.Find(key) then return moment.key, key end
	end
	return nil
end

---------------------------------------------------------------------------
-- The switch
---------------------------------------------------------------------------

local function Said(row, moment, base)
	local line
	if moment then
		line = ("%s layout, because you're %s."):format(row.name, KNOWN[moment].short)
	else
		line = ("%s layout again. %s"):format(row.name,
			paused and "Nothing switches until you log in again." or base and KNOWN[base] and KNOWN[base].left or "")
	end
	core:Print(strtrim(line))
	local notices = Shy.Notices
	if not (notices and notices.Post) then return end
	if not moment then return notices.Clear(NOTICE.id) end
	notices.Post(NOTICE.id, {
		order = NOTICE.order, icon = Shy.MEDIA .. "GlyphRestore", color = Shy.UI.colors.hot, text = row.name,
		title = line, says = "Click to go back to the layout you were on. Nothing switches again until you log in.",
		click = function() M.Back() end, hold = NOTICE.stay,
	})
end

-- Switches to the layout that should be up, if it isn't. Runs again when your group or zone changes, when combat
-- ends and when Edit Mode closes, so it can simply give up here. mine.momentHand is the moment (or "none") during
-- which you picked a layout yourself.
local function Look()
	if not started or left then return end
	local mine = Mine()
	local away = mine.momentAway
	if next(Map()) == nil and not away then return end
	local real, key = M.Now()
	if mine.momentHand and mine.momentHand ~= (real or "none") then mine.momentHand = nil end
	if mine.momentHand then return end
	local moment = not paused and real or nil
	local target = moment and key or away and away.base or nil
	if not moment and away and not target then
		mine.momentAway = nil
		return
	end
	if not target then return end
	local active = Lay.Active()
	if not active then return end
	if active.key == target then
		if not moment then mine.momentAway = nil elseif away then away.moment = moment end
		return
	end
	if InCombatLockdown() or HUD.IsUnlocked() or Lay.Theirs() then return end
	local row = Lay.Find(target)
	if not row then
		if not moment then mine.momentAway = nil end
		return
	end
	local base = away and away.base or active.key
	if not Lay.Switch(row.index, "moment") then return end
	local was = away and away.moment
	mine.momentAway = moment and { base = base, to = target, moment = moment } or nil
	Said(row, moment, was)
end
local Looked = Shy.Clocked("Moments", Look)
local function Soon() C_Timer.After(0, Looked) end

-- No events are registered while no moment is set and there's nothing to go back to.
local function Sync()
	if not started then return end
	local watch = not left and (next(Map()) ~= nil or M.Away() ~= nil)
	V.Watch("moments", watch and WATCHED or nil, Looked)
end
M.Sync = Sync

---------------------------------------------------------------------------
-- Setting moments, and going back
---------------------------------------------------------------------------

function M.Set(key, moment)
	if not (key and core.db) then return end
	local map = core.db.moments
	if not map then
		map = {}
		core.db.moments = map
	end
	for held, layout in pairs(map) do
		if layout == key then map[held] = nil end
	end
	if moment and KNOWN[moment] then map[moment] = key end
	Sync()
	Shy:Fire("SHY_MOMENTS")
	Look()
end

function M.Give(moment, key)
	if not (KNOWN[moment] and core.db) then return end
	local map = core.db.moments
	if not map then
		map = {}
		core.db.moments = map
	end
	if map[moment] == key then return end
	map[moment] = key
	Sync()
	Shy:Fire("SHY_MOMENTS")
	Look()
end

function M.Paused() return paused end

function M.Back()
	paused = true
	local notices = Shy.Notices
	if notices and notices.Clear then notices.Clear(NOTICE.id) end
	Shy:Fire("SHY_MOMENTS")
	Look()
end

function M.Resume()
	if not paused then return end
	paused = false
	Shy:Fire("SHY_MOMENTS")
	Look()
end

---------------------------------------------------------------------------
-- Following layout changes
---------------------------------------------------------------------------

-- a, b: "renamed" gives the old and new key, "deleted" the key, "active" the key and who switched ("moment": us).
Shy:On("SHY_LAYOUTS", function(what, a, b)
	if not started then return end
	local mine = Mine()
	local away = mine.momentAway
	if what == "renamed" then
		local map = core.db and core.db.moments or EMPTY
		for moment, layout in pairs(map) do
			if layout == a then map[moment] = b end
		end
		if away then
			if away.base == a then away.base = b end
			if away.to == a then away.to = b end
		end
		Shy:Fire("SHY_MOMENTS")
	elseif what == "deleted" then
		-- If the moment's layout is deleted, you're no longer on it and there's nothing to go back from.
		local map = core.db and core.db.moments or EMPTY
		for moment, layout in pairs(map) do
			if layout == a then map[moment] = nil end
		end
		if away and away.to == a then
			mine.momentAway = nil
		elseif away and away.base == a then
			away.base = nil
		end
		Sync()
		Shy:Fire("SHY_MOMENTS")
	elseif what == "active" and b ~= "moment" then
		-- Picked by you, or by the game with your spec.
		if next(Map()) == nil and not away then return end
		mine.momentHand = M.Now() or "none"
		mine.momentAway = nil
		local notices = Shy.Notices
		if notices and notices.Clear then notices.Clear(NOTICE.id) end
	end
end)

Shy:On("SHY_HUD_LAYOUT", function(on)
	if not on then Soon() end
end)
EventRegistry:RegisterCallback("EditMode.Exit", Soon, M)
Shy:On("SHY_SHARE", function() Sync() end)
hooksecurefunc(core, "ResetDB", function() Sync() end)
if Shy.Profiles and Shy.Profiles.Wear then hooksecurefunc(Shy.Profiles, "Wear", function() Sync() end) end

Shy.OnStarted(function()
	started = true
	Sync()
	Soon()
end)

-- When our addons are turned off, you end on the layout you chose, not on a moment's.
if Shy.Leave then
	Shy.Leave.Part{ id = "moments", order = 30, title = "The layout you were on",
		has = function() return M.Away() ~= nil end,
		back = function()
			left = true
			local away = M.Away()
			local row = away and away.base and Lay.Find(away.base)
			if row and not InCombatLockdown() then Lay.Switch(row.index, "moment") end
			Mine().momentAway = nil
			if started then V.Watch("moments", nil) end
		end }
end
