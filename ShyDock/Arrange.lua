-- Gives every HUD box its default position while one of our layouts is in use. Boxes you've moved stay where they are.
--
-- A box's default position is its "home" (HUD.SetHome). Homes aren't saved, so they're set again at login, after layout
-- changes and for boxes made later. Protected boxes wait until combat ends.
--
-- The column at the top right is, from the top: the minimap, the deck, the menu and the objectives. Without a minimap
-- to line up with, the deck goes by the chat instead. HOMES lists the boxes outside the column.
--
-- With written places (g.set, Places.lua) nothing is worked out: SPOTS lists the boxes, each goes in its rectangle of the
-- set, and the column's rooms are written too. HOMES and the functions that measure are for the old rules (PL.old).
--
-- Names used here:
--   g, now    the layout's plan, and the measurements it was made from (Layout.Plan)
--   deck      the panel holding the guide and group boxes (Deck.lua). They stack up from its "base", header on top.
--   menu      the box with the micro menu and bag bar. Its "tray" can hide in a drawer opened by the "pull".
--   cockpit   the cooldown manager under your character. "Plate" is its background.
--   rack      the housing round a side bar (Rack.lua)
--   by role   layouts that place your unit frames too (g.role is set). The others are "classic".
--   low map   a layout that puts the minimap somewhere other than the top right
--   again     A.Apply reuses the last plan. Making a new one is most of the work.

local ADDON, ns = ...
local T = ns.T
local HUD = Shy.HUD
local Placed = ns.Placed   -- whether you moved or docked a box yourself

local A = {}
ns.Arrange = A

local GAP = ns.Console.SEAM

-- Boxes in the deck, bottom to top.
local DECK = { "shyquest", "shy.party" }
-- Boxes with a switch in the deck's header or its menu. ShyXP has a switch there but no box in the deck.
local TABS = { "shyquest", "shyxp", "shy.party" }

-- The top left corner: the farming session, with the keys guide below it.
local FARM, HOW = "shyfarm", "shy.keys.guide"
local TOP_LEFT = ns.Parts.TOP_LEFT

local ThreatPiece = ns.Parts.ThreatPiece

-- Returns where the top left corner starts, as an offset from the top of the screen. It goes below bars docked to the
-- top edge (now.topStack) and below raid frames.
local function ColumnTop(g, now)
	local corner = TOP_LEFT.y - (now and now.topStack or 0)
	if g and now and g.role then return ns.Parts.CornerTop(g, now, ns.Layout.Fighting(now), IsInGroup()) end
	if not (now and now.raiding) then return corner end
	local frame = IsInRaid() and _G.CompactRaidFrameContainer or _G.PartyFrame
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
		return nil   -- the piece's addon already puts it here
	end
	return "TOPLEFT", "TOPLEFT", TOP_LEFT.x, top
end

-- Returns the threat meter's left, bottom, right, top and most rows. nil while ShyThreat is off.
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

-- Returns the home of the pings and markers strip: by your target's frames in role layouts, else beside the cooldown
-- manager on the side without tracked bars.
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
	local plate, foot = c.rects.box, ns.Parts.PlateFoot(c)
	if c.barsSide == "right" then return "BOTTOMRIGHT", "BOTTOM", plate[1] - ns.Console.SEAM, foot end
	return "BOTTOMLEFT", "BOTTOM", plate[3] + ns.Console.SEAM, foot
end

local COLUMN_GAP = ns.Console.SEAM
local TRACKER = "shyquest-tracker"   -- the game's objectives tracker. Shy.wings.tracker is how far its art sticks out.
local LIST = "shyquest-objectives"   -- ShyQuest's tracker, in the same place
local List

-- The loot rolls and the game's loot window. Sizes are in UIParent units. The tables are reused.
local LOOT = { rolls = {}, loot = {}, top = {}, s = {}, setting = "lootundermouse" }
A.Loot = LOOT

function LOOT.Frame() return rawget(_G, "LootFrame") end

-- Whether we may move the loot window. Not if it opens at the cursor, on a gamepad, or if you moved it in Edit Mode.
function LOOT.Seatable()
	local frame = LOOT.Frame()
	if not (frame and HUD.Adopted(frame)) then return false end
	if C_CVar.GetCVarBool("lootUnderMouse") or InputUtil.IsGamepadUIEnabled() then return false end
	return frame:IsInDefaultPosition()
end

-- How far ShySkin's header sticks out above the window.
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

function LOOT.RollsAt(g, now)
	local plan = LOOT.Plan(g, now)
	local r = plan and plan.rolls
	if r then return "BOTTOMLEFT", "BOTTOM", r[1], r[2] end
	return nil
end

-- Moves the loot window to its place in `plan` (LOOT.Plan). nil gives it back to the game.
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

-- Homes for boxes outside the column. Boxes with `stack` are piled up over the chat in this order.
--   at(g, now)   returns box point, screen point, x, y and an optional scale. nil: back to the place its addon gave it.
--   width(g, now)  the width to give it there
--   piece        part of the cooldown manager while `at` returns something: you can't move it separately
--   follows      stays by the cooldown manager as that moves, but you can move it separately
--   joins, bay   while joins() is true, a `follows` box is treated as a `piece` placed by bay.at
--   stack        height to keep for it over the chat
--   alone        only stack it if this box exists. Otherwise use `at`.
local HOMES = {
	{ id = "shyrogue-combo",
		piece = true,
		at = function(_, now)
			local c = ns.Layout.Cockpit(now)
			local slot = c.rects.blades
			if slot then return "BOTTOMLEFT", "BOTTOM", slot[1], slot[2], c.scales.blades end
		end },
	{ id = ns.Parts.STRIP_ID,   -- pings and markers
		follows = true,
		at = function(g, now) return StripAt(g, now) end,
		joins = function() return T.db.joined end,
		bay = { at = function(_, now)
			if not ns.Cockpit.rect then return nil end
			local bay = ns.Layout.Cockpit(now).strip
			return "BOTTOMLEFT", "BOTTOM", bay.left, bay.bottom
		end } },
	{ id = "shyskin.durability",   -- the armor figure
		at = function(g, now)
			local box = HUD.Find("shyskin.durability")
			local scale = box:GetScale()
			local _, _, r, t = ns.Parts.Stand(now, box:GetWidth() * scale, box:GetHeight() * scale, g, ThreatPiece(),
				g and g.role and ns.Layout.Fighting(now) or nil)
			return "TOPRIGHT", "BOTTOM", r, t
		end },
	{ id = "shywarrior-shout",   -- the shout reminder, when the shout isn't on your bars
		at = function(_, now)
			if not ns.Cockpit.rect then return "CENTER", "CENTER", 0, -140 end
			local plate = ns.Layout.Cockpit(now).rects.box
			return "BOTTOM", "BOTTOM", (plate[1] + plate[3]) / 2, plate[4] + 3 * GAP
		end },
	{ id = "shythreat",
		at = function(g, now)
			local l, b, r, t = ThreatSlot(g, now)
			if not l then return nil end
			if g.role then return "TOPLEFT", "BOTTOM", l, t end
			return "BOTTOMRIGHT", "BOTTOM", r, b
		end,
		width = function(g, now)
			local l, _, r = ThreatSlot(g, now)
			return l and r - l or nil
		end,
		placed = function()
			local threat = Shy.addons.Threat
			if threat and threat.Room then threat:Room() end
		end },
	{ id = "shybuffs-shelf",   -- normally docked to the map
		at = function(_, now)
			if not (now and now.low and T:MapLow()) then return nil end
			local C = ns.Console
			return "TOPRIGHT", "TOPRIGHT", -(C.CORNER + now.map.width + C.SEAM), -C.CORNER - (now.topStack or 0)
		end },
	{ id = "game.GroupLootContainer", at = function(g, now) return LOOT.RollsAt(g, now) end },
	{ id = FARM, at = FarmAt },
	{ id = HOW, at = HowAt },
	{ id = "shyrogue-poisons", stack = 134 },
	{ id = "shyrogue-lockboxes", stack = 90 },
	{ id = "shyxp", stack = 150,   -- keep last, so its room doesn't push anything up while it's hidden
		alone = "shyquest", at = function() return "TOPRIGHT", "TOPRIGHT", -310, -230 end },
}

local original = setmetatable({}, { __mode = "k" })   -- box -> the home its addon gave it
local watched = setmetatable({}, { __mode = "k" })    -- deck boxes hooked for OnShow/OnHide/OnSizeChanged
-- For each box in the deck: its height when it was last stacked, or false if it was hidden.
local summed = setmetatable({}, { __mode = "k" })
-- The same for widths: { HUD.OwnWidth or false, actual width }.
local summedWide = setmetatable({}, { __mode = "k" })
-- waiting: true if A.Apply has to run after combat, "pieces" if only Pieces has to. soon: A.Apply runs next frame.
local waiting, soon
-- The last MOST runs of A.Apply: who asked, why a new plan was made, garbage and time. For /shy dock arranges.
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
-- Returns a callback for A.Soon that ignores the arguments a hook or event passes.
function Log.Asks(why)
	return function() A.Soon(why) end
end
local room   -- the tracker height we set. nil while the game controls it.
local theirs -- the tracker height the game last set, for LetGo to restore
local fitted = setmetatable({}, { __mode = "k" })     -- box -> its width before the column resized it
local loose  -- the tracker isn't clamped to the screen (see Clamp)

