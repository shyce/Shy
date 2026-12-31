-- Shy.HUD.Docks: the docks a layout starts with (bar 2 under the main bar, buffs beside the minimap...).
--
-- PLAN lists them by part, not by piece: "bar1" to "bar8", or a name from PARTS. The piece for a part is the first
-- one that's up, ours or the game's, so a dock carries over when another addon takes the part.
--
-- Only pieces still where setup left them are docked. Pieces you moved, docked or locked are left alone, and so are
-- game pieces you moved in Edit Mode, or all of them if you chose the game's look (GameLook). The game's layouts
-- (Modern, Classic) get no docks. ShyDock's layouts ("the console" in names here) pick the docks they want and write
-- them with D.Console.
--
-- Each layout is done once. ShyCoreDB.docks.sets[layout][part] keeps the id of the piece it was done for, so a dock
-- you take off stays off, but a different piece for that part is docked again.
--
-- Characters set up before a version of the plan (SHAPE) are asked first, on the login card (Shy.Changes).
--
--   Shy.HUD.Docks.PLAN               the docks, in the order they're written
--   Shy.HUD.Docks.Piece(part)        the piece for a part right now, or nil
--   Shy.HUD.Docks.Kind(box)          "attached" or "flyout" if the plan has the dock it's in now, else nil
--   Shy.HUD.Docks.Racked(part, fn)   while fn() returns true, Kind answers for the part on any side of its host
--   Shy.HUD.Docks.Due() -> n         how many pieces the plan would dock or place on this layout
--   Shy.HUD.Docks.Apply(keep) -> n   docks and places them. keep: save the old places for Undo
--   Shy.HUD.Docks.Laying()           true while a plan is docking pieces. A SHY_HUD_MOVED then isn't the player's
--   Shy.HUD.Docks.Undo() -> ok       undoes the last Apply(true)
--   Shy.HUD.Docks.Settle()           applies the plan to this layout, if the character has agreed to it
--   Shy.HUD.Docks.Console(only) -> n docks for a ShyDock layout. Pieces you moved stay. only[part] is one of:
--                                    true (the plan's dock), a host part (the plan's `named` dock to it), or
--                                    { host = part, side = side, level = edge } for a dock the plan doesn't have
--   Shy.HUD.Docks.Reset() -> n       docks and places everything again, for Edit Mode's Reset
--   Shy.HUD.Docks.Leave(parts, place)  marks parts as done on this layout, so the plan won't touch them. place: the
--                                    main bar's position too
--   Shy.HUD.Docks.SHAPE              the plan's version

local Shy = Shy
local HUD = Shy.HUD
local core = Shy.core

local D = {}
HUD.Docks = D

D.SHAPE = 1
-- hair: positions closer than this count as equal. wait: seconds after login, so every piece has been made.
local K = { hair = 0.5, wait = 8, none = {} }

-- The first one that's up is used. Bars aren't here: they come from Shy.Bars.
local PARTS = {
	minimap = { "game.MinimapCluster" },
	buffs = { "shybuffs-shelf", "game.BuffFrame" },
	debuffs = { "shybuffs-debuffs" },
	deck = { "shydock-deck" },
	menu = { "shydock-menu", "game.MicroMenuContainer" },
	xp = { "shyxp-under", "game.MainStatusTrackingBarContainer" },
	pet = { "game.PetActionBar" },
	player = { "shyframes-player" },
	target = { "shyframes-target" },
	targettarget = { "shyframes-targettarget" },
	chat = { "game.ChatFrame1" },
	meter = { "shyskin.meter" },
	info = { "shypanel.right" },
	info2 = { "shypanel.left" },
}
local BARS = { bar1 = true, bar2 = true, bar3 = true, bar4 = true, bar5 = true, bar6 = true, bar7 = true, bar8 = true }
-- Whether the game's damage meter is turned on, even if it isn't showing right now.
function D.MeterOn()
	local meter = rawget(_G, "DamageMeter")
	if not meter or C_CVar.GetCVarBool("damageMeterEnabled") ~= true then return false end
	return meter.visibility ~= Enum.DamageMeterVisibility.Hidden
end
-- Parts the game hides and shows itself. While the function returns true, they're docked even when hidden.
local COMES = { pet = function() return true end, meter = D.MeterOn }

