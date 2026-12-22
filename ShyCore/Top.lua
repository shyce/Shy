-- Shy.Top: the column down from the middle of the screen's top edge. What comes up there comes up in
-- one place each, under one another, so no two ever lie over each other: the head, the death recap's line,
-- the waypoint arrow, a group's status, the zone's name as a new area is entered, the level's stats. The way
-- back to the graveyard floats past the head's point (Top.Graveyard).
--
--   Shy.HUD.Create({ ..., top = {
--       order = 30,                          -- lower stands nearer the screen's edge
--       sample = function(parent) end,       -- optional: the piece as a picture, a frame of the box's size
--                                            -- (a preview of the screen draws it; with none it isn't drawn)
--       passing = true,                      -- optional: it comes and goes (drawn faint in a preview)
--       empty = function() end,              -- optional: true while it has nothing to show; it then takes
--                                            -- no room and what stands under it closes up (a preview still
--                                            -- draws it). Its owner calls Shy.Top.Apply() when that changes
--   } })
--   Shy.Top.Plan(drawn, into) -- the column from the top: { { id, title, box, y, x, rel, width, height, scale,
--                         -- sample, passing }, ... } in screen units, y its top edge's distance under the screen's, x
--                         -- the column's middle across from the screen's, rel its top under the column's first
--                         -- piece's. drawn: as a setup leaves it (every piece in its place, nothing of the game's over
--                         -- it). into: a list of the caller's own to fill, its pieces' tables written over (a new
--                         -- one without)
--   Shy.Top.Foot()        -- where the column ends, as a distance under the screen's top (nothing of it stands
--                         -- there while it is Moved)
--   Shy.Top.Moved()       -- the player put the head somewhere else: the whole column stands there with it
--   Shy.Top.Up()          -- the column is turned over its head: the head stands in the screen's lower half, and the
--                         -- rest stands over it (bus SHY_TOP_TURNED (up) when that changes)
--   Shy.Top.Apply()       -- arranges again
--   Shy.Top.Look(id, picture, width, height)   -- the game's piece drawn by an addon of ours:
--                         -- its picture and size stand for it; Shy.Top.Look(id) gives the game's back
--
-- The column is one piece, led by the head (the notices' circle and plate, `top = { head = true }`). The rest
-- are part of it (HUD.Lead): no handle, place, size or lock of their own. Dragging the head, or any piece of
-- it, moves the whole column; sized, all of it takes the head's size. In layout mode the head's mover lies
-- over the whole column. Without a head each piece is a place of its own: dragged out of the column the rest
-- close up, and let go of near its place it is the column's again.
-- The head knows which half of the screen it stands in (HUD.Turns, its middle against the screen's, measured as you
-- drag it). In the top half the column hangs down from it; in the lower half it turns over: the head stays where it is
-- and the rest stands over it, the nearest first, the drawer growing up out of the plate.
-- All of it stands on the head's layer, the one every piece does (HUD.Create's): every window stands over it.
-- A piece keeps its place whether it shows or not, so nothing moves because something else came up. The
-- game's own widgets at the top (a battleground's score) stand over the column while any show.
--
-- A piece whoever arranges the screen has given a home of their own (a box docked in a deck, a stack by
-- the chat) is theirs for as long: it is out of the column and takes no room in it, and is the column's
-- again once it is handed back the place it had. So is one whose content another piece shows (`away`).
--
-- The game's zone name shows and hides itself, so it stands on a box of ours that is seen in layout mode
-- only, holding a picture of it: game.zone.

local Shy = Shy
local HUD, UI, Theme, Skin = Shy.HUD, Shy.UI, Shy.Theme, Shy.Skin
local C = UI.colors
-- What a piece of the column was made with (`top`), as HUD.Create keeps it; nil for every other box.
local Of = HUD.TopOf

local Top = {}
Shy.Top = Top

local EDGE = 4    -- between the column and the screen's top edge, or the game's widgets there
local SEAM = Shy.HUD.SEAM    -- between two pieces
Top.SEAM = SEAM
local ZONE = { w = 420, h = 84, line = 32 }    -- room for the zone's name, whose land it is and the area; a line of the name

local gave = setmetatable({}, { __mode = "k" })     -- box -> the home the column last gave it
local at = setmetatable({}, { __mode = "k" })       -- box -> { pos, base }: where it was planned last (Apply)
local theirs = setmetatable({}, { __mode = "k" })   -- box -> true while another arranger's home has it
local giving = false                                 -- inside Top.Apply: a home set now is the column's own

local function Same(a, b)
	return a ~= nil and b ~= nil and a[1] == b[1] and a[2] == b[2] and math.abs(a[3] - b[3]) < 0.01 and math.abs(a[4] - b[4]) < 0.01
end

