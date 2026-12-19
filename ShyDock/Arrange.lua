-- Homes for the HUD boxes while the console layout is active. A home is a
-- box's default position; a box the player moved is never touched.
--
-- DECK boxes stack on the deck's base (Deck.lua) in the system column at the
-- top right: the map, the deck docked under it (Shy.HUD.Docks), the menu docked
-- under the deck and the objectives under them, down to the console. The map is
-- the column's host: a size in the deck stacks the deck again, never moves the map.
-- With no minimap panel the deck stands on the stack over chat's outer end.
-- HOMES places the rest.
-- Everything applies live, and every state matches what a reload would give.
-- Homes aren't saved by the HUD, so they are set again at login, on layout
-- events and for boxes created later. Secure boxes wait for combat to end.

local ADDON, ns = ...
local T = ns.T
local HUD = Shy.HUD
local Placed = ns.Placed   -- (placed, or docked by hand: left where you put it)

local A = {}
ns.Arrange = A
A.DECK_LEAST = ns.Parts.DECK_LEAST   -- the least height a box docked in the deck is given

local GAP = ns.Console.SEAM

-- Box ids stacked in the deck, floor up (the deck stands under the minimap).
local DECK = { "shyquest", "shy.party" }
-- Box ids the deck holds by their switch: the folding one's is its header, each other's an entry in the header's
-- menu. ShyXP's stats stand in no deck: their switch is the level a deck box shows for them (ShyQuest's strip).
local TABS = { "shyquest", "shyxp", "shy.party" }

-- The top left's column: a farming session (ShyFarm) tight in the corner where how to play stands, and how to
-- play (ShyCore's keys guide) under it while the session shows; with none, how to play has the corner (its own
-- home). In a raid on a classic layout the raid's frames hang from the corner (Layout.lua's GroupAt; the game's
-- party frames too, while they are the ones in use): how to play stands under them, and the session doesn't show.
local FARM, HOW = "shyfarm", "shy.keys.guide"
local TOP_LEFT = ns.Parts.TOP_LEFT   -- how to play's own home, the corner both share

-- ShyThreat's meter while it is on: its piece for the plan (Parts.lua), else nil.
local ThreatPiece = ns.Parts.ThreatPiece