-- The game keeps resetting the tracker to its full height, even in combat. If it was clamped to the screen then, it
-- would be pushed up over the deck. Unclamped, it runs off the bottom instead. Don't call this while Held.
local function Clamp(tracker, on)
	if on == not loose then return end
	loose = not on
	tracker:SetClampedToScreen(on)
end

-- The tracker is only protected while something secure is parented to it. Its quest item buttons aren't.
local function Held(tracker)
	return InCombatLockdown() and tracker:IsProtected()
end

-- Gives the tracker back to the game.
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

-- Restores the widths of the deck and its boxes.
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

-- Whether that's already the box's home. Takes plain values so callers don't build a table just to ask.
local function Has(box, point, to, x, y)
	local p = box.defaultPoint
	return p ~= nil and p[1] == point and p[2] == to and p[3] == x and p[4] == y
end

-- Sets a box's home, with an optional scale. Returns false if you've moved the box. It still gets the home then, so it
-- snaps back when you drop it close by.
local function Home(box, scale, point, to, x, y)
	if box.foreign then return false end
	original[box] = original[box] or box.defaultPoint
	if not Has(box, point, to, x, y) or box.givenScale ~= scale then HUD.SetHome(box, { point, to, x, y }, scale) end
	return not Placed(box)
end

-- Restores the home the box's addon gave it.
local function GiveBack(box)
	local point = original[box]
	if not point then return end
	original[box] = nil
	box.arranged = nil
	HUD.Fix(box, nil)
	HUD.SetDocked(box, false)
	HUD.SetCarried(box, false)
	HUD.SetStill(box, false)
	-- A box with followFn works out its home again. `point` may be out of date.
	if box.followFn then HUD.SetHome(box, nil)
	elseif not Same(box.defaultPoint, point) then HUD.SetHome(box, point) end
end

-- Places a `piece` from HOMES.
local function Piece(box, def, now)
	local point, screenPoint, x, y, scale = def.at(nil, now)
	if not point then return GiveBack(box) end
	HUD.SetStill(box, true)   -- also forgets any saved position
	Home(box, scale, point, screenPoint, x, y)
	HUD.SetDocked(box, true)
end

-- Places a `follows` box from HOMES.
local function Free(box, def, now, g)
	if def.joins and def.joins() and def.bay.at(g, now) then return Piece(box, def.bay, now) end
	HUD.SetDocked(box, false)
	HUD.SetStill(box, false)
	local point, to, x, y = def.at(g, now)
	if not point then return GiveBack(box) end
	Home(box, nil, point, to, x, y)
end

-- The menu box. Its rows are the game's micro menu and bag bar.
--   A.menu     { box, placed, pull, bay }. pull and bay (the tray) are { left, bottom, right, top } from the box's top
--              right corner in its units. A.Live turns them into screen positions.
--   A.parked   the drawer is closed and the rows are "parked": scaled down to PARKED, so they don't take clicks while
--              you can't see them
local ROWS = { { "MicroMenuContainer", "menu" }, { "BagsBar", "bags" } }
local PARKED = 0.05
local MENU = "shydock-menu"
local rowsGiven = setmetatable({}, { __mode = "k" })   -- rows with a home set here
-- Tables reused by every pass, so an unchanged one makes no garbage.
local rowsHeld = { menu = {}, pull = {}, bay = {}, rel = {}, kept = setmetatable({}, { __mode = "k" }), full = {}, column = {},
	ask = {}, rows = {}, boxes = {}, panel = { map = {} }, PANEL = {}, stack = {}, foot = {} }
-- Returns the arguments for Console.Column, with `column` as the rows.
function rowsHeld.Ask(now, column)
	local ask = rowsHeld.ask
	ask.screen, ask.height, ask.map, ask.column = now.screen, now.height, now.map, column
	ask.drawer, ask.tucked, ask.right, ask.topStack = now.drawer, now.tucked, now.right, now.topStack
	return ask
end
rowsHeld.PANEL.__index = function(_, key) return rowsHeld.under[key] end
setmetatable(rowsHeld.panel, rowsHeld.PANEL)
-- Boxes anchored to the one you're dragging (hang.Pick). rowX and rowY are each row's offset from the menu's top right
-- after the last pass, deck is each deck box's offset from the deck's bottom.
local hang = { n = 0, rowX = setmetatable({}, { __mode = "k" }), rowY = setmetatable({}, { __mode = "k" }),
	deck = setmetatable({}, { __mode = "k" }) }

local function RowBox(name)
	local frame = _G[name]
	local box = frame and HUD.Adopted(frame)
	if box and not Placed(box) then return box end
end

local function MenuGone()
	local had = A.menu ~= nil
	A.menu, A.parked = nil, false
	local box = HUD.Find(MENU)
	if not box then return end
	HUD.Fix(box, nil)
	if had or box:IsShown() then HUD.Update(box) end
end

local function RowsBack()
	for box in pairs(rowsGiven) do
		rowsGiven[box] = nil
		HUD.SetCarried(box, false)
		if box.given then HUD.SetHome(box, nil) end
	end
	MenuGone()
end

-- Turns A.menu.pull or A.menu.bay into left, bottom, right, top on screen, in UIParent units. nil if the menu hasn't
-- been placed yet.
function A.Live(rel)
	local box = A.menu and A.menu.box
	if not (box and rel) then return nil end
	local k = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local right, top
	-- If it's where the plan put it, use its home. The frame itself may not have moved there yet.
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

-- Gives rows you've moved out of the menu their home in it, so they snap back when dropped close by. Clears the home of
-- every other row not in `kept`.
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

-- Returns `now` with the column lined up with the minimap's right edge. It's one shared table that reads the rest from
-- `now` (rowsHeld.PANEL).
-- wide: the column's width. nil: Console.DECK.
local function OnPanel(now, left, right, wide)
	local panel = rowsHeld.panel
	rowsHeld.under = now
	panel.map.width, panel.map.height = wide or ns.Console.DECK, now.map.height
	panel.right = now.screen / 2 - (UIParent:GetWidth() - right)
	return panel
end

local function RelRect(rect, right, top, into)
	into = into or {}
	into[1], into[2], into[3], into[4] = rect[1] - right, rect[2] - top, rect[3] - right, rect[4] - top
	return into
end

-- Places the menu and its rows below `under`, or below the map if nil. Returns the column's plan (Console.Column).
-- Returns nil if there's no menu or you moved it, so the column needs no room for it.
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
	-- With the drawer closed, the box is only as tall as the pull.
	local right, top = column.right, column.pull and column.pull[4] or column.tray[4]
	local opened = HUD.IsUnlocked() and ns.Drawers ~= nil and ns.Drawers.Out()   -- open in Edit Mode, but not pinned
	local tall = (column.pull and now.tucked and not opened) and ns.Console.PULL or top - column.tray[2]
	-- Setting a home while the menu is dragged makes it jump back. Its rows are anchored to it until you drop it.
	local towing = HUD.IsDragging(menu) or (HUD.Riding and HUD.Riding(menu))
	if not towing then
		HUD.Resize(menu, right - column.tray[1], tall)
		Home(menu, nil, "TOPRIGHT", "TOPRIGHT", right - half, top - H)
	end
	local had = A.menu
	local held = rowsHeld.menu
	held.box, held.placed = menu, Placed(menu)
	held.pull = column.pull and RelRect(column.pull, right, top, rowsHeld.pull) or nil
	A.menu = held
	if not had or not menu:IsShown() then HUD.Update(menu) end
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
				HUD.Apply(box)   -- undoes HUD.Attach
			end
		end
		HUD.SetCarried(box, true)   -- moves with the menu, not separately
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

A.rowFit = setmetatable({}, { __mode = "k" })   -- row -> its scale when not parked, or false for none
-- Parks the rows or brings them back. Only changes their scale, so it's much cheaper than A.Apply.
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

-- The side bars sit outside the chat and damage meter. If you move one of those away, its side bar gets a home by the
-- action bars instead (Rack.Dock).
local racksGiven = setmetatable({}, { __mode = "k" })   -- side bars with a home set here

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

-- When none of our layouts is in use, the game puts the minimap and side bars right at the edge of the screen. That
-- cuts off our frames round them, so Margins moves them in a little. They go back while Edit Mode is open.
--   near    a side bar this close to the right edge gets moved
--   least   ignore moves smaller than this
local MARGIN = { bars = { "MultiBarRight", "MultiBarLeft" }, near = 60, least = 0.5, list = {} }
local marginGiven = setmetatable({}, { __mode = "k" })   -- boxes moved in
local function MarginsBack()
	local moved = false
	for box in pairs(marginGiven) do
		marginGiven[box] = nil
		if box.given then HUD.SetHome(box, nil) end
		moved = true
	end
	return moved
end
-- Returns how far the frame is from where the game would put it, and whether that's known. Margins measures from there,
-- so a frame also moves back out when there's room again.
local function FromHome(frame)
	local box = HUD.Adopted(frame)
	if not box then return 0, 0, false end
	local dx, dy = HUD.HomeShift(box, true)
	if not dx then return 0, 0, false end
	return dx, dy, true
