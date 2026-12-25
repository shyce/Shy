-- One long stone background behind the bottom row of the game's layouts, as in Classic. Only for looks with a `slab`
-- (UI\Looks.lua). ShyCore's Slab.lua draws it. This file measures the row and decides what goes in it.
--
-- It holds the main bar, plus the menu, bags and experience bar while they touch it.
--
-- The slab is built around the buttons, whatever their number, size and gap. Only a button's art is shrunk, so the stone
-- shows between cells. The menu is moved up or down inside its container to the middle of the board's dark opening
-- (H.LevelMenu). Nothing else is moved or resized.
--
-- In combat the slab isn't measured again. It only shows and hides with the main bar.
--
-- Sizes from the look (`S`) are in texels. `k` is units per texel.

local ADDON, ns = ...
local UI = Shy.UI
local H = ns.Housing
local max, min, abs = math.max, math.min, math.abs

local Slab = {}
ns.Slab = Slab

local SAME = 0.01     -- units, closer counts as equal
local LAP = 2         -- units a bag may stick out of its cell
local TRACKS = { "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }

local house
local up = false      -- the slab is drawn
local list = {}       -- the frames in it
local laid = {}       -- the numbers it was last drawn from
local held            -- what HoldSlab was last given
local seats = {}      -- buttons with shrunk art
local theirs = {}     -- the same for bag buttons with the game's art, which Slot.Seat can't shrink
-- The last measurement: main bar buttons and bag buttons from left to right, the slab's parts, and the experience bars.
local read = { keys = {}, bags = {}, parts = {}, used = 0, rails = {} }

-- The look's slab sizes, or nil if there can't be one: it needs ShyBars' bars in a housing, on one of the game's
-- layouts, with bar art shown.
local function Art()
	local S = UI.LookSays("slab")
	if not (S and Shy.Housings.Slab and H.Grouped() and ns.Layout.OnGame()) then return nil end
	local hidden, where = Shy.Slot.GameWay()
	if hidden or not where then return nil end
	return Shy.Slot.GameBar(Shy.Theme.Look()) and S or nil
end

local function ByPlace(a, b) return a.x < b.x end

-- Measures `buttons` into `into`, left to right, and returns how many. nil if a position is secret.
-- `always` counts hidden ones too.
local function Buttons(into, buttons, always)
	local n = 0
	for _, button in ipairs(buttons) do
		local l, b, r, t = UI.ScreenRect(button, always)
		if l == false then return nil end
		if l and r - l > 0 then
			n = n + 1
			local c = into[n] or {}
			into[n] = c
			c.button, c.l, c.r, c.w, c.h, c.x, c.y = button, l, r, r - l, t - b, (l + r) / 2, (b + t) / 2
		end
	end
	for i = #into, n + 1, -1 do into[i] = nil end
	table.sort(into, ByPlace)
	return n
end

local bagButtons, barButtons = {}, {}
local function BagButtons()
	wipe(bagButtons)
	-- ShyBags hides the game's bag bar when it shows the bags itself.
	local addon = Shy.addons.Bags
	if addon and addon.owns.bagbar == true then return bagButtons end
	local manager, bar = rawget(_G, "MainMenuBarBagManager"), rawget(_G, "BagsBar")
	if manager and bar and bar:IsVisible() then
		for _, button in manager:EnumerateBagButtons() do bagButtons[#bagButtons + 1] = button end
	end
	return bagButtons
end

local function Menu()
	local box, menu = rawget(_G, "MicroMenuContainer"), rawget(_G, "MicroMenu")
	if not box or (menu and menu:GetParent() ~= box) then return nil end   -- a vehicle bar has borrowed the menu
	return UI.ScreenRect(box)
end

-- Adds a part for Shy.Housings.Slab, from x0 to x1. `a` and `b` depend on the kind.
local function Part(kind, x0, x1, a, b)
	read.used = read.used + 1
	local p = read.parts[read.used] or {}
	read.parts[read.used] = p
	p[1], p[2], p[3], p[4], p[5] = kind, x0 - read.left, x1 - read.left, a, b
end

-- Sets each bag's cell (from, to), centered on its button. Works back from the last one so the cells touch. If the
-- bags are too uneven for that, cells meet halfway between buttons instead.
local function BagCells(S, k)
	local bags = read.bags
	local n = #bags
	local step = n > 1 and bags[n].x - bags[n - 1].x or S.PITCH * k
	local to, even = bags[n].x + step / 2, true
	for i = n, 1, -1 do
		local c = bags[i]
		c.to, c.from = to, 2 * c.x - to
		to = c.from
		if c.to - c.from < c.w - LAP then even = false end
	end
	if even then return end
	for i = 1, n do
		local c, before, after = bags[i], bags[i - 1], bags[i + 1]
		c.from = before and (before.x + c.x) / 2 or c.x - S.PITCH * k / 2
		c.to = after and (after.x + c.x) / 2 or c.x + S.PITCH * k / 2
	end
end

-- Measures the row into `read`. Returns true if it can have a slab, nil if not, and false if a position is secret (keep
-- the last one).
local function Read(S)
	local bar = Shy.Bars.Get("bar1")
	if not (bar and bar.frame and bar.Grid) then return nil end
	local seen = bar.frame:IsVisible()
	if issecretvalue(seen) then return false end
	local across, lines, count = bar:Grid()
	if not seen or across ~= true or lines ~= 1 then return nil end
	-- Empty buttons may be hidden, but still get a cell.
	wipe(barButtons)
	for i, cell in ipairs(bar.cells) do
		if i <= (count or #bar.cells) then barButtons[i] = cell.button end
	end
	local n = Buttons(read.keys, barButtons, true)
	if not n then return false end
	if n < 2 then return nil end
	local first, last = read.keys[1], read.keys[n]
	local k = (last.x - first.x) / (n - 1) / S.PITCH
	if k <= 0 then return nil end
	local wide, into = Shy.Housings.SlabBar(n, k)
	local post, lap = (S.parts.post[2] - S.parts.post[1]) * k, S.parts.post.lap * k
	read.k, read.y, read.used = k, first.y, 0
	read.left, read.foot = first.x - into, first.y - S.MIDDLE * k
	read.bar, read.menu, read.held = bar.frame, nil, nil

	-- `at`: where the next part starts. `edge`: the right side of the last piece added.
	local at, edge = read.left + wide, last.r
	Part("bar", read.left, at, n)
	-- Allows a gap of half a cell or an overlap of a quarter. The game centers the menu, so one button more or less
	-- moves both its ends.
	local function Beside(l, b, t, r)
		return l - edge <= S.PITCH * k / 2 and edge - l <= S.PITCH * k / 4 and r > edge
			and abs((b + t) / 2 - read.y) <= S.MIDDLE * k / 2
	end
	local ml, mb, mr, mt = Menu()
	if ml == false then return false end
	local bags = Buttons(read.bags, BagButtons())
	if not bags then return false end
	-- A vertical menu or bag bar doesn't belong in the row.
	if ml and mr - ml < mt - mb then ml = nil end
	local bl, br, bb, bt
	if bags > 0 then
		local a, z = read.bags[1], read.bags[bags]
		if bags == 1 or z.x - a.x > a.h / 2 then bl, br, bb, bt = a.l, z.r, z.y - z.h / 2, z.y + z.h / 2 end
	end
	-- start: the bag bar's left edge. While the key ring is hidden the game keeps its room, so the bar starts before the
	-- first bag you see. A collapsed bag bar has more room than that, and doesn't count.
	local start = bl
	if bl then
		BagCells(S, k)
		local l = UI.ScreenRect(BagsBar)
		if l == false then return false end
		if l and l < bl and bl - l <= S.PITCH * k then start = l end
	end
	local ended   -- the last piece added
	for _ = 1, 2 do   -- the menu and the bags can come in either order
		if ml and not read.menu and Beside(ml, mb, mt, mr) then
			read.menu, edge = true, mr
			Part("post", at - lap, at - lap + post)
			at = at - lap + post
			-- The same margin on both sides of the menu. If the bags come next, the board reaches them, and their post
			-- laps over the first cell by as much of `lap` as the margin needs.
			local margin = ml - at
			local to = mr + max(margin, S.GAP * k / 2)
			if bl and not read.held and Beside(start, bb, bt, br) then
				local room = read.bags[1].from - post
				to = max(room, min(mr + margin, room + lap))
			end
			to = max(to, at)
			Part("board", at, to)
			at, ended = to, "menu"
		elseif bl and not read.held and Beside(start, bb, bt, br) then
			read.held, edge = true, br
			local from = max(read.bags[1].from, at)
			if from - at > 2 * post then   -- plain stone in the key ring's room
				Part("board", at, from - post)
				at = from - post
			end
			Part("post", at, ended == "menu" and max(from, at + post) or from)
			read.bags[1].from = from
			for i = 1, bags do Part("cell", read.bags[i].from, read.bags[i].to, i, bags) end
			at, ended = read.bags[bags].to, "bags"
		end
	end
	if ended == "menu" then
		Part("post", at, at + post)
		at = at + post
	end
	local finish = (S.parts.finish[2] - S.parts.finish[1]) * k
	Part("finish", at, at + finish)
	read.right, read.top = at + finish, read.foot + S.TALL * k

	-- Experience bars stacked on its top edge.
	wipe(read.rails)
	local base = read.top
	for _, name in ipairs(TRACKS) do
		local track = rawget(_G, name)
		if track then
			local l, b, r, t = UI.ScreenRect(track)
			if l == false then return false end
			if l and abs(b - base) <= H.JOIN and (l + r) / 2 > read.left and (l + r) / 2 < read.right then
				read.rails[#read.rails + 1] = track
				base = t
			end
		end
	end
	return true
end

-- Whether `read` differs from what was last drawn. Saves the new numbers as it compares.
local function Changed()
	local n, new = 0, false
	local function Say(v)
		n = n + 1
		local was = laid[n]
		if was == v then return end
		if type(was) == "number" and type(v) == "number" and abs(was - v) < SAME then return end
		laid[n], new = v, true
	end
	Say(read.k * 100)
	for i = 1, read.used do
		local p = read.parts[i]
		for j = 1, 5 do Say(p[j] or false) end
	end
	for i = #laid, n + 1, -1 do laid[i], new = nil, true end
	return new
end

-- Shrinks a bag button that has the game's art. The skin kit can restore it.
local STATES = { "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture" }
local ART = { "icon", "SquareMask", "SlotHighlightTexture", "searchOverlay" }
local function Again(s) s.kit:Seat(s.button, s.regions, s.k, s.dx, s.dy) end
local function Whole(button)
	local s = theirs[button]
	if s and s.k then
		s.k = nil
		s.kit:Restore()
	end
end
local function SitTheirs(button, k, dx, dy)
	local s = theirs[button]
	if not s then
		s = { button = button, kit = Shy.Skin.NewKit(), regions = {} }
		theirs[button] = s
		for _, key in ipairs(ART) do s.regions[#s.regions + 1] = button[key] end
		for _, get in ipairs(STATES) do s.regions[#s.regions + 1] = button[get](button) end
		-- The game resets the textures whenever the bag changes.
		hooksecurefunc(button, "UpdateTextures", function()
			if s.k then Again(s) end
		end)
	end
	if s.k == k and s.dx == dx and s.dy == dy then return end
	s.k, s.dx, s.dy = k, dx, dy
	Again(s)
end

local function Unseat(button)
	Shy.Slot.Seat(button)
	Whole(button)
end

-- Shrinks a button's art to fit a cell centered at x, `wide` across. `c` is its entry from Buttons.
local function Sit(S, c, x, wide)
	local k = read.k
	local art = min(1, S.BUTTON * k / c.h, max(0.5, (wide - S.GAP * k) / c.w))
	local w = c.button:GetWidth()
	if issecretvalue(w) or not w or w <= 0 then return end
	local scale = c.w / w
	local dx, dy = (x - c.x) / scale, (read.y - c.y) / scale
	if Shy.Slot.Seat(c.button, art, dx, dy) then
		Whole(c.button)
	elseif c.button.UpdateTextures then
		SitTheirs(c.button, art, dx, dy)
	else
		return
	end
	seats[c.button] = true
end

-- Passes ShyCore the pieces in the slab, so their frames are hidden. Returns whether that changed.
local function Hold(frame)
	local rails, was = read.rails, held
	if was and was.k == read.k and was.MicroMenu == read.menu and was.BagsBar == read.held and was.first == rails[1]
		and was.second == rails[2] then
		return false
	end
	held = { bar1 = true, MicroMenu = read.menu, BagsBar = read.held, rails = {}, on = frame, k = read.k,
		first = rails[1], second = rails[2] }
	for row, track in ipairs(rails) do held.rails[track] = row end
	Shy.Housings.HoldSlab(held)
	return true
end

-- Draws the slab from `read`.
local function Lay(S)
	local frame = house.frame
	up = true
	local new = Changed()
	if new then
		for i = #read.parts, read.used + 1, -1 do read.parts[i] = nil end
		Shy.Housings.Slab(frame, read.parts, read.k)
	end
	for button in pairs(seats) do seats[button] = false end
	for _, c in ipairs(read.keys) do Sit(S, c, c.x, S.PITCH * read.k) end
	H.LevelMenu("slab", read.menu and read.foot + S.parts.board.middle * read.k or nil)
	if read.held then
		for _, c in ipairs(read.bags) do Sit(S, c, (c.from + c.to) / 2, c.to - c.from) end
	end
	for button, on in pairs(seats) do
		if not on then
			Unseat(button)
			seats[button] = nil
		end
	end
	if Hold(frame) or new then H.Gryphons() end
end

-- Removes the slab and restores every button.
local function Release()
	if not up then return end
	up, held = false, nil
	H.LevelMenu("slab", nil)
	wipe(laid)
	Shy.Housings.Slab(house.frame)
	for button in pairs(seats) do Unseat(button) end
	wipe(seats)
	house:Away()
	Shy.Housings.HoldSlab(nil)
	H.Gryphons()
end

-- Shy.Housings calls this at every measure. It draws the slab, and returns the frames in it (nil for no slab).
local rect = {}
local function Frames()
	local S = Art()
	if not S then
		Release()
		return nil
	end
	if InCombatLockdown() then
		local bar = up and Shy.Bars.Get("bar1")
		if not (bar and bar.frame) then return nil end
		local shown = bar.frame:IsVisible()
		-- If it's secret, keep the slab.
		if issecretvalue(shown) or shown then return list end
		return nil
	end
	local can = Read(S)
	if can == false then return up and list or nil end
	if not can then
		Release()
		return nil
	end
	wipe(list)
	list[1] = read.bar
	if read.menu then list[#list + 1] = MicroMenuContainer end
	if read.held then list[#list + 1] = BagsBar end
	for _, track in ipairs(read.rails) do list[#list + 1] = track end
	rect[1], rect[2], rect[3], rect[4] = read.left, read.foot, read.right, read.top
	Lay(S)
	return list
end

-- Returns the slab's frame and `k`, or nil. Housing.lua puts the gryphons on its ends.
function Slab.Frame()
	if not up then return nil end
	return house.frame, held and held.k or 1
end

local function Touch() Shy.Housings.Touch() end

local function Start()
	if house or not (Shy.Housings and Shy.Housings.Slab) then return end
	house = Shy.Housings.New({ alone = true, level = ns.Console.HOUSING_LEVEL, frames = Frames,
		shape = function() return rect[1], rect[2], rect[3], rect[4] end })
	-- The game resizes these when a button is added or removed, or you track another reputation.
	for _, name in ipairs({ "MicroMenuContainer", "BagsBar" }) do
		local frame = rawget(_G, name)
		if frame then hooksecurefunc(frame, "SetSize", Touch) end
	end
	local manager = rawget(_G, "StatusTrackingBarManager")
	if manager and manager.UpdateBarsShown then hooksecurefunc(manager, "UpdateBarsShown", Touch) end
	-- The bag buttons may be hidden or skinned after the slab is drawn.
	for _, name in ipairs({ "SHY_BAGS_OWNS", "SHY_SETTING", "SHY_JOINED", "SHY_SLEPT", "SHY_HUD_SCALED" }) do
		Shy:On(name, Touch)
	end
end
Slab.Start = Start

-- Removed at once when the new look has no slab, so that look's buttons are never drawn shrunk.
Shy:On("SHY_THEME", function()
	if not up then return end
	local S = Art()
	if not S then return Release() end
	if InCombatLockdown() then
		wipe(laid)   -- so the next measure, after combat, draws it in the new colors
	else
		Shy.Housings.Slab(house.frame, read.parts, read.k)
	end
end)
