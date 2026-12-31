-- Where the unit frames go. Each has a Shy.HUD box. The party and its pets share one.
-- The HUD hides a secure box in combat, so in play each button is parented to UIParent and only anchored to its box.
-- In Edit Mode (never in combat) the buttons are inside their boxes, so each piece moves as one frame.
--
-- A "home" is a box's default position: { boxPoint, screenPoint, x, y } in UIParent units. Homes() uses the first of:
--   Shy.Console.UnitHomes   ShyDock's plan, in a layout made for a role
--   GameHomes               where the game's layout has its frames, while no layout of ours is in use
--   on the bars' housing, or a fixed spot scaled by the screen's height if there's none
-- The party goes in the room ShyDock's layout has for it (Shy.Console.PartyRoom), and the bosses in theirs (BossHome).
--
-- You size the party by cell width and height, not by scale, which would shrink the text too. The size is saved in the
-- box's HUD entry as `w` and `h` in layout units, with the kind of cell it's for in `cell` ("squad" or "grid"). So
-- "Reset size", another Edit Mode layout and a setup that forgets sizes all bring back the planned cells.

local ADDON, ns = ...
local T, L, F = ns.T, ns.Layout, ns.Frames
local HUD, UI = Shy.HUD, Shy.UI

local P = {}
ns.Place = P

