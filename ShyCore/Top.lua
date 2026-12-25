-- Shy.Top: the column at the top middle of the screen. Its pieces are stacked, so they never overlap: the head
-- (Shy.Notices), the Notifications tray, the quest arrow, the zone's name, XP stats.
--
-- A piece joins the column through Shy.HUD.Create:
--   top = {
--       order = 30,                          -- lower is higher up
--       sample = function(parent) end,       -- creates a picture of the piece, as big as its box, for previews of the
--                                            -- screen. Without it, previews leave the piece out.
--       passing = true,                      -- it's only shown now and then, so previews draw it faint
--       empty = function() end,              -- true while it has nothing to show and needs no space. Call
--                                            -- Shy.Top.Apply() when that changes. Without it, a piece takes up space
--                                            -- while its box is shown.
--       game = { frame, ... },               -- it takes up space while one of these game frames is shown
--       wrap = true,                         -- puts it in the Notifications tray, or in a separate tray when you
--                                            -- move it (see "The tray")
--       head = true,                         -- this piece is the head. Its other fields are under "The drawer".
--   }
--
--   Shy.Top.Apply()       -- arranges the column again
--   Shy.Top.Plan(drawn, into)   -- where every piece goes, from the top: { { id, title, box, x, y, rel, width, height,
--                         -- scale, sample, passing }, ... }, in UIParent units. y: from the screen's top to the
--                         -- piece's top. x: how far the column is from the middle of the screen. rel: from the first
--                         -- piece's top. drawn: as if every piece was shown and none was moved, for previews.
--                         -- into: a table to fill, so nothing new is created.
--   Shy.Top.Foot()        -- how far below the screen's top the column ends. If the column was moved, only what's fixed
--                         -- at the top counts.
--   Shy.Top.Moved()       -- whether the column was moved away from the top of the screen
--   Shy.Top.Up()          -- whether the column is upside down (see below)
--   Shy.Top.Look(id, picture, width, height, away)   -- lets an addon draw one of the game's pieces (see Top.Look)
--
-- The head leads the column (HUD.Lead): the other pieces have no saved position, size or mover. Dragging any of
-- them drags the head, and all of them have its scale. In Edit Mode the head's mover covers the whole column. Without a
-- head, every piece can be moved separately.
-- In the lower half of the screen the column is upside down: the head stays where it is, and the rest goes above it,
-- the closest first. This changes while you drag (HUD.Turns). Event: SHY_TOP_TURNED (up).
--
-- A piece isn't in the column while something else gave it a home (HUD.SetHome, like ShyDock), while it's docked, or
-- while its `away` is true. It comes back when HUD.SetHome gives it its old place.
-- The column starts below the game's widgets at the top, like a battleground's score, and below bars docked there.

local Shy = Shy
local HUD, UI, Theme, Skin = Shy.HUD, Shy.UI, Shy.Theme, Shy.Skin
local C = UI.colors
-- The `top` a box was created with, or nil. Not box.top, which some windows use for something else.
local Of = HUD.TopOf

local Top = {}
Shy.Top = Top

local EDGE = 4    -- the space above the column
local SEAM = Shy.HUD.SEAM    -- the space between two pieces
Top.SEAM = SEAM
local ZONE = { w = 420, h = 84, line = 32 }    -- the game's zone name: the space for all of it, and one line's height

local gave = setmetatable({}, { __mode = "k" })     -- box -> the home the column last gave it
local at = setmetatable({}, { __mode = "k" })       -- box -> { pos, base }: where Apply last put it
local theirs = setmetatable({}, { __mode = "k" })   -- box -> true while something else gave it a home
local giving = false                                 -- true while the column itself calls HUD.SetHome

local function Same(a, b)
	return a ~= nil and b ~= nil and a[1] == b[1] and a[2] == b[2] and math.abs(a[3] - b[3]) < 0.01 and math.abs(a[4] - b[4]) < 0.01
end

