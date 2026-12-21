-- Shy.HUD.Docks: which piece docks to which, the same in every layout. Each dock is written through the HUD's one
-- docking path (HUD.DockTo), into the layout's own set (Editor.lua), so a docked piece goes where its host goes and
-- the stack moves as one when its host is dragged.
--
-- The plan names pieces by what they are, never by who draws them: a bar by its id in Shy.Bars ("bar1" to "bar8"),
-- the rest by a list of piece ids, the first one up taking the part (ShyBars' bar where it is on, else the game's
-- own; ShyBuffs' rows, else the game's). So a dock carries over when another addon takes the part.
--
--   minimap   buffs on its left (debuffs under the buffs: their own dock); in the console the deck under it, flush
--             with its right edge
--   bar1      bar5 on its left, bar4 on its right, bar2 under it
--   bar2      bar3 under it.   bar3: the experience bar under it.   xp: in the console the pet bar under it
--   bar5      in a console with the map in the middle, bar 4 under it: the side bars' block right of the map (a
--             `named` entry, taken only where D.Console names that host: only.bar4 = "bar5")
--   bar1/bar2 in a console whose lowest row is one of them, the experience bar under it (named: only.xp = "bar1")
--   target    the target's target under it
--   (made docks, only checked: the debuffs under the buffs, the menu under the deck, the info bars under chat and
--   the damage meter)
-- The main bar stands where the stack under it fits: in the screen's middle, a seam off its foot.
--
-- Only a piece as setup left it is docked: never one you placed, docked somewhere else, or locked; never one an
-- addon of ours seats (HUD.Seated) or one made to dock to its own host. A game piece moved in the game's own Edit
-- Mode is yours too. In the console the layout's own plan seats the main bar (its home) and the target's target. Of
-- this plan it takes the docks of the rows that stand under the main bar in its layout and of the side bars it has
-- racks for, while they are bars of ours, the game's pet bar under the experience bar, and the deck's under the map,
-- written as it lays them (D.Console). A
-- character that chose the game's look has the game's own pieces left as the game has them; pieces of ours still dock.
-- On one of the game's own layouts (Modern, Classic) nothing docks: every piece stands where that layout puts it.
--
-- What it did is kept per layout (ShyCoreDB.docks.sets[layout][part] = the piece's id), so a layout is pre-set once:
-- a dock you take off later stays off. A part taken by another piece (ShyBars switched on) is pre-set again.
-- Kept by name, never by place in a list.
--
-- A character set up from this release on has every layout pre-set as it comes. One set up before is offered it on
-- the family's change card (Shy.Changes): Update docks the layout you're on, and the rest as they come; Keep mine asks
-- no more; the notice after it puts the old layout back.
--
--   Shy.HUD.Docks.PLAN               the docks, in the order they are written
--   Shy.HUD.Docks.Piece(part)        the piece that stands for a part now, or nil
--   Shy.HUD.Docks.Kind(box)          "attached" | "flyout": the plan's kind for the dock it stands in now, or nil
--   Shy.HUD.Docks.Racked(part, fn)   while fn() is true the part keeps its plan kind docked on any side of its host
--                                    (a side bar in a rack: a housing and a drawer of its own over the bars too)
--   Shy.HUD.Docks.Due() -> n         how many docks and places the layout you're on would take
--   Shy.HUD.Docks.Apply(keep) -> n   writes them; keep: what it changed is kept to be put back (Undo)
--   Shy.HUD.Docks.Undo() -> ok       the layout as it was before the update
--   Shy.HUD.Docks.Settle()           pre-sets the layout you're on, for a character that has them
--   Shy.HUD.Docks.Console(only) -> n the console's docks (only: part -> true) on the layout you're on, whatever the
--                                    update said, as it lays its bars. Pieces of ours alone; one you moved stays.
--                                    only[part] = { host = part, side = side, level = edge }: a dock of the console's
--                                    own that the plan has no entry for (a side bar beside the row it flanks)
--   Shy.HUD.Docks.Reset() -> n       Edit Mode's Reset: every dock and place the layout's plan has, written again on
--                                    the layout you're on whatever the record says, Edit Mode open or not
--   Shy.HUD.Docks.Leave(parts, place)  those parts (and the lead's spot) kept as they stand on the layout you're on
--   Shy.HUD.Docks.SHAPE             the plan's version; a character set up before it is offered it

local Shy = Shy
local HUD = Shy.HUD
local core = Shy.core

local D = {}
HUD.Docks = D

D.SHAPE = 1
-- hair: less than this apart is rounding. wait: seconds after login before a layout is pre-set (the pieces made).
local K = { hair = 0.5, wait = 8, none = {} }

-- A part's pieces, the first one up taking it. A bar part is read from Shy.Bars.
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
-- Whether the game's damage meter is switched on: enabled and not set to Hidden. Shown now or not.
function D.MeterOn()
	local meter = rawget(_G, "DamageMeter")
	if not meter or C_CVar.GetCVarBool("damageMeterEnabled") ~= true then return false end
	return meter.visibility ~= Enum.DamageMeterVisibility.Hidden
end
-- Parts the game shows and hides by itself: docked whether they show now or not (the pet bar comes with your pet,
-- the meter may show only in combat).
local COMES = { pet = function() return true end, meter = D.MeterOn }

-- made: the piece's own dock (its `dock`), only checked. console: written by the console alone (D.Console), never by
-- the update. level: the edge it lines up with along its host ("RIGHT": flush with the host's right edge).
-- kind: "attached" (in its host's stack, one housing) or "flyout" (beside it, a housing of its own and a drawer).
-- game: the console docks the game's own piece too (the pet bar has no piece of ours). apart: the piece reads as a part
-- of its own, not more of its host's bar: a line between the two in a joined group, a housing of its own in a separate
-- one (Shy.Housings.Apart).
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
	-- (A console whose lowest row isn't bar 3 hangs the experience bar under the row that is.)
	{ part = "xp", host = "bar1", side = "BOTTOM", console = true, named = true, kind = "attached" },
	{ part = "xp", host = "bar2", side = "BOTTOM", console = true, named = true, kind = "attached" },
	-- (A console with the map in the middle stands the side bars as one block right of the map: bar 4 under bar 5.)
	{ part = "bar4", host = "bar5", side = "BOTTOM", console = true, named = true, kind = "attached" },
	{ part = "targettarget", host = "target", side = "BOTTOM" },
	{ part = "info2", host = "chat", side = "BOTTOM", made = true },
	{ part = "info", host = "meter", side = "BOTTOM", made = true },
}
-- The part that stands where the stack under it fits, and the record its place is kept under.
local LEAD, PLACE = "bar1", "place"

---------------------------------------------------------------------------
-- Pieces
---------------------------------------------------------------------------

local function Known(v) return v ~= nil and not issecretvalue(v) end

-- Up: made, not put away, its switch on, shown (`comes`: shown or not).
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
		-- (A game frame by the frame itself: the piece that adopted it, whatever its id.)
		local name = id:match("^game%.(.+)$")
		local frame = name and rawget(_G, name)
		local box = HUD.Find(id) or (type(frame) == "table" and HUD.Adopted(frame)) or nil
		local comes = COMES[part]
		if Up(box, comes ~= nil and comes()) then return box end
	end
	return nil
end

-- Whether a piece is one of a part's, shown or not: what a dock it stands in is read by. (D.Piece asks which piece
-- stands for a part now, to dock it; a piece hidden for a moment, as Edit Mode opens, is still the one docked.)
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

-- Parts that keep the plan's kind on any side of their host while their owner says so: part -> fn() -> bool.
local racked = {}
function D.Racked(part, fn) racked[part] = fn end

-- The plan's entry for the dock a piece stands in now, nil where the plan has no such dock.
-- On the plan's side only: a side bar stood as a row over the main bar is no flyout. One in a rack is, on any side.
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

-- The kind the plan gives a piece's dock to the host it stands docked to now, nil where the plan has no such dock.
function D.Kind(box)
	local entry = Entry(box)
	return entry and entry.kind or nil
end

-- Whether the plan says the piece reads as a part of its own beside the host it stands docked to now.
function D.Apart(box)
	local entry = Entry(box)
	return entry ~= nil and entry.apart == true
end

-- The same of a seat it is tried in, docked to `host` (a drag: asked each frame, so only the plan's `apart` docks
-- are looked at).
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

-- The game's own pieces are left alone for a character that chose the game's look.
local function GameLook()
	local setup = Shy.Setup
	return setup ~= nil and setup.Preset and setup.Preset() == "game"
end

-- Where the game's layout has a game piece: at the game's own place (a preset can't be moved).
local function GameHome(box)
	local theirs = HUD.Theirs
	if not (theirs and theirs.AtHome and theirs.Preset) then return true end
	return theirs.Preset() or theirs.AtHome(box)
end

---------------------------------------------------------------------------
-- What is kept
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

-- The record of the layout you're on: part -> the piece's id it was settled for.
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

-- Whether a piece's dock is the console's own, as a layout wrote it, not one you made: kept in the piece's entry, so
-- it goes and comes back with the dock (a layout tried and let go of puts the entries back). Any dock written again
-- by hand drops it (Hand.Write).
function D.Planned(box)
	local saved = box and box.id and Saved(box)
	return type(saved) == "table" and saved.planned == true
end
function D.MarkPlanned(box)
	local saved = box and box.id and Saved(box)
	if type(saved) == "table" and saved.dockTo then saved.planned = true end
end

-- Ours to move: as setup left it. `place`: the spot this plan gave it, which counts as its home. `game`: a game
-- piece the console docks, where the console's own layout placed it.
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
-- The plan, worked out
---------------------------------------------------------------------------

-- Whether an entry is asked for: every entry but a named one without `only`; with it, only[part] = true takes the
-- plan's usual entry for the part, and only[part] = a host's part takes the named entry to that host.
local function Wanted(entry, only)
	if not only then return not entry.named end
	local want = only[entry.part]
	if entry.named then return want == entry.host end
	return want == true
end

-- Each dock due now: { entry, piece, host }. Settled parts (kept for the same piece) and pieces that aren't free are
-- told in `settle` (part -> id) so a write can keep them. `only`: the console's docks (part -> true, the host part
-- of a named entry, or a dock of the console's own: { host = part, side = side, level = edge }), pieces of ours alone,
-- whatever the record says; without it the console's layout has none.
local function Due(list, entry, set, settle, only)
	local piece = not entry.made and (only or not entry.console) and D.Piece(entry.part)
	if piece and only and piece.foreign and not entry.game then piece = nil end
	local host = piece and D.Piece(entry.host)
	if host and (only or set[entry.part] ~= piece.id) then
		if HUD.HostOf(piece) == host or not Free(piece, nil, only ~= nil and entry.game) or HUD.Refused(piece, host) then
			-- (Docked as the console asks already: its dock, marked the console's.)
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
			Due(list, { part = part, host = want.host, side = side, level = want.level, console = true,
				kind = (side == "LEFT" or side == "RIGHT") and "flyout" or "attached" }, set, settle, only)
		end
	end
	return list
end

-- The parts docked under `part`, one under the next, as the plan has them: the pieces up for them.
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

-- Where the lead part stands so the stack under it fits: across the screen's middle, the stack a seam off its foot.
-- Its spot in its own units (HUD.SetSpot), or nil where it stands there already or isn't ours to move.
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

-- A piece docked over or under another stands in its middle, or flush with the edge its entry names.
local function Middle(piece, host, side, level)
	if side ~= "TOP" and side ~= "BOTTOM" then
		-- (Beside it: flush with the edge its entry names.)
		if level then HUD.StickAt(piece, 0, level) end
		return
	end
	if level then
		HUD.StickAt(piece, 0, level)
		return
	end
	local _, _, hw = Rect(Face(host))
	local _, _, w = Rect(Face(piece))
	if not (hw and w) or math.abs(hw - w) < K.hair then return end
	HUD.StickAt(piece, (hw - w) / 2, "LEFT")
end

-- Writes what is due on the layout you're on. keep: a copy of every entry it changes is kept to be put back.
-- only: the console's docks alone (part -> true), whatever the record says (D.Console).
-- fresh: every dock and place of the plan is due, whatever the record says, Edit Mode open or not (D.Reset).
function D.Apply(keep, only, fresh)
	-- (The console lays its bars with setup open: only a fight and Edit Mode hold its own docks.)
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
	if spot then
		HUD.SetSpot(spot.box, spot)
		set.spot = { id = spot.id, x = spot.x, y = spot.y }
		set[PLACE] = spot.id
		n = n + 1
	end
	for _, d in ipairs(docks) do
		local ok = HUD.DockTo(d.piece, d.host, d.entry.side)
		if ok then
			-- (The console's own dock, marked so it is let go of when a layout has none such: D.Planned.)
			if only then D.MarkPlanned(d.piece) end
			Middle(d.piece, d.host, d.entry.side, d.entry.level)
			set[d.entry.part] = d.piece.id
			n = n + 1
		end
	end
	for part, id in pairs(settle) do set[part] = id end
	if keep and n > 0 then Book().undo = before end
	return n
end

-- The layout as it was before the update: each entry it changed put back, and its record. This update is asked for no
-- more, and no layout is pre-set after it.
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
-- When
---------------------------------------------------------------------------

-- Pre-set as layouts come: a character set up from this release on, or one that took the update.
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
	-- (What it asked is kept with the record, so Edit Mode's Reset asks the same.)
	local set = Set(true)
	if set then set.asked = Shy.CopyTable(only) end
	return D.Apply(false, only)
end

-- The plan leaves these parts as they stand on the layout you're on: kept as settled, never docked or placed by it
-- later (the bars of ours taking the game's own layout's places). `place`: the lead part's spot too.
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

-- Edit Mode's Reset, once every piece's entry was dropped: the plan's docks and the lead's place written again on
-- the layout you're on, Edit Mode open or not. In the console, the docks the console wrote there (its record).
-- Elsewhere, the plan's, for a character that has them. Returns how many were written.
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

-- The panel's Reset place on one piece: the docks the layout gives it written again, as D.Reset does for every piece.
-- True when one was written.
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

-- The update card's job: a character set up before is offered the docks of the layout it is on.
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

-- The card's words for n pieces.
function D.Words(n)
	if n == 1 then return "One piece can dock to its neighbour and move with it. Anything you moved stays put." end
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

-- A setup just saved has the newest plan: its layouts are pre-set as they come.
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
