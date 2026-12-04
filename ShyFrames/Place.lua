-- Frame positions: one Shy.HUD box per frame (the party and its pets share one).
-- The HUD hides a secure box in combat, so each button is parented to UIParent and only anchored to its box.
-- Default positions: on ShyDock's housing while its console is in use; where the game's own frames stand while it
-- isn't yet (GameHomes); without ShyDock, fixed offsets scaled by screen height.
-- On the housing the party is a row of four cells over the player's plate and the target's, exactly as wide as the two.
--
-- The party's box is sized by its cells' width and height, not by a scale alone: in layout mode every corner and
-- side of it makes the cells wider or taller, and its panel there has a Width and a Height (by scale
-- alone, a tank's column could only be made narrower by making everything on it smaller). The size is kept with the box's place (its entry, as `w` and `h` in layout units, with `cell`
-- the kind it was given to: the row's and column's "squad", or the healing grid's, which are made differently),
-- so "Reset size", another Edit Mode layout and a setup that forgets sizes all give the planned cells back.

local ADDON, ns = ...
local T, L, F = ns.T, ns.Layout, ns.Frames
local HUD = Shy.HUD

local P = {}
ns.Place = P

local BASE_HEIGHT = 1200      -- the screen height the offsets below were measured on
local MEET_X, MEET_Y = 29, 160.6    -- where player and target meet: right of center, above the bottom
P.SEAM = 4                    -- between two party cells, and from their row to what rises under it
P.HAIR = 0.5                  -- less than this apart is rounding, not one thing standing over another

local BOXES = {
	{ id = "shyframes-player", title = "Player frame", kind = "player", keys = { "player" } },
	{ id = "shyframes-target", title = "Target frame", kind = "target", keys = { "target" } },
	{ id = "shyframes-targettarget", title = "Target's target", kind = "targettarget", keys = { "targettarget" } },
	{ id = "shyframes-pet", title = "Pet frame", kind = "pet", keys = { "pet" } },
	{ id = "shyframes-focus", title = "Focus frame", kind = "focus", keys = { "focus" } },
	{ id = "shyframes-party", title = "Party frames", kind = "party", party = true,
		keys = { "party1", "party2", "party3", "party4", "partypet1", "partypet2", "partypet3", "partypet4", F.SELF } },
}
P.boxes = {}   -- by kind: the HUD box
local PARTY = BOXES[#BOXES]
local NO_HANDLES = {}   -- the handles the party's box offers out of layout mode

-- The party's cells as the player made them: { width, height } in layout units, or nil while they are as planned.
local asked   -- the size a handle in the hand asks for meanwhile
local held    -- that handle's drag: the cells as it began, how many share it, the role's plan as it stood (Reshape)
local worn    -- the one the box was last laid out with ("width height"), or false
local function Kept()
	local hud = Shy.core and Shy.core.db and Shy.core.db.hud
	return hud and hud[PARTY.id]
end
local function Own()
	if asked then return asked end
	local kept = Kept()
	if kept and kept.w and kept.h and kept.cell == L.UNITS.party.layout then return { kept.w, kept.h } end
	return nil
end

-- Where the player's and target's plates meet, from the screen's bottom center; half the gap between them;
-- the console's seam (0 without one); and the console, when there is one.
local function Meet()
	local size = T.db.size
	local width = L.Size("player") * size
	local k = UIParent:GetHeight() / BASE_HEIGHT
	local dock = Shy.addons.Dock
	local left, bottom, dockWidth, dockHeight
	if dock and dock.HousingRect then left, bottom, dockWidth, dockHeight = dock:HousingRect() end
	if not left then return MEET_X * k, MEET_Y * k, 0, 0, nil end
	-- On the console every piece keeps its seam from the next: the plates from the bars under them,
	-- from each other (as far as the housing's width allows) and from the small frames.
	local seam = dock.Seam and dock:Seam() or 0
	local half = math.max(0, math.min(seam, dockWidth - 2 * width)) / 2
	return left + dockWidth / 2 - UIParent:GetWidth() / 2, bottom + dockHeight + seam, half, seam, dock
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
	local left, bottom, width, height = frame:GetScaledRect()
	if ns.Units.Secret(left, bottom, width, height) then return nil end
	local drawn = left and bottom and width and height
	-- (Drawn and with a size: as it is drawn. A frame with none, not drawn or empty, where its anchors put it; an empty
	-- one the anchors can't place keeps its corner, as the game's party frame with nobody in it.)
	if not drawn or (width <= 0 and height <= 0) then
		local l, b, w, h = Anchored(frame, 0)
		if l and (w > 0 or h > 0 or not drawn) then return l, b, l + w, b + h end
		if not drawn then return nil end
	end
	local originX, originY = UIParent:GetScaledRect()
	local scale = UIParent:GetEffectiveScale()
	return (left - originX) / scale, (bottom - originY) / scale, (left + width - originX) / scale, (bottom + height - originY) / scale
end

-- The game's Edit Mode layout in use (Modern, Classic or one of the player's), as the game keeps it: its systems, each
-- with its anchor and settings. nil where it can't be read.
local function GameLayout()
	if not (C_EditMode and C_EditMode.GetLayouts and EditModePresetLayoutManager and Enum.EditModeSystem) then return nil end
	local info = C_EditMode.GetLayouts()
	local presets = EditModePresetLayoutManager:GetCopyOfPresetLayouts()
	if not (info and info.activeLayout and presets) then return nil end
	local active = info.activeLayout
	if active <= #presets then return presets[active] end
	return info.layouts and info.layouts[active - #presets]
end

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
-- target's target under your target's, each at its outer end, your focus under your pet. nil with the console in
-- use, without ShyDock, or while the game's frames can't be read.
local GAME = { player = "PlayerFrame", target = "TargetFrame", party = "PartyFrame" }
-- (The small ones by their frames: your target's target is your target frame's own.)
local SMALL = {
	pet = function() return PetFrame end,
	focus = function() return FocusFrame end,
	targettarget = function() return TargetFrame and TargetFrame.totFrame end,
}

-- FIT: how far from the game's own width your frame may be sized to stand in for it.
local FIT = { least = 0.6, most = 1.6 }
-- The game's pet in its default place: the first frame in the column hung under your frame (PlayerFrame.xml's bottom
-- container: its top 25 over your frame's foot, its middle X right of your frame's), centered in it with its own
-- left padding PAD, which the game's layout halves (LayoutFrame.lua's centered child); 120 wide, on your frame's 232.
-- Its art ends 1 short of its right edge and starts 5 under its top (its portrait at 5, -5; its bars to 119). In your
-- frame's scale.
local PET = { X = 30, PAD = 15, Y = 25, W = 120, PLAYER = 232, RIGHT = 1, TOP = 5 }
-- The game's player frame's art inside its 232 by 100: the portrait's left at 24 to the bars' end at 211 (187 across),
-- the portrait's 60 from 19 down. Its middle stands that far off the frame's: right on yours, left on your target's
-- (its art mirrored), and up on both.
local ART = { SPAN = 187, DX = 1.5, DY = 1 }
-- Your target's target as the game hangs it (TargetofTargetFrameTemplate): its frame's top right 12 right of and 10 up
-- from your target frame's foot right; your target's art ends 24 short of its frame's right and 21 over its foot (its
-- art 187 by 60 from 21, 19 in a 232 by 100 frame); its own art starts 5 under its frame's top and runs to its right.
local TOT = { X = 12, Y = 10, RIGHT = 24, FOOT = 21, TOP = 5 }

-- A region's right end, in UIParent's units; nil while it isn't laid out.
local function RightOf(region)
	local right = region and region:GetRight()
	if not right then return nil end
	return right * region:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

-- How far past `from`'s right end (UIParent's units) a frame's bars end: the farthest of its bars shown. nil while
-- they can't be told.
local function BarsPast(kind, from)
	local frame = ns.Frames and ns.Frames.byKey[kind]
	local bars = frame and frame.plate and frame.plate.bars
	if not (bars and from) then return nil end
	local most
	for _, bar in pairs(bars) do
		local right = bar:IsShown() and RightOf(bar)
		if right and (not most or right > most) then most = right end
	end
	return most and most - from