end
-- Moves a frame dx, dy from where the game would put it. Close to 0 puts it back.
local function Step(frame, dx, dy)
	local box = HUD.Adopted(frame)
	if not box or Placed(box) then return end
	-- A home set while you drag or resize it would fight the mouse. Dragging something else is fine.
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
	local cluster = MinimapCluster
	if cluster then
		local skin = Shy.addons.Skin
		local _, _, right, top
		if skin and skin.MinimapPanel then _, _, right, top = skin:MinimapPanel() end
		if not right then _, _, right, top = ns.Console.Rect(cluster) end
		if right then
			local hx, hy = FromHome(cluster)
			right, top = right + hx, top + hy
			local stack = HUD.Stacked(HUD.ScreenEdge("top"), "BOTTOM")
			-- The default minimap has no panel of ours, so it needs no gap from the screen's edge.
			local gap = skin and skin.MinimapBare and skin:MinimapBare() and 0 or inset
			Step(cluster, math.min(0, sw - gap - right), math.min(0, sh - gap - stack - top))
		end
	end
	-- Both side bars move by the same amount.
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

-- Limits the deck's boxes that can lay themselves out shorter (box.room) to what's free in the column, so they never
-- reach the menu or the threat meter under them. `tall` is the deck's room in UIParent units. nil lifts the limits, for
-- a deck you moved. most: with written places, while the menu above is open, the height the deck has to stay in (box.room).
local limited = setmetatable({}, { __mode = "k" })   -- boxes with a limit set here
local function DeckRoom(boxes, tall, most, less)
	for box in pairs(limited) do
		local keep = false
		for _, other in ipairs(tall and boxes or {}) do keep = keep or other == box end
		if not keep then
			limited[box], box.arranged = nil, nil
			box.room(nil)
		end
	end
	if not tall then return end
	local base = ns.Deck.base
	local head = (base:GetHeight() + ns.Deck.Head(true)) * base:GetScale()
	tall, most = tall - head, most and most - head
	for _, box in ipairs(boxes) do
		if box.room then
			local free = tall
			for _, other in ipairs(boxes) do
				if other ~= box and other:IsShown() then free = free - other:GetHeight() * other:GetScale() end
			end
			-- `arranged` keeps ShyDock's Meter.lua from setting another limit.
			limited[box], box.arranged = true, true
			box.room(math.max(0, free), most and math.max(0, free + most - tall) or nil, most and less or nil)
		end
	end
end

-- Takes the boxes out of the deck and gives them back to their addons.
local function DeckBack()
	Unfit()
	DeckRoom(nil)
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

-- keep: boxes that stay where they are, or nil.
local function Restore(keep)
	DeckBack()
	for box in pairs(original) do
		if not (keep and keep[box]) then GiveBack(box) end
	end
	LetGo()
	List(nil)
	RowsBack()
	if RacksBack() then ns.Rack.Touch() end
	LOOT.Seat(nil)
end

-- Arranges the column again when the box shows, hides or changes size.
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

-- Returns left, bottom, right, top of the game's minimap at its home, in UIParent units.
local function GameMap()
	local cluster = MinimapCluster
	if not cluster then return nil end
	local left, bottom, right, top = Shy.UI.ScreenRect(cluster)
	if not left then return nil end
	local dx, dy = HUD.HomeShift(HUD.Adopted(cluster))
	return left + dx, bottom + dy, right + dx, top + dy
end

-- With a low map, the column still starts in the top right corner. Returns the rect it hangs under there: now.map is
-- empty or your target's frames then. nil when the map is in its usual place.
local function Head(now)
	if not (now and now.low) then return nil end
	local CORNER = ns.Console.CORNER
	local right, top = UIParent:GetWidth() - CORNER, UIParent:GetHeight() - CORNER - (now.topStack or 0)
	return right - now.map.width, top - now.map.height, right, top
end

-- Returns left, bottom, right of what the column hangs under: the minimap with any info bars docked to it. nil if its
-- position isn't known.
local function Panel(now)
	local left, bottom, right = Head(now)
	if left then return left, bottom, right end
	local skin = Shy.addons.Skin
	if skin and skin.MinimapPanel then left, bottom, right = skin:MinimapPanel(true) end
	if not left then left, bottom, right = GameMap() end
	if left and MinimapCluster then bottom = bottom - HUD.Stacked(HUD.Adopted(MinimapCluster), "BOTTOM") end
	return left, bottom, right
end

-- Places a low map at g.low: bottom right, bottom middle or top left.
-- ShySkin may flip the map's header to its bottom there, which moves the panel inside the cluster. We can't know by how
-- much beforehand, so each pass measures how far off the panel is, corrects the home and runs again, up to MOST times.
--   BY, CORNER   the anchor point for each value of L.MapAt, which is also the point the map resizes from
--   given        the home we set
--   at, tries    the target of the corrections, and how many were made for it
--   held         you're dragging the map
local lowMap = { tries = 0, MOST = 6, BY = { mid = "BOTTOM", west = "TOPLEFT" }, CORNER = "BOTTOMRIGHT" }
local function LowMap(now, g)
	local box = MinimapCluster and HUD.Adopted(MinimapCluster)
	local skin = Shy.addons.Skin
	local at = now and now.low and g and g.low
	if not (box and at) then
		-- `now` is nil on a layout that isn't ours.
		if skin and skin.SizeMap then skin:SizeMap(now and ns.Layout.MapShare() or nil) end
		if box and lowMap.given then
			HUD.HeldBy(box, nil)
			HUD.StandsUp(box, nil)
			HUD.SetHome(box, nil)
		end
		lowMap.given, lowMap.at, lowMap.tries = nil, nil, 0
		return
	end
	-- The header goes at the bottom if the layout says so (mapHead), or if the map is in the lower half of the screen.
	local role = ns.Console.ROLE[now.style]
	local side = role and role.mapHead
	local foot = side == "foot" or (side == nil and at[2] <= UIParent:GetHeight() / 2)
	HUD.StandsUp(box, foot)
	if (lowMap.held and HUD.InHand()) or Placed(box) then return end
	lowMap.held = nil
	local by = lowMap.BY[ns.Layout.MapAt(now)] or lowMap.CORNER
	HUD.HeldBy(box, by)
	if lowMap.given and lowMap.given[1] ~= by then lowMap.given = nil end
	-- Resizing the map changes its home (HUD.KeepHeld). Correct from that one.
	if lowMap.given and box.given and box.given ~= lowMap.given and box.given[1] == by then lowMap.given = box.given end
	-- x in the plan is measured from the middle of the screen.
	local half, HAIR = UIParent:GetWidth() / 2, ns.Console.HAIR
	-- Start counting again if the target moved. The measured width changes by tiny amounts as the map moves, so compare
	-- with a tolerance. Keep `given`: guessing again would make the map jump back and forth.
	local was = lowMap.at
	if not was or math.abs(was[1] - at[1]) > HAIR or math.abs(was[2] - at[2]) > HAIR or math.abs(was[3] - at[3]) > HAIR then
		lowMap.at, lowMap.tries = { at[1], at[2], at[3] }, 0
	end
	-- ShySkin can shrink the map but keep its header's size. Without it, the whole cluster is scaled.
	local scale = role and role.mapScale or nil
	if skin and skin.SizeMap then
		if skin:SizeMap(ns.Layout.MapShare()) then A.Soon("low map sized") end
		scale = nil
	end
	if not lowMap.given then
		-- First guess.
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
	-- Measure at the anchor point, so a plan made for another map size doesn't push it aside.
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

-- Some role layouts put unit frames, the group or the threat meter on top of the chat (its "roof"). Returns `y` raised
-- above any of those in the way of the stack, whose left edge is `left`.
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

local TRACKER_MIN = 120
local ZERO_REACH = { 0, 0, 0, 0 }

-- With written places, the menu, the guide and the quest list share one column. What the open menu needs, the guide and
-- the list make room for (pushed.Below, pushed.Above).
--   LEAST    the least height of the objectives while the menu is open. On a short screen the guide leaves them no more
--   CLOSED   the same while it's closed, in a set with the menu under the quests
--   ROOM     the least height that a taller minimap, or info bars under it, leave the guide, the list and the menu
--   below    whether the set has the menu under the quests
--   by       how far the menu above the guide moves the guide's top down, in UIParent units (pushed.By)
--   tall     with the menu under the quests: its height as it is now with the gap above it, in UIParent units
--   listed   whether an objectives list was in the column at that pass
--   stacked  the height of the info bars docked under the minimap at that pass. nil: the column isn't under the map
-- by, tall and listed keep their values in combat, so the column only moves out of combat.
local pushed = { LEAST = 40, CLOSED = 80, ROOM = 240, below = false, by = 0, tall = 0, listed = false }

-- Arranges the column again when an objectives list came or went since the last pass.
function pushed.Look()
	if (pushed.below or pushed.by > 0) and A.written and pushed.Listed() ~= pushed.listed then A.Soon("objectives shown") end
end

-- Runs after the tracker's UpdateHeight. The game resets it to its Edit Mode height each time it's shown, and in
-- ManageFramePositions, even in combat. This sets ours again.
local function KeepRoom(frame)
	local height = frame:GetHeight()
	if not issecretvalue(height) then theirs = height end
	pushed.Look()
	if not room then return end
	if Held(frame) then
		waiting = true
		return
	end
	if math.abs(frame:GetHeight() - room) > ns.Console.HAIR then frame:SetHeight(room) end
end