local Soon, Widen      -- (defined below: "Next frame, once" and "One width")
local Lead, Cover      -- (defined below: "One piece")
local Under, Indent    -- (defined below, "The drawer": the room a piece leaves under it; how far one in it is set in)
local Layer            -- (defined below, "The drawer": it stands on the head's layer)
local Relay            -- (defined below, "The tray": every tray lays its cells again)
-- The drawer under the head (below, "The drawer"): the pieces hanging in it, the head it hangs from while it
-- stands, and the last piece in it.
local wrapping = setmetatable({}, { __mode = "k" })
local headBox, lastBox
-- Notifications tray (shy.top.tray): holds wrapped notification rows (Death recap, Group, Timers, Messages)
-- as a real HUD piece docked to the Head by default via Shy.HUD, and freely splittable / re-dockable in Edit Mode.
local TRAY = {
	pool = {}, items = {}, inside = {}, offsets = setmetatable({}, { __mode = "k" }),
	count = 0, real = 0, need = 0, tall = 0, want = 0, cellWide = 0,
	box = nil, house = nil, lid = nil, sample = nil,
	fitting = false, laying = false, vert = nil, side = nil, wasHanging = false,
	ALIGN = {
		{ value = "CENTER", text = "Center outwards" },
		{ value = "LEFT", text = "Left to right" },
		{ value = "RIGHT", text = "Right to left" },
		{ value = "auto", text = "Auto" },
	},
	GROW = {
		{ value = "auto", text = "Auto" },
		{ value = "DOWN", text = "Down" },
		{ value = "UP", text = "Up" },
	},
}
-- Where the column hangs from now (Apply): its head, which leads it; the column's middle across from the screen's;
-- `base`, what a piece's place (pos) is measured down from; `home`, how far under the screen's top the head stands
-- at home; `up`, turned over its head.
local column = { x = 0, base = 0, home = 0, up = false }
local watched = setmetatable({}, { __mode = "k" })

-- A piece coming or going makes room or gives it back: the column is arranged again the next frame.
local function Watch(frame)
	if watched[frame] then return end
	watched[frame] = true
	frame:HookScript("OnShow", function() Soon() end)
	frame:HookScript("OnHide", function() Soon() end)
end

-- Where a piece stands among the others: by its order, but what hangs in the head's drawer stands right under the
-- head, in its own order there, before anything else the column holds (the drawer is one piece with the head).
local function Rank(box)
	local h = headBox or TRAY.Head()
	if h and box ~= h and (wrapping[box] or (Of(box) and Of(box).wrap and not Of(box).head)) then
		return Of(h).order + Of(box).order / 1000
	end
	return Of(box).order
end

-- What arranging the column works in, kept: it runs at every change, and makes nothing of its own each time.
-- (Each asker has its own list: one may ask while another's is still read.)
local S = { lead = {}, wrap = {}, plan = {}, applied = {}, inside = {}, now = {}, takes = {}, foot = {}, footMembers = {},
	topBoxes = {}, topDirty = true, topCount = -1 }

local function CollectTop(box)
	if not box.foreign and Of(box) then S.topBoxes[#S.topBoxes + 1] = box end
end

local function SyncTopBoxes()
	local count = HUD.Count and HUD.Count() or -1
	if not S.topDirty and count == S.topCount then return end
	S.topDirty, S.topCount = false, count
	TRAY.headChecked = false
	S.footDirty = true
	wipe(S.topBoxes)
	HUD.Each(CollectTop)
end

local function Gather(box)
	if box.foreign or theirs[box] or box.docked then return end
	local top = Of(box)
	if not top or (box.awayFn ~= nil and box.awayFn() == true) then return end
	if top.head then TRAY.head = box end
	if top.wrap and not top.head and TRAY.Head() ~= nil then
		Watch(box)
		if S.trayFilling then S.trayFilling[#S.trayFilling + 1] = box end
		if S.planAll and S.filling then S.filling[#S.filling + 1] = box end
		return
	end
	local list = S.filling
	if list then list[#list + 1] = box end
	Watch(box)
end
local function ByRank(a, b) return Rank(a) < Rank(b) end

-- The boxes standing in the column, from the top, into `list` (a new one where none is given).
local function Members(list)
	list = list or {}
	wipe(list)
	SyncTopBoxes()
	local was = S.filling
	S.filling = list
	local topBoxes = S.topBoxes
	for i = 1, #topBoxes do Gather(topBoxes[i]) end
	S.filling = was
	local n = #list
	if n > 1 then
		local sorted = true
		local prev = Rank(list[1])
		for i = 2, n do
			local r = Rank(list[i])
			if r < prev then sorted = false break end
			prev = r
		end
		if not sorted then table.sort(list, ByRank) end
	end
	return list
end

local function Empty(box)
	local top = Of(box)
	return top.empty ~= nil and top.empty() == true
end

-- A piece takes room only while it shows: its own word (`empty`), else the game's frame standing on it, else its
-- box. In Edit Mode, while it is traced there: play draws it, or it was asked for.
local function Showing(box)
	if HUD.IsUnlocked() then return box.traced == true end
	local top = Of(box)
	if top.empty then return not Empty(box) end
	local game = top.game
	if game then
		for _, frame in ipairs(game) do
			if frame:IsShown() then return true end
		end
		return false
	end
	return box:IsShown()
end

-- Where the column begins under the screen's top edge: under the bars stacked on that edge (HUD.Stacked), and under
-- the game's widgets there, whichever reaches lower.
local function Start()
	local start = HUD.Stacked(HUD.ScreenEdge("top"), "BOTTOM") + EDGE
	local widgets = UIWidgetTopCenterContainerFrame
	if widgets:IsShown() and widgets:HasAnyWidgetsShowing() then
		local bottom = widgets:GetBottom()
		if bottom and not issecretvalue(bottom) then
			start = math.max(start, UIParent:GetHeight() - bottom * widgets:GetEffectiveScale() / UIParent:GetEffectiveScale() + EDGE)
		end
	end
	return start
end

local function HeadOf(list)
	for _, box in ipairs(list) do
		if Of(box).head then return box end
	end
end

-- The head stands where the player put it (placed free or docked to another piece): the column hangs from there.
local function Moved(head)
	return head ~= nil and (HUD.IsPlaced(head) or HUD.Docked(head) ~= nil)
end

function Top.Moved()
	return Moved(column.head)
end

-- Where the column hangs from: its middle across from the screen's, and its first piece's top under the screen's
-- top. At home, the top's middle, under the game's widgets there. With the head put elsewhere, the head's top
-- stands where it was put (`rel` under the first piece's) and the rest under it.
local function Origin(head, rel)
	if Moved(head) then
		local left, bottom, width, height = head:GetLeft(), head:GetBottom(), head:GetWidth(), head:GetHeight()
		if left and bottom and width and height and not (issecretvalue(left) or issecretvalue(bottom)) then
			local k = head:GetEffectiveScale() / UIParent:GetEffectiveScale()
			return (left + width / 2) * k - UIParent:GetWidth() / 2, UIParent:GetHeight() - (bottom + height) * k - rel
		end
	end
	return 0, Start()
end

-- Turned over its head: what stands after the head stands over it instead, the nearest first, and what stands before
-- it under it, each as far from the next as it would be the other way (Under, from its other side). The head keeps
-- its place.
local function Overturn(list, takes, at)
	local head = list[at]
	local top, gap = head.rel, Under(head.box, true)
	for i = at + 1, #list do
		local piece = list[i]
		piece.rel = top - gap - piece.height
		if takes[i] then top, gap = piece.rel, Under(piece.box, true) end
	end
	local foot = head.rel + head.height
	for i = at - 1, 1, -1 do
		local piece = list[i]
		piece.rel = foot + Under(piece.box, true)
		if takes[i] then foot = piece.rel + piece.height end
	end
end

-- The plan into `list`, its pieces' tables kept and written over (Apply's own), or a new one (Top.Plan).
local function PlanInto(list, members, drawn)
	members = Members(members)
	local head = HeadOf(members)
	local up = false
	if not drawn and head ~= nil then
		local hg = Shy.core and Shy.core.db and Shy.core.db.headGrow
		if hg == "UP" then
			up = true
		elseif hg == "DOWN" then
			up = false
		else
			up = (Moved(head) or HUD.IsDragging(head)) and HUD.TurnedUp(head)
		end
	end
	local takes, y, headAt, at = S.takes, 0, 0, nil
	if not drawn then wipe(takes) end
	local n = #members
	for i = 1, n do
		local box = members[i]
		local scale = box:GetScale()
		local height = box:GetHeight() * scale
		if box == head then headAt, at = y, i end
		local piece = list[i]
		if not piece then
			piece = {}
			list[i] = piece
		end
		piece.id, piece.title, piece.box, piece.rel, piece.width, piece.height = box.id, box.title, box, y, box:GetWidth() * scale, height
		local top = Of(box)
		piece.scale, piece.sample, piece.passing = scale, top.sample, top.passing
		if drawn then
			y = y + height + SEAM
		else
			-- A piece the player has elsewhere takes no room: its place is kept for it, where it would stand. (The head
			-- always takes its room: the column goes where it goes.) Nor does one with nothing to show now: what
			-- stands under it closes up (and glides, Apply).
			local take = Showing(box) and (box == head or not HUD.IsPlaced(box))
			takes[i] = take
			if take then y = y + height + Under(box) end
		end
	end
	for i = #list, n + 1, -1 do list[i] = nil end
	if up then Overturn(list, takes, at) end
	local x, start = 0, EDGE
	if not drawn then x, start = Origin(head, headAt) end
	for i = 1, n do
		local piece = list[i]
		piece.x, piece.y = x, start + piece.rel
	end
	return list, head, headAt, up
end

-- (A caller's list keeps its own list of members, filled again each time.)
S.membersOf = setmetatable({}, { __mode = "k" })
function Top.Plan(drawn, into)
	local was = S.planAll
	S.planAll = true
	local out
	if not into then
		out = PlanInto({}, nil, drawn)
	else
		local members = S.membersOf[into]
		if not members then
			members = {}
			S.membersOf[into] = members
		end
		out = PlanInto(into, members, drawn)
	end
	S.planAll = was
	return out
end

function Top.Up()
	return column.up
end

-- Where the column ends: how far under the screen's top the next piece would begin. For what stands
-- under the column without being a piece of it (a frame of the game's whose height is its own to change:
-- ShyDock seats an encounter's bar there).
function Top.Foot()
	local foot = Start()
	if Top.Moved() then return foot end
	local fresh = not S.footDirty and #S.applied > 0 and S.topCount == (HUD.Count and HUD.Count() or -1)
	local plan = fresh and S.applied or PlanInto(S.foot, S.footMembers)
	for i = 1, #plan do
		local piece = plan[i]
		local b = piece.box
		if Showing(b) and not HUD.IsPlaced(b) then foot = math.max(foot, piece.y + piece.height + Under(b)) end
	end
	if TRAY.wasShown and TRAY.box and TRAY.box:IsShown() and TRAY.DockedVertical() and HUD.Docked(TRAY.box) == "BOTTOM" then
		local bottom = TRAY.box:GetBottom()
		if bottom and not issecretvalue(bottom) then
			local k = TRAY.box:GetEffectiveScale() / UIParent:GetEffectiveScale()
			foot = math.max(foot, UIParent:GetHeight() - bottom * k + Top.SEAM)
		end
	end
	return foot
end

-- A piece whose place changes while it shows glides there (GLIDE seconds, easing out); in a fight, or
-- unseen, it is put there at once.
local GLIDE = 0.2
local gliding = setmetatable({}, { __mode = "k" })   -- box -> { from, to, at } (distances under the top)
local glider

-- A piece's home, `pos` under the column's base: on the column's axis, set in as far as the head's drawer sets it,
-- at the head's size. The head's own home is its place at the top, wherever the player has it: let go of near
-- there, it goes home.
local function Home(box, pos)
	local _, shift = Indent(box)
	local x, y, scale = column.x, column.base + pos, nil
	if box == column.head and Moved(box) then
		x, y = 0, column.home
	elseif box.leader then
		scale = box.leader:GetScale()
	end
	-- (The home it was given last, while it is the same one: no new table for a piece that stays.)
	local px, home = x + shift * (scale or 1), gave[box]
	if not (home and home[3] == px and home[4] == -y) then
		home = { "TOP", "TOP", px, -y }
		gave[box] = home
	end
	giving = true
	if not Same(box.defaultPoint, home) or box.givenScale ~= scale then HUD.SetHome(box, home, scale) end
	giving = false
end

local function Along(g, now)
	local u = math.min(1, (now - g.at) / GLIDE)
	return g.from + (g.to - g.from) * (1 - (1 - u) ^ 3), u
end

local Glide
Glide = Shy.Clocked("top: pieces gliding", function()
	local now, any = GetTime(), false
	local quiet = InCombatLockdown()
	for box, g in pairs(gliding) do
		if theirs[box] or box.docked then
			gliding[box] = nil
		else
			local y, u = Along(g, now)
			if quiet then y, u = g.to, 1 end
			Home(box, y)
			if u >= 1 then gliding[box] = nil else any = true end
		end
	end
	if not any then glider:SetScript("OnUpdate", nil) end
end)

-- Every piece on its way is put where it is going (tests; drawings of the screen).
function Top.Settle()
	for box, g in pairs(gliding) do
		gliding[box] = nil
		Home(box, g.to)
	end
	if Top.Follow then Top.Follow(true) end   -- (and the drawer round what hangs)
end

local FOLD = 8                 -- a piece coming in folds down into its place from this far over it
local wasUp = setmetatable({}, { __mode = "k" })
local arranging, again = false, false

-- In hand, what the head leads hangs from it (HUD.Attach, for the engine to move them as one): each hung again where
-- the plan has it now, under the head or over it.
local function Rehang(plan, head, headAt)
	for _, piece in ipairs(plan) do
		local box = piece.box
		if box ~= head and box.leader == head then
			local _, shift = Indent(box)
			local k = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
			HUD.Attach(box, head, "TOP", "TOP", shift * head:GetScale() / k, (headAt - piece.rel) / k)
		end
	end
end

-- Who hangs in the drawer is settled first (a tray lays its cells again as that changes), so every piece is planned
-- at the size it has now. Asked again while it runs (a tray sized), it runs once more the next frame.
function Top.Apply()
	if arranging then
		again = true
		return
	end
	arranging = true
	if TRAY.Sync then TRAY.Sync() end
	Lead()
	Widen()
	if Top.Wrap then Top.Wrap() end
	if TRAY.Lay then TRAY.Lay() end
	local now, quiet = GetTime(), InCombatLockdown()
	local plan, head, headAt, up = PlanInto(S.applied, S.plan)
	S.footDirty = false
	-- Measured from the screen's top while the column is at home (the game's widgets push it down, and it glides),
	-- from the column's own top while the head is elsewhere (dragged, it moves as one).
	local moved = Moved(head)
	local turned = up ~= column.up
	column.head, column.home, column.up = head, Start() + headAt, up
	column.x = moved and plan[1] and plan[1].x or 0
	column.base = moved and plan[1] and plan[1].y - plan[1].rel or 0
	for _, piece in ipairs(plan) do
		local box = piece.box
		local pos = piece.y - column.base
		local kept, g = at[box], gliding[box]
		local was = kept and kept.pos
		-- (Planned from another base: the column was moved, or put back. It stands there at once.)
		if kept and math.abs(kept.base - column.base) > 0.01 then was, g, gliding[box] = nil, nil, nil end
		if kept then kept.pos, kept.base = pos, column.base else at[box] = { pos = pos, base = column.base } end
		local up = Showing(box)
		local arriving = up and wasUp[box] == false
		wasUp[box] = up
		-- (What hangs in the drawer comes with the drawer, which slides out under it: it never folds down over the head.)
		if arriving and was and not quiet and not HUD.IsUnlocked() and not Top.Hung(box) then
			-- (Folds down out of the piece over it, as a hover's foot comes down; turned, up out of the one under it.)
			local from = column.up and pos + FOLD or pos - FOLD
			gliding[box] = { from = from, to = pos, at = now }
			Home(box, from)
			glider = glider or CreateFrame("Frame")
			glider:SetScript("OnUpdate", Glide)
		elseif g and math.abs(g.to - pos) < 0.01 then
			-- (Already on its way there.)
		elseif was and not quiet and box:IsVisible() and math.abs(was - pos) > 0.5 then
			gliding[box] = { from = g and Along(g, now) or was, to = pos, at = now }
			glider = glider or CreateFrame("Frame")
			glider:SetScript("OnUpdate", Glide)
		else
			gliding[box] = nil
			Home(box, pos)
		end
	end
	Cover(plan, head)
	if head then
		Layer(head)
		-- (Dragged across the screen's middle, the column turns in your hand.)
		if HUD.IsDragging(head) then Rehang(plan, head, headAt) end
	end
	-- Turned: every tray is laid again (what opens out of one opens the other way) and the head lays its own list,
	-- before the drawer is stood round them.
	local trayTurned = false
	if TRAY.box and TRAY.DockedVertical() and not HUD.DockedByHand(TRAY.box) then
		local tg = Shy.core and Shy.core.db and Shy.core.db.trayGrow
		local wantSide
		if tg == "UP" then wantSide = "TOP"
		elseif tg == "DOWN" then wantSide = "BOTTOM"
		else
			wantSide = up and "TOP" or "BOTTOM"
			-- If the head is docked under another piece, keep notifications below the head instead of colliding above.
			if head and HUD.Docked(head) == "BOTTOM" then wantSide = "BOTTOM"
			elseif head and HUD.Docked(head) == "TOP" then wantSide = "TOP" end
		end
		if TRAY.box.dock.side ~= wantSide or HUD.Docked(TRAY.box) ~= wantSide then
			TRAY.box.dock.side = wantSide
			local saved = Shy.core and Shy.core.db and Shy.core.db.hud and Shy.core.db.hud[TRAY.box.id]
			if saved and saved.dock and not saved.dockTo then saved.dock = nil end
			HUD.Apply(TRAY.box)
			trayTurned = true
		end
	end
	if turned then
		Relay()
		Shy:Fire("SHY_TOP_TURNED", up)
	end
	if (turned or trayTurned) and TRAY.Lay then TRAY.Lay() end
	if Top.Follow then Top.Follow() end
	arranging = false
	if again then
		again = false
		Soon()
	end
end

-- Next frame, once: a box made or sized is often touched several times in a frame.
local soon = false
local Arranged = Shy.Clocked("top: the column arranged", function()
	soon = false
	Top.Apply()
end)
function Soon()
	if soon then return end
	soon = true
	C_Timer.After(0, Arranged)
end

-- A home given by anyone else: theirs, unless it is the place the box was made with or the one the column
-- gave it last, which is how an arranger hands a box back.
local function Given(box, point)
	if giving or box.foreign or not Of(box) then return end
	theirs[box] = not (Same(point, box.madePoint) or Same(point, gave[box])) or nil
	if theirs[box] then gliding[box] = nil end
	Soon()
end

-- One piece
-- The head leads every other piece standing in the column (HUD.Lead): a press that drags one drags the head, and
-- the rest are placed from wherever it stands. A piece out of the column (someone else's, or shown elsewhere) is
-- its own again. Without a head in the column, each piece is.
-- Which way it hangs is the core's turn (HUD.Turns): the column hangs no further under the head than the screen's
-- middle, measured from the head's middle, so it turns over the head as that crosses the screen's. Measured as the
-- head is dragged; told on the bus the moment it turns (below).
local turns = setmetatable({}, { __mode = "k" })
local function Half(head)
	local k = head:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return (UIParent:GetHeight() - head:GetHeight() * k) / 2
end

local function Led(box)
	if Of(box) and not box.foreign then
		if TRAY.inside[box] then
			HUD.Lead(box, TRAY.box)
		else
			HUD.Lead(box, S.inside[box] and S.head or nil)
		end
	end
end

function Lead()
	local members = Members(S.lead)
	local head = HeadOf(members)
	local inside = S.inside
	wipe(inside)
	for _, box in ipairs(members) do inside[box] = true end
	S.head = head
	HUD.Each(Led)
	S.head = nil
	if head and not turns[head] then
		turns[head] = true
		HUD.Turns(head, head, function() return Half(head) end)
		Top.AttachHeadPanel(head)
	end
end

-- In layout mode the column is the head's: its mover lies over all of it, and what lines up with the column lines
-- up with all of it (HUD.Cover). The cover hangs from the head's top, so it goes where the head goes.
local cover, covering
function Cover(plan, head)
	if covering and covering ~= head then HUD.Cover(covering, covering) end
	covering = head
	if not head then return end
	if not cover then
		cover = CreateFrame("Frame", nil, UIParent)
		cover:EnableMouse(false)
	end
	if head.cover ~= cover then HUD.Cover(head, cover) end
	local top, foot, wide, headTop = nil, nil, head:GetWidth() * head:GetScale(), nil
	for _, piece in ipairs(plan) do
		if piece.box == head then headTop = piece.y end
		if piece.box == head or Showing(piece.box) then
			top = math.min(top or piece.y, piece.y)
			foot = math.max(foot or 0, piece.y + piece.height)
			wide = math.max(wide, piece.width)
		end
	end
	if not (top and headTop) then return end
	cover:ClearAllPoints()
	cover:SetPoint("TOP", head, "TOP", 0, headTop - top)
	cover:SetSize(wide, math.max(1, foot - top))
end

-- One width
-- Every plate in the column is as wide as the widest needs to be, and each stands with its ring's middle
-- under the head's circle's middle (SPINE in from its box's left), so the column reads as one piece:
--   Top.Want(box, plate)   -- the plate width (from its ring's middle to its point) this piece's words need
--                             (a tray's: its box's width, which Top.Tray asks for it)
--   Top.Width()            -- the width every plate is laid at: the widest want of the pieces showing
--   Top.SPINE              -- where a ring's middle stands in from its box's left: a box is the plate and
--                             SPINE either side, so the plate stands on the axis
-- Bus: SHY_TOP_WIDTH (width) when it changes; every piece lays itself out again then.
Top.SPINE = 23
local wants = setmetatable({}, { __mode = "k" })
local width = 0

function Widen()
	local most = 0
	for box, want in pairs(wants) do
		if Of(box) and not theirs[box] and not box.docked and not TRAY.inside[box] and Showing(box)
			and (box == column.head or not HUD.IsPlaced(box))
			and not (box.awayFn ~= nil and box.awayFn() == true) then
			most = math.max(most, want + (Indent(box)))
		end
	end
	if TRAY.want and TRAY.want > 0 and TRAY.DockedVertical() then
		most = math.max(most, TRAY.want)
	end
	most = 2 * math.ceil(most / 2)
	if most ~= width then
		width = most
		Shy:Fire("SHY_TOP_WIDTH", width)
		Relay()   -- (every tray's cells are laid at it)
	end
end

function Top.Want(box, plate)
	if wants[box] == plate then return end
	wants[box] = plate
	if TRAY.inside[box] then
		if TRAY.Lay and not TRAY.laying then TRAY.Lay() end
	end
	Widen()
end

-- (A piece in the head's drawer is laid narrower, by as much as the drawer sets it in: Top.Width(box). A tray
-- wants its box's width, the others their plate's.)
function Top.Width(box)
	if box and TRAY.inside[box] and TRAY.cellWide > 0 then return TRAY.cellWide end
	if box and (theirs[box] or box.docked or (HUD.IsPlaced(box) and box ~= column.head)) then return 0 end
	return box and width - (Indent(box)) or width
end

-- The column's make
-- What every piece up there is made of, so they read as one (the notices' ribbon, the way back, the
-- mirror timers): the plaque pointed at its ends on a soft shadow at the hovers' strength, the weave kept
-- to it by the plate's mask (pointed at the right end), the steel ring a sign stands in.
--   Top.Make.Plaque(f, tall) -> p (tall: the head's 34 unit plaque, its own art); Shape(f, p, top, from,
--   bare, tall): from `from` to f's right end, pointed at `from` or (bare) begun square behind a ring;
--   Look(p) again on a theme's change
--   Top.Make.Mask(f) (pointed at f's right, TOP under its top), PlateMask(f, tall) (unplaced), Hatch(f, mask,
--   tall), Ring(f) (FACE across)
--   Measures: TALL, TOP (a plaque in a 24 row), POINT (TALL_POINT the tall one's), LIGHT, REACH, RING, FACE,
--   MASK.
--   The soft shadow is in the plaque's own shape, pointed end and all, fading out REACH units past it:
--   Top.Make.Shade(f, tall) -> s; ShadeShape(s, f, top, from, bare, tall) lays it as Shape lays the plaque;
--   ShadeAlpha(s, a). Pieces (PlaqueShade…, two texels a unit, one set a height): End at the point (mirrored
--   for a pointed start), Mid stretched along, Cap for a square start.
local Make = { TALL = 18, TOP = 3, POINT = 8, TALL_HIGH = 34, TALL_POINT = 15, LIGHT = 12, REACH = 6,
	RING = 24, FACE = 29, MASK = 512 }
Top.Make = Make

function Make.Shade(f, tall)
	local suffix = tall and "Tall" or ""
	local s = { point = tall and Make.TALL_POINT or Make.POINT, tall = tall and Make.TALL_HIGH or Make.TALL }
	s.cap = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	s.cap:SetTexture(Shy.MEDIA .. "PlaqueShadeCap" .. suffix)
	s.head = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	s.head:SetTexture(Shy.MEDIA .. "PlaqueShadeEnd" .. suffix)
	s.head:SetTexCoord(1, 0, 0, 1)
	s.mid = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	s.mid:SetTexture(Shy.MEDIA .. "PlaqueShadeMid" .. suffix)
	s.tail = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	s.tail:SetTexture(Shy.MEDIA .. "PlaqueShadeEnd" .. suffix)
	return s
end

-- The shadow under a plaque from `from` to f's right end, its top `top` under f's: pointed at both ends, or
-- (bare) begun square.
function Make.ShadeShape(s, f, top, from, bare)
	local reach, tall = Make.REACH, s.tall
	local high = tall + 2 * reach
	local start = bare and s.cap or s.head
	s.cap:SetShown(bare == true)
	s.head:SetShown(not bare)
	start:ClearAllPoints()
	start:SetSize(bare and 2 * reach or s.point + reach, high)
	start:SetPoint("TOPLEFT", f, "TOPLEFT", from - reach, -top + reach)
	s.tail:ClearAllPoints()
	s.tail:SetSize(s.point + reach, high)
	s.tail:SetPoint("TOPRIGHT", f, "TOPRIGHT", reach, -top + reach)
	s.mid:ClearAllPoints()
	s.mid:SetPoint("TOPLEFT", start, "TOPRIGHT")
	s.mid:SetPoint("BOTTOMRIGHT", s.tail, "BOTTOMLEFT")
end

function Make.ShadeAlpha(s, a)
	s.cap:SetAlpha(a)
	s.head:SetAlpha(a)
	s.mid:SetAlpha(a)
	s.tail:SetAlpha(a)
end

function Make.Plaque(f, tall)
	local p = { point = tall and Make.TALL_POINT or Make.POINT, tall = tall == true }
	local suffix = tall and "Tall" or ""
	p.shade = Make.Shade(f, tall)
	p.head = f:CreateTexture(nil, "BORDER")
	UI.Mipped(p.head, Shy.MEDIA .. "HoverPlaqueEnd" .. suffix)
	p.head:SetTexCoord(1, 0, 0, 1)
	p.tail = f:CreateTexture(nil, "BORDER")
	UI.Mipped(p.tail, Shy.MEDIA .. "HoverPlaqueEnd" .. suffix)
	p.mid = f:CreateTexture(nil, "BORDER")
	UI.Mipped(p.mid, Shy.MEDIA .. "HoverPlaqueMid" .. suffix)
	-- Where the plaque stands (laid by Shape): the rect its housing is fitted to in the other looks.
	Make.Material(f, p, CreateFrame("Frame", nil, f))
	return p
end

function Make.Shape(f, p, top, from, bare, tall)
	tall = tall or Make.TALL
	local point = p.point or Make.POINT
	p.head:SetShown(not bare)
	p.head:ClearAllPoints()
	p.head:SetSize(point, tall)
	p.head:SetPoint("TOPLEFT", f, "TOPLEFT", from, -top)
	p.tail:ClearAllPoints()
	p.tail:SetSize(point, tall)
	p.tail:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -top)
	p.mid:ClearAllPoints()
	p.mid:SetPoint("TOPLEFT", f, "TOPLEFT", from + (bare and 0 or point), -top)
	p.mid:SetPoint("BOTTOMRIGHT", p.tail, "BOTTOMLEFT")
	Make.ShadeShape(p.shade, f, top, from, bare)
	p.area:ClearAllPoints()
	p.area:SetPoint("TOPLEFT", f, "TOPLEFT", from, -top)
	p.area:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, -(top + tall))
	Make.Look(p)
end

-- A plaque is a housing of the look worn, in its mini make (a plate of its kit on the plaque's own frame, under
-- everything its owner lays on it: the look's own frame, face, ornaments and light, smaller and simpler than a
-- window's), fitted to where the plaque stands, square in every look. A plaque its owner
-- draws itself (the zone's name, the arrow's box) names its pieces in p ({ head, mid, tail, shade }, any may be
-- missing, shade one texture or Make.Shade's) and where it stands (`area`, a region).
--   Top.Make.Material(f, p, area) -> p
--   Top.Make.Fill(p, frame)   a fill (Make.Drain, a status bar) laid to the plaque: inside its housing's frame
--   Top.Make.FillIn(p)        left, top, right, bottom: how far inside the plaque that is, for a fill its owner lays
--                             itself (the head's alarm)
local plaques = setmetatable({}, { __mode = "k" })   -- every plaque made
function Make.Material(f, p, area)
	p.owner, p.area, p.kit, p.fills = f, area, Skin.NewKit(), {}
	p.housing = { key = "plaque", panel = true, hud = true, mini = true, brackets = false, fill = C.tip, to = area }
	plaques[p] = true
	return p
end

local function LayFills(p)
	if next(p.fills) == nil then
		p.fillsDirty = nil
		return
	end
	local l, t, r, b = Make.FillIn(p)
	if not p.fillsDirty and p.fl == l and p.ft == t and p.fr == r and p.fb == b then return end
	p.fl, p.ft, p.fr, p.fb, p.fillsDirty = l, t, r, b, nil
	for d in pairs(p.fills) do
		d:ClearAllPoints()
		d:SetPoint("TOPLEFT", p.area, "TOPLEFT", l, -t)
		d:SetPoint("BOTTOMRIGHT", p.area, "BOTTOMRIGHT", -r, b)
	end
end

local function Floor(p)
	if not p.floor then p.floor = p.owner:CreateTexture(nil, "BACKGROUND", nil, 7) end
	UI.LookFloor(p.floor, p.area, UI.LookFillInset())
end

local themed, lastLook, lastStamp = 1, nil, nil
function Make.Refit(p)
	local look, stamp = Theme.Look(), Theme.LookStamp()
	if not p.fillsDirty and p.lookAt == look and p.stampAt == stamp then
		p.dressed = themed
		return
	end
	p.lookAt, p.stampAt, p.dressed = look, stamp, themed
	LayFills(p)
	Floor(p)
end
-- On SHY_THEME, Skin's kit already redresses every plaque's plate at Turns.RANK.first.
-- Top only refits fills and floor when the look or look stamp actually changed, at RANK.piece.
Shy:On("SHY_THEME", function()
	themed = themed + 1
	local look, stamp = Theme.Look(), Theme.LookStamp()
	if look == lastLook and stamp == lastStamp then return end
	lastLook, lastStamp = look, stamp
	local turns = Shy.Turns
	local rank = turns and turns.RANK.piece
	for p in pairs(plaques) do
		if p.wore then
			if turns then
				turns.Seen(p.owner, Make.Refit, p, rank)
			elseif not Shy.WhenSeen(p.owner, p, Make.Refit) then
				Make.Refit(p)
			end
		end
	end
end)

function Make.Fill(p, d)
	p.fills[d] = true
	p.fillsDirty = true
	p.dressed = nil
	Make.Look(p)
end

-- Returns fill insets inside the plaque's frame.
function Make.FillIn(p)
	local l, t, r, b = UI.LookInside(p and p.look)
	local least = UI.LookFillInset()
	return math.max(l, least), math.max(t, least), math.max(r, least), math.max(b, least)
end

-- The drawer
-- The head (its circle and the plate coming off it) is the column's own piece: `top = { head = true, wrap = true }`.
-- What says `top = { wrap = true }` hangs from its plate in one drawer: the look's mini border (its own smaller,
-- simpler make of the plate's frame, `mini`), run up under the plate's foot, set in from the plate's ends and starting
-- clear of the circle. What hangs in it is a tray of cells (below, "The tray"), and the drawer is made to them: a cell
-- runs from the drawer's inner face to its inner face, the first begins under the plate's foot, each stands right on
-- the next and the last stands on the drawer's foot. Nothing in it wears a frame, a ring or room of its own. The
-- pieces in it stand right under the head whatever their order (Rank), the head's own list (`top.hangs`) first of
-- all. The drawer slides out from under the plate as the first cell comes and back as the last goes (at once in a
-- fight). A piece the player has put elsewhere, or someone else arranges (a deck's), is a tray of its own.
-- Turned (Top.Up), all of it is the other way up: the drawer runs down under the plate's top and grows up out of it,
-- the first cell over the plate, each stands on the one under it. Turning puts it there at once.
-- It stands on the head's layer: its housing just under the head, what hangs on the layer every piece stands on.
--   top.foot = function() end    -- the head's: how far over its box's foot its plate's foot stands (the box's units)
--   top.crown = function() end   -- the head's: how far under its box's top its plate's top stands (the box's units)
--   top.hangs = function() end   -- the head's: a frame of its own hanging in the drawer now (its list), or nil
--   Top.Hung(box)         -- whether a piece hangs in the head's drawer
--   Top.Hanging()         -- whether anything does (the drawer stands)
--   Top.Bay()             -- left, right, lip: how far in from the head's plate's ends, and under its foot, a cell
--                         -- in the drawer stands (the head lays its own list by it)
--   Top.Drawer()          -- the drawer's frame while it stands, else nil
-- Bus: SHY_TOP_HUNG (standing) when who hangs in it changes.
local headPlaque                                       -- the head's plate (its tall plaque) while the drawer stands
-- GAP: between the circle and the drawer's side; TUCK: how far it runs in under the plate, at least (its border on the
-- plate's side all under the plate); INSET: how far its right end stands in from the plate's; SLIDE: how quickly its
-- far edge follows what it holds (the share of the way left, a second); NEAR: within this it is there; BORDER: its
-- border where the look says none; LID, SHADE: the plate's shadow on the first cell, how far it falls and how dark it
-- starts; OVER: the shadow's frame level over the head's, over the cells and the head's own list (its rows stand some
-- 30 over the head).
local WRAP = { GAP = 3, TUCK = 4, INSET = 10, SLIDE = 16, NEAR = 0.25, BORDER = 4, LID = 6, SHADE = 0.34, OVER = 40 }
-- { frame, lid, laid = { l, b, r, t }, l, r, fix (the edge under the plate), at (the far edge now), to (where it goes),
-- up, on (the head whose layer it stands on) }
local drawer

local function BoxOf(p)
	if p.box == nil then
		local f = p.owner
		while f and not (f.id and Of(f) and HUD.Find(f.id) == f) do f = f:GetParent() end
		p.box = f or false
	end
	return p.box or nil
end

-- A tray's housing: the look's mini border, the hovers' fill (words stand on it over the world).
function Make.House(f)
	UI.Panel(f, { hud = true, mini = true, brackets = false, line = false, fill = C.tip })
end

-- Where cells stand in a housing: left, top, right, bottom in from its edge, flush with its frame's inside on whole
-- pixels (UI.LookBed). A look whose line stands over them lets them run on under it.
local function Sides(f)
	local h = f.shyLook
	if h then return UI.LookBed(h, UI.Per(f)) end
	return WRAP.BORDER, WRAP.BORDER, WRAP.BORDER, WRAP.BORDER
end

-- Vertical shadow gradient falling from the plate edge onto the first cell (zero allocation).
local function Shade(lid, up)
	if up then
		Shy.Gradient(lid.shade, "VERTICAL", 0, 0, 0, WRAP.SHADE, 0, 0, 0, 0)
	else
		Shy.Gradient(lid.shade, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, WRAP.SHADE)
	end
end

local ColumnInHand
local function FollowStep(elapsed)
	local d = drawer
	if d and elapsed and not d.dirty and d.at == d.to and next(gliding) == nil then
		if not ColumnInHand() then
			d.hx, d.hy = nil, nil
			return false
		end
		local x, y = GetCursorPosition()
		if x == d.hx and y == d.hy then return true end
		d.hx, d.hy = x, y
	end
	return Top.Follow(elapsed)
end

-- The drawer, made on first need (hidden: Follow shows it while something hangs).
local function Drawer()
	if drawer then return drawer end
	local f = CreateFrame("Frame", nil, UIParent)
	f:EnableMouse(false)
	local lid = CreateFrame("Frame", nil, f)
	lid:EnableMouse(false)
	f.shyLineOver = lid
	Make.House(f)
	f:Hide()
	lid.shade = lid:CreateTexture(nil, "OVERLAY")
	lid.shade:SetAllPoints()
	lid.shade:SetColorTexture(1, 1, 1, 1)
	Shade(lid, false)
	drawer = { frame = f, lid = lid, laid = {}, up = false }
	drawer.driver = Shy.Driver(f, "top: the head's drawer", FollowStep)
	return drawer
end

-- The drawer on the head's own layer: its housing a level under the head, so under the plate it slides out from and
-- under the cells it holds; the plate's shadow and the look's line over what hangs. Set as a head first leads (at
-- login, before a window is open: a window comes over what stands on its layer as it opens).
function Layer(head)
	local d = Drawer()
	if d.on == head then return end
	d.on = head
	local strata, level = head:GetFrameStrata(), head:GetFrameLevel()
	d.frame:SetFrameStrata(strata)
	d.frame:SetFrameLevel(math.max(0, level - 1))
	d.lid:SetFrameStrata(strata)
	d.lid:SetFrameLevel(level + WRAP.OVER)
end

-- The drawer's sides (Sides) and its lip, as its frame stands now (a frame may grow with the piece: Heritage's).
-- The lip: under the plate's foot the first cell stands clear of the plate's own frame, as far as the look draws a
-- frame past its piece's edge (UI.LookOut), on whole pixels and never short. A hairline look draws nothing there, and
-- the cell stands on the foot.
-- (Kept until the look, the scale or the drawer's size changes: it is asked at every turn of the column.)
local bed = {}
local function Bed()
	local f = Drawer().frame
	local look, painted, per, own = f.shyLook, Theme.Painted(), UI.Per(UIParent), UI.Per(f)
	local w, h = f:GetWidth(), f:GetHeight()
	if bed.l and bed.look == look and bed.painted == painted and bed.per == per and bed.own == own and bed.w == w and bed.h == h then
		return bed.l, bed.t, bed.r, bed.b, bed.lip
	end
	local l, t, r, b = Sides(f)
	local out = UI.LookOut(look)
	local lip = (out > 0 and per) and math.ceil(out * per - 0.01) / per or math.max(0, out)
	bed.look, bed.painted, bed.per, bed.own, bed.w, bed.h = look, painted, per, own, w, h
	bed.l, bed.t, bed.r, bed.b, bed.lip = l, t, r, b, lip
	return l, t, r, b, lip
end
Shy:On("SHY_THEME", function()
	bed.l = nil
	if drawer and drawer.frame:IsShown() then
		drawer.dirty = true
		drawer.driver:Wake()
	end
end)

local function Lip()
	local _, _, _, _, lip = Bed()
	return lip
end

-- How far the drawer runs in under the plate: its border on the plate's side all under it (its top, or turned its foot).
local function Tuck(up)
	local _, t, _, b = Bed()
	return math.max(WRAP.TUCK, up and b or t)
end

-- The room past the last cell: the drawer's far border (its foot, or turned its top), its frame past it and the seam.
local function Below(up)
	local _, t, _, b, lip = Bed()
	return (up and t or b) + lip + Top.SEAM
end

function Top.Hung(box)
	if box == nil then return false end
	if TRAY.inside[box] then return true end
	return headBox ~= nil and box ~= headBox and wrapping[box] == true
end

-- Whether the drawer stands: something hangs under the head (its own list, or the Notifications tray docked to it).
function Top.Hanging()
	return headBox ~= nil or (TRAY.box ~= nil and TRAY.box:IsShown() and TRAY.DockedVertical())
end

function Top.Bay()
	local l, _, r, _, lip = Bed()
	drawer.bayL, drawer.bayR = l, r   -- (what the column is laid by: Follow lays it again if the frame's sides change)
	return Top.SPINE + WRAP.GAP + l, WRAP.INSET + r, lip
end

-- How far a piece in the drawer is set in: narrower than the head's plate by `less`, its box moved over by `shift`,
-- so its cells stand from the drawer's inner face to its inner face.
function Indent(box)
	if not Top.Hung(box) then return 0, 0 end
	local left, right = Top.Bay()
	return left + right, (left - right) / 2
end

local watchedHangs = setmetatable({}, { __mode = "k" })
local function ColumnBox(box)
	if box == nil then return true end
	return box == headBox or box == column.head or wrapping[box] ~= nil or Of(box) ~= nil
end
function ColumnInHand()
	if not HUD.InHand() then return false end
	if HUD.Sizing and HUD.Sizing() then return true end
	if headBox and HUD.IsDragging(headBox) then return true end
	if column.head and HUD.IsDragging(column.head) then return true end
	for box in pairs(wrapping) do
		if HUD.IsDragging(box) then return true end
	end
	return false
end
local function WakeDrawer()
	if not (drawer and drawer.frame:IsShown()) then return end
	drawer.dirty = true
	drawer.hx, drawer.hy = nil, nil
	drawer.driver:Wake()
end
local function WakeDrawerFor(box)
	if box ~= nil and not ColumnBox(box) then return end
	WakeDrawer()
end
local function HangsChanged()
	Soon()
	WakeDrawer()
end
local function HangsSized()
	WakeDrawer()
end

-- The head's frame of its own hanging in the drawer (its list), while it shows.
local function Hangs(box)
	local fn = box and Of(box).hangs
	local frame = fn and fn()
	if frame and not watchedHangs[frame] and frame.HookScript then
		watchedHangs[frame] = true
		frame:HookScript("OnShow", HangsChanged)
		frame:HookScript("OnHide", HangsChanged)
		frame:HookScript("OnSizeChanged", HangsSized)
	end
	if frame and frame:IsShown() then return frame end
end

-- The room a piece leaves under it: the seam. With the drawer standing, the head leaves its plate's foot and the lip
-- (the first cell begins there, beside the circle's foot) and what hangs of its own; a piece in the drawer none (the
-- next stands right on it), and the last thing in it the drawer's foot and the seam. `up`: the room it leaves over it,
-- the column turned (the head's from its plate's top).
function Under(box, up)
	local extra = 0
	if box == column.head and TRAY.box and TRAY.box:IsShown() and TRAY.DockedVertical() then
		local side = HUD.Docked(TRAY.box)
		if (up and side == "TOP") or (not up and side == "BOTTOM") then
			extra = TRAY.box:GetHeight() * TRAY.box:GetScale() + Top.SEAM
		end
	end
	if not headBox then return Top.SEAM + extra end
	if box == headBox then
		local scale = box:GetScale()
		local hangs = Hangs(box)
		local edge = up and Of(box).crown or Of(box).foot
		local room = Lip() - (edge and edge() or 0) * scale + (hangs and hangs:GetHeight() * scale or 0)
		if lastBox == box then room = room + Below(up) end
		return room + extra
	end
	-- (Under the drawer's foot what comes next stands clear of the drawer's own frame, as the first cell of the plate's.)
	if wrapping[box] then return box == lastBox and Below(up) or 0 end
	return Top.SEAM
end

-- A region's rect in UIParent's units, or nil.
local function RectOf(region)
	local x, y, w, h = region:GetRect()
	if not x or issecretvalue(x) or issecretvalue(w) or not w or w <= 0 or h <= 0 then return end
	local k = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return x * k, y * k, (x + w) * k, (y + h) * k
end

-- How far out what hangs reaches: its lowest foot, or turned its highest top.
local function Reach(far, region, up)
	local _, bottom, _, top = RectOf(region)
	if not bottom then return far end
	if up then return math.max(far or top, top) end
	return math.min(far or bottom, bottom)
end

-- Where the drawer stands, in UIParent's units (nil: nothing in it shows): across, from the circle's edge to the
-- plate's right end less INSET; down, from under the plate's foot to its border under the last cell (turned: up, from
-- under the plate's top to its border over the last cell).
local function Bounds(up)
	local p = headPlaque
	if not (headBox and p and p.owner:IsVisible()) then return end
	local left, foot, right, top = RectOf(p.area)
	if not left then return end
	local far
	for box in pairs(wrapping) do
		if box ~= headBox and box:IsVisible() and box:GetAlpha() > 0.05 then far = Reach(far, box, up) end
	end
	local hangs = Hangs(headBox)
	if hangs and hangs:IsVisible() then far = Reach(far, hangs, up) end
	if not far then return end
	-- (Each side as far out of the cells as the look's frame stands in on it (Bed): the cells meet its inside on
	-- all four sides, the bay's ends being the same measures.)
	local _, t, _, b = Bed()
	left, right = left + Top.SPINE + WRAP.GAP, right - WRAP.INSET
	if up then return left, top - Tuck(true), right, far + t end
	return left, far - b, right, foot + Tuck()
end

-- The shadow's two corners on the drawer's side by the plate, and which way its offset goes.
local LID = { [false] = { "TOPLEFT", "TOPRIGHT", -1 }, [true] = { "BOTTOMLEFT", "BOTTOMRIGHT", 1 } }

-- Tracks what hangs in the head's drawer, sliding its far edge smoothly and resting the driver
-- when settled (neither sliding, gliding, nor in hand).
local function Follow(elapsed)
	if not drawer and not headBox then return false end
	local d = Drawer()
	d.dirty = nil
	local f = d.frame
	local up = column.up
	local now = InCombatLockdown() or elapsed == true
	if d.up ~= up then
		d.up, d.at, d.to, d.fix = up, nil, nil, nil
		wipe(d.laid)
		Shade(d.lid, up)
		now = true
	end
	local l, b, r, t = Bounds(up)
	if l then
		d.l, d.r = l, r
		if up then d.fix, d.to = b, t else d.fix, d.to = t, b end
	elseif not d.fix then
		d.to = nil
		f:Hide()
		return false
	end
	local tuck = Tuck(up)
	local shut = up and d.fix + tuck or d.fix - tuck
	local to = l and d.to or shut
	d.to = to
	local at = d.at or shut
	if now then
		at = to
	elseif elapsed then
		at = at + (to - at) * math.min(1, elapsed * WRAP.SLIDE)
		if math.abs(to - at) < WRAP.NEAR then at = to end
	end
	d.at = at
	if not l and (up and at <= shut or not up and at >= shut) then
		d.at, d.to, d.fix = nil, nil, nil
		wipe(d.laid)
		f:Hide()
		return false
	end
	f:Show()
	local bottom, top = at, d.fix
	if up then bottom, top = d.fix, at end
	local laid = d.laid
	local keepRunning = at ~= to or ColumnInHand() or next(gliding) ~= nil
	if not keepRunning then d.hx, d.hy = nil, nil end
	if laid[1] == d.l and laid[2] == bottom and laid[3] == d.r and laid[4] == top then
		if keepRunning and not elapsed then d.driver:Wake() end
		return keepRunning
	end
	laid[1], laid[2], laid[3], laid[4] = d.l, bottom, d.r, top
	f:ClearAllPoints()
	f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", d.l, bottom)
	f:SetSize(d.r - d.l, math.max(1, top - bottom))
	local bl, bt, br, bb, lip = Bed()
	local down = tuck + lip
	local room = top - bottom - down - (up and bt or bb)
	d.lid:SetShown(room > 0)
	if room > 0 then
		local side = LID[up]
		d.lid:ClearAllPoints()
		d.lid:SetPoint(side[1], f, side[1], bl, side[3] * down)
		d.lid:SetPoint(side[2], f, side[2], -br, side[3] * down)
		d.lid:SetHeight(math.min(WRAP.LID, room))
	end
	if l and at == to and d.bayL and (bl ~= d.bayL or br ~= d.bayR) then
		Relay()
		Widen()
		Soon()
	end
	if keepRunning and not elapsed then d.driver:Wake() end
	return keepRunning
end
Top.Follow = Follow
for _, event in ipairs({ "SHY_HUD_MOVING", "SHY_HUD_SIZING", "SHY_HUD_MOVED" }) do
	Shy:On(event, WakeDrawerFor)
end

-- Who hangs in it: the pieces that say so, in the column's place and showing, under the head wherever it stands;
-- the drawer stands while any does, or the head's own list is open. In layout mode too: the column is one piece
-- there as in play, each piece in it showing what it would say.
local function Wrap()
	local now, head, last, n = S.now, nil, nil, 0
	wipe(now)
	for _, box in ipairs(Members(S.wrap)) do
		if Of(box).wrap and Showing(box) and box:IsShown() then
			if Of(box).head then
				head = box
			elseif not HUD.IsPlaced(box) then
				now[box] = true
				last = box
				n = n + 1
			end
		end
	end
	if not head then
		wipe(now)
		last, n = nil, 0
	end
	if head and (n > 0 or Hangs(head)) then
		now[head] = true
		last = last or head
	else
		wipe(now)
		head, last = nil, nil
	end
	local changed = head ~= headBox
	for box in pairs(wrapping) do if not now[box] then changed = true end end
	for box in pairs(now) do if not wrapping[box] then changed = true end end
	lastBox = last
	if changed then
		wipe(wrapping)
		for box in pairs(now) do wrapping[box] = true end
		headBox, headPlaque = head, nil
		for p in pairs(plaques) do
			if head and p.tall and BoxOf(p) == head then headPlaque = p end
		end
		Relay()    -- (every tray is laid again: in the drawer, or by itself)
		Widen()
		Soon()     -- (and the pieces stood again, set in or back on the axis)
		Shy:Fire("SHY_TOP_HUNG", headBox ~= nil)
	end
end
Top.Wrap = Wrap

function Top.Drawer()
	if TRAY.box and TRAY.box:IsShown() and TRAY.house then return TRAY.house end
	local f = drawer and drawer.frame
	return f and f:IsShown() and f or nil
end

function Top.TrayBox()
	return TRAY.box
end

-- Resolves horizontal anchor ("CENTER", "LEFT", "RIGHT") for a piece. Defaults to "CENTER" (center outwards);
-- "auto" follows which third of the screen the piece stands in.
function Top.ResolveAlign(box, pref)
	if pref == "LEFT" or pref == "RIGHT" or pref == "CENTER" then return pref end
	if pref == "auto" and box and HUD.Stands then
		local across = HUD.Stands(box)
		if across == "LEFT" or across == "RIGHT" or across == "CENTER" then return across end
	end
	return "CENTER"
end

function Top.HeadAlign(head)
	local db = Shy.core and Shy.core.db
	local pref = db and db.headAlign or "CENTER"
	return Top.ResolveAlign(head or TRAY.Head(), pref)
end

function Top.TrayAlign()
	local db = Shy.core and Shy.core.db
	if TRAY.DockedVertical() then
		local tp = db and db.trayAlign
		if tp == "LEFT" or tp == "RIGHT" or tp == "CENTER" then return tp end
		return Top.HeadAlign()
	end
	return Top.ResolveAlign(TRAY.box, db and db.trayAlign or "CENTER")
end

function Top.TrayUp()
	local db = Shy.core and Shy.core.db
	local pref = db and db.trayGrow or "auto"
	if pref == "UP" then return true end
	if pref == "DOWN" then return false end
	if TRAY.DockedVertical() then return HUD.Docked(TRAY.box) == "TOP" end
	if TRAY.box and HUD.Stands then
		local _, _, up = HUD.Stands(TRAY.box)
		if up == "BOTTOM" then return true end
	end
	return false
end

-- Resizes a free/placed box while keeping its chosen anchor corner/center pinned at the exact screen position.
-- Optional oldL/oldB/oldW/oldH let a caller capture geometry before an earlier HUD.Made() call resized the box.
-- Never sets HUD.HeldBy so manual LEFT/RIGHT edge drags in Grip.lua move only the dragged edge and snap cleanly.
function Top.ResizeAnchored(box, newW, newH, align, up, oldL, oldB, oldW, oldH)
	if not box then return end
	if HUD.Sizing then
		local sizing, _, who = HUD.Sizing()
		if sizing and who == box then return end
	end
	oldW, oldH = oldW or box:GetWidth(), oldH or box:GetHeight()
	local dw, dh = math.abs((oldW or 0) - newW), math.abs((oldH or 0) - newH)
	if dw <= 0.01 and dh <= 0.01 then return end
	local pinned = not HUD.IsDragging(box) and HUD.Docked(box) == nil and HUD.IsPlaced(box)
	if pinned then
		oldL, oldB = oldL or box:GetLeft(), oldB or box:GetBottom()
		if not oldL or not oldB or issecretvalue(oldL) or issecretvalue(oldB) then pinned = false end
	end
	HUD.Resize(box, newW, newH)
	if pinned then
		local newL = align == "RIGHT" and (oldL + oldW - newW)
			or align == "CENTER" and (oldL + (oldW - newW) / 2)
			or oldL
		local newB = up and oldB or (oldB + oldH - newH)
		local curL, curB = box:GetLeft(), box:GetBottom()
		if not curL or not curB or issecretvalue(curL) or issecretvalue(curB)
			or math.abs(newL - curL) > 0.01 or math.abs(newB - curB) > 0.01 then
			box:ClearAllPoints()
			box:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", newL, newB)
			HUD.Release(box)
		end
	end
end

-- Shared inline dropdown row builder for Edit Mode PiecePanel controls on Head and Notifications.
local function PanelRow(panel, label, items, get, set, width)
	local row = CreateFrame("Frame", nil, panel)
	row:SetSize(width, 26)
	row.label = UI.Text(row, label, UI.TYPE.body, false, C.text)
	row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
	local dropW = math.min(148, math.floor(width * 0.56))
	row.drop = UI.Dropdown(row, nil, items, get, set, { width = dropW })
	row.drop:SetPoint("RIGHT", row, "RIGHT", 0, 0)
	return row
end

function Top.AttachHeadPanel(head)
	if not head or head.shyTopPanel then return end
	head.shyTopPanel = true
	head.panel = function(panel, Put, _, width)
		local own = panel.shyTopHead
		if not own then
			own = {}
			own.align = PanelRow(panel, "Grow across", TRAY.ALIGN,
				function() return Shy.core and Shy.core.db and Shy.core.db.headAlign or "CENTER" end,
				function(v)
					if Shy.core and Shy.core.db then Shy.core.db.headAlign = v ~= "CENTER" and v or nil end
					Top.Apply()
					if HUD.Panel and HUD.Panel.Refresh then HUD.Panel.Refresh() end
				end, width)
			own.grow = PanelRow(panel, "Grow vertically", TRAY.GROW,
				function() return Shy.core and Shy.core.db and Shy.core.db.headGrow or "auto" end,
				function(v)
					if Shy.core and Shy.core.db then Shy.core.db.headGrow = v ~= "auto" and v or nil end
					Top.Apply()
					if HUD.Panel and HUD.Panel.Refresh then HUD.Panel.Refresh() end
				end, width)
			panel.shyTopHead = own
		end
		own.align.drop:Refresh()
		own.grow.drop:Refresh()
		Put(own.align, 26)
		Put(own.grow, 26)
	end
	if HUD.Undo then
		HUD.Undo.Keeper({ id = head.id, title = head.title or "Notices",
			take = function()
				local db = Shy.core and Shy.core.db
				return db and { db.headAlign, db.headGrow } or nil
			end,
			put = function(kept)
				local db = Shy.core and Shy.core.db
				if not db then return end
				db.headAlign = kept and kept[1] or nil
				db.headGrow = kept and kept[2] or nil
				Top.Apply()
			end })
	end
end

Shy:On("SHY_HUD_LAYOUT", function() Top.Apply() end)
Shy:On("SHY_HUD_GROUPS", function() Top.Apply() end)
-- (A bar docked to the screen's top, or gone from it: the column starts under what stacks there now.)
Shy:On("SHY_HUD_STACK", function(host)
	if host == HUD.ScreenEdge("top") then Soon() end
end)
-- (The drawer's border is the look's, and a tray's by itself: a change of look lays every tray again. So do its
-- options and the font, which its words are measured in. A new accent or Background lays nothing: each tray's owner
-- paints its own colors.)
S.worn = {}
Shy:On("SHY_THEME", function()
	local worn, look, stamp, font = S.worn, Theme.Look(), Theme.LookStamp(), Theme.FontShown()
	if worn.look == look and worn.stamp == stamp and worn.font == font then return end
	worn.look, worn.stamp, worn.font = look, stamp, font
	Relay()
	Widen()
	Soon()
end)

-- Dresses a plaque on first use and hides legacy plaque textures. Subsequent SHY_THEME updates
-- are handled by Skin's kit (plate) and Make.Refit (fills/floor when look changes).
function Make.Look(p)
	if p.head then p.head:SetVertexColor(1, 1, 1, 0) end
	if p.mid then p.mid:SetVertexColor(1, 1, 1, 0) end
	if p.tail then p.tail:SetVertexColor(1, 1, 1, 0) end
	local s = p.shade
	if s then
		if s.cap then Make.ShadeAlpha(s, 0) else s:SetAlpha(0) end
	end
	if not p.kit then return end
	if not p.wore then
		local set = p.kit:Plate(p.owner, p.housing)
		p.look = set and set.look
		p.wore, p.dressed = true, themed
		p.lookAt, p.stampAt = Theme.Look(), Theme.LookStamp()
		LayFills(p)
		Floor(p)
		return
	end
	if p.fillsDirty or (p.dressed ~= themed and (not p.look or p.look.look == Theme.Look())) then
		Make.Refit(p)
	end
end

-- The weave: tall, the head's 34 unit plaque's (Skin.HATCH_TALL, drawn for it).
function Make.Hatch(f, mask, tall)
	local t = f:CreateTexture(nil, "BORDER", nil, 3)
	Skin.Hatch(t, tall)
	t:AddMaskTexture(mask)
	return t
end

-- The plate's mask: the inside of a plaque, MASK units long (longer than any plate up there, so stood on a
-- plate's right end it covers all of it); tall: the head's 34 unit plaque's.
function Make.PlateMask(f, tall)
	local mask = f:CreateMaskTexture()
	-- (Square: no piece is pointed in any look. Solid art of ours, kept to the mask's own rect.)
	UI.Mipped(mask, Shy.MEDIA .. "HoverPlaqueMid", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetSize(Make.MASK, tall and Make.TALL_HIGH or Make.TALL)
	return mask
end

-- A bar's fill: the weave laid once along the whole bar, still, behind a window that narrows from the right
-- as the share falls, so only its end moves and only ever leftward (a status bar crops its fill's texture
-- as it runs, and the weave in it seemed to run one way while its end ran the other). Kept to the plaque by
-- the plate's mask, pointed at the right. The window's right edge is an unseen status bar's fill's, so the
-- share may be a secret (your health, as the game evaluates it): the game lays it, nothing here reads it.
--   Top.Make.Drain(f, tall) -> d (a frame: anchor it as the bar; tall: on the head's 34 unit plaque);
--   d:Share(0..1, or a secret); d.fill (tint it); d.mask
function Make.Drain(f, tall)
	local d = CreateFrame("Frame", nil, f)
	d.mask = Make.PlateMask(d, tall)
	-- (As tall as the fill is laid, inside the frame of any look.)
	d.mask:SetPoint("TOPRIGHT", d, "TOPRIGHT")
	d.mask:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT")
	Skin.DrainClip(d)
	d.measure:SetMinMaxValues(0, 1)
	d.measure:SetValue(1)
	Skin.Hatch(d.fill, tall)
	d.fill:AddMaskTexture(d.mask)
	function d:Share(share)
		self.measure:SetValue(share)
	end
	return d
end

function Make.Mask(f)
	local mask = Make.PlateMask(f)
	mask:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -Make.TOP)
	return mask
end

function Make.Ring(f)
	local ring = f:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(ring, Shy.MEDIA .. "Dial")
	ring:SetSize(Make.FACE, Make.FACE)
	ring.look = UI.LookRing(ring, Make.RING)   -- the look's border round it (ring.look:Plain(false) under a meaning's color)
	return ring
end

-- The tray
-- What hangs under the head is a tray of cells: every row the same square make, flush from side to side, one right
-- on the next with a hairline between. A cell is a tab (a square: a sign on a wash of its color, or a picture in a
-- slot), then its name and what stands at its right. Where it counts, the cell itself is the meter: the bars' weave
-- over its whole height from the tab on, filling or draining, a line of light where it ends. The circle is the
-- head's alone: nothing in a tray is round, and nothing in it has room of its own round it.
--   Top.Tray(box, { least = 150, lay = function() end }) -> tray
--       a column piece's tray. In the head's drawer the box is its cells and the drawer frames them; by itself
--       (a place the player gave it, a deck) the box is the tray, the look's mini border round the cells
--       (border-box). `lay`: the piece lays its cells again (the column's width, who hangs, the look changed, or the
--       column turned). The box keeps the layer every piece has (HUD.Create's), as the head does: windows stand over it
--   tray:Fit(need, tall) -> width, left, top
--       need: the widest its cells' words need; tall: its cells' height all together (0: none). Sizes the box and
--       tells the column: a cell is `width` wide, the first `left` in from the box's left and `top` down from its top
--       (tray.width, .inset, .top), flush with the inside of its border on every side (UI.LookBed)
--   tray:Fix(width)   the width someone else gives the box (a deck's column), nil: the column's again. Docked in
--       a deck (HUD.SetDocked) the deck is its housing: it wears none of its own
--       By itself its sides make it wider or narrower (the grip's `wide`): the width you gave is kept with its
--       place, and its height is always its cells'. Under the head or in a deck the width is theirs
--   Top.Make.Cell(parent, kind) -> cell   (kind: "Button" for one that is clicked)
--   cell:Set({ sign = a hover glyph's name, file = art drawn for GLYPH units, icon = a picture (in a slot),
--       mark = an item's quality color round its slot, color = its meaning's, name, nameColor, right, rightColor,
--       room = units kept for what stands at the right while it counts, fill = the meter's color (nil: none),
--       indent = 1, tab = false (words alone, centred: said, saidColor, strip = their meaning's color) }) -> need
--       (the width its words need, nil where the game keeps them secret; also cell.need)
--   cell:Share(share)   the meter, 0 to 1        cell:Pulse(p)   lit as it changes (1 down to 0)
--   cell:Gleam(u)       a light crossing the meter, u of the way (nil: none)
--   cell:Rule(on)       the hairline along its top (off on the first cell of a tray standing by itself)
--   cell:Hot(on)        under the mouse          cell:Dim(on)    its meter paused
--   Top.Make.Heading(parent) -> heading; heading:Set({ sign, file, title, color }) -> need; heading:Rule(on)
--   Top.Make.Still(frame, wide, rows) -> frame    a tray by itself holding `rows` (cells, headings): a picture
--   Top.Make.CELL       the measures: ROW a cell's height, RULE between two, HEAD a heading's
local CELL = {
	ROW = 20, RULE = 1, TAB = 20, GLYPH = 12, PAD = 8, GAP = 10, INDENT = 14, STRIP = 2, LIGHT = 12,
	HEAD = 16, HEADING = UI.TYPE.small, HAIR = 24, NAME = UI.TYPE.label, RIGHT = UI.TYPE.body, SAID = UI.TYPE.label,
	LEAST = 120,              -- the narrowest a tray is dragged to, where its piece says no least
	LINE = 0.22,              -- a hairline's strength, in the look's metal
	WASH = { 0.10, 0.36 },    -- a tab's wash of its color: at its foot, at its top
	BAND = 0.14,              -- a heading's wash of its color, at its top (none at its foot)
	FILL = 0.75, PAUSED = 0.45, TIP = 0.6, GLEAM = 0.45, HOT = UI.HOVER.row, FLARE = 0.9,
}
Make.CELL = CELL
-- The name and what stands at its right share a baseline: the name's capitals centred on the cell. A line is as tall
-- as its size and its baseline at its face's ascender share of it (Theme.FontLine): the title font's, the rounded
-- font's at its right (and for the name in Cyrillic). Seated again as the font changes; a row reads them as it lays.
local function SeatCell()
	local round = Theme.FontLine(nil, Shy.FONT_ROUNDED)
	local share = GetLocale() == "ruRU" and round or Theme.FontLine(CELL.NAME)
	local base = math.floor(CELL.NAME * (share - 0.5) + 0.5)
	CELL.NAME_Y = CELL.NAME * (share - 0.5) - base
	CELL.RIGHT_Y = CELL.RIGHT * (round - 0.5) - base
end
SeatCell()
Shy:On("SHY_FONT", SeatCell)

local function Hue(color)
	if type(color) == "function" then return color() end
	return color[1], color[2], color[3]
end

local function Words(parent, font, side)
	return UI.Words(parent, font, nil, { wrap = false, justify = side })
end

-- The width a string's words need whole, or nil where the game keeps it secret.
local function Wide(fs)
	local w = fs:GetUnboundedStringWidth()
	if w == nil or issecretvalue(w) then return nil end
	return w
end

local function Even(w) return 2 * math.ceil(w / 2) end

-- A hairline in the look's metal.
local function Hair(parent)
	local t = parent:CreateTexture(nil, "ARTWORK", nil, 3)
	t:SetColorTexture(1, 1, 1, 1)
	UI.Tint(t, Theme.skin.metal, CELL.LINE)
	return t
end

local CellOf = {}

-- The slot a picture stands in: the tab itself, made the first time a cell shows one.
local function Hold(c)
	local hold = CreateFrame("Frame", nil, c.tab)
	hold:SetAllPoints()
	c.icon = hold:CreateTexture(nil, "ARTWORK")
	c.icon:SetAllPoints()
	c.slot = Shy.Slot.New(hold, { icon = c.icon, size = CELL.TAB, hover = false })
	c.hold = hold
	return hold
end

function CellOf:Set(d)
	local indent = (d.indent or 0) * CELL.INDENT
	local tabbed = d.tab ~= false
	local color = d.color or C.text
	local r, g, b = Hue(color)
	self.tab:SetShown(tabbed)
	self.tab:ClearAllPoints()
	self.tab:SetPoint("TOPLEFT", self, "TOPLEFT", indent, 0)
	self.rule:ClearAllPoints()
	self.rule:SetPoint("TOPLEFT", self, "TOPLEFT", indent, 0)
	self.rule:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, 0)
	-- The tab: a picture in its slot, or a sign in its color's light on a wash of the color.
	local pictured = tabbed and d.icon ~= nil
	self.wash:SetShown(not pictured)
	self.glyph:SetShown(not pictured)
	self.edge:SetShown(not pictured)
	if pictured then
		local hold = self.hold or Hold(self)
		hold:Show()
		self.icon:SetTexture(d.icon)
		if d.mark then self.slot:Mark(Hue(d.mark)) else self.slot:Mark() end
	else
		if self.hold then self.hold:Hide() end
		if d.file then
			UI.Mipped(self.glyph, d.file)
			self.glyph:SetTexCoord(0, 1, 0, 1)
		else
			Shy.Hover.Glyph(self.glyph, d.sign or "note", CELL.GLYPH)
		end
		UI.Tint(self.glyph, Make.Light(color))
		Shy.Gradient(self.wash, "VERTICAL", r, g, b, CELL.WASH[1], r, g, b, CELL.WASH[2])
	end
	-- The meter: the cell's body, from the tab on.
	local fill = tabbed and d.fill or nil
	self.bar:SetShown(fill ~= nil)
	self.tip:SetShown(fill ~= nil)
	self.bar:ClearAllPoints()
	self.bar:SetPoint("TOPLEFT", self, "TOPLEFT", indent + CELL.TAB, 0)
	self.bar:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, 0)
	if fill then
		UI.Tint(self.bar.fill, fill, CELL.FILL)
		UI.Tint(self.tip, Make.Light(fill), CELL.TIP)
	end
	UI.Tint(self.flare, color, 1)
	self.flare:ClearAllPoints()
	self.flare:SetPoint("TOPLEFT", self, "TOPLEFT", indent, 0)
	self.flare:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, 0)
	-- Its words, and the room they need.
	self.name:SetShown(tabbed)
	self.right:SetShown(tabbed)
	self.said:SetShown(not tabbed)
	self.strip:SetShown(not tabbed and d.strip ~= nil)
	local need
	if tabbed then
		self.name:SetText(d.name or "")
		self.right:SetText(d.right or "")
		UI.Ink(self.name, d.nameColor or C.text)
		UI.Ink(self.right, d.rightColor or C.head)
		-- The name ends where its room was measured: a gap before what stands at the right (it may change after,
		-- a clock), or at the pad with nothing there. (A gap short of an empty right cut a cell's name short.)
		local said = Wide(self.right)
		local name = Wide(self.name)
		local right = math.max(said or 0, d.room or 0)
		self.right:ClearAllPoints()   -- (seated again: the font may have changed since the cell was made)
		self.right:SetPoint("RIGHT", self, "RIGHT", -CELL.PAD, CELL.RIGHT_Y)
		self.name:ClearAllPoints()
		self.name:SetPoint("LEFT", self, "LEFT", indent + CELL.TAB + CELL.PAD, CELL.NAME_Y)
		if right > 0 or said == nil then
			self.name:SetPoint("RIGHT", self.right, "LEFT", -CELL.GAP, CELL.NAME_Y - CELL.RIGHT_Y)
		else
			self.name:SetPoint("RIGHT", self, "RIGHT", -CELL.PAD, CELL.NAME_Y)
		end
		need = name and indent + CELL.TAB + CELL.PAD + name + (right > 0 and CELL.GAP + right or 0) + CELL.PAD
	else
		self.said:SetText(d.said)
		UI.Ink(self.said, d.saidColor or C.text)
		if d.strip then UI.Tint(self.strip, d.strip, 1) end
		local said = Wide(self.said)
		need = said and said + 2 * (CELL.STRIP + CELL.PAD)
	end
	self.need = need and Even(need) or nil
	return self.need
end

function CellOf:Share(share)
	self.bar.measure:SetValue(share)
end

function CellOf:Pulse(p)
	self.flare:SetAlpha(CELL.FLARE * p)
end

function CellOf:Dim(on)
	self.bar:SetAlpha(on and CELL.PAUSED or 1)
end

function CellOf:Rule(on)
	self.rule:SetShown(on)
end

function CellOf:Hot(on)
	self.hot:SetShown(on)
end

function CellOf:Gleam(u)
	local gleam = self.bar.gleam
	if not u then
		gleam:Hide()
		return
	end
	local reach = gleam:GetWidth()
	gleam:ClearAllPoints()
	gleam:SetPoint("LEFT", self.bar, "LEFT", -reach + (self.bar:GetWidth() + reach) * u, 0)
	gleam:SetAlpha(CELL.GLEAM * math.sin(math.pi * u))
	gleam:Show()
end

function Make.Cell(parent, kind)
	local c = CreateFrame(kind or "Frame", nil, parent)
	c:SetHeight(CELL.ROW)
	c.tall = CELL.ROW
	-- The meter: the weave laid once along the whole cell, still, behind a window that narrows from the right (as
	-- Make.Drain's: its edge an unseen status bar's, so the game lays it), square and the cell's whole height.
	local bar = CreateFrame("Frame", nil, c)
	bar:EnableMouse(false)
	bar:SetPoint("TOPLEFT", c, "TOPLEFT", CELL.TAB, 0)
	bar:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 0)
	Skin.DrainClip(bar)
	bar.measure:SetMinMaxValues(0, 1)
	bar.measure:SetValue(1)
	Skin.Hatch(bar.fill)
	bar.gleam = bar.window:CreateTexture(nil, "OVERLAY")
	UI.Mipped(bar.gleam, Shy.MEDIA .. "Sheen")
	bar.gleam:SetSize(CELL.ROW * 2, CELL.ROW)
	bar.gleam:Hide()
	bar:Hide()
	c.bar = bar
	-- Everything else stands over the meter.
	local over = CreateFrame("Frame", nil, c)
	over:EnableMouse(false)
	over:SetAllPoints()
	over:SetFrameLevel(bar:GetFrameLevel() + 3)
	c.over = over
	c.hot = over:CreateTexture(nil, "BACKGROUND", nil, 1)
	c.hot:SetAllPoints()
	c.hot:SetColorTexture(1, 1, 1, CELL.HOT)
	c.hot:Hide()
	-- Where the meter ends: a line of light, on the window's own edge.
	c.tip = over:CreateTexture(nil, "ARTWORK", nil, 1)
	c.tip:SetColorTexture(1, 1, 1, 1)
	c.tip:SetWidth(1)
	c.tip:SetPoint("TOPRIGHT", bar.measureFill, "TOPRIGHT")
	c.tip:SetPoint("BOTTOMRIGHT", bar.measureFill, "BOTTOMRIGHT")
	c.tip:Hide()
	c.tab = CreateFrame("Frame", nil, over)
	c.tab:EnableMouse(false)
	c.tab:SetSize(CELL.TAB, CELL.ROW)
	c.tab:SetPoint("TOPLEFT")
	c.wash = c.tab:CreateTexture(nil, "BACKGROUND")
	c.wash:SetAllPoints()
	c.wash:SetColorTexture(1, 1, 1, 1)
	c.glyph = c.tab:CreateTexture(nil, "ARTWORK")
	c.glyph:SetSize(CELL.GLYPH, CELL.GLYPH)
	c.glyph:SetPoint("CENTER")
	c.edge = Hair(c.tab)
	c.edge:SetWidth(CELL.RULE)
	c.edge:SetPoint("TOPRIGHT")
	c.edge:SetPoint("BOTTOMRIGHT")
	c.rule = Hair(over)
	c.rule:SetHeight(CELL.RULE)
	c.rule:SetPoint("TOPLEFT")
	c.rule:SetPoint("TOPRIGHT")
	c.strip = over:CreateTexture(nil, "ARTWORK", nil, 2)
	c.strip:SetColorTexture(1, 1, 1, 1)
	c.strip:SetWidth(CELL.STRIP)
	c.strip:SetPoint("TOPLEFT")
	c.strip:SetPoint("BOTTOMLEFT")
	c.strip:Hide()
	-- Lit as it changes: a light along its top in its color, gone at rest.
	c.flare = over:CreateTexture(nil, "ARTWORK", nil, 4)
	UI.Mipped(c.flare, Shy.MEDIA .. "HoverLight")
	c.flare:SetHeight(CELL.LIGHT)
	c.flare:SetPoint("TOPLEFT")
	c.flare:SetPoint("TOPRIGHT")
	c.flare:SetAlpha(0)
	c.name = Words(over, UI.TitleFont(CELL.NAME), "LEFT")
	c.right = Words(over, UI.NameFont(CELL.RIGHT), "RIGHT")
	c.right:SetPoint("RIGHT", c, "RIGHT", -CELL.PAD, CELL.RIGHT_Y)
	c.said = Words(over, UI.TextFont(CELL.SAID), "CENTER")
	c.said:SetPoint("LEFT", c, "LEFT", CELL.STRIP + CELL.PAD, 0)
	c.said:SetPoint("RIGHT", c, "RIGHT", -(CELL.STRIP + CELL.PAD), 0)
	c.said:Hide()
	for name, fn in pairs(CellOf) do c[name] = fn end
	return c
end

-- A heading over a run of cells: its sign and title in its color on the tray's middle, a hairline fading out either
-- side, a wash of the color falling from its top.
function Make.Heading(parent)
	local h = CreateFrame("Frame", nil, parent)
	h:EnableMouse(false)
	h:SetHeight(CELL.HEAD)
	h.tall = CELL.HEAD
	h.wash = h:CreateTexture(nil, "BACKGROUND")
	h.wash:SetAllPoints()
	h.wash:SetColorTexture(1, 1, 1, 1)
	h.rule = Hair(h)
	h.rule:SetHeight(CELL.RULE)
	h.rule:SetPoint("TOPLEFT")
	h.rule:SetPoint("TOPRIGHT")
	h.words = Words(h, UI.NameFont(CELL.HEADING), "CENTER")
	h.words:SetPoint("CENTER", h, "CENTER", (CELL.HEADING + 4) / 2, 0)
	h.glyph = h:CreateTexture(nil, "ARTWORK")
	h.glyph:SetSize(CELL.HEADING, CELL.HEADING)
	h.glyph:SetPoint("RIGHT", h.words, "LEFT", -4, 0)
	h.left = h:CreateTexture(nil, "ARTWORK")
	h.left:SetColorTexture(1, 1, 1, 1)
	h.left:SetHeight(1)
	h.left:SetPoint("LEFT", h, "LEFT", CELL.PAD, 0)
	h.left:SetPoint("RIGHT", h.glyph, "LEFT", -6, 0)
	h.right = h:CreateTexture(nil, "ARTWORK")
	h.right:SetColorTexture(1, 1, 1, 1)
	h.right:SetHeight(1)
	h.right:SetPoint("LEFT", h.words, "RIGHT", 6, 0)
	h.right:SetPoint("RIGHT", h, "RIGHT", -CELL.PAD, 0)
	function h:Set(d)
		local color = d.color or C.text
		local r, g, b = Hue(color)
		if d.file then
			UI.Mipped(self.glyph, d.file)
			self.glyph:SetTexCoord(0, 1, 0, 1)
		else
			Shy.Hover.Glyph(self.glyph, d.sign or "note", CELL.HEADING)
		end
		UI.Tint(self.glyph, color)
		UI.Ink(self.words, color)
		self.words:SetText((d.title or ""):upper())
		Shy.Gradient(self.left, "HORIZONTAL", r, g, b, 0, r, g, b, 0.45)
		Shy.Gradient(self.right, "HORIZONTAL", r, g, b, 0.45, r, g, b, 0)
		Shy.Gradient(self.wash, "VERTICAL", r, g, b, 0, r, g, b, CELL.BAND)
		local words = Wide(self.words)
		self.need = words and Even(CELL.HEADING + 4 + words + 2 * (6 + CELL.HAIR + CELL.PAD)) or nil
		return self.need
	end
	function h:Rule(on)
		self.rule:SetShown(on)
	end
	return h
end

-- A tray by itself as a picture: `f` dressed as the tray, `rows` stood in it one on the next, `width` across border
-- and all; it is as tall as they need.
function Make.Still(f, wide, rows)
	Make.House(f)
	local l, t, r, b = Sides(f)
	local y = t
	for i, row in ipairs(rows) do
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", f, "TOPLEFT", l, -y)
		row:SetWidth(wide - l - r)
		row:Rule(i > 1)
		y = y + row.tall + (i < #rows and CELL.RULE or 0)
	end
	f:SetSize(wide, y + b)
	return f
end

local function ByTrayOrder(a, b) return Of(a).order < Of(b).order end
local function ByTrayOrderDesc(a, b) return Of(a).order > Of(b).order end

local function FindHead(b)
	if not TRAY.head and not b.foreign and Of(b) and Of(b).head then TRAY.head = b end
end

function TRAY.Head()
	if column.head then return column.head end
	if TRAY.head then return TRAY.head end
	local count = HUD.Count and HUD.Count() or -1
	if TRAY.headChecked and count == TRAY.headCount then return nil end
	TRAY.headChecked, TRAY.headCount = true, count
	local found = HUD.Find("shy.notices")
	if found then
		TRAY.head = found
		return found
	end
	HUD.Each(FindHead)
	return TRAY.head
end

function TRAY.DockedToHead()
	local head = TRAY.Head()
	return TRAY.box ~= nil and head ~= nil and HUD.HostOf(TRAY.box) == head
end

function TRAY.DockedVertical()
	if not TRAY.DockedToHead() then return false end
	local side = HUD.Docked(TRAY.box)
	return side == "BOTTOM" or side == "TOP"
end

function TRAY.In(box)
	return box ~= nil and TRAY.inside[box] == true
end

-- Nestled dock offset under/over the Head's plate: starts clear of the 46px circle (2*SPINE + GAP) and tucks
-- snugly up against the plate's foot/crown, while leaving 1px clear of the circle so Edit Mode movers never overlap.
function TRAY.DockOffset(_, host, side)
	if host ~= TRAY.Head() or (side ~= "BOTTOM" and side ~= "TOP") then return nil end
	local ui = UIParent:GetEffectiveScale()
	local hs = host:GetEffectiveScale() / ui
	local headW = host:GetWidth() * hs
	local headFaceW = host.cover and (host.cover:GetWidth() * host.cover:GetEffectiveScale() / ui) or headW
	local padL = math.max(0, (headFaceW - headW) / 2)
	local ox = padL + (2 * Top.SPINE + WRAP.GAP) * hs
	local tuck = math.min(3, math.max(0, HUD.Seam() - 1))
	local oy = (side == "BOTTOM" and tuck or -tuck) * hs
	return ox, oy
end

-- Keeps a wrapped child parented and anchored inside TRAY.house so C++ handles position, scale, and Edit Mode z-order.
function TRAY.Seat(box, force)
	local y = TRAY.offsets[box]
	if not (TRAY.house and y and TRAY.inside[box]) or box.docked or HUD.IsPlaced(box) then return end
	local bl = Sides(TRAY.house)
	local level = TRAY.house:GetFrameLevel() + 2
	local at = TRAY.seated and TRAY.seated[box]
	if not force and at and box:GetParent() == TRAY.house and at[1] == bl and at[2] == y and at[3] == level then return end
	if box:GetParent() ~= TRAY.house then box:SetParent(TRAY.house) end
	if math.abs(box:GetScale() - 1) > 0.001 then box:SetScale(1) end
	if box:GetFrameLevel() ~= level then box:SetFrameLevel(level) end
	HUD.Attach(box, TRAY.house, "TOPLEFT", "TOPLEFT", bl, -y)
	TRAY.seated = TRAY.seated or setmetatable({}, { __mode = "k" })
	if at then at[1], at[2], at[3] = bl, y, level else TRAY.seated[box] = { bl, y, level } end
end

function TRAY.Ensure()
	if TRAY.box then return TRAY.box end
	local box = HUD.Create({
		id = "shy.top.tray", title = "Notifications",
		width = 240, height = CELL.ROW + 2 * WRAP.BORDER,
		point = { "TOP", "TOP", 0, -54 }, group = "alerts",
		shown = function()
			return TRAY.count > 0 or (TRAY.box ~= nil and HUD.Sampling(TRAY.box))
		end,
		empty = function() return TRAY.real == 0 end,
		sample = function()
			Soon()
		end,
		dock = {
			to = TRAY.Head,
			side = "BOTTOM",
			label = "Under the head",
			back = "Over notifications",
			offset = TRAY.DockOffset,
		},
		grip = {
			wide = true, points = { "LEFT", "RIGHT" }, min = { CELL.LEAST, CELL.ROW },
			flow = function() if not TRAY.fitting then TRAY.Lay() end end,
			given = function() return TRAY.DockedVertical() end,
		},
	})
	box.tag = "Notifications"
	local house = CreateFrame("Frame", nil, box)
	house:EnableMouse(false)
	house:SetAllPoints(box)
	house:SetFrameLevel(box:GetFrameLevel())
	local lid = CreateFrame("Frame", nil, house)
	lid:EnableMouse(false)
	lid:SetFrameLevel(box:GetFrameLevel() + WRAP.OVER)
	house.shyLineOver = lid
	Make.House(house)
	lid.shade = lid:CreateTexture(nil, "OVERLAY")
	lid.shade:SetAllPoints()
	lid.shade:SetColorTexture(1, 1, 1, 1)
	Shade(lid, false)
	lid:Hide()
	TRAY.box, TRAY.house, TRAY.lid = box, house, lid
	if Shy.Chrome then
		Shy.Chrome.Bind(box, house, nil, function(ch)
			if lid and lid.shade and UI.ScaleChrome then UI.ScaleChrome(lid.shade, ch and ch.bodyBg or 1) end
		end)
	end
	box.panel = function(panel, Put, _, width)
		local own = panel.shyTopTray
		if not own then
			own = {}
			own.align = PanelRow(panel, "Grow across", TRAY.ALIGN,
				function()
					local db = Shy.core and Shy.core.db
					if TRAY.DockedVertical() then
						return db and (db.trayAlign or db.headAlign) or "CENTER"
					end
					return db and db.trayAlign or "CENTER"
				end,
				function(v)
					local db = Shy.core and Shy.core.db
					if db then
						db.trayAlign = v ~= "CENTER" and v or nil
						if TRAY.DockedVertical() then db.headAlign = db.trayAlign end
					end
					Top.Apply()
					if HUD.Panel and HUD.Panel.Refresh then HUD.Panel.Refresh() end
				end, width)
			own.grow = PanelRow(panel, "Grow vertically", TRAY.GROW,
				function() return Shy.core and Shy.core.db and Shy.core.db.trayGrow or "auto" end,
				function(v)
					if Shy.core and Shy.core.db then Shy.core.db.trayGrow = v ~= "auto" and v or nil end
					Top.Apply()
					if HUD.Panel and HUD.Panel.Refresh then HUD.Panel.Refresh() end
				end, width)
			panel.shyTopTray = own
		end
		own.align.drop:Refresh()
		own.grow.drop:Refresh()
		Put(own.align, 26)
		Put(own.grow, 26)
	end
	if HUD.Undo then
		HUD.Undo.Keeper({ id = box.id, title = box.title or "Notifications",
			take = function()
				local db = Shy.core and Shy.core.db
				return db and { db.trayAlign, db.trayGrow } or nil
			end,
			put = function(kept)
				local db = Shy.core and Shy.core.db
				if not db then return end
				db.trayAlign = kept and kept[1] or nil
				db.trayGrow = kept and kept[2] or nil
				Top.Apply()
			end })
	end
	Shy:OnFor("SHY_HUD_MOVED", box, function()
		TRAY.Lay()
		Widen()
		Soon()
	end)
	Shy:OnFor("SHY_HUD_RESIZED", box, function()
		if not TRAY.fitting then TRAY.Lay() end
	end)
	Shy:OnFor("SHY_HUD_SCALED", box, function()
		TRAY.Lay()
	end)
	return box
end

-- Collects all wrapped non-head Top pieces into TRAY.pool / TRAY.inside so they live in the core-docked Notifications tray.
function TRAY.Sync()
	if not TRAY.Head() then return end
	local pool, inside = TRAY.pool, TRAY.inside
	wipe(pool)
	SyncTopBoxes()
	S.trayFilling = pool
	local topBoxes = S.topBoxes
	for i = 1, #topBoxes do Gather(topBoxes[i]) end
	S.trayFilling = nil
	if #pool == 0 then
		if next(inside) ~= nil then
			for b in pairs(inside) do
				if b:GetParent() == TRAY.house then b:SetParent(UIParent) end
				TRAY.offsets[b] = nil
				if b.leader == TRAY.box then b.leader = nil end
			end
			wipe(inside)
			TRAY.count, TRAY.real, TRAY.want = 0, 0, 0
			if TRAY.box then HUD.Update(TRAY.box) end
		end
		return
	end
	TRAY.Ensure()
	local changed = false
	local now = S.now
	wipe(now)
	for i = 1, #pool do
		local b = pool[i]
		if not HUD.IsPlaced(b) and not b.docked then
			now[b] = true
			if not inside[b] then changed = true end
		end
	end
	for b in pairs(inside) do
		if not now[b] then
			changed = true
			if b:GetParent() == TRAY.house then b:SetParent(UIParent) end
			TRAY.offsets[b] = nil
			if b.leader == TRAY.box then b.leader = nil end
		end
	end
	if changed then
		wipe(inside)
		for b in pairs(now) do inside[b] = true end
		Relay()
	end
	-- Dock onto the head once the head exists, unless the user explicitly placed or undocked the tray.
	if TRAY.box and TRAY.Head() and not HUD.IsPlaced(TRAY.box) and HUD.Docked(TRAY.box) == nil then
		local saved = Shy.core and Shy.core.db and Shy.core.db.hud and Shy.core.db.hud[TRAY.box.id]
		if not (saved and saved.dock == false) then HUD.Apply(TRAY.box) end
	end
end

function TRAY.Lay()
	if TRAY.laying or not TRAY.box then return end
	if HUD.IsDragging(TRAY.box) then return end
	TRAY.laying = true
	local box, house, lid = TRAY.box, TRAY.house, TRAY.lid
	local items = TRAY.items
	wipe(items)
	local real = 0
	for i = 1, #TRAY.pool do
		local b = TRAY.pool[i]
		if TRAY.inside[b] and not b.docked and not HUD.IsPlaced(b) then
			if Showing(b) and b:IsShown() then
				items[#items + 1] = b
				if not HUD.IsUnlocked() or not (Of(b).empty and Of(b).empty()) then real = real + 1 end
			end
		end
	end
	local vert = TRAY.DockedVertical()
	local side = vert and HUD.Docked(box) or nil
	local up = Top.TrayUp()
	local align = Top.TrayAlign()
	table.sort(items, up and ByTrayOrderDesc or ByTrayOrder)
	TRAY.count, TRAY.real = #items, real

	-- Show fallback sample cell only when Notifications itself is sampled in Edit Mode with no active child rows.
	local fallback = TRAY.count == 0 and HUD.Sampling(box)
	local show = TRAY.count > 0 or fallback
	if not show then
		if TRAY.sample and TRAY.sample:IsShown() then TRAY.sample:Hide() end
		if lid:IsShown() then lid:Hide() end
		local oldWant = TRAY.want
		TRAY.want, TRAY.need, TRAY.tall = 0, 0, 0
		if TRAY.wasShown ~= false or box:IsShown() then
			TRAY.wasShown, TRAY.wasEmpty = false, true
			HUD.Update(box)
		end
		local hungChanged = TRAY.wasHanging ~= false
		TRAY.wasHanging = false
		TRAY.laying = false
		if oldWant ~= 0 or hungChanged then Widen() end
		if hungChanged then Shy:Fire("SHY_TOP_HUNG", Top.Hanging()) end
		return
	end
	if fallback then
		if not TRAY.sample then
			local cell = Make.Cell(house)
			cell:Set({ sign = "note", color = Theme.Accent, name = "Notifications", right = "Ready" })
			cell:Rule(false)
			TRAY.sample = cell
		end
		if not TRAY.sample:IsShown() then TRAY.sample:Show() end
	elseif TRAY.sample and TRAY.sample:IsShown() then
		TRAY.sample:Hide()
	end

	-- Match head scale when docked vertically to head unless the player scaled Notifications independently.
	local head = TRAY.Head()
	if vert and head then
		local saved = Shy.core and Shy.core.db and Shy.core.db.hud and Shy.core.db.hud[box.id]
		if not (saved and saved.scale) then
			local hs = head:GetScale()
			if math.abs(box:GetScale() - hs) > 0.001 then box:SetScale(hs) end
		end
	end

	-- TRAY.house is always flush with TRAY.box so bezel edges, Edit Mode outlines, dock alignment, and Grip handles agree 1:1.
	local padL = 0
	if vert and head then
		local ui = UIParent:GetEffectiveScale()
		local hs = head:GetEffectiveScale() / ui
		local headW = head:GetWidth() * hs
		local headFaceW = head.cover and (head.cover:GetWidth() * head.cover:GetEffectiveScale() / ui) or headW
		padL = math.max(0, (headFaceW - headW) / 2)
	end
	local offsetChanged = TRAY.vert ~= vert or TRAY.side ~= side or math.abs((TRAY.padL or -1) - padL) > 0.5
	TRAY.vert, TRAY.side, TRAY.padL = vert, side, padL

	local bl, bt, br, bb = Sides(house)
	local need, tall = 0, 0
	for i = 1, #items do
		local b = items[i]
		local w = wants[b] or 0
		if w > need then need = w end
		tall = tall + b:GetHeight()
	end
	if fallback and TRAY.sample then
		need = math.max(need, TRAY.sample.need or CELL.LEAST)
		tall = CELL.ROW
	end
	TRAY.need, TRAY.tall = need, tall

	local totalH = math.max(tall, CELL.ROW) + bt + bb
	-- Capture pre-resize rect before HUD.Made() can resize a detached tray, so ResizeAnchored pins the exact anchor.
	local oldW, oldH = box:GetWidth(), box:GetHeight()
	local oldL, oldB = box:GetLeft(), box:GetBottom()
	local sizing = false
	if HUD.Sizing then
		local on, _, who = HUD.Sizing()
		sizing = on == true and who == box
	end
	local boxWide, cellWide
	local oldWant = TRAY.want
	if vert and head then
		-- Nestled under/over the Head's plate: clear of the 46px circle on the left (SPINE + GAP past plate left)
		-- and inset WRAP.INSET from the plate's right end.
		local bay = Top.SPINE + WRAP.GAP + WRAP.INSET
		TRAY.want = (TRAY.count > 0 or fallback) and math.max(0, need + bl + br + bay) or 0
		local plateW = math.max(head:GetWidth() - 2 * Top.SPINE, TRAY.want)
		boxWide = math.max(CELL.LEAST + bl + br, plateW - bay)
		cellWide = math.max(1, boxWide - bl - br)
	elseif sizing then
		-- Mid-resize by Grip handle: let Grip own box width, position, and edge snapping; only refit inner rows live.
		TRAY.want = 0
		boxWide = oldW
		cellWide = math.max(1, boxWide - bl - br)
	else
		TRAY.want = 0
		local planned = math.max(need, CELL.LEAST) + bl + br
		TRAY.fitting = true
		if HUD.Made then HUD.Made(box, planned, totalH) end
		boxWide = (HUD.OwnWidth and HUD.OwnWidth(box)) or planned
		TRAY.fitting = false
		cellWide = math.max(1, boxWide - bl - br)
	end

	local wideChanged = math.abs((TRAY.cellWide or 0) - cellWide) > 0.5
	TRAY.cellWide = cellWide

	if fallback and TRAY.sample then
		if TRAY.sampleBl ~= bl or TRAY.sampleBt ~= bt then
			TRAY.sample:ClearAllPoints()
			TRAY.sample:SetPoint("TOPLEFT", house, "TOPLEFT", bl, -bt)
			TRAY.sampleBl, TRAY.sampleBt = bl, bt
		end
		if TRAY.sampleW ~= cellWide then
			TRAY.sample:SetWidth(cellWide)
			TRAY.sampleW = cellWide
		end
	end

	-- Resize box only when dimensions changed and not mid-Grip-drag, preserving dock anchors or chosen free anchor.
	if not sizing and (math.abs(oldW - boxWide) > 0.5 or math.abs(oldH - totalH) > 0.5) then
		TRAY.fitting = true
		if vert or HUD.Docked(box) ~= nil then
			HUD.Resize(box, boxWide, totalH)
		else
			Top.ResizeAnchored(box, boxWide, totalH, align, up, oldL, oldB, oldW, oldH)
		end
		TRAY.fitting = false
	end
	if vert and offsetChanged and not sizing then HUD.Apply(box) end

	-- Subtle shadow on the edge facing the Head when docked vertically; hidden when split apart.
	local lidWant = vert and show
	if lidWant then
		local lidH = math.min(WRAP.LID, math.max(1, tall))
		if TRAY.lidUp ~= up or TRAY.lidBl ~= bl or TRAY.lidBr ~= br or TRAY.lidBt ~= bt or TRAY.lidBb ~= bb then
			if TRAY.lidUp ~= up then Shade(lid, up) end
			lid:ClearAllPoints()
			if up then
				lid:SetPoint("BOTTOMLEFT", house, "BOTTOMLEFT", bl, bb)
				lid:SetPoint("BOTTOMRIGHT", house, "BOTTOMRIGHT", -br, bb)
			else
				lid:SetPoint("TOPLEFT", house, "TOPLEFT", bl, -bt)
				lid:SetPoint("TOPRIGHT", house, "TOPRIGHT", -br, -bt)
			end
			TRAY.lidUp, TRAY.lidBl, TRAY.lidBr, TRAY.lidBt, TRAY.lidBb = up, bl, br, bt, bb
		end
		if TRAY.lidH ~= lidH then
			lid:SetHeight(lidH)
			TRAY.lidH = lidH
		end
		if not lid:IsShown() then lid:Show() end
	elseif lid:IsShown() then
		lid:Hide()
	end

	-- Anchor every active wrapped piece directly inside TRAY.house so C++ moves and raises them as one.
	local y = bt
	for i = 1, #items do
		local b = items[i]
		TRAY.offsets[b] = y
		TRAY.Seat(b)
		if math.abs(b:GetWidth() - cellWide) > 0.5 then wideChanged = true end
		y = y + b:GetHeight()
	end

	local emptyNow = TRAY.real == 0
	if TRAY.wasShown ~= show or TRAY.wasEmpty ~= emptyNow or box:IsShown() ~= show then
		TRAY.wasShown, TRAY.wasEmpty = show, emptyNow
		HUD.Update(box)
	end
	local hanging = vert and box:IsShown()
	local hungChanged = hanging ~= TRAY.wasHanging
	TRAY.wasHanging = hanging
	TRAY.laying = false
	if TRAY.want ~= oldWant or hungChanged then Widen() end
	if hungChanged then Shy:Fire("SHY_TOP_HUNG", Top.Hanging()) end
	if wideChanged then Relay() end
end

local trays = setmetatable({}, { __mode = "k" })   -- box -> its tray
local Tray = {}
Tray.__index = Tray

function Top.Tray(box, opts)
	opts = opts or {}
	-- Its own housing, for while it stands by itself: on the box, under its cells.
	local house = CreateFrame("Frame", nil, box)
	house:EnableMouse(false)
	house:SetAllPoints()
	house:SetFrameLevel(box:GetFrameLevel())
	Make.House(house)
	house:Hide()
	local tray = setmetatable({ box = box, house = house, least = opts.least or 0, lay = opts.lay, inset = 0,
		width = opts.least or 0 }, Tray)
	trays[box] = tray
	-- Its sides size it while it stands by itself. (The grip finds this once the piece is made: Grip.lua.)
	tray.grip = {
		wide = true, points = { "LEFT", "RIGHT" }, min = { math.max(tray.least, CELL.LEAST), CELL.ROW },
		flow = function() if not tray.fitting and tray.lay then tray.lay() end end,
		given = function() return box.docked == true or box.leader ~= nil or tray.fixed ~= nil end,
	}
	if box.grip == nil then box.grip = tray.grip end
	return tray
end

-- -> the cells' width, how far in from the box's left and top they start (Sides: none in the drawer or a deck).
function Tray:Fit(need, tall)
	local box = self.box
	local bare = Top.Hung(box) or box.docked == true
	local l, t, r, b = 0, 0, 0, 0
	if not bare then l, t, r, b = Sides(self.house) end
	need = math.max(need or 0, self.least)
	-- (The column may lay every tray again as it takes this one's want: not this one, which is being laid.)
	self.fitting = true
	Top.Want(box, tall > 0 and need + l + r or 0)
	self.fitting = nil
	local planned, high = math.max(need + l + r, Top.Width(box)), math.max(tall, CELL.ROW) + t + b
	-- Inside the Notifications tray, rows fit the tray's exact inner width (including when narrowed by the user).
	local wide = self.fixed or (TRAY.In(box) and TRAY.cellWide > 0 and TRAY.cellWide) or planned
	-- By itself: the grip is told the size it comes to, and says the width you gave it.
	local grip = self.grip
	if HUD.Made and box.grip == grip and not grip.given() then
		grip.min[1] = math.min(planned, math.max(self.least, CELL.LEAST) + l + r)
		self.fitting = true
		HUD.Made(box, planned, high)
		wide = HUD.OwnWidth(box) or planned
		self.fitting = nil
	end
	self.inset, self.top, self.width = l, t, wide - l - r
	self.house:SetShown(not bare and tall > 0)
	HUD.Resize(box, wide, high)
	return self.width, l, t
end

function Tray:Fix(width)
	if self.fixed == width then return end
	self.fixed = width
	if self.lay then self.lay() end
end

-- (A tray shut is laid as it next shows.)
local function LayTray(tray)
	if tray.lay and not tray.fitting then tray.lay() end
end
function Relay()
	for box, tray in pairs(trays) do
		if not Shy.WhenSeen(box, tray, LayTray) then LayTray(tray) end
	end
end

-- A sign in the head's circle, in the arrow's make (the waypoint arrow there): the dial's ring, the weave on
-- its dark face and a soft light in its middle, all in the color's light (Theme.Hot), the sign in it too.
-- The head's own signs (HeadSigns.blp, every size drawn at its own: news, a place discovered, the server's word, the bags full, a level,
-- an alarm, a caught error, air running out) fill the face as the arrow's emblem does once there (Shy.Art.Seat);
-- any other (a hover glyph's name, or a file drawn for SIGN units) stands at SIGN.
--   Top.Make.SIGNS: the sheet's names, in its order
--   Top.Make.SeatSign(texture, sign, ring, at, lift) -> whether it fills the face
--                       lays the sign in a ring `ring` units across on region `at`'s middle; lift: how far up one that
--                       doesn't fill it stands
--   Top.Make.Light(color) -> { r, g, b }: the color's light (a palette table, { r, g, b } or a function)
Make.SIGNS = { "news", "go", "talk", "full", "level", "alert", "bug", "breath" }
Make.SIGN = 24
local SIGN_CELL = {}
for i, name in ipairs(Make.SIGNS) do SIGN_CELL[name] = i - 1 end

function Make.SeatSign(texture, sign, ring, at, lift)
	local cell = SIGN_CELL[sign]
	if cell then
		local col, row = cell % 4, math.floor(cell / 4)
		UI.Mipped(texture, Shy.MEDIA .. "HeadSigns")
		texture:SetTexCoord(col / 4, (col + 1) / 4, row / 2, (row + 1) / 2)
		Shy.Art.Seat(texture, sign, ring, at)
		return true
	end
	if sign:find("\\", 1, true) then
		UI.Mipped(texture, sign)
		texture:SetTexCoord(0, 1, 0, 1)
	else
		Shy.Hover.Glyph(texture, sign, Make.SIGN)
	end
	texture:SetSize(Make.SIGN, Make.SIGN)
	texture:ClearAllPoints()
	texture:SetPoint("CENTER", at, "CENTER", 0, lift or 0)
	return false
end

function Make.Light(color)
	local r, g, b
	if type(color) == "function" then r, g, b = color() else r, g, b = color[1], color[2], color[3] end
	return { Theme.Hot(r, g, b) }
end

-- The way back from death
-- Our own button for what the game's does (PortGraveyard, which the game doesn't protect): the spirit
-- healer in a steel ring, floating a little past the head's point while you are a ghost (the head then
-- says where your body lies). Its hover names it. The game's button stays seated under ours, its pieces
-- faded and small enough that all of it is under ours, so a click is never its.
--   Top.Graveyard.New(parent) -> button
local SPIRIT = Theme.SIGN.spirit
local SPIRIT_ICON = "Interface\\Icons\\spell_holy_guardianspirit"
local GRAVE_RING, GRAVE_FACE = 34, 42   -- the ring across (the head's plate's height), its art's size (the dial's)
local GRAVE_ICON = 28                   -- the spirit healer inside the ring: its face (29 across)
local GRAVE_ZOOM = 0.08                 -- the icon's square frame, cut away so its art fills the round
local GRAVE_GAP = 10                    -- from the head's point to the ring
local Grave = {}
Top.Graveyard = Grave

function Grave.New(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(GRAVE_RING, GRAVE_RING)
	b.glow = b:CreateTexture(nil, "BACKGROUND")
	b.glow:SetTexture(Shy.MEDIA .. "Glow")
	b.glow:SetSize(GRAVE_RING * 2, GRAVE_RING * 2)
	b.glow:SetPoint("CENTER")
	UI.Tint(b.glow, SPIRIT, 0.35)
	b.ring = b:CreateTexture(nil, "ARTWORK")
	UI.Mipped(b.ring, Shy.MEDIA .. "Dial")
	b.ring:SetSize(GRAVE_FACE, GRAVE_FACE)
	b.ring:SetPoint("CENTER")
	UI.Tint(b.ring, Theme.skin.metal)
	b.icon = b:CreateTexture(nil, "ARTWORK", nil, 1)
	b.icon:SetTexture(SPIRIT_ICON)
	b.icon:SetTexCoord(GRAVE_ZOOM, 1 - GRAVE_ZOOM, GRAVE_ZOOM, 1 - GRAVE_ZOOM)
	b.icon:SetSize(GRAVE_ICON, GRAVE_ICON)
	b.icon:SetPoint("CENTER")
	local round = b:CreateMaskTexture()
	round:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	round:SetAllPoints(b.icon)
	b.icon:AddMaskTexture(round)
	UI.Concentric(b.glow, b.ring, b.icon)
	b:RegisterForClicks("LeftButtonUp")
	b:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
		PortGraveyard()
	end)
	b:SetScript("OnEnter", function(self)
		UI.Tint(self.glow, SPIRIT, 0.8)
		UI.Tip(self, RETURN_TO_GRAVEYARD)
	end)
	b:SetScript("OnLeave", function(self)
		UI.Tint(self.glow, SPIRIT, 0.35)
		UI.TipHide(self)
	end)
	return b
end

local own                      -- the way back on screen
local ghostKit                 -- fades the game's button's pieces
local seatingGhost = false

-- The game's button under ours, small enough that all of it is under it.
local function SitGhost()
	if seatingGhost or not own then return end
	seatingGhost = true
	local fit = math.min(GRAVE_RING / GhostFrame:GetWidth(), GRAVE_RING / GhostFrame:GetHeight())
	GhostFrame:SetScale(own:GetEffectiveScale() / UIParent:GetEffectiveScale() * fit)
	GhostFrame:ClearAllPoints()
	GhostFrame:SetPoint("CENTER", own, "CENTER", 0, 0)
	seatingGhost = false
end

-- Shown while you are a ghost who can go back (CanPortGraveyard), a little past the head's point, on the
-- middle of its plate (it follows the plate as it glides wider or narrower, and the head wherever it is
-- placed). Asked on the events the game asks on for its own button (as you release, enter the world or
-- come back to life), and again as you walk into another area.
local ghostWatch = CreateFrame("Frame")
local function Ghosted()
	own:SetShown(UnitIsGhost("player") and CanPortGraveyard())
	SitGhost()
end

-- On the head's plate, and its layer: over the plate (and the game's button, which stands on that layer under the
-- head), under every window.
local function Hang()
	local plate = Shy.Notices.Plate()
	local head = plate:GetParent()
	own:SetParent(head)
	own:SetFrameStrata(head:GetFrameStrata())
	own:SetFrameLevel(plate:GetFrameLevel() + 1)
	own:ClearAllPoints()
	own:SetPoint("LEFT", plate, "RIGHT", GRAVE_GAP, 0)
	Ghosted()
end

-- The zone's name as the game writes it over the world: where you are now, in the game's own fonts and
-- the color it has for this land.
local function ZonePicture(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(ZONE.w, ZONE.h)
	local zone = f:CreateFontString(nil, "ARTWORK", "ZoneTextFont")
	zone:SetPoint("TOP")
	local area = f:CreateFontString(nil, "ARTWORK", "SubZoneTextFont")
	area:SetPoint("TOP", zone, "BOTTOM")
	local function Read()
		local name, under = GetZoneText(), GetSubZoneText()
		zone:SetText(name)
		area:SetText(under ~= name and under or "")
		zone:SetTextColor(ZoneTextString:GetTextColor())
		area:SetTextColor(ZoneTextString:GetTextColor())
	end
	f:SetScript("OnShow", Read)
	Read()
	return f
end

-- A frame of the game's stands on a box of ours: hung by `point` from the box's top, at the box's size,
-- and put back whenever the game anchors it. `with`: frames that only take the size.
local function Seat(frame, box, point, y, with)
	local seating = false
	local function Sit()
		if seating then return end
		seating = true
		local scale = box:GetScale()
		frame:SetScale(scale)
		for _, other in ipairs(with or {}) do other:SetScale(scale) end
		frame:ClearAllPoints()
		frame:SetPoint(point, box, "TOP", 0, y)
		seating = false
	end
	local sit = Shy.Clocked("top: a game frame in the column moved", Sit)
	hooksecurefunc(frame, "SetPoint", sit)
	hooksecurefunc(box, "SetScale", sit)
	Sit()
end

-- The game's pieces, and a look another addon gives one of them (ShySkin draws the zone's name).
local stands = {}   -- id -> { box, own = the game's picture, frames = picture -> frame, size }
local looks = {}    -- id -> { picture, width, height }

-- The box shows the picture of the look worn now, and has its size; so does every drawing of the screen.
local function Dress(id)
	local s = stands[id]
	if not s then return end
	local look = looks[id]
	local picture = look and look.picture or s.own
	Of(s.box).sample = picture
	local frame = s.frames[picture]
	if not frame then
		frame = picture(s.box)
		frame:SetPoint("TOPLEFT")
		s.frames[picture] = frame
	end
	for _, each in pairs(s.frames) do each:SetShown(each == frame) end
	HUD.Resize(s.box, look and look.width or s.size.w, look and look.height or s.size.h)
end

-- Top.Look(id, picture, width, height): one of the game's pieces drawn by an addon of ours, whose picture
-- and size stand for it in layout mode and in the screen's drawings; Top.Look(id) gives the game's back.
-- away: the look shows the piece somewhere else of ours (the zone's name in the notices' ribbon): its box
-- leaves the column and the drawings.
function Top.Look(id, picture, width, height, away)
	looks[id] = picture and { picture = picture, width = width, height = height, away = away or nil } or nil
	Dress(id)
	Soon()
end

-- A box seen in layout mode only, with the picture of what stands on it. It takes room in the column while
-- the game's frames on it (`game`) show, and is away while a look of ours shows that piece elsewhere.
local function Stand(id, title, size, order, picture, game)
	local box = HUD.Create({
		id = id, title = title, width = size.w, height = size.h,
		point = { "TOP", "TOP", 0, -EDGE }, group = "alerts",
		shown = function() return false end,
		away = function() return looks[id] ~= nil and looks[id].away == true end,
		top = { order = order, sample = picture, passing = true, game = game },
	})
	for _, frame in ipairs(game) do Watch(frame) end
	stands[id] = { box = box, own = picture, frames = {}, size = size }
	Dress(id)
	return box
end

local begun = false

local function Begin()
	if begun then return end
	begun = true
	-- The button's own height is the box's; the name's first line begins at the box's top, the lines under
	-- it hang from that one (the area's and the land's owner are anchored to it by the game).
	-- The way back: ours past the head's point, the game's button faded under it. The head is made at this
	-- same login, after this: ours follows the game's button from the moment the head says it is made.
	own = Grave.New(UIParent)
	own:Hide()
	ghostKit = Skin.NewKit()
	ghostKit:HideRegions(GhostFrame)
	if GhostFrameContentsFrame then
		ghostKit:HideRegions(GhostFrameContentsFrame)
		ghostKit:Hide(GhostFrameContentsFrameText)
		ghostKit:Hide(GhostFrameContentsFrameIcon)
	end
	Shy:On("SHY_HEAD", function()
		hooksecurefunc(GhostFrame, "SetPoint", SitGhost)
		GhostFrame:HookScript("OnShow", SitGhost)
		for _, event in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_ENTERING_WORLD",
			"ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
			ghostWatch:RegisterEvent(event)
		end
		ghostWatch:SetScript("OnEvent", Ghosted)
		Hang()
	end)
	Seat(ZoneTextFrame, Stand("game.zone", "Zone name", ZONE, 40, ZonePicture, { ZoneTextFrame, SubZoneTextFrame }), "CENTER",
		-ZONE.line / 2, { SubZoneTextFrame })

	local function Mine(box)
		if box and not box.foreign and Of(box) then Soon() end
	end
	Shy:On("SHY_HUD_MOVED", Mine)
	Shy:On("SHY_HUD_RESIZED", function(box)
		Mine(box)
		if box ~= nil and box == column.head and TRAY.DockedVertical() then TRAY.Lay() end
	end)
	-- The head moved (or carried by a host it is docked to): the column goes with it now, not a frame later.
	Shy:On("SHY_HUD_MOVED", function(box)
		if box ~= nil and box == column.head then Top.Apply() end
	end)
	Shy:On("SHY_HUD_CARRIED", function(box)
		if box ~= nil and box == column.head then Soon() end
	end)
	-- In hand, the head crossed the screen's middle (HUD.Turns): the column turns over it now, as you drag.
	Shy:On("SHY_HUD_TURNED", function(box)
		if box ~= nil and box == column.head then Top.Apply() end
	end)
	Shy:On("SHY_HUD_SCALED", Mine)
	Shy:On("SHY_HUD_RESET", function(box, what)
		if what == "size" or not (Shy.core and Shy.core.db) then return end
		local db = Shy.core.db
		if box == column.head then
			db.headAlign, db.headGrow = nil, nil
			Top.Apply()
		elseif box == TRAY.box then
			db.trayAlign, db.trayGrow = nil, nil
			if TRAY.box then
				TRAY.box.dock.side = "BOTTOM"
				HUD.Apply(TRAY.box)
			end
			Top.Apply()
		end
	end)
	hooksecurefunc(HUD, "ResetAll", function()
		local db = Shy.core and Shy.core.db
		if db then db.headAlign, db.headGrow, db.trayAlign, db.trayGrow = nil, nil, nil, nil end
		if TRAY.box then
			TRAY.box.dock.side = "BOTTOM"
			HUD.Apply(TRAY.box)
		end
		Top.Apply()
	end)
	-- Placed again by anything else (a reset, another Edit Mode layout, a setup): a piece may be back in the
	-- column, or out of it. A piece living in Notifications stays anchored inside TRAY.house.
	hooksecurefunc(HUD, "Apply", Shy.Clocked("top: a box applied", function(box)
		if TRAY.In(box) then
			if box.docked or HUD.IsPlaced(box) then
				TRAY.Sync()
				TRAY.Lay()
			else
				TRAY.Seat(box, true)
			end
			return
		end
		Mine(box)
	end))
	hooksecurefunc(HUD, "SetHome", Shy.Clocked("top: a box given a home", Given))
	-- The game lays its top-centre widgets out again whenever one shows, hides or changes.
	-- (The game lays its widgets out every frame one of them changes: only where the column starts matters.)
	local started
	hooksecurefunc(UIWidgetTopCenterContainerFrame, "UpdateWidgetLayout", Shy.Clocked("top: the game's widgets laid out", function()
		local start = Start()
		if start == started then return end
		started = start
		Top.Apply()
	end))
	local events = CreateFrame("Frame")
	events:RegisterEvent("DISPLAY_SIZE_CHANGED")
	events:RegisterEvent("UI_SCALE_CHANGED")
	events:SetScript("OnEvent", Soon)
	Top.Apply()
	Soon()   -- and once every addon's login has made its boxes
end

function Top.Created()
	TRAY.headChecked = false
	S.footDirty = true
	S.topDirty = true
	if TRAY.begun then Soon() end
end

Shy.OnStarted(function()
	TRAY.begun = true
	TRAY.headChecked = false
	S.footDirty = true
	S.topDirty = true
	Begin()
end)