local BASE_HEIGHT = 1200      -- the screen height the offsets below were measured on
local MEET_X, MEET_Y = 29, 160.6    -- where player and target meet: right of center, above the bottom
P.SEAM = Shy.HUD.SEAM         -- between two party cells, and from their row to the icons under it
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
	-- A column with a place for each boss.
	{ id = "shyframes-boss", title = "Boss frames", kind = "boss", keys = F.BOSSES, column = true, group = "boss",
		empty = function()
			for _, unit in ipairs(F.BOSSES) do
				if UnitExists(unit) then return false end
			end
			return true
		end },
	-- The party stays last (PARTY).
	{ id = "shyframes-party", title = "Party frames", kind = "party", party = true, group = "party",
		empty = function() return not IsInGroup() end,
		keys = { "party1", "party2", "party3", "party4", "partypet1", "partypet2", "partypet3", "partypet4", F.SELF } },
}
P.boxes = {}   -- by kind: the HUD box
local PARTY = BOXES[#BOXES]
local NO_HANDLES = {}   -- the handles on the party's box outside Edit Mode
local partied = {}      -- the party's buttons, a reused list for its "When it shows" rule

local held    -- a handle drag in progress: the size, cells and plan at its start (Reshape)
-- Own() returns the party cell size you set, in layout units, or nil while it's as planned.
local wornW, wornH   -- what Own returned when the box was last laid out
local function Kept()
	local hud = Shy.core and Shy.core.db and Shy.core.db.hud
	return hud and hud[PARTY.id]
end
local function Own()
	local kept = Kept()
	if kept and kept.w and kept.h and kept.cell == L.UNITS.party.layout then return kept.w, kept.h end
	return nil
end

-- Returns where the player and target frames meet, from the screen's bottom center, half the gap between them, the
-- layout's seam (0 without one), and whether there's a housing around the bars.
local function Meet()
	local size = T.db.size
	local width = L.Size("player") * size
	local k = UIParent:GetHeight() / BASE_HEIGHT
	local left, bottom, dockWidth, dockHeight = Shy.Console.Housing()
	if not left then return MEET_X * k, MEET_Y * k, 0, 0, false end
	-- A seam above the bars, and one between the two frames as far as the housing's width allows.
	local seam = Shy.Console.Seam() or 0
	local half = math.max(0, math.min(seam, dockWidth - 2 * width)) / 2
	return left + dockWidth / 2 - UIParent:GetWidth() / 2, bottom + dockHeight + seam, half, seam, true
end

-- The x and y of an anchor point on a rectangle.
local function Spot(left, bottom, width, height, point)
	local x = point:find("LEFT") and left or point:find("RIGHT") and left + width or left + width / 2
	local y = point:find("BOTTOM") and bottom or point:find("TOP") and bottom + height or bottom + height / 2
	return x, y
end

-- Works out a frame's rectangle from its anchors, for the game's frames that Blizzard.lua hides. Those have no rectangle
-- to read, but Edit Mode still anchors them. Returns left, bottom, width and height in UIParent units, or nil.
local function Anchored(frame, depth)
	if frame == UIParent then return 0, 0, UIParent:GetWidth(), UIParent:GetHeight() end
	if not frame or depth > 6 or frame:GetNumPoints() < 1 then return nil end
	local point, rel, relPoint, x, y = frame:GetPoint(1)
	if type(rel) == "string" then rel = _G[rel] end
	local l, b, w, h = Anchored(rel or frame:GetParent() or UIParent, depth + 1)
	if not l then return nil end
	-- Size and offsets are in the frame's scale.
	local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local fw, fh = frame:GetWidth(), frame:GetHeight()
	if ns.Units.Secret(s, fw, fh, x, y) or not (s and fw and fh and x and y) then return nil end
	fw, fh = fw * s, fh * s
	local ax, ay = Spot(l, b, w, h, relPoint or point)
	local px, py = Spot(0, 0, fw, fh, point)
	return ax + x * s - px, ay + y * s - py, fw, fh
end

-- A game frame's left, bottom, right and top in UIParent units, or nil if it can't be read. name: the frame or its name.
local function GameRect(name)
	local frame = type(name) == "string" and _G[name] or name
	if not frame then return nil end
	local left, bottom, right, top = Shy.UI.ScreenRect(frame, true)
	if left == false then return nil end
	local drawn = left ~= nil
	-- A frame that's hidden or has no size is worked out from its anchors. If that gives no size either, the corner is
	-- enough: the game's party frame has no size while nobody is in it.
	if not drawn or (right <= left and top <= bottom) then
		local l, b, w, h = Anchored(frame, 0)
		if l and (w > 0 or h > 0 or not drawn) then return l, b, l + w, b + h end
		if not drawn then return nil end
	end
	return left, bottom, right, top
end

-- Returns the Edit Mode layout in use as C_EditMode has it, or nil if it can't be read, then its key, nil until the
-- realm's name is known. C_EditMode.GetLayouts copies everything on each call, so this uses the copy Shy.Layouts keeps.
-- The presets never change, so they're copied once.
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
	if active <= #presets then return presets[active], "preset:" .. active end
	local layout = info.layouts and info.layouts[active - #presets]
	return layout, layout and HUD.Editor and HUD.Editor.KeyOf(layout) or nil
end

P.GameLayout, P.GameRect, P.Spot = GameLayout, GameRect, Spot   -- for Raid.lua

local SYSTEM = { player = { "PlayerFrame", "Player" }, target = { "TargetFrame", "Target" }, focus = { "FocusFrame", "Focus" },
	pet = { "PetFrame", "Pet" }, party = { "PartyFrame", "Party" }, boss = { "BossTargetFrameContainer", "Boss" } }
local FRAME_SIZE = { least = 100, step = 5 }   -- the frame size slider's stored steps (EditModeSettingDisplayInfo)

-- Where a layout puts one of the game's unit frames, from its anchor, size and Frame Size setting. Returns left, bottom,
-- right, top, then the anchor point's x, y in UIParent units and its name, or nil. Also nil for a pet or the bosses at
-- their default position: the game then puts them under your frame and under the minimap.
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
	if not a or ((kind == "pet" or kind == "boss") and info.isInDefaultPosition) then return nil end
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
	return left, bottom, left + w, bottom + h, x, y, a.point
end

-- Whether the rules that came after version 6.3.0 apply: places nearer the middle on the game's Modern, its planned room
-- for the party and the raid, and cells that shrink to their room even with a size or shape you saved. False until a
-- layout is picked, so an update moves and resizes nothing. Without ShyDock only a new account has them.
-- P.picture: true while GameHomes works out a layout for a picture of it. Picking it applies the rules.
function P.NewPlaces()
	if P.picture then return true end
	local new = Shy.Console.NewPlaces()
	if new == nil then return T.db.newPlaces == true end
	return new
end

-- The planned room for the party and the raid while no layout of ours is in use, in UI units. The game's Modern and Classic
-- both have its group frames there, under the top left corner.
--   left, top   from the screen's left and top edge: right of the raid manager's tab
--   foot        from the bottom: over the chat's tabs, the player frame and, on screens at least `tall` high, the threat meter
--   you, gap    the room ends `gap` left of the space for your character (ShyDock's Console.CHARACTER), which is `you` of the
--               width of a 16:9 screen as tall as this one to each side of the middle
local GAME_ROOM = { left = 26, top = 147, foot = { low = 358, high = 468 }, tall = 900, you = 0.11, wide = 16 / 9, gap = 4 }
-- How far the game's chat reaches in from the left edge, with its borders. A healing grid as a row stays between it and the
-- same distance on the right.
local GAME_CHAT = 485
-- Small screens on the game's Modern: under `under` units tall and at least `shape` times as wide as tall. At its default
-- place there, your frame would be behind the chat, your target's behind the quests and the focus partly off the screen.
-- They go up beside your character, above the chat, and ShyDock's set for that size is written for these places.
--   player, target, focus   how far each moves from the game's place, in UI units: right, up
--   pet      how much nearer to the middle your pet and your target's target are than the frame over them
--   scale    the size of all of them, next to the game's
--   room     the right edge of the group's room from the middle: it ends beside your frame
local SMALL = { under = 900, shape = 1.7, player = { 183, 70 }, target = { -184, 69 }, focus = { -256, -52 }, pet = 48,
	scale = 0.93, room = -324 }

-- Whether a layout has a frame where the game's Modern puts it: its default place, measured from the bottom middle.
local function OnModern(layout, kind)
	local index = Enum.EditModeUnitFrameSystemIndices and Enum.EditModeUnitFrameSystemIndices[SYSTEM[kind][2]]
	for _, system in ipairs(layout and index and layout.systems or {}) do
		if system.system == Enum.EditModeSystem.UnitFrame and system.systemIndex == index then
			local at = system.anchorInfo
			return system.isInDefaultPosition and at and at.relativePoint == "BOTTOM" or false
		end
	end
	return false
end

-- Whether SMALL applies to a frame.
local function Small(layout, kind)
	local width, height = UIParent:GetWidth(), UIParent:GetHeight()
	return P.NewPlaces() and height < SMALL.under - 0.5 and width >= SMALL.shape * height and OnModern(layout, kind)
end

-- Returns left, bottom, right and top from the middle of the screen's bottom edge.
function P.GameRoom()
	local r, W, H = GAME_ROOM, UIParent:GetWidth(), UIParent:GetHeight()
	local right = -math.min(W, H * r.wide) * r.you - r.gap
	if Small(GameLayout(), "player") then right = math.min(right, SMALL.room) end
	return r.left - W / 2, H < r.tall - 1 and r.foot.low or r.foot.high, right, H - r.top
end

-- Whether the layout says that the game's party frames are where the game puts them. False if it can't be read.
local function Unmoved(layout)
	local index = Enum.EditModeUnitFrameSystemIndices and Enum.EditModeUnitFrameSystemIndices.Party
	for _, system in ipairs(layout and index and layout.systems or {}) do
		if system.system == Enum.EditModeSystem.UnitFrame and system.systemIndex == index then return system.isInDefaultPosition == true end
	end
	return false
end

-- GameHomes: the homes while no layout of ours is in use (on Modern, Classic or a layout you made). Each frame goes
-- where that layout has the game's:
--   player, target, focus   centered on the game frame's art
--   party                   a column from the top left of the game's
--   pet                     under your frame, or where you moved the game's
--   target's target         under your target, mirroring your pet
-- A focus the layout doesn't place goes under your pet.
local GAME = { player = "PlayerFrame", target = "TargetFrame", party = "PartyFrame" }
P.GAME_AT = "game: "   -- how the saved string of the game's places starts (GiveWay)
local PAIR = { "player", "target" }
-- Limits for the scale that makes your frame as wide as the game's.
local FIT = { least = 0.6, most = 1.6 }
-- The game's default place for the pet: its top is Y above the bottom of PlayerFrame, which is PLAYER wide
-- (PlayerFrame.xml's bottom container).
local PET = { Y = 25, PLAYER = 232 }

-- Where our frame's box is inside the game frame it's shaped like (L.GAME_ART), in that frame's units. Returns how far
-- its middle is right of and above the frame's, then its inset from the frame's left, right and top.
local function ArtBox(kind)
	local art = L.GameArt(kind)
	local f, b = art.frame, art.box
	return b[1] + b[3] / 2 - f[1] / 2, f[2] / 2 - (b[2] + b[4] / 2), b[1], f[1] - b[1] - b[3], b[2]
end

-- What GameHomes returns, refilled on every call. Copy a home to keep it.
local gamed = { homes = { player = {}, target = {}, party = {}, pet = {}, focus = {}, targettarget = {} },
	ends = { player = {}, target = {} }, layout = nil }
-- The game's places as GameHomes read them, for GiveWay. Five values for each: kind, left (false if it couldn't be
-- read), bottom, right, top. saidAs is the string Said made of them last, from the values in `said`.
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
-- PartyFrame's size changes with your group's, so only its anchor point is recorded.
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

-- The game's Modern puts your frame beside the chat, and our border round the chat covers its portrait. Your frame and your
-- target's are `by` nearer to the middle while the layout has them at the game's default place, on screens at least `tall`
-- and `shape` times as wide as tall. ShyDock's sets for those screens are written for that.
local ASIDE = { by = 36, tall = 1080, shape = 1.7, player = 1, target = -1 }
-- Returns how far right and up a frame moves. On small screens that's SMALL's.
local function Aside(layout, kind)
	if Small(layout, kind) then return SMALL[kind][1], SMALL[kind][2] end
	local width, height = UIParent:GetWidth(), UIParent:GetHeight()
	if not (ASIDE[kind] and P.NewPlaces()) or height < ASIDE.tall - 0.5 or width < ASIDE.shape * height or not OnModern(layout, kind) then return 0, 0 end
	return ASIDE[kind] * ASIDE.by, 0
end

-- given: a layout from C_EditMode to use instead of the one you're on (T:GamePlaces). Returns nil while a layout of ours
-- is in use (unless `given`), or if the game's frames can't be read.
local function GameHomes(given)
	if not given and Shy.Console.Active() then return nil end
	local half = UIParent:GetWidth() / 2
	-- The game's frames are hidden while ours replace them, so their places come from the layout. Only without one are
	-- the frames themselves read.
	local layout, key = given, nil
	if not given then layout, key = GameLayout() end
	gamed.layout, gamed.key, seen.n = layout, key, 0
	Saw("screen", UIParent:GetWidth(), UIParent:GetHeight())   -- the places below are only comparable on the same size
	-- fit: the scale for every box but the party's, which makes your frame as wide as the game's.
	local pl, _, pr = GameAt("player")
	if not pl or pr <= pl then return nil end
	local k = (pr - pl) / PET.PLAYER
	local across = L.GameArt("player").box[3] * k
	local fit = math.max(FIT.least, math.min(FIT.most, across / (L.Size("player") * T.db.size)))
	if Small(layout, "player") then fit = fit * SMALL.scale end
	local size = T.db.size * fit
	local homes = gamed.homes
	homes.partyWidth, homes.fit = L.CELL.squad[1] * T.db.size, fit
	local ends = gamed.ends   -- by kind: our frame's left, bottom and right there
	for _, kind in ipairs(PAIR) do
		local left, bottom, right, top = GameAt(kind)
		if not left or right <= left or top <= bottom then return nil end
		local dx, dy = ArtBox(kind)
		local aside, up = Aside(layout, kind)
		local x, y = (left + right) / 2 + dx * k + aside, (bottom + top) / 2 + dy * k + up
		local width, height = L.Size(kind)
		Put(homes[kind], "CENTER", "BOTTOM", x - half, y)
		local e = ends[kind]
		e[1], e[2], e[3] = x - width * size / 2, y - height * size / 2, x + width * size / 2
	end
	local left, _, _, top = GameAt("party")   -- only the corner: it has no size while nobody is in it
	if not left then return nil end
	Put(homes.party, "TOPLEFT", "BOTTOM", left - half, top)
	-- The limits of the planned room (P.GameRoom), unless the party was moved in Edit Mode.
	homes.partyMost, homes.partyTall = nil, nil
	if P.NewPlaces() and Unmoved(layout) then
		local _, foot, edge = P.GameRoom()
		homes.partyMost, homes.partyTall = edge - (left - half), top - foot
	end
	local _, pet = L.Size("pet")
	-- Your pet goes under your frame with the right ends lined up, or where you moved the game's pet frame in Edit Mode.
	local _, _, _, petIn, petTop = ArtBox("pet")
	local _, fb = GameAt("player")
	local _, up = Aside(layout, "player")
	local top = fb + (PET.Y - petTop) * k + up
	local drop = ends.player[2] - top   -- how far below your frame it starts, for your target's target too
	local right = ends.player[3] + (Small(layout, "player") and SMALL.pet or 0)
	do
		local l, _, r, t = Saw("pet", LayoutRect(layout, "pet"))
		if l and r > l then right, top = r - petIn * k, t - petTop * k end
	end
	-- The box has room for the mood ring past the frame's right end (ns.MoodSpan).
	Put(homes.pet, "TOPRIGHT", "BOTTOM", right - half + ns.MoodSpan(fit), top)
	Put(homes.focus, "TOPLEFT", "BOTTOM", ends.player[1] - half, ends.player[2] - 2 * P.SEAM - pet * size)
	Put(homes.targettarget, "TOPLEFT", "BOTTOM", ends.target[1] - half - (Small(layout, "target") and SMALL.pet or 0),
		ends.target[2] - drop)
	do
		-- If the layout doesn't place the focus, the home above stays. The game's frame is only read without a layout:
		-- it's hidden while ours replaces it, and right after a setup it may not be in place yet.
		local l, b, r, t = LayoutRect(layout, "focus")
		if not l and not layout then l, b, r, t = GameRect(FocusFrame) end
		Saw("focus", l, b, r, t)
		if l and r > l and t > b then
			-- Centered on the art's box like your target, at the focus's scale.
			local dx, dy = ArtBox("focus")
			local s = k * L.Scale("focus")
			local aside, up = Aside(layout, "focus")
			Put(homes.focus, "CENTER", "BOTTOM", (l + r) / 2 + dx * s - half + aside, (b + t) / 2 + dy * s + up)
		end
	end
	homes.game = true
	homes.gameAt = Said()
	return homes
end

-- The homes ShyDock or the game's layout gives every frame, or nil if neither does.
-- P.Homes needs them twice, the second time for the party's room. `standing` keeps the first result until it's done.
local standing = { on = false, homes = nil }
local function RoleHomes()
	-- A handle drag uses the plan from its start.
	if held and HUD.Sizing and HUD.Sizing() then return held.role end
	if standing.on and standing.homes ~= nil then return standing.homes or nil end
	local homes = Shy.Console.UnitHomes() or GameHomes()
	if standing.on then standing.homes = homes or false end
	return homes
end

-- The party's room: ShyDock's if the layout has one, else the game's party place (a column), else a default. Returns
-- { shape, shapes, wide, home }:
--   shape    "row" or "column"
--   shapes   the shapes to try, best first
--   wide     the room's width in UIParent units. nil: the cells keep their default width
--   home     nil: PartyHome works it out from the box's size
--   tall     the height of a planned room, in UIParent units. The cells shrink to fit it. nil: no limit
--   most     the widest the party gets with a cell size you saved, in UIParent units. nil: no limit, as before P.NewPlaces
local OWN = { edge = 30, wide = 165 }   -- the default column: past the raid manager's tab, and its width
local COLUMN, ROW = { "column" }, { "row" }
-- What Room returns, refilled on every call. Copy it to keep it.
local roomed = {}
local function Roomed(shape, shapes, wide, home, tall, most)
	roomed.shape, roomed.shapes, roomed.wide, roomed.home, roomed.tall = shape, shapes, wide, home, tall
	roomed.most = P.NewPlaces() and most or nil
	return roomed
end
local function Room()
	if held and HUD.Sizing and HUD.Sizing() and held.room then return held.room end
	-- A row's room is under your character, and a column or grid you picked would grow up into it. ShyDock has another
	-- place for those (room.column). The default is the left edge.
	local pick = T.db.partyShape
	local upright = pick == "column" or pick == "grid"
	local room = Shy.Console.PartyRoom()
	if room and upright and room.column then room = room.column end
	if room then
		return Roomed(room.shape, room.shapes or (room.shape == "row" and ROW or COLUMN), room[3] - room[1], room.home,
			room.written and room[4] - room[2] or nil, room[3] - room[1])
	end
	local role = RoleHomes()
	if role then return Roomed("column", COLUMN, role.partyWidth, role.party, role.partyTall, role.partyMost) end
	if ns.Grid() and not upright then
		local five = 5 * L.CELL.grid[1] * T.db.size + 4 * P.SEAM   -- never less than five default cells
		return Roomed("row", ROW, nil, nil, nil, math.max(five, UIParent:GetWidth() - 2 * GAME_CHAT))
	end
	local _, _, edge = P.GameRoom()
	return Roomed("column", COLUMN, OWN.wide, nil, nil, edge - (OWN.edge - UIParent:GetWidth() / 2))
end

local function Shape(room)
	local pick = T.db.partyShape
	if pick == "row" or pick == "column" or pick == "grid" then return pick end
	return room.shapes[1] or room.shape
end

function P.SeatCount()
	return 4 + (ns.YouIn() and 1 or 0)
end

-- Plan returns a box's width and height in layout units, and each frame's offset in it (from its top left, y down).
-- The party is a row, a column or a grid (L.SQUARE across, one more with five seats), filled from the top left. A column
-- is as wide as its room, and a row's cells share the room's width. A size you saved (Own) is used instead, but as long as
-- the box is at its home the cells are never larger than fit the room. A row you picked for a column's room isn't limited.
-- Each cell has room above it for its icons (ns.CellRise).
-- The healing grid's box only fits the cells that hold someone. Empty seats are past its end, so a cell can still show
-- if someone joins in combat.

-- The party as Plan last laid it out. Flow uses it to resize only the cells.
local laid = { seats = {} }
-- What Plan returns for the party, reused.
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
	-- A partly filled row is centered on the cells that hold someone.
	local full = laid.total
	local shift = laid.middle and (full - math.min(full, laid.count)) * (width + gap) / 2 or 0
	return shift + (seat - 1) * (width + gap), rise
end

-- The width and height of the party's box, for cells of this size. shape: nil for the one it's laid out in.
local function Span(width, height, shape)
	shape = shape or laid.shape
	local cells, rise, gap = laid.cells, laid.rise, laid.gap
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
local column = {}  -- the bosses' spots, refilled
local function Plan(def)
	local width, height = L.Size(def.kind)
	if def.column then
		-- Every frame has room for its cast row under it (Boss.lua).
		local top, tall, pitch = L.BossRow()
		for i, key in ipairs(def.keys) do
			local spot = column[key] or {}
			column[key] = spot
			spot[1], spot[2] = 0, (i - 1) * pitch
		end
		return width, (#def.keys - 1) * pitch + math.max(height, top + tall), column
	end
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
	-- Start from the default cell sizes. The cells then fit the room's width, if they're in the shape it's for.
	for name, made in pairs(L.CELL) do
		local layout = L.LAYOUTS[name]
		layout.width, layout.height = made[1], made[2]
	end
	if room.wide and shape == room.shape then
		if shape == "column" then L.LAYOUTS.squad.width = room.wide / size else L.FitSquad(room.wide / size, gap, total, room.tall ~= nil) end
	end
	wornW, wornH = Own()
	L.Cell(wornW, wornH)
	width, height = L.Size("party")
	local square = total > 2 * L.SQUARE and L.SQUARE + 1 or L.SQUARE   -- a grid's cells across
	-- limited: the box is at its home, in a shape that has to stay inside the room.
	local party = P.boxes.party
	local limited = P.NewPlaces() and not (party and HUD.IsPlaced(party)) and (shape == room.shape or shape == "grid")
	if limited and room.most and (wornW or shape ~= room.shape) then
		local across = shape == "grid" and math.min(square, total) or shape == "row" and total or 1
		local share = math.floor((room.most / size - (across - 1) * gap) / across)
		if width > share then
			L.Cell(math.max(L.CELL_LEAST[L.UNITS.party.layout][1], share), wornH)
			width, height = L.Size("party")
		end
	end
	local rise, foot = ns.CellRise(), grid and 0 or ns.Plate.PetFoot()
	-- A planned room also limits the height. Counts every seat, taken or not, so the size is the same in any group.
	if room.tall and (limited or shape == room.shape and not wornH) then
		local down = shape == "column" and total or shape == "grid" and math.ceil(total / square) or 1
		local least, most = L.CELL_LEAST[L.UNITS.party.layout][2], (room.tall / size - (down - 1) * gap) / down
		while rise + height + foot > most and height > least do
			L.Cell(nil, math.max(least, height - 1))
			width, height = L.Size("party")
			foot = grid and 0 or ns.Plate.PetFoot()   -- depends on the cell's height
		end
	end
	local spots, kept = wipe(planned.spots), planned.at
	laid.shape, laid.total, laid.roomShape, laid.roomWide, laid.roomed = shape, total, room.shape, room.wide, true
	laid.roomTall, laid.roomMost = room.tall, room.most
	laid.across = square
	laid.rise, laid.gap, laid.count, laid.foot = rise, gap, count, foot
	laid.cells = grid and math.max(1, count) or total
	laid.middle = shape == "row" and not grid and count > 0
	wipe(laid.seats)
	for seat, key in ipairs(seats) do
		laid.seats[seat] = key
		local spot = kept[key] or {}
		kept[key], spots[key] = spot, spot
		spot[1], spot[2] = SeatAt(seat, width, height)
	end
	if not spots[F.SELF] then   -- your own cell without a seat: it never shows, but Fit needs a spot
		local spot = kept[F.SELF] or {}
		kept[F.SELF], spots[F.SELF] = spot, spot
		spot[1], spot[2] = 0, laid.rise
	end
	local w, h = Span(width, height)
	return w, h, spots
end

-- Where our frames would be on one of the game's layouts (a table from C_EditMode), for a picture of it. Moves nothing.
-- Returns [kind] = { left, bottom, right, top } from the screen's bottom left, without the frames you turned off, or nil
-- if the layout can't be read.
function T:GamePlaces(layout)
	P.picture = true
	local homes = GameHomes(layout)
	P.picture = nil
	local out = homes and {} or nil
	local half = UIParent:GetWidth() / 2
	for kind in pairs(homes and P.boxes or {}) do
		local at = homes[kind]
		if T.db.units[kind] ~= false and at and at[1] then
			local w, h, k
			if kind == "party" then
				-- As Room and Plan have it on a game layout: a column unless you picked a shape. The cells have the default
				-- size, or the largest that fits the room (partyMost, partyTall).
				local cell, pick = L.CELL[L.UNITS.party.layout], T.db.partyShape
				local shape = (pick == "row" or pick == "grid") and pick or "column"
				k = T.db.size
				w, h = cell[1], cell[2]
				if homes.partyTall and shape ~= "row" then
					local least, total = L.CELL_LEAST[L.UNITS.party.layout], laid.total
					local across = shape == "grid" and math.min(laid.across, total) or 1
					local down = math.ceil(total / across)
					if shape == "grid" then
						w = math.max(least[1], math.min(w, math.floor((homes.partyMost / k - (across - 1) * laid.gap) / across)))
					end
					local most = (homes.partyTall / k - (down - 1) * laid.gap) / down
					h = math.max(least[2], math.min(h, math.floor(most - laid.rise - (laid.foot or 0))))
				end
				w, h = Span(w, h, shape)
			else
				w, h = L.Size(kind)
				k = T.db.size * homes.fit * L.Scale(kind)
			end
			w, h = w * k, h * k
			local px, py = Spot(0, 0, w, h, at[1])
			local l, b = half + at[3] - px, at[4] - py
			if kind == "pet" then l = l - ns.MoodSpan(homes.fit) end   -- its home has room for the mood ring
			out[kind] = { l, b, l + w, b + h }
		end
	end
	-- GameHomes fills shared tables. A drag may still be using them, so fill them again for the layout you're on.
	if not Shy.Console.Active() then GameHomes() end
	return out
end

-- How many cells the party has across and down.
local function Cells()
	local cells = laid.cells or 4
	if laid.shape == "column" then return 1, cells end
	if laid.shape == "grid" then return math.min(laid.across, cells), math.ceil(cells / laid.across) end
	return cells, 1
end

-- What the party was last laid out for: the grid or not, the test party or not, and who is in which seat. Compared on
-- every roster event, so Reseated makes no tables.
local seated = { seats = {} }
local asked = {}   -- who is in which seat now, reused
local function Make()
	return ns.GridWanted() and true or false, ns.SampleWanted() and true or false
end
local function Seat()
	local grid, sample = Make()
	local _, count = F.Seats(grid, sample, seated.seats)
	seated.grid, seated.sample, seated.count = grid, sample, count
end
-- Returns "make" if the healing grid came or went, "seats" if only the seats or the test party changed, or nil.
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

-- How far above your frame a party row goes, past the combo points and icons on it.
function P.Lift()
	return ns.Rise() * T.db.size + P.SEAM
end

local Homes   -- the homes before Level and Whole adjust them. Defined below

local function Copy(homes)
	local out = {}
	for k, v in pairs(homes) do out[k] = v end
	return out
end

-- Lines up the bars on your frame and your target's (L.GameSink) by raising the one whose bars are lower. Lowering the
-- other could put it on what's below. On a game layout both stay where Edit Mode has them.
-- Level and Whole each return a reused table (`levelled`, `raised`) and never write into `homes`.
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

-- How far across or up a box an anchor point is, 0 to 1. low, high: "LEFT", "RIGHT" or "BOTTOM", "TOP".
local function Share(point, low, high)
	if point:find(low) then return 0 end
	if point:find(high) then return 1 end
	return 0.5
end

-- Moves each home so its box starts on a whole screen pixel. Fit already makes the box whole pixels in size. If a box's
-- left or right end is within a pixel of an earlier box's end, the two still line up after. ORDER puts your frame and
-- your target's first, so the small frames follow them.
local ORDER = { "player", "target", "party", "pet", "targettarget", "focus", "boss" }
local ends = {}   -- for each end of the boxes done so far: where it was, then where it is now
local wholed, moved = {}, {}   -- what Whole returns, and its homes by kind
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
			-- The pet frame's right end, which may line up instead of its box's. The box goes on for the mood ring.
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

-- The party's home: its room's, or by default a row centered on x with its bottom at `over`, or a column at the screen's
-- left edge, centered vertically.
local partyAt = {}   -- the default home, reused
local function PartyHome(x, over)
	local room = Room()
	-- The cells were laid out for a different room. P.Home does it again, out of combat.
	if laid.roomed and (laid.roomShape ~= room.shape or laid.roomWide ~= room.wide or laid.roomTall ~= room.tall
		or laid.roomMost ~= room.most) then
		laid.stale = true
	end
	if room.home then return room.home end
	if room.shape == "row" then return Put(partyAt, "BOTTOM", "BOTTOM", x, over) end
	local box = P.boxes.party
	local tall = box and box:GetHeight() * box:GetScale() or 0
	return Put(partyAt, "TOPLEFT", "BOTTOM", OWN.edge - UIParent:GetWidth() / 2, (UIParent:GetHeight() + tall) / 2)
end

-- The bosses' home, by the first of these that has one:
--   the Edit Mode layout in use, if the game's boss frames were moved in it (ShyDock's layouts do)
--   the place in ShyDock's layout (Shy.Console.BossRoom)
--   HUD.BOSSES
-- Also returns the box's scale in ShyDock's layout, or nil without one.
local bossAt = {}   -- reused
local function BossHome()
	local right, down, fit = Shy.Console.BossRoom()
	local _, _, _, _, x, y, point = LayoutRect((GameLayout()), "boss")
	if x then return Put(bossAt, point, "BOTTOM", x - UIParent:GetWidth() / 2, y), fit end
	return Put(bossAt, "TOPRIGHT", "TOPRIGHT", right or HUD.BOSSES.x, right and down or HUD.BOSSES.y), fit
end

-- The scale of a kind's box in `homes`, or nil to leave it: bossFit for the bosses where there is one, the kind's entry in
-- `fits` (from ShyDock's written places), and otherwise `fit`. The party has none.
local function FitOf(homes, kind)
	if kind == "party" then return nil end
	return kind == "boss" and homes.bossFit or homes.fits and homes.fits[kind] or homes.fit
end

-- What Homes returns, reused: RoleHomes' homes, or the ones on the housing.
local byRole = {}
local ours = { player = {}, target = {}, pet = {}, focus = {}, targettarget = {} }
function Homes()
	local role = RoleHomes()
	if role then
		local out = byRole
		out.player, out.target, out.targettarget, out.focus = role.player, role.target, role.targettarget, role.focus
		out.pet, out.party, out.fit, out.game, out.gameAt = role.pet, PartyHome(0, 0), role.fit, role.game, role.gameAt
		out.fits = role.fits
		out.boss, out.bossFit = BossHome()
		out.written = role.written
		return out
	end
	local size = T.db.size
	local width, height = L.Size("player")
	width, height = width * size, height * size
	local x, y, half, seam, docked = Meet()
	local out = half + width + seam
	local across = half + L.Size("target") * size + seam   -- the target frame is a little narrower than yours
	local _, small = L.Size("pet")
	small = small * size
	-- The small frames go beside the two big ones, bottoms lined up: your target's target past your target, your pet
	-- past your frame, and your focus above your pet.
	local homes = ours
	Put(homes.player, "BOTTOMRIGHT", "BOTTOM", x - half, y)
	Put(homes.target, "BOTTOMLEFT", "BOTTOM", x + half, y)
	Put(homes.pet, "BOTTOMRIGHT", "BOTTOM", x - out, y)
	Put(homes.focus, "BOTTOMRIGHT", "BOTTOM", x - out, y + small + seam)
	Put(homes.targettarget, "BOTTOMLEFT", "BOTTOM", x + across, y)
	homes.party = PartyHome(x, y + height + P.Lift())
	homes.boss, homes.bossFit = BossHome()
	-- If chat, the meter or the side bars beside the bars are taller than the bars (Shy.Console.Roof), the small frames
	-- go on top of those.
	local roof = docked and Shy.Console.Roof()
	if roof and roof > y - seam + P.HAIR then
		-- Lined up with the inner edge of what they're on.
		local leftEdge, rightEdge = Shy.Console.WingEdges()
		if not leftEdge then leftEdge, rightEdge = x - half - width, x + across - seam end
		Put(homes.pet, "BOTTOMRIGHT", "BOTTOM", leftEdge, roof + seam)
		Put(homes.focus, "BOTTOMRIGHT", "BOTTOM", leftEdge, roof + seam + small + seam)
		Put(homes.targettarget, "BOTTOMLEFT", "BOTTOM", rightEdge, roof + seam)
	end
	return homes
end

-- A box's size on whole screen pixels, from its size in layout units. k: units per layout unit. s: the box's scale.
-- per: pixels per unit.
local function Boxed(width, height, k, s, per)
	return UI.Px(width * k * s, per, 1) / s, UI.Px(height * k * s, per, 1) / s
end

-- Sizes a box and anchors its frames in it. Out of combat only. Sets only what changed, or everything with `all`, and
-- returns whether anything did. What was set last is kept on the box and on each frame, in units of the button's scale:
--   fitW, fitH               size
--   fitS, fitE               the button's scale, and its scale on screen
--   fitTo, fitX, fitY, fitP  anchor
--   owed                     the frame has a new size or scale and must be redrawn (Owed)
-- A party pet is anchored to its owner's cell.
local housed = false   -- the frames are inside their boxes (House)
local SLACK = 0.01     -- the game rounds sizes. This close counts as the same
local function Fit(def, all)
	local box, size = P.boxes[def.kind], T.db.size
	local width, height, spots = Plan(def)
	local small = def.party and 1 or L.Scale(def.kind)
	local s, per = box:GetScale(), UI.Per(UIParent)
	local w, h = Boxed(width, height, size * small, s, per)
	-- With room for the mood ring, right of the pet's frame.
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
	-- A party pet has a frame under its owner's cell if the party's art has one. Otherwise it's a bar at the cell's end.
	local petX, petY, petW, petH
	if def.party then petX, petY, petW, petH = ns.Plate.PetFrame() end
	for i, key in ipairs(def.keys) do
		local frame = F.byKey[key]
		local button, spot = frame.button, spots[key]
		if all or frame.fitS ~= wears then
			frame.fitS, told = wears, true
			button:SetScale(wears)
		end
		local bw, bh
		if def.party then bw, bh = L.Size(frame.kind) else bw, bh = w * s / scale, h * s / scale end
		if def.column then
			-- The box holds them all. A frame's height and the distance to the next are whole pixels.
			bh = UI.Px(select(2, L.Size(def.kind)) * scale, per, 1) / scale
			if i > 1 then spot[2] = (i - 1) * UI.Px(spot[2] / (i - 1) * scale, per) / scale end
		end
		if petX and frame.kind == "partypet" then bw, bh = petW, petH end
		if all or frame.fitW ~= bw or frame.fitH ~= bh or frame.fitE ~= scale then
			frame.fitW, frame.fitH, frame.fitE, frame.owed, told = bw, bh, scale, true, true
			button:SetSize(bw, bh)
		end
		-- Offsets are in the button's scale, so in layout units.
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

-- Redraws the frames Fit resized or rescaled. Hidden ones redraw when they show (F.Draw).
local function Owed()
	for _, frame in ipairs(F.list) do
		if frame.owed then
			frame.owed = nil
			F.Draw(frame)
		end
	end
end

-- Updates the party's frames for the people in them. Those Fit resized are laid out again, or all of them with `whole`.
-- The rest only get new contents (F.Fill).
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

-- Moves the frames into their boxes for Edit Mode, and out again after. Their size on screen stays the same. Out of
-- combat only. on: true or false to force it, nil to follow Edit Mode.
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

-- Takes the frames out of their boxes as combat starts, before the game locks them (ShyFrames.lua).
function P.Out()
	if housed then House(false) end
end

-- After combat (ShyFrames.lua): puts them back in if Edit Mode is still open.
function P.House()
	House()
end

-- Splits a saved gameAt string into its part for each kind of frame.
local function Places(at)
	local out = {}
	for part in at:sub(#P.GAME_AT + 1):gmatch("[^,]+") do
		local kind = part:match("^(%S+)")
		if kind and not out[kind] then out[kind] = part end
	end
	return out
end

-- The game frames each home is worked out from (GameHomes). Default: the frame of the same kind.
P.FOLLOWS = { pet = { "pet", "player" }, focus = { "focus", "player" }, targettarget = { "target" } }

-- Forgets the position you gave a box when the game frame its home comes from has moved in the Edit Mode layout. The
-- other boxes keep theirs. Without an earlier record every box is reset.
-- Each layout is compared with its record in gamePlaces, since your positions come back with it when you return to it. A
-- layout seen for the first time is only recorded: the positions saved for it are the ones you gave it.
local function GiveWay(homes)
	local at = homes.game and homes.gameAt
	if not at then return end
	local places, key = T.db.gamePlaces, gamed.key
	-- The layout changes before the saved positions do, for example in combat. Those belong to the old one then.
	if key and Shy.core.db.layoutKey and key ~= Shy.core.db.layoutKey then return end
	-- Gamepad mode turns on or off before its layout does.
	local row = Shy.Layouts and Shy.Layouts.Active()
	if row and not row.usable then return end
	local was = T.db.gameAt
	if key then was, places[key] = places[key] or at, at end
	T.db.gameAt = at
	if was == at then return end
	-- An older save, without the prefix, can't be compared. Reset nothing.
	if type(was) == "string" and was:sub(1, #P.GAME_AT) ~= P.GAME_AT then return end
	local old, now = type(was) == "string" and Places(was) or {}, Places(at)
	-- Another resolution or UI scale changes every number without the layout moving anything. A save from before the size
	-- was recorded has no old.screen.
	if old.screen and old.screen ~= now.screen then return end
	for kind, box in pairs(P.boxes) do
		local moved = was == nil
		for _, of in ipairs(P.FOLLOWS[kind] or { kind }) do
			if old[of] ~= now[of] then moved = true end
		end
		if moved and HUD.IsPlaced(box) then HUD.Forget(box) end
	end
end

-- How P.Home last placed the boxes. kind: "game" if by GameHomes, "written" if ShyDock's layout has fixed places, else
-- "planned". wedged: they're on the bars' housing.
local stood = {}

-- Gives a box its home, if it doesn't have the same one already. SHY_COCKPIT fires often in combat, mostly with nothing
-- to move.
local given = {}   -- by kind: the home's four values, `fit` (the scale), and `at` (the table HUD.SetHome got)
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
	-- A copy, because HUD.SetHome keeps the table and ours are reused.
	HUD.SetHome(box, at and { at[1], at[2], at[3], at[4] }, fit)
	was.at = box.defaultPoint
end

-- Frames with their home on the bars move with them. HUD.GoesWith stops the bars from docking to those frames, or each
-- would move the other.
local function Follows()
	local on = not RoleHomes() and Shy.Console.Housing() ~= nil
	local bars = on and HUD.Docks and HUD.Docks.Piece("bar1") or nil
	for kind, box in pairs(P.boxes) do HUD.GoesWith(box, kind ~= "party" and kind ~= "boss" and bars or nil) end
	stood.wedged = on
end

-- A box's left, bottom, right and top in UIParent units, or nil before it has a place.
function P.Edges(box)
	local l, b, w, h = box:GetRect()
	if not h then return nil end
	local k = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * k, b * k, (l + w) * k, (b + h) * k
end

-- Which side of your pet's frame its hawks go on (Totems.lua). reach: the room they need, in UIParent units. Returns:
--   "top"     on the bars' housing, where chat is at the frame's outer end
--   "inner"   if the screen ends at the outer end, or if only the inner end is in line with your frame
--   "outer"   otherwise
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

-- Puts each box at its home, at the scale GameHomes gives all but the party (homes.fit). Then redraws the frames that
-- were resized (Owed), unless `later`: the caller does it.
local before = {}   -- by kind: the box's scale, width and height before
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
	stood.kind = homes.game and "game" or homes.written and "written" or "planned"
	for kind, box in pairs(P.boxes) do Give(kind, box, homes[kind], FitOf(homes, kind)) end
	Follows()
	-- A new scale changes a box's size on whole pixels (Fit, here or from the SetScale hook). Whole used the old size,
	-- so place the boxes again.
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
			for kind, box in pairs(P.boxes) do Give(kind, box, homes[kind], FitOf(homes, kind)) end
			Follows()
		end
		if not later then Owed() end
	end
	GiveWay(homes)
	if ns.Totems then ns.Totems.Fit() end
end

-- The cockpit (ShyDock's panel under your character) came, went or moved, and ShyDock plans the frames around it.
-- Written homes, and homes from the game's layout, don't depend on it.
local function Moved()
	local active = Shy.Console.Active()
	if stood.kind == "written" and active or stood.kind == "game" and not active then return end
	if held and HUD.Sizing and HUD.Sizing() then return end
	P.Home()
end

-- Tells the HUD about frames turned on or off since the last call, so Edit Mode shows or hides them.
local switched = {}   -- by kind: whether it was on
local function Switched()
	for _, def in ipairs(BOXES) do
		local box, on = P.boxes[def.kind], T.db.units[def.kind] == true
		if box and switched[def.kind] ~= on then
			if switched[def.kind] ~= nil then HUD.Switched(box) end
			switched[def.kind] = on
		end
	end
end

-- Lays out and redraws only the party, for a new cell size. Out of combat only.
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

-- Updates only the party, after a change in who is in it or in the test party. Out of combat only.
local drawnBy = {}   -- whether the party was last drawn as the healing grid, and with the test party
local function Shuffle()
	drawnBy.sample = ns.TakeSample() and true or false
	Seat()
	-- Whether the box shows depends on your group, so update it even if nothing moved.
	if not Fit(PARTY) then HUD.Update(P.boxes.party) end
	P.Home(true)
	DrawParty()
	Owed()
	Shy:Fire("SHY_FRAMES_FIT", "party")
end

-- Lays out every frame for the settings and the layout in use, and redraws the ones that changed. Out of combat only.
-- all: a setting changed, so redo and redraw everything. alone: with `all`, don't redraw the raid's cells.
local function Lay(all, alone)
	-- These change the sizes every plate is drawn by, so only here, where the buttons are resized too.
	L.MainHeight(T.db.height)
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
	-- ShyBuffs fits its rows to the cells.
	Shy:Fire("SHY_FRAMES_FIT")
end

-- Lays out and redraws everything, now or after combat. Returns whether it ran now. alone: if it runs now, the caller
-- redraws the raid's cells.
function P.Apply(alone)
	Switched()
	local now = not InCombatLockdown()
	return ns.AfterCombat("place", function() Lay(true, alone and now) end)
end

local function Relaid()
	ns.AfterCombat("place-lay", Lay)
end

-- Call it when your group, a role or the test party may have changed. Lays out the party again if that moves anyone, now
-- or after combat.
function P.Reseat()
	local change = Reseated()
	if change == "seats" then
		ns.AfterCombat("place-seats", Shuffle)
	elseif change then
		Relaid()
	end
end

-- A cell size in whole units, within the limits for this kind of cell.
local function Within(width, height)
	local least, most = L.CELL_LEAST[L.UNITS.party.layout], L.CELL_MOST
	return math.floor(math.max(least[1], math.min(most[1], width)) + 0.5), math.floor(math.max(least[2], math.min(most[2], height)) + 0.5)
end

-- Saves a party cell size for the kind of cell in use, and lays the party out again, now or after combat.
function P.SetCell(width, height)
	width, height = Within(width, height)
	local kept = HUD.Act.Keep(P.boxes.party)
	kept.w, kept.h, kept.cell = width, height, L.UNITS.party.layout
	ns.AfterCombat("party-cell", Relay)
end

-- Resizes the party's cells and the box around them during a drag. Everything else stays as Plan laid it out (`laid`).
-- s: the drag (`held`). Out of combat only.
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
		local pet = plate and plate.trim and frame.pet   -- only while they have a pet (Plate:PetTrim)
		if pet and petX then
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

-- Resizes the party while you drag a handle of its box (`shape` in Shy.HUD.Grip). The cells share how much the box grew
-- since the press, and change a whole unit at a time. The size is saved on release. Does nothing in combat.
local function Reshape(wider, taller, phase, point)
	local box = P.boxes.party
	if phase == "start" then
		held = nil
		if InCombatLockdown() then return end
		local width, height = L.Size("party")
		local across, down = Cells()
		-- Read once, because a step runs every frame.
		held = { w = width, h = height, across = across, down = down, hold = HUD.Hold(box, point), placed = HUD.IsPlaced(box),
			role = RoleHomes(), room = Copy(Room()), size = T.db.size, scale = box:GetScale(), per = UI.Per(UIParent) }
		held.w0, held.h0 = Within(width, height)   -- the size of a drag that goes nowhere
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
	if not (free and s.width) then return end   -- it never moved, or combat ended it
	-- Dragged back to the start: save nothing, so the cells stay as planned.
	if width ~= s.w0 or height ~= s.h0 then
		local kept = HUD.Act.Keep(box)
		kept.w, kept.h, kept.cell = width, height, L.UNITS.party.layout
	end
	Relay()
	local placed = s.placed
	if not placed then
		-- Dragged larger than its room, so Relay made the cells smaller again. The place is saved as the player's, too, and
		-- the party keeps this size.
		local w, h = Within(L.Size("party"))
		if w < width or h < height then
			Flow(s, width, height)
			s.hold()
			HUD.Act.Remember(box)
			placed = true
			Relay()
		end
	end
	-- A box you placed keeps the edges the handle didn't move. One at its home stays there.
	if placed then s.hold(true) else HUD.Apply(box) end
end

-- Adds the cells' width and height to the party's panel in Edit Mode. They apply when you let go of the slider, because
-- the panel is beside the frames and would move under the mouse.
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

-- The stance bar is placed by Edit Mode, and an old layout may have it over your frames. You're told once.

-- A frame's left, bottom, right and top in screen units, or nil.
local function Rect(frame)
	local left, bottom, width, height = frame:GetScaledRect()
	if ns.Units.Secret(left, bottom, width, height) or not (left and bottom and width and height) then return nil end
	return left, bottom, left + width, bottom + height
end

function P.Crowded()
	local stance = Shy.Bars.Get("stance")
	if not (stance and stance.frame and stance:Shown()) then return false end
	local left, bottom, right, top = Rect(stance.frame)
	if not left then return false end
	for _, key in ipairs(PAIR) do
		local l, b, r, t = Rect(P.boxes[key])
		-- Over 2 units, because touching edges are normal in our layouts.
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
			-- A click targets the unit, so only a drag brings the box to the front.
			layer = { raiseOnPress = false },
			width = width * T.db.size, height = height * T.db.size,
			point = at,
			shown = function() return T.db.units[def.kind] end,
			switch = {
				get = function() return T.db.units[def.kind] == true end,
				set = function(on) Shy.Settings.Change("Frames", "units." .. def.kind, on and true or false) end,
			},
			empty = def.empty,
			sample = def.party and function() P.Reseat() end or nil,
			-- Handles only in Edit Mode. In play they'd cover the edges of the cells you click.
			grip = def.party and {
				shape = Reshape, corners = "slim",
				points = function() return not HUD.IsUnlocked() and NO_HANDLES or nil end,
				tip = "Drag to make the party's frames wider or taller.",
			} or nil,
			-- For its "When it shows" rule (Shy.Visible). mouse(on): fully faded frames don't take the mouse.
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
		local buttons
		box.parts = function()
			if buttons then return buttons end
			buttons = {}   -- they're all made at login
			for _, frame in ipairs(F.list) do
				if frame.kind == def.kind or (def.party and frame.index) then buttons[#buttons + 1] = frame.button end
			end
			return buttons
		end
		if FitOf(homes, def.kind) then HUD.SetHome(box, at, FitOf(homes, def.kind)) end
		if def.party then
			-- Immersion watches the party's box while the HUD is faded.
			local immersion = Shy.Immersion
			if immersion and immersion.Watch then immersion.Watch("group", box) end
			box.panel = Panel
		end
		-- Edit Mode resizes a box by its scale.
		hooksecurefunc(box, "SetScale", function()
			ns.AfterCombat("fit-" .. def.kind, function() Fit(def) end)
		end)
	end
	GiveWay(homes)
	-- Fires on every change to ShyDock's layout, so this only lays out what changed.
	Shy:On("SHY_CONSOLE", Relaid)
	-- A new look moves the frames. A new color doesn't, unless ShyDock made a new plan with it. It returns the same
	-- table until then.
	local looked = {}
	Shy:On("SHY_THEME", function()
		local theme = Shy.Theme
		local look, stamp = theme.Look(), theme.LookStamp and theme.LookStamp() or false
		local homes = Shy.Console.UnitHomes() or false
		local same = looked.look == look and looked.stamp == stamp and looked.homes == homes
		looked.look, looked.stamp, looked.homes = look, stamp, homes
		if not same then ns.AfterCombat("home", P.Home) end
	end)
	Shy:On("SHY_COCKPIT", function()
		ns.AfterCombat("moved", Moved)
	end)
	-- Another addon of ours was turned off or on. ShyBuffs' icons take room above the frames.
	Shy:On("SHY_SLEPT", function(a) if a ~= T and not T.asleep then P.Apply() end end)
	Shy:On("SHY_JOINED", function() if not T.asleep then P.Apply() end end)
	-- Another Edit Mode layout, or a new screen size or UI scale, which changes how many pixels a unit is. Wait a frame
	-- for the game to place its frames. The events often come together, so this runs once for all of them.
	local screen = CreateFrame("Frame")
	screen:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	screen:RegisterEvent("UI_SCALE_CHANGED")
	screen:RegisterEvent("DISPLAY_SIZE_CHANGED")
	local due = false
	local again = Shy.Clocked("frames: another layout or screen size", function()
		due = false
		P.Apply()
	end)
	screen:SetScript("OnEvent", Shy.Clocked("frames: another layout or screen size", function()
		if due then return end
		due = true
		C_Timer.After(0, again)
	end))
	local roster = CreateFrame("Frame")
	roster:RegisterEvent("GROUP_ROSTER_UPDATE")
	roster:RegisterEvent("PLAYER_ROLES_ASSIGNED")
	roster:SetScript("OnEvent", Shy.Clocked("frames: who is in your group", P.Reseat))
	Shy:On("SHY_ROLE", P.Reseat)
	-- ShyBuffs' row on your focus came or went. It takes room above the focus frame (T:Sizes).
	local focusRow = false
	Shy:On("SHY_BUFFS_ROWS", function()
		local buffs = Shy.addons.Buffs
		local on = buffs and buffs.FocusRow and buffs:FocusRow() or false
		if on == focusRow then return end
		focusRow = on
		if stood.kind == "written" then return end
		ns.AfterCombat("home", P.Home)
	end)
	-- Edit Mode opened or closed. The test party and the party's handles only show in it.
	Shy:On("SHY_HUD_LAYOUT", function()
		ns.AfterCombat("house", House)
		P.Reseat()
		local grip = HUD.Grip and HUD.Grip(P.boxes.party)
		if grip then grip:Follow() end
	end)
	-- Edit Mode is about to close. Take the frames out before their boxes are hidden.
	Shy:On("SHY_HUD_CLOSING", function() ns.AfterCombat("house", House) end)
	-- The saved cell size may have changed: "Reset size", another Edit Mode layout, or a setup that forgets sizes.
	hooksecurefunc(HUD, "Apply", function(box)
		if box ~= P.boxes.party or held then return end
		local w, h = Own()
		if w ~= wornW or h ~= wornH then Relaid() end
	end)
end