-- level    the host's edge to line up with. Without it, the piece is centered over or under its host
-- kind     "attached": one stack and housing with its host. "flyout": a separate housing and drawer beside it
-- made     the piece docks itself. Listed for Kind, never written here
-- console  written only by D.Console
-- named    written only when D.Console asks for this host
-- game     D.Console docks the game's piece too, not only ours
-- apart    drawn as a separate part of its host's group (Shy.Housings.Apart)
D.PLAN = {
	{ part = "buffs", host = "minimap", side = "LEFT", kind = "flyout" },
	{ part = "debuffs", host = "buffs", side = "BOTTOM", made = true, kind = "attached" },
	{ part = "deck", host = "minimap", side = "BOTTOM", console = true, level = "RIGHT", kind = "attached" },
	{ part = "menu", host = "deck", side = "BOTTOM", made = true, kind = "attached" },
	{ part = "bar5", host = "bar1", side = "LEFT", kind = "flyout" },
	{ part = "bar4", host = "bar1", side = "RIGHT", kind = "flyout" },
	{ part = "bar2", host = "bar1", side = "BOTTOM", kind = "attached" },
	{ part = "bar3", host = "bar2", side = "BOTTOM", kind = "attached" },
	{ part = "xp", host = "bar3", side = "BOTTOM", kind = "attached" },
	{ part = "pet", host = "xp", side = "BOTTOM", console = true, game = true, kind = "attached", apart = true },
	-- For layouts where bar 3 isn't the lowest row.
	{ part = "xp", host = "bar1", side = "BOTTOM", console = true, named = true, kind = "attached" },
	{ part = "xp", host = "bar2", side = "BOTTOM", console = true, named = true, kind = "attached" },
	-- For layouts with the experience bar on top of the main bar. The pet bar is under the lowest row.
	{ part = "pet", host = "bar3", side = "BOTTOM", console = true, named = true, game = true, kind = "attached", apart = true },
	{ part = "pet", host = "bar1", side = "BOTTOM", console = true, named = true, game = true, kind = "attached", apart = true },
	-- For layouts with the map in the middle, which stack the side bars to its right.
	{ part = "bar4", host = "bar5", side = "BOTTOM", console = true, named = true, kind = "attached" },
	{ part = "targettarget", host = "target", side = "BOTTOM" },
	{ part = "info2", host = "chat", side = "BOTTOM", made = true },
	{ part = "info", host = "meter", side = "BOTTOM", made = true },
}
-- The part that gets a position as well (Place), and the key that's recorded under.
local LEAD, PLACE = "bar1", "place"

---------------------------------------------------------------------------
-- Pieces
---------------------------------------------------------------------------

local function Known(v) return v ~= nil and not issecretvalue(v) end

-- comes: a hidden piece counts too.
local function Up(box, comes)
	if not box or box.retired then return false end
	if box.switch and box.switch.get() ~= true then return false end
	if comes then return true end
	local shown = (box.foreign or box):IsShown()
	return Known(shown) and shown == true
end

function D.Piece(part)
	if BARS[part] then
		local ours = HUD.Find("shybars." .. part)
		if Up(ours) then return ours end
		local bars = Shy.Bars
		local bar = bars and bars.Get(part)
		local box = bar and bar.frame and HUD.Adopted(bar.frame)
		if Up(box) then return box end
		return nil
	end
	for _, id in ipairs(PARTS[part] or {}) do
		-- The piece made for a game frame can have another id.
		local name = id:match("^game%.(.+)$")
		local frame = name and rawget(_G, name)
		local box = HUD.Find(id) or (type(frame) == "table" and HUD.Adopted(frame)) or nil
		local comes = COMES[part]
		if Up(box, comes ~= nil and comes()) then return box end
	end
	return nil
end

-- Whether `box` is one of a part's pieces, even while hidden. D.Piece only returns one that's up.
local function Is(part, box)
	if BARS[part] then
		if box.id == "shybars." .. part then return true end
		local bars = Shy.Bars
		local bar = bars and box.foreign and bars.Get(part)
		return bar ~= nil and bar.frame == box.foreign
	end
	for _, id in ipairs(PARTS[part] or K.none) do
		if box.id == id then return true end
	end
	return false
end
D.Is = Is

local racked = {}   -- part -> fn() -> bool
function D.Racked(part, fn) racked[part] = fn end