-- The column's top (an offset from the screen's top): the corner, or under the group's frames hanging from it. The
-- corner starts under the bars stacked on the screen's top edge (now.topStack).
local function ColumnTop(g, now)
	-- A layout with your frames or your group in the corner (Console.ROLE): under your frames there, and under
	-- your group while you are in one.
	local role = g and now and g.role
	local corner = TOP_LEFT.y - (now and now.topStack or 0)
	-- (The map in the corner, the layout's map = "west": under it and what is docked to its foot.)
	local map = role and role.map == "west" and g.low or nil
	if role and (role.frames == "corner" or role.group.corner or map) then
		local plan = ns.Parts.Role(g, now, ns.Layout.Fighting(now))
		local foot = now.height + corner + GAP
		if map then foot = math.min(foot, map[2] - (now.mapStack or 0)) end
		if role.frames == "corner" then foot = math.min(plan.focus[2], plan.targettarget[2]) end
		if role.group.corner and IsInGroup() then foot = math.min(foot, plan.group[2], plan.partyAt[2]) end
		return foot - now.height - GAP
	end
	if not (now and now.raiding and not (g and g.role)) then return corner end
	local frame = IsInRaid() and _G.CompactRaidFrameContainer or _G.PartyFrame
	-- (ShyFrames' own raid stands in the game's place.)
	local frames = Shy.addons.Frames
	if IsInRaid() and frames and frames.RaidOn and frames:RaidOn() then frame = HUD.Find("shyframes-raid") end
	if not frame then return corner end
	local _, bottom = ns.Console.Rect(frame)
	if not bottom then return corner end
	return math.min(corner, bottom - UIParent:GetHeight() - GAP)
end

local function FarmAt(g, now)
	return "TOPLEFT", "TOPLEFT", TOP_LEFT.x, ColumnTop(g, now)
end
local function HowAt(g, now)
	local top = ColumnTop(g, now)
	local farm = HUD.Find(FARM)
	if farm and farm:IsShown() and not Placed(farm) then
		top = top - farm:GetHeight() * farm:GetScale() - GAP
	elseif top == TOP_LEFT.y then
		return nil   -- its own home, the corner (with nothing stacked on the screen's top edge)
	end
	return "TOPLEFT", "TOPLEFT", TOP_LEFT.x, top
end

-- The threat meter's slot in the layout in use, and the most rows it shows there: a meter window standing on the
-- damage meter in a classic layout (Parts.lua, P.Threat), by your target in one by role (P.Role). Returns
-- l, b, r, t, rows; nil while ShyThreat is off.
local function ThreatSlot(g, now)
	local piece = ThreatPiece()
	if not piece then return nil end
	if g.role then
		local plan = ns.Parts.Role(g, now, ns.Layout.Fighting(now), piece)
		local r = plan.threat
		return r[1], r[2], r[3], r[4], plan.rows
	end
	return ns.Parts.Threat(g, now, piece)
end

-- The pings and markers' home, a piece of their own: by role, by your target's frames (Parts.lua, P.StripHome);
-- in a classic layout a seam off the cooldown manager's plate on the side the tracked bars aren't (Layout.lua's
-- c.barsSide), standing on its foot. Returns a point, or nil.
local function StripAt(g, now)
	g = g or ns.Console.Build(now)
	local c = ns.Layout.Cockpit(now)
	if g.role then
		local size = ns.Parts.StripSize()
		local plan = size and ns.Parts.Role(g, now, ns.Layout.Fighting(now), ThreatPiece(), size)
		local r = plan and plan.strip
		if r then return "BOTTOMLEFT", "BOTTOM", r[1], r[2] end
		return nil
	end
	local plate = c.rects.box
	if c.barsSide == "right" then return "BOTTOMRIGHT", "BOTTOM", plate[1] - ns.Console.SEAM, plate[2] end
	return "BOTTOMLEFT", "BOTTOM", plate[3] + ns.Console.SEAM, plate[2]
end

-- The minimap column: the deck under the panel (and the rows under it: the micro
-- menu and the bag bar) at the panel's width, the objectives tracker under that.
-- ShyQuest adopts the tracker into the HUD; its art's overhang is Shy.wings.tracker.
local COLUMN_GAP = ns.Console.SEAM
local TRACKER = "shyquest-tracker"
local LIST = "shyquest-objectives"   -- ShyQuest's own tracker: it hangs where the game's would
local List

-- Loot: the loot rolls' piece (ShyCore's Frames.lua stands the game's rolls in it) and the game's loot window,
-- beside your character's room (Parts.lua, P.Loot). The window is seated only while it comes up where the game's
-- layout keeps it: never at the cursor (the game's own setting) or with a gamepad, nor once you moved it in the
-- game's Edit Mode. Sizes in UIParent units, kept tables filled again.
local LOOT = { rolls = {}, loot = {}, top = {}, s = {}, setting = "lootundermouse" }
A.Loot = LOOT   -- exposed for inspection

function LOOT.Frame() return rawget(_G, "LootFrame") end

function LOOT.Seatable()
	local frame = LOOT.Frame()
	if not (frame and HUD.Adopted(frame)) then return false end
	if C_CVar.GetCVarBool("lootUnderMouse") or InputUtil.IsGamepadUIEnabled() then return false end
	return frame:IsInDefaultPosition()
end

-- How far the window's header stands up past the frame's top (ShySkin's window head, the look's growth).
function LOOT.Rise()
	return Shy.UI.HeadGrowFor(Shy.UI.HEAD.window)
end

function LOOT.Plan(g, now)
	local F = HUD.Frames
	local box = F and F.ROLLS and HUD.Find(F.ROLLS.id)
	local rolls, loot
	if box then
		local k = box:GetScale()
		rolls = LOOT.rolls
		rolls[1], rolls[2], rolls[3] = box:GetWidth() * k, F.RollPitch() * k, F.ROLLS.frames
	end
	if LOOT.Seatable() then
		local frame, k = LOOT.Frame(), LOOT.Frame():GetScale()
		loot = LOOT.loot
		loot[1], loot[2] = frame:GetMaxPossibleWidth() * k, frame:GetPanelMaxHeight() * k + LOOT.Rise()
	end
	if not (rolls or loot) then return nil end
	local s, skin, farm = LOOT.s, Shy.addons.Skin, Shy.addons.Farm
	s.deck, s.arrange = T.db.deck, T.db.arrange
	s.top = Shy.Top and Shy.Top.Plan(true, LOOT.top) or nil
	s.stand = skin and skin.StandPiece and skin:StandPiece() or nil
	s.threat = ThreatPiece()
	s.farm = farm and farm.Piece and farm:Piece() or nil
	return ns.Parts.Loot(g, now, ns.Layout.Fighting(now), s, rolls, loot)
end

-- The rolls' piece: beside your character, standing on its foot. Returns a point, or nil.
function LOOT.RollsAt(g, now)
	local plan = LOOT.Plan(g, now)
	local r = plan and plan.rolls
	if r then return "BOTTOMLEFT", "BOTTOM", r[1], r[2] end
	return nil
end

-- The loot window at its place in the plan (nil: given back to the game).
function LOOT.Seat(plan)
	local frame = LOOT.Frame()
	local box = frame and HUD.Adopted(frame)
	if not box then return end
	local r = plan and plan.loot
	if r and LOOT.Seatable() then
		local x, y = r[1], r[4] - LOOT.Rise()
		local was = box.given
		if not (was and was[1] == "TOPLEFT" and was[2] == "BOTTOM" and was[3] == x and was[4] == y) then
			HUD.SetHome(box, { "TOPLEFT", "BOTTOM", x, y })
		end
		LOOT.seated = true
	elseif LOOT.seated then
		LOOT.seated = false
		if box.given then HUD.SetHome(box, nil) end
	end
end

-- By box id, in stacking order from the wing up:
--   at(g, now)   position: box point, screen point, x, y
--   piece        part of the cockpit while `at` returns a slot: docked there with no mover of
--                its own (HUD.SetStill), so it only moves with the cockpit. With no slot the
--                box goes back to its own addon's home, or to `home(g)` when it has one.
--   follows      a piece of its own by the cockpit (not in it): a mover of its own, its home `at` following
--                the cockpit as it moves (Free); while `joins()` says so, a piece of the cockpit at `bay`
--   stack        height reserved in the stack above the chat wing
--   alone        box id that must exist for `stack`; else `at` is used
local HOMES = {
	{ id = "shyrogue-combo",   -- 112 x 14, half out of the cockpit's top edge, at the vessel's size
		piece = true,
		at = function(_, now)
			local c = ns.Layout.Cockpit(now)
			local slot = c.rects.blades
			if slot then return "BOTTOMLEFT", "BOTTOM", slot[1], slot[2], c.scales.blades end
		end },
	{ id = ns.Parts.STRIP_ID,   -- the pings and markers: a piece of their own, never in the cooldown manager (StripAt)
		follows = true,
		at = function(g, now) return StripAt(g, now) end,
		-- Joined to the plate (a setting): in its bay at the plate's end, which grows under it while it is up
		-- (Layout.lua's Bay), a piece of the cockpit.
		joins = function() return T.db.joined end,
		bay = { at = function(_, now)
			if not ns.Cockpit.rect then return nil end
			local bay = ns.Layout.Cockpit(now).strip
			return "BOTTOMLEFT", "BOTTOM", bay.left, bay.bottom
		end } },
	{ id = "shyskin.durability",   -- the armor stand: a seam left of the minimap column's head (Parts.lua, P.Stand)
		at = function(g, now)
			local box = HUD.Find("shyskin.durability")
			local scale = box:GetScale()
			local _, _, r, t = ns.Parts.Stand(now, box:GetWidth() * scale, box:GetHeight() * scale, g, ThreatPiece(),
				g and g.role and ns.Layout.Fighting(now) or nil)
			return "TOPRIGHT", "BOTTOM", r, t
		end },
	{ id = "shywarrior-shout",   -- a shout that stands on no button: centered over the cockpit's plate
		at = function(_, now)
			if not ns.Cockpit.rect then return "CENTER", "CENTER", 0, -140 end
			local plate = ns.Layout.Cockpit(now).rects.box
			return "BOTTOM", "BOTTOM", (plate[1] + plate[3]) / 2, plate[4] + 3 * GAP
		end },
	{ id = "shythreat",   -- a meter window on the damage meter at its width, growing up; by role, by your target
		at = function(g, now)
			local l, b, r, t = ThreatSlot(g, now)
			if not l then return nil end
			if g.role then return "TOPLEFT", "BOTTOM", l, t end
			return "BOTTOMRIGHT", "BOTTOM", r, b
		end,
		width = function(g, now)
			local l, _, r = ThreatSlot(g, now)
			return l and r - l or nil
		end },
	{ id = "shybuffs-shelf",   -- ShyBuffs' rows: by the column's head while the map stands low (else they dock to the map)
		at = function(_, now)
			if not (now and now.low and T:MapLow()) then return nil end
			local C = ns.Console
			return "TOPRIGHT", "TOPRIGHT", -(C.CORNER + now.map.width + C.SEAM), -C.CORNER - (now.topStack or 0)
		end },
	{ id = "game.GroupLootContainer", at = function(g, now) return LOOT.RollsAt(g, now) end },   -- the loot rolls (LOOT)
	{ id = FARM, at = FarmAt },   -- the top left's corner (ShyFarm's session)
	{ id = HOW, at = HowAt },     -- how to play: under the session while it shows, else its own corner
	{ id = "shyrogue-poisons", stack = 134 },
	{ id = "shyrogue-lockboxes", stack = 90 },
	{ id = "shyxp", stack = 150,                   -- last, so its reserved height costs nothing while hidden
		alone = "shyquest", at = function() return "TOPRIGHT", "TOPRIGHT", -310, -230 end },
}

local original = setmetatable({}, { __mode = "k" })   -- box -> the home its own addon gave it
local watched = setmetatable({}, { __mode = "k" })    -- deck boxes hooked for OnShow/OnHide/OnSizeChanged
-- box -> its height in the deck as the last pass stacked it, false while it showed none (Deck). Only the deck's boxes.
local summed = setmetatable({}, { __mode = "k" })
-- box -> { the width it asked for of its own (HUD.OwnWidth, false for none), its width } as the last pass stacked it.
-- The deck's boxes.
local summedWide = setmetatable({}, { __mode = "k" })
local waiting, soon
-- The last arranges, for finding faults (/shy dock arranges): what asked, whether the plan was made new and by what it
-- read, what it made and how long it took. Its rows are kept and written over.
local Log = { MOST = 40, n = 0, rows = {} }
A.log = Log
function Log.Put(why, plan, kb, ms)
	Log.n = Log.n + 1
	local i = (Log.n - 1) % Log.MOST + 1
	local row = Log.rows[i] or {}
	Log.rows[i] = row
	row.at, row.why, row.plan, row.kb, row.ms, row.what = GetTime(), why, plan, math.max(0, kb), ms, Log.what
	Log.what = nil
end
-- A closure that asks with a reason: for hooks and callbacks that hand Soon their own arguments.
function Log.Asks(why)
	return function() A.Soon(why) end
end
local room   -- tracker height last set here (see Tracker); nil while Blizzard owns its height
local theirs -- tracker height Blizzard last set, restored by LetGo
local fitted = setmetatable({}, { __mode = "k" })     -- box -> its width before the column resized it
local loose  -- the tracker's screen clamp is off (see Clamp)

-- Blizzard keeps resetting the tracker to its Edit Mode height, in combat too
-- (see Tracker). Clamped to the screen, a tracker too tall for its room is
-- pushed up over the deck. So while its height is set here the clamp is off:
-- too tall, it runs off the bottom of the screen instead. Never call while Held.
local function Clamp(tracker, on)
	if on == not loose then return end
	loose = not on
	tracker:SetClampedToScreen(on)
end

-- The tracker can't be touched in combat while it is protected, which it is
-- only while something secure is parented to it (its own quest item buttons aren't).
local function Held(tracker)
	return InCombatLockdown() and tracker:IsProtected()
end

-- Hand the tracker back to Blizzard: its own anchors and its own height. Waits while Held.
local function LetGo()
	local tracker = HUD.Find(TRACKER)
	if not tracker or not (room or tracker.given) then
		room = nil
		return
	end
	if Held(tracker) then
		waiting = true
		return
	end
	room = nil
	if tracker.given then HUD.SetHome(tracker, nil) end
	if theirs and math.abs(tracker:GetHeight() - theirs) > ns.Console.HAIR then tracker:SetHeight(theirs) end
	Clamp(tracker, true)
end

-- Give deck boxes and the deck their own widths back.
local function Unfit()
	for box, width in pairs(fitted) do
		fitted[box] = nil
		HUD.Fit(box, width, true)
	end
	ns.Deck.Fit(ns.Console.DECK)
end

local function Same(a, b)
	return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end

-- Whether a box's home is already point, to, x, y (nothing made to ask).
local function Has(box, point, to, x, y)
	local p = box.defaultPoint
	return p ~= nil and p[1] == point and p[2] == to and p[3] == x and p[4] == y
end

-- Returns false when the player has placed the box. scale: the size the home comes at (a cockpit piece's).
-- A placed box is given its home all the same (it stays where the player has it): let go of within
-- reach of it, Shy.HUD puts it back, and it is arranged again. A home is made only when it moves.
local function Home(box, scale, point, to, x, y)
	if box.foreign then return false end
	original[box] = original[box] or box.defaultPoint
	if not Has(box, point, to, x, y) or box.givenScale ~= scale then HUD.SetHome(box, { point, to, x, y }, scale) end
	return not Placed(box)
end

-- Restore the home the box's own addon gave it.
local function GiveBack(box)
	local point = original[box]
	if not point then return end
	original[box] = nil
	HUD.SetDocked(box, false)
	HUD.SetCarried(box, false)
	HUD.SetStill(box, false)
	-- (A box that follows what it stands by takes its own home again, as that stands now.)
	if box.followFn then HUD.SetHome(box, nil)
	elseif not Same(box.defaultPoint, point) then HUD.SetHome(box, point) end
end

-- A cockpit piece (see HOMES). g: the console's plan, for a piece with a home outside the cockpit.
-- While the cockpit is taken apart (Pieces.lua) a piece keeps a mover of its own.
local function Piece(box, def, now, g)
	local point, screenPoint, x, y, scale = def.at(nil, now)
	if not point then
		if def.home and g then
			HUD.SetDocked(box, false)
			HUD.SetStill(box, false)
			Home(box, nil, def.home(g))
		else
			GiveBack(box)
		end
		return
	end
	local apart = ns.Pieces ~= nil and ns.Pieces.Apart()
	HUD.SetStill(box, not apart)   -- still: also drops any saved position
	Home(box, scale, point, screenPoint, x, y)
	HUD.SetDocked(box, true)
end

-- A piece of its own that stands by the cockpit (`follows`, see HOMES): never docked in it, a mover of its own, its
-- home following the cockpit as it moves or changes shape; a place the player gave it stands. g: the console's
-- plan, or nil to make it.
local function Free(box, def, now, g)
	-- Joined, in the plate's bay while the plate is up; with the plate down, at its own home meanwhile.
	if def.joins and def.joins() and def.bay.at(g, now) then return Piece(box, def.bay, now, g) end
	HUD.SetDocked(box, false)
	HUD.SetStill(box, false)
	local point, to, x, y = def.at(g, now)
	if not point then return GiveBack(box) end
	Home(box, nil, point, to, x, y)
end

-- The rows of the system column (the micro menu's frame and the bag bar): each is the game's frame adopted
-- into the HUD (ShyCore's Frames.lua), unless the player placed it. They stand in the menu, one HUD box
-- of their own (Drawers.lua's, MENU) holding the drawer's pull and the tray: its home is a seam under
-- `under` (the deck's foot, or nil for the map's), sized to the column where Edit Mode's sliders leave a
-- row wider (Console.Column). The player can drag the menu like any other piece, snapping to what is on
-- the screen; let go of near its home it docks there again. The rows are given homes in the box wherever
-- it stands (anchored to it while it is dragged), and carried by it: no mover of their own. While the
-- drawer is tucked the box is the pull alone and the rows are parked: at their place but PARKED small,
-- so nothing nobody can see takes a click over what the tray slides out over; the drawer's coming out
-- brings them back (Drawers.lua asks, through A.Apply). Returns the plan's column while the menu is
-- docked, else nil (none, or the player has it elsewhere: the column keeps no room for it). A.menu: the
-- menu's box with the bay (the tray under the pull) and the pull, as { left, bottom, right, top } from the box's
-- top right in its own units (A.Live reads them on the screen), and whether the player placed it;
-- A.parked: whether the rows are parked.
local ROWS = { { "MicroMenuContainer", "menu" }, { "BagsBar", "bags" } }
local PARKED = 0.05
local MENU = "shydock-menu"
local rowsGiven = setmetatable({}, { __mode = "k" })   -- box -> given a home here
-- What a pass over the rows writes into: A.menu and its rects, a row's rect for the moment, the rows homed.
local rowsHeld = { menu = {}, pull = {}, bay = {}, rel = {}, kept = setmetatable({}, { __mode = "k" }), full = {}, column = {},
	ask = {}, rows = {}, boxes = {}, panel = { map = {} }, PANEL = {}, stack = {}, foot = {} }
-- What Console.Column is asked of the rows: the plan's own measures, `column` for the rows (kept, written afresh).
function rowsHeld.Ask(now, column)
	local ask = rowsHeld.ask
	ask.screen, ask.height, ask.map, ask.column = now.screen, now.height, now.map, column
	ask.drawer, ask.tucked, ask.right, ask.topStack = now.drawer, now.tucked, now.right, now.topStack
	return ask
end
rowsHeld.PANEL.__index = function(_, key) return rowsHeld.under[key] end
setmetatable(rowsHeld.panel, rowsHeld.PANEL)
-- What hangs on the piece in your hand (hang.Pick, below), and where each follower stood off what it hangs on as the
-- last pass left it: a row off the menu's top right, a box of the deck off the deck's foot.
local hang = { n = 0, rowX = setmetatable({}, { __mode = "k" }), rowY = setmetatable({}, { __mode = "k" }),
	deck = setmetatable({}, { __mode = "k" }) }

local function RowBox(name)
	local frame = _G[name]
	local box = frame and HUD.Adopted(frame)
	if box and not Placed(box) then return box end
end

-- No menu box: it goes from the screen (layout mode too).
local function MenuGone()
	local had = A.menu ~= nil
	A.menu, A.parked = nil, false
	local box = HUD.Find(MENU)
	-- (Gone already: nothing to tell.)
	if box and (had or box:IsShown()) then HUD.Update(box) end
end

local function RowsBack()
	for box in pairs(rowsGiven) do
		rowsGiven[box] = nil
		HUD.SetCarried(box, false)
		if box.given then HUD.SetHome(box, nil) end
	end
	MenuGone()
end

-- A rect kept from the menu box's top right in its own units, on the screen now (UIParent units): docked,
-- from its home (exact, whenever it is asked); placed or dragged, from where the frame stands. nil while
-- the box can't be read.
function A.Live(rel)
	local box = A.menu and A.menu.box
	if not (box and rel) then return nil end
	local k = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local right, top
	-- (At its home, or under the deck at the deck's: where the plan puts it. Under a deck you moved or hold, under the
	-- quests, placed or in your hand: where it stands.)
	local by = HUD.Docked(box) and box.dockedBy
	local planned = not by or (by == ns.Deck.base and not Placed(by) and not HUD.IsDragging(by))
	if not A.menu.placed and not HUD.IsDragging(box) and planned then
		local p = box.defaultPoint
		right, top = UIParent:GetWidth() + p[3], UIParent:GetHeight() + p[4]
	else
		right, top = box:GetRight(), box:GetTop()
		if right == nil or top == nil then return nil end
		right, top = right * k, top * k
	end
	return right + rel[1] * k, top + rel[2] * k, right + rel[3] * k, top + rel[4] * k
end

-- A row the player has elsewhere keeps its home, where it would stand with the others: let go of within
-- reach of it (Shy.HUD), it is a row of the tray again. kept: box -> true for the rows homed in the tray;
-- every other row's home is dropped.
local function RowsAway(now, under, kept)
	local half, H = now.screen / 2, now.height
	local full
	for _, def in ipairs(ROWS) do
		local frame = _G[def[1]]
		local box = frame and HUD.Adopted(frame)
		if box and not kept[box] and now.column[def[2]] and Placed(box) then
			full = full or ns.Console.Column(rowsHeld.Ask(now, now.column), under, true, rowsHeld.full)
			local rect = full[def[2]]
			local x, y = rect[3] - half, rect[4] - H
			local was = box.given
			if not (was and was[1] == "TOPRIGHT" and math.abs(was[3] - x) < ns.Console.SAME and math.abs(was[4] - y) < ns.Console.SAME) then
				HUD.SetHome(box, { "TOPRIGHT", "TOPRIGHT", x, y })
			end
			HUD.SetCarried(box, false)
			rowsGiven[box] = true
			kept[box] = true
		end
	end
	for box in pairs(rowsGiven) do
		if not kept[box] then
			rowsGiven[box] = nil
			HUD.SetCarried(box, false)
			if box.given then HUD.SetHome(box, nil) end
		end
	end
end

-- The column's plan on the minimap's panel (ShySkin's): the rows' tray as wide as the panel and its right edge on the
-- panel's, as the deck and the objectives stand. (A copy of `now`: the plan itself stays the layout's.)
local function OnPanel(now, left, right)
	-- (By how far in from the screen's right edge it stands: the same whatever width the plan was taken at. The rest
	-- read through to the plan itself, what it works out as asked included.)
	-- (One table, kept: asked again, it is written afresh.)
	local panel = rowsHeld.panel
	rowsHeld.under = now
	panel.map.width, panel.map.height = ns.Console.DECK, now.map.height
	panel.right = now.screen / 2 - (UIParent:GetWidth() - right)
	return panel
end

local function RelRect(rect, right, top, into)
	into = into or {}
	into[1], into[2], into[3], into[4] = rect[1] - right, rect[2] - top, rect[3] - right, rect[4] - top
	return into
end

local function Rows(now, under)
	local menu = HUD.Find(MENU)
	local rows, boxes = wipe(rowsHeld.rows), wipe(rowsHeld.boxes)
	for _, def in ipairs(ROWS) do
		local box = now.column[def[2]] and RowBox(def[1])
		if box then rows[def[2]], boxes[def[2]] = now.column[def[2]], box end
	end
	if next(rows) == nil or not menu then
		RowsAway(now, under, wipe(rowsHeld.kept))
		MenuGone()
		return nil
	end
	local column = ns.Console.Column(rowsHeld.Ask(now, rows), under, true, rowsHeld.column)
	local parked = ns.Drawers ~= nil and ns.Drawers.Parked() == true
	local half, H = now.screen / 2, now.height
	-- The menu's home: the tray's top right (the pull's top with a drawer). Tucked it is the pull alone, so
	-- what is arranged round it lines up with what shows; out (or being arranged) the pull and the tray.
	local right, top = column.right, column.pull and column.pull[4] or column.tray[4]
	local tall = (column.pull and now.tucked and not HUD.IsUnlocked()) and ns.Console.PULL or top - column.tray[2]
	-- Not while it is dragged, or carried under the quests you hold: given its home then, it would jump back to it
	-- under the mouse. Its rows hang on it for the drag, so the engine moves them as one.
	local towing = HUD.IsDragging(menu) or (HUD.Riding and HUD.Riding(menu))
	if not towing then
		HUD.Resize(menu, right - column.tray[1], tall)
		Home(menu, nil, "TOPRIGHT", "TOPRIGHT", right - half, top - H)
	end
	-- One table kept for the menu, updated in place so an unchanged pass allocates nothing.
	local had = A.menu
	local held = rowsHeld.menu
	held.box, held.placed = menu, Placed(menu)
	held.pull = column.pull and RelRect(column.pull, right, top, rowsHeld.pull) or nil
	A.menu = held
	if not had or not menu:IsShown() then HUD.Update(menu) end
	-- The rows in the box as it stands: their homes follow it; while it is dragged they hang on it.
	local k = menu:GetScale()
	local uiW, uiH = UIParent:GetWidth(), UIParent:GetHeight()
	wipe(A.rowFit)
	for key, box in pairs(boxes) do
		local rel = RelRect(column[key], right, top, rowsHeld.rel)
		local fit = column.scale[key] * k
		A.rowFit[box] = math.abs(fit - 1) > ns.Console.EPS and fit or false
		local scale = parked and PARKED or (math.abs(fit - 1) > ns.Console.EPS and fit or nil)
		local _, _, r, t = A.Live(rel)
		if not r then r, t = column[key][3] + half, column[key][4] end
		hang.rowX[box], hang.rowY[box] = rel[3] * k, rel[4] * k
		if towing then
			local own = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
			HUD.Attach(box, menu, "TOPRIGHT", "TOPRIGHT", rel[3] * k / own, rel[4] * k / own)
		else
			local px, py = r - uiW, t - uiH
			local was = box.given
			if not (was and was[1] == "TOPRIGHT" and math.abs(was[3] - px) < ns.Console.SAME and math.abs(was[4] - py) < ns.Console.SAME)
				or box.givenScale ~= scale then
				HUD.SetHome(box, { "TOPRIGHT", "TOPRIGHT", px, py }, scale)
			else
				HUD.Apply(box)   -- off the box it hung on while dragged, back on its home
			end
		end
		HUD.SetCarried(box, true)   -- the menu's mover moves it
		rowsGiven[box] = true
	end
	held.bay = RelRect(column.tray, right, top, rowsHeld.bay)
	local kept = rowsHeld.kept
	wipe(kept)
	for _, box in pairs(boxes) do kept[box] = true end
	RowsAway(now, under, kept)
	A.parked = parked
	if A.menu.placed then return nil end
	return column
end

-- The rows parked or brought back where they stand, as a fight begins or ends: their scale alone changes, so
-- that is all that is set. Nothing else on the screen is arranged again. (Anything more: A.Apply.)
A.rowFit = setmetatable({}, { __mode = "k" })   -- row box -> its scale in the column, unparked (false: none)
function A.Park()
	local menu = A.menu and A.menu.box
	if not menu or HUD.IsDragging(menu) then return A.Apply("menu parked") end
	local parked = ns.Drawers ~= nil and ns.Drawers.Parked() == true
	if parked == A.parked then return end
	for box, fit in pairs(A.rowFit) do
		if box.given then HUD.SetHome(box, box.given, parked and PARKED or fit or nil) end
	end
	A.parked = parked
end

function A.MenuPlaced()
	local menu = HUD.Find(MENU)
	return menu ~= nil and Placed(menu)
end

-- The racks' bars follow their docks (Rack.lua's Dock): one whose wing the player has moved out of its place
-- gets a home beside the action bars, through Shy.HUD (the bar is the game's, adopted by ShyCore's
-- Frames.lua; it is protected, so in a fight the move waits for the fight to end); back in its place, the
-- home is dropped and the bar is where the layout has it again. A bar the player placed is left alone.
local racksGiven = setmetatable({}, { __mode = "k" })   -- box -> given a home here

local function RacksBack(keep)
	local moved = false
	for box in pairs(racksGiven) do
		if not (keep and keep[box]) then
			racksGiven[box] = nil
			if box.given then HUD.SetHome(box, nil) end
			moved = true
		end
	end
	return moved
end

local racksKept = { keep = setmetatable({}, { __mode = "k" }), SIDES = { 1, -1 } }
local function Racks(g)
	local keep, moved = wipe(racksKept.keep), false
	if g.rack.kind == "rack" then
		for _, side in ipairs(racksKept.SIDES) do
			local bar = g.rack.rects[side] and ns.Layout.RackBar(side)
			local box = bar and HUD.Adopted(bar)
			if box and not Placed(box) then
				local dock = ns.Rack.Dock(g, side)
				if not dock.home then
					keep[box] = true
					local point, x, y = side > 0 and "BOTTOMLEFT" or "BOTTOMRIGHT", dock.inner, dock.bottom
					local was = box.given
					if not (was and was[1] == point and math.abs(was[3] - x) < ns.Console.SAME and math.abs(was[4] - y) < ns.Console.SAME) then
						HUD.SetHome(box, { point, "BOTTOM", x, y })
						moved = true
					end
					racksGiven[box] = true
				end
			end
		end
	end
	if RacksBack(keep) then moved = true end
	if moved then ns.Rack.Touch() end
end

-- Outside a layout of ours the game's layout, or yours, places the minimap and the side bars, and the game's own puts
-- them on the screen's edges. Where they touch an edge they step in to stand the console's corner inset off it (its
-- top, under the bars stacked there, and its right), as they do beside the objectives in a layout of ours: the
-- minimap's panel, and the side bars' racks (Rack.lua) round them, so nothing is cut by the screen. One you placed yourself stays; in Edit Mode they go
-- back to the game's anchors, to be moved as it has them, and step in again once it closes.
-- near: a side bar this close to the edge is one of its stack; least: a step any smaller isn't taken
local MARGIN = { bars = { "MultiBarRight", "MultiBarLeft" }, near = 60, least = 0.5, list = {} }
local marginGiven = setmetatable({}, { __mode = "k" })   -- box -> stepped in here
local function MarginsBack()
	local moved = false
	for box in pairs(marginGiven) do
		marginGiven[box] = nil
		if box.given then HUD.SetHome(box, nil) end
		moved = true
	end
	return moved
end
-- How far the game's own anchors have `frame` from where it stands (UIParent units), and whether that can be told.
-- Measured from there, not from where a step put it, so it steps back out as well as in: the bars on the screen's
-- top taken away, the map comes back up.
local function FromHome(frame)
	local box = HUD.Adopted(frame)
	if not box then return 0, 0, false end
	local dx, dy = HUD.HomeShift(box, true)
	if not dx then return 0, 0, false end
	return dx, dy, true
end
-- `frame` stood dx, dy off where the game's own anchors have it (UIParent units), by its top right corner (where they
-- can't be told: off where it stands). No step: back on its anchors. Never while it is in hand itself, or something
-- is sized: it stands where the mouse has it for now, and a home given from there would pull it back each frame
-- against the mouse (the column shook, looking for its place). Another piece carried (a bar tried on the screen's
-- top) is no matter: the map makes room as the bar is tried.
local function Step(frame, dx, dy)
	local box = HUD.Adopted(frame)
	if not box or Placed(box) then return end
	if HUD.IsDragging(box) or (HUD.InHand() and HUD.IsDragging(nil)) then return end
	local hx, hy, known = FromHome(frame)
	if math.abs(dx) < MARGIN.least and math.abs(dy) < MARGIN.least then
		if known and marginGiven[box] then
			marginGiven[box] = nil
			if box.given then HUD.SetHome(box, nil) end
		end
		return
	end
	local _, _, right, top = ns.Console.Rect(frame)
	if not right then return end
	local x, y = right + hx + dx - UIParent:GetWidth(), top + hy + dy - UIParent:GetHeight()
	local was = box.given
	if was and was[1] == "TOPRIGHT" and was[2] == "TOPRIGHT" and math.abs(was[3] - x) < MARGIN.least
		and math.abs(was[4] - y) < MARGIN.least then return end
	HUD.SetHome(box, { "TOPRIGHT", "TOPRIGHT", x, y })
	marginGiven[box] = true
end
local function Margins()
	if EditModeManagerFrame and EditModeManagerFrame:IsEditModeActive() then
		if MarginsBack() then ns.Rack.Touch() end
		return
	end
	local sw, sh, inset = UIParent:GetWidth(), UIParent:GetHeight(), ns.Console.CORNER
	-- The minimap: its panel (ShySkin's) or the game's cluster.
	local cluster = MinimapCluster
	if cluster then
		local skin = Shy.addons.Skin
		local _, _, right, top
		if skin and skin.MinimapPanel then _, _, right, top = skin:MinimapPanel() end
		if not right then _, _, right, top = ns.Console.Rect(cluster) end
		if right then
			local hx, hy = FromHome(cluster)
			right, top = right + hx, top + hy
			-- (Under the bars stacked on the screen's top too, as the map stands in a layout of ours.)
			local stack = HUD.Stacked(HUD.ScreenEdge("top"), "BOTTOM")
			Step(cluster, math.min(0, sw - inset - right), math.min(0, sh - inset - stack - top))
		end
	end
	-- The side bars at the right edge, together: as far in as the outermost needs, its rack's reach with it.
	local reach = ns.Racked() and ns.Console.PAD or 0
	local edge, near, n = nil, MARGIN.list, 0
	for _, name in ipairs(MARGIN.bars) do
		local bar = _G[name]
		local _, _, right = bar and ns.Console.Rect(bar)
		if right then right = right + FromHome(bar) end
		if right and right > sw - MARGIN.near then
			n = n + 1
			near[n] = bar
			edge = math.max(edge or right, right)
		end
	end
	for i = #near, n + 1, -1 do near[i] = nil end
	if edge then
		local dx = math.min(0, sw - inset - (edge + reach))
		for i = 1, n do Step(near[i], dx, 0) end
		if math.abs(dx) >= MARGIN.least then ns.Rack.Touch() end
	end
end

-- The deck's boxes their own again (no deck, or no layout of ours): undocked, so each wears its own panel, no longer
-- carried, and at the home their addon gave them.
local function DeckBack()
	Unfit()
	for _, id in ipairs(DECK) do
		local box = HUD.Find(id)
		if box then
			HUD.SetDocked(box, false)
			HUD.SetCarried(box, false)
		end
		if box and original[box] then
			local point = original[box]
			original[box] = nil
			if not Same(box.defaultPoint, point) then HUD.SetHome(box, point) end
		end
	end
end

local function Restore()
	DeckBack()
	for box in pairs(original) do GiveBack(box) end
	LetGo()
	List(nil)
	RowsBack()
	if RacksBack() then ns.Rack.Touch() end
	LOOT.Seat(nil)
end

-- A watched box shown or hidden: A.Stirred says when the column is arranged again. Sized: looked at the next frame,
-- once for every size it took in this one, and arranged only where a box of the deck is no longer as tall as it was
-- stacked (A.Sized). A hidden box's size changes nothing on the screen.
local function Watch(box)
	if watched[box] then return end
	watched[box] = true
	local id = tostring(box.id)
	local shown, hidden, sized = id .. " shown", id .. " hidden", id .. " sized"
	box:HookScript("OnShow", function() A.Stirred(box, shown) end)
	box:HookScript("OnHide", function() A.Stirred(box, hidden) end)
	box:HookScript("OnSizeChanged", function()
		if box:IsShown() then A.Sized(box, sized) end
	end)
end

-- ShySkin's minimap panel as left, bottom, right, top; nil without one.
-- The minimap's column: ShySkin's map panel, or the game's own minimap (its cluster: the map and its zone line) where
-- that stands, so the deck and the objectives hang under the map with either. Its left, bottom and right in UIParent
-- units; nil while neither can be told.
local function GameMap()
	local cluster = MinimapCluster
	if not cluster then return nil end
	local left, bottom, right, top = Shy.UI.ScreenRect(cluster)
	if not left then return nil end
	local dx, dy = HUD.HomeShift(HUD.Adopted(cluster))
	return left + dx, bottom + dy, right + dx, top + dy
end

-- With the map low (a layout's map = "low", Layout.lua's now.low) the column keeps the top right corner and hangs
-- under its head there: as wide as the column, as tall as what leads it (now.map: nothing, or your target's frames).
local function Head(now)
	if not (now and now.low) then return nil end
	local CORNER = ns.Console.CORNER
	-- (Under the bars stacked on the screen's top, as the corner's other pieces start: now.topStack.)
	local right, top = UIParent:GetWidth() - CORNER, UIParent:GetHeight() - CORNER - (now.topStack or 0)
	return right - now.map.width, top - now.map.height, right, top
end

-- The column hangs from this foot. Pieces stacked under the map (HUD.Stacked: ShyPanel's info bars docked there)
-- stand between the map and the column, so the foot is lowered by their height.
local function Panel(now)
	local left, bottom, right = Head(now)
	if left then return left, bottom, right end
	local skin = Shy.addons.Skin
	if skin and skin.MinimapPanel then left, bottom, right = skin:MinimapPanel(true) end
	if not left then left, bottom, right = GameMap() end
	if left and MinimapCluster then bottom = bottom - HUD.Stacked(HUD.Adopted(MinimapCluster), "BOTTOM") end
	return left, bottom, right
end

-- The map where a layout stands it (the plan's g.low: the bottom right corner, the floor's middle, or the top left
-- corner, where it hangs under its header as at the top right). Low, it turns
-- to stand over its header there (ShySkin), so where its cluster hangs from isn't known until it has: each pass moves
-- its home by how far the panel is off, and the next finds it there. In any other layout the game's layout has it again.
-- Sized by its handle it grows from where the plan holds it (BY: its foot's middle in the floor's middle, the corner
-- it stands in elsewhere), so let go it is already where the plan has it at that size. In your hand, or put somewhere
-- of your own, it is left alone: its home is only moved from where the home itself put it.
local lowMap = { tries = 0, MOST = 6, BY = { mid = "BOTTOM", west = "TOPLEFT" }, CORNER = "BOTTOMRIGHT" }
local function LowMap(now, g)
	local box = MinimapCluster and HUD.Adopted(MinimapCluster)
	local skin = Shy.addons.Skin
	-- (Without ShySkin's panel, the game's own cluster is read where it stands: GameMap.)
	local at = now and now.low and g and g.low
	if not (box and at) then
		if skin and skin.SizeMap then skin:SizeMap(nil) end
		if box and lowMap.given then
			HUD.HeldBy(box, nil)
			HUD.StandsUp(box, nil)
			HUD.SetHome(box, nil)
		end
		lowMap.given, lowMap.at, lowMap.tries = nil, nil, 0
		return
	end
	-- Which side its header is on is the layout's to say (its mapHead: "foot" or "top"), yours to move it or not: a
	-- map let go of a little off its place doesn't turn over. Unsaid, a map in the screen's lower half stands over
	-- its header.
	local role = ns.Console.ROLE[now.style]
	local side = role and role.mapHead
	local foot = side == "foot" or (side == nil and at[2] <= UIParent:GetHeight() / 2)
	HUD.StandsUp(box, foot)
	if (lowMap.held and HUD.InHand()) or Placed(box) then return end
	lowMap.held = nil
	local by = lowMap.BY[role and role.map] or lowMap.CORNER
	HUD.HeldBy(box, by)
	-- (Its home hangs it by that point too, so a size let go of leaves it where the handle held it. Held otherwise in
	-- this layout: guessed again.)
	if lowMap.given and lowMap.given[1] ~= by then lowMap.given = nil end
	-- (Sized by its handle and let go, the core moved its home to where it stands (HUD.KeepHeld): that home is the
	-- one moved on from.)
	if lowMap.given and box.given and box.given ~= lowMap.given and box.given[1] == by then lowMap.given = box.given end
	-- (The plan's x is from the screen's middle.)
	local half, HAIR = UIParent:GetWidth() / 2, ns.Console.HAIR
	-- Its place moved (another layout, another screen): it may be tried for again. Told by how far, never as text:
	-- the map's measured width wavers in its last bits as it moves, and the place with it. The home it has is kept
	-- and moved on from: a first guess again each time threw the map back and forth.
	local was = lowMap.at
	if not was or math.abs(was[1] - at[1]) > HAIR or math.abs(was[2] - at[2]) > HAIR or math.abs(was[3] - at[3]) > HAIR then
		lowMap.at, lowMap.tries = { at[1], at[2], at[3] }, 0
	end
	-- (A layout that has the map smaller (role.mapScale): ShySkin draws its land at that share of its width, its
	-- header, tools and menu kept their size. The game's own map, with no ShySkin, is scaled whole with its home.)
	local scale = role and role.mapScale or nil
	if skin and skin.SizeMap then
		if skin:SizeMap(scale) then A.Soon("low map sized") end
		scale = nil
	end
	if not lowMap.given then
		-- (A guess: the cluster's foot on the panel's, its right edge past the panel's as measured, or its middle on
		-- the panel's. The moves below find the rest.)
		-- (In the top left it hangs from its top: its left edge and its top on the panel's.)
		local x = by == "BOTTOM" and (at[1] + at[3]) / 2 or by == "TOPLEFT" and at[1] + half
			or at[3] - half + now.low.pastRight
		lowMap.given = { by, by, x, by == "TOPLEFT" and at[4] - UIParent:GetHeight() or at[2] }
		HUD.SetHome(box, lowMap.given, scale)
		A.Soon("low map placed")
		return
	end
	if box.givenScale ~= scale or box.givenSize then
		HUD.SetHome(box, lowMap.given, scale)
		A.Soon("low map scaled")
		return
	end
	local left, bottom, right, top
	if skin and skin.MinimapPanel then left, bottom, right, top = skin:MinimapPanel(true) else left, bottom, right, top = GameMap() end
	if not left then return end
	-- (By the point it is held by: its middle in the floor's middle, so a plan a size behind doesn't push it aside.)
	local dx = by == "BOTTOM" and half + (at[1] + at[3]) / 2 - (left + right) / 2 or by == "TOPLEFT" and half + at[1] - left
		or half + at[3] - right
	local dy = by == "TOPLEFT" and at[4] - top or at[2] - bottom
	if math.abs(dx) <= HAIR and math.abs(dy) <= HAIR then
		lowMap.tries = 0
		return
	end
	if lowMap.tries >= lowMap.MOST then return end
	lowMap.tries = lowMap.tries + 1
	local given = lowMap.given
	lowMap.given = { given[1], given[2], given[3] + dx, given[4] + dy }
	HUD.SetHome(box, lowMap.given, scale)
	A.Soon("low map nudged")
end

-- A layout with something standing on chat's roof (your frames, the group, the threat meter): what stacks over
-- chat's outer end starts a seam over the highest of them there. y: the stack's floor; left: its left edge.
local ROOF_KEYS = { "player", "pet", "focus", "group", "partyAt", "threat" }
local function OverRoof(g, now, y, left)
	local role = g.role
	local roofed = role and (role.frames == "roofs" or role.group.over == "chat" or role.threat.over == "chat")
	if not roofed then return y end
	local plan = ns.Parts.Role(g, now, ns.Layout.Fighting(now), ns.Parts.ThreatPiece())
	local right = left + ns.Console.DECK
	for _, key in ipairs(ROOF_KEYS) do
		local r = plan[key]
		if r and r[1] < right and r[3] > left then y = math.max(y, r[4] + GAP) end
	end
	return y
end

-- Tracker(right, y, floor): art top at `y`, right edge at `right`, height down to `floor`.
-- Blizzard resets the tracker to its Edit Mode height (800 by default) whenever
-- it is shown again (ObjectiveTrackerContainerMixin:OnShow, UpdateHeight) and
-- from ManageFramePositions, in combat too. So the height set here is kept in
-- `room` and re-applied after each UpdateHeight (KeepRoom, hooked in A.Start).
local TRACKER_MIN = 120
local ZERO_REACH = { 0, 0, 0, 0 }

local function KeepRoom(frame)
	local height = frame:GetHeight()
	if not issecretvalue(height) then theirs = height end
	if not room then return end
	if Held(frame) then
		waiting = true
		return
	end
	if math.abs(frame:GetHeight() - room) > ns.Console.HAIR then frame:SetHeight(room) end
end

local function Tracker(right, y, floor)
	local tracker = HUD.Find(TRACKER)
	if not tracker then
		room = nil
		return
	end
	if Placed(tracker) then
		-- Placed by the player: give it Blizzard's height back.
		if room and Held(tracker) then
			waiting = true
			return
		end
		if room and theirs and math.abs(tracker:GetHeight() - theirs) > ns.Console.HAIR then tracker:SetHeight(theirs) end
		room = nil
		Clamp(tracker, true)
		-- Its home in the column is kept all the same: let go of within reach of it, it is the column's again.
		if not Held(tracker) then
			local reach = Shy.wings.tracker or ZERO_REACH
			local x, top = right - reach[3] - UIParent:GetWidth(), y + reach[2] - UIParent:GetHeight()
			local was = tracker.given
			if not (was and math.abs(was[3] - x) < ns.Console.SAME and math.abs(was[4] - top) < ns.Console.SAME) then
				HUD.SetHome(tracker, { "TOPRIGHT", "TOPRIGHT", x, top })
			end
		end
		return
	end
	if Held(tracker) then return end
	if not room then theirs = tracker:GetHeight() end
	local reach = Shy.wings.tracker or ZERO_REACH
	local height = math.max(TRACKER_MIN, y - floor - reach[2] - reach[4])
	room = height
	Clamp(tracker, false)
	if math.abs(tracker:GetHeight() - height) > ns.Console.HAIR then tracker:SetHeight(height) end
	local x, top = right - reach[3] - UIParent:GetWidth(), y + reach[2] - UIParent:GetHeight()
	local was = tracker.given   -- (the game's frame: its home is what it was given)
	if not (was and was[1] == "TOPRIGHT" and was[2] == "TOPRIGHT" and was[3] == x and was[4] == top) then
		HUD.SetHome(tracker, { "TOPRIGHT", "TOPRIGHT", x, top })
	end
end

-- ShyQuest's own tracker where the game's would hang: as wide as the map's panel, its room down to `floor`. With no
-- `right` (no column), or once you placed it, it goes back to its own place.
function List(right, y, floor, wide)
	local list = HUD.Find(LIST)
	if not (list and list.room) then return end
	if not right or Placed(list) then
		if list.arranged and list.letGo then list.letGo() end
		return
	end
	list.arranged = true
	list.room(math.max(TRACKER_MIN, y - floor))
	HUD.Fit(list, wide / list:GetScale())
	local x, top = right - UIParent:GetWidth(), y - UIParent:GetHeight()
	if not Has(list, "TOPRIGHT", "TOPRIGHT", x, top) then HUD.SetHome(list, { "TOPRIGHT", "TOPRIGHT", x, top }) end
end

local function On()
	return T.db.arrange and ns.Layout.IsActive()
end


-- Later files (Auras.lua) register a callback run on every Apply, so this file
-- never calls one that a reload hasn't loaded yet.
local also = {}
A.On = On
function A.Also(fn)
	also[#also + 1] = fn
end

-- Boxes among `ids` that exist, have a toggle, aren't secure, and pass toggle.wanted. Filled into `into` (a list
-- of the caller's, kept and filled again), or a new one.
-- free: only those you haven't docked to another piece yourself (the deck's own: one you docked elsewhere stays there).
local function Boxes(ids, into, free)
	local list, n = into or {}, 0
	for _, id in ipairs(ids) do
		local box = HUD.Find(id)
		if box and box.toggle and not box.secure and not (box.toggle.wanted and not box.toggle.wanted())
			and not (free and not box.nodock and HUD.DockedByHand(box)) then
			n = n + 1
			list[n] = box
			Watch(box)
		end
	end
	for i = n + 1, #list do list[i] = nil end
	return list
end
-- The lists a pass fills (Stack): the deck's boxes, and the ones with a tab.
-- (DECK: the console's dock asked for the deck, Shy.HUD.Docks.Console.)
local lists = { deck = {}, tabs = {}, held = {}, stacked = {}, room = {}, DECK = { deck = true } }

-- Is there a box the deck could hold? Without one its switch changes nothing.
function A.Decks()
	for _, id in ipairs(DECK) do
		local box = HUD.Find(id)
		if box and box.toggle and not box.secure then return true end
	end
	return false
end

-- The chat wing's measured outer end (chat may have been resized in Edit Mode);
-- the plan's value if chat no longer meets the housing. In the open layout
-- chat stands alone in the corner: its own left edge.
local function ChatEnd(g)
	-- In the corner layouts the deck's place is the plan's, whatever chat's width.
	if g.line then return g.deck.left end
	local planned = g.left
	local left, _, right = Shy.UI.ScreenRect(ChatFrame1, true)
	if not left then return planned end
	local reach, middle = Shy.wings.chat, UIParent:GetWidth() / 2
	if math.abs(right - middle - g.chat.right) > 2 then return planned end
	local rack = g.rack.left and g.rack.width + ns.Console.SEAM or 0
	return left - middle - (reach and reach[1] or 0) - rack
end

-- One of its boxes sized by a handle, the deck where you put it: it moves by as much as the side the handle doesn't
-- move drifted, so that side stays where it was, as a window standing alone keeps it (HUD.SetDocked's hold). The
-- boxes go with it at once. Its place is kept at each step, so nothing standing it again puts it back where it was.
-- (At home it stands as its home holds it, as any piece at home: hung under the map's panel, its top stays already.)
local function Held(_, dx, dy, done)
	local base = ns.Deck.base
	if not base or not HUD.IsPlaced(base) then return end
	local left, bottom = base:GetLeft(), base:GetBottom()
	if not left then return end
	if math.abs(dx) > 0.01 or math.abs(dy) > 0.01 then
		local s = base:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local kept = HUD.Act.Keep(base)
		kept.x, kept.y = left + dx / s, bottom + dy / s
		HUD.Apply(base)
	end
	if done then HUD.Act.Remember(base) end
	A.Apply("deck sized")
end

-- Base at (x, y), boxes stacked on it, header above. Returns the column's top;
-- if the player moved the base, the boxes stack there and y is returned unused.
-- right, under: where its top right corner hangs under the map's panel (Deck.Stand holds its header there).
local edges = {}   -- (where one box in the deck ends and the next begins: Deck fills it again each time)
local function Deck(x, y, right, under)
	for box in pairs(summed) do summed[box] = nil end
	local boxes = Boxes(DECK, lists.deck, true)
	local base = ns.Deck.Show(Boxes(TABS, lists.tabs))
	if not base then return y end
	local scale = base:GetScale()
	local free
	-- During a drag the boxes are anchored to the base.
	local towing = HUD.IsDragging(base)
	-- (Docked, under the map as the console docks it or where you docked it, its host holds it: never placed here.)
	local host = HUD.HostOf(base)
	if towing or host or not Home(base, nil, "BOTTOMLEFT", "BOTTOM", x, y) then
		free = y
		right, under = nil, nil
		if not towing then
			-- base is a 1px anchor at the deck's foot while its column and header rise above it. When content
			-- height changes while placed or docked, keep the header pinned instead of growing upward
			-- over the minimap or off the top of the screen.
			local rise = 0
			for _, box in ipairs(boxes) do
				if box:IsShown() then rise = rise + box:GetHeight() * box:GetScale() end
			end
			local oldOver = ns.Deck.Over and ns.Deck.Over()
			local newOver = rise / scale + ns.Deck.Head(rise > 0)
			if host then
				-- (Its column's top stays on its host: the base under it moves by what the column grew.)
				ns.Deck.Stand(rise)
				if not oldOver or math.abs(newOver - oldOver) > 0.01 then HUD.Apply(base) end
			elseif oldOver and math.abs(newOver - oldOver) > 0.5 and HUD.IsPlaced(base) then
				local kept = HUD.Act.Keep(base)
				if kept and kept.y then
					kept.y = math.max(0, kept.y - (newOver - oldOver) * scale)
					HUD.Apply(base)
				end
			end
		end
		x, y = base:GetLeft() * scale - UIParent:GetWidth() / 2, base:GetBottom() * scale
	end
	local floor = y
	y = y + base:GetHeight() * scale
	local top = y
	for i = #edges, 1, -1 do edges[i] = nil end
	ns.Deck.Only(boxes)
	for _, box in ipairs(boxes) do
		-- (A box in the deck has no place of its own: one kept from before, when a box could be taken out, is let go.)
		if HUD.IsPlaced(box) or (box.nodock and HUD.DockedByHand(box)) then HUD.Forget(box) end
		local docked
		if towing or host then
			docked = true
			-- (Hung on the base already where it goes: nothing is set again.)
			local at = (y - floor) / box:GetScale()
			local p, to, rp, px, py
			if box:GetNumPoints() == 1 then p, to, rp, px, py = box:GetPoint(1) end
			if not (p == "BOTTOMLEFT" and to == base and rp == "BOTTOMLEFT" and px == 0 and py and math.abs(py - at) < 0.001) then
				HUD.Attach(box, base, "BOTTOMLEFT", "BOTTOMLEFT", 0, at)
			end
		else
			docked = Home(box, nil, "BOTTOMLEFT", "BOTTOM", x, y)
		end
		HUD.SetDocked(box, docked, Held)
		HUD.SetCarried(box, docked)   -- docked, the deck's mover moves it; no mover of its own
		ns.Deck.Hold(box, docked)     -- (and one with the deck in the screen's order)
		summed[box] = false
		local wide = summedWide[box] or {}
		summedWide[box] = wide
		wide[1], wide[2] = HUD.OwnWidth and HUD.OwnWidth(box) or false, box:GetWidth()
		if docked and box:IsShown() then
			hang.deck[box] = y - floor
			if y > top then edges[#edges + 1] = y - top end
			summed[box] = box:GetHeight() * box:GetScale()
			y = y + summed[box]
		end
	end
	y = y + ns.Deck.Stand(y - top, edges, right, under) * scale
	return free or y
end

-- A box's switch coming on offer, or the map's panel going, says nothing to the screen as a whole: Deck.lua looks
-- with A.Watch whenever a box of the deck is told again, the group's run changes or the map shows or goes, and
-- this signature says whether it all still stands as it was arranged. Plain values, filled in place: nothing is made.
local taken, looked = {}, {}

local function Taken(into)
	local n = 0
	for _, id in ipairs(DECK) do
		local box = HUD.Find(id)
		n = n + 1
		into[n] = box and Placed(box) and true or false
	end
	for _, id in ipairs(TABS) do
		local box = HUD.Find(id)
		local toggle = box and box.toggle
		n = n + 1
		into[n] = toggle and not (toggle.wanted and not toggle.wanted()) and true or false
	end
	local base = ns.Deck.base
	-- (Docked, where it stands is its host's to say: only a deck you placed is told by where it is.)
	local docked = HUD.HostOf(base) ~= nil
	local placed = Placed(base) and not docked
	into[n + 1] = placed or docked
	into[n + 2] = placed and math.floor(base:GetLeft() + 0.5) or false
	into[n + 3] = placed and math.floor(base:GetBottom() + 0.5) or false
	into[n + 4] = placed and base:GetScale() or false
	local left, bottom, right = Panel()
	into[n + 5] = left and math.floor(left + 0.5) or false
	into[n + 6] = left and math.floor(bottom + 0.5) or false
	into[n + 7] = left and math.floor(right + 0.5) or false
	n = n + 7
	for i = n + 1, #into do into[i] = nil end
	return into
end

function A.Watch()
	Taken(looked)
	for i = 1, math.max(#looked, #taken) do
		if looked[i] ~= taken[i] then return A.Soon("deck looked at") end
	end
end

local columnRoom   -- the minimap column's height for the deck, under the map and over the rows; nil with the deck off

-- For a deck box that can lay itself out shorter (ShyQuest's quest window, ShyThreat's rows): the height it
-- may take, in its own units. The column's room less the deck's header and foot and the other boxes in
-- it. nil while the deck is off.
function T:DeckRoom(box)
	local base = ns.Deck.base
	if not columnRoom or not base then return nil end
	local room = columnRoom - (base:GetHeight() + ns.Deck.Head()) * base:GetScale()
	for _, other in ipairs(Boxes(DECK, lists.room, true)) do
		if other ~= box and other:IsShown() then room = room - other:GetHeight() * other:GetScale() end
	end
	return math.max(A.DECK_LEAST, room / box:GetScale())
end

-- The plans the screen was last arranged by (the console's, the cockpit's, its fight's). A docked box that only
-- changed size is stacked again by them: nothing a plan reads changed, and reading it all again is most of a pass.
local kept = {}

-- What follows the piece in your hand hangs on it as you take it, where it stands: one anchor each, so the game moves
-- them as one and nothing is worked out until you let go. The arrange as you let go puts each on its home again.
--   the deck: its boxes (the menu rides it, docked)
--   the menu, or what it rides (the deck, the quests, the map): its rows
--   the map sized by its handle: what stands under it in its column, by its panel's foot and right edge
-- (The map carried leaves its column at its home until you let go: HUD.HomeShift.)
function hang.On(box, to, point, x, y)
	for i = 1, hang.n do
		if hang[i] == box then return end
	end
	HUD.Attach(box, to, point, point, x, y)
	hang.n = hang.n + 1
	hang[hang.n] = box
end
-- By where it stands off `to`'s foot and right edge, read on the screen.
function hang.Off(box, to)
	if not (box and box:IsShown()) or Placed(box) then return end
	local Rect = HUD.Act.Rect
	local l, b, w = Rect(box)
	local tl, tb, tw = Rect(to)
	if not (l and tl) then return end
	local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	hang.On(box, to, "BOTTOMRIGHT", (l + w - tl - tw) / s, (b - tb) / s)
end
function hang.Pick(carried)
	if not (carried and On()) then return end
	local base, menu, was = ns.Deck.base, HUD.Find(MENU), hang.n
	local map = MinimapCluster and HUD.Adopted(MinimapCluster)
	local panel = carried == map and not (kept.now and kept.now.low) and HUD.Sizing and HUD.Sizing()
		and HUD.HousingOf(MinimapCluster) or nil
	if panel then
		hang.Off(base, panel)
		if menu and not HUD.Docked(menu) then hang.Off(menu, panel) end
		local list = HUD.Find(LIST)
		if list and list.arranged then hang.Off(list, panel) end
		if room then hang.Off(HUD.Find(TRACKER), panel) end
	end
	if base and (carried == base or panel) then
		for _, box in ipairs(lists.deck) do
			local y = hang.deck[box]
			if y and box.docked and box:IsShown() then hang.On(box, base, "BOTTOMLEFT", 0, y / box:GetScale()) end
		end
	end
	if menu and A.menu and (carried == menu or panel or (HUD.Riding and HUD.Riding(menu))) then
		for _, box in pairs(rowsHeld.boxes) do
			local x = hang.rowX[box]
			if x then
				local own = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
				hang.On(box, menu, "TOPRIGHT", x / own, hang.rowY[box] / own)
			end
		end
	end
	-- (Arranged once as you let go, whatever else is said then. The cockpit's stand-in asks for its own, Move.lua.)
	if hang.n > was then A.Dropped("piece let go") end
end
function hang.Back()
	for i = hang.n, 1, -1 do
		local box = hang[i]
		hang[i] = nil
		HUD.Apply(box)
	end
	hang.n = 0
end
-- The cockpit's stand-in taken in Edit Mode (Move.lua), its left and foot at `tl`, `tb`: what stands by the cockpit
-- hangs on it the same way. (In it, or beside the plate where the plan puts it; by your frames in a layout by role.)
function A.Hang(to, tl, tb)
	if not On() then return end
	for _, def in ipairs(HOMES) do
		local box = (def.piece or def.follows) and HUD.Find(def.id)
		local by = box and (box.docked or (def.follows and original[box] and not (kept.g and kept.g.role)))
		if by and box:IsShown() and not Placed(box) then
			local l, b = HUD.Act.Rect(box)
			if l then
				local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
				hang.On(box, to, "BOTTOMLEFT", (l - tl) / s, (b - tb) / s)
			end
		end
	end
end

local function Stack(again)
	if not (On() and T.db.deck) then ns.Deck.Hide() end
	if not On() then
		kept.g, kept.now = nil, nil
		if InCombatLockdown() then
			for _, fn in ipairs(also) do fn() end
			waiting = true
			return
		end
		waiting = nil
		LowMap(nil)
		Restore()
		if ns.Bars then ns.Bars.Mend() end
		-- (The map steps in first: what lines up with its panel, the buffs, goes by where it stands now.)
		Margins()
		for _, fn in ipairs(also) do fn() end
		return
	end
	for _, fn in ipairs(also) do fn() end
	if MarginsBack() then ns.Rack.Touch() end
	Taken(taken)
	local g, now = kept.g, kept.now
	if not (again and g) then
		g, now = ns.Layout.Plan()
		kept.g, kept.now, kept.c, kept.fight = g, now, nil, nil
	end
	ns.Console.Pass(now, g)
	ns.Console.pass.c, ns.Console.pass.fight = kept.c, kept.fight
	Racks(g)
	-- (Bars of ours: each laid and homed as the plan has it, the rows docked under the main bar.)
	if ns.Bars then ns.Bars.Place(g) end
	-- y: above the chat wing, clear of the small unit frames on it. In the corner
	-- layouts chat's top is on the corners' line; the small frames stand on it too where the screen is too
	-- narrow for them beside the plates.
	local y = ns.Parts.StackFloor(g, now)
	-- The minimap column comes down to the console (in the corner layouts to the roof, chat's and the meter's top),
	-- and stops over the threat meter where that stands on the damage meter under it.
	local columnFoot = y + GAP
	local left = ChatEnd(g)
	y = OverRoof(g, now, y, left)
	local panelLeft, panelBottom, panelRight = Panel(now)
	if panelLeft then
		local half = now.screen / 2
		columnFoot = ns.Parts.ColumnClear(g, now, ThreatPiece(), columnFoot, panelLeft - half, panelRight - half,
			g.role and ns.Layout.Fighting(now) or nil)
	end
	-- The system column, flush with the minimap panel: the deck under the map, the rows (the micro menu and the
	-- bag bar, Console.Column) under the deck while it stands there, else under the map, and the objectives under
	-- them, down to the console. The menu the player has elsewhere keeps no room in it.
	local column = ns.Console.Column(now, nil, true, rowsHeld.stack)
	local rowsTall = (column.rows > 0 and not A.MenuPlaced()) and column.rows + COLUMN_GAP or 0
	-- (The objectives under the rows keep their least: the deck lays itself out in what is left.)
	columnRoom = T.db.deck and panelLeft and panelBottom - COLUMN_GAP - rowsTall - (TRACKER_MIN + COLUMN_GAP) - columnFoot or nil
	if panelLeft then
		local foot, deckFoot   -- (deckFoot: the deck's foot, where it stands in the column)
		local onPanel = OnPanel(now, panelLeft, panelRight)
		local held = Boxes(TABS, lists.held)
		local base = T.db.deck and ns.Deck.Show(held)
		if base then
			-- The deck's height is summed first, so its foot is known before it is stood (Deck stacks up from it).
			-- It is as wide as the widest box in it that sizes itself (the quests, as you size them).
			local width
			for _, box in ipairs(held) do
				local own = HUD.OwnWidth and HUD.OwnWidth(box)
				if own then width = math.max(width or 0, own * box:GetScale()) end
			end
			width = width or ns.Console.DECK
			local scale = base:GetScale()
			ns.Deck.Fit(width / scale)
			-- (Its header's height depends on whether a box shows in it: the closed deck is the header alone.)
			local tall, open = base:GetHeight() * scale, false
			for _, box in ipairs(Boxes(DECK, lists.stacked, true)) do
				if not box.docked then HUD.SetDocked(box, true, Held) end
				fitted[box] = fitted[box] or box:GetWidth()
				HUD.Fit(box, width / box:GetScale())
				if box:IsShown() then
					tall = tall + box:GetHeight() * box:GetScale()
					open = true
				end
			end
			tall = tall + ns.Deck.Head(open) * scale
			local bottom = panelBottom - COLUMN_GAP - tall
			-- Docked under the map, it hangs there by its anchors: the map is its host and never moves for it. (Not
			-- where the map stands low: the column keeps the top right corner there.)
			-- (One you placed or docked elsewhere stays where you put it.)
			local map = MinimapCluster and HUD.Adopted(MinimapCluster)
			if HUD.Docks and map and not now.low and not HUD.HostOf(base) and not Placed(base) then
				HUD.Docks.Console(lists.DECK)
			end
			-- Where it was put (not moved by the player): the rows under it, the objectives under them.
			local right = panelRight - now.screen / 2
			if Deck(right - width, bottom, right, panelBottom - COLUMN_GAP) > bottom then
				deckFoot = bottom
			elseif map and HUD.HostOf(base) == map then
				deckFoot = select(2, HUD.Act.Rect(base))
			end
		end
		-- ShyQuest's own tracker (the quest window off) takes the quest window's seat, over the rows: a seam under the
		-- deck where that stands in the column, else under the map's panel. As wide as the panel, with room down to
		-- the floor less the rows' (they hang under it, as under the deck). Laid again as it shows, goes or grows
		-- (Watch): it shows a moment after the switch to it, once this has laid the column out.
		local list = HUD.Find(LIST)
		if list and list.room then Watch(list) end
		local seated = false
		if list and list.room and list:IsShown() and not Placed(list) then
			local top = (deckFoot or panelBottom) - COLUMN_GAP
			list.arranged = true
			list.room(math.max(TRACKER_MIN, top - columnFoot - rowsTall))
			HUD.Fit(list, (HUD.OwnWidth and HUD.OwnWidth(list) or ns.Console.DECK / list:GetScale()))
			local x, at = panelRight - UIParent:GetWidth(), top - UIParent:GetHeight()
			if not Has(list, "TOPRIGHT", "TOPRIGHT", x, at) then HUD.SetHome(list, { "TOPRIGHT", "TOPRIGHT", x, at }) end
			local listFoot = top - list:GetHeight() * list:GetScale()
			local under = Rows(onPanel, listFoot)
			foot = (under and under.foot or listFoot) - COLUMN_GAP
			seated = true
		elseif deckFoot then
			local under = Rows(onPanel, deckFoot)   -- (a seam under it: Console.Column keeps it)
			foot = (under and under.foot or deckFoot) - COLUMN_GAP
		end
		-- No deck and nothing in its seat (off, none to show, or the player moved it): the rows under the map.
		if not foot then
			-- (Under the panel's foot where it stands, not where the plan's corner would put it: the map is sized live.)
			local under = Rows(onPanel, panelBottom)
			local mapFoot = A.MenuPlaced() and ns.Console.Column(rowsHeld.Ask(now, nil), panelBottom, nil, rowsHeld.foot).foot
			foot = (under and under.foot or mapFoot or ns.Console.Column(now, panelBottom, nil, rowsHeld.foot).foot) - COLUMN_GAP
		end
		Tracker(panelRight, foot, columnFoot)
		if not seated then List(panelRight, foot, columnFoot, ns.Console.DECK) end
	else
		-- No minimap panel (ShySkin's minimap skin off, or the map round): the rows under the map, the objectives
		-- Blizzard's, and the deck beside chat's outer end on the floor, or where there's no room for it there, on
		-- the stack over chat (which goes on above it).
		LetGo()
		List(nil)
		Rows(now, nil)
		if T.db.deck then
			Unfit()
			local beside = left - ns.Console.SEAM - ns.Console.DECK
			if beside >= -now.screen / 2 then
				Deck(beside, g.floor)
			else
				local top = Deck(left, y)
				if top > y then y = top + GAP end
			end
		end
	end
	if not T.db.deck then DeckBack() end
	if InCombatLockdown() then
		waiting = true
		return
	end
	waiting = nil
	LowMap(now, g)
	for _, def in ipairs(HOMES) do
		local box = HUD.Find(def.id)
		if box then
			if def.piece then
				Piece(box, def, now, g)
			elseif def.follows then
				Free(box, def, now, g)
			elseif def.stack and not (def.alone and not HUD.Find(def.alone)) then
				if Home(box, nil, "BOTTOMLEFT", "BOTTOM", left, y) then
					y = y + def.stack + GAP
				end
			else
				local point, to, x, at = def.at(g, now)
				if not point then
					GiveBack(box)
				elseif Home(box, nil, point, to, x, at) and def.width then
					-- At home, as wide as its slot (the threat meter: the damage meter's width, or its role's).
					local width = def.width(g, now)
					if width then HUD.Fit(box, width / box:GetScale()) end
				end
			end
		end
	end
	-- The loot window beside your character, clear of the rolls (asked once with them: the same plan).
	LOOT.Seat(LOOT.Plan(g, now))
end

-- The column's head while the map stands low (Head), by the plan the screen was last arranged by: Auras.lua stands
-- the buffs left of it. left, bottom, right, top; nil in any other layout.
function A.Head()
	return Head(kept.now)
end

-- Whether the layout in use stands the map away from the top right (Console.ROLE's map: a bottom corner, the floor's
-- middle, the top left). ShyBuffs asks: its rows keep the top right then, by the column's head (HOMES), and don't go
-- with the map.
function T:MapLow()
	local board = ns.Layout.IsActive() and ns.Console.ROLE[ns.Layout.Style()]
	return board and board.map ~= nil or false
end

-- The threat meter's most rows in its slot (ShyThreat's card asks): fewer where the minimap column over it would
-- be left too little room, or the role asks for fewer. nil while the console isn't in use.
function T:MeterRows()
	if not On() then return nil end
	local g, now = ns.Layout.Plan()
	local _, _, _, _, rows = ThreatSlot(g, now)
	return rows
end

-- The home of a second chat window in the layout in use (Console's g.second): left, bottom, width, height from the
-- screen's bottom left, the window's own rect. nil where the layout has none. ShyChat settles a window there.
function T:ChatHome()
	if not On() then return nil end
	local g = ns.Layout.Plan()
	local home = g and g.second
	if not home then return nil end
	return home.left + UIParent:GetWidth() / 2, home.bottom, home.width, home.height
end

-- Your character's room (Console.CHARACTER), in UIParent units from the screen's bottom left: left, bottom, right,
-- top. Nothing of your group stands in it, in any layout or none.
function T:Character()
	local W = UIParent:GetWidth()
	local z = ns.Console.Character(W, UIParent:GetHeight())
	return z[1] + W / 2, z[2], z[3] + W / 2, z[4]
end

-- Where ShyFrames' frames stand in a layout by role (Parts.lua, P.Role): by kind ("player", "target",
-- "targettarget", "focus", "pet", "party") a home { point, "BOTTOM", x, y }, with `partyShape` ("row" or
-- "column") and `partyWidth` (how wide the party's place is, in screen units: the group's, or its own by your
-- frames, the plan's partyAt). nil in a classic layout, or while the console isn't in use: ShyFrames' own homes
-- stand. The same table is handed back until the plan changes: read it, never write into it.
-- (Answers kept by what they were made from: the plan kept, and the plans by role or the cockpit's they read.)
local answers = { homes = {}, room = {} }
function answers.Same(kept, a, b, c, d)
	return kept.out ~= nil and kept[1] == a and kept[2] == b and kept[3] == c and kept[4] == d
end
function answers.Keep(kept, out, a, b, c, d)
	kept[1], kept[2], kept[3], kept[4], kept.out = a, b, c, d, out
	return out
end
function answers.Gen(now)
	local at = ns.Layout.KeptAt
	return at and at(now) or nil
end
function answers.Forget()
	answers.homes.out, answers.room.out = nil, nil
end
if Shy.Memory then Shy.Memory.Cache("ShyDock: homes told", answers.Forget, function() return 2 end) end

function T:UnitHomes()
	if not On() then return nil end
	local g, now = ns.Layout.Plan()
	if not g.role then return nil end
	local plan = ns.Parts.Role(g, now, ns.Layout.Fighting(now))
	local gen = answers.Gen(now)
	if gen and answers.Same(answers.homes, g, now, plan, gen) then return answers.homes.out end
	return answers.Keep(answers.homes, A.UnitHomes(plan), g, now, plan, gen or false)
end
local UNIT_KEYS = { "player", "target", "targettarget", "focus", "pet" }
function A.UnitHomes(plan)
	local G = plan.partyAt
	local homes = { partyShape = plan.party, partyWidth = G[3] - G[1] }
	for _, key in ipairs(UNIT_KEYS) do
		local r = plan[key]
		homes[key] = { "BOTTOM", "BOTTOM", (r[1] + r[3]) / 2, r[2] }
	end
	-- The healer's party is a row along its place's foot (under your character, nearest the bars), centred there;
	-- elsewhere a column hung from its place's top by the side nearest the middle, where your frames are, so
	-- cells the player made narrower or wider keep their gap to them.
	if plan.party == "row" then
		homes.party = { "BOTTOM", "BOTTOM", (G[1] + G[3]) / 2, G[2] }
	elseif G[1] + G[3] < 0 then
		homes.party = { "TOPRIGHT", "BOTTOM", G[3], G[4] }
	else
		homes.party = { "TOPLEFT", "BOTTOM", G[1], G[4] }
	end
	return homes
end

-- Your party in a classic layout: on the cooldown manager while it is up, as a fight shows it (Parts.lua).
local function ClassicParty(g, now, upright)
	local up = T.Cockpit and T:Cockpit()
	return ns.Parts.ClassicParty(g, now, up and ns.Layout.Fighting(now) or nil, upright)
end

-- The raid's room in the layout in use, for ShyFrames' own raid, which fits itself into it: { left, bottom, right,
-- top } from the screen's middle and its foot, `rows` (each group a row there) and `foot` (it stands on its foot:
-- on a roof, or over the cooldown manager). By role the group's place; in a classic layout the top left's corner,
-- as wide as the game's raid frames there and down to chat's roof. nil while the console isn't in use.
function T:GroupRoom()
	if not On() then return nil end
	local g, now = ns.Layout.Plan()
	if g.role then
		local at = ns.Parts.Role(g, now, ns.Layout.Fighting(now)).group
		local G = g.role.group
		return { at[1], at[2], at[3], at[4], rows = G.raid ~= "SeparateGroupsVertical", foot = (G.over or G.under) and true or false }
	end
	local C = ns.Console
	local left = -now.screen / 2 + C.CORNER + C.RAID_TAB + C.SEAM
	local bottom = math.max(g.chat.art[4], g.leftTop or 0) + GAP
	-- (Over your party's column where it stands under the corner: Edit Mode shows the two together. A screen too short
	-- for both keeps a raid of forty its room: the two never stand together in play.)
	local top = now.height - C.CORNER
	local party = not now.partyOurs and ClassicParty(g, now)
	if party and party.shape == "column" then bottom = math.max(bottom, math.min(party[4] + GAP, top - ns.Parts.RAID_TALL)) end
	return { left, bottom, left + C.RAID_CELLS * now.raid.w, top, rows = true, foot = false }
end

-- Your party's room in the layout in use, for ShyFrames' own party, which lays itself in it: { left, bottom, right,
-- top } from the screen's middle and its foot, with `shape` (the console's: "row" or "column"), `shapes` (the ones it
-- takes as the console has it, in order: the next where the cells don't fit the room) and `home` ({ point, "BOTTOM",
-- x, y }: a row on its foot's middle, a column from its top). Never in your character's room (Console.CHARACTER).
-- A row under your character also says where a column or a grid you pick stands instead (`column`: a room the same
-- way, at the group's place). nil while the console isn't in use. The same table is handed back until the plan or
-- the cockpit changes: read it, never write into it.
function T:PartyRoom()
	if not On() then return nil end
	local g, now = ns.Layout.Plan()
	local gen = answers.Gen(now)
	local up = T.Cockpit ~= nil and T:Cockpit() and true or false
	local by = g.role and ns.Parts.Role(g, now, ns.Layout.Fighting(now)) or (up and ns.Layout.Fighting(now)) or up
	if gen and answers.Same(answers.room, g, now, by, gen) then return answers.room.out end
	return answers.Keep(answers.room, A.PartyRoom(g, now), g, now, by, gen or false)
end
function A.PartyRoom(g, now)
	local room
	if g.role then
		local plan = ns.Parts.Role(g, now, ns.Layout.Fighting(now))
		local at = plan.partyAt
		room = { at[1], at[2], at[3], at[4], shape = plan.party }
		local other = plan.partyColumn
		if other then
			room.column = ns.Parts.PartyHome({ other[1], other[2], other[3], other[4], shape = "column" }, now)
		end
	else
		room = ClassicParty(g, now)
		if room.shape == "row" then room.column = ns.Parts.PartyHome(ClassicParty(g, now, true), now) end
	end
	return ns.Parts.PartyHome(room, now)
end

local stacking   -- inside A.Apply: a box it resizes is looked at again next frame, not at once

local again   -- the next pass stacks by the plans kept (Resized)

-- why: what asked, for the log (else what asked for the pass this frame).
function A.Apply(why)
	why = type(why) == "string" and why or Log.why or "asked"
	Log.why = nil
	if A.owed and not HUD.InHand() then A.owed = nil end
	local kb, ms, g = collectgarbage("count"), debugprofilestop(), kept.g
	if hang.n > 0 and not HUD.InHand() then hang.Back() end
	local byKept = again
	again = false
	stacking = true
	Stack(byKept)
	local pass = ns.Console.pass
	kept.c, kept.fight = pass.c, pass.fight
	ns.Console.Pass(nil)
	stacking = false
	-- The rows may have moved: their drawer's handle follows.
	if ns.Drawers then ns.Drawers.Touch() end
	local plan = kept.g ~= g and kept.g ~= nil and (ns.Layout.Why and ns.Layout.Why() or "new") or nil
	Log.Put(why, plan, collectgarbage("count") - kb, debugprofilestop() - ms)
end

-- Defer arrangement while a piece is in hand (HUD.InHand). Wakes on SHY_HUD_MOVED, SHY_HUD_RESIZED, or
-- GLOBAL_MOUSE_UP with a 0.5 s fallback timer rather than polling every frame.
local drop = { fns = {}, waiting = false, due = false }
function drop.Owed() A.Apply(A.owed) end
function drop.Stop()
	drop.waiting = false
	if drop.events then drop.events:UnregisterEvent("GLOBAL_MOUSE_UP") end
	if drop.driver then drop.driver:Rest() end
end
function drop.Flush()
	if HUD.InHand() then return true end
	drop.Stop()
	if A.owed then
		if HUD.Glide then HUD.Glide(drop.Owed) else drop.Owed() end
	end
	local fns = drop.fns
	for i = 1, #fns do
		local fn = fns[i]
		fns[i] = nil
		fn()
	end
	return false
end
drop.Run = Shy.Clocked("ShyDock arrange: waits for the drop", function()
	drop.due = false
	if not drop.waiting then return end
	drop.Flush()
end)
function drop.Check()
	if not drop.waiting or drop.due then return end
	drop.due = true
	C_Timer.After(0, drop.Run)
end
local function Wait()
	if not drop.driver then
		local frame = CreateFrame("Frame")
		drop.events = frame
		frame:SetScript("OnEvent", drop.Check)
		drop.driver = Shy.Driver(frame, "ShyDock arrange: waits for the drop", drop.Flush, false, 0.5)
	end
	if not drop.waiting then
		drop.waiting = true
		drop.events:RegisterEvent("GLOBAL_MOUSE_UP")
	end
	drop.driver:Wake()
	return true
end
function A.Dropped(why)
	if not HUD.InHand() then return false end
	A.owed = A.owed or (type(why) == "string" and why or "asked")
	return Wait()
end
function A.AfterDrop(fn)
	if not HUD.InHand() then return false end
	local fns = drop.fns
	for i = 1, #fns do
		if fns[i] == fn then return true end
	end
	fns[#fns + 1] = fn
	return Wait()
end

-- A docked box given a new size (HUD.Resize): the deck is stacked again at once, so the box
-- never shows a frame at its old foot with its new height.
local function Resized(box)
	-- (The session grew as loot came: how to play under it moves down with its foot.)
	if box.id == FARM then return A.Soon("farm sized") end
	for _, id in ipairs(DECK) do
		if box.id == id then
			-- (Sized by its own handle, the deck follows at each step: the box keeps its top. Sized as another piece
			-- is carried or sized, it waits for the drop.)
			local own = HUD.Sizing and select(3, HUD.Sizing()) == box
			-- (Hidden in the deck, and still hidden: nothing it holds changed. Its showing arranges it, A.Stirred.)
			if summed[box] == false and not box:IsShown() then return end
			-- (The size the last pass stacked it at, asking for the width it asked for then: told again as the deck
			-- fitted it, or a look's dress that left its size. Nothing in the column moves.)
			local was, wide = summed[box], summedWide[box]
			if not own and was and wide and box.docked and box:IsShown()
				and math.abs(box:GetHeight() * box:GetScale() - was) < 0.01 and math.abs(box:GetWidth() - wide[2]) < 0.01 then
				local ownWide = HUD.OwnWidth and HUD.OwnWidth(box) or false
				if ownWide == wide[1] or (ownWide and wide[1] and math.abs(ownWide - wide[1]) < 0.01) then return end
			end
			if not own and A.Dropped("deck box sized") then return end
			if stacking or not box.docked then
				A.Soon("deck box sized")
			else
				again = true
				A.Apply("deck box sized")
			end
			return
		end
	end
end

-- A watched box shown or hidden (Watch). For a box in the deck, the column is arranged at once when this changes
-- whether the box shows or how tall it is. So the box never stands over the deck's header for a frame. Nothing
-- runs when the box stands as the last pass stacked it. Inside a pass, in a fight or with a piece in hand the
-- arrange waits. Any other box, or the deck switched off: the next frame.
function A.Stirred(box, why)
	local was = summed[box]
	if was == nil or not T.db.deck then return A.Soon(why) end
	local now = box.docked and box:IsShown() and box:GetHeight() * box:GetScale() or false
	if now == was or (now and was and math.abs(now - was) < 0.01) then return end
	if stacking or InCombatLockdown() then return A.Soon(why) end
	if A.Dropped(why) then return end
	again = true
	A.Apply(why)
end

-- A watched box sized (Watch): looked at the next frame. A box of the deck still as tall as it was stacked asks
-- for nothing; one that is not has the column stacked again by the plans kept. Any other box: arranged as before.
local sized = { boxes = setmetatable({}, { __mode = "k" }), due = false }
function sized.Look()
	sized.due = false
	local why, deck = nil, true
	for box, said in pairs(sized.boxes) do
		sized.boxes[box] = nil
		local was = summed[box]
		local now = box.docked and box:IsShown() and box:GetHeight() * box:GetScale() or false
		if was == nil or not T.db.deck then
			why, deck = why or said, false
		elseif not (now == was or (now and was and math.abs(now - was) < 0.01)) then
			why = why or said
		end
	end
	if not why then return end
	if soon or stacking or InCombatLockdown() or not deck then return A.Soon(why) end
	if A.Dropped(why) then return end
	again = true
	A.Apply(why)
end
function A.Sized(box, why)
	sized.boxes[box] = why
	if sized.due then return end
	sized.due = true
	C_Timer.After(0, sized.Look)
end

-- At setup: every box goes back to its place and its size (a piece scaled by its corner as well as the game's
-- frames, back to the console's sizes), and screen metadata resets to the layout's defaults. Windows keep theirs.
function A.TakeIn()
	if not T.db.arrange then return end
	HUD.Each(function(box)
		if not box.window then HUD.Forget(box, true) end
	end)
	if ns.Layout and ns.Layout.Meta then ns.Layout.Meta.Reset() end
end

-- Apply next frame, once: a box being filled resizes several times in a frame.
local Sooner = Shy.Clocked("ShyDock arrange: the screen arranged", function()
	soon = nil
	Log.why, Log.soon = Log.soon, nil
	if A.Dropped(Log.why) then
		Log.why = nil
		return
	end
	A.Apply()
end)
-- why: what asked, for the log (the first this frame is kept).
function A.Soon(why)
	if not Log.soon then Log.soon = type(why) == "string" and why or "asked" end
	if soon then return end
	soon = true
	C_Timer.After(0, Sooner)
end

-- The cockpit moved or changed shape (a fight's cooldowns came, a cast opened its row): what is docked to it
-- follows, and nothing else is arranged again, since nothing else stands by it. In a fight the pieces wait
-- for its end with the rest (a whole Apply then).
local piecesSoon
local function Pieces()
	piecesSoon = nil
	if soon then return end   -- a whole Apply is coming this frame
	for _, fn in ipairs(also) do fn() end
	if not On() then return A.Apply("pieces") end
	if InCombatLockdown() then
		-- (Only the pieces wait: after the fight they follow, and the rest stays as it stands.)
		waiting = waiting or "pieces"
		return
	end
	if waiting == "pieces" then waiting = nil end
	local g, now = ns.Layout.Plan()
	local pass = ns.Console.pass
	ns.Console.Pass(now, g)
	for _, def in ipairs(HOMES) do
		local box = (def.piece or def.follows) and HUD.Find(def.id)
		if box and def.piece then Piece(box, def, now, g) elseif box then Free(box, def, now, g) end
	end
	kept.g, kept.now, kept.c, kept.fight = g, now, pass.c, pass.fight
	ns.Console.Pass(nil)
end
function A.PiecesSoon()
	if piecesSoon or soon then return end
	piecesSoon = true
	C_Timer.After(0, Pieces)
end

-- What the news told last stood for, as plain values: the group (in one, a raid, how many), the map's panel (where it
-- stands at home and where it is now, or the game's map). Each says whether it changed since.
local told = { group = {}, map = {}, looking = {} }
local function Grouped()
	local g = told.group
	local inGroup, inRaid, count = IsInGroup() and true or false, IsInRaid() and true or false, GetNumGroupMembers()
	if g[1] == inGroup and g[2] == inRaid and g[3] == count then return false end
	g[1], g[2], g[3] = inGroup, inRaid, count
	return true
end
local function Put(into, n, a, b, c, d, e)
	into[n + 1], into[n + 2], into[n + 3], into[n + 4], into[n + 5] = a or false, b or false, c or false, d or false, e or false
	return n + 5
end
local function Mapped()
	local skin, now, n = Shy.addons.Skin, told.looking, 0
	if skin and skin.MinimapPanel then
		n = Put(now, n, skin:MinimapPanel(true))
		n = Put(now, n, skin:MinimapPanel())
	end
	n = Put(now, n, GameMap())
	local last, same = told.map, told.mapN == n
	for i = 1, same and n or 0 do
		if now[i] ~= last[i] then
			same = false
			break
		end
	end
	if same then return false end
	told.map, told.looking, told.mapN = now, last, n
	return true
end

function A.Start()
	local events = CreateFrame("Frame")
	events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")   -- a raid's frames come to the top left's corner, or leave it
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("UI_SCALE_CHANGED")
	events:RegisterEvent("DISPLAY_SIZE_CHANGED")
	events:RegisterEvent("CVAR_UPDATE")   -- the loot window at the cursor, or where the layout keeps it (LOOT)
	events:SetScript("OnEvent", Shy.Clocked("ShyDock arrange: the game's news", function(_, event, setting)
		if event == "CVAR_UPDATE" then
			if type(setting) == "string" and setting:lower() == LOOT.setting then A.Soon(event) end
		elseif event == "PLAYER_REGEN_ENABLED" then
			if waiting == "pieces" then Pieces() elseif waiting then A.Apply("fight over") end
		elseif event ~= "GROUP_ROSTER_UPDATE" or Grouped() then
			A.Soon(event)
		end
	end))
	Grouped()
	told.layout = HUD.IsUnlocked() and true or false
	Shy:On("SHY_LOGIN", function() A.Apply("login") end)
	EventRegistry:RegisterCallback("EditMode.Exit", Log.Asks("Edit Mode closed"), A)
	EventRegistry:RegisterCallback("EditMode.Enter", Log.Asks("Edit Mode opened"), A)   -- (what stepped in off the edges goes back for it)
	-- The minimap panel settles a moment after login.
	C_Timer.After(1, Log.Asks("login settled"))
	-- The minimap made square or round: its panel appears or goes, and the column with it.
	hooksecurefunc(Shy, "SetMinimapShape", Log.Asks("minimap shape"))
	-- The map's panel folded, opened or moved, or the menu's drawer pinned or tucked: the column follows in the same
	-- frame. (In a fight: at its end. With the map in your hand: once you let go of it.)
	local function Now(why)
		if stacking then return A.Soon(why) end
		if A.Dropped(why) then return end
		if not InCombatLockdown() then A.Apply(why) else A.Soon(why) end
	end
	-- (Said as the map's panel is placed again, and at every step of a drag or a sizing: the column follows only once
	-- the panel's home or the map stands otherwise.)
	Shy:On("SHY_MINIMAP_PLACED", function()
		if Mapped() then Now("minimap placed") end
	end)
	-- (Layout mode opened or closed: told again as it stands, nothing moves.)
	Shy:On("SHY_HUD_LAYOUT", function(on)
		on = on and true or false
		if told.layout == on then return end
		told.layout = on
		A.Soon("layout mode")
	end)
	Shy:On("SHY_HUD_PLACES", Log.Asks("pieces put back"))   -- every piece put back where it stood (setup closed unfinished)
	Shy:On("SHY_COCKPIT", A.PiecesSoon)   -- a piece docked to the box follows it up and down
	Shy:On("SHY_DRAWER", function() Now("drawer") end)
	Shy:On("SHY_THREAT_PIECE", Log.Asks("threat meter"))   -- the threat meter on or off, or its rows: its slot and the column over it move
	Shy:On("SHY_FARM_PIECE", Log.Asks("farm piece"))     -- the farming session's planned size: how to play stands under it
	-- A session begun or ended: how to play goes under it, or back to its corner.
	Shy:On("SHY_FARM", function(why) if why == "start" or why == "stop" then A.Soon("farm session") end end)
	Shy:On("SHY_HUD_MOVING", function(box)
		-- (The map in your hand: its home waits for you to let go. LowMap.)
		if box and MinimapCluster and box == HUD.Adopted(MinimapCluster) then lowMap.held = true end
		-- What follows it hangs on it for the drag.
		hang.Pick(box)
	end)
	-- (The menu carried along under the quests you hold: its rows hang on it from the drag's start, MOVING above.)
	-- A piece let go of: the deck, one of its boxes taken out or put back, a row, a piece of the game's
	-- dragged in layout mode (chat or the meter out of its place, or back: the racks dock by what is there).
	-- Whatever it was, what stands with it is arranged again, in the same frame.
	-- (A window stands in nothing of the console: its moves and its coming are its own.)
	Shy:On("SHY_HUD_MOVED", function(box)
		drop.Check()
		lowMap.held = nil
		if box and box.window then return end
		-- (Once more a frame on: heard inside a pass, or for a frame of the game's, once the game has stood what it
		-- takes back into its layout.)
		-- (Not for the map: its own news says whether it stood otherwise after, SHY_MINIMAP_PLACED.)
		if stacking or not box or (box.foreign and not (MinimapCluster and box == HUD.Adopted(MinimapCluster))) then A.Soon("piece let go") end
		if not stacking then Log.what = box and box.id end
		Now("piece let go")
	end)
	EventRegistry:RegisterCallback("EditMode.SavedLayouts", Log.Asks("Edit Mode saved"), A)
	Shy:On("SHY_HUD_RESIZED", function(box)
		drop.Check()
		return Resized(box)
	end)
	-- (A stacked piece came to the map's foot, left it, showed or hid: the column under it is arranged again.)
	Shy:On("SHY_HUD_STACK", function() A.Soon("stack under the map") end)
	-- (A bar tried in a seat while you carry it, or let go of from there: the screen is arranged for it now, inside
	-- the core's glide, so what moves for it glides there and back with the rest. The stacks count the bar tried,
	-- so this is the arrange the drop would make. Out of a fight only: in one, it waits for the drop as ever.)
	Shy:On("SHY_HUD_PREVIEW", function(box)
		if stacking or InCombatLockdown() or not (box and box.stack) then return end
		A.Apply("bar tried")
	end)
	hooksecurefunc(HUD, "Create", function(def)   -- boxes created after login
		if not (type(def) == "table" and def.window) then A.Soon("piece made") end
	end)
	local tracker = ObjectiveTrackerFrame
	if tracker and type(tracker.UpdateHeight) == "function" then hooksecurefunc(tracker, "UpdateHeight", KeepRoom) end
end