local Soon, Widen      -- under "One piece" and "One width"
local Lead, Cover      -- under "One piece"
local Under, Indent    -- under "The drawer"
local Layer            -- under "The drawer"
local Relay            -- under "The tray"
-- The drawer. headBox: the head while the drawer is open, or nil. wrapping: the boxes that use it.
-- lastBox: the last one.
local wrapping = setmetatable({}, { __mode = "k" })
local headBox, lastBox
-- The Notifications tray (shy.top.tray): one HUD piece that holds all `wrap` pieces, like the death recap or timers.
-- It's docked to the head until you move it. In a table, because the file is close to Lua's limit of 200 locals.
--   pool      every `wrap` piece that could be in it. inside: the ones that are. items: the ones that are shown now
--   offsets   box -> how far down it goes
--   count     how many are shown. real: without Edit Mode's examples
--   want      the plate width the head needs so the tray fits under it. 0 when it isn't docked there
--   cellWide  how wide a cell is
--   house     its background, which also holds the pieces. lid: the head's shadow on it. sample: Edit Mode's example
--   fitting   true while it sizes itself. laying: true in TRAY.Lay
local TRAY = {
	pool = {}, items = {}, inside = {}, offsets = setmetatable({}, { __mode = "k" }),
	count = 0, real = 0, want = 0, cellWide = 0,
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
-- Where the column is, from the last Apply.
--   head   its head, or nil
--   x      how far it is from the middle of the screen
--   base   how far below the screen's top the pieces' positions start: 0, or the column's top if it was moved
--   home   how far below the screen's top the head goes when it isn't moved
--   up     whether it's upside down
--   above, below   how far it goes past the head's top and bottom
local column = { x = 0, base = 0, home = 0, up = false }
local watched = setmetatable({}, { __mode = "k" })

-- Arranges the column again when a frame is shown or hidden.
local function Watch(frame)
	if watched[frame] then return end
	watched[frame] = true
	frame:HookScript("OnShow", function() Soon() end)
	frame:HookScript("OnHide", function() Soon() end)
end

-- What to sort by: `order`, except that `wrap` pieces come right after the head.
local function Rank(box)
	local h = headBox or TRAY.Head()
	if h and box ~= h and (wrapping[box] or (Of(box) and Of(box).wrap and not Of(box).head)) then
		return Of(h).order + Of(box).order / 1000
	end
	return Of(box).order
end

-- Tables that are reused, so arranging the column creates none. There's one per caller, because one can run while
-- another is still reading its list.
local S = { lead = {}, wrap = {}, plan = {}, applied = {}, inside = {}, now = {}, takes = {}, foot = {}, footMembers = {},
	topBoxes = {}, topDirty = true, topCount = -1 }

local function CollectTop(box)
	if not box.foreign and Of(box) then S.topBoxes[#S.topBoxes + 1] = box end
end

-- Updates S.topBoxes, every box with a `top`, if any box was created since.
local function SyncTopBoxes()
	local count = HUD.Count and HUD.Count() or -1
	if not S.topDirty and count == S.topCount then return end
	S.topDirty, S.topCount = false, count
	TRAY.headChecked = false
	S.footDirty = true
	wipe(S.topBoxes)
	HUD.Each(CollectTop)
end

-- Adds a box to S.filling if it's in the column. With a head, `wrap` pieces go in the tray instead: they're added to
-- S.trayFilling, and to S.filling only for Top.Plan.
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

-- Fills `list` (or a new table) with the boxes in the column, from the top.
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

-- Whether a piece takes up space now. In Edit Mode: whether it has an outline there (box.traced).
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

-- How far below the screen's top the column starts: below the bars docked there, or below the game's widgets if they go
-- further down.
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

-- Whether you moved the head, or docked it to another piece.
local function Moved(head)
	return head ~= nil and (HUD.IsPlaced(head) or HUD.Docked(head) ~= nil)
end

function Top.Moved()
	return Moved(column.head)
end

-- Returns how far the column is from the middle of the screen, and how far its first piece is below the top. If the
-- head was moved, that depends on where the head is. rel: how far the head is below the first piece.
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

-- Turns a plan upside down: what comes after the head goes above it, the closest first, and what comes before it goes
-- below. takes: which pieces take up space. at: the head's index.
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

-- Fills `list` with the plan, reusing the tables in it. members: a table to use for Members. drawn: see Top.Plan.
-- Returns the list, the head, how far it is below the first piece, and whether the column is upside down.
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
			-- A piece that's hidden or was moved takes up no space, but it still gets a position, for when it's back.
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

-- into -> the table PlanInto uses for its members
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

-- For things that go below the column without being part of it.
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

-- A visible piece slides to its new position, but not in combat.
local GLIDE = 0.2   -- seconds
local gliding = setmetatable({}, { __mode = "k" })   -- box -> { from, to, at }: positions as in Home, and when it started
local glider

-- Sets a piece's home. pos: how far below column.base. If the head was moved, its home stays at the top of the
-- screen, so you can drop it there again.
local function Home(box, pos)
	local _, shift = Indent(box)
	local x, y, scale = column.x, column.base + pos, nil
	if box == column.head and Moved(box) then
		x, y = 0, column.home
	elseif box.leader then
		scale = box.leader:GetScale()
	end
	-- Reuse the last table if nothing changed.
	local px, home = x + shift * (scale or 1), gave[box]
	if not (home and home[3] == px and home[4] == -y) then
		home = { "TOP", "TOP", px, -y }
		gave[box] = home
	end
	giving = true
	if not Same(box.defaultPoint, home) or box.givenScale ~= scale then HUD.SetHome(box, home, scale) end
	giving = false
end

-- Where a sliding piece is now, and how far along that is (0 to 1).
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

-- Ends every slide at once.
function Top.Settle()
	for box, g in pairs(gliding) do
		gliding[box] = nil
		Home(box, g.to)
	end
	if Top.Follow then Top.Follow(true) end
end

local FOLD = 8                 -- how far a new piece slides in
local wasUp = setmetatable({}, { __mode = "k" })
local arranging, again = false, false

-- While you drag the head, the other pieces are attached to it so the game moves them together. This attaches them
-- again in their new positions, after the column turned upside down.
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

-- The trays come first, because they can change size and the plan needs the new sizes. If something in here calls Apply
-- again, it runs again on the next frame.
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
	-- If the column was moved, positions count from the column's top. So moving it changes no positions, and nothing slides.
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
		-- Another base: the column was moved, so don't slide.
		if kept and math.abs(kept.base - column.base) > 0.01 then was, g, gliding[box] = nil, nil, nil end
		if kept then kept.pos, kept.base = pos, column.base else at[box] = { pos = pos, base = column.base } end
		local up = Showing(box)
		local arriving = up and wasUp[box] == false
		wasUp[box] = up
		if arriving and was and not quiet and not HUD.IsUnlocked() and not Top.Hung(box) then
			-- A new piece slides away from the head.
			local from = column.up and pos + FOLD or pos - FOLD
			gliding[box] = { from = from, to = pos, at = now }
			Home(box, from)
			glider = glider or CreateFrame("Frame")
			glider:SetScript("OnUpdate", Glide)
		elseif g and math.abs(g.to - pos) < 0.01 then
			-- It's already sliding there.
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
		if HUD.IsDragging(head) then Rehang(plan, head, headAt) end
	end
	-- The tray goes on the side its "Grow vertically" says. On Auto, it's below the head, or above if the column is upside
	-- down.
	local trayTurned = false
	if TRAY.box and TRAY.DockedVertical() and not HUD.DockedByHand(TRAY.box) then
		local tg = Shy.core and Shy.core.db and Shy.core.db.trayGrow
		local wantSide
		if tg == "UP" then wantSide = "TOP"
		elseif tg == "DOWN" then wantSide = "BOTTOM"
		else
			wantSide = up and "TOP" or "BOTTOM"
			-- If the head is docked to another piece, that piece is on the other side.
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
	if TRAY.Reseat then TRAY.Reseat() end
	if Top.Follow then Top.Follow() end
	arranging = false
	if again then
		again = false
		Soon()
	end
end

-- Calls Top.Apply on the next frame, once, however often it's called before that.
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

-- Runs after HUD.SetHome. If something else gave the box a home, it leaves the column. If it's the place the box was
-- created with, or the last one the column gave it, it comes back.
local function Given(box, point)
	if giving or box.foreign or not Of(box) then return end
	theirs[box] = not (Same(point, box.madePoint) or Same(point, gave[box])) or nil
	if theirs[box] then gliding[box] = nil end
	Soon()
end

-- One piece
--
-- The head leads the other pieces in the column (HUD.Lead), and the tray leads the ones in it.

local turns = setmetatable({}, { __mode = "k" })
-- For HUD.Turns. With this as the height that has to fit below the head, the column turns upside down when the head's
-- middle crosses the middle of the screen.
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

-- Puts an invisible frame over the whole column, without the tray, for HUD.Cover: the head's mover, snapping and
-- docking use it instead of the head. It's attached to the head, so it moves with it.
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
	local top, foot, wide, headTop, headFoot = nil, nil, head:GetWidth() * head:GetScale(), nil, nil
	for _, piece in ipairs(plan) do
		if piece.box == head then headTop, headFoot = piece.y, piece.y + piece.height end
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
	column.above, column.below = headTop - top, foot - headFoot
end

-- One width
--
-- Every piece is as wide as the widest one needs to be.
--   Top.Want(box, plate)   -- sets the width a piece needs. For the head: its plate's. For a tray: its box's
--                          -- (Tray:Fit does it).
--   Top.Width(box)         -- the width to use. In the tray: a cell's. 0 for a piece that isn't in the column.
--                          -- Without a box: the column's.
--   Top.SPINE              -- half the width of the head's circle. The head's box is that much wider than its plate
--                          -- on each side, so the plate is centered.
-- Event: SHY_TOP_WIDTH (width). Lay your piece out again then.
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
		Relay()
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

function Top.Width(box)
	if box and TRAY.inside[box] and TRAY.cellWide > 0 then return TRAY.cellWide end
	if box and (theirs[box] or box.docked or (HUD.IsPlaced(box) and box ~= column.head)) then return 0 end
	return box and width - (Indent(box)) or width
end

-- Building blocks
--
-- Top.Make creates the parts the head and the pieces around it are built from.
--
-- A plaque is a plate behind some text: a housing in the current look, fitted to the plaque's area. Its older textures
-- (head, mid, tail and shade, with pointed ends) are still created and placed, but Make.Look hides them.
--   Plaque(f, tall) -> p       creates one on f. tall: the head's, 34 units high instead of 18
--   Shape(f, p, top, from, bare, tall)   places it on f: `top` below f's top, and from `from` to f's right end.
--                              bare: the left end goes behind a circle. tall: its height
--   Look(p)                    updates it for the current look. Call it when it's shown.
--   Material(f, p, area) -> p  for a plaque you drew yourself. area: the region the housing goes on
--   Fill(p, frame)             keeps a frame (Drain's, a status bar) inside the housing's border
--   FillIn(p) -> left, top, right, bottom   how far inside the border that is
--   Shade, ShadeShape, ShadeAlpha   the plaque's old shadow
--
--   PlateMask(f, tall) -> mask     a mask as high as a plate and MASK wide. Attach its right side to the plate's.
--   Hatch(f, mask, tall) -> texture   the woven pattern that fills bars
--   Drain(f, tall) -> d        a bar with that pattern (see below)
--   Ring(f) -> texture         the ring around an icon, RING wide. Its texture is FACE wide.
--   House(f)                   a tray's background
--   Cell, Heading, Still       see "The tray"
--   SeatSign, Light, SIGNS     see "Signs"
local Make = { TALL = 18, TOP = 3, POINT = 8, TALL_HIGH = 34, TALL_POINT = 15, REACH = 6,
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

-- Same arguments as Make.Shape.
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
	-- The new frame is p.area. Shape places it.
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

-- p: a table that can have your own textures as head, mid, tail and shade (a texture, or what Make.Shade returns).
-- Make.Look hides them, since the housing replaces them.
local plaques = setmetatable({}, { __mode = "k" })
function Make.Material(f, p, area)
	p.owner, p.area, p.kit, p.fills = f, area, Skin.NewKit(), {}
	p.housing = { key = "plaque", panel = true, hud = true, mini = true, brackets = false, fill = C.tip, to = area }
	plaques[p] = true
	return p
end

-- Places the frames given to Make.Fill, if there's a new one or the border's size changed.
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

local themed, lastLook, lastStamp = 1, nil, nil   -- themed: counts theme changes. p.dressed is its value when p was updated.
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
-- The kit updates the housings itself, at Turns.RANK.first. This only fits the fills and the floor again, after that,
-- and only if the look changed.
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

function Make.FillIn(p)
	local l, t, r, b = UI.LookInside(p and p.look)
	local least = UI.LookFillInset()
	return math.max(l, least), math.max(t, least), math.max(r, least), math.max(b, least)
end

-- The drawer
--
-- A panel that slides out from under the head's plate and holds the head's list (the notices). It starts right of
-- the circle and goes a bit under the plate. When the column is upside down, it opens upwards.
-- The Notifications tray looks the same but is a separate piece (TRAY), docked to the head. It uses the same measures.
--
-- The head's fields in `top`:
--   foot = function() end      how far its plate's bottom is above its box's bottom
--   crown = function() end     how far its plate's top is below its box's top
--   hangs = function() end     returns a frame to put in the drawer, or nil. The drawer is open while it's shown.
--
--   Top.Hung(box)         -- whether a piece is in the tray, or in the drawer
--   Top.Hanging()         -- whether the drawer is open, or the tray is shown and docked to the head
--   Top.Bay()             -- left, right, lip: how far the drawer's contents are from the plate's left end, from its
--                         -- right end and from its bottom
--   Top.Drawer()          -- the tray's background while the tray is shown, or else the drawer's frame if it's open,
--                         -- or nil
--   Top.TrayBox()         -- the tray's box, or nil if it was never needed
-- Event: SHY_TOP_HUNG (open) when Top.Hanging may have changed.
local headPlaque                                       -- the head's plaque while the drawer is open
-- GAP     between the circle and the drawer
-- TUCK    how far it goes under the plate, at least
-- INSET   how far its right end is from the plate's
-- SLIDE   how fast it opens: the share of the distance left that it covers per second
-- NEAR    how close counts as arrived
-- BORDER  its border's thickness if the look has none
-- LID, SHADE   the plate's shadow on it: how long it is, and its alpha
-- OVER    how many frame levels above the head that shadow is. The list's rows are about 30 above it.
local WRAP = { GAP = 3, TUCK = 4, INSET = 10, SLIDE = 16, NEAR = 0.25, BORDER = 4, LID = 6, SHADE = 0.34, OVER = 40 }
-- In UIParent units:
--   l, r     its sides
--   fix      its edge under the plate
--   at, to   its other edge now, and where that's going
--   laid     { left, bottom, right, top } as last placed
-- on: the head it's set up for. bayL, bayR: the border's sides when Top.Bay was last called. dirty: Follow has to run.
local drawer

-- The column piece a plaque is on, or nil.
local function BoxOf(p)
	if p.box == nil then
		local f = p.owner
		while f and not (f.id and Of(f) and HUD.Find(f.id) == f) do f = f:GetParent() end
		p.box = f or false
	end
	return p.box or nil
end

function Make.House(f)
	UI.Panel(f, { hud = true, mini = true, brackets = false, line = false, fill = C.tip })
end

-- The space cells leave for a background's border: left, top, right, bottom (see UI.LookBed).
local function Sides(f)
	local h = f.shyLook
	if h then return UI.LookBed(h, UI.Per(f)) end
	return WRAP.BORDER, WRAP.BORDER, WRAP.BORDER, WRAP.BORDER
end

-- Sets the shadow's direction: dark on the side of the plate.
local function Shade(lid, up)
	if up then
		Shy.Gradient(lid.shade, "VERTICAL", 0, 0, 0, WRAP.SHADE, 0, 0, 0, 0)
	else
		Shy.Gradient(lid.shade, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, WRAP.SHADE)
	end
end

local ColumnInHand
-- The drawer's driver. While the column is dragged, it only runs Follow if the mouse moved. hx, hy: where that was.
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

-- Returns the drawer, creating it if needed. Follow shows it.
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

-- Puts the drawer in the head's strata, one level below the head, and its shadow above the contents. This has to happen
-- at login: windows are raised when they open, so the drawer mustn't change its level after that.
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

-- Returns the drawer's Sides and its lip: how far the first cell is from the plate, so it doesn't touch a border the look
-- draws outside the plate (UI.LookOut). 0 in most looks. Cached, because it's needed often. The size matters because some
-- borders grow with it.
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

-- How far the drawer goes under the plate: enough to hide its border there.
local function Tuck(up)
	local _, t, _, b = Bed()
	return math.max(WRAP.TUCK, up and b or t)
end

-- The space from the drawer's contents to the next piece.
local function Below(up)
	local _, t, _, b, lip = Bed()
	return (up and t or b) + lip + Top.SEAM
end

function Top.Hung(box)
	if box == nil then return false end
	if TRAY.inside[box] then return true end
	return headBox ~= nil and box ~= headBox and wrapping[box] == true
end

function Top.Hanging()
	return headBox ~= nil or (TRAY.box ~= nil and TRAY.box:IsShown() and TRAY.DockedVertical())
end

function Top.Bay()
	local l, _, r, _, lip = Bed()
	drawer.bayL, drawer.bayR = l, r   -- if the border changes after this, Follow lays everything out again
	return Top.SPINE + WRAP.GAP + l, WRAP.INSET + r, lip
end

-- How much narrower a piece is than the column because it's in the drawer, and how far that moves its middle to the
-- right. 0, 0 outside of it.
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

-- The frame from the head's `hangs`, if it's shown.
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

-- The space to leave below a piece, or above it if `up`. For the head that includes the open drawer and the tray.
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
	if wrapping[box] then return box == lastBox and Below(up) or 0 end
	return Top.SEAM
end

-- A region's left, bottom, right and top in UIParent units, or nil.
local function RectOf(region)
	local x, y, w, h = region:GetRect()
	if not x or issecretvalue(x) or issecretvalue(w) or not w or w <= 0 or h <= 0 then return end
	local k = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return x * k, y * k, (x + w) * k, (y + h) * k
end

-- The lower of `far` and the region's bottom. If `up`, the higher of `far` and its top.
local function Reach(far, region, up)
	local _, bottom, _, top = RectOf(region)
	if not bottom then return far end
	if up then return math.max(far or top, top) end
	return math.min(far or bottom, bottom)
end

-- Where the open drawer goes: left, bottom, right, top in UIParent units. nil if nothing in it is shown.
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
	local _, t, _, b = Bed()
	left, right = left + Top.SPINE + WRAP.GAP, right - WRAP.INSET
	if up then return left, top - Tuck(true), right, far + t end
	return left, far - b, right, foot + Tuck()
end

-- By `up`: the points the shadow is attached with, on the side of the plate, and the sign of its offset.
local LID = { [false] = { "TOPLEFT", "TOPRIGHT", -1 }, [true] = { "BOTTOMLEFT", "BOTTOMRIGHT", 1 } }

-- Places the drawer around its contents, and slides it. elapsed: from the driver. true: go there at once. nil: it was
-- called from outside and only starts the driver. Returns whether it has to run again next frame.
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

-- Works out headBox and wrapping: whether the drawer is open, and for what.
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
		Relay()
		Widen()
		Soon()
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

-- "Grow across" and "Grow vertically" are saved in ShyCoreDB as headAlign, headGrow, trayAlign and trayGrow. nil means
-- the default: "CENTER" across, "auto" vertically.

-- Which side stays in place when a box changes width: "CENTER", "LEFT" or "RIGHT". pref "auto" depends on which third
-- of the screen the box is in.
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

-- Whether the tray grows upwards.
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

-- Resizes a box. If you moved it, the side given by `align` ("LEFT", "RIGHT", "CENTER") stays in place, and its top, or
-- its bottom if `up`. oldL, oldB, oldW, oldH: where it was, if something like HUD.Made has already resized it.
-- Does nothing while you're resizing the box by hand. It doesn't use HUD.HeldBy, because that would also change how
-- resizing by hand works.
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

-- A label with a dropdown, for the options in Edit Mode.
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
					TRAY.Changed(head)
				end, width)
			own.grow = PanelRow(panel, "Grow vertically", TRAY.GROW,
				function() return Shy.core and Shy.core.db and Shy.core.db.headGrow or "auto" end,
				function(v)
					if Shy.core and Shy.core.db then Shy.core.db.headGrow = v ~= "auto" and v or nil end
					TRAY.Changed(head)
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
Shy:On("SHY_HUD_STACK", function(host)
	if host == HUD.ScreenEdge("top") then Soon() end
end)
-- Another look or font changes the sizes in the trays. Other theme changes, like the accent, don't.
S.worn = {}
Shy:On("SHY_THEME", function()
	local worn, look, stamp, font = S.worn, Theme.Look(), Theme.LookStamp(), Theme.FontShown()
	if worn.look == look and worn.stamp == stamp and worn.font == font then return end
	worn.look, worn.stamp, worn.font = look, stamp, font
	Relay()
	Widen()
	Soon()
end)

-- Creates the housing the first time. Later theme changes are handled by the kit and by Make.Refit.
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

function Make.Hatch(f, mask, tall)
	local t = f:CreateTexture(nil, "BORDER", nil, 3)
	Skin.Hatch(t, tall)
	t:AddMaskTexture(mask)
	return t
end

function Make.PlateMask(f, tall)
	local mask = f:CreateMaskTexture()
	-- Any solid texture works here. The mask is a rectangle.
	UI.Mipped(mask, Shy.MEDIA .. "HoverPlaqueMid", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetSize(Make.MASK, tall and Make.TALL_HIGH or Make.TALL)
	return mask
end

-- A bar whose pattern doesn't move while it fills or empties. In a normal status bar it would, because the texture is
-- cropped. Here the full pattern is behind a frame that clips it, and that frame ends where a hidden status bar's fill
-- does. So the share can be a secret value.
-- Returns a frame to place like a bar, with d:Share(share) (0 to 1), d.fill (the texture to tint) and d.mask.
function Make.Drain(f, tall)
	local d = CreateFrame("Frame", nil, f)
	d.mask = Make.PlateMask(d, tall)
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

function Make.Ring(f)
	local ring = f:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(ring, Shy.MEDIA .. "Dial")
	ring:SetSize(Make.FACE, Make.FACE)
	ring.look = UI.LookRing(ring, Make.RING)   -- the look's border. ring.look:Plain(false) hides it, to show the ring's color.
	return ring
end

-- The tray
--
-- A tray is a list of cells, like timers or messages. `wrap` pieces have one each. While they're in the Notifications
-- tray they share its background, and in a deck the deck's. Everywhere else each piece draws a background and border,
-- and you can change its width.
--
--   Top.Tray(box, { least = 150, lay = function() end }) -> tray
--       Gives a piece a tray. least: the smallest width for the cells. lay: places the cells and calls tray:Fit. It's
--       called again when the width, the look or the direction changes.
--   tray:Fit(need, tall) -> width, left, top
--       Sizes the box. need: the width the widest cell needs. tall: the height of all cells, 0 for none. Returns a
--       cell's width, and how far the first one is from the box's left and top. Also in tray.width, .inset and .top.
--   tray:Fix(width)     sets the width, for a deck. nil: back to the width from tray:Fit.
--
--   Top.Make.Cell(parent, kind) -> cell     kind: "Button" for one you can click
--   cell:Set({
--       icon = file, mark = color,          -- a picture, and a quality color for its border. Or:
--       sign = name,                        -- a name from Shy.Hover.GLYPHS. Or:
--       file = path,                        -- your own art, for CELL.GLYPH units
--       color = color,                      -- tints the sign and its background
--       name, nameColor, right, rightColor, -- text on the left and right
--       room = 30,                          -- the least width to keep for `right`, if it changes later
--       fill = color,                       -- makes the cell a bar
--       indent = 1,
--       tab = false, said, saidColor, strip = color,   -- only centered text, with a colored line on the left
--   }) -> need                              -- the width it needs, or nil if text is secret. Also in cell.need.
--   cell:Share(share)   the bar, 0 to 1. Can be secret.
--   cell:Pulse(p)       a light for when something changes, from 1 down to 0
--   cell:Gleam(u)       a light that crosses the bar, 0 to 1. nil hides it.
--   cell:Rule(on)       the line above it. Turn it off for the first cell.
--   cell:Hot(on)        the mouse is on it
--   cell:Dim(on)        the bar is paused
--   Top.Make.Heading(parent) -> heading     has heading:Set({ sign or file, title, color }) -> need and :Rule(on)
--   Top.Make.Still(frame, wide, rows) -> frame     a picture of a tray with these cells and headings
--   Top.Make.CELL       sizes: ROW is a cell's height, RULE the line between two, HEAD a heading's height
local CELL = {
	ROW = 20, RULE = 1, TAB = 20, GLYPH = 12, PAD = 8, GAP = 10, INDENT = 14, STRIP = 2, LIGHT = 12,
	HEAD = 16, HEADING = UI.TYPE.small, HAIR = 24, NAME = UI.TYPE.label, RIGHT = UI.TYPE.body, SAID = UI.TYPE.label,
	LEAST = 120,              -- a tray's smallest width
	-- Alphas:
	LINE = 0.22,              -- the lines between cells
	WASH = { 0.10, 0.36 },    -- the color behind a sign, at the bottom and the top
	BAND = 0.14,              -- the color behind a heading, at the top
	FILL = 0.75, PAUSED = 0.45, TIP = 0.6, GLEAM = 0.45, HOT = UI.HOVER.row, FLARE = 0.9,
}
Make.CELL = CELL
-- Works out NAME_Y and RIGHT_Y, so a cell's name and its text on the right are on the same baseline although their
-- fonts differ. In Russian the name uses the rounded font too.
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

-- The width a string needs, or nil if it's secret.
local function Wide(fs)
	local w = fs:GetUnboundedStringWidth()
	if w == nil or issecretvalue(w) then return nil end
	return w
end

local function Even(w) return 2 * math.ceil(w / 2) end

local function Hair(parent)
	local t = parent:CreateTexture(nil, "ARTWORK", nil, 3)
	t:SetColorTexture(1, 1, 1, 1)
	UI.Tint(t, Theme.skin.metal, CELL.LINE)
	return t
end

local CellOf = {}

-- Creates the slot for a cell's icon.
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
		-- The name ends before the text on the right. Without any, it gets the whole width: attached to an empty string, the
		-- gap would cut it off.
		local said = Wide(self.right)
		local name = Wide(self.name)
		local right = math.max(said or 0, d.room or 0)
		self.right:ClearAllPoints()   -- the font may have changed RIGHT_Y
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
	-- The bar works like Make.Drain's.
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
	local over = CreateFrame("Frame", nil, c)
	over:EnableMouse(false)
	over:SetAllPoints()
	over:SetFrameLevel(bar:GetFrameLevel() + 3)
	c.over = over
	c.hot = over:CreateTexture(nil, "BACKGROUND", nil, 1)
	c.hot:SetAllPoints()
	c.hot:SetColorTexture(1, 1, 1, CELL.HOT)
	c.hot:Hide()
	-- A bright line where the bar ends.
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

-- wide: with the border. The height comes from the rows.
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

-- The head's box, or nil. Works before the first Apply. If there's none, it searches again once a box was created.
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

-- Whether it's docked above or below the head. Then the head decides its width and scale.
function TRAY.DockedVertical()
	if not TRAY.DockedToHead() then return false end
	local side = HUD.Docked(TRAY.box)
	return side == "BOTTOM" or side == "TOP"
end

function TRAY.In(box)
	return box ~= nil and TRAY.inside[box] == true
end

-- The tray's `dock.offset`: how far it's moved from where HUD would dock it, in UIParent units. nil on other hosts.
-- It starts right of the head's circle, and goes a bit closer to the plate, but not so close that it touches the head.
-- HUD docks it to the head's cover. That includes the pieces after the head, like XP stats, but the tray goes before
-- them, where Under leaves space for it. If the head's list is open on that side, the tray goes after the list.
function TRAY.DockOffset(_, host, side)
	if host ~= TRAY.Head() or (side ~= "BOTTOM" and side ~= "TOP") then return nil end
	local ui = UIParent:GetEffectiveScale()
	local hs = host:GetEffectiveScale() / ui
	local headW = host:GetWidth() * hs
	local headFaceW = host.cover and (host.cover:GetWidth() * host.cover:GetEffectiveScale() / ui) or headW
	local padL = math.max(0, (headFaceW - headW) / 2)
	local ox = padL + (2 * Top.SPINE + WRAP.GAP) * hs
	local tuck = math.min(3, math.max(0, HUD.Seam() - 1))
	local up = side == "TOP"
	local toward = tuck * hs + (host.cover and (up and column.above or column.below) or 0)
	local list = host == headBox and up == (column.up == true) and Hangs(host)
	if list then
		local scale = host:GetScale()
		local edge = up and Of(host).crown or Of(host).foot
		toward = toward - (Lip() - (edge and edge() or 0) * scale + list:GetHeight() * scale + Below(up) - Top.SEAM)
	end
	return ox, up and -toward or toward
end

-- Docks the tray again if DockOffset changed, for example because the head's list was opened.
function TRAY.Reseat()
	local box = TRAY.box
	if not box or HUD.IsDragging(box) or not TRAY.DockedVertical() then return end
	local ox, oy = TRAY.DockOffset(box, TRAY.Head(), (HUD.Docked(box)))
	if not ox or (TRAY.ox and math.abs(TRAY.ox - ox) < 0.01 and math.abs(TRAY.oy - oy) < 0.01) then return end
	TRAY.ox, TRAY.oy = ox, oy
	HUD.Apply(box)
end

-- After a choice in Edit Mode's options for `box`. box2: another piece it also changed, or nil.
function TRAY.Changed(box, box2)
	Top.Apply()
	if HUD.Undo then
		HUD.Undo.Note(box, "changed")
		if box2 then HUD.Undo.Note(box2) end
	end
	if HUD.Panel and HUD.Panel.Refresh then HUD.Panel.Refresh() end
end

-- Puts a piece in the tray's background frame, so the game moves and scales them together. Does nothing if it's already
-- in the right place, unless `force`.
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

-- Returns the tray's box, creating it if needed.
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
			label = "Under Notices",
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
					TRAY.Changed(box, TRAY.DockedVertical() and TRAY.Head() or nil)
				end, width)
			own.grow = PanelRow(panel, "Grow vertically", TRAY.GROW,
				function() return Shy.core and Shy.core.db and Shy.core.db.trayGrow or "auto" end,
				function(v)
					if Shy.core and Shy.core.db then Shy.core.db.trayGrow = v ~= "auto" and v or nil end
					TRAY.Changed(box)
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

-- Works out which `wrap` pieces are in the tray. Pieces you moved, or that are docked, aren't.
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
	-- Dock it to the head, unless you moved it away (saved.dock == false).
	if TRAY.box and TRAY.Head() and not HUD.IsPlaced(TRAY.box) and HUD.Docked(TRAY.box) == nil then
		local saved = Shy.core and Shy.core.db and Shy.core.db.hud and Shy.core.db.hud[TRAY.box.id]
		if not (saved and saved.dock == false) then HUD.Apply(TRAY.box) end
	end
end

-- Sizes the tray for the pieces that are shown, and places them in it.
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

	-- In Edit Mode, an empty tray shows one example cell.
	local fallback = TRAY.count == 0 and HUD.Sampling(box)
	local show = TRAY.count > 0 or fallback
	if not show then
		if TRAY.sample and TRAY.sample:IsShown() then TRAY.sample:Hide() end
		if lid:IsShown() then lid:Hide() end
		local oldWant = TRAY.want
		TRAY.want = 0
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

	-- Use the head's scale, unless you scaled the tray.
	local head = TRAY.Head()
	if vert and head then
		local saved = Shy.core and Shy.core.db and Shy.core.db.hud and Shy.core.db.hud[box.id]
		if not (saved and saved.scale) then
			local hs = head:GetScale()
			if math.abs(box:GetScale() - hs) > 0.001 then box:SetScale(hs) end
		end
	end

	-- padL: how far the head's cover goes past the head on the left. DockOffset uses it too, so the tray has to be docked
	-- again when it changes.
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

	local totalH = math.max(tall, CELL.ROW) + bt + bb
	-- For ResizeAnchored, because HUD.Made can resize the box before that.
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
		-- Under the plate: bay is the space left free next to the circle and at the plate's right end.
		local bay = Top.SPINE + WRAP.GAP + WRAP.INSET
		TRAY.want = (TRAY.count > 0 or fallback) and math.max(0, need + bl + br + bay) or 0
		local plateW = math.max(head:GetWidth() - 2 * Top.SPINE, TRAY.want)
		boxWide = math.max(CELL.LEAST + bl + br, plateW - bay)
		cellWide = math.max(1, boxWide - bl - br)
	elseif sizing then
		-- While you resize it by hand, only the cells follow.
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

	-- The plate's shadow, while it's docked to the head.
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
	-- The piece's background, for when it isn't in the Notifications tray.
	local house = CreateFrame("Frame", nil, box)
	house:EnableMouse(false)
	house:SetAllPoints()
	house:SetFrameLevel(box:GetFrameLevel())
	Make.House(house)
	house:Hide()
	local tray = setmetatable({ box = box, house = house, least = opts.least or 0, lay = opts.lay, inset = 0,
		width = opts.least or 0 }, Tray)
	trays[box] = tray
	-- You can change its width while it's a separate piece. The height always comes from its cells.
	tray.grip = {
		wide = true, points = { "LEFT", "RIGHT" }, min = { math.max(tray.least, CELL.LEAST), CELL.ROW },
		flow = function() if not tray.fitting and tray.lay then tray.lay() end end,
		given = function() return box.docked == true or box.leader ~= nil or tray.fixed ~= nil end,
	}
	if box.grip == nil then box.grip = tray.grip end
	return tray
end

-- fitting is true while something in here could call `lay` again.
function Tray:Fit(need, tall)
	local box = self.box
	local bare = Top.Hung(box) or box.docked == true
	local l, t, r, b = 0, 0, 0, 0
	if not bare then l, t, r, b = Sides(self.house) end
	need = math.max(need or 0, self.least)
	self.fitting = true
	Top.Want(box, tall > 0 and need + l + r or 0)
	self.fitting = nil
	local planned, high = math.max(need + l + r, Top.Width(box)), math.max(tall, CELL.ROW) + t + b
	local wide = self.fixed or (TRAY.In(box) and TRAY.cellWide > 0 and TRAY.cellWide) or planned
	-- A separate piece can have a width you gave it.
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

local function LayTray(tray)
	if tray.lay and not tray.fitting then tray.lay() end
end
-- Calls every tray's `lay`. A hidden one waits until it's shown.
function Relay()
	for box, tray in pairs(trays) do
		if not Shy.WhenSeen(box, tray, LayTray) then LayTray(tray) end
	end
end

-- Signs
--
-- The icons in the head's circle.
--   Top.Make.SIGNS      the names of the big ones, which fill the circle. In the order they are in HeadSigns.blp.
--   Top.Make.SeatSign(texture, sign, ring, at, lift) -> whether it's a big one
--                       Puts a sign in the middle of the region `at`. sign: a name from SIGNS or Shy.Hover.GLYPHS, or a
--                       file. ring: the circle's width. lift: how far up to move a small one.
--   Top.Make.Light(color) -> { r, g, b }   a brighter version. color: a palette table, { r, g, b } or a function.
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

-- Return to Graveyard
--
-- A round button next to the head that replaces the game's (GhostFrame). PortGraveyard isn't protected, so an addon can
-- call it. The game's button is made invisible and put under ours, small enough that you can't click it.
--   Top.Graveyard.New(parent) -> button
local SPIRIT = Theme.SIGN.spirit
local SPIRIT_ICON = "Interface\\Icons\\spell_holy_guardianspirit"
local GRAVE_RING, GRAVE_FACE = 34, 42   -- the ring's size, and its texture's
local GRAVE_ICON = 28
local GRAVE_ZOOM = 0.08                 -- cuts off the icon's border
local GRAVE_GAP = 10                    -- between the plate and the ring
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

local own                      -- the button
local ghostKit                 -- hides the parts of the game's button
local seatingGhost = false

-- Puts the game's button under ours. seatingGhost: SetPoint is hooked and would call this again.
local function SitGhost()
	if seatingGhost or not own then return end
	seatingGhost = true
	local fit = math.min(GRAVE_RING / GhostFrame:GetWidth(), GRAVE_RING / GhostFrame:GetHeight())
	GhostFrame:SetScale(own:GetEffectiveScale() / UIParent:GetEffectiveScale() * fit)
	GhostFrame:ClearAllPoints()
	GhostFrame:SetPoint("CENTER", own, "CENTER", 0, 0)
	seatingGhost = false
end

-- Shows the button while you're a ghost and can go back.
local ghostWatch = CreateFrame("Frame")
local function Ghosted()
	own:SetShown(UnitIsGhost("player") and CanPortGraveyard())
	SitGhost()
end

-- Attaches the button to the head's plate, in the head's strata, so windows cover it.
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

-- The game's zone name
--
-- The game shows and hides it by itself. It's attached to a separate box (game.zone), which is only shown in Edit Mode,
-- with a picture of the name.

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

-- Attaches a game frame to the top of a box and gives it the box's scale, again whenever the game moves it. with: other
-- frames that only get the scale.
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

local stands = {}   -- id -> { box, own = the function for the game's look, frames = function -> its frame, size }
local looks = {}    -- id -> { picture, width, height, away }, from Top.Look

-- Updates a box's picture and size.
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

-- For an addon that replaces the art of one of the game's pieces (id "game.zone"). picture(parent) creates its picture,
-- for Edit Mode and previews. width, height: its size. away: true if it's shown somewhere else, like in the head, so the
-- box leaves the column. Without a picture, it goes back to the game's look.
function Top.Look(id, picture, width, height, away)
	looks[id] = picture and { picture = picture, width = width, height = height, away = away or nil } or nil
	Dress(id)
	Soon()
end

-- Creates the box for a game piece. game: its frames. The box takes up space while one of them is shown.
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
	-- The rest of the button waits for the head, which is created later in this login (SHY_HEAD).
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
	-- ZoneTextFrame is attached by its middle, half a line down, so the name's first line starts at the box's top. The
	-- game attaches the other lines to that one.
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
	-- When the head moved, don't wait for the next frame, or the rest would lag behind.
	Shy:On("SHY_HUD_MOVED", function(box)
		if box ~= nil and box == column.head then Top.Apply() end
	end)
	Shy:On("SHY_HUD_CARRIED", function(box)
		if box ~= nil and box == column.head then Soon() end
	end)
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
	-- A reset or another layout can bring a piece back into the column or take it out, without an event. HUD.Apply also
	-- moves pieces out of the tray, so they have to be put back.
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
	-- The game can call this every frame while a widget changes, so only do something if the column's start moved.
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
	Soon()   -- again, once every addon has created its boxes
end

-- HUD.Create calls this for a new box.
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
