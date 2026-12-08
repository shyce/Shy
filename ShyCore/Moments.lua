-- Layouts that come up by themselves.
--
-- A layout can be given a moment: in a battleground, in a raid, in a dungeon, in a party. When the moment comes
-- the game goes to that layout, and when it passes, back to the one you were on. None is set as it ships, so
-- nobody's screen moves until they give a layout a moment.
--
-- A moment brings one layout, and a layout may come with several. When two moments hold at once the first of these
-- wins: battleground, raid, dungeon, party. The place you are in comes before the group you are in, and the larger
-- before the smaller.
--
-- Never in a fight: it waits for the end. Never with Edit Mode open, ours or the game's: it waits for it to shut.
-- One switch for a change of moment, to the layout meant and through no other. A switch is no change of yours:
-- nothing waits for Save after it.
--
-- It is said once, in chat: what happened and why. A notice stands at the top for half a minute, and a click on
-- it takes you back and switches nothing more until you log in again. A layout you pick yourself stays until the
-- moments change. The game goes to another layout with your spec by itself: that counts as your pick.
--
-- What is set is kept with the profile (ShyCoreDB.moments, by moment: a layout's key). Where a switch took you from
-- is this character's (ShyCoreCharDB.momentAway), so a moment that passed while you were away still takes you back.
--
--   Shy.Moments.LIST                        { { key, text, short }, ... } in the order that decides
--   Shy.Moments.Of(layoutKey) -> moment     the first it comes with;   Shy.Moments.Holder(moment) -> layoutKey
--   Shy.Moments.Give(moment, layoutKey)     the layout a moment brings (nil: none)
--   Shy.Moments.Set(layoutKey, moment)      that moment and no other for the layout (nil: none at all)
--   Shy.Moments.Says(layoutKey) -> "comes up in a raid"   every moment it comes with; nil with none
--   Shy.Moments.Now() -> moment, layoutKey  the first moment that holds, of those with a layout that is there
--   Shy.Moments.Away() -> { base, to, moment }   while a moment has you on its layout
--   Shy.Moments.Back()                      back to the one you were on; nothing switches until you log in again
--   Shy.Moments.Paused() -> bool            Shy.Moments.Resume()
--   Shy.Moments.Short(moment) -> "in a raid"     Shy.Moments.Known(moment) -> bool
-- Bus: "SHY_MOMENTS" as what is set changes, or switching is stopped or started again.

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

local started = false   -- the character has started setup: before that the game is as it ships
local paused = false    -- you went back: nothing switches until you log in again
local left = false      -- the family is leaving: nothing switches again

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
			-- ("comes up in a raid, a party": the first as it is said, the rest by their names.)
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

-- Where the screen should be now, and one switch if it isn't there. Looked at again as the group or the place
-- changes, as a fight ends and as Edit Mode shuts: a switch that can't be made now is made then.
local function Look()
	if not started or left then return end
	local mine = Mine()
	local away = mine.momentAway
	if next(Map()) == nil and not away then return end
	local real, key = M.Now()
	-- A layout you picked yourself stays until the moments change.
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
		if not moment then mine.momentAway = nil end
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

-- The game's news is heard only while a layout has a moment, or one has you on its layout.
local function Sync()
	if not started then return end
	local watch = not left and (next(Map()) ~= nil or M.Away() ~= nil)
	V.Watch("moments", watch and WATCHED or nil, Looked)
end
M.Sync = Sync

---------------------------------------------------------------------------
-- What you set, and the way back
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
-- The layouts change under it
---------------------------------------------------------------------------

Shy:On("SHY_LAYOUTS", function(what, a, b)
	if not started then return end
	local mine = Mine()
	local away = mine.momentAway
	if what == "renamed" then
		-- A layout renamed keeps its moment.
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
		-- One deleted loses it. Deleted from under you, there is nothing left to go back from.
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
		-- A layout picked by you, or by the game with your spec: it stays until the moments change, and the way
		-- back is forgotten.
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

-- Leaving: you are left on the layout you chose, not the one a moment took you to.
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