-- The plan's entry for the dock a piece is in now, or nil. The side has to match too, unless the part is racked.
local function Entry(box)
	local housings = Shy.Housings
	local host = box and (housings and housings.HostOf or HUD.HostOf)(box)
	if not host then return nil end
	local side = box.dockedOn
	for _, entry in ipairs(D.PLAN) do
		if Is(entry.part, box) and Is(entry.host, host) then
			local stays = racked[entry.part]
			if side == nil or side == entry.side or (stays ~= nil and stays() == true) then return entry end
		end
	end
	return nil
end

function D.Kind(box)
	local entry = Entry(box)
	return entry and entry.kind or nil
end

-- Whether the dock a piece is in now is marked `apart` in the plan.
function D.Apart(box)
	local entry = Entry(box)
	return entry ~= nil and entry.apart == true
end

-- The same if `box` were docked to `host`, on any side. A drag asks every frame, so the `apart` entries are cached.
local aparts
function D.ApartTo(box, host)
	if not aparts then
		aparts = {}
		for _, entry in ipairs(D.PLAN) do
			if entry.apart then aparts[#aparts + 1] = entry end
		end
	end
	for _, entry in ipairs(aparts) do
		if Is(entry.part, box) and Is(entry.host, host) then return true end
	end
	return false
end

local function Console()
	local console = Shy.Console
	return console ~= nil and console.Active() == true
end

local function GameLayout()
	local console = Shy.Console
	return console ~= nil and console.GameLayout ~= nil and console.GameLayout() == true
end

-- Whether you chose the game's look in setup.
local function GameLook()
	local setup = Shy.Setup
	return setup ~= nil and setup.Preset and setup.Preset() == "game"
end

-- Whether a game piece is where the game puts it. Always true on the game's presets, which can't be changed.
local function GameHome(box)
	local theirs = HUD.Theirs
	if not (theirs and theirs.AtHome and theirs.Preset) then return true end
	return theirs.Preset() or theirs.AtHome(box)
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------

local function Book()
	local db = core.db
	if type(db.docks) ~= "table" then db.docks = {} end
	local book = db.docks
	if type(book.sets) ~= "table" then book.sets = {} end
	return book
end

local function LayoutKey()
	local key = core.db.layoutKey
	return type(key) == "string" and key ~= "" and key or nil
end

-- This layout's record: part -> the id of the piece it was done for. Also holds PLACE, "spot" and "asked".
local function Set(make)
	local key = LayoutKey()
	if not key then return nil end
	local sets = Book().sets
	local set = sets[key]
	if type(set) ~= "table" then
		if not make then return nil end
		set = {}
		sets[key] = set
	end
	return set
end

local function Saved(box) return core.db.hud[box.id] end

-- Whether D.Console made a piece's dock, not you. Saved with the piece's position, so docking it by hand clears it.
function D.Planned(box)
	local saved = box and box.id and Saved(box)
	return type(saved) == "table" and saved.planned == true
end
-- Whether a piece keeps its seat while its host is off or hidden: a layout with fixed places wrote the dock.
function D.Keeps(box)
	local console = Shy.Console
	return D.Planned(box) and console ~= nil and console.Fixed ~= nil and console.Fixed() == true
end
function D.MarkPlanned(box)
	local saved = box and box.id and Saved(box)
	if type(saved) == "table" and saved.dockTo then saved.planned = true end
end

-- Whether the plan may move a piece: you haven't placed, docked or locked it.
-- place: a position this plan gave it earlier, which doesn't count as you placing it.
-- game: allow a game piece that's away from the game's place, since a ShyDock layout puts it there.
local function Free(box, place, game)
	if box.leader or box.carried or box.still or box.window or box.dock then return false end
	if HUD.IsHeld(box) then return false end
	if box.foreign and (HUD.Seated(box) or GameLook()) then return false end
	local saved = Saved(box)
	if saved and (saved.dockTo or saved.dock ~= nil or saved.along) then return false end
	if saved and saved.x then
		return place ~= nil and math.abs(saved.x - place.x) < K.hair and math.abs(saved.y - place.y) < K.hair
	end
	return not box.foreign or game == true or GameHome(box)
end

---------------------------------------------------------------------------
-- What needs docking
---------------------------------------------------------------------------

-- only: D.Console's list, or nil for the whole plan.
local function Wanted(entry, only)
	if not only then return not entry.named end
	local want = only[entry.part]
	if entry.named then return want == entry.host end
	return want == true
end

-- Adds { entry, piece, host } to `list` if the entry's dock has to be written. If the piece is docked there already or
-- can't be moved, it goes in `settle` (part -> id) instead, to be recorded as done. With `only`, the record is ignored
-- and game pieces are skipped unless the entry has `game`.
local function Due(list, entry, set, settle, only)
	local piece = not entry.made and (only or not entry.console) and D.Piece(entry.part)
	if piece and only and piece.foreign and not entry.game then piece = nil end
	local host = piece and D.Piece(entry.host)
	if host and (only or set[entry.part] ~= piece.id) then
		if HUD.HostOf(piece) == host or not Free(piece, nil, only ~= nil and entry.game) or HUD.Refused(piece, host) then
			if only and HUD.HostOf(piece) == host then D.MarkPlanned(piece) end
			settle[entry.part] = piece.id
		else
			list[#list + 1] = { entry = entry, piece = piece, host = host }
		end
	end
end

local own = {}
local function Docks(set, settle, only)
	local list = {}
	if (Console() or GameLayout()) and not only then return list end
	for _, entry in ipairs(D.PLAN) do
		if Wanted(entry, only) then Due(list, entry, set, settle, only) end
	end
	if only then
		wipe(own)
		for part, want in pairs(only) do
			if type(want) == "table" then own[#own + 1] = part end
		end
		table.sort(own)
		for _, part in ipairs(own) do
			local want = only[part]
			local side = want.side or "BOTTOM"
			local usual = (side == "LEFT" or side == "RIGHT") and "flyout" or "attached"
			Due(list, { part = part, host = want.host, side = side, level = want.level, console = true,
				kind = want.kind or usual, saves = want.kind ~= nil and want.kind ~= usual }, set, settle, only)
		end
	end
	return list
end

-- Adds the pieces the plan stacks under `part` to `into`.
local function Under(part, into)
	for _, entry in ipairs(D.PLAN) do
		if entry.host == part and entry.side == "BOTTOM" and not entry.made and not entry.console then
			local piece = D.Piece(entry.part)
			if piece then into[#into + 1] = piece end
			Under(entry.part, into)
		end
	end
	return into
end

local Rect, Face = HUD.Act.Rect, HUD.Act.Face

local function Scaled(box)
	local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return Known(s) and s > 0 and s or 1
end

-- The main bar's position (for HUD.SetSpot): centered, just high enough for the stack under it. Returns nil if it's
-- there already or can't be moved.
local function Place(set, settle)
	if Console() or GameLayout() then return nil end
	local lead = D.Piece(LEAD)
	if not lead or set[PLACE] == lead.id then return nil end
	local kept = set.spot
	local spot = type(kept) == "table" and kept.id == lead.id and kept or nil
	if not Free(lead, spot) then
		settle[PLACE] = lead.id
		return nil
	end
	local under = Under(LEAD, {})
	if #under == 0 then return nil end
	local seam = HUD.SEAM
	local tall = 0
	for _, piece in ipairs(under) do
		local _, _, _, h = Rect(Face(piece))
		if not h then return nil end
		tall = tall + h + seam
	end
	local fl, fb, fw = Rect(Face(lead))
	local bl, bb = Rect(lead)
	if not (fl and bl) then return nil end
	local left = (UIParent:GetWidth() - fw) / 2
	local bottom = seam + tall
	if math.abs(fl - left) < K.hair and math.abs(fb - bottom) < K.hair then
		settle[PLACE] = lead.id
		return nil
	end
	local s = Scaled(lead)
	return { id = lead.id, box = lead, x = (bl + left - fl) / s, y = (bb + bottom - fb) / s, scale = lead:GetScale() }
end

local function Busy()
	local setup = Shy.Setup
	return InCombatLockdown() or HUD.IsUnlocked() or (Shy.Layouts and Shy.Layouts.Theirs and Shy.Layouts.Theirs())
		or (setup ~= nil and setup.IsOpen())
end

function D.Due()
	if not LayoutKey() then return 0 end
	local set, settle = Set(false) or {}, {}
	return #Docks(set, settle) + (Place(set, settle) and 1 or 0)
end

-- Lines a docked piece up with its host's `level` edge. Without one, a piece above or below is centered.
local function Middle(piece, host, side, level)
	if side ~= "TOP" and side ~= "BOTTOM" then
		if level then HUD.StickAt(piece, 0, level) end
		return
	end
	if level then
		HUD.StickAt(piece, 0, level)
		return
	end
	-- "MIDDLE" instead of a distance, since the host's width can still change.
	HUD.StickAt(piece, 0, "MIDDLE")
end

-- SHY_HUD_MOVED fires for each piece the plan docks, as it does when you drop one. This tells them apart.
local laying = false
function D.Laying() return laying end

-- Docks and places what's due on this layout. Returns how many, or 0 when it can't run now.
-- keep: save the old places for Undo.
-- only: D.Console's list, or nil for the whole plan. Setup can be open, since it lays bars out itself.
-- fresh: ignore the record, and run even in Edit Mode.
function D.Apply(keep, only, fresh)
	local busy
	if fresh then
		busy = InCombatLockdown()
	elseif only then
		busy = InCombatLockdown() or HUD.IsUnlocked()
	else
		busy = Busy()
	end
	if busy or not LayoutKey() then return 0 end
	local set, settle = Set(true), {}
	local seen = fresh and {} or set
	local docks = Docks(seen, settle, only)
	local spot = not only and Place(seen, settle) or nil
	local before
	if keep then
		before = { key = LayoutKey(), entries = {}, set = Shy.CopyTable(set) }
		local function Take(box)
			if before.entries[box.id] == nil then
				local saved = Saved(box)
				before.entries[box.id] = saved and Shy.CopyTable(saved) or false
			end
		end
		if spot then Take(spot.box) end
		for _, d in ipairs(docks) do Take(d.piece) end
	end
	local n = 0
	laying = true
	if spot then
		HUD.SetSpot(spot.box, spot)
		set.spot = { id = spot.id, x = spot.x, y = spot.y }
		set[PLACE] = spot.id
		n = n + 1
	end
	for _, d in ipairs(docks) do
		local ok = HUD.DockTo(d.piece, d.host, d.entry.side)
		if ok then
			-- So the next layout can undo it if it doesn't want this dock.
			if only then
				D.MarkPlanned(d.piece)
				-- Housings.Kind looks the kind up in PLAN. A dock that isn't there gets the default for its side, so any
				-- other kind has to be saved with the piece.
				local saved = Saved(d.piece)
				if saved then saved.kind = d.entry.saves and d.entry.kind or nil end
			end
			Middle(d.piece, d.host, d.entry.side, d.entry.level)
			set[d.entry.part] = d.piece.id
			n = n + 1
		end
	end
	laying = false
	for part, id in pairs(settle) do set[part] = id end
	if keep and n > 0 then Book().undo = before end
	return n
end

-- Puts back the pieces the update moved. The update isn't offered again, and no other layout gets it.
function D.Undo()
	local book = Book()
	local undo = book.undo
	if type(undo) ~= "table" or InCombatLockdown() then return false end
	book.undo, book.told = nil, nil
	book.shape, book.skipped = book.was, D.SHAPE
	local layouts = core.db.layouts
	local live = undo.key == LayoutKey()
	local target = live and core.db.hud or (type(layouts) == "table" and layouts[undo.key])
	if type(target) == "table" then
		for id, entry in pairs(undo.entries or {}) do
			target[id] = entry and Shy.CopyTable(entry) or nil
		end
	end
	book.sets[undo.key] = type(undo.set) == "table" and undo.set or nil
	if live then
		HUD.Act.ApplyAll()
		Shy:Fire("SHY_HUD_PLACES")
	end
	return true
end

---------------------------------------------------------------------------
-- When it runs
---------------------------------------------------------------------------

-- Whether this character gets the plan: it was set up with this version, or took the update.
local function Has()
	local book = Book()
	return (book.shape or 0) >= D.SHAPE and (book.skipped or 0) < D.SHAPE
end

local function SetUp()
	local setup = Shy.Setup
	return not Shy.Bare() and setup ~= nil and setup.Done()
end

function D.Console(only)
	if not (Console() and only and next(only)) then return 0 end
	-- Saved so D.Reset can ask for the same docks.
	local set = Set(true)
	if set then set.asked = Shy.CopyTable(only) end
	return D.Apply(false, only)
end

function D.Leave(parts, place)
	local set = Set(true)
	if not set then return end
	for _, part in ipairs(parts) do
		local piece = D.Piece(part)
		if piece then set[part] = piece.id end
	end
	if place then
		local lead = D.Piece(LEAD)
		if lead then set[PLACE] = lead.id end
	end
end

-- Clear the pieces' saved positions first, or they count as moved by you. On a ShyDock layout this writes the docks
-- that layout asked for last.
function D.Reset()
	if InCombatLockdown() or not LayoutKey() then return 0 end
	if Console() then
		local set = Set(false) or K.none
		local only = type(set.asked) == "table" and Shy.CopyTable(set.asked) or {}
		if not next(only) then
			for part in pairs(set) do
				if part ~= PLACE and part ~= "spot" and part ~= "asked" then only[part] = true end
			end
		end
		if not next(only) then return 0 end
		return D.Apply(false, only, true)
	end
	if not (SetUp() and Has()) then return 0 end
	return D.Apply(false, nil, true)
end

-- D.Reset for one piece. Returns whether it was docked.
function D.ResetPiece(box)
	if not box or InCombatLockdown() or not LayoutKey() then return false end
	local only
	local function Take(part, want)
		if part == PLACE or part == "spot" or part == "asked" or D.Piece(part) ~= box then return end
		only = only or {}
		if only[part] == nil or want ~= true then only[part] = want end
	end
	if Console() then
		local set = Set(false) or K.none
		if type(set.asked) == "table" then
			for part, want in pairs(set.asked) do Take(part, want) end
		end
		for part in pairs(set) do Take(part, true) end
	elseif SetUp() and Has() then
		for _, entry in ipairs(D.PLAN) do
			if not entry.named then Take(entry.part, true) end
		end
	end
	return only ~= nil and D.Apply(false, only, true) > 0
end

local owed = false
function D.Settle()
	if not (SetUp() and Has()) then return end
	if Busy() then
		owed = true
		return
	end
	owed = false
	D.Apply(false)
end

-- How many pieces the login card should offer to dock. nil before setup is done.
local function Waiting()
	if not SetUp() then return nil end
	local book = Book()
	if (book.shape or 0) >= D.SHAPE or (book.skipped or 0) >= D.SHAPE then return 0 end
	return D.Due()
end

local function Update()
	if InCombatLockdown() then return false end
	local book = Book()
	book.was = book.shape
	local n = D.Apply(true)
	book.shape, book.skipped = D.SHAPE, nil
	book.told = n > 0 or nil
	return true
end

function D.Words(n)
	if n == 1 then return "One piece can dock to its neighbor and move with it. Anything you moved stays put." end
	return ("%d pieces can dock together and move as one. Anything you moved stays put."):format(n)
end

local card = Shy.Changes
if card and card.Add then
	card.Add({
		id = "docks", order = 10, title = "Layout update",
		rows = function()
			local n = Waiting()
			if not n or n <= 0 then return nil end
			return { { id = "docks", main = true, label = "Dock pieces together", says = D.Words(n) } }
		end,
		apply = Update,
		skip = function() Book().skipped = D.SHAPE end,
		told = function()
			local book = Book()
			if not book.told then return false end
			book.told = nil
			return true
		end,
		notice = { title = "Layout updated", says = "Click to put the old layout back or dismiss this.",
			back = "Put the old layout back" },
		undo = D.Undo,
	})
end

-- Finishing setup counts as agreeing to the plan.
Shy:On("SHY_SETUP_SAVED", function()
	local book = Book()
	book.shape, book.skipped = D.SHAPE, nil
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function()
	if owed then D.Settle() end
end)
Shy:On("SHY_LOGIN", function()
	C_Timer.After(K.wait, function()
		D.ready = true
		D.Settle()
	end)
end)
local function Later()
	if D.ready then D.Settle() end
end
Shy:On("SHY_LAYOUTS", function(what)
	if what == "active" then Later() end
end)
Shy:On("SHY_HUD_LAYOUT", function(on)
	if not on then Later() end
end)
Shy:On("SHY_BARS", function(what)
	if what and what.list then Later() end
end)
