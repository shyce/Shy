-- Frame positions. One Shy.HUD box per frame; the party and its pets share one.
-- The HUD hides a secure box in combat. So in play each button is parented to UIParent and only anchored to its box.
-- While the screen is arranged (never in combat) each sits in its box, so a piece moves as one frame.
-- Default positions: ShyDock's housing while its console is in use, the game's own frame spots before that
-- (GameHomes), or fixed offsets scaled by screen height without ShyDock.
-- The party sits in the room the console gives it (Dock:PartyRoom), never in your character's room.
--
-- The party's box is sized by cell width and height, not by scale. Scale alone could only narrow a tank's column by
-- shrinking everything on it. The size is kept in the box's entry as `w` and `h` in layout units. `cell` names the
-- kind it was set for ("squad" or "grid", which are built differently). So "Reset size", another Edit Mode layout
-- and a setup that forgets sizes all bring back the planned cells.

local ADDON, ns = ...
local T, L, F = ns.T, ns.Layout, ns.Frames
local HUD, UI = Shy.HUD, Shy.UI

local P = {}
ns.Place = P

local BASE_HEIGHT = 1200      -- the screen height the offsets below were measured on
local MEET_X, MEET_Y = 29, 160.6    -- where player and target meet: right of center, above the bottom
P.SEAM = Shy.HUD.SEAM         -- between two party cells, and from their row to what rises under it
P.HAIR = 0.5                  -- closer than this is rounding, not one frame above another