end

local function GameHomes()
	local dock = Shy.addons.Dock
	if dock and dock.ConsoleActive and dock:ConsoleActive() then return nil end
	local half = UIParent:GetWidth() / 2
	-- (Each frame where the game's layout puts it, read from the layout itself: the game doesn't draw its frames while
	-- ours stand in for them. Where the layout can't be read, where the game's frame stands.)
	local layout = GameLayout()
	local function Rect(kind)
		local l, b, r, t = LayoutRect(layout, kind)
		if l then return l, b, r, t end
		return GameRect(GAME[kind])
	end
	-- (As wide as the game's player frame, so yours takes its place at its size: `fit`, the boxes' given scale.)
	local pl, _, pr = Rect("player")
	if not pl or pr <= pl then return nil end
	-- (Cut to the game's art, L.Cut: as wide as its portrait and bars reach; else as wide as its whole frame.)
	local k = (pr - pl) / PET.PLAYER
	local across = L.cut and ART.SPAN * k or (pr - pl)
	local fit = math.max(FIT.least, math.min(FIT.most, across / (L.Size("player") * T.db.size)))
	local size = T.db.size * fit
	local homes = { partyShape = "column", partyWidth = L.CELL.squad[1] * T.db.size, fit = fit }
	local ends = {}   -- by kind: the plate's left, bottom and right as it stands there
	for _, kind in ipairs({ "player", "target" }) do
		local left, bottom, right, top = Rect(kind)
		if not left or right <= left or top <= bottom then return nil end
		local x, y = (left + right) / 2, (bottom + top) / 2
		-- (Cut to the art: on the art's middle, not the frame's.)
		if L.cut then x, y = x + (kind == "target" and -ART.DX or ART.DX) * k, y + ART.DY * k end
		local width, height = L.Size(kind)
		homes[kind] = { "CENTER", "BOTTOM", (x - half) / fit, y / fit }
		ends[kind] = { x - width * size / 2, y - height * size / 2, x + width * size / 2 }
	end
	local left, _, _, top = Rect("party")   -- (with nobody in it the game's has no size: its corner is enough)
	if not left then return nil end
	homes.party = { "TOPLEFT", "BOTTOM", left - half, top }
	local _, pet = L.Size("pet")
	-- (A box's offsets are in its own scale: the fitted ones divided by it.)
	-- Your pet where the game's stands: its own place once moved in Edit Mode, else hung under your frame as the game
	-- hangs it. Ours stands by its right end there, so it runs left from where the game's ends, under your frame.
	local petRight, petTop
	do
		local l, _, r, t = LayoutRect(layout, "pet")
		if l and r > l then
			petRight, petTop = r, t
		else
			local fl, fb, fr = Rect("player")
			petRight, petTop = (fl + fr) / 2 + (PET.X + PET.PAD / 2 + PET.W / 2) * k, fb + PET.Y * k
		end
		-- (Cut to the art: its top where its art starts, and its right end your frame's, so the two frames' bars end
		-- at one line, as the game's do. Moved in Edit Mode, its right end stays where you put it.)
		-- (In the game's own frame art your pet stands where the game hangs its own: its art ends PET.RIGHT short of
		-- its frame's edge.)
		local frame = ns.Frames and ns.Frames.byKey.pet
		local gameArt = frame and frame.plate and frame.plate:Worn("border") == "game"
		if L.cut and gameArt then
			petRight, petTop = petRight - PET.RIGHT * k, petTop - PET.TOP * k
		elseif L.cut then
			petTop = petTop - PET.TOP * k
			if not l then
				petRight = ends.player[3]
				-- (Each frame's bars stand in from its end by its own measures: read where yours end past your box's
				-- middle and where your pet's end past its box's end, so the two end on one pixel.)
				local mine, its = P.boxes.player, P.boxes.pet
				local mineRight = mine and RightOf(mine)
				local middle = mineRight and (mineRight - mine:GetWidth() * mine:GetEffectiveScale() / UIParent:GetEffectiveScale() / 2)
				local yours = BarsPast("player", middle)
				local pets = BarsPast("pet", RightOf(its))
				if yours and pets then
					local x = (ends.player[1] + ends.player[3]) / 2
					petRight = x + yours - pets
				end
			end
		end
	end
	homes.pet = { "TOPRIGHT", "BOTTOM", (petRight - half) / fit, petTop / fit }
	homes.focus = { "TOPLEFT", "BOTTOM", (ends.player[1] - half) / fit, (ends.player[2] - 2 * P.SEAM - pet * size) / fit }
	homes.targettarget = { "TOPRIGHT", "BOTTOM", (ends.target[3] - half) / fit, (ends.target[2] - P.SEAM) / fit }
	if L.cut then
		local right = ends.target[3] + (TOT.RIGHT + TOT.X) * k
		local top = ends.target[2] - (TOT.FOOT - TOT.Y + TOT.TOP) * k
		homes.targettarget = { "TOPRIGHT", "BOTTOM", (right - half) / fit, top / fit }
	end
	for kind, frame in pairs(SMALL) do
		if kind == "pet" then frame = nil end   -- (seated above, by its right end)
		local l, b, r, t
		if frame then l, b, r, t = LayoutRect(layout, kind) end
		-- (The layout read and silent on it: the game seats it by your frame or your target's, at its default place,
		-- as the homes above have it. Its own frame, hidden while ours stands in, is read only with no layout to go by:
		-- right after a setup it may not stand where it will yet.)
		if frame and not l and not layout then l, b, r, t = GameRect(frame()) end
		-- (Your focus cut to the game's art: on its art's middle, as your target's, at its own scale.)
		local dx, dy = 0, 0
		if L.cut and kind == "focus" then dx, dy = -ART.DX * k * L.Scale(kind), ART.DY * k * L.Scale(kind) end
		-- (Your target's target hangs off your target's, above: the game's own is read only to know it's there.)
		if L.cut and kind == "targettarget" then l = nil end
		if l and r > l and t > b then homes[kind] = { "CENTER", "BOTTOM", ((l + r) / 2 + dx - half) / fit, ((b + t) / 2 + dy) / fit } end
	end
	homes.game = true
	return homes
end

-- Where every frame is stood by something that planned the whole screen: ShyDock's layout by role
-- (Dock:UnitHomes), or the game's own places while the console isn't in use (GameHomes). nil in a classic
-- layout, or with no console: the plates stand on the housing, or at their own place.
local function RoleHomes()
	-- (ShyDock builds its plan anew at every asking: while a handle is dragged, the one it began with serves.)
	if held and HUD.Sizing and HUD.Sizing() then return held.role end
	local dock = Shy.addons.Dock
	return dock and dock.UnitHomes and dock:UnitHomes() or GameHomes()
end

-- A box's size in layout units, and each frame's offset in it (from its top left, y downward). The party is a row
-- of four as wide as the player's plate, the target's and what lies between them; a layout by role may ask for it
-- as a row or a column as wide as its group (`partyShape`, `partyWidth`). Each cell's row of icons (ns.CellRise)
-- is in the box, over the cell: in a column it stands between one cell and the next.
-- The healing grid is as many cells as hold someone, each its own width, the box no wider (or taller) than they
-- are: it is centred on its home, so it stays in the middle whoever comes and goes. A seat nobody holds stands
-- on past the box's end, where its cell shows should someone join in a fight.
-- Cells the player sized (Own) are that size whatever the plan: the box is as wide and tall as they make it.
local function Plan(def)
	local width, height = L.Size(def.kind)
	if not def.party then return width, height, { [def.keys[1]] = { 0, 0 } } end
	local size = T.db.size
	local gap = P.SEAM / size
	local role = RoleHomes()
	local column = role and role.partyShape == "column"
	local grid = ns.Grid()
	-- Each kind of cell as it is made; the row's and the column's as wide as their place.
	for name, made in pairs(L.CELL) do
		local layout = L.LAYOUTS[name]
		layout.width, layout.height = made[1], made[2]
	end
	local span
	if role then
		span = role.partyWidth / size
		if column then L.LAYOUTS.squad.width = span else L.FitSquad(span, gap) end
	else
		local _, _, half = Meet()
		span = 2 * L.Size("player") + 2 * half / size
		L.FitSquad(span, gap)
	end
	local own = Own()
	L.Cell(own and own[1], own and own[2])
	worn = own and (own[1] .. " " .. own[2]) or false
	width, height = L.Size("party")
	local rise = ns.CellRise()
	local cell, sliver = L.Of("party"), L.LAYOUTS.sliver
	local spots = {}
	local seats, count = F.Seats()
	for seat, key in ipairs(seats) do
		local x, y = (seat - 1) * (width + gap), rise
		if column then x, y = 0, rise + (seat - 1) * (rise + height + gap) end
		spots[key] = { x, y }
		local member = key:match("^party(%d)$")
		if member then spots["partypet" .. member] = { x + width - cell.pad.side - sliver.width, y + cell.pad.top } end
	end
	spots[F.SELF] = spots[F.SELF] or { 0, rise }   -- out of the grid it never shows
	local cells = grid and math.max(1, count) or 4
	if column then return width, cells * (rise + height) + (cells - 1) * gap, spots end
	return cells * width + (cells - 1) * gap, rise + height, spots
end

-- How many cells the party's box holds across and down.
local function Cells()
	local role = RoleHomes()
	local cells = 4
	if ns.Grid() then
		local _, count = F.Seats()
		cells = math.max(1, count)
	end
	if role and role.partyShape == "column" then return 1, cells end
	return cells, 1
end

-- What the party's box was last laid out by: the grid or the row, and who stands where.
local function Seating()
	local grid, sample = ns.GridWanted(), ns.SampleWanted()
	local seats, count = F.Seats(grid, sample)
	return (grid and "grid " or "row ") .. (sample and "sample " or "") .. count .. " " .. table.concat(seats, " ")
end
local seated

-- How far the party's row stands over the plates' top edge: clear of what rises from it.
function P.Lift()
	return ns.Rise() * T.db.size + P.SEAM
end

-- Each box's default position: { boxPoint, screenPoint, x, y }. In ShyDock's layouts by role, where the role
-- stands each frame round your character; with the console not in use yet, where the game's frames stand.
-- How far a frame's art reaches under its box while it wears the game's (its atlas laid on the game frame's middle,
-- past where its span ends), in UIParent units: it stands that much higher on the console, so nothing hangs onto what
-- is under it (your pet's onto chat). 0 in our own border.
local function ArtFoot(kind)
	local frame = F.byKey[kind]
	local plate = frame and frame.plate
	if not plate then return 0 end
	local border, game = plate:Worn("border")
	if border ~= "game" then return 0 end
	local art, k, rows = plate:GameScale(game)
	local info = C_Texture.GetAtlasInfo(L.GAME_FRAME:format(L.Atlas(game)))
	if not (art and info and rows) then return 0 end
	local foot = art.frame[2] / 2 + info.height / 2 - (art.at[2] + rows.art)
	return math.max(0, foot) * k * T.db.size * L.Scale(kind)
end

local Homes   -- (below: where every frame stands before the two are levelled)

-- How far down its art a frame's bars start, in UIParent units, while it wears the game's art (else nil): the game
-- draws your target's 2 higher in its frame than yours (GAME_ART's health), so two frames on one foot don't meet.
local function ArtSink(kind)
	local frame = F.byKey[kind]
	local plate = frame and frame.plate
	if not plate then return nil end
	local border, game = plate:Worn("border")
	if border ~= "game" then return nil end
	local art, k = plate:GameScale(game)
	if not (art and art.health and k) then return nil end
	return art.health.y * k * T.db.size * L.Scale(kind)
end

-- Your frame and your target's side by side in the game's art: the one whose bars stand lower in its art raised so the
-- two frames' bars meet on one line (raised, so neither comes nearer what stands under them). The game's own layouts
-- stand them where Edit Mode has them.
local function Level(homes)
	local mine, its = ArtSink("player"), ArtSink("target")
	if not (mine and its) or homes.game or math.abs(mine - its) < 0.01 then return homes end
	local key = mine > its and "player" or "target"
	local at = homes[key]
	if not at then return homes end
	local out = {}
	for k, v in pairs(homes) do out[k] = v end
	out[key] = { at[1], at[2], at[3], at[4] + math.abs(mine - its) }
	return out
end

function P.Homes()
	return Level(Homes())
end

function Homes()
	local role = RoleHomes()
	if role then
		-- (A row comes centred on its place, a column hung from it by the side your frames are on: cells narrower or
		-- wider than planned stay in the middle, or by your frames.)
		return { player = role.player, target = role.target, targettarget = role.targettarget, focus = role.focus,
			pet = role.pet, party = role.party, fit = role.fit, game = role.game }
	end
	local size = T.db.size
	local width, height = L.Size("player")
	width, height = width * size, height * size
	local x, y, half, seam, dock = Meet()
	local out = half + width + seam
	local _, small = L.Size("focus")
	small = small * size
	-- Beside the plates the small frames stand on their foot: your target's target down at your target's outer
	-- end, your pet its mirror at yours, your focus over your pet.
	-- (Each lifted by its art's reach under it: your plate and your target's alike, so the two stay one line.)
	local lift = math.max(ArtFoot("player"), ArtFoot("target"))
	-- The party's row over the plates, and over the cooldown manager between them where that stands higher: never on
	-- its rows.
	local over = y + lift + height + P.Lift()
	local cockpit = dock and dock.Cockpit and select(4, dock:Cockpit())
	if cockpit and not issecretvalue(cockpit) then over = math.max(over, cockpit + P.Lift()) end
	local homes = {
		under = y + lift + height,   -- what the party's row stands over, the cockpit aside (Moved)
		player = { "BOTTOMRIGHT", "BOTTOM", x - half, y + lift },
		target = { "BOTTOMLEFT", "BOTTOM", x + half, y + lift },
		pet = { "BOTTOMRIGHT", "BOTTOM", x - out, y + ArtFoot("pet") },
		focus = { "BOTTOMRIGHT", "BOTTOM", x - out, y + small + seam + ArtFoot("focus") },
		targettarget = { "BOTTOMLEFT", "BOTTOM", x + out, y + ArtFoot("targettarget") },
		-- Centred over where your plate and your target's meet: as wide as the two as planned, and in the middle
		-- whatever its cells' width (the grid's, or one the player gave them).
		party = { "BOTTOM", "BOTTOM", x, over },
	}
	-- When what stands beside the bars rises over their top (the console's wings, the flanks' racks), the small frames
	-- go on its roof: beside the plates they'd stand on it.
	local roof = dock and dock.Roof and dock:Roof()
	if roof and roof > y - seam + P.HAIR then
		-- Flush with the wing they stand on, not with the plate beside it.
		local leftEdge, rightEdge = x - half - width, x + half + width
		if dock.WingEdges then leftEdge, rightEdge = dock:WingEdges() end
		homes.pet = { "BOTTOMRIGHT", "BOTTOM", leftEdge, roof + seam + ArtFoot("pet") }
		homes.focus = { "BOTTOMRIGHT", "BOTTOM", leftEdge, roof + seam + small + seam + ArtFoot("focus") }
		homes.targettarget = { "BOTTOMLEFT", "BOTTOM", rightEdge, roof + seam + ArtFoot("targettarget") }
	end
	return homes
end

-- Sizes a box and anchors its frames in it. Out of combat only.
local function Fit(def)
	local box, size = P.boxes[def.kind], T.db.size
	local width, height, spots = Plan(def)
	-- (A kind the game draws smaller, standing in for its frame: its box and its frame at that scale. L.Scale)
	local small = def.party and 1 or L.Scale(def.kind)
	box:SetSize(width * size * small, height * size * small)
	local scale = size * small * box:GetScale()
	for _, key in ipairs(def.keys) do
		local frame = F.byKey[key]
		local button, spot = frame.button, spots[key]
		button:SetScale(scale)
		button:SetSize(L.Size(frame.kind))
		button:ClearAllPoints()
		-- Offsets are in the button's own scale, so in layout units.
		button:SetPoint("TOPLEFT", box, "TOPLEFT", spot[1], -spot[2])
		F.Watch(frame)
	end
	HUD.Update(box)
end

-- Standing in for the game's frames, the game's Edit Mode places them: when its layout puts its frames somewhere new
-- (Modern or Classic picked, one moved in Edit Mode, or the first time they stand in), a place kept for one in ours
-- gives way. One you place yourself after stays, until the game's layout moves its frames again. (Kept with the places,
-- in the profile: `gameAt`, where the game's layout had them.)
local function GiveWay(homes)
	if not homes.game then return end
	local parts = {}
	for _, kind in ipairs({ "player", "target", "pet", "focus", "targettarget", "party" }) do
		local home = homes[kind]
		parts[#parts + 1] = home and ("%s %.0f %.0f"):format(home[1], home[3], home[4]) or "-"
	end
	local at = table.concat(parts, ",")
	if T.db.gameAt == at then return end
	T.db.gameAt = at
	for _, box in pairs(P.boxes) do
		if HUD.IsPlaced(box) then HUD.Forget(box) end
	end
end

-- How the boxes were last stood (P.Home): `kind`, "game" (the game's own places), "classic" (on the console's
-- housing) or "role" (a layout by role); in a classic layout the party's home as its box has it and what its row
-- stands over (`under`).
local stood = {}

-- Each box at its home; standing in for the game's frames, at their size (the party keeps its own).
function P.Home()
	local homes = P.Homes()
	-- (Standing in the game's places, or anywhere while the look wears the game's own art, the frames are cut to its
	-- art; else they are ours. A change of it fits the boxes again, out of a fight, and asks again where they stand.)
	if not InCombatLockdown() and L.Cut(homes.game == true or Shy.UI.LookGameArt()) then
		for _, def in ipairs(BOXES) do Fit(def) end
		homes = P.Homes()
		F.Redraw()
	end
	stood.kind = homes.game and "game" or homes.under and "classic" or "role"
	stood.party, stood.under = homes.party, homes.under
	for kind, box in pairs(P.boxes) do HUD.SetHome(box, homes[kind], kind ~= "party" and homes.fit or nil) end
	GiveWay(homes)
	-- (Your pet's seat is read from where both frames' bars end: once laid out, read again the next frame.)
	if homes.game and not P.measured then
		P.measured = true
		C_Timer.After(0, Shy.Clocked("frames: your pet's seat", function() if not InCombatLockdown() then P.Home() end end))
	end
end

-- The cockpit came, went or moved (it says so at every row that opens or shuts in a fight). Only what goes by it
-- is looked at: nothing is built, and a box is told only where its home is another.
--   the game's own places     go by nothing of the cockpit's
--   on the console's housing  the party's row alone: over the plates, and over the cockpit where that is higher
--   a layout by role          every frame stands round it: laid again
local function Moved()
	local dock = Shy.addons.Dock
	local active = dock and dock.ConsoleActive and dock:ConsoleActive() or false
	local kind = stood.kind
	if kind == "game" and not active then return end
	local box, at = P.boxes.party, stood.party
	if kind == "classic" and active and box and at and stood.under and not (held and HUD.Sizing and HUD.Sizing())
		and not (dock.UnitHomes and dock:UnitHomes()) then
		local over = stood.under + P.Lift()
		local top = dock.Cockpit and select(4, dock:Cockpit())
		if top and not issecretvalue(top) then over = math.max(over, top + P.Lift()) end
		if at[4] ~= over then
			at[4] = over
			HUD.SetHome(box, at, nil)
		end
		return
	end
	P.Home()
end

function P.Apply()
	ns.AfterCombat("place", function()
		-- Your frame's height and your target's, with the buttons that carry them: never one without the other.
		L.MainHeight(T.db.height)
		-- The party's cells take the grid's make or the row's here, with the frames that carry them: never one
		-- without the other.
		L.Party(ns.TakeGrid())
		ns.TakeSample()
		seated = Seating()
		for _, def in ipairs(BOXES) do Fit(def) end
		P.Home()
		F.Redraw()
		-- The cells may be wider or narrower: ShyBuffs fits its rows to them.
		Shy:Fire("SHY_FRAMES_FIT")
	end)
end

-- Someone came or went, a role was given, you became the healer, or the test party was asked for: the party's box
-- is laid out again if who stands where changed (after the fight, in one).
function P.Reseat()
	if Seating() ~= seated then P.Apply() end
end

-- The party's cells, sized by the player

-- A cell's width and height within what its kind allows, in whole layout units.
local function Within(width, height)
	local least, most = L.CELL_LEAST[L.UNITS.party.layout], L.CELL_MOST
	return math.floor(math.max(least[1], math.min(most[1], width)) + 0.5), math.floor(math.max(least[2], math.min(most[2], height)) + 0.5)
end

-- The party's cells are that wide and tall from now on, kept for their kind; everything fitted to them is fitted
-- again (after the fight, in one).
function P.SetCell(width, height)
	width, height = Within(width, height)
	local kept = HUD.Act.Keep(P.boxes.party)
	kept.w, kept.h, kept.cell = width, height, L.UNITS.party.layout
	T:Apply()
end

-- A handle of the party's box dragged (Shy.HUD.Grip's shape): the box so much wider and taller than it was when
-- pressed, shared out among the cells across it and down it. The cells follow the mouse; the size is kept, and the
-- rest of the screen told, when the handle is let go. No drag begins in a fight, and a fight ends one.
local function Reshape(wider, taller, phase, point)
	local box = P.boxes.party
	if phase == "start" then
		held = nil
		if InCombatLockdown() then return end
		local width, height = L.Size("party")
		local across, down = Cells()
		held = { w = width, h = height, across = across, down = down, hold = HUD.Hold(box, point), placed = HUD.IsPlaced(box),
			role = RoleHomes() }
		held.w0, held.h0 = Within(width, height)   -- in whole units, as a drag that came to nothing would leave them
	end
	local s = held
	if not s then return end
	local size = T.db.size
	local width, height = Within(s.w + (wider or 0) / size / s.across, s.h + (taller or 0) / size / s.down)
	local free = not InCombatLockdown()
	if free and not (asked and asked[1] == width and asked[2] == height) then
		asked = { width, height }
		Fit(PARTY)
		for _, key in ipairs(PARTY.keys) do
			local plate = F.byKey[key].plate
			plate:Arrange()
			plate:Update()
		end
		Shy:Fire("SHY_FRAMES_FIT")
		s.hold()
	end
	if phase ~= "stop" then return end
	held = nil
	-- (A drag that came to nothing keeps nothing: the cells are as planned again, to the fraction.)
	if asked and (asked[1] ~= s.w0 or asked[2] ~= s.h0) then
		local kept = HUD.Act.Keep(box)
		kept.w, kept.h, kept.cell = asked[1], asked[2], L.UNITS.party.layout
	end
	asked = nil
	-- A box the player placed keeps the edges the handle never moved; one at its home stands there at its new size.
	if free then
		if s.placed then s.hold(true) else HUD.Apply(box) end
	end
	T:Apply()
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
				function() return pending or math.floor(select(index, L.Size("party")) + 0.5) end,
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
		own.width = Knob("Width", 1, "How wide each party member's frame is.")
		own.height = Knob("Height", 2, "How tall each party member's frame is.")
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
	local shown = StanceBar:IsShown()
	if ns.Units.Secret(shown) or not shown then return false end
	local left, bottom, right, top = Rect(StanceBar)
	if not left then return false end
	for _, key in ipairs({ "player", "target" }) do
		local l, b, r, t = Rect(P.boxes[key])
		-- Over 2 units: touching edges are normal on the console.
		if l and math.min(right, r) - math.max(left, l) > 2 and math.min(top, t) - math.max(bottom, b) > 2 then return true end
	end
	return false
end

local told
function P.TellIfCrowded()
	if told or not Shy.addons.Dock or not (T.db.units.player or T.db.units.target) then return end
	if P.Crowded() then
		told = true
		T:Print("your stance bar overlaps your frames. Set up the console again (/shy setup) to move it.")
	end
end

function P.Start()
	C_Timer.After(5, P.TellIfCrowded)   -- after the action bars have laid out
	L.Party(ns.TakeGrid())
	local homes = P.Homes()
	for _, def in ipairs(BOXES) do
		local width, height = Plan(def)
		local box = HUD.Create({
			id = def.id, title = def.title, secure = true,
			width = width * T.db.size, height = height * T.db.size,
			point = homes[def.kind],
			shown = function() return T.db.units[def.kind] end,
			-- The party's box is held by every corner and side while the screen is being arranged, and only then:
			-- in play its cells are clicked right to their edges. A drag makes the cells wider or taller.
			grip = def.party and {
				shape = Reshape, corners = "slim",
				points = function() return not HUD.IsUnlocked() and NO_HANDLES or nil end,
				tip = "Drag to make the party's frames wider or taller.",
			} or nil,
		})
		P.boxes[def.kind] = box
		-- (Standing in for the game's frames: at their size, where its Edit Mode places them.)
		if homes.fit and not def.party then HUD.SetHome(box, homes[def.kind], homes.fit) end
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
	-- The console moved or changed width: the party's cells are cut to the plates' span.
	Shy:On("SHY_CONSOLE", function()
		P.Apply()
		F.Redraw()
	end)
	-- Another look: one that wears the game's art cuts the frames to it wherever they stand (P.Home).
	Shy:On("SHY_THEME", function() ns.AfterCombat("home", P.Home) end)
	-- In a layout by role your frames stand clear of the cooldown manager: it grew or shrank, they follow.
	-- (The cooldown manager came, went or changed size: your frames by role stand round it, and the party's row over
	-- the plates of a classic layout stands clear of it. Either way, laid again.)
	Shy:On("SHY_COCKPIT", function()
		ns.AfterCombat("moved", Moved)
	end)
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
	-- The screen is being arranged, or no longer: the test party comes and goes with it, and the party's handles.
	Shy:On("SHY_HUD_LAYOUT", function()
		P.Reseat()
		local grip = HUD.Grip and HUD.Grip(P.boxes.party)
		if grip then grip:Follow() end
	end)
	-- The party's box placed again (a reset of its size, another Edit Mode layout, a setup that forgets sizes): its
	-- cells as they are kept for it now.
	hooksecurefunc(HUD, "Apply", function(box)
		if box ~= P.boxes.party or asked then return end
		local own = Own()
		if (own and (own[1] .. " " .. own[2]) or false) ~= worn then P.Apply() end
	end)
end
