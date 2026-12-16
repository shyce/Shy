-- Frame positions: one Shy.HUD box per frame (the party and its pets share one).
-- The HUD hides a secure box in combat, so in play each button is parented to UIParent and only anchored to its box.
-- While the screen is arranged (never in a fight) each stands in its box: a piece is then one frame, lifted whole.
-- Default positions: on ShyDock's housing while its console is in use; where the game's own frames stand while it
-- isn't yet (GameHomes); without ShyDock, fixed offsets scaled by screen height.
-- The party stands in the room the console gives it (Dock:PartyRoom: never in your character's room), in the shape
-- you pick (T.db.partyShape) or the room's own. Without a console it hangs where the game's party hangs, or without
-- ShyDock at the screen's left edge (the healing grid a row over the plates).
--
-- The party's box is sized by its cells' width and height, not by a scale alone: in layout mode every corner and
-- side of it makes the cells wider or taller, and its panel there has a Width and a Height (by scale
-- alone, a tank's column could only be made narrower by making everything on it smaller). The size is kept with the box's place (its entry, as `w` and `h` in layout units, with `cell`
-- the kind it was given to: the row's and column's "squad", or the healing grid's, which are made differently),
-- so "Reset size", another Edit Mode layout and a setup that forgets sizes all give the planned cells back.

local ADDON, ns = ...
local T, L, F = ns.T, ns.Layout, ns.Frames
local HUD, UI = Shy.HUD, Shy.UI

local P = {}
ns.Place = P

local BASE_HEIGHT = 1200      -- the screen height the offsets below were measured on
local MEET_X, MEET_Y = 29, 160.6    -- where player and target meet: right of center, above the bottom
P.SEAM = Shy.HUD.SEAM         -- between two party cells, and from their row to what rises under it
P.HAIR = 0.5                  -- less than this apart is rounding, not one thing standing over another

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

-- The party's cells as the player made them: width, height in layout units, or nil while they are as planned.
local held    -- a handle's drag: the cells as it began, how many share it, the role's plan as it stood (Reshape)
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

-- Where the player's and target's plates meet, from the screen's bottom center; half the gap between them;
-- the console's seam (0 without one); and the console, when there is one.
local function Meet()
	local size = T.db.size
	local width = L.Size("player") * size
	local k = UIParent:GetHeight() / BASE_HEIGHT
	local left, bottom, dockWidth, dockHeight = Shy.Console.Housing()
	if not left then return MEET_X * k, MEET_Y * k, 0, 0, false end
	-- On the console every piece keeps its seam from the next: the plates from the bars under them,
	-- from each other (as far as the housing's width allows) and from the small frames.
	local seam = Shy.Console.Seam() or 0
	local half = math.max(0, math.min(seam, dockWidth - 2 * width)) / 2
	return left + dockWidth / 2 - UIParent:GetWidth() / 2, bottom + dockHeight + seam, half, seam, true
end

-- Where a point of a rectangle stands: its x and y.
local function Spot(left, bottom, width, height, point)
	local x = point:find("LEFT") and left or point:find("RIGHT") and left + width or left + width / 2
	local y = point:find("BOTTOM") and bottom or point:find("TOP") and bottom + height or bottom + height / 2
	return x, y
end

-- A frame's rectangle from its anchors, each up to the screen, at its size and scale: left, bottom, width, height in
-- UIParent units. For a frame the engine doesn't draw (ours stand in for the game's: Blizzard.lua), which has no
-- rectangle of its own to read, while Edit Mode still anchors it where its layout says. nil where one can't be read.
local function Anchored(frame, depth)
	if frame == UIParent then return 0, 0, UIParent:GetWidth(), UIParent:GetHeight() end
	if not frame or depth > 6 or frame:GetNumPoints() < 1 then return nil end
	local point, rel, relPoint, x, y = frame:GetPoint(1)
	if type(rel) == "string" then rel = _G[rel] end
	local l, b, w, h = Anchored(rel or frame:GetParent() or UIParent, depth + 1)
	if not l then return nil end
	-- (Its size and offsets are in its own scale.)
	local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local fw, fh = frame:GetWidth(), frame:GetHeight()
	if ns.Units.Secret(s, fw, fh, x, y) or not (s and fw and fh and x and y) then return nil end
	fw, fh = fw * s, fh * s
	local ax, ay = Spot(l, b, w, h, relPoint or point)
	local px, py = Spot(0, 0, fw, fh, point)
	return ax + x * s - px, ay + y * s - py, fw, fh
end

-- A game frame's rectangle on the screen, in UIParent units from its bottom left: left, bottom, right, top. Drawn,
-- as it is drawn; else where its anchors put it. nil while it can't be read.
local function GameRect(name)
	local frame = type(name) == "string" and _G[name] or name
	if not frame then return nil end
	local left, bottom, right, top = Shy.UI.ScreenRect(frame, true)
	if left == false then return nil end
	local drawn = left ~= nil
	-- (Drawn and with a size: as it is drawn. A frame with none, not drawn or empty, where its anchors put it; an empty
	-- one the anchors can't place keeps its corner, as the game's party frame with nobody in it.)
	if not drawn or (right <= left and top <= bottom) then
		local l, b, w, h = Anchored(frame, 0)
		if l and (w > 0 or h > 0 or not drawn) then return l, b, l + w, b + h end
		if not drawn then return nil end
	end
	return left, bottom, right, top
end

-- The game's Edit Mode layout in use (Modern, Classic or one of the player's), as the game keeps it: its systems, each
-- with its anchor and settings. nil where it can't be read.
-- (The game hands out a whole copy at every asking: the layouts are read as Shy.Layouts keeps them. The presets are
-- the game's own, made as it loads and never changed: copied once, from the one keeper of them.)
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

P.GameLayout, P.GameRect, P.Spot = GameLayout, GameRect, Spot   -- the raid stands by them too (Raid.lua)

-- Each unit frame's system in it, by our kind: the game's frame and its index.
local SYSTEM = { player = { "PlayerFrame", "Player" }, target = { "TargetFrame", "Target" }, focus = { "FocusFrame", "Focus" },
	pet = { "PetFrame", "Pet" }, party = { "PartyFrame", "Party" } }
local FRAME_SIZE = { least = 100, step = 5 }   -- the frame size slider's stored steps (EditModeSettingDisplayInfo)

-- Where the game's layout puts one of its unit frames: left, bottom, right, top in UIParent units, from its anchor,
-- its frame's size and its Frame Size setting. A pet at its default place stands where the game seats it under your
-- frame (nil here). nil where it can't be read.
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
	local left, bottom = ax + (a.offsetX or 0) * scale - px, ay + (a.offsetY or 0) * scale - py
	return left, bottom, left + w, bottom + h
end

-- A console that isn't in use (ShyDock is on, the Edit Mode layout in use is the game's, Modern or Classic, or the
-- player's own): nothing was laid out round these frames, so each stands where that layout has the game's own, on
-- its middle: yours, your target's, your pet's, your focus's, your target's target's; the party a column hung where
-- the game's hangs. A small one the game hasn't laid out stands as before: your pet under your frame and your
-- target's target under your target's, each at the end nearest the middle, your focus under your pet. nil with the
-- console in use, without ShyDock, or while the game's frames can't be read. (Homes are in UIParent units: a box's
-- scale, `fit`, is taken off by Shy.HUD.)
local GAME = { player = "PlayerFrame", target = "TargetFrame", party = "PartyFrame" }
P.GAME_AT = "game: "   -- how what was read of the game's places begins (GiveWay)
-- (The small ones by their frames: your target's target is your target frame's own.)
local SMALL = {
	pet = function() return PetFrame end,
	focus = function() return FocusFrame end,
	targettarget = function() return TargetFrame and TargetFrame.totFrame end,
}

local PAIR = { "player", "target" }   -- your frame and your target's
-- FIT: how far from the game's own width your frame may be sized to stand in for it.
local FIT = { least = 0.6, most = 1.6 }
-- The game's pet in its default place: the first frame in the column hung under your frame (PlayerFrame.xml's bottom
-- container: its top 25 over your frame's foot). In your frame's scale, on your frame's 232.
local PET = { Y = 25, PLAYER = 232 }

-- Where a kind's box stands in the game's frame it is shaped as (L.GAME_ART's box), in that frame's units: its middle
-- off the frame's (right, up), and how far in it is from the frame's left, right and top.
local function ArtBox(kind)
	local art = L.GameArt(kind)
	local f, b = art.frame, art.box
	return b[1] + b[3] / 2 - f[1] / 2, f[2] / 2 - (b[2] + b[4] / 2), b[1], f[1] - b[1] - b[3], b[2]
end

-- (Its answer is one table, its places one each, filled again at every asking: whoever keeps a place copies it.)
local gamed = { homes = { player = {}, target = {}, party = {}, pet = {}, focus = {}, targettarget = {} },
	ends = { player = {}, target = {} }, layout = nil }
-- (What was read of the game's places, for GiveWay: they alone, not our frames' looks or sizes. Five a place, in the
-- order they are read: kind, left (false: not read), bottom, right, top. `said`: the same as the words were last made
-- from, and `saidAs` those words: made again only when one of them is another.)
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
local function GameAt(kind)
	local l, b, r, t = LayoutRect(gamed.layout, kind)
	if l then return Saw(kind, l, b, r, t) end
	return Saw(kind, GameRect(GAME[kind]))
end
local function Put(at, point, relative, x, y)
	at[1], at[2], at[3], at[4] = point, relative, x, y
	return at
end

local function GameHomes()
	if Shy.Console.Active() then return nil end
	local half = UIParent:GetWidth() / 2
	-- (Each frame where the game's layout puts it, read from the layout itself: the game doesn't draw its frames while
	-- ours stand in for them. Where the layout can't be read, where the game's frame stands.)
	local layout = GameLayout()
	gamed.layout, seen.n = layout, 0
	-- (As wide as the game's player frame, so yours takes its place at its size: `fit`, the boxes' given scale.)
	local pl, _, pr = GameAt("player")
	if not pl or pr <= pl then return nil end
	-- (As wide as its art's box.)
	local k = (pr - pl) / PET.PLAYER
	local across = L.GameArt("player").box[3] * k
	local fit = math.max(FIT.least, math.min(FIT.most, across / (L.Size("player") * T.db.size)))
	local size = T.db.size * fit
	local homes = gamed.homes
	homes.partyShape, homes.partyWidth, homes.fit = "column", L.CELL.squad[1] * T.db.size, fit
	local ends = gamed.ends   -- by kind: the plate's left, bottom and right as it stands there
	for _, kind in ipairs(PAIR) do
		local left, bottom, right, top = GameAt(kind)
		if not left or right <= left or top <= bottom then return nil end
		-- (On its art's box: its middle, not the frame's.)
		local dx, dy = ArtBox(kind)
		local x, y = (left + right) / 2 + dx * k, (bottom + top) / 2 + dy * k
		local width, height = L.Size(kind)
		Put(homes[kind], "CENTER", "BOTTOM", x - half, y)
		local e = ends[kind]
		e[1], e[2], e[3] = x - width * size / 2, y - height * size / 2, x + width * size / 2
	end
	local left, _, _, top = GameAt("party")   -- (with nobody in it the game's has no size: its corner is enough)
	if not left then return nil end
	Put(homes.party, "TOPLEFT", "BOTTOM", left - half, top)
	local _, pet = L.Size("pet")
	-- Your pet where the game's stands: hung under your frame as the game hangs it, its box where the game draws its
	-- art; its right end on yours. Moved in Edit Mode, it stands where you put it.
	local _, _, _, petIn, petTop = ArtBox("pet")
	local _, fb = GameAt("player")
	local top = fb + (PET.Y - petTop) * k
	local drop = ends.player[2] - top   -- (how far under your frame it hangs: your target's target as far)
	local right = ends.player[3]
	do
		local l, _, r, t = Saw("pet", LayoutRect(layout, "pet"))
		if l and r > l then right, top = r - petIn * k, t - petTop * k end
	end
	Put(homes.pet, "TOPRIGHT", "BOTTOM", right - half, top)
	Put(homes.focus, "TOPLEFT", "BOTTOM", ends.player[1] - half, ends.player[2] - 2 * P.SEAM - pet * size)
	-- Your target's target its mirror under your target's: its left end on your target's, as far under.
	Put(homes.targettarget, "TOPLEFT", "BOTTOM", ends.target[1] - half, ends.target[2] - drop)
	for kind, frame in pairs(SMALL) do
		if kind == "pet" then frame = nil end   -- (seated above, by its right end)
		local l, b, r, t
		if frame then l, b, r, t = LayoutRect(layout, kind) end
		-- (The layout read and silent on it: the game seats it by your frame or your target's, at its default place,
		-- as the homes above have it. Its own frame, hidden while ours stands in, is read only with no layout to go by:
		-- right after a setup it may not stand where it will yet.)
		if frame and not l and not layout then l, b, r, t = GameRect(frame()) end
		-- (Your target's target's own follows your target's: it says nothing of the layout, and hidden reads anywhere.)
		if kind == "focus" then Saw(kind, l, b, r, t) end
		-- (Your focus on its art's box, as your target's, at its own scale.)
		local dx, dy = 0, 0
		if kind == "focus" then
			dx, dy = ArtBox(kind)
			dx, dy = dx * k * L.Scale(kind), dy * k * L.Scale(kind)
		end
		-- (Your target's target hangs under your target's, above: the game's own is read only to know it's there.)
		if kind == "targettarget" then l = nil end
		if l and r > l and t > b then Put(homes[kind], "CENTER", "BOTTOM", (l + r) / 2 + dx - half, (b + t) / 2 + dy) end
	end
	homes.game = true
	homes.gameAt = Said()
	return homes
end

-- Where every frame is stood by something that planned the whole screen: ShyDock's layout by role
-- (Dock:UnitHomes), or the game's own places while the console isn't in use (GameHomes). nil in a classic
-- layout, or with no console: the plates stand on the housing, or at their own place.
-- (Working out every home asks this twice, the second time for the party's room: `standing` keeps the first answer
-- while P.Homes works.)
local standing = { on = false, homes = nil }
local function RoleHomes()
	-- (ShyDock builds its plan anew at every asking: while a handle is dragged, the one it began with serves.)
	if held and HUD.Sizing and HUD.Sizing() then return held.role end
	if standing.on and standing.homes ~= nil then return standing.homes or nil end
	local homes = Shy.Console.UnitHomes() or GameHomes()
	if standing.on then standing.homes = homes or false end
	return homes
end

-- The party's room: where it stands and as what. ShyDock's for the layout in use (Dock:PartyRoom); the game's party's
-- place while the console isn't in use (a column, GameHomes); else our own (OwnRoom). { shape, shapes, wide (UIParent
-- units, the room's width; nil: the cells keep their made width), home (nil: OwnRoom's, laid by the box's size) }.
-- (ShyDock plans anew at every asking: while a handle is dragged, the one it began with serves.)
local OWN = { edge = 30, wide = 165 }   -- our own column: in from the screen's left edge past the raid manager's tab, its width
local COLUMN, ROW = { "column" }, { "row" }
-- (One table, filled again at every asking: whoever keeps it copies it.)
local roomed = {}
local function Roomed(shape, shapes, wide, home)
	roomed.shape, roomed.shapes, roomed.wide, roomed.home = shape, shapes, wide, home
	return roomed
end
local function Room()
	if held and HUD.Sizing and HUD.Sizing() and held.room then return held.room end
	-- (A column or a grid you pick never stands in a row's room under your character: it would grow up into it.
	-- The console names a column's place for it; our own is the left edge's.)
	local pick = T.db.partyShape
	local upright = pick == "column" or pick == "grid"
	local room = Shy.Console.PartyRoom()
	if room and upright and room.column then room = room.column end
	if room then
		return Roomed(room.shape, room.shapes or (room.shape == "row" and ROW or COLUMN), room[3] - room[1], room.home)
	end
	local role = RoleHomes()
	if role then return Roomed("column", COLUMN, role.partyWidth, role.party) end
	-- (Our own: the healing grid a row over the plates' meeting, else a column at the left edge.)
	if ns.Grid() and not upright then return Roomed("row", ROW, nil, nil) end
	return Roomed("column", COLUMN, OWN.wide, nil)
end

-- The party's shape as it stands: the one you picked, else the room's.
local function Shape(room)
	local pick = T.db.partyShape
	if pick == "row" or pick == "column" or pick == "grid" then return pick end
	return room.shapes[1] or room.shape
end

-- How many seats the party has: four, and you where you have a cell (ns.YouIn).
function P.SeatCount()
	return 4 + (ns.YouIn() and 1 or 0)
end

-- A box's size in layout units, and each frame's offset in it (from its top left, y downward). The party stands as a
-- row, a column or a grid (L.SQUARE across, one more with five seats), filled from the top left. Cells keep their
-- made width but where they stand as their room has them: a column as wide as its room, a row's shared out along it.
-- Each cell's row of icons (ns.CellRise) is in the box, over the cell: in a column it stands between one cell and the
-- next.
-- The healing grid is as many cells as hold someone, each its own width, the box no wider (or taller) than they
-- are: it is centred on its home, so it stays in the middle whoever comes and goes. A seat nobody holds stands
-- on past the box's end, where its cell shows should someone join in a fight.
-- Cells the player sized (Own) are that size whatever the plan: the box is as wide and tall as they make it.
-- The party as Plan last laid it, for a step that only sizes its cells (Flow): its shape, who sits where, how many
-- hold someone, the seats there are, the cells it counts, how many across a grid, whether a row stands in its box's
-- middle, and the room over and between cells.
local laid = { seats = {} }
-- (What Plan hands Fit for the party, filled again at each plan: who is seated, and a spot a frame, kept.)
local planned = { seats = {}, spots = {}, at = {} }

-- Where seat `seat` stands in the party's box, from its top left, y downward.
local function SeatAt(seat, width, height)
	local shape, rise, gap = laid.shape, laid.rise, laid.gap
	if shape == "column" then return 0, rise + (seat - 1) * (rise + height + gap) end
	if shape == "grid" then
		local across = laid.across
		local col, row = (seat - 1) % across, math.floor((seat - 1) / across)
		return col * (width + gap), rise + row * (rise + height + gap)
	end
	-- (A row only some fill: whoever is in it stands in its middle, as all of them do. A seat nobody holds stands on
	-- past them, where its cell shows should someone join in a fight. With nobody in it, the row from its start.)
	local full = laid.total
	local shift = laid.middle and (full - math.min(full, laid.count)) * (width + gap) / 2 or 0
	return shift + (seat - 1) * (width + gap), rise
end

-- The party's box round cells that wide and tall.
local function Span(width, height)
	local shape, cells, rise, gap = laid.shape, laid.cells, laid.rise, laid.gap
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
	-- Each kind of cell as it is made; the row's and the column's as wide as their room where they stand as it has them.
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
	laid.cells = grid and math.max(1, count) or total
	laid.middle = shape == "row" and not grid and count > 0
	wipe(laid.seats)
	for seat, key in ipairs(seats) do
		laid.seats[seat] = key
		local spot = kept[key] or {}
		kept[key], spots[key] = spot, spot
		spot[1], spot[2] = SeatAt(seat, width, height)
	end
	if not spots[F.SELF] then   -- (without a seat it never shows)
		local spot = kept[F.SELF] or {}
		kept[F.SELF], spots[F.SELF] = spot, spot
		spot[1], spot[2] = 0, laid.rise
	end
	local w, h = Span(width, height)
	return w, h, spots
end

-- How many cells the party's box holds across and down, as last laid.
local function Cells()
	local cells = laid.cells or 4
	if laid.shape == "column" then return 1, cells end
	if laid.shape == "grid" then return math.min(laid.across, cells), math.ceil(cells / laid.across) end
	return cells, 1
end

-- What the party's box was last laid out by: the grid or the row, the test party or not, and who stands where. The
-- roster asks at every change, mostly to hear nothing changed: it is compared in place, nothing made.
local seated = { seats = {} }
local asked = {}   -- who stands where now, as last asked
local function Make()
	return ns.GridWanted() and true or false, ns.SampleWanted() and true or false
end
local function Seat()
	local grid, sample = Make()
	local _, count = F.Seats(grid, sample, seated.seats)
	seated.grid, seated.sample, seated.count = grid, sample, count
end
-- How it stands now against that: nil (the same), "seats" (only who sits where, or the test party came or went: the
-- party alone), "make" (the grid or the row).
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

-- How far the party's row stands over the plates' top edge: clear of what rises from it.
function P.Lift()
	return ns.Rise() * T.db.size + P.SEAM
end

-- Each box's default position: { boxPoint, screenPoint, x, y }. In ShyDock's layouts by role, where the role
-- stands each frame round your character; with the console not in use yet, where the game's frames stand.
local Homes   -- (below: where every frame stands before the two are levelled)

local function Copy(homes)
	local out = {}
	for k, v in pairs(homes) do out[k] = v end
	return out
end

-- Your frame and your target's side by side: the one whose bars stand lower in its box raised so the two frames' bars
-- meet on one line (raised, so neither comes nearer what stands under them), the same in every look (L.GameSink). The
-- game's own layouts stand them where Edit Mode has them.
-- (Each step's answer a table of its own, filled again at every asking, with its own place for what it moves: a
-- step reads the one before and never writes into it.)
local levelled, raised = {}, {}
local function Into(out, homes)
	wipe(out)
	for k, v in pairs(homes) do out[k] = v end
	return out
end
local function Level(homes)
	if homes.game then return homes end
	local k = T.db.size * L.LAYOUTS.main.height / L.GAME_ROWS.main.art
	local mine, its = L.GameSink("Player") * k, L.GameSink("Target") * k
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

-- Every box on whole screen pixels: its home moved to the nearest pixel corner by its size as it stands (Fit sizes it
-- to whole pixels at its scale). So its frames, their art and their borders fall on pixels in every layout. A frame
-- hung by its end from your frame's or your target's (within a pixel of it) keeps that end on theirs.
local ORDER = { "player", "target", "party", "pet", "targettarget", "focus" }
local ends = {}   -- (Whole's: where and where it stands now, in pairs, of each end of the boxes stood before)
local wholed, moved = {}, {}   -- (Whole's answer, and its place for each kind it moves)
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
			for i = 1, n, 2 do
				if math.abs(ends[i] - left) < 1 / per then dx = ends[i + 1] - left break end
				if math.abs(ends[i] - left - w) < 1 / per then dx = ends[i + 1] - left - w break end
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

-- Where the party's box stands: its room's home, else (our own room) a row on what rises over the plates' meeting, a
-- column at the screen's left edge with its middle at the screen's. Only a party laid (Plan) has a room.
local partyAt = {}   -- (our own room's home for it, filled again at every asking)
local function PartyHome(x, over)
	local room = Room()
	-- (Another room than the cells were laid for: P.Home lays them again, out of a fight.)
	if laid.roomed and (laid.roomShape ~= room.shape or laid.roomWide ~= room.wide) then laid.stale = true end
	if room.home then return room.home end
	if room.shape == "row" then return Put(partyAt, "BOTTOM", "BOTTOM", x, over) end
	local box = P.boxes.party
	local tall = box and box:GetHeight() * box:GetScale() or 0
	return Put(partyAt, "TOPLEFT", "BOTTOM", OWN.edge - UIParent:GetWidth() / 2, (UIParent:GetHeight() + tall) / 2)
end

-- (Homes' answers, filled again at every asking: by role, and our own with a place for each kind.)
local byRole = {}
local ours = { player = {}, target = {}, pet = {}, focus = {}, targettarget = {} }
function Homes()
	local role = RoleHomes()
	if role then
		-- (A row comes centred on its place, a column hung from it by the side your frames are on: cells narrower or
		-- wider than planned stay in the middle, or by your frames.)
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
	local across = half + L.Size("target") * size + seam   -- (your target's is a little narrower than yours)
	local _, small = L.Size("pet")
	small = small * size
	-- Beside the plates the small frames stand on their foot: your target's target down at your target's outer
	-- end, your pet its mirror at yours, your focus over your pet.
	local homes = ours
	Put(homes.player, "BOTTOMRIGHT", "BOTTOM", x - half, y)
	Put(homes.target, "BOTTOMLEFT", "BOTTOM", x + half, y)
	Put(homes.pet, "BOTTOMRIGHT", "BOTTOM", x - out, y)
	Put(homes.focus, "BOTTOMRIGHT", "BOTTOM", x - out, y + small + seam)
	Put(homes.targettarget, "BOTTOMLEFT", "BOTTOM", x + across, y)
	-- In its room: the console's, or our own (a row over where your plate and your target's meet, clear of what rises
	-- from them).
	homes.party = PartyHome(x, y + height + P.Lift())
	-- When what stands beside the bars rises over their top (the console's wings, the flanks' racks), the small frames
	-- go on its roof: beside the plates they'd stand on it.
	local roof = docked and Shy.Console.Roof()
	if roof and roof > y - seam + P.HAIR then
		-- Flush with the wing they stand on, not with the plate beside it.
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

-- Sizes a box and anchors its frames in it. Out of combat only. A party member's pet has its bar at the end of its
-- owner's health bar, hung from the cell: it goes where the cell goes.
-- Each is told only what is another than it was last told (`all`: everything again): the box its size (`fitW`,
-- `fitH`), a frame its scale (`fitS`), its size (`fitW`, `fitH`, as Flow keeps them too) and its anchor (`fitTo`,
-- `fitX`, `fitY`). A frame drawn at another size or scale owes a redraw (`owed`: Owed draws it). -> whether anything
-- was told.
local housed = false   -- the frames stand in their boxes (House)
local SLACK = 0.01     -- a box read back this near the size it was given has it (the game keeps sizes less exactly)
local function Fit(def, all)
	local box, size = P.boxes[def.kind], T.db.size
	local width, height, spots = Plan(def)
	-- (A kind the game draws smaller, standing in for its frame: its box and its frame at that scale. L.Scale)
	local small = def.party and 1 or L.Scale(def.kind)
	-- (On whole screen pixels at the box's scale, and a lone frame as large as its box: Whole stands it on them too.)
	local s, per = box:GetScale(), UI.Per(UIParent)
	local w, h = Boxed(width, height, size * small, s, per)
	local told = all and true or false
	if told or box.fitW ~= w or box.fitH ~= h or math.abs(box:GetWidth() - w) > SLACK or math.abs(box:GetHeight() - h) > SLACK then
		box.fitW, box.fitH = w, h
		box:SetSize(w, h)
		told = true
	end
	box.fitScale = s
	local scale = size * small * s
	-- (In its box a frame wears the box's scale already.)
	local wears = housed and size * small or scale
	local pad = def.party and L.Of("party").pad
	for _, key in ipairs(def.keys) do
		local frame = F.byKey[key]
		local button, spot = frame.button, spots[key]
		if all or frame.fitS ~= wears then
			frame.fitS, told = wears, true
			button:SetScale(wears)
		end
		local bw, bh
		if def.party then bw, bh = L.Size(frame.kind) else bw, bh = w * s / scale, h * s / scale end
		if all or frame.fitW ~= bw or frame.fitH ~= bh or frame.fitE ~= scale then
			frame.fitW, frame.fitH, frame.fitE, frame.owed, told = bw, bh, scale, true, true
			button:SetSize(bw, bh)
		end
		-- Offsets are in the button's own scale, so in layout units.
		local owner = not spot and F.byKey["party" .. frame.index]
		local to, x, y = box, spot and spot[1], spot and spot[2]
		if owner then
			owner.pet = frame
			to, x, y = owner.button, -pad.side, -pad.top
		end
		if all or frame.fitTo ~= to or frame.fitX ~= x or frame.fitY ~= y then
			frame.fitTo, frame.fitX, frame.fitY, told = to, x, y, true
			button:ClearAllPoints()
			if owner then button:SetPoint("TOPRIGHT", to, "TOPRIGHT", x, y) else button:SetPoint("TOPLEFT", box, "TOPLEFT", x, -y) end
		end
		F.Watch(frame)
	end
	if told then
		HUD.Update(box)
		-- (The frames drawn at another scale: their heads framed again for it.)
		if ns.Portrait then ns.Portrait.Refocus() end
	end
	return told
end

-- The frames Fit sized or scaled anew, drawn again: laid whole now where they are in sight, else as each comes.
local function Owed()
	for _, frame in ipairs(F.list) do
		if frame.owed then
			frame.owed = nil
			F.Draw(frame)
		end
	end
end

-- The party's frames drawn for who they hold: laid whole where Fit sized them anew (or `whole`), else only filled
-- (F.Fill): who sits where changes nothing of a plate's own.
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

-- The frames into their boxes as the screen is arranged, and out again as it no longer is: fitted for where they
-- stand, at the size they had, in play's own layer whatever their box wore. Out of combat only (a fight closes Edit
-- Mode before it locks anything). `on`: in or out, whatever Edit Mode says.
local function House(on)
	if on == nil then on = HUD.IsUnlocked() and true or false end
	if housed == on then return end
	housed = on
	for _, def in ipairs(BOXES) do
		local box = P.boxes[def.kind]
		for _, key in ipairs(def.keys) do F.House(F.byKey[key], on and box or UIParent) end
		Fit(def)
	end
end

-- Every frame out of its box, whatever Edit Mode says: a fight is beginning (ShyFrames.lua). Out of combat only.
function P.Out()
	if housed then House(false) end
end

-- In or out as Edit Mode says: a fight is over (ShyFrames.lua). One that took them out with Edit Mode still open
-- puts them back in their boxes, so closing it later fits them to play again.
function P.House()
	House()
end

-- Standing in for the game's frames, the game's Edit Mode places them: when its layout puts its frames somewhere new
-- (Modern or Classic picked, one moved in Edit Mode, or the first time they stand in), a place kept for one in ours
-- gives way. One you place yourself after stays, until the game's layout moves its frames again. (Kept with the places,
-- in the profile: `gameAt`, where the game's layout had them.)
local function GiveWay(homes)
	local at = homes.game and homes.gameAt
	if not at or T.db.gameAt == at then return end
	local was = T.db.gameAt
	T.db.gameAt = at
	-- (Kept before by where ours stood, not by the game's places: nothing of the game's moved, so nothing gives way.)
	if type(was) == "string" and was:sub(1, #P.GAME_AT) ~= P.GAME_AT then return end
	for _, box in pairs(P.boxes) do
		if HUD.IsPlaced(box) then HUD.Forget(box) end
	end
end

-- How the boxes were last stood (P.Home): `kind`, "game" (the game's own places) or "planned" (the console's, or
-- our own).
local stood = {}

-- A box given its home, told only when it is another than the one it was given here and still has: the cockpit says
-- it moved at every row that opens or shuts in a fight, and mostly nothing of ours moves with it.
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
	-- (The box keeps the home it is given: a copy of its own, as the homes are filled again at every asking.)
	HUD.SetHome(box, at and { at[1], at[2], at[3], at[4] }, fit)
	was.at = box.defaultPoint
end

-- Frames whose home is on the bars follow them wherever you carry them. So the bars never dock to one of those frames:
-- each would move the other.
local function Follows()
	local on = not RoleHomes() and Shy.Console.Housing() ~= nil
	local bars = on and HUD.Docks and HUD.Docks.Piece("bar1") or nil
	for kind, box in pairs(P.boxes) do HUD.GoesWith(box, kind ~= "party" and bars or nil) end
end

-- Each box at its home; standing in for the game's frames, at their size (the party keeps its own). A frame sized or
-- scaled anew is drawn again (Owed), unless `later`: the caller draws.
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
	-- (A box given another scale is fitted to whole pixels at it, its SetScale hook's or here, and stood again by its
	-- new size: its home was put on whole pixels by the size it had.)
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
end

-- The cockpit came, went or moved (it says so at every row that opens or shuts in a fight). The game's own places go
-- by nothing of it; else every frame stands where the console plans it round the cockpit (the party's row on it, as a
-- fight shows it), laid again where its room is another (P.Home).
local function Moved()
	local active = Shy.Console.Active()
	if stood.kind == "game" and not active then return end
	if held and HUD.Sizing and HUD.Sizing() then return end
	P.Home()
end

-- A frame switched on or off, wherever that was done: its piece is told, so Edit Mode has it up or down.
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

-- The party laid whole, and nothing else: its box fitted to its cells, its plates drawn again, and whoever fits
-- something to its cells told ("SHY_FRAMES_FIT" says whose: "party"). The rest of the screen hears that the frames
-- changed, as after any setting. Out of combat only.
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

-- Who sits where in the party changed, and nothing else: its box fitted to them, its plates drawn for who they hold
-- (laid whole only where a cell is another size), and whoever fits something to its cells told. The rest of the
-- frames stand as they were. Out of combat only.
-- (The test party taken up or put away is only that: an empty seat holds a sample member or nobody.)
local drawnBy = {}   -- the grid and the test party as the party's frames were last laid (Lay)
local function Shuffle()
	drawnBy.sample = ns.TakeSample() and true or false
	Seat()
	-- (Whether the box shows goes by who is in the group: asked again even where nothing of it moved.)
	if not Fit(PARTY) then HUD.Update(P.boxes.party) end
	P.Home(true)
	DrawParty()
	Owed()
	Shy:Fire("SHY_FRAMES_FIT", "party")
end

-- Every frame laid out as the settings and the console have it. Each box and frame is told only what is another
-- (Fit), and only a frame sized or scaled anew is drawn again: a console or a group that changes nothing of the frames
-- sets nothing. The party's frames are laid again whole when the grid or the row is taken up, and drawn for who they
-- hold when the test party comes or goes.
-- `all`: everything told and drawn again (a setting changed); `alone`: the raid's cells not drawn with them. Out of
-- combat only.
local function Lay(all, alone)
	-- Your frame's height and your target's, with the buttons that carry them: never one without the other.
	L.MainHeight(T.db.height)
	-- The party's cells take the grid's make or the row's here, with the frames that carry them: never one
	-- without the other.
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
	-- The cells may be wider or narrower: ShyBuffs fits its rows to them.
	Shy:Fire("SHY_FRAMES_FIT")
end

-- -> whether it was laid now (out of a fight), its frames drawn with it. `alone`: laid now, the raid's cells are the
-- caller's to draw (after a fight they are drawn with the frames).
function P.Apply(alone)
	Switched()
	local now = not InCombatLockdown()
	return ns.AfterCombat("place", function() Lay(true, alone and now) end)
end

-- Laid again where something is another (Lay): after the fight, in one.
local function Relaid()
	ns.AfterCombat("place-lay", Lay)
end

-- Someone came or went, a role was given, you became the healer, or the test party was asked for: the party's box
-- is laid out again if who stands where changed (after the fight, in one). Only who sits where: the party alone.
function P.Reseat()
	local change = Reseated()
	if change == "seats" then
		ns.AfterCombat("place-seats", Shuffle)
	elseif change then
		Relaid()
	end
end

-- The party's cells, sized by the player

-- A cell's width and height within what its kind allows, in whole layout units.
local function Within(width, height)
	local least, most = L.CELL_LEAST[L.UNITS.party.layout], L.CELL_MOST
	return math.floor(math.max(least[1], math.min(most[1], width)) + 0.5), math.floor(math.max(least[2], math.min(most[2], height)) + 0.5)
end

-- The party's cells are that wide and tall from now on, kept for their kind; the party is laid again by them (after
-- the fight, in one).
function P.SetCell(width, height)
	width, height = Within(width, height)
	local kept = HUD.Act.Keep(P.boxes.party)
	kept.w, kept.h, kept.cell = width, height, L.UNITS.party.layout
	ns.AfterCombat("party-cell", Relay)
end

-- The party's cells that wide and tall and nothing else another: the box round them, each cell at its seat, each
-- plate told its frame's new size (Plate:Flow). Who sits where, the shape and the room over a cell are as Plan left
-- them (`laid`). A cell and its place are told only when they are others. Out of combat only.
local function Flow(s, width, height)
	L.Cell(width, height)
	local box = P.boxes.party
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
		-- (A plate still to be built is laid as it is.)
		local plate = F.Built(frame)
		if plate then plate:Flow() end
		-- (Its pet's bar, as tall as its health bar now.)
		local pet = plate and plate.trim and frame.pet   -- (while it has one: Plate:PetTrim)
		if pet and pet.fitH ~= sliver.height then
			pet.fitH = sliver.height
			pet.button:SetHeight(sliver.height)
		end
	end
end

-- A handle of the party's box dragged (Shy.HUD.Grip's shape): the box so much wider and taller than it was when
-- pressed, shared out among the cells across it and down it. The cells follow the mouse, a whole unit at a time:
-- a step sizes them and the box round them and nothing more (Flow). As the handle is let go the size is kept and
-- the party laid whole, once. No drag begins in a fight, and a fight ends one.
local function Reshape(wider, taller, phase, point)
	local box = P.boxes.party
	if phase == "start" then
		held = nil
		if InCombatLockdown() then return end
		local width, height = L.Size("party")
		local across, down = Cells()
		-- (Read once: a step asks nothing of the game.)
		held = { w = width, h = height, across = across, down = down, hold = HUD.Hold(box, point), placed = HUD.IsPlaced(box),
			role = RoleHomes(), room = Copy(Room()), size = T.db.size, scale = box:GetScale(), per = UI.Per(UIParent) }
		held.w0, held.h0 = Within(width, height)   -- in whole units, as a drag that came to nothing would leave them
	end
	local s = held
	if not s then return end
	local width, height = Within(s.w + (wider or 0) / s.size / s.across, s.h + (taller or 0) / s.size / s.down)
	local free = not InCombatLockdown()
	if free and (s.width ~= width or s.height ~= height) and (s.width or width ~= s.w0 or height ~= s.h0) then
		s.width, s.height = width, height   -- (the panel's Width and Height read them as the handle goes)
		Flow(s, width, height)
		s.hold()
	end
	if phase ~= "stop" then return end
	held = nil
	if not (free and s.width) then return end   -- (it never moved, or a fight took it: the cells stay as planned)
	-- (A drag that came back to where it began keeps nothing: the cells are as planned again, to the fraction.)
	if width ~= s.w0 or height ~= s.h0 then
		local kept = HUD.Act.Keep(box)
		kept.w, kept.h, kept.cell = width, height, L.UNITS.party.layout
	end
	Relay()
	-- A box the player placed keeps the edges the handle never moved; one at its home stands there at its new size.
	if s.placed then s.hold(true) else HUD.Apply(box) end
end

-- The box's own controls on the layout editor's panel: its cells' width and height, each taken as its knob is let
-- go (the frames are fitted again by them, and the panel stands beside them).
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

-- The stance bar is placed by Edit Mode; an older console layout may leave it under a plate.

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
		-- (A box keeps the home it is given: a copy of its own.)
		local at = homes[def.kind]
		at = at and { at[1], at[2], at[3], at[4] }
		local box = HUD.Create({
			id = def.id, title = def.title, secure = true, group = def.group,
			-- (A click on a frame is a target taken: it rises only when carried.)
			layer = { raiseOnPress = false },
			width = width * T.db.size, height = height * T.db.size,
			point = at,
			shown = function() return T.db.units[def.kind] end,
			-- (Its own setting, under Frames: switched off, it isn't a piece of the screen.)
			switch = {
				get = function() return T.db.units[def.kind] == true end,
				set = function(on) Shy.Settings.Change("Frames", "units." .. def.kind, on and true or false) end,
			},
			-- (Nobody stands in it just now: no target, no pet, no party.)
			empty = def.empty,
			-- The test party stands while the screen is being arranged.
			sample = def.party and function() P.Reseat() end or nil,
			-- The party's box is held by every corner and side while the screen is being arranged, and only then:
			-- in play its cells are clicked right to their edges. A drag makes the cells wider or taller.
			grip = def.party and {
				shape = Reshape, corners = "slim",
				points = function() return not HUD.IsUnlocked() and NO_HANDLES or nil end,
				tip = "Drag to make the party's frames wider or taller.",
			} or nil,
			-- When the party shows (Shy.Visible): its cells are faded, and hidden outright while all the way gone.
			-- Never asked in a fight.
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
		-- (Standing in for the game's frames: at their size, where its Edit Mode places them.)
		if homes.fit and not def.party then HUD.SetHome(box, at, homes.fit) end
		if def.party then
			-- The party keeps watch while the HUD is faded.
			local immersion = Shy.Immersion
			if immersion and immersion.Watch then immersion.Watch("group", box) end
			box.panel = Panel
		end
		-- Layout mode resizes a box by its scale: the frames follow.
		hooksecurefunc(box, "SetScale", function()
			ns.AfterCombat("fit-" .. def.kind, function() Fit(def) end)
		end)
	end
	GiveWay(homes)
	-- The console moved or changed width: the party's cells are cut to the plates' span. Only what that changed is
	-- told, and only a frame sized anew drawn again (Lay): the console says so at every change of its own.
	Shy:On("SHY_CONSOLE", Relaid)
	-- Another look: the frames stand again (P.Home). Another color in the same look moves nothing of ours, unless the
	-- console planned your frames anew with it (ShyDock hands back the same homes while its plan stands).
	local looked = {}
	Shy:On("SHY_THEME", function()
		local theme = Shy.Theme
		local look, stamp = theme.Look(), theme.LookStamp and theme.LookStamp() or false
		local homes = Shy.Console.UnitHomes() or false
		local same = looked.look == look and looked.stamp == stamp and looked.homes == homes
		looked.look, looked.stamp, looked.homes = look, stamp, homes
		if not same then ns.AfterCombat("home", P.Home) end
	end)
	-- In a layout by role your frames stand clear of the cooldown manager: it grew or shrank, they follow.
	-- (The cooldown manager came, went or changed size: your frames by role stand round it, and the party's row over
	-- the plates of a classic layout stands clear of it. Either way, laid again.)
	Shy:On("SHY_COCKPIT", function()
		ns.AfterCombat("moved", Moved)
	end)
	-- A part turned off or on (ShyBuffs: its icons over the plates): laid out again.
	Shy:On("SHY_SLEPT", function(a) if a ~= T and not T.asleep then P.Apply() end end)
	Shy:On("SHY_JOINED", function() if not T.asleep then P.Apply() end end)
	local events = CreateFrame("Frame")
	events:RegisterEvent("UI_SCALE_CHANGED")
	events:RegisterEvent("DISPLAY_SIZE_CHANGED")
	events:SetScript("OnEvent", Shy.Clocked("frames: the screen's size", function() P.Home() end))
	-- Another Edit Mode layout came into use, or the one in use was changed: the game's frames may stand elsewhere,
	-- and the console may be in use now or no longer. Next frame, once the game has laid its frames out.
	local layouts = CreateFrame("Frame")
	layouts:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	local again = Shy.Clocked("frames: another layout", P.Apply)
	layouts:SetScript("OnEvent", Shy.Clocked("frames: another layout", function() C_Timer.After(0, again) end))
	-- Who stands where in the party's box, and whether it is the healing grid.
	local roster = CreateFrame("Frame")
	roster:RegisterEvent("GROUP_ROSTER_UPDATE")
	roster:RegisterEvent("PLAYER_ROLES_ASSIGNED")
	roster:SetScript("OnEvent", Shy.Clocked("frames: who is in your group", P.Reseat))
	Shy:On("SHY_ROLE", P.Reseat)
	-- ShyBuffs' row on your focus came or went: whoever planned the screen keeps room over it, or takes it back.
	local focusRow = false
	Shy:On("SHY_BUFFS_ROWS", function()
		local buffs = Shy.addons.Buffs
		local on = buffs and buffs.FocusRow and buffs:FocusRow() or false
		if on == focusRow then return end
		focusRow = on
		ns.AfterCombat("home", P.Home)
	end)
	-- The screen is being arranged, or no longer: the test party comes and goes with it, and the party's handles.
	Shy:On("SHY_HUD_LAYOUT", function()
		ns.AfterCombat("house", House)
		P.Reseat()
		local grip = HUD.Grip and HUD.Grip(P.boxes.party)
		if grip then grip:Follow() end
	end)
	-- Edit Mode is closing: the frames leave their boxes while those still stand, before anything is put away.
	Shy:On("SHY_HUD_CLOSING", function() ns.AfterCombat("house", House) end)
	-- The party's box placed again (a reset of its size, another Edit Mode layout, a setup that forgets sizes): its
	-- cells as they are kept for it now.
	hooksecurefunc(HUD, "Apply", function(box)
		if box ~= P.boxes.party or held then return end
		local w, h = Own()
		if w ~= wornW or h ~= wornH then Relaid() end
	end)
end