-- Places the game's tracker with its top at `y`, its right edge at `right`, and room down to `floor`. least: its least
-- height, TRACKER_MIN if nil.
local function Tracker(right, y, floor, least)
	local tracker = HUD.Find(TRACKER)
	if not tracker then
		room = nil
		return
	end
	if Placed(tracker) then
		-- You moved it, so give it the game's height back.
		if room and Held(tracker) then
			waiting = true
			return
		end
		if room and theirs and math.abs(tracker:GetHeight() - theirs) > ns.Console.HAIR then tracker:SetHeight(theirs) end
		room = nil
		Clamp(tracker, true)
		-- It keeps a home in the column, so it snaps back when dropped close by.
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
	local height = math.max(least or TRACKER_MIN, y - floor - reach[2] - reach[4])
	room = height
	Clamp(tracker, false)
	if math.abs(tracker:GetHeight() - height) > ns.Console.HAIR then tracker:SetHeight(height) end
	local x, top = right - reach[3] - UIParent:GetWidth(), y + reach[2] - UIParent:GetHeight()
	local was = tracker.given
	if not (was and was[1] == "TOPRIGHT" and was[2] == "TOPRIGHT" and was[3] == x and was[4] == top) then
		HUD.SetHome(tracker, { "TOPRIGHT", "TOPRIGHT", x, top })
	end
end

-- The same for ShyQuest's tracker. Without `right` there's no column, and it goes back to its default place.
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