local BOXES = {
	{ id = "shyframes-player", title = "Player frame", kind = "player", keys = { "player" }, group = "screen" },
	{ id = "shyframes-target", title = "Target frame", kind = "target", keys = { "target" }, group = "target",
		empty = function() return not UnitExists("target") end },
	{ id = "shyframes-targettarget", title = "Target's target", kind = "targettarget", keys = { "targettarget" }, group = "target",
		empty = function() return not UnitExists("targettarget") end },
	{ id = "shyframes-pet", title = "Pet frame", kind = "pet", keys = { "pet" }, group = "pet",
		empty = function() return not UnitExists("pet") end },
	{ id = "shyframes-focus", title = "Focus frame", kind = "focus", keys = { "focus" }, group = "target",
		empty = function() return not UnitExists("focus") end },
	{ id = "shyframes-party", title = "Party frames", kind = "party", party = true, group = "party",
		empty = function() return not IsInGroup() end,
		keys = { "party1", "party2", "party3", "party4", "partypet1", "partypet2", "partypet3", "partypet4", F.SELF } },
}
P.boxes = {}   -- by kind: the HUD box
local PARTY = BOXES[#BOXES]
local NO_HANDLES = {}   -- the handles the party's box offers out of layout mode
local partied = {}      -- the party's buttons, as last listed for the "when it shows" rule

-- Own() returns the party cell size the player set, in layout units, or nil while it's as planned.
local held    -- a handle drag in progress: start size, cells sharing it, the role plan then (Reshape)
local wornW, wornH   -- the ones the box was last laid out with, or nil
local function Kept()
	local hud = Shy.core and Shy.core.db and Shy.core.db.hud
	return hud and hud[PARTY.id]
end
local function Own()
	local kept = Kept()
	if kept and kept.w and kept.h and kept.cell == L.UNITS.party.layout then return kept.w, kept.h end
	return nil
end

-- Returns where the player and target plates meet from the screen's bottom center, half the gap between them, the
-- console's seam (0 without one), and whether there's a console.
local function Meet()
	local size = T.db.size
	local width = L.Size("player") * size
	local k = UIParent:GetHeight() / BASE_HEIGHT
	local left, bottom, dockWidth, dockHeight = Shy.Console.Housing()
	if not left then return MEET_X * k, MEET_Y * k, 0, 0, false end
	-- On the console every piece keeps a seam from the next. The plates keep it from the bars under them, from each
	-- other (as far as the housing's width allows) and from the small frames.
	local seam = Shy.Console.Seam() or 0
	local half = math.max(0, math.min(seam, dockWidth - 2 * width)) / 2
	return left + dockWidth / 2 - UIParent:GetWidth() / 2, bottom + dockHeight + seam, half, seam, true
end

local function Spot(left, bottom, width, height, point)
	local x = point:find("LEFT") and left or point:find("RIGHT") and left + width or left + width / 2
	local y = point:find("BOTTOM") and bottom or point:find("TOP") and bottom + height or bottom + height / 2
	return x, y
end

-- A frame's rectangle from its anchors, walked up to the screen, at its size and scale. Returns left, bottom, width,
-- height in UIParent units, or nil. It's for frames the engine doesn't draw (ours stand in for them: Blizzard.lua).
-- Those have no rectangle to read, but Edit Mode still anchors them where its layout says.
local function Anchored(frame, depth)
	if frame == UIParent then return 0, 0, UIParent:GetWidth(), UIParent:GetHeight() end
	if not frame or depth > 6 or frame:GetNumPoints() < 1 then return nil end
	local point, rel, relPoint, x, y = frame:GetPoint(1)
	if type(rel) == "string" then rel = _G[rel] end
	local l, b, w, h = Anchored(rel or frame:GetParent() or UIParent, depth + 1)
	if not l then return nil end
	-- Size and offsets are in the frame's own scale.
	local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local fw, fh = frame:GetWidth(), frame:GetHeight()
	if ns.Units.Secret(s, fw, fh, x, y) or not (s and fw and fh and x and y) then return nil end
	fw, fh = fw * s, fh * s
	local ax, ay = Spot(l, b, w, h, relPoint or point)
	local px, py = Spot(0, 0, fw, fh, point)
	return ax + x * s - px, ay + y * s - py, fw, fh
end

-- A game frame's screen rectangle in UIParent units: left, bottom, right, top. A drawn frame reads as drawn, others
-- from their anchors. nil while it can't be read.
local function GameRect(name)
	local frame = type(name) == "string" and _G[name] or name
	if not frame then return nil end
	local left, bottom, right, top = Shy.UI.ScreenRect(frame, true)
	if left == false then return nil end
	local drawn = left ~= nil
	-- A frame with no size, undrawn or empty, falls back to its anchors. An empty one they can't place keeps its
	-- corner, like the game's party frame with nobody in it.
	if not drawn or (right <= left and top <= bottom) then
		local l, b, w, h = Anchored(frame, 0)
		if l and (w > 0 or h > 0 or not drawn) then return l, b, l + w, b + h end
		if not drawn then return nil end
	end
	return left, bottom, right, top
end

-- The game's Edit Mode layout in use (Modern, Classic or the player's): its systems, each with anchor and settings.
-- nil where it can't be read. C_EditMode.GetLayouts copies everything on every call, so layouts come from Shy.Layouts.
-- The presets never change after load, so they're copied once.
local presetsKept, presetsOf
local function GameLayout()
	if not (C_EditMode and C_EditMode.GetLayouts and EditModePresetLayoutManager and Enum.EditModeSystem) then return nil end
	local kept = Shy.Layouts
	local info
	if kept then info = kept.Store() else info = C_EditMode.GetLayouts() end
	if presetsOf ~= EditModePresetLayoutManager then
		presetsKept, presetsOf = EditModePresetLayoutManager:GetCopyOfPresetLayouts(), EditModePresetLayoutManager
	end
	local presets = presetsKept
	if not (info and info.activeLayout and presets) then return nil end
	local active = info.activeLayout
	if active <= #presets then return presets[active] end
	return info.layouts and info.layouts[active - #presets]
end

P.GameLayout, P.GameRect, P.Spot = GameLayout, GameRect, Spot   -- Raid.lua places by them too

local SYSTEM = { player = { "PlayerFrame", "Player" }, target = { "TargetFrame", "Target" }, focus = { "FocusFrame", "Focus" },
	pet = { "PetFrame", "Pet" }, party = { "PartyFrame", "Party" } }
local FRAME_SIZE = { least = 100, step = 5 }   -- the frame size slider's stored steps (EditModeSettingDisplayInfo)

-- Where the game's layout puts one of its unit frames, from its anchor, size and Frame Size setting. Returns left,
-- bottom, right, top and the anchor point's x, y in UIParent units, or nil. A pet in its default place returns nil
-- because the game seats it under your frame.
local function LayoutRect(layout, kind)
	local def = SYSTEM[kind]
	local index = def and Enum.EditModeUnitFrameSystemIndices and Enum.EditModeUnitFrameSystemIndices[def[2]]
	local frame = def and _G[def[1]]
	if not (layout and index and frame) then return nil end
	local info
	for _, system in ipairs(layout.systems or {}) do
		if system.system == Enum.EditModeSystem.UnitFrame and system.systemIndex == index then info = system end
	end
	local a = info and info.anchorInfo
	if not a or (kind == "pet" and info.isInDefaultPosition) then return nil end
	local scale = 1
	for _, entry in ipairs(info.settings or {}) do
		if entry.setting == Enum.EditModeUnitFrameSetting.FrameSize then
			scale = (FRAME_SIZE.least + entry.value * FRAME_SIZE.step) / 100
		end
	end
	local rl, rb, rr, rt
	if not a.relativeTo or a.relativeTo == "UIParent" then
		rl, rb, rr, rt = 0, 0, UIParent:GetWidth(), UIParent:GetHeight()
	else
		rl, rb, rr, rt = GameRect(a.relativeTo)
	end
	local w, h = frame:GetWidth(), frame:GetHeight()
	if not rl or ns.Units.Secret(w, h) or not (w and h) then return nil end
	w, h = w * scale, h * scale
	local ax, ay = Spot(rl, rb, rr - rl, rt - rb, a.relativePoint or a.point)
	local px, py = Spot(0, 0, w, h, a.point)
	local x, y = ax + (a.offsetX or 0) * scale, ay + (a.offsetY or 0) * scale
	local left, bottom = x - px, y - py
	return left, bottom, left + w, bottom + h, x, y
end

-- Homes while ShyDock is on but its console isn't in use (the Edit Mode layout is Modern, Classic or the player's).
-- Nothing was laid out round these frames, so each sits centered where that layout has the game's own. The party is a
-- column where the game's hangs. A small frame the game hasn't laid out goes as before: your pet under your frame,
-- your target's target under your target's, each at the end nearest the middle, your focus under your pet.
-- nil with the console in use, without ShyDock, or while the game's frames can't be read. Homes are in UIParent units.
-- Shy.HUD takes off the box's scale (`fit`).
local GAME = { player = "PlayerFrame", target = "TargetFrame", party = "PartyFrame" }
P.GAME_AT = "game: "   -- prefix of a saved string of the game's places (GiveWay)
local SMALL = {
	pet = function() return PetFrame end,
	focus = function() return FocusFrame end,
	targettarget = function() return TargetFrame and TargetFrame.totFrame end,
}

local PAIR = { "player", "target" }
-- How far your frame may scale from the game's width to stand in for it.
local FIT = { least = 0.6, most = 1.6 }
-- The game's pet in its default place: first in the column under your frame (PlayerFrame.xml's bottom container, its
-- top 25 over your frame's foot). In your frame's scale, on your frame's 232 width.
local PET = { Y = 25, PLAYER = 232 }

-- Where a kind's box sits in the game frame it's shaped as (L.GAME_ART's box), in that frame's units. Returns its
-- middle's offset from the frame's (right, up), then its inset from the frame's left, right and top.
local function ArtBox(kind)
	local art = L.GameArt(kind)
	local f, b = art.frame, art.box
	return b[1] + b[3] / 2 - f[1] / 2, f[2] / 2 - (b[2] + b[4] / 2), b[1], f[1] - b[1] - b[3], b[2]
end

-- One reused table, a place per kind, refilled every call. Callers that keep a place copy it.
local gamed = { homes = { player = {}, target = {}, party = {}, pet = {}, focus = {}, targettarget = {} },
	ends = { player = {}, target = {} }, layout = nil }
-- What was read of the game's places, for GiveWay. Only those, not our frames' looks or sizes. Five values a place in
-- read order: kind, left (false if unread), bottom, right, top. `said` and `saidAs` cache the last string. It's
-- rebuilt only when a value changes.
local seen, said = { n = 0 }, { n = 0 }
local saidAs
local function Saw(kind, l, b, r, t)
	local n = seen.n
	seen[n + 1], seen[n + 2], seen[n + 3], seen[n + 4], seen[n + 5] = kind, l or false, b or 0, r or 0, t or 0
	seen.n = n + 5
	return l, b, r, t
end
local function Said()
	local same = saidAs ~= nil and said.n == seen.n
	for i = 1, seen.n do
		if not same then break end
		same = said[i] == seen[i]
	end
	if same then return saidAs end
	local parts = {}
	for i = 1, seen.n, 5 do
		local kind, l = seen[i], seen[i + 1]
		parts[#parts + 1] = l and ("%s %.0f %.0f %.0f %.0f"):format(kind, l, seen[i + 2], seen[i + 3], seen[i + 4]) or kind .. " -"
	end
	for i = 1, seen.n do said[i] = seen[i] end
	said.n = seen.n
	saidAs = P.GAME_AT .. table.concat(parts, ",")
	return saidAs
end
-- PartyFrame's size changes with group size, so only its anchor point is recorded for GiveWay.
local function GameAt(kind)
	local l, b, r, t, x, y = LayoutRect(gamed.layout, kind)
	if not l then l, b, r, t = GameRect(GAME[kind]) end
	if kind == "party" then
		if l and not x then x, y = l, t end
		Saw(kind, x, y, 0, 0)
		return l, b, r, t
	end
	return Saw(kind, l, b, r, t)
end
local function Put(at, point, relative, x, y)
	at[1], at[2], at[3], at[4] = point, relative, x, y
	return at
end

local function GameHomes()
	if Shy.Console.Active() then return nil end
	local half = UIParent:GetWidth() / 2
	-- Read where the layout puts each frame. The game doesn't draw its frames while ours stand in for them. Without a
	-- layout, read where the game's frame sits.
	local layout = GameLayout()
	gamed.layout, seen.n = layout, 0
	-- Your frame takes the game's player frame's width, so it fills its place. `fit` is the boxes' scale.
	local pl, _, pr = GameAt("player")
	if not pl or pr <= pl then return nil end
	local k = (pr - pl) / PET.PLAYER
	local across = L.GameArt("player").box[3] * k
	local fit = math.max(FIT.least, math.min(FIT.most, across / (L.Size("player") * T.db.size)))
	local size = T.db.size * fit
	local homes = gamed.homes
	homes.partyShape, homes.partyWidth, homes.fit = "column", L.CELL.squad[1] * T.db.size, fit
	local ends = gamed.ends   -- by kind: the plate's left, bottom and right as it sits there
	for _, kind in ipairs(PAIR) do
		local left, bottom, right, top = GameAt(kind)
		if not left or right <= left or top <= bottom then return nil end
		local dx, dy = ArtBox(kind)
		local x, y = (left + right) / 2 + dx * k, (bottom + top) / 2 + dy * k
		local width, height = L.Size(kind)
		Put(homes[kind], "CENTER", "BOTTOM", x - half, y)
		local e = ends[kind]
		e[1], e[2], e[3] = x - width * size / 2, y - height * size / 2, x + width * size / 2
	end
	local left, _, _, top = GameAt("party")   -- empty, the game's has no size. Its corner is enough
	if not left then return nil end
	Put(homes.party, "TOPLEFT", "BOTTOM", left - half, top)
	local _, pet = L.Size("pet")
	-- Your pet where the game's sits: under your frame as the game hangs it, its box where the game draws its art, its
	-- right end on yours. If you moved it in Edit Mode, it sits where you put it.
	local _, _, _, petIn, petTop = ArtBox("pet")
	local _, fb = GameAt("player")
	local top = fb + (PET.Y - petTop) * k
	local drop = ends.player[2] - top   -- how far under your frame it hangs. Your target's target drops the same
	local right = ends.player[3]
	do
		local l, _, r, t = Saw("pet", LayoutRect(layout, "pet"))
		if l and r > l then right, top = r - petIn * k, t - petTop * k end
	end
	-- (Its box ends its mood ring's room past there, so the frame stands where the game's does.)
	Put(homes.pet, "TOPRIGHT", "BOTTOM", right - half + ns.MoodSpan(fit), top)
	Put(homes.focus, "TOPLEFT", "BOTTOM", ends.player[1] - half, ends.player[2] - 2 * P.SEAM - pet * size)
	-- Your target's target mirrors your pet under your target.
	Put(homes.targettarget, "TOPLEFT", "BOTTOM", ends.target[1] - half, ends.target[2] - drop)
	for kind, frame in pairs(SMALL) do
		if kind == "pet" then frame = nil end   -- placed above, by its right end
		local l, b, r, t
		if frame then l, b, r, t = LayoutRect(layout, kind) end
		-- A layout that's silent on it means the game seats it at its default place, as the homes above have it.
		-- Its own frame is read only with no layout. It's hidden while ours stands in. Right after a setup it may not
		-- be in place yet.
		if frame and not l and not layout then l, b, r, t = GameRect(frame()) end
		-- Only the focus is recorded for GiveWay. Your target's target follows your target. Hidden, it reads anywhere.
		if kind == "focus" then Saw(kind, l, b, r, t) end
		-- Your focus centers on its art's box like your target, at its scale.
		local dx, dy = 0, 0
		if kind == "focus" then
			dx, dy = ArtBox(kind)
			dx, dy = dx * k * L.Scale(kind), dy * k * L.Scale(kind)
		end
		if kind == "targettarget" then l = nil end
		if l and r > l and t > b then Put(homes[kind], "CENTER", "BOTTOM", (l + r) / 2 + dx - half, (b + t) / 2 + dy) end
	end
	homes.game = true
	homes.gameAt = Said()
	return homes
end

-- Homes from something that planned the whole screen: ShyDock's layout by role (Dock:UnitHomes), or the game's own
-- places while the console isn't in use (GameHomes). nil in a classic layout or with no console.
-- P.Homes asks twice, the second time for the party's room. `standing` keeps the first answer meanwhile.
local standing = { on = false, homes = nil }
local function RoleHomes()
	-- ShyDock builds a new plan on every call. During a handle drag the plan from its start is used.
	if held and HUD.Sizing and HUD.Sizing() then return held.role end
	if standing.on and standing.homes ~= nil then return standing.homes or nil end
	local homes = Shy.Console.UnitHomes() or GameHomes()
	if standing.on then standing.homes = homes or false end
	return homes
end

-- The party's room: where it sits and as what. ShyDock's for the layout in use (Dock:PartyRoom), the game's party
-- place while the console isn't in use (a column, GameHomes), else our own. Returns { shape, shapes, wide, home }.
-- `wide` is the room's width in UIParent units (nil: cells keep their made width). A nil `home` means ours, laid out
-- by the box's size. During a handle drag the room from its start is used, since ShyDock replans on every call.
local OWN = { edge = 30, wide = 165 }   -- our own column: in past the raid manager's tab, and its width
local COLUMN, ROW = { "column" }, { "row" }
-- Reused and refilled every call. Callers that keep it copy it.
local roomed = {}
local function Roomed(shape, shapes, wide, home)
	roomed.shape, roomed.shapes, roomed.wide, roomed.home = shape, shapes, wide, home
	return roomed
end
local function Room()
	if held and HUD.Sizing and HUD.Sizing() and held.room then return held.room end
	-- A column or grid you pick never goes in a row's room under your character. It would grow up into it. The console
	-- names a column's place for it. Ours is the left edge.
	local pick = T.db.partyShape
	local upright = pick == "column" or pick == "grid"
	local room = Shy.Console.PartyRoom()
	if room and upright and room.column then room = room.column end
	if room then
		return Roomed(room.shape, room.shapes or (room.shape == "row" and ROW or COLUMN), room[3] - room[1], room.home)
	end
	local role = RoleHomes()
	if role then return Roomed("column", COLUMN, role.partyWidth, role.party) end
	if ns.Grid() and not upright then return Roomed("row", ROW, nil, nil) end
	return Roomed("column", COLUMN, OWN.wide, nil)
end

local function Shape(room)
	local pick = T.db.partyShape
	if pick == "row" or pick == "column" or pick == "grid" then return pick end
	return room.shapes[1] or room.shape
end

function P.SeatCount()
	return 4 + (ns.YouIn() and 1 or 0)
end

-- Plan returns a box's size in layout units and each frame's offset in it (from its top left, y down). The party is
-- a row, a column or a grid (L.SQUARE across, one more with five seats), filled from the top left. A column is as
-- wide as its room. A row shares out the room's width. Each cell's icon row (ns.CellRise) sits in the box above it.
-- The healing grid has only as many cells as hold someone, and the box fits them. It's centered on its home, so it
-- stays in the middle as people come and go. An empty seat sits past the box's end, so its cell can show if someone
-- joins in combat.
-- Cells the player sized (Own) keep that size whatever the plan.
-- `laid` is the party as Plan last laid it, for Flow, which only resizes cells.
local laid = { seats = {} }
-- What Plan hands Fit for the party, refilled each plan. Spots are kept per frame.
local planned = { seats = {}, spots = {}, at = {} }

local function SeatAt(seat, width, height)
	local shape, rise, gap = laid.shape, laid.rise, laid.gap
	height = height + (laid.foot or 0)   -- a pet's frame under each cell (Plate's PetFoot)
	if shape == "column" then return 0, rise + (seat - 1) * (rise + height + gap) end
	if shape == "grid" then
		local across = laid.across
		local col, row = (seat - 1) % across, math.floor((seat - 1) / across)
		return col * (width + gap), rise + row * (rise + height + gap)
	end
	-- A partly filled row centers whoever is in it. Empty seats sit past them, so a cell can show if someone joins in
	-- combat. An empty row starts at its beginning.
	local full = laid.total
	local shift = laid.middle and (full - math.min(full, laid.count)) * (width + gap) / 2 or 0
	return shift + (seat - 1) * (width + gap), rise
end

local function Span(width, height)
	local shape, cells, rise, gap = laid.shape, laid.cells, laid.rise, laid.gap
	height = height + (laid.foot or 0)
	if shape == "column" then return width, cells * (rise + height) + (cells - 1) * gap end
	if shape == "grid" then
		local across = math.min(laid.across, cells)
		local down = math.ceil(cells / laid.across)
		return across * width + (across - 1) * gap, down * (rise + height) + (down - 1) * gap
	end
	return cells * width + (cells - 1) * gap, rise + height
end

local alone = {}   -- kind -> a lone frame's spot in its box, made once
local function Plan(def)
	local width, height = L.Size(def.kind)
	if not def.party then
		local spots = alone[def.kind]
		if not spots then
			spots = { [def.keys[1]] = { 0, 0 } }
			alone[def.kind] = spots
		end
		return width, height, spots
	end
	local size = T.db.size
	local gap = P.SEAM / size
	local grid = ns.Grid()
	local seats, count = F.Seats(nil, nil, planned.seats)
	local total = #seats
	local room = Room()
	local shape = Shape(room)
	-- Each cell kind at its made size. Row and column cells then take their room's width when the shape matches.
	for name, made in pairs(L.CELL) do
		local layout = L.LAYOUTS[name]
		layout.width, layout.height = made[1], made[2]
	end
	if room.wide and shape == room.shape then
		if shape == "column" then L.LAYOUTS.squad.width = room.wide / size else L.FitSquad(room.wide / size, gap, total) end
	end
	wornW, wornH = Own()
	L.Cell(wornW, wornH)
	width, height = L.Size("party")
	local spots, kept = wipe(planned.spots), planned.at
	laid.shape, laid.total, laid.roomShape, laid.roomWide, laid.roomed = shape, total, room.shape, room.wide, true
	laid.across = total > 2 * L.SQUARE and L.SQUARE + 1 or L.SQUARE
	laid.rise, laid.gap, laid.count = ns.CellRise(), gap, count
	laid.foot = grid and 0 or ns.Plate.PetFoot()
	laid.cells = grid and math.max(1, count) or total
	laid.middle = shape == "row" and not grid and count > 0
	wipe(laid.seats)
	for seat, key in ipairs(seats) do
		laid.seats[seat] = key
		local spot = kept[key] or {}
		kept[key], spots[key] = spot, spot
		spot[1], spot[2] = SeatAt(seat, width, height)
	end
	if not spots[F.SELF] then   -- without a seat it never shows
		local spot = kept[F.SELF] or {}
		kept[F.SELF], spots[F.SELF] = spot, spot
		spot[1], spot[2] = 0, laid.rise
	end
	local w, h = Span(width, height)
	return w, h, spots
end

local function Cells()
	local cells = laid.cells or 4
	if laid.shape == "column" then return 1, cells end
	if laid.shape == "grid" then return math.min(laid.across, cells), math.ceil(cells / laid.across) end
	return cells, 1
end

-- What the party's box was last laid out by: grid or row, test party or not, and who sits where. The roster asks on
-- every change, mostly to hear nothing changed. So it compares in place and builds nothing.
local seated = { seats = {} }
local asked = {}   -- who sits where now, as last asked
local function Make()
	return ns.GridWanted() and true or false, ns.SampleWanted() and true or false
end
local function Seat()
	local grid, sample = Make()
	local _, count = F.Seats(grid, sample, seated.seats)
	seated.grid, seated.sample, seated.count = grid, sample, count
end
-- Returns nil if nothing changed, "seats" if only who sits where or the test party changed (the party alone), or
-- "make" if the grid or row changed.
local function Reseated()
	local grid, sample = Make()
	if grid ~= seated.grid then return "make" end
	if sample ~= seated.sample then return "seats" end
	local seats, count = F.Seats(grid, sample, asked)
	local was = seated.seats
	if count ~= seated.count or #seats ~= #was then return "seats" end
	for i = 1, #seats do
		if seats[i] ~= was[i] then return "seats" end
	end
	return nil
end

function P.Lift()
	return ns.Rise() * T.db.size + P.SEAM
end

-- Each box's default position: { boxPoint, screenPoint, x, y }. In ShyDock's layouts by role, where the role places
-- each frame round your character. With the console not in use yet, where the game's frames sit.
local Homes   -- defined below. These are the homes before Level

local function Copy(homes)
	local out = {}
	for k, v in pairs(homes) do out[k] = v end
	return out
end

-- Your frame and your target's side by side. The one whose bars sit lower in its box is raised so both bars meet on
-- one line. Raised, not lowered, so neither gets closer to what's below. Same in every look (L.GameSink). The game's
-- own layouts leave them where Edit Mode has them.
-- Each step returns a separate reused table. A step reads the one before and never writes into it.
local levelled, raised = {}, {}
local function Into(out, homes)
	wipe(out)
	for k, v in pairs(homes) do out[k] = v end
	return out
end
local function Level(homes)
	if homes.game then return homes end
	local k = T.db.size * L.LAYOUTS.main.height / L.GAME_ROWS.main.art
	local mine, its = L.GameSink(L.GAME_SHAPES.main) * k, L.GameSink(L.GAME_SHAPES.target) * k
	local key = mine < its and "player" or "target"
	local at = homes[key]
	if not at or math.abs(mine - its) < 0.01 then return homes end
	local out = Into(levelled, homes)
	out[key] = Put(raised, at[1], at[2], at[3], at[4] + math.abs(mine - its))
	return out
end

-- A point's share across a box (`low`, `high`: "LEFT", "RIGHT") or up it ("BOTTOM", "TOP").
local function Share(point, low, high)
	if point:find(low) then return 0 end
	if point:find(high) then return 1 end
	return 0.5
end

-- Every box on whole screen pixels. Its home moves to the nearest pixel corner by its current size (Fit sizes it to
-- whole pixels at its scale). So frames, art and borders fall on pixels in every layout. A frame hung by its end from
-- your frame or your target's (within a pixel) keeps that end on theirs. Your pet may hang by its box's end or its frame's.
local ORDER = { "player", "target", "party", "pet", "targettarget", "focus" }
local ends = {}   -- for each end of the boxes placed so far: where it was, then where it is now
local wholed, moved = {}, {}   -- Whole's answer, and a table per kind it moves
for _, kind in ipairs(ORDER) do moved[kind] = {} end
local function Whole(homes)
	local per = UI.Per(UIParent)
	if not per then return homes end
	local W, H = UIParent:GetWidth(), UIParent:GetHeight()
	local out, n = nil, 0
	for _, kind in ipairs(ORDER) do
		local box, at = P.boxes[kind], homes[kind]
		if box and type(at) == "table" and at[4] then
			local s = box:GetScale()
			local w, h = box:GetWidth() * s, box:GetHeight() * s
			local left = W * Share(at[2], "LEFT", "RIGHT") + at[3] - w * Share(at[1], "LEFT", "RIGHT")
			local bottom = H * Share(at[2], "BOTTOM", "TOP") + at[4] - h * Share(at[1], "BOTTOM", "TOP")
			local dx, dy = UI.Px(left, per) - left, UI.Px(bottom, per) - bottom
			-- (Your pet's frame ends its mood ring's room short of its box's end.)
			local frame = kind == "pet" and left + w - ns.MoodSpan(s) or nil
			for i = 1, n, 2 do
				if math.abs(ends[i] - left) < 1 / per then dx = ends[i + 1] - left break end
				if math.abs(ends[i] - left - w) < 1 / per then dx = ends[i + 1] - left - w break end
				if frame and math.abs(ends[i] - frame) < 1 / per then dx = ends[i + 1] - frame break end
			end
			ends[n + 1], ends[n + 2], ends[n + 3], ends[n + 4] = left, left + dx, left + w, left + w + dx
			n = n + 4
			if dx ~= 0 or dy ~= 0 then
				out = out or Into(wholed, homes)
				out[kind] = Put(moved[kind], at[1], at[2], at[3] + dx, at[4] + dy)
			end
		end
	end
	return out or homes
end

function P.Homes()
	standing.on, standing.homes = true, nil
	local ok, homes = pcall(Homes)
	standing.on, standing.homes = false, nil
	if not ok then error(homes, 0) end
	return Whole(Level(homes))
end

-- Where the party's box sits: its room's home, else our own. That's a row over where the plates meet, or a column at
-- the screen's left edge, centered up and down. Only a party laid out by Plan has a room.
local partyAt = {}   -- our own room's home, refilled each call
local function PartyHome(x, over)
	local room = Room()
	-- A different room than the cells were laid for. P.Home lays them out again, out of combat.
	if laid.roomed and (laid.roomShape ~= room.shape or laid.roomWide ~= room.wide) then laid.stale = true end
	if room.home then return room.home end
	if room.shape == "row" then return Put(partyAt, "BOTTOM", "BOTTOM", x, over) end
	local box = P.boxes.party
	local tall = box and box:GetHeight() * box:GetScale() or 0
	return Put(partyAt, "TOPLEFT", "BOTTOM", OWN.edge - UIParent:GetWidth() / 2, (UIParent:GetHeight() + tall) / 2)
end

-- Homes' answers, refilled each call: by role, and our own with a table per kind.
local byRole = {}
local ours = { player = {}, target = {}, pet = {}, focus = {}, targettarget = {} }
function Homes()
	local role = RoleHomes()
	if role then
		-- A row is centered on its place. A column hangs from it on your frames' side. So cells narrower or wider than
		-- planned stay centered, or by your frames.
		local out = byRole
		out.player, out.target, out.targettarget, out.focus = role.player, role.target, role.targettarget, role.focus
		out.pet, out.party, out.fit, out.game, out.gameAt = role.pet, PartyHome(0, 0), role.fit, role.game, role.gameAt
		return out
	end
	local size = T.db.size
	local width, height = L.Size("player")
	width, height = width * size, height * size
	local x, y, half, seam, docked = Meet()
	local out = half + width + seam
	local across = half + L.Size("target") * size + seam   -- your target's is a little narrower than yours
	local _, small = L.Size("pet")
	small = small * size
	-- Beside the plates the small frames sit on their bottom edge. Your target's target sits at your target's outer
	-- end. Your pet mirrors it at yours, and your focus sits above your pet.
	local homes = ours
	Put(homes.player, "BOTTOMRIGHT", "BOTTOM", x - half, y)
	Put(homes.target, "BOTTOMLEFT", "BOTTOM", x + half, y)
	Put(homes.pet, "BOTTOMRIGHT", "BOTTOM", x - out, y)
	Put(homes.focus, "BOTTOMRIGHT", "BOTTOM", x - out, y + small + seam)
	Put(homes.targettarget, "BOTTOMLEFT", "BOTTOM", x + across, y)
	homes.party = PartyHome(x, y + height + P.Lift())
	-- When what's beside the bars rises above them (the console's wings, the flanks' racks), the small frames go on its
	-- roof. Beside the plates they'd sit on it.
	local roof = docked and Shy.Console.Roof()
	if roof and roof > y - seam + P.HAIR then
		-- Flush with the wing they sit on, not with the plate beside it.
		local leftEdge, rightEdge = Shy.Console.WingEdges()
		if not leftEdge then leftEdge, rightEdge = x - half - width, x + across - seam end
		Put(homes.pet, "BOTTOMRIGHT", "BOTTOM", leftEdge, roof + seam)
		Put(homes.focus, "BOTTOMRIGHT", "BOTTOM", leftEdge, roof + seam + small + seam)
		Put(homes.targettarget, "BOTTOMLEFT", "BOTTOM", rightEdge, roof + seam)
	end
	return homes
end

-- A box's size on whole screen pixels at its scale `s`, from its size in layout units.
local function Boxed(width, height, k, s, per)
	return UI.Px(width * k * s, per, 1) / s, UI.Px(height * k * s, per, 1) / s
end

-- Sizes a box and anchors its frames in it. Out of combat only. A party member's pet bar hangs from its owner's cell,
-- so it goes where the cell goes.
-- Each gets only what changed since last time (`all`: everything). The box gets its size (`fitW`, `fitH`). A frame
-- gets its scale (`fitS`), size (`fitW`, `fitH`, kept by Flow too) and anchor (`fitTo`, `fitX`, `fitY`). A frame
-- drawn at a new size or scale sets `owed` for Owed to redraw. Returns whether anything changed.
local housed = false   -- the frames sit in their boxes (House)
local SLACK = 0.01     -- the game stores sizes inexactly. This close counts as the same
local function Fit(def, all)
	local box, size = P.boxes[def.kind], T.db.size
	local width, height, spots = Plan(def)
	-- A kind the game draws smaller (L.Scale) gets its box and frame at that scale.
	local small = def.party and 1 or L.Scale(def.kind)
	-- Sized on whole pixels at the box's scale. A lone frame fills its box, so Whole puts it on pixels too.
	local s, per = box:GetScale(), UI.Per(UIParent)
	local w, h = Boxed(width, height, size * small, s, per)
	-- Your pet's box holds its mood ring's room past the frame's right end. The frame keeps its own width.
	local wide = def.kind == "pet" and w + ns.MoodSpan(s) / s or w
	local told = all and true or false
	if told or box.fitW ~= wide or box.fitH ~= h or math.abs(box:GetWidth() - wide) > SLACK or math.abs(box:GetHeight() - h) > SLACK then
		box.fitW, box.fitH = wide, h
		box:SetSize(wide, h)
		told = true
	end
	box.fitScale = s
	local scale = size * small * s
	-- Inside its box a frame already inherits the box's scale.
	local wears = housed and size * small or scale
	local pad = def.party and L.Of("party").pad
	-- A party pet's frame under its owner's cell, where the party's art has one. Else a bar at the cell's end.
	local petX, petY, petW, petH
	if def.party then petX, petY, petW, petH = ns.Plate.PetFrame() end
	for _, key in ipairs(def.keys) do
		local frame = F.byKey[key]
		local button, spot = frame.button, spots[key]
		if all or frame.fitS ~= wears then
			frame.fitS, told = wears, true
			button:SetScale(wears)
		end
		local bw, bh
		if def.party then bw, bh = L.Size(frame.kind) else bw, bh = w * s / scale, h * s / scale end
		if petX and frame.kind == "partypet" then bw, bh = petW, petH end
		if all or frame.fitW ~= bw or frame.fitH ~= bh or frame.fitE ~= scale then
			frame.fitW, frame.fitH, frame.fitE, frame.owed, told = bw, bh, scale, true, true
			button:SetSize(bw, bh)
		end
		-- Offsets are in the button's own scale, so in layout units.
		local owner = not spot and F.byKey["party" .. frame.index]
		local to, x, y = box, spot and spot[1], spot and spot[2]
		local corner = "TOPLEFT"
		if owner then
			owner.pet = frame
			to, x, y = owner.button, -pad.side, -pad.top
			if petX then x, y = petX, -petY else corner = "TOPRIGHT" end
		end
		if all or frame.fitTo ~= to or frame.fitX ~= x or frame.fitY ~= y or frame.fitP ~= corner then
			frame.fitTo, frame.fitX, frame.fitY, frame.fitP, told = to, x, y, corner, true
			button:ClearAllPoints()
			if owner then button:SetPoint(corner, to, corner, x, y) else button:SetPoint("TOPLEFT", box, "TOPLEFT", x, -y) end
		end
		F.Watch(frame)
	end
	if told then
		HUD.Update(box)
		if ns.Portrait then ns.Portrait.Refocus() end
		if ns.Totems then ns.Totems.Fit() end
	end
	return told
end

-- Redraws the frames Fit resized or rescaled. Ones in sight are laid out whole now, the rest as each comes.
local function Owed()
	for _, frame in ipairs(F.list) do
		if frame.owed then
			frame.owed = nil
			F.Draw(frame)
		end
	end
end

-- Draws the party's frames for who they hold. Frames Fit resized (or all, with `whole`) are laid out whole. The rest
-- are only filled (F.Fill), since who sits where changes nothing of a plate itself.
local function DrawParty(whole)
	for _, key in ipairs(PARTY.keys) do
		local frame = F.byKey[key]
		if whole or frame.owed then
			frame.owed = nil
			F.Draw(frame)
		else
			F.Fill(frame)
		end
	end
end

-- Moves the frames into their boxes while the screen is arranged, and out again after. They keep their size and stay
-- in play's layer whatever their box wore. Out of combat only. Combat closes Edit Mode before it locks anything.
-- `on` forces in or out. nil follows Edit Mode.
local function House(on)
	if on == nil then on = HUD.IsUnlocked() and true or false end
	if housed == on then return end
	housed = on
	for _, def in ipairs(BOXES) do
		local box = P.boxes[def.kind]
		for _, key in ipairs(def.keys) do F.House(F.byKey[key], on and box or UIParent) end
		Fit(def)
	end
	if ns.Totems then ns.Totems.Fit() end
end

-- Takes every frame out of its box as combat starts (ShyFrames.lua), whatever Edit Mode says. Out of combat only.
function P.Out()
	if housed then House(false) end
end

-- In or out as Edit Mode says, after combat (ShyFrames.lua). If combat took them out with Edit Mode open, this puts
-- them back. So closing Edit Mode later fits them for play again.
function P.House()
	House()
end

-- Splits a saved gameAt string into one entry per frame kind.
local function Places(at)
	local out = {}
	for part in at:sub(#P.GAME_AT + 1):gmatch("[^,]+") do
		local kind = part:match("^(%S+)")
		if kind and not out[kind] then out[kind] = part end
	end
	return out
end

-- Which game frames each box's home is computed from (GameHomes).
P.FOLLOWS = { pet = { "pet", "player" }, focus = { "focus", "player" }, targettarget = { "target" } }

-- Drops a box's saved position when the game frame its home comes from moved in the Edit Mode layout. Boxes whose
-- source frames didn't move keep the user's position. With no previous record, every box is reset.
local function GiveWay(homes)
	local at = homes.game and homes.gameAt
	if not at or T.db.gameAt == at then return end
	local was = T.db.gameAt
	T.db.gameAt = at
	-- Legacy format without the prefix: adopt it, reset nothing.
	if type(was) == "string" and was:sub(1, #P.GAME_AT) ~= P.GAME_AT then return end
	local old, now = type(was) == "string" and Places(was) or {}, Places(at)
	for kind, box in pairs(P.boxes) do
		local moved = was == nil
		for _, of in ipairs(P.FOLLOWS[kind] or { kind }) do
			if old[of] ~= now[of] then moved = true end
		end
		if moved and HUD.IsPlaced(box) then HUD.Forget(box) end
	end
end

-- How the boxes were last placed (P.Home). `kind` is "game" (the game's own places) or "planned" (the console's
-- or ours).
local stood = {}

-- A box gets a home only when it differs from the one it was given here and still has. The cockpit reports a move
-- every time a row opens or shuts in combat, and mostly nothing of ours moves.
local given = {}   -- kind -> { the home given, as given, then its numbers; the scale }
local function Give(kind, box, at, fit)
	local was = given[kind]
	if not was then
		was = {}
		given[kind] = was
	elseif was.at == box.defaultPoint and was.fit == fit and box.givenScale == fit and at and was[1] == at[1]
		and was[2] == at[2] and was[3] == at[3] and was[4] == at[4] then
		return
	end
	if at then
		was[1], was[2], was[3], was[4] = at[1], at[2], at[3], at[4]
	else
		was[1] = nil
	end
	was.fit = fit
	-- Pass a copy. HUD.SetHome keeps it, and the homes are refilled on every call.
	HUD.SetHome(box, at and { at[1], at[2], at[3], at[4] }, fit)
	was.at = box.defaultPoint
end

-- Frames whose home is on the bars follow them when you move the bars. So the bars never dock to one of those frames,
-- or each would move the other.
local function Follows()
	local on = not RoleHomes() and Shy.Console.Housing() ~= nil
	local bars = on and HUD.Docks and HUD.Docks.Piece("bar1") or nil
	for kind, box in pairs(P.boxes) do HUD.GoesWith(box, kind ~= "party" and bars or nil) end
	stood.wedged = on
end

-- A box's left, bottom, right and top in UIParent units, or nil before it has a place.
function P.Edges(box)
	local l, b, w, h = box:GetRect()
	if not h then return nil end
	local k = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * k, b * k, (l + w) * k, (b + h) * k
end

-- The side of your pet's frame its hawks stand on (Totems.lua), `reach` UIParent units past it. Its top in a classic
-- layout, where chat is at its outer end. Its inner end if there's room in line with your frame there and not at the
-- outer one, or if the screen ends. Else its outer end.
function P.HawkSide(reach)
	local pet = P.boxes.pet
	if stood.wedged and not HUD.IsPlaced(pet) then return "top" end
	local l, b, r, t = P.Edges(pet)
	local left, bottom, right, top = P.Edges(P.boxes.player)
	if not (l and left) then return "outer" end
	if l < reach then return "inner" end
	local stacked = t <= bottom + HUD.SEAM or b >= top - HUD.SEAM
	return stacked and l - reach < left - HUD.SEAM and r + reach <= right + HUD.SEAM and "inner" or "outer"
end

-- Puts each box at its home. Standing in for the game's frames, boxes take their size (the party keeps its size). A
-- resized or rescaled frame is redrawn (Owed), unless `later`, when the caller draws.
local before = {}   -- kind -> { scale, width, height } as P.Home found the box
function P.Home(later)
	for kind, box in pairs(P.boxes) do
		local was = before[kind]
		if not was then
			was = {}
			before[kind] = was
		end
		was[1], was[2], was[3] = box:GetScale(), box:GetWidth(), box:GetHeight()
	end
	local homes = P.Homes()
	stood.kind = homes.game and "game" or "planned"
	for kind, box in pairs(P.boxes) do Give(kind, box, homes[kind], kind ~= "party" and homes.fit or nil) end
	Follows()
	-- A box given a new scale is fitted to whole pixels at it, by its SetScale hook or here. Then it's placed again by
	-- its new size, since its home was snapped to pixels by the old one.
	if not InCombatLockdown() then
		local again
		for _, def in ipairs(BOXES) do
			local box, was = P.boxes[def.kind], before[def.kind]
			if box.fitScale ~= box:GetScale() or (def.party and laid.stale) then
				if def.party then laid.stale = nil end
				Fit(def)
			end
			if was[1] ~= box:GetScale() or was[2] ~= box:GetWidth() or was[3] ~= box:GetHeight() then again = true end
		end
		if again then
			homes = P.Homes()
			for kind, box in pairs(P.boxes) do Give(kind, box, homes[kind], kind ~= "party" and homes.fit or nil) end
			Follows()
		end
		if not later then Owed() end
	end
	GiveWay(homes)
	if ns.Totems then ns.Totems.Fit() end
end

-- The cockpit came, went or moved. It reports this every time a row opens or shuts in combat. The game's own places
-- ignore it. Otherwise every frame goes where the console plans it round the cockpit, laid out again if its room
-- changed (P.Home).
local function Moved()
	local active = Shy.Console.Active()
	if stood.kind == "game" and not active then return end
	if held and HUD.Sizing and HUD.Sizing() then return end
	P.Home()
end

-- A frame switched on or off from anywhere. HUD.Switched tells Edit Mode to show it or not.
local switched = {}
local function Switched()
	for _, def in ipairs(BOXES) do
		local box, on = P.boxes[def.kind], T.db.units[def.kind] == true
		if box and switched[def.kind] ~= on then
			if switched[def.kind] ~= nil then HUD.Switched(box) end
			switched[def.kind] = on
		end
	end
end

-- Lays out the party alone: fits its box to its cells, redraws its plates and fires "SHY_FRAMES_FIT" with "party".
-- SHY_FRAMES then tells the rest of the screen the frames changed, as after any setting. Out of combat only.
local function Relay()
	Seat()
	if not Fit(PARTY) then HUD.Update(P.boxes.party) end
	P.Home(true)
	DrawParty(true)
	Owed()
	Shy:Fire("SHY_FRAMES_FIT", "party")
	Shy:Fire("SHY_FRAMES")
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Who sits where in the party changed, and nothing else. Fits the box, fills the plates (laid out whole only where a
-- cell changed size) and fires "SHY_FRAMES_FIT". Other frames stay as they were. Out of combat only.
-- The test party only means an empty seat holds a sample member or nobody.
local drawnBy = {}   -- the grid and the test party as the party's frames were last laid (Lay)
local function Shuffle()
	drawnBy.sample = ns.TakeSample() and true or false
	Seat()
	-- Whether the box shows depends on who's in the group. So update it even when nothing moved.
	if not Fit(PARTY) then HUD.Update(P.boxes.party) end
	P.Home(true)
	DrawParty()
	Owed()
	Shy:Fire("SHY_FRAMES_FIT", "party")
end

-- Lays out every frame as the settings and the console have it. Fit changes only what differs, and only resized or
-- rescaled frames redraw. So a console or group change that moves no frame sets nothing. Party frames are laid out
-- whole when the grid or row is switched, and refilled when the test party comes or goes.
-- `all` redoes and redraws everything (a setting changed). `alone` leaves the raid's cells undrawn. Out of combat only.
local function Lay(all, alone)
	-- The main height is set here, with the buttons that carry it. Never one without the other.
	L.MainHeight(T.db.height)
	-- Same for the party's cell kind, grid or row.
	L.Party(ns.TakeGrid())
	local grid = ns.Grid() and true or false
	local sample = ns.TakeSample() and true or false
	Seat()
	if grid ~= drawnBy.grid then
		for _, key in ipairs(PARTY.keys) do F.byKey[key].owed = true end
	end
	local filled = sample ~= drawnBy.sample
	drawnBy.grid, drawnBy.sample = grid, sample
	for _, def in ipairs(BOXES) do Fit(def, all) end
	P.Home(true)
	if all then
		for _, frame in ipairs(F.list) do frame.owed = nil end
		F.Redraw(alone)
	else
		if filled then DrawParty() end
		Owed()
	end
	-- The cells may have changed width. ShyBuffs fits its rows to them.
	Shy:Fire("SHY_FRAMES_FIT")
end

-- Returns whether it was laid out now (out of combat), with its frames drawn. With `alone`, if laid out now, the raid's
-- cells are the caller's to draw. After combat they're drawn with the frames.
function P.Apply(alone)
	Switched()
	local now = not InCombatLockdown()
	return ns.AfterCombat("place", function() Lay(true, alone and now) end)
end

local function Relaid()
	ns.AfterCombat("place-lay", Lay)
end

-- Someone came or went, a role was given, you became the healer, or the test party was asked for. The party's box is
-- laid out again if who sits where changed. After combat, once.
function P.Reseat()
	local change = Reseated()
	if change == "seats" then
		ns.AfterCombat("place-seats", Shuffle)
	elseif change then
		Relaid()
	end
end

local function Within(width, height)
	local least, most = L.CELL_LEAST[L.UNITS.party.layout], L.CELL_MOST
	return math.floor(math.max(least[1], math.min(most[1], width)) + 0.5), math.floor(math.max(least[2], math.min(most[2], height)) + 0.5)
end

-- Sets the party cell size from now on, kept for the cell kind. The party is laid out again by it, after combat.
function P.SetCell(width, height)
	width, height = Within(width, height)
	local kept = HUD.Act.Keep(P.boxes.party)
	kept.w, kept.h, kept.cell = width, height, L.UNITS.party.layout
	ns.AfterCombat("party-cell", Relay)
end

-- Resizes the party's cells and nothing else: the box round them, each cell at its seat, each plate's size
-- (Plate:Flow). Who sits where, the shape and the room over a cell are as Plan left them (`laid`). Only changed cells
-- and places are set. Out of combat only.
local function Flow(s, width, height)
	L.Cell(width, height)
	local box = P.boxes.party
	local petX, petY, petW, petH = ns.Plate.PetFrame()
	if (laid.foot or 0) > 0 then laid.foot = ns.Plate.PetFoot() end
	local w, h = Span(width, height)
	box:SetSize(Boxed(w, h, s.size, s.scale, s.per))
	local sliver = L.LAYOUTS.sliver
	for seat, key in ipairs(laid.seats) do
		local frame = F.byKey[key]
		local button = frame.button
		if frame.fitW ~= width or frame.fitH ~= height then
			frame.fitW, frame.fitH = width, height
			button:SetSize(width, height)
		end
		local x, y = SeatAt(seat, width, height)
		if frame.fitX ~= x or frame.fitY ~= y then
			frame.fitX, frame.fitY = x, y
			button:SetPoint("TOPLEFT", box, "TOPLEFT", x, -y)
		end
		-- A plate not built yet gets its size when it's built.
		local plate = F.Built(frame)
		if plate then plate:Flow() end
		local pet = plate and plate.trim and frame.pet   -- while it has one (Plate:PetTrim)
		if pet and petX then
			-- The art's pet frame keeps its place and size in the cell.
			if pet.fitW ~= petW or pet.fitH ~= petH then
				pet.fitW, pet.fitH = petW, petH
				pet.button:SetSize(petW, petH)
			end
			if pet.fitX ~= petX or pet.fitY ~= -petY then
				pet.fitX, pet.fitY = petX, -petY
				pet.button:SetPoint("TOPLEFT", button, "TOPLEFT", petX, -petY)
			end
			local bar = F.Built(pet)
			if bar then bar:Arrange() end
		elseif pet and pet.fitH ~= sliver.height then
			pet.fitH = sliver.height
			pet.button:SetHeight(sliver.height)
		end
	end
end

-- A party box handle is dragged (Shy.HUD.Grip's shape). The box's growth since the press is shared among the cells
-- across and down. Cells follow the mouse a whole unit at a time. A step resizes only them and the box (Flow). On
-- release the size is kept and the party is laid out whole, once. No drag starts in combat, and combat ends one.
local function Reshape(wider, taller, phase, point)
	local box = P.boxes.party
	if phase == "start" then
		held = nil
		if InCombatLockdown() then return end
		local width, height = L.Size("party")
		local across, down = Cells()
		-- Read once, so a step doesn't query the game.
		held = { w = width, h = height, across = across, down = down, hold = HUD.Hold(box, point), placed = HUD.IsPlaced(box),
			role = RoleHomes(), room = Copy(Room()), size = T.db.size, scale = box:GetScale(), per = UI.Per(UIParent) }
		held.w0, held.h0 = Within(width, height)   -- whole units, as a drag that went nowhere leaves them
	end
	local s = held
	if not s then return end
	local width, height = Within(s.w + (wider or 0) / s.size / s.across, s.h + (taller or 0) / s.size / s.down)
	local free = not InCombatLockdown()
	if free and (s.width ~= width or s.height ~= height) and (s.width or width ~= s.w0 or height ~= s.h0) then
		s.width, s.height = width, height   -- the panel's Width and Height read these during the drag
		Flow(s, width, height)
		s.hold()
	end
	if phase ~= "stop" then return end
	held = nil
	if not (free and s.width) then return end   -- it never moved, or combat ended it. Cells stay as planned
	-- A drag back to where it began keeps nothing. The cells go back to the plan, to the fraction.
	if width ~= s.w0 or height ~= s.h0 then
		local kept = HUD.Act.Keep(box)
		kept.w, kept.h, kept.cell = width, height, L.UNITS.party.layout
	end
	Relay()
	-- A placed box keeps the edges the handle didn't move. One at its home stays there at its new size.
	if s.placed then s.hold(true) else HUD.Apply(box) end
end

-- The box's own controls on the layout editor's panel: its cells' width and height. Each applies when its slider is
-- released, since the frames refit by them and the panel sits beside them.
local function Panel(panel, Put, group, width)
	local own = panel.partyCells
	if not own then
		own = {}
		local function Knob(label, index, desc)
			local pending
			return group:Slider(panel, label, math.min(L.CELL_LEAST.squad[index], L.CELL_LEAST.grid[index]), L.CELL_MOST[index], 1,
				function()
					if pending then return pending end
					if held and held.width then return index == 1 and held.width or held.height end
					return math.floor(select(index, L.Size("party")) + 0.5)
				end,
				function(v) pending = v end,
				{ width = width, desc = desc,
					settle = function(v)
						pending = nil
						local w, h = L.Size("party")
						if v == math.floor((index == 1 and w or h) + 0.5) then return end
						if index == 1 then w = v else h = v end
						P.SetCell(w, h)
					end })
		end
		own.width = Knob("Frame width", 1, "How wide each party member's frame is.")
		own.height = Knob("Frame height", 2, "How tall each party member's frame is.")
		panel.partyCells = own
	end
	Put(own.width, 38)
	Put(own.height, 38)
end

-- Edit Mode places the stance bar. An older console layout may leave it under a plate.

local function Rect(frame)
	local left, bottom, width, height = frame:GetScaledRect()
	if ns.Units.Secret(left, bottom, width, height) or not (left and bottom and width and height) then return nil end
	return left, bottom, left + width, bottom + height
end

-- Whether the stance bar overlaps the player or target plate.
function P.Crowded()
	local stance = Shy.Bars.Get("stance")
	if not (stance and stance.frame and stance:Shown()) then return false end
	local left, bottom, right, top = Rect(stance.frame)
	if not left then return false end
	for _, key in ipairs(PAIR) do
		local l, b, r, t = Rect(P.boxes[key])
		-- Over 2 units: touching edges are normal on the console.
		if l and math.min(right, r) - math.max(left, l) > 2 and math.min(top, t) - math.max(bottom, b) > 2 then return true end
	end
	return false
end

local told
function P.TellIfCrowded()
	if told or not Shy.Console.Present() or not (T.db.units.player or T.db.units.target) then return end
	if P.Crowded() then
		told = true
		T:Print("your stance bar overlaps your frames. Set up your layout again (/shy setup) to move it.")
	end
end

function P.Start()
	C_Timer.After(5, P.TellIfCrowded)   -- after the action bars have laid out
	L.Party(ns.TakeGrid())
	local homes = P.Homes()
	for _, def in ipairs(BOXES) do
		local width, height = Plan(def)
		local at = homes[def.kind]
		at = at and { at[1], at[2], at[3], at[4] }
		local box = HUD.Create({
			id = def.id, title = def.title, secure = true, group = def.group,
			-- A click targets the unit, so the box rises only when dragged.
			layer = { raiseOnPress = false },
			width = width * T.db.size, height = height * T.db.size,
			point = at,
			shown = function() return T.db.units[def.kind] end,
			-- Its own setting under Frames. Switched off, it isn't a piece of the screen.
			switch = {
				get = function() return T.db.units[def.kind] == true end,
				set = function(on) Shy.Settings.Change("Frames", "units." .. def.kind, on and true or false) end,
			},
			empty = def.empty,
			sample = def.party and function() P.Reseat() end or nil,
			-- Handles on every corner and side only while the screen is arranged. In play the cells are clickable to
			-- their edges.
			grip = def.party and {
				shape = Reshape, corners = "slim",
				points = function() return not HUD.IsUnlocked() and NO_HANDLES or nil end,
				tip = "Drag to make the party's frames wider or taller.",
			} or nil,
			-- When the party shows (Shy.Visible): faded, and hidden outright when fully faded. Never asked in combat.
			shows = def.party and {
				frames = function()
					wipe(partied)
					for _, frame in ipairs(F.list) do
						if frame.index then partied[#partied + 1] = frame.button end
					end
					return partied
				end,
				shown = function() return T.db.units.party == true end,
				mouse = function(on)
					F.away = not on or nil
					ns.AfterCombat("party-away", function()
						for _, frame in ipairs(F.list) do
							if frame.index then F.Watch(frame) end
						end
					end)
				end,
			} or nil,
		})
		P.boxes[def.kind] = box
		-- Standing in for the game's frames, at their size, where Edit Mode places them.
		if homes.fit and not def.party then HUD.SetHome(box, at, homes.fit) end
		if def.party then
			-- Immersion watches the party's box while the HUD is faded.
			local immersion = Shy.Immersion
			if immersion and immersion.Watch then immersion.Watch("group", box) end
			box.panel = Panel
		end
		-- Layout mode resizes a box by its scale. The frames follow.
		hooksecurefunc(box, "SetScale", function()
			ns.AfterCombat("fit-" .. def.kind, function() Fit(def) end)
		end)
	end
	GiveWay(homes)
	-- The console moved or changed width, so the party's cells are cut to the plates' span. The console fires this on
	-- every change it makes, so Lay sets only what changed.
	Shy:On("SHY_CONSOLE", Relaid)
	-- A new look moves the frames (P.Home). A new color in the same look moves nothing, unless the console replanned
	-- your frames with it. ShyDock returns the same homes while its plan holds.
	local looked = {}
	Shy:On("SHY_THEME", function()
		local theme = Shy.Theme
		local look, stamp = theme.Look(), theme.LookStamp and theme.LookStamp() or false
		local homes = Shy.Console.UnitHomes() or false
		local same = looked.look == look and looked.stamp == stamp and looked.homes == homes
		looked.look, looked.stamp, looked.homes = look, stamp, homes
		if not same then ns.AfterCombat("home", P.Home) end
	end)
	-- The cooldown manager came, went or changed size. By role your frames sit round it. A classic layout's party
	-- row over the plates keeps clear of it. Either way, lay out again.
	Shy:On("SHY_COCKPIT", function()
		ns.AfterCombat("moved", Moved)
	end)
	-- A part turned off or on (ShyBuffs puts icons over the plates), so lay out again.
	Shy:On("SHY_SLEPT", function(a) if a ~= T and not T.asleep then P.Apply() end end)
	Shy:On("SHY_JOINED", function() if not T.asleep then P.Apply() end end)
	local events = CreateFrame("Frame")
	events:RegisterEvent("UI_SCALE_CHANGED")
	events:RegisterEvent("DISPLAY_SIZE_CHANGED")
	events:SetScript("OnEvent", Shy.Clocked("frames: the screen's size", function() P.Home() end))
	-- Another Edit Mode layout is in use, or the current one changed. The game's frames may have moved, and the console
	-- may have started or stopped. Wait a frame for the game to lay its frames out.
	local layouts = CreateFrame("Frame")
	layouts:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	local again = Shy.Clocked("frames: another layout", P.Apply)
	layouts:SetScript("OnEvent", Shy.Clocked("frames: another layout", function() C_Timer.After(0, again) end))
	local roster = CreateFrame("Frame")
	roster:RegisterEvent("GROUP_ROSTER_UPDATE")
	roster:RegisterEvent("PLAYER_ROLES_ASSIGNED")
	roster:SetScript("OnEvent", Shy.Clocked("frames: who is in your group", P.Reseat))
	Shy:On("SHY_ROLE", P.Reseat)
	-- ShyBuffs' row on your focus came or went. Whoever planned the screen keeps room over it, or gives it back.
	local focusRow = false
	Shy:On("SHY_BUFFS_ROWS", function()
		local buffs = Shy.addons.Buffs
		local on = buffs and buffs.FocusRow and buffs:FocusRow() or false
		if on == focusRow then return end
		focusRow = on
		ns.AfterCombat("home", P.Home)
	end)
	-- The screen is arranged, or no longer. The test party and the party's handles come and go with it.
	Shy:On("SHY_HUD_LAYOUT", function()
		ns.AfterCombat("house", House)
		P.Reseat()
		local grip = HUD.Grip and HUD.Grip(P.boxes.party)
		if grip then grip:Follow() end
	end)
	-- Edit Mode is closing. The frames leave their boxes while the boxes still exist, before anything is put away.
	Shy:On("SHY_HUD_CLOSING", function() ns.AfterCombat("house", House) end)
	-- The party's box was placed again (size reset, another Edit Mode layout, a setup that forgets sizes). Its cells
	-- take their kept size now.
	hooksecurefunc(HUD, "Apply", function(box)
		if box ~= P.boxes.party or held then return end
		local w, h = Own()
		if w ~= wornW or h ~= wornH then Relaid() end
	end)
end