-- Callbacks from files loaded after this one, run on every A.Apply.
local also = {}
A.On = On
function A.Also(fn)
	also[#also + 1] = fn
end

-- Returns the boxes in `ids` that can go in the deck now, filled into `into` if given. `free` leaves out boxes you've
-- docked somewhere else.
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
-- Reused lists for Boxes. DECK is the argument for HUD.Docks.Console.
local lists = { deck = {}, tabs = {}, held = {}, stacked = {}, DECK = { deck = true } }

-- Whether anything could go in the deck.
function A.Decks()
	for _, id in ipairs(DECK) do
		local box = HUD.Find(id)
		if box and box.toggle and not box.secure then return true end
	end
	return false
end

-- Returns the chat's left edge, past the side bar there, from the middle of the screen. Measured, since you may have
-- resized the chat. Uses the plan's value if you've moved it away from the bars.
local function ChatEnd(g)
	if g.line then return g.deck.left end
	local planned = g.left
	local left, _, right = Shy.UI.ScreenRect(ChatFrame1, true)
	if not left then return planned end
	local reach, middle = ns.Layout.ChatReach(), UIParent:GetWidth() / 2
	if math.abs(right - middle - g.chat.right) > 2 then return planned end
	local rack = g.rack.left and g.rack.width + ns.Console.SEAM or 0
	return left - middle - (reach and reach[1] or 0) - rack
end

-- Returns the height of `boxes` and the header above the deck's base, in the base's units, and the boxes' height on
-- screen.
local function Tall(boxes, base)
	local rise = 0
	for _, box in ipairs(boxes) do
		if box:IsShown() then rise = rise + box:GetHeight() * box:GetScale() end
	end
	return rise / base:GetScale() + ns.Deck.Head(rise > 0), rise
end

-- The `hold` callback for HUD.SetDocked. When you resize a box in a deck you've moved, this shifts the deck so the
-- opposite edge stays still. At its home, the deck is anchored and needs no help.
local function Held(_, dx, dy, done)
	local base = ns.Deck.base
	if not base or not HUD.IsPlaced(base) then return end
	local left, bottom = base:GetLeft(), base:GetBottom()
	if not left then return end
	HUD.SetOver(base, Tall(Boxes(DECK, lists.deck, true), base))
	local s = base:GetEffectiveScale() / UIParent:GetEffectiveScale()
	left, bottom = left + dx / s, bottom + dy / s
	if math.abs(left - base:GetLeft()) > 0.01 or math.abs(bottom - base:GetBottom()) > 0.01 then
		HUD.SetSpot(base, { x = left, y = bottom, scale = HUD.Act.Keep(base).scale, over = base.over })
	end
	if done then HUD.Act.Remember(base) end
	A.Apply("deck sized")
end

-- Puts the deck's base at x, y with its boxes on top and the header above them. Returns the top. If you moved or docked
-- the deck, it's built there instead and `y` comes back unchanged.
-- `right` and `under` are the top right corner to hang from, below the map.
local edges = {}   -- where one box ends and the next begins
local function Deck(x, y, right, under)
	for box in pairs(summed) do summed[box] = nil end
	local boxes = Boxes(DECK, lists.deck, true)
	local base = ns.Deck.Show(Boxes(TABS, lists.tabs))
	if not base then return y end
	local scale = base:GetScale()
	local free
	-- While it's dragged or docked, the boxes are anchored to the base.
	local towing = HUD.IsDragging(base)
	local host = HUD.HostOf(base)
	local over, rise = Tall(boxes, base)
	HUD.SetOver(base, over)
	if towing or host or not Home(base, nil, "BOTTOMLEFT", "BOTTOM", x, y) then
		free = y
		right, under = nil, nil
		if host and not towing then
			-- The top stays at the host, so the base moves down as the boxes grow.
			local was = ns.Deck.Over()
			ns.Deck.Stand(rise)
			if not was or math.abs(over - was) > 0.01 then HUD.Apply(base) end
		end
		x, y = base:GetLeft() * scale - UIParent:GetWidth() / 2, base:GetBottom() * scale
	end
	local floor = y
	y = y + base:GetHeight() * scale
	local top = y
	for i = #edges, 1, -1 do edges[i] = nil end
	ns.Deck.Only(boxes)
	for _, box in ipairs(boxes) do
		-- Drop saved positions from when boxes could be taken out of the deck.
		if HUD.IsPlaced(box) or (box.nodock and HUD.DockedByHand(box)) then HUD.Forget(box) end
		local docked
		if towing or host then
			docked = true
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
		HUD.SetCarried(box, docked)   -- moves with the deck, not separately
		ns.Deck.Hold(box, docked)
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

-- What the column was last arranged for, and what it would be arranged for now. Some changes have no event, like a deck
-- box becoming available, so Deck.lua calls A.Watch to compare the two.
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

-- Whether an objectives list shows in the column under the menu.
local function Listed()
	local tracker, list = HUD.Find(TRACKER), HUD.Find(LIST)
	local frame = tracker and not Placed(tracker) and (tracker.foreign or tracker)
	return (frame and frame:IsVisible()) or (list and list.room and list:IsShown() and not Placed(list)) or false
end
function pushed.Listed() return Listed() and true or false end

-- Returns the top of the column, whose written one is `top`. Under the minimap it is GAP below the panel and the info bars
-- docked to it. The panel's height depends on the border of the look and on the size you gave the map, so the plan's
-- measured one counts.
function pushed.Top(set, now, top)
	pushed.stacked = nil
	local map, panel, HAIR = set.map, now.low or now.map, ns.Console.HAIR
	local box = MinimapCluster and HUD.Adopted(MinimapCluster)
	if not (map and panel and box) or Placed(box) or panel.width == ns.Layout.MAP_UNREAD and panel.height == panel.width
		or math.abs(map[3] - set.guide[3]) > HAIR or math.abs(map[2] - GAP - top) > HAIR then
		return top
	end
	local tall = top - math.min(set.guide[2], set.menu[2])
	pushed.stacked = HUD.Stacked(box, "BOTTOM")
	return top - math.min(panel.height + pushed.stacked - map.h, math.max(0, tall - pushed.ROOM))
end

-- Returns how far the open menu moves the guide's top down from `top`, its place under a menu with the tallest header, in
-- UIParent units. While the drawer is closed the menu's lower edge is its header's, so the result is below 0 for a look
-- with a low header. 0 without a menu, and with one you moved that isn't over the guide's top. A menu that Edit Mode opens
-- without pinning it counts as closed and lies over the guide, so the guide is in the place it has in play.
function pushed.By(room, now, top)
	if not A.menu then return 0 end
	local left, bottom, right, header = A.Live(A.menu.bay)
	if not left then return 0 end
	if A.menu.pull then
		_, header = A.Live(A.menu.pull)
		if now.tucked then bottom = header end
	end
	if A.menu.placed then
		local half, HAIR = UIParent:GetWidth() / 2, ns.Console.HAIR
		if A.menu.pull and now.tucked or right - half <= room[1] + HAIR or left - half >= room[3] - HAIR
			or header < top - HAIR then return 0 end
		return math.max(0, math.min(top - room[2], top + GAP - bottom))
	end
	return top + GAP - bottom
end

-- Returns the height of the quest list's share of the guide's room when the menu takes `less` of it. That comes from the
-- list first, down to TRACKER_MIN, or to nothing while no list shows. The guide gets shorter only after that.
function pushed.Share(room, less)
	if less <= 0 then return room.list end
	return math.min(room.list, math.max(pushed.listed and TRACKER_MIN or 0, room.list - less))
end

-- The plans from the last pass: g, now, and the cooldown manager's (c) and its combat one (fight).
local kept = {}

-- When you pick up a box, what belongs to it is anchored to it, so the game moves them together and nothing runs while
-- you drag. A.Apply undoes this when you let go.
--   dragging the deck       its boxes
--   dragging the menu       its rows (also when the menu is docked to what you're dragging)
--   resizing the map        everything in the column under it. Dragging the map leaves the column where it is.
function hang.On(box, to, point, x, y)
	for i = 1, hang.n do
		if hang[i] == box then return end
	end
	HUD.Attach(box, to, point, point, x, y)
	hang.n = hang.n + 1
	hang[hang.n] = box
end
-- Anchors `box` to the bottom right corner of `to`, at its current distance.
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
-- The same for the cooldown manager. `to` is the frame that stands in for it while you drag it in Edit Mode (Move.lua),
-- with its left at `tl` and bottom at `tb`.
function A.Hang(to, tl, tb)
	if not On() then return end
	for _, def in ipairs(HOMES) do
		local box = (def.piece or def.follows) and HUD.Find(def.id)
		-- With written places only what is docked to it moves along.
		local by = box and (box.docked or (def.follows and original[box] and not (kept.g and (kept.g.role or kept.g.set))))
		if by and box:IsShown() and not Placed(box) then
			local l, b = HUD.Act.Rect(box)
			if l then
				local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
				hang.On(box, to, "BOTTOMLEFT", (l - tl) / s, (b - tb) / s)
			end
		end
	end
end

-- The boxes that stand alone in the written places (Places.lua). HOMES is for the old rules.
--   key      the piece in the set. at: which corner of the box goes to that corner of its rectangle
--   wide     as wide as its rectangle
--   fix      docked to another piece by default (HUD.Fix). An entry with `dock` in the set leaves it docked
--   by       the HOMES entry whose piece, joins and bay it uses
local SPOTS = {
	-- Only a warrior has the shout reminder, so combo points outside the cooldown manager go there.
	{ id = "shyrogue-combo", key = "shout", at = "BOTTOM", by = HOMES[1] },
	{ id = ns.Parts.STRIP_ID, key = "strip", at = "BOTTOMLEFT", by = HOMES[2] },
	{ id = "shyskin.durability", key = "stand", at = "TOPRIGHT" },
	{ id = "shywarrior-shout", key = "shout", at = "BOTTOM" },
	-- By its bottom: the room fits the tallest header a look has, and with a lower one the box still touches the damage meter.
	{ id = "shythreat", key = "threat", at = "BOTTOMLEFT", wide = true, room = function()
		local threat = Shy.addons.Threat
		if threat and threat.Room then threat:Room() end
	end },
	{ id = "shybuffs-shelf", key = "buffs", fix = true },
	{ id = "shybuffs-debuffs", key = "debuffs", fix = true },
	{ id = "shybuffs-missing", key = "missing", fix = true },
	-- Only in the set for the game's layouts. In ours it docks under the damage meter.
	{ id = "shypanel.right", key = "info", fix = true, wide = true },
	{ id = "shybuffs-cure", key = "cure", at = "BOTTOM" },
	{ id = "game.GroupLootContainer", key = "rolls", at = "BOTTOMLEFT" },
	{ id = FARM, key = "farm", at = "TOPLEFT" },
	{ id = HOW, key = "keys", at = "TOPLEFT" },
	{ id = "shyrogue-poisons", key = "poisons", at = "BOTTOMLEFT" },
	{ id = "shyrogue-lockboxes", key = "lockboxes", at = "BOTTOMLEFT" },
	{ id = "shyxp", key = "shyxp", at = "BOTTOMLEFT" },
}

-- The x and y of a corner of a rectangle.
local function CornerOf(r, at)
	local x = at:find("LEFT") and r[1] or at:find("RIGHT") and r[3] or (r[1] + r[3]) / 2
	return x, at:find("TOP") and r[4] or r[2]
end

local function Spot(box, def, now, g)
	local by = def.by
	local part = by and (by.piece and by or by.joins() and by.bay)
	if part and part.at(g, now) then return Piece(box, part, now) end
	if by then
		box.arranged = true   -- its addon leaves its home alone
		HUD.SetDocked(box, false)
		HUD.SetStill(box, false)
	end
	local r = g.set[def.key]
	local at = def.at
	local scale = r.scale and r.scale ~= 1 and r.scale or nil
	if def.fix then
		if r.dock then
			HUD.Fix(box, nil)
			return GiveBack(box)
		end
		-- The rows grow away from the edge of the screen they are written from: points 1, 4 and 7 are the left ones.
		local left = r.point % 3 == 1
		-- grow=up: more rows go up from the bottom of the room. start=left: the first piece is at the left end.
		local up = r.grow == "up"
		left = left or r.start == "left"
		at = (up and "BOTTOM" or "TOP") .. (left and "LEFT" or "RIGHT")
		HUD.Fix(box, { r.w, r.h, left, up or nil, scale })
	end
	local x, y = CornerOf(r, at)
	if Home(box, scale, at, "BOTTOM", x, y) and def.wide then HUD.Fit(box, r.w / box:GetScale()) end
	if def.room then def.room() end
end

-- The width of the menu, the guide and the quests with written places. It is the written one, which is the minimap's in
-- every set with the map in the same column. A map you've resized sets it as long as it is still in that column, but not
-- with a copy saved by an older version (set.holds): the column keeps the width it had then until a layout is picked.
local COLUMN_MOST = 520
local function ColumnWide(set)
	local room, skin = set.guide, Shy.addons.Skin
	if not set.holds then return room.w end
	local wide = skin and skin.OwnMapWidth and skin:OwnMapWidth()
	if not wide then return room.w end
	local _, _, right = skin:MinimapPanel()
	if not right or math.abs(right - UIParent:GetWidth() / 2 - room[3]) > GAP then return room.w end
	return math.min(COLUMN_MOST, math.max(HUD.COLUMN_LEAST, wide))
end

-- A box's width in UIParent units if you've set it, or while you drag it. nil: it follows the column.
local function SetWide(box)
	local sizing = HUD.Sizing and select(3, HUD.Sizing()) == box
	local own = (sizing or HUD.HasSize(box)) and HUD.OwnWidth and HUD.OwnWidth(box)
	return own and own * box:GetScale() or nil
end

-- Puts the guide's boxes in the deck, from `top` down to `floor`. Returns the deck's bottom edge, or `floor` and true if
-- you moved the deck. nil if there is no deck. The bottom is below `floor` when the boxes can't get short enough.
--   foot, less   the edge the deck has to stay above, also when it needs more than `floor` leaves it, and how much of the
--                room is taken by something else. Without `foot` there is no such edge (box.room)
local function WrittenDeck(room, top, floor, wide, foot, less)
	local base = T.db.deck and ns.Deck.Show(Boxes(TABS, lists.held))
	if not base then return nil end
	-- Older layouts docked it to the map.
	if HUD.HostOf(base) and HUD.Docks and HUD.Docks.Planned(base) then HUD.Forget(base) end
	-- As wide as the widest box you've resized, else as the column.
	local width
	for _, box in ipairs(lists.held) do
		local own = SetWide(box)
		if own then width = math.max(width or 0, own) end
	end
	width = width or wide
	local scale = base:GetScale()
	ns.Deck.Fit(width / scale)
	local boxes = Boxes(DECK, lists.stacked, true)
	local moved = HUD.IsDragging(base) or HUD.HostOf(base) or Placed(base)
	DeckRoom(boxes, not moved and top - floor or nil, foot and top - foot, less)
	-- Deck() builds from the bottom up, so add up the height first.
	local tall, open = base:GetHeight() * scale, false
	for _, box in ipairs(boxes) do
		if not box.docked then HUD.SetDocked(box, true, Held) end
		fitted[box] = fitted[box] or box:GetWidth()
		HUD.Fit(box, width / box:GetScale())
		if box:IsShown() then
			tall = tall + box:GetHeight() * box:GetScale()
			open = true
		end
	end
	tall = tall + ns.Deck.Head(open) * scale
	Deck(room[3] - width, top - tall, room[3], top)
	if moved then return floor, true end
	return top - tall
end

-- The column in a set with the menu above the guide: a copy of the places saved by an older version, or a set changed by
-- hand. The guide's top is under the menu, so an open menu moves the guide down. Everything below keeps its foot.
-- With such a copy (set.holds is false) the menu and the guide are exactly on their written places while the drawer is
-- closed, and with the drawer off, so an update moves neither.
function pushed.Above(set, now, panel, wide)
	local room, menu, copied = set.guide, set.menu, not set.holds
	if copied then pushed.stacked = nil end   -- pushed.Top isn't called
	local top = copied and menu[4] or pushed.Top(set, now, menu[4])
	local under = Rows(panel, top + GAP)
	top = copied and room[4] - (now.drawer and 0 or menu.tray or 0) or top - menu.h - GAP
	-- By default the menu docks under the quests (Drawers.lua). Here it has a place above them.
	local box = under and HUD.Find(MENU)
	if box and not box.fixed then
		HUD.Fix(box, { wide, menu.h })
		HUD.Apply(box)
	end
	if not (InCombatLockdown() and A.written) then
		pushed.by, pushed.listed = pushed.By(room, now, top), pushed.Listed()
		if copied then pushed.by = now.drawer and not now.tucked and math.max(0, pushed.by) or 0 end
	end
	local open = pushed.by > 0
	top = top - pushed.by
	-- With the guide on, the quest list has the lower part of the room.
	local share = room[2] + pushed.Share(room, pushed.by)
	local guide = WrittenDeck(room, top, share + GAP, wide,
		open and room[2] + (pushed.listed and pushed.LEAST + GAP or 0) or nil, pushed.by)
	local right, listTop = room[3] + UIParent:GetWidth() / 2, guide and share or top
	-- On a short screen the guide's least height reaches below the list's share while the menu is open.
	if guide and open then listTop = math.min(listTop, guide - GAP) end
	Tracker(right, listTop, room[2], open and pushed.LEAST or nil)
	local list = HUD.Find(LIST)
	List(right, listTop, room[2], list and SetWide(list) or wide)
end

-- The column in a set with the menu under the guide: the guide, the quest list, then the menu right under what they show.
-- The foot of the column is the menu's written one. An open menu ends there at the latest, and the quests get shorter
-- when there isn't enough room above it. While the game's tracker shows, the menu is at the foot, since the height of the
-- tracker's content can't be followed.
function pushed.Below(set, now, panel, wide)
	local room, menu = set.guide, set.menu
	local box, away, top = HUD.Find(MENU), A.MenuPlaced(), pushed.Top(set, now, room[4])
	if away and not A.menu then Rows(panel, room[2]) end
	if not (InCombatLockdown() and A.written) then
		local rows = box and not away and ns.Console.Column(panel, nil, true, rowsHeld.stack).rows or 0
		pushed.tall = rows > 0 and rows * box:GetScale() + GAP or 0
		pushed.by, pushed.listed = away and pushed.By(room, now, top) or 0, pushed.Listed()
	end
	local listed = pushed.listed
	local floor = away and room[2] or menu[2] + pushed.tall
	top = top - pushed.by
	local less = math.max(0, floor - room[2]) + pushed.by
	local least = less > 0 and pushed.LEAST or pushed.CLOSED
	local share = floor + math.max(TRACKER_MIN, pushed.Share(room, less))
	local guide, moved = WrittenDeck(room, top, listed and share + GAP or floor, wide,
		floor + (listed and least + GAP or 0), less + (listed and least + GAP or 0))
	local right, listTop = room[3] + UIParent:GetWidth() / 2, guide and share or top
	if guide and listed then listTop = guide - GAP end
	Tracker(right, listTop, floor, least)
	local list = HUD.Find(LIST)
	List(right, listTop, floor, list and SetWide(list) or wide)
	if list and list.room then Watch(list) end

	-- Docked to the deck by default (Drawers.lua), so it moves with a guide you drag. With a list between them it has a
	-- home under the list instead.
	local under = guide and not moved and guide or top + GAP
	if listed then
		under = math.min(floor, listTop - least)
		if list and list.room and list:IsShown() and not Placed(list) then
			-- The menu is under the list's foot, so the list needs its new height in this pass.
			if list.settle then list.settle() end
			under = listTop - list:GetHeight() * list:GetScale()
		end
	end
	if not box then return end
	local fixed = box.fixed
	HUD.Fix(box, listed and guide and not moved and { wide, menu.h } or nil)
	Rows(panel, under)
	if (fixed == nil) ~= (box.fixed == nil) then HUD.Apply(box) end
end

-- The rest of Stack with written places. Every piece goes where the set has it. What is shown, how tall it is and what
-- the player moved change nothing about the others. The one exception is the column with the menu and the quests, which
-- share its room (pushed.Below, pushed.Above).
local function Written(g, now)
	local set, half = g.set, now.screen / 2
	local wide = ColumnWide(set)
	local panel = OnPanel(now, nil, set.menu[3] + half, wide)
	pushed.below = ns.Places.MenuBelow(set)
	pushed[pushed.below and "Below" or "Above"](set, now, panel, wide)
	if not T.db.deck then DeckBack() end
	if InCombatLockdown() then
		waiting = true
		return
	end
	waiting = nil
	LowMap(now, g)
	for _, def in ipairs(SPOTS) do
		local box = (def.by or set[def.key]) and HUD.Find(def.id)
		if box then Spot(box, def, now, g) end
	end
	A.written = true
	LOOT.Seat(set)
end
-- Going from the written places to the old rules (Places.Before, L.Unpreview): puts the boxes back in their addons' places
-- first, since the old rules don't cover all of them.
local function OffWritten()
	if not A.written then return end
	A.written = nil
	for _, def in ipairs(SPOTS) do
		local box = HUD.Find(def.id)
		if box then GiveBack(box) end
	end
end

-- Puts the boxes back in their addons' places, or in the written ones for the game's layouts (Places.Game).
local onGame = { keep = {}, g = {} }   -- reused
local function Elsewhere()
	local set, keep = ns.Places.Game(), wipe(onGame.keep)
	onGame.g.set = set
	for _, def in ipairs(SPOTS) do
		local box = set and set[def.key] and HUD.Find(def.id)
		if box then keep[box] = def end
	end
	Restore(keep)
	for box, def in pairs(keep) do Spot(box, def, nil, onGame.g) end
end
-- Back on one of our layouts: releases the boxes Elsewhere placed that have no written place in this one (g.set).
-- Nothing else would move them.
local function BackFrom(g)
	if not next(onGame.keep) or InCombatLockdown() then return end
	for box, def in pairs(onGame.keep) do
		if not (g.set and (def.by or g.set[def.key])) then GiveBack(box) end
	end
	wipe(onGame.keep)
end

-- Arranges everything. `again` reuses the last plan. In combat, only what isn't protected.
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
		Elsewhere()
		if ns.Bars then ns.Bars.Mend() end
		-- Before `also`, since the buffs line up with the map.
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
	BackFrom(g)
	Racks(g)
	if ns.Bars then ns.Bars.Place(g) end
	if g.set then return Written(g, now) end
	local y = ns.Parts.StackFloor(g, now)   -- where the stack over the chat starts
	local columnFoot = y + GAP
	local left = ChatEnd(g)
	y = OverRoof(g, now, y, left)
	local panelLeft, panelBottom, panelRight = Panel(now)
	if panelLeft then
		local half = now.screen / 2
		-- The quests under a narrow map reach further left than the map.
		columnFoot = ns.Parts.ColumnClear(g, now, ThreatPiece(), columnFoot,
			math.min(panelLeft, panelRight - ns.Console.ColumnWide(now)) - half, panelRight - half,
			g.role and ns.Layout.Fighting(now) or nil)
	end
	local column = ns.Console.Column(now, nil, true, rowsHeld.stack)
	local rowsTall = (column.rows > 0 and not A.MenuPlaced()) and column.rows + COLUMN_GAP or 0
	if panelLeft then
		local foot, deckFoot   -- the bottom of the menu, and of the deck if it's in the column
		local onPanel = OnPanel(now, panelLeft, panelRight)
		local held = Boxes(TABS, lists.held)
		local base = T.db.deck and ns.Deck.Show(held)
		if base then
			-- As wide as the widest box you've resized.
			local width
			for _, box in ipairs(held) do
				local own = HUD.OwnWidth and HUD.OwnWidth(box)
				if own then width = math.max(width or 0, own * box:GetScale()) end
			end
			width = width or ns.Console.DECK
			local scale = base:GetScale()
			ns.Deck.Fit(width / scale)
			-- Deck() builds from the bottom up, so add up the height first.
			local tall, open = base:GetHeight() * scale, false
			local boxes = Boxes(DECK, lists.stacked, true)
			local map = MinimapCluster and HUD.Adopted(MinimapCluster)
			local host = HUD.HostOf(base)
			local inColumn = not HUD.IsDragging(base) and (host and host == map or not host and not Placed(base))
			-- Leaves room for the menu, and for the shortest objectives list if there is one.
			DeckRoom(boxes, inColumn and panelBottom - COLUMN_GAP - rowsTall - columnFoot
				- (Listed() and TRACKER_MIN + COLUMN_GAP or 0) or nil)
			for _, box in ipairs(boxes) do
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
			-- Dock it to the map, unless the map is low or you've put the deck somewhere else.
			if HUD.Docks and map and not now.low and not HUD.HostOf(base) and not Placed(base) then
				HUD.Docks.Console(lists.DECK)
			end
			-- Deck returns `bottom` unchanged if it isn't in the column.
			local right = panelRight - now.screen / 2
			if Deck(right - width, bottom, right, panelBottom - COLUMN_GAP) > bottom then
				deckFoot = bottom
			elseif map and HUD.HostOf(base) == map then
				deckFoot = select(2, HUD.Act.Rect(base))
			end
		end
		-- ShyQuest's tracker goes above the menu. It shows a moment after you switch to it, so watch it.
		local list = HUD.Find(LIST)
		if list and list.room then Watch(list) end
		local seated = false
		if list and list.room and list:IsShown() and not Placed(list) then
			local top = (deckFoot or panelBottom) - COLUMN_GAP
			list.arranged = true
			list.room(math.max(TRACKER_MIN, top - columnFoot - rowsTall))
			HUD.Fit(list, (HUD.OwnWidth and HUD.OwnWidth(list) or ns.Console.DECK / list:GetScale()))
			-- The menu hangs from the list's foot, so the list needs its new height in this pass.
			if list.settle then list.settle() end
			local x, at = panelRight - UIParent:GetWidth(), top - UIParent:GetHeight()
			if not Has(list, "TOPRIGHT", "TOPRIGHT", x, at) then HUD.SetHome(list, { "TOPRIGHT", "TOPRIGHT", x, at }) end
			local listFoot = top - list:GetHeight() * list:GetScale()
			local under = Rows(onPanel, listFoot)
			foot = (under and under.foot or listFoot) - COLUMN_GAP
			seated = true
		elseif deckFoot then
			local under = Rows(onPanel, deckFoot)   -- Console.Column adds the gap
			foot = (under and under.foot or deckFoot) - COLUMN_GAP
		end
		-- Neither, so the menu goes straight under the map.
		if not foot then
			local under = Rows(onPanel, panelBottom)
			local mapFoot = A.MenuPlaced() and ns.Console.Column(rowsHeld.Ask(now, nil), panelBottom, nil, rowsHeld.foot).foot
			foot = (under and under.foot or mapFoot or ns.Console.Column(now, panelBottom, nil, rowsHeld.foot).foot) - COLUMN_GAP
		end
		Tracker(panelRight, foot, columnFoot)
		if not seated then List(panelRight, foot, columnFoot, ns.Console.DECK) end
	else
		-- No map to hang the column from. The game places the objectives, and the deck goes left of the chat, or on top
		-- of it if there's no room.
		LetGo()
		List(nil)
		Rows(now, nil)
		if T.db.deck then
			Unfit()
			DeckRoom(nil)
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
	OffWritten()
	for _, def in ipairs(HOMES) do
		local box = HUD.Find(def.id)
		if box then
			if def.piece then
				Piece(box, def, now)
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
					local width = def.width(g, now)
					if width then HUD.Fit(box, width / box:GetScale()) end
				end
				if def.placed then def.placed() end
			end
		end
	end
	LOOT.Seat(LOOT.Plan(g, now))
end

-- Head, for the plan in use. Auras.lua puts the buffs left of it.
function A.Head()
	return Head(kept.now)
end

-- L.MapAt for the layout in use. nil while it isn't one of ours. It is read many times in one layout pass, so the answer
-- is kept for the rest of the frame.
local asked = {}
local function MapAt()
	local L = ns.Layout
	if not L.IsActive() then return nil end
	local style, size, now, gen = L.Style(), L.Size(), GetTime(), ns.Places.gen
	if asked.time ~= now or asked.style ~= style or asked.size ~= size or asked.gen ~= gen or asked.old ~= ns.Places.old then
		asked.time, asked.gen, asked.old = now, gen, ns.Places.old
		asked.style, asked.size, asked.screen, asked.height = style, size, UIParent:GetWidth(), UIParent:GetHeight()
		asked.at = L.MapAt(asked)
	end
	return asked.at
end
-- Whether the layout has the map away from the top right. ShyBuffs stays in the top right corner then.
function T:MapLow()
	return MapAt() and true or false
end
function T:MapMiddle()
	return MapAt() == "mid"
end

-- The T: functions below are for other addons. All but T:Character and T:MeterRows return nil while none of our layouts
-- is in use.

-- The most rows the threat meter has room for. On the game's layouts Meter.lua places it.
function T:MeterRows()
	if not On() then return ns.Meter and ns.Meter.Rows() end
	local g, now = ns.Layout.Plan()
	local _, _, _, _, rows = ThreatSlot(g, now)
	return rows
end

-- Where a second chat window goes: left, bottom, width, height from the bottom left of the screen. nil if the layout
-- has no place for one.
function T:ChatHome()
	if not On() then return nil end
	local g = ns.Layout.Plan()
	local home = g and g.second
	if not home then return nil end
	return home.left + UIParent:GetWidth() / 2, home.bottom, home.width, home.height
end

-- The space kept clear round your character: left, bottom, right, top from the bottom left of the screen.
function T:Character()
	local W = UIParent:GetWidth()
	local z = ns.Console.Character(W, UIParent:GetHeight())
	return z[1] + W / 2, z[2], z[3] + W / 2, z[4]
end

-- The last results of T:UnitHomes and T:PartyRoom, with the values they were made from.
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

-- Where ShyFrames puts its unit frames. nil in a classic layout without written places.
-- Has a home { point, "BOTTOM", x, y } for player, target, targettarget, focus, pet and party. Also partyShape ("row"
-- or "column") and partyWidth. Read only: the table is shared until the plan changes.
function T:UnitHomes()
	if not On() then return nil end
	local g, now = ns.Layout.Plan()
	if not (g.role or g.set) then return nil end
	local plan = g.set and ns.Places.Role(g.set) or ns.Parts.Role(g, now, ns.Layout.Fighting(now))
	local gen = answers.Gen(now)
	if gen and answers.Same(answers.homes, g, now, plan, gen) then return answers.homes.out end
	return answers.Keep(answers.homes, A.UnitHomes(plan), g, now, plan, gen or false)
end
local UNIT_KEYS = { "player", "target", "targettarget", "focus", "pet" }
function A.UnitHomes(plan)
	local G = plan.partyAt
	local homes = { partyShape = plan.party, partyWidth = G[3] - G[1], written = plan.written }
	-- fits: by kind, the scale a written place has for the frame. nil when no frame has one.
	local fits
	for _, key in ipairs(UNIT_KEYS) do
		local r = plan[key]
		homes[key] = { "BOTTOM", "BOTTOM", (r[1] + r[3]) / 2, r[2] }
		if r.scale and r.scale ~= 1 then
			fits = fits or {}
			fits[key] = r.scale
		end
	end
	homes.fits = fits
	-- On the left, because a hunter's pet happiness goes on the right.
	homes.pet = { "BOTTOMLEFT", "BOTTOM", plan.pet[1], plan.pet[2] }
	-- A column is anchored by the side facing the middle, so it keeps its distance to your frames at any width.
	if plan.party == "row" then
		homes.party = { "BOTTOM", "BOTTOM", (G[1] + G[3]) / 2, G[2] }
	elseif G[1] + G[3] < 0 then
		homes.party = { "TOPRIGHT", "BOTTOM", G[3], G[4] }
	else
		homes.party = { "TOPLEFT", "BOTTOM", G[1], G[4] }
	end
	return homes
end

-- Your party's place in a classic layout. `upright` asks for a column.
local function ClassicParty(g, now, upright)
	local up = T.Cockpit and T:Cockpit()
	return ns.Parts.ClassicParty(g, now, up and ns.Layout.Fighting(now) or nil, upright)
end

-- Whether forty of the game's raid frames have a place in your layout. false where they cover something else.
function T:GameRaidFits()
	if not On() then return true end
	local g = ns.Layout.Plan()
	return not g.set or g.set.gameraid ~= nil
end

-- The space ShyFrames' raid frames fit into: { left, bottom, right, top } from the bottom middle of the screen, plus
-- `rows` (each group is a row) and `foot` (fill it from the bottom up).
function T:GroupRoom()
	if not On() then return nil end
	local g, now = ns.Layout.Plan()
	if g.set then
		local r = g.set.raid
		return { r[1], r[2], r[3], r[4], rows = r.rows == 1, foot = r.foot == 1, written = true }
	end
	if g.role then
		local at = ns.Parts.Role(g, now, ns.Layout.Fighting(now)).group
		local G = g.role.group
		return { at[1], at[2], at[3], at[4], rows = G.raid ~= "SeparateGroupsVertical", foot = (G.over or G.under) and true or false }
	end
	local C = ns.Console
	local left = -now.screen / 2 + C.CORNER + C.RAID_TAB + C.SEAM
	local bottom = math.max(g.chat.art[4], g.leftTop or 0) + GAP
	-- Stay above a party column in the same corner, since Edit Mode shows both. A raid of 40 still gets its full
	-- height, because you never have both while playing.
	local top = now.height - C.CORNER - (now.topStack or 0)   -- topStack: bars docked to the top of the screen
	local party = not now.partyOurs and ClassicParty(g, now)
	if party and party.shape == "column" then bottom = math.max(bottom, math.min(party[4] + GAP, top - ns.Parts.RAID_TALL)) end
	return { left, bottom, left + C.RAID_CELLS * now.raid.w, top, rows = true, foot = false }
end

-- The place for ShyFrames' boss frames: the x and y of their top right corner from the screen's, and their scale, or nil.
function T:BossRoom()
	if not On() then return ns.Places.GameBoss() end
	return ns.Layout.BossRoom(ns.Layout.Plan())
end

-- The space for ShyFrames' party frames: { left, bottom, right, top } from the bottom middle of the screen. Read only:
-- the table is shared until the plan changes.
--   shape    "row" or "column"
--   shapes   the shapes to try, in order, until the frames fit
--   home     { point, "BOTTOM", x, y }
--   column   for a row, the same kind of table for when you pick a column or grid instead
--   written  true for a room from Data/Places.lua. The frames shrink to fit it
function T:PartyRoom()
	if not On() then return nil end
	local g, now = ns.Layout.Plan()
	local gen = answers.Gen(now)
	local up = T.Cockpit ~= nil and T:Cockpit() and true or false
	local by = g.set or g.role and ns.Parts.Role(g, now, ns.Layout.Fighting(now)) or (up and ns.Layout.Fighting(now)) or up
	if gen and answers.Same(answers.room, g, now, by, gen) then return answers.room.out end
	return answers.Keep(answers.room, A.PartyRoom(g, now), g, now, by, gen or false)
end
function A.PartyRoom(g, now)
	local room
	if g.role or g.set then
		local plan = g.set and ns.Places.Role(g.set) or ns.Parts.Role(g, now, ns.Layout.Fighting(now))
		local at = plan.partyAt
		local written = g.set ~= nil
		room = { at[1], at[2], at[3], at[4], shape = plan.party, written = written }
		local other = plan.partyColumn
		if other then
			room.column = ns.Parts.PartyHome({ other[1], other[2], other[3], other[4], shape = "column", written = written }, now)
		end
	else
		room = ClassicParty(g, now)
		if room.shape == "row" then room.column = ns.Parts.PartyHome(ClassicParty(g, now, true), now) end
	end
	return ns.Parts.PartyHome(room, now)
end

local stacking   -- A.Apply is running, so changes it causes have to wait a frame

local again   -- the next A.Apply reuses the last plan

-- Arranges everything now. `why` is for the log.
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
	if ns.Drawers then ns.Drawers.Touch() end
	local plan = kept.g ~= g and kept.g ~= nil and (ns.Layout.Why and ns.Layout.Why() or "new") or nil
	Log.Put(why, plan, collectgarbage("count") - kb, debugprofilestop() - ms)
end

-- Work that waits until you let go of what you're dragging (HUD.InHand). Checked when a box moved or changed size, when
-- the mouse button comes up, and every half second in case both were missed.
--   A.Dropped(why)   runs A.Apply after the drop. Returns false if nothing is being dragged.
--   A.AfterDrop(fn)  the same for any function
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

-- Restacks the deck when a box in it changes size. At once, or the box is drawn in the wrong place for a frame.
local function Resized(box)
	if box.id == FARM then
		if not (kept.g and kept.g.set) then A.Soon("farm sized") end
		return
	end
	for _, id in ipairs(DECK) do
		if box.id == id then
			local own = HUD.Sizing and select(3, HUD.Sizing()) == box   -- you're resizing this box
			if summed[box] == false and not box:IsShown() then return end
			-- Skip it if the size is the one it was last stacked at.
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

-- A watched box was shown or hidden. A deck box is restacked at once, or it covers the deck's header for a frame.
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

-- A watched box changed size. Checked once on the next frame, because a box can resize several times in one.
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

-- Drops the opacity you gave each piece in Edit Mode, except windows'. It belongs to the layout you gave it in.
function A.Whole()
	HUD.Each(function(box)
		local saved = not box.window and HUD.Entry(box)
		if saved then saved.chrome = nil end
	end)
	if Shy.Chrome then Shy.Chrome.ApplyAll() end
end

-- Forgets every position, size and opacity you've changed, except windows'. Used when a layout is picked.
function A.TakeIn()
	if not T.db.arrange then return end
	HUD.Each(function(box)
		if not box.window then HUD.Forget(box, true) end
	end)
	A.Whole()
	if ns.Layout and ns.Layout.Meta then ns.Layout.Meta.Reset() end
end

local Sooner = Shy.Clocked("ShyDock arrange: the screen arranged", function()
	soon = nil
	Log.why, Log.soon = Log.soon, nil
	if A.Dropped(Log.why) then
		Log.why = nil
		return
	end
	A.Apply()
end)
-- Runs A.Apply once on the next frame.
function A.Soon(why)
	if not Log.soon then Log.soon = type(why) == "string" and why or "asked" end
	if soon then return end
	soon = true
	C_Timer.After(0, Sooner)
end

-- The cooldown manager moved or changed shape. Only what's attached to it has to follow.
local piecesSoon
local function Pieces()
	piecesSoon = nil
	if soon then return end   -- A.Apply is about to do it all
	for _, fn in ipairs(also) do fn() end
	if not On() then return A.Apply("pieces") end
	if InCombatLockdown() then
		waiting = waiting or "pieces"
		return
	end
	if waiting == "pieces" then waiting = nil end
	local g, now = ns.Layout.Plan()
	local pass = ns.Console.pass
	ns.Console.Pass(now, g)
	if g.set then
		for _, def in ipairs(SPOTS) do
			local box = def.by and HUD.Find(def.id)
			if box then Spot(box, def, now, g) end
		end
	else
		for _, def in ipairs(HOMES) do
			local box = (def.piece or def.follows) and HUD.Find(def.id)
			if box and def.piece then Piece(box, def, now) elseif box then Free(box, def, now, g) end
		end
	end
	kept.g, kept.now, kept.c, kept.fight = g, now, pass.c, pass.fight
	ns.Console.Pass(nil)
end
function A.PiecesSoon()
	if piecesSoon or soon then return end
	piecesSoon = true
	C_Timer.After(0, Pieces)
end

-- The last known group and minimap position. Their events fire far more often than anything changes, so Grouped and
-- Mapped return true only when it did.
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

-- Whether the layout in use has written places. The group and the farm change nothing then.
local function Fixed()
	return kept.g ~= nil and kept.g.set ~= nil
end

function A.Start()
	local events = CreateFrame("Frame")
	events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("UI_SCALE_CHANGED")
	events:RegisterEvent("DISPLAY_SIZE_CHANGED")
	events:RegisterEvent("CVAR_UPDATE")   -- for "Open loot window at mouse"
	events:SetScript("OnEvent", Shy.Clocked("ShyDock arrange: the game's news", function(_, event, setting)
		if event == "CVAR_UPDATE" then
			if type(setting) == "string" and setting:lower() == LOOT.setting then A.Soon(event) end
		elseif event == "PLAYER_REGEN_ENABLED" then
			if waiting == "pieces" then Pieces() elseif waiting then A.Apply("fight over") end
		elseif event ~= "GROUP_ROSTER_UPDATE" or (Grouped() and not Fixed()) then
			A.Soon(event)
		end
	end))
	Grouped()
	told.layout = HUD.IsUnlocked() and true or false
	Shy:On("SHY_LOGIN", function() A.Apply("login") end)
	EventRegistry:RegisterCallback("EditMode.Exit", Log.Asks("Edit Mode closed"), A)
	EventRegistry:RegisterCallback("EditMode.Enter", Log.Asks("Edit Mode opened"), A)
	-- The minimap panel only settles a moment after login.
	C_Timer.After(1, Log.Asks("login settled"))
	hooksecurefunc(Shy, "SetMinimapShape", Log.Asks("minimap shape"))
	-- Arranges in the same frame when that's possible.
	local function Now(why)
		if stacking or ns.Layout.planning then return A.Soon(why) end
		if A.Dropped(why) then return end
		if not InCombatLockdown() then A.Apply(why) else A.Soon(why) end
	end
	Shy:On("SHY_MINIMAP_PLACED", function()
		if Mapped() then Now("minimap placed") end
	end)
	Shy:On("SHY_HUD_LAYOUT", function(on)
		on = on and true or false
		if told.layout == on then return end
		told.layout = on
		A.Soon("layout mode")
	end)
	Shy:On("SHY_HUD_PLACES", Log.Asks("pieces put back"))   -- setup was closed without Finish
	Shy:On("SHY_COCKPIT", A.PiecesSoon)
	Shy:On("SHY_DRAWER", function() Now("drawer") end)
	Shy:On("SHY_THREAT_PIECE", Log.Asks("threat meter"))
	Shy:On("SHY_FARM_PIECE", function() if not Fixed() then A.Soon("farm piece") end end)
	Shy:On("SHY_FARM", function(why)
		if (why == "start" or why == "stop") and not Fixed() then A.Soon("farm session") end
	end)
	Shy:On("SHY_HUD_MOVING", function(box)
		if box and MinimapCluster and box == HUD.Adopted(MinimapCluster) then lowMap.held = true end
		hang.Pick(box)
	end)
	Shy:On("SHY_HUD_MOVED", function(box)
		drop.Check()
		lowMap.held = nil
		if box and box.window then return end
		-- The game may place its frames again after this, so look once more next frame. Not for the map: a separate
		-- message covers it.
		if stacking or not box or (box.foreign and not (MinimapCluster and box == HUD.Adopted(MinimapCluster))) then A.Soon("piece let go") end
		if not stacking then Log.what = box and box.id end
		Now("piece let go")
	end)
	EventRegistry:RegisterCallback("EditMode.SavedLayouts", Log.Asks("Edit Mode saved"), A)
	Shy:On("SHY_HUD_RESIZED", function(box)
		drop.Check()
		return Resized(box)
	end)
	Shy:On("SHY_HUD_STACK", function()
		-- With written places, only the bars between the minimap and the column move anything.
		if Fixed() and (not pushed.stacked or HUD.Stacked(HUD.Adopted(MinimapCluster), "BOTTOM") == pushed.stacked) then return end
		A.Soon("stack under the map")
	end)
	-- You're dragging an info bar over a place it can dock. Arrange now, so everything glides aside to show the result.
	Shy:On("SHY_HUD_PREVIEW", function(box)
		if stacking or InCombatLockdown() or not (box and box.stack) then return end
		A.Apply("bar tried")
	end)
	hooksecurefunc(HUD, "Create", function(def)   -- boxes created after login
		if not (type(def) == "table" and def.window) then A.Soon("piece made") end
	end)
	local tracker = ObjectiveTrackerFrame
	if tracker and type(tracker.UpdateHeight) == "function" then hooksecurefunc(tracker, "UpdateHeight", KeepRoom) end
	-- ShyQuest hides the tracker by giving it a hidden parent.
	if tracker then hooksecurefunc(tracker, "SetParent", pushed.Look) end
end
