-- Shy.PadScreen: the screen in the game's gamepad mode. It does three things.
--
-- 1. Hides pieces that only make sense with keys and mouse: the micro menu, the bag bar and the bar's gryphons. Each
--    has a setting to keep it (ShyCoreDB.pad.shown). Hiding or moving the game's frames would taint Edit Mode, so
--    they're faded out with a Shy.Visible rule that also turns off their mouse. The game still reports them as
--    visible, so code that looks for free space has to ask Gone().
-- 2. Places your frames, quests and party around the gamepad's buttons, with presets to choose from.
-- 3. Offers to switch the screen when you plug a gamepad in or out, on Shy.Changes' card.
--
-- Names used here: a "home" is a rule for where a piece goes, a "spot" is the rectangle worked out from it, and
-- "blocks" are rectangles to stay clear of. "Yours" is your own places from before the first preset. "The bars" are
-- the game's gamepad action bars, and "the legend" is its list of gamepad buttons.
--
--   Shy.PadScreen.On()               whether the game is in gamepad mode
--   Shy.PadScreen.Shown(key)         whether you chose to keep this piece in gamepad mode
--   Shy.PadScreen.SetShown(key, on)
--   Shy.PadScreen.Away(key)          whether the piece is hidden now
--   Shy.PadScreen.Gone(frame)        whether this frame, or this Edit Mode box, belongs to a hidden piece
--   Shy.PadScreen.Frames(key, fn)    sets the frames of a piece an addon draws. fn() returns a frame, a list or nil
--   Shy.PadScreen.PIECES             the pieces: { key, title, piece (its Edit Mode id or ids), frames(), needs }
--   Shy.PadScreen.Along(key, spec)   adds something an addon does when you switch to the gamepad. spec.says() returns a
--                                    line for the card, or nil to do nothing. spec.take() runs on the click. With
--                                    spec.choice (a label) it's a separate checkbox, always off at first
--   Shy.PadScreen.ARRANGED           the presets: { key, title, short, says, homes, meters, narrow }
--   Shy.PadScreen.Arranged()         the key of the preset in use, or "yours"
--   Shy.PadScreen.Arrange(key)       puts on a preset, or "yours". Returns true, or false and a key of
--                                    Shy.PadScreen.WHY: "keys" (not in gamepad mode), "fight", "bars" (they aren't
--                                    on screen) or "none"
--   Shy.PadScreen.Arranges()         whether there's any piece a preset could place
--   Shy.PadScreen.Homes(l, b, r, t, stays, homes)   returns the spots by id, and the blocks
--   Shy.PadScreen.Plan(key)          returns a preset's spots by id, including pieces that are switched off
--   Shy.PadScreen.Meters()           whether the preset in use places the damage and threat meters
--   Shy.PadScreen.Relaid(switched)   places the preset again if the legend moved, or with `switched` if a piece was
--                                    switched on or off. Returns whether it did
--   Shy.PadScreen.Rooms()            restores what isn't saved for the preset's pieces after a reload
--   Shy.PadScreen.Known()            whether a gamepad is plugged in or in use, or was used with this profile
-- Bus: "SHY_PAD_SCREEN" (on)     gamepad mode turned on or off
--      "SHY_PAD_SHOWN" (key)     a piece's setting changed
--      "SHY_PAD_HOMES"           pieces were placed
--      "SHY_PAD_METERS"          Meters() may have changed. Fires before a preset is placed
--      "SHY_PAD_ARRANGED" (key)  a preset was put on or placed again

local Shy = Shy
local core = Shy.core

local P = {}
Shy.PadScreen = P

-- The Shy.Visible rule for a hidden piece: nothing brings it back, and it fades to 0.
local AWAY = { when = {}, rest = 0 }
P.TAKES = "It's hidden in gamepad mode."

local given = {}
P.PIECES = {
	{ key = "micro", title = "Micro menu", piece = "game.MicroMenuContainer",
		desc = "The game's micro menu stays on your screen in gamepad mode.",
		frames = function() return _G.MicroMenuContainer end },
	{ key = "bags", title = "Bag bar", piece = "game.BagsBar",
		desc = "Your bag buttons stay on your screen in gamepad mode.",
		frames = function() return _G.BagsBar end },
	{ key = "ends", title = "Bar ends", piece = { "shydock.ends.left", "shydock.ends.right" }, needs = "Dock",
		desc = "The gryphons at your main bar's ends stay in gamepad mode.",
		frames = function() return given.ends and given.ends() end },
}
local BY = {}
for _, def in ipairs(P.PIECES) do BY[def.key] = def end

function P.On()
	local style = C_InputInterfaceStyle and C_InputInterfaceStyle.GetCurrentStyle
	return style ~= nil and style() == Enum.InputDeviceInterfaceType.Gamepad
end

local function Kept()
	local db = core.db
	if type(db.pad) ~= "table" then db.pad = {} end
	if type(db.pad.shown) ~= "table" then db.pad.shown = {} end
	return db.pad.shown
end

function P.Shown(key)
	return Kept()[key] == true
end

function P.SetShown(key, on)
	Kept()[key] = on and true or nil
	Shy.Visible.Refresh()
	Shy.Settings.Refresh()
	Shy:Fire("SHY_PAD_SHOWN", key)
end

function P.Away(key)
	return P.On() and BY[key] ~= nil and not P.Shown(key)
end

function P.Gone(frame)
	if not (frame and P.On()) then return false end
	for _, def in ipairs(P.PIECES) do
		if P.Away(def.key) then
			local frames, piece = def.frames(), def.piece
			if frames == frame then return true end
			-- A list of frames rather than one.
			if type(frames) == "table" and not frames.EnableMouse then
				for _, each in ipairs(frames) do
					if each == frame then return true end
				end
			end
			if frame.id ~= nil then
				if piece == frame.id then return true end
				if type(piece) == "table" then
					for _, id in ipairs(piece) do
						if id == frame.id then return true end
					end
				end
			end
		end
	end
	return false
end

function P.Frames(key, fn)
	given[key] = fn
	Shy.Visible.Refresh()
end

-- Returns a function(on) for Shy.Visible that turns the mouse off on a piece's frames and all their children, and later
-- back on for the ones it turned off.
local function Mouse(def)
	local off = {}
	local function Take(frame)
		if type(frame) ~= "table" or not frame.EnableMouse then return end
		if frame:IsMouseEnabled() then
			frame:EnableMouse(false)
			off[frame] = true
		end
		for _, child in ipairs({ frame:GetChildren() }) do Take(child) end
	end
	return function(on)
		if on then
			for frame in pairs(off) do
				frame:EnableMouse(true)
				off[frame] = nil
			end
			return
		end
		local frames = def.frames()
		if type(frames) ~= "table" then return end
		if frames.EnableMouse then Take(frames) else for _, frame in ipairs(frames) do Take(frame) end end
	end
end

-- takes: while hidden, no other rule applies to the same frames.
for _, def in ipairs(P.PIECES) do
	local key = def.key
	Shy.Visible.Wear("pad." .. key, {
		title = def.title, frames = def.frames, takes = P.TAKES, firm = true, stays = true, mouse = Mouse(def),
		rule = function() return P.Away(key) and AWAY or nil end,
	})
end

local arrangeItems = { { value = "yours", text = "Yours" } }   -- the presets are added below P.ARRANGED
local list = {
	{ section = "In gamepad mode" },
	{ id = "pad.arrange", label = "Screen preset", items = arrangeItems, default = "yours", dropdown = true,
		words = "gamepad controller layout arrange arrangement preset unit frames player target quests party beside over top corner yours",
		desc = "Where your frames, quests and party sit around your gamepad's buttons. Yours is how you had them before you picked one.",
		get = function() return P.Arranged() end,
		set = function(key)
			local ok, why = P.Arrange(key)
			if not ok then core:Print(P.WHY[why] or P.WHY.none) end
		end,
		shown = function() return P.On() and P.Arranges() end },
	{ note = "These go away while you play with a gamepad. Turn one on to keep it on your screen." },
}
for _, def in ipairs(P.PIECES) do
	local key = def.key
	list[#list + 1] = {
		id = "pad." .. key, label = def.title, desc = def.desc, piece = def.piece, needs = def.needs, default = false,
		words = "gamepad controller",
		get = function() return P.Shown(key) end,
		set = function(on) P.SetShown(key, on) end,
		shown = function() return C_GamePad.IsEnabled() == true or P.On() end,
	}
end
list[#list + 1] = {
	id = "pad.offer", label = "Offer to switch", default = true, words = "gamepad controller plug unplug switch",
	desc = "Offers the matching screen when you plug a gamepad in or out.",
	get = function() return not (core.db.pad and core.db.pad.noOffer) end,
	set = function(on)
		Kept()
		core.db.pad.noOffer = (not on) or nil
		if Shy.Changes then Shy.Changes.Check() end
		Shy.Settings.Refresh()
	end,
}
core:Settings(list)

-- The first places in a gamepad layout, given once per layout (ShyCoreDB.pad.homed).
--   gap        space between a frame and the bars or another frame
--   edge       space to the edge of the screen
--   wait       seconds to wait after gamepad mode turns on
--   version    the newest `since` in P.HOMES
--   least      the least height a `column` piece gets
--   soon       seconds before placing again after a change
--   thin       a piece thinner than this doesn't block anything
P.HOME = { gap = 16, edge = 24, wait = 1.5, version = 2, least = 120, soon = 0.2, thin = 8 }
P.HOMES = {
	{ id = "shyframes-player", side = "left" },
	{ id = "shyframes-target", side = "right" },
	{ id = "shyframes-pet", under = "shyframes-player" },
	{ id = "shyframes-focus", over = "shyframes-target" },
	{ id = "shyframes-targettarget", under = "shyframes-target" },
	{ id = "shyframes-party", edge = "left" },
	{ id = "game.BuffBarCooldownViewer", beside = "shyframes-player", since = 2 },
}

-- Returns the bars' left, bottom, right and top in UIParent units, or nil if they aren't on screen.
function P.Bars()
	local bars = _G.GamepadMainActionBarFrame
	if not bars then return nil end
	local l, b, r, t = Shy.UI.ScreenRect(bars)
	if not l then return nil end
	return l, b, r, t
end

-- Returns the key (see Editor.lua) of the game layout in use if it's a gamepad layout, or nil.
local function PadLayout()
	local store = Shy.Layouts and Shy.Layouts.Store and Shy.Layouts.Store() or C_EditMode.GetLayouts()
	local index = store and store.activeLayout
	if not index then return nil end
	local presets = Enum.EditModePresetLayoutsMeta.NumValues
	local pad = Enum.InputDeviceInterfaceType.Gamepad
	if index <= presets then
		local preset = Enum.EditModePresetLayouts.Gamepad
		return preset ~= nil and index == preset + 1 and ("preset:" .. index) or nil
	end
	local layout = store.layouts[index - presets]
	if not (layout and layout.interfaceStyle == pad) then return nil end
	local E = Shy.HUD.Editor
	return E and E.KeyOf and E.KeyOf(layout) or nil
end

-- Returns a box's width and height in UIParent units, and its scale relative to UIParent.
local function Size(box)
	local k = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return box:GetWidth() * k, box:GetHeight() * k, k
end

-- Returns how far from the center a frame above the bars must be to clear the pieces that cross the center.
-- It uses HUD.InLayout rather than IsShown, so a hidden cast bar counts and the result is the same every time.
local function Reach(across, bottom, top, own)
	local reach, gap = P.ARRANGE.half, P.HOME.gap
	Shy.HUD.Each(function(box)
		if not box.id or own[box.id] or not Shy.HUD.InLayout(box) then return end
		local l, b, r, t = Shy.UI.ScreenRect(box, true)
		if l and l < across and r > across and b < top and t > bottom then
			reach = math.max(reach, across - l + gap, r - across + gap)
		end
	end)
	return reach
end

-- Whether a rectangle overlaps a spot or block, including the spot's `rise`.
local function Hits(x, y, w, h, o)
	return x < o.x + o.w and x + w > o.x and y < o.y + o.h + (o.rise or 0) and y + h > o.y
end

local NONE = {}   -- no blocks
-- Returns the first spot or block a rectangle overlaps, or nil. slot: ignores spots with the same slot. twin: ignores
-- `paired` spots.
local function On(at, homes, blocks, x, y, w, h, slot, twin)
	for _, each in ipairs(homes) do
		local o = at[each.id]
		if o and not (slot and o.slot == slot) and not (twin and o.paired) and Hits(x, y, w, h, o) then return o end
	end
	for _, o in ipairs(blocks) do
		if Hits(x, y, w, h, o) then return o end
	end
end

-- Returns the bottom at which a rectangle overlaps nothing, moving it above (way 1) or below (-1) whatever it hits.
-- nil if there's no room on the screen that way.
local function Clear(at, homes, blocks, x, y, w, h, way, slot, twin)
	local gap = P.HOME.gap
	for _ = 1, #homes + #blocks do
		local on = On(at, homes, blocks, x, y, w, h, slot, twin)
		if not on then break end
		y = way > 0 and on.y + on.h + (on.rise or 0) + gap or on.y - gap - h
	end
	if y < P.HOME.edge or y + h > UIParent:GetHeight() - P.HOME.edge or On(at, homes, blocks, x, y, w, h, slot, twin) then return nil end
	return y
end

-- Returns the bottom at which a rectangle and its mirror image across the center are both clear, or nil. This keeps
-- you and your target at the same height when only one side is blocked.
local function Level(at, homes, blocks, x, y, w, h)
	local twin = UIParent:GetWidth() - x - w
	for _ = 1, 4 do
		local own = Clear(at, homes, blocks, x, y, w, h, 1)
		local both = own and Clear(at, homes, blocks, twin, own, w, h, 1, nil, true)
		if not both then return nil end
		if both == own then return own end
		y = both
	end
	return nil
end

-- The fields of a home. Homes are worked out in order, and each can refer to the spots before it by id.
--   id                          the piece's id, or for a `frame` just a name for its spot
--   frame = name                the piece is this game frame
--   side = "left" | "right"     beside the bars, level with them
--   above = "left" | "right"    above the bars, left or right of the center
--   corner = "topleft"          in that corner of the screen
--   under, over = id            under or over that spot
--   beside = id                 beside that spot on its outer side, bottoms aligned
--   column = id                 under that spot, right edges aligned, as tall as there's room for
--   edge = "left"               at the left edge, halfway up
--   down = "left"               at the left edge, from the top down
--   mirror = frame name         as far from the right edge as that frame is from the left
--   sized = true                a game frame that's also resized to fill the spot
--   place = fn                  fn() returns left, bottom, right, top, or nil to use the other fields
--   wide = id                   as wide as that spot (Shy.HUD.Fit)
--   dock = true                 docked to the spot it's next to (HUD.DockTo)
--   seam = true                 as close as if docked, but not docked
--   rise = fn                   fn() returns how far its icons reach above its top
--   slot = name                 pieces with the same slot are never shown together, so they may overlap
--   drawn = fn                  in a card's picture only while fn() is true
--   on = fn                     counts as switched on only while fn() is true
--   wakes = fn                  counts as switched on while fn() is true, because a preset brings it into use
--   blank = true                gets a spot even if its frame doesn't exist yet
--   reads = true                never moved. Its spot is where it is now
--   rides = id                  docked to that spot already, so it moves with it
-- A piece that's switched off gets a spot too (spot.off), so nothing else takes its place. It isn't moved or drawn.
-- spot.fell is true if a `side` piece didn't fit beside the bars.

-- Returns a home's piece or nil, whether it's switched on, and its game frame.
local function Piece(home)
	local HUD = Shy.HUD
	local box, frame
	if home.frame then
		frame = rawget(_G, home.frame)
		box = frame and HUD.Adopted(frame)
		if not box then return nil, frame ~= nil, frame end
	else
		box = HUD.Find(home.id)
	end
	if not box or box.retired then return nil, false end
	local on = HUD.InLayout(box, true) or (home.wakes ~= nil and home.wakes() == true)
	return box, on and not (home.on and not home.on()), frame
end

-- Returns a home's piece if it's switched on.
local function Box(home)
	local box, on = Piece(home)
	if on then return box end
end
P.Box = Box

-- Returns a set of the pieces in a list of homes, by box and by id.
local function Own(homes)
	local own = {}
	for _, home in ipairs(homes) do
		local box = Piece(home)
		if box then
			own[box] = true
			if box.id then own[box.id] = true end
		end
	end
	return own
end

-- Returns a region's left, bottom, right and top, even if it's hidden. nil if it can't be read. piece: it's a HUD
-- piece, so its visible border is measured instead.
local function Seen(region, piece)
	local HUD = Shy.HUD
	local l, b, r, t = Shy.UI.ScreenRect(piece and HUD.Face and HUD.Face(region) or region, true)
	if not l then return nil end
	return l, b, r, t
end

-- Returns the damage meter's rectangle from ShyDock (chat's, mirrored to the other side), or nil without ShyDock.
local function MeterCorner()
	local dock = Shy.addons.Dock
	if dock and dock.MeterCorner then return dock:MeterCorner() end
end

local function MeterOn()
	local D = Shy.HUD.Docks
	if D and D.MeterOn then return D.MeterOn() end
	return C_CVar.GetCVarBool("damageMeterEnabled") == true
end

-- Adds chat to the blocks, and the damage meter if it's on.
local function Corners(blocks)
	local chat = rawget(_G, "ChatFrame1")
	local box = chat and Shy.HUD.Adopted(chat)
	local function Add(l, b, r, t)
		if l then blocks[#blocks + 1] = { x = l, y = b, w = r - l, h = t - b } end
	end
	if box then Add(Seen(box, true)) elseif chat then Add(Seen(chat)) end
	if MeterOn() then Add(MeterCorner()) end
end

-- Returns the blocks: the legend, then for the first places chat and the meter, or for a preset (homes.around) the
-- bars and every other piece.
local function Blocks(l, b, r, t, homes, own)
	local HUD, blocks = Shy.HUD, {}
	local F = HUD.Frames
	if F and F.LegendReach then
		local ll, lb, lr, lt = F.LegendReach()
		if ll then blocks[1] = { x = ll, y = lb, w = lr - ll, h = lt - lb } end
	end
	if not homes.around then
		Corners(blocks)
		return blocks
	end
	blocks[#blocks + 1] = { x = l, y = b, w = r - l, h = t - b }
	local legend, thin = F and F.LEGEND and F.LEGEND.id, P.HOME.thin
	HUD.Each(function(box)
		if own[box] or not box.id or box.id == legend or box.window or box.still or box.carried or box.leader then return end
		if P.ARRANGE.FREE[box.id] or not HUD.InLayout(box) then return end
		-- Docked to a piece the preset places, so it moves with that one.
		local host = HUD.HostOf(box)
		if host and own[host] then return end
		local x, y, x2, y2 = Seen(box, true)
		if x and x2 - x >= thin and y2 - y >= thin then blocks[#blocks + 1] = { x = x, y = y, w = x2 - x, h = y2 - y, id = box.id } end
	end)
	-- Reserves each column's least height, since the columns are placed last.
	for _, home in ipairs(homes) do
		local box = home.column and Piece(home)
		local host = box and homes.by[home.column]
		if host and host.reads then
			local hostBox, _, frame = Piece(host)
			local _, hb, hr
			if hostBox then _, hb, hr = Seen(hostBox, true) elseif frame then _, hb, hr = Seen(frame) end
			if hb then
				local w, least = Size(box), P.HOME.least
				blocks[#blocks + 1] = { x = hr - w, y = hb - HUD.SEAM - least, w = w, h = least, id = home.id }
			end
		end
	end
	return blocks
end

-- Returns a spot where the piece is now, or nil if it can't be read.
local function Stood(home, box, frame)
	local l, b, r, t
	if box then l, b, r, t = Seen(box, true) elseif frame then l, b, r, t = Seen(frame) end
	if not l then return nil end
	return { x = l, y = b, w = r - l, h = t - b, side = home.side, stays = true, reads = home.reads or home.rides }
end

-- Returns the left, bottom, right and top of the frame a home mirrors, or nil if it can't be read.
local function Mirrored(name)
	local frame = rawget(_G, name)
	if not frame then return nil end
	local box = Shy.HUD.Adopted(frame)
	if box then return Seen(box, true) end
	return Seen(frame)
end

-- Returns how far down a column can go: the top of the highest spot or block below it, or 0. Anything closer than the
-- least height is ignored, since the column can't avoid it anyway.
local function Floor(at, homes, blocks, x, w, top, slot)
	local floor, least = 0, top - P.HOME.least
	local function Under(o)
		local roof = o.y + o.h + (o.rise or 0)
		if o.x < x + w and o.x + o.w > x and roof <= least then floor = math.max(floor, roof) end
	end
	for _, each in ipairs(homes) do
		local o = at[each.id]
		if o and not (slot and o.slot == slot) then Under(o) end
	end
	for _, o in ipairs(blocks) do Under(o) end
	return floor
end

-- Returns the spot for a home, or nil if what it refers to is missing. A spot's `side` is which end the pieces under
-- or over it align to, and `out` is which way the pieces beside it go.
local function Planned(home, box, at, blocks, homes, own, l, b, r, t)
	local gap, edge, seam = P.HOME.gap, P.HOME.edge, Shy.HUD.SEAM
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	-- The size of a `sized` game frame can be secret, and isn't needed.
	local w, h = 0, 0
	if box and not home.sized then w, h = Size(box) end
	local wide = home.wide and at[home.wide]
	if wide then w = wide.w end
	local rise = home.rise and home.rise() or 0
	local by = at[home.under or home.over or home.beside or home.column or ""]
	local apart = (home.dock or home.seam) and seam or gap
	local over = by and by.rise or 0
	local x, y, paired, fixed, docks, level, room
	if home.place then
		local pl, pb, pr, pt = home.place()
		if pl then x, y, w, h, fixed = pl, pb, pr - pl, pt - pb, true end
	end
	if x then
		-- home.place() gave it.
	elseif home.side == "left" then
		x, y, paired = l - gap - w, (b + t) / 2 - h / 2, true
	elseif home.side == "right" then
		x, y, paired = r + gap, (b + t) / 2 - h / 2, true
	elseif home.above then
		local across = sw / 2
		local far = Reach(across, t + gap, t + gap + h, own)
		x, y, paired = home.above == "left" and across - far - w or across + far, t + gap, true
	elseif home.corner == "topleft" then
		x, y = edge, sh - edge - h - rise
	elseif home.mirror then
		local cl, cb, cr, ct = Mirrored(home.mirror)
		if cl and home.sized then w, h = cr - cl, ct - cb end
		-- With nothing to mirror, a `sized` frame has no size, so it gets no spot.
		if cl or not home.sized then x, y, fixed = sw - (cl or edge) - w, cb or edge, true end
	elseif home.column and by then
		local top = by.y - apart
		x = by.x + by.w - w
		room = math.max(P.HOME.least, top - Floor(at, homes, blocks, x, w, top, home.slot) - gap)
		y, fixed, docks, level = top - room, true, "BOTTOM", "RIGHT"
	elseif home.under and by then
		local right = by.side == "right"
		x, y = by.x + (right and by.w - w or 0), by.y - apart - h - rise
		docks, level = "BOTTOM", right and "RIGHT" or "LEFT"
		-- A dock leaves no room for the rise.
		if rise > 0 then docks = nil end
	elseif home.over and by then
		local right = by.side ~= "right"
		x, y = by.x + (right and by.w - w or 0), by.y + by.h + over + apart
		docks, level = "TOP", right and "RIGHT" or "LEFT"
		if over > 0 then docks = nil end
	elseif home.beside and by then
		-- If it doesn't fit on the screen there, it goes above instead, undocked.
		local right = (by.out or by.side) == "right"
		x, y = right and by.x + by.w + apart or by.x - apart - w, by.y
		docks, level = right and "RIGHT" or "LEFT", "BOTTOM"
		if x < edge or x + w > sw - edge then
			x, y, docks = right and by.x + by.w - w or by.x, by.y + by.h + over + gap, nil
		end
	elseif home.edge == "left" then
		x, y = edge, sh / 2 - h / 2
	elseif home.down == "left" then
		x, y = edge, sh - edge - h
	end
	if not x then return nil end
	-- No room beside the bars: off the screen, or over an earlier spot such as chat or the meters.
	local fell = home.side ~= nil and (x < edge or x + w > sw - edge or On(at, homes, NONE, x, y, w, h + rise) ~= nil)
	local tall = h
	if room then h = room end
	if not fixed then
		-- A `wide` one stays lined up with its spot.
		if not wide then x = math.max(edge, math.min(x, sw - edge - w)) end
		y = math.max(edge, math.min(y, sh - edge - h - rise))
		-- Moves it clear of the earlier spots and the blocks: up first, then down. `down` homes try down first.
		local span, high, way, clear = w, h + rise, home.down and -1 or 1, nil
		if paired then
			clear = Level(at, homes, blocks, x, y, span, high)
		else
			clear = Clear(at, homes, blocks, x, y, span, high, way, home.slot) or Clear(at, homes, blocks, x, y, span, high, -way, home.slot)
		end
		if clear and math.abs(clear - y) > 0.5 then y, docks = clear, nil end
	end
	local spot = { x = math.floor(x + 0.5), y = math.floor(y + 0.5), w = w, h = h, paired = paired,
		sized = home.sized, wide = wide and true or nil, fell = fell or nil,
		side = home.side or home.above or (home.corner and "left") or ((home.mirror or home.place) and "right") or (by and by.side),
		out = home.out or (by and by.out), rise = rise > 0 and rise or nil, room = room,
		shows = room and math.min(tall, room) or nil }
	-- A piece that's off can't be docked to.
	if home.dock and docks and by and by.box and not by.off then
		spot.dock = { host = by.box, side = docks, level = level }
	end
	return spot
end

-- l, b, r, t: the bars' rectangle. stays(home): optional, returns true to leave a piece where it is now. homes: P.HOMES
-- if nil. Returns the spots by id ({ box, x, y, w, h, ... } in UIParent units), and the blocks.
function P.Homes(l, b, r, t, stays, homes)
	homes = homes or P.HOMES
	local at, own = {}, Own(homes)
	local blocks = Blocks(l, b, r, t, homes, own)
	for _, home in ipairs(homes) do
		local box, on, frame = Piece(home)
		local spot
		if box or (frame and home.reads) or home.blank then
			local read = home.reads
			if home.rides then
				local host = at[home.rides]
				local to = box and Shy.HUD.HostOf(box)
				if to and host and host.box == to then
					spot = { x = host.x, y = host.y - Shy.HUD.SEAM - select(2, Size(box)), w = host.w, h = select(2, Size(box)), rides = true }
				else
					read = true
				end
			end
			if not spot and (read or (on and stays and stays(home))) then
				spot = Stood(home, box, frame)
			elseif not spot and (box or home.blank) then
				-- Without a planned spot it stays where it is.
				spot = Planned(home, box, at, blocks, homes, own, l, b, r, t) or (box and Stood(home, box, frame)) or nil
			end
		end
		if spot then
			spot.box, spot.slot = box, home.slot
			spot.off = (not on or (home.blank and not box)) and true or nil
			at[home.id] = spot
		end
	end
	return at, blocks
end

-- Places the pieces of P.HOMES, once per gamepad layout. Returns whether it did. Does nothing in combat.
function P.Home()
	if not P.On() or InCombatLockdown() then return false end
	local key = PadLayout()
	if not key or key ~= core.db.layoutKey then return false end
	local pad = core.db.pad or {}
	core.db.pad = pad
	pad.homed = type(pad.homed) == "table" and pad.homed or {}
	-- The version this layout was given. Older saves have `true`, which means 1.
	local given = pad.homed[key]
	given = given == true and 1 or type(given) == "number" and given or 0
	if given >= P.HOME.version then return false end
	local l, b, r, t = P.Bars()
	if not l then return false end
	local function Stays(home) return (home.since or 1) <= given end
	for _, spot in pairs((P.Homes(l, b, r, t, Stays))) do
		if not spot.stays and not spot.off then
			local k = select(3, Size(spot.box))
			Shy.HUD.SetSpot(spot.box, { x = spot.x / k, y = spot.y / k })
		end
	end
	pad.homed[key] = P.HOME.version
	Shy:Fire("SHY_PAD_HOMES")
	return true
end

-- The presets. They only change our saved places, never the game's layout, so no reload is needed.
-- ShyCoreDB.pad.arranged[layout] keeps the preset in use, and in `yours` each piece's place from before.
--   half    distance from the center to a frame above the bars, the same as in the game's gamepad layout
--   FREE    pieces that don't block anything. The game's quest tracker is tall and mostly empty
--   plan    the presets' version. A preset placed by an older version is left alone until you pick it again
P.ARRANGE = { half = 185, YOURS = "yours", FREE = { ["shyquest-tracker"] = true }, plan = 3 }

-- With ShyDock, a preset that places the meter also brings its piece into use.
local function MeterWakes()
	return Shy.addons.Dock ~= nil
end

-- Returns how far combo points and buff icons reach above the player and target frames.
local function FrameRise()
	local frames = Shy.addons.Frames
	return frames and frames.Overhang and frames:Overhang() or 0
end

-- Each preset's homes are P.AROUND, its meters, P.RIDES, its `homes`, then P.COLUMNS.
P.AROUND = {
	{ id = "minimap", frame = "MinimapCluster", reads = true },
	{ id = "chat", frame = "ChatFrame1", reads = true },
}
-- The damage meter opposite chat, at chat's size, with the threat meter docked on top.
P.METERS = {
	{ id = "meter", frame = "DamageMeter", place = MeterCorner, mirror = "ChatFrame1", sized = true, blank = true,
		on = MeterOn, wakes = MeterWakes },
	{ id = "shythreat", over = "meter", wide = "meter", dock = true },
}
-- The info bars, docked to chat and the meter.
P.RIDES = {
	{ id = "shypanel.left", rides = "chat" },
	{ id = "shypanel.right", rides = "meter" },
}
-- The quests under the minimap, and the party or raid down the left edge.
P.COLUMNS = {
	{ id = "shyquest", column = "minimap", dock = true, slot = "quests" },
	{ id = "shyquest-objectives", column = "minimap", dock = true, slot = "quests" },
	{ id = "shyframes-party", down = "left", slot = "group", drawn = function() return not IsInRaid() end },
	{ id = "shyframes-raid", down = "left", slot = "group", drawn = IsInRaid },
}
P.ARRANGED = {
	{ key = "beside", title = "Beside", short = "Level with your buttons",
		says = "You at the left of your buttons and your target at the right, level with them.",
		meters = P.METERS, narrow = "over",
		homes = {
			{ id = "shyframes-player", side = "left", rise = FrameRise },
			{ id = "shyframes-target", side = "right", rise = FrameRise },
			{ id = "shyframes-pet", under = "shyframes-player", dock = true },
			{ id = "shyframes-focus", over = "shyframes-target", dock = true },
			{ id = "shyframes-targettarget", under = "shyframes-target", dock = true },
			{ id = "game.BuffBarCooldownViewer", beside = "shyframes-player" },
		} },
	{ key = "over", title = "Over", short = "Above your buttons",
		says = "You and your target over your buttons, at either side of the middle. That's where the game puts them on a gamepad.",
		meters = P.METERS,
		homes = {
			{ id = "shyframes-player", above = "left", rise = FrameRise },
			{ id = "shyframes-target", above = "right", rise = FrameRise },
			{ id = "shyframes-pet", over = "shyframes-player", dock = true },
			{ id = "shyframes-focus", over = "shyframes-target", dock = true },
			{ id = "shyframes-targettarget", beside = "shyframes-target", dock = true },
			{ id = "game.BuffBarCooldownViewer", beside = "shyframes-player" },
		} },
	{ key = "top", title = "Top left", short = "Like keys and mouse",
		says = "You at the top left with your target beside you, as with keys and mouse. They sit right under the gamepad's legend while it's up there.",
		meters = P.METERS,
		homes = {
			{ id = "shyframes-player", corner = "topleft", out = "right", rise = FrameRise },
			{ id = "shyframes-target", beside = "shyframes-player", dock = true, rise = FrameRise },
			{ id = "shyframes-targettarget", beside = "shyframes-target", dock = true },
			{ id = "shyframes-pet", under = "shyframes-player", dock = true },
			{ id = "shyframes-focus", under = "shyframes-target", dock = true },
			{ id = "game.BuffBarCooldownViewer", under = "shyframes-pet" },
		} },
}
P.WHY = {
	keys = "These are for the gamepad screen. Plug your gamepad in first.",
	fight = "You're in combat. Try again after.",
	bars = "Your gamepad's buttons aren't on screen yet. Try again in a moment.",
	none = "There's nothing to arrange here yet.",
}
local ARRANGED = {}
for _, def in ipairs(P.ARRANGED) do
	-- around: every other piece blocks (see Blocks). by: its homes by id.
	local homes = { around = true, by = {} }
	for _, part in ipairs({ P.AROUND, def.meters, P.RIDES, def.homes, P.COLUMNS }) do
		for _, home in ipairs(part) do
			homes[#homes + 1] = home
			homes.by[home.id] = home
		end
	end
	def.homes = homes
	ARRANGED[def.key] = def
	arrangeItems[#arrangeItems + 1] = { value = def.key, text = def.title }
end

-- Returns what's saved in pad.arranged for the layout in use and the layout's key, or nil. make: creates it if missing.
local function Arranging(make)
	local key = core.db.layoutKey
	if not key then return nil end
	local pad = core.db.pad
	if type(pad) ~= "table" then
		if not make then return nil end
		pad = {}
		core.db.pad = pad
	end
	if type(pad.arranged) ~= "table" then
		if not make then return nil end
		pad.arranged = {}
	end
	if make and type(pad.arranged[key]) ~= "table" then pad.arranged[key] = {} end
	local kept = pad.arranged[key]
	return type(kept) == "table" and kept or nil, key
end

function P.Arranged()
	local kept = P.On() and Arranging() or nil
	return kept and ARRANGED[kept.key] and kept.key or P.ARRANGE.YOURS
end

function P.Arranges()
	for _, def in ipairs(P.ARRANGED) do
		for _, home in ipairs(def.homes) do
			if not (home.reads or home.rides) and Piece(home) then return true end
		end
	end
	return false
end

-- A preset saved without `plan` is from before presets placed the meters.
function P.Meters()
	local kept = P.On() and Arranging() or nil
	return kept ~= nil and ARRANGED[kept.key] ~= nil and kept.plan ~= nil
end

-- Returns a preset's homes, or those of its `narrow` preset if one of its frames doesn't fit beside the bars. Both have
-- the same pieces.
local function HomesOf(def, l, b, r, t)
	local narrow = def.narrow and ARRANGED[def.narrow]
	if narrow then
		for _, spot in pairs((P.Homes(l, b, r, t, nil, def.homes))) do
			if spot.fell then return narrow.homes end
		end
	end
	return def.homes
end

-- Returns a string with one character per home: "1" on, "0" off, "-" missing. Compared to notice changes.
local function Ons(def)
	local out = {}
	for i, home in ipairs(def.homes) do
		local box, on = Piece(home)
		out[i] = box and (on and "1" or "0") or "-"
	end
	return table.concat(out)
end

-- Moves and resizes a game frame so its visible border fills the spot. Returns what it saved ({ x, y, w, h }), or nil
-- if the frame can't be measured.
local function PutSized(box, spot)
	local HUD, frame = Shy.HUD, box.foreign
	local fl, fb, fr, ft = Seen(frame)
	local el, eb, er, et = Seen(box, true)
	local k = frame:GetEffectiveScale()
	if not (fl and el) or issecretvalue(k) or k <= 0 then return nil end
	k = k / UIParent:GetEffectiveScale()
	-- The distance between the frame and its border stays the same.
	local x, y = (spot.x - (el - fl)) / k, (spot.y - (eb - fb)) / k
	local w, h = (spot.w + (el - fl) + (fr - er)) / k, (spot.h + (eb - fb) + (ft - et)) / k
	HUD.Sized(frame)
	local saved = HUD.Entry(box, true)
	saved.w, saved.h = w, h
	HUD.SetSpot(box, { x = x, y = y, scale = saved.scale })
	return { x = x, y = y, w = w, h = h }
end

-- Moves a piece to its spot, or docks it. Returns what it saved: { dock, wide } or { x, y, wide }. fits: by id, each
-- piece's width from before a `wide` spot changed it, so "yours" can restore it.
local function Put(box, spot, fits)
	local HUD = Shy.HUD
	if spot.room and box.room then box.room(spot.room) end
	if spot.sized and box.foreign then return PutSized(box, spot) end
	local k = select(3, Size(box))
	local wide
	if spot.wide then
		if fits[box.id] == nil then fits[box.id] = box:GetWidth() end
		wide = spot.w / k
		HUD.Fit(box, wide)
	end
	local dock = spot.dock
	if dock and HUD.DockTo(box, dock.host, dock.side) then
		-- StickAt does nothing if the host has a fixed place for this piece.
		HUD.StickAt(box, 0, dock.level)
		return { dock = dock.host.id, wide = wide }
	end
	local saved = HUD.Entry(box)
	local top = spot.y + spot.h
	local x, y = spot.x / k, (spot.shows and top - spot.shows or spot.y) / k
	-- Keeps your scale. A `hang` box grows down, so its top is saved too.
	HUD.SetSpot(box, { x = x, y = y, scale = saved and saved.scale, top = box.hang and top / k or nil })
	return { x = x, y = y, wide = wide }
end

-- Returns the legend's rectangle as a string to compare, or "none".
local function ReachNow()
	local F = Shy.HUD.Frames
	local l, b, r, t
	if F and F.LegendReach then l, b, r, t = F.LegendReach() end
	if not l then return "none" end
	return ("%d %d %d %d"):format(math.floor(l + 0.5), math.floor(b + 0.5), math.floor(r + 0.5), math.floor(t + 0.5))
end

-- Places a preset's pieces. Saves what each was given (kept.laid, by id), the legend's rectangle (kept.reach) and which
-- pieces were on (kept.ons). again: the preset is already in use, so pieces you've moved or resized since stay put.
local function Lay(kept, def, l, b, r, t, again)
	local HUD = Shy.HUD
	local laid = kept.laid
	local function Stays(home)
		local was = laid and laid[home.id]
		local box = was and Box(home)
		if not box then return false end
		local saved = HUD.Entry(box)
		if was.dock then
			local host = HUD.HostOf(box)
			return not ((host and host.id == was.dock) or (saved and saved.dockTo == was.dock))
		end
		if not (saved and saved.x and math.abs(saved.x - was.x) < 0.5 and math.abs(saved.y - was.y) < 0.5) then return true end
		return was.w ~= nil and not (saved.w and math.abs(saved.w - was.w) < 0.5 and math.abs(saved.h - was.h) < 0.5)
	end
	local put, places = {}, nil
	kept.yours, kept.fits = kept.yours or {}, kept.fits or {}
	local homes = HomesOf(def, l, b, r, t)
	local at = P.Homes(l, b, r, t, again and Stays or nil, homes)
	-- In order, so a host is placed before what docks to it.
	for _, home in ipairs(homes) do
		local id, spot = home.id, at[home.id]
		local box = spot and spot.box
		if not box or spot.reads or spot.rides then
			-- Never moved.
		elseif spot.stays or spot.off then
			put[id] = laid and laid[id] or nil
		else
			-- Saves your own place before a preset first moves it. false: it had none.
			if kept.yours[box.id] == nil then
				places = places or HUD.Places()
				kept.yours[box.id] = places[box.id] or false
			end
			put[id] = Put(box, spot, kept.fits)
		end
	end
	kept.laid, kept.reach, kept.ons = put, ReachNow(), Ons(def)
end

function P.Relaid(switched)
	if not P.On() or InCombatLockdown() then return false end
	local kept = Arranging()
	local def = kept and ARRANGED[kept.key]
	if not def or kept.plan ~= P.ARRANGE.plan or kept.ons == nil then return false end
	if kept.reach == ReachNow() and not (switched and kept.ons ~= Ons(def)) then return false end
	local l, b, r, t = P.Bars()
	if not l then return false end
	Lay(kept, def, l, b, r, t, true)
	Shy:Fire("SHY_PAD_HOMES")
	Shy:Fire("SHY_PAD_ARRANGED", kept.key)
	return true
end

-- After a reload, restores a column's height, a `wide` piece's width and a game frame's size. Moves nothing.
function P.Rooms()
	if not P.On() then return end
	local HUD = Shy.HUD
	local kept = Arranging()
	local def = kept and ARRANGED[kept.key]
	local l, b, r, t = P.Bars()
	if not (def and l) then return end
	-- A preset placed by an older plan used only def.homes.
	local homes = kept.plan == P.ARRANGE.plan and HomesOf(def, l, b, r, t) or def.homes
	for id, spot in pairs((P.Homes(l, b, r, t, nil, homes))) do
		local box, was = spot.box, kept.laid and kept.laid[id]
		if box and was and not spot.off then
			if spot.room and box.room then box.room(spot.room) end
			if was.wide then HUD.Fit(box, was.wide) end
			if was.w and box.foreign then
				HUD.Sized(box.foreign)
				HUD.Apply(box)
			end
		end
	end
end

function P.Arrange(key)
	local HUD = Shy.HUD
	if not P.On() then return false, "keys" end
	if InCombatLockdown() then return false, "fight" end
	if not core.db.layoutKey or not P.Arranges() then return false, "none" end
	local def = ARRANGED[key]
	if key ~= P.ARRANGE.YOURS and not def then return false, "none" end
	if def then
		local l, b, r, t = P.Bars()
		if not l then return false, "bars" end
		local kept, layout = Arranging(true)
		kept.key, kept.laid, kept.plan = key, nil, P.ARRANGE.plan
		-- ShyDock has to release the meters before Lay reads where they are.
		Shy:Fire("SHY_PAD_METERS")
		Lay(kept, def, l, b, r, t)
		-- So P.Home doesn't move them again.
		core.db.pad.homed = type(core.db.pad.homed) == "table" and core.db.pad.homed or {}
		core.db.pad.homed[layout] = P.HOME.version
	else
		local kept, layout = Arranging()
		if kept and kept.yours then
			local back = {}
			for id, saved in pairs(kept.yours) do
				local box = HUD.Find(id)
				if box then
					HUD.PutPlace(box, saved or nil)
					if box.room then box.room(nil) end
					back[#back + 1] = box
				end
			end
			-- A second time, because a piece may be docked to one that was put back after it.
			for _, box in ipairs(back) do HUD.Apply(box) end
		end
		for id, width in pairs(kept and kept.fits or {}) do
			local box = HUD.Find(id)
			if box then HUD.Fit(box, width, true) end
		end
		if kept then
			core.db.pad.arranged[layout] = nil
			Shy:Fire("SHY_PAD_METERS")
		end
	end
	-- Earlier undo steps belong to the places before this.
	if HUD.Undo then HUD.Undo.Restart() end
	Shy.Settings.Refresh()
	Shy:Fire("SHY_PAD_HOMES")
	Shy:Fire("SHY_PAD_ARRANGED", key)
	return true
end

function P.Known()
	if P.On() or C_GamePad.IsEnabled() == true or P.Plugged() then return true end
	local pad = core.db.pad
	return type(pad) == "table" and ((type(pad.homed) == "table" and next(pad.homed) ~= nil)
		or (type(pad.arranged) == "table" and next(pad.arranged) ~= nil))
end

-- The Screen page of the /shy window in gamepad mode (Shy.HubPad): a card for each preset and one for "yours", each
-- with a small picture drawn from the same homes that place the pieces.
--   UNDER    space between the cards, the text and the button
--   BUTTON   width and height of the Edit Mode button
--   BARS     the bars' width, bottom and height for a picture, when they aren't on screen to measure
--   LEAST    the smallest size a piece is drawn at
--   KINDS    how a piece is drawn (UI.MiniScreen). "window" if it isn't listed
local ROOM = { GAP = Shy.UI.GALLERY.GAP, UNDER = 14, BUTTON = { 180, 30 }, BARS = { 600, 110, 150 }, LEAST = 2,
	CAPTION = "Where your pieces sit", USED = "In use",
	YOURS = { title = "Yours", short = "As you had them",
		says = "Your pieces as you had them before you picked one of these. What you move in Edit Mode on Yours is kept here too." },
	EDIT = "Move any piece yourself, the gamepad's legend too. What you move here stays on your gamepad screen.",
	KINDS = { ["shyframes-player"] = "you", ["shyframes-pet"] = "you", ["shyframes-target"] = "target",
		["shyframes-targettarget"] = "target", ["shyframes-focus"] = "focus", ["shyframes-party"] = "group",
		meter = "meter", shythreat = "threat", ["shypanel.right"] = "meter" },
}
P.ROOM = ROOM

-- Returns the bars' rectangle, or about where the game would have them if they aren't on screen.
local function PictureBars()
	local l, b, r, t = P.Bars()
	if l then return l, b, r, t end
	local w, foot, h = ROOM.BARS[1], ROOM.BARS[2], ROOM.BARS[3]
	local across = UIParent:GetWidth() / 2
	return across - w / 2, foot, across + w / 2, foot + h
end

-- Returns nil if there's no such preset.
function P.Plan(key)
	local def = ARRANGED[key]
	if not def then return nil end
	local l, b, r, t = PictureBars()
	return (P.Homes(l, b, r, t, nil, HomesOf(def, l, b, r, t)))
end

-- Returns the spots for a card's picture. For "yours" that's the saved place of each piece a preset has moved, and the
-- current place of the rest.
local function Spots(key)
	local plan = P.Plan(key)
	if plan then return plan end
	local out = {}
	local kept = P.On() and Arranging() or nil
	local yours = kept and kept.yours
	for _, each in ipairs(P.ARRANGED) do
		for _, home in ipairs(each.homes) do
			local box, on, frame = nil, false, nil
			if not out[home.id] then box, on, frame = Piece(home) end
			local saved = box and yours and yours[box.id]
			if not on then
				-- Switched off, or already in the list.
			elseif saved == nil then
				local l, b, r, t
				if box then l, b, r, t = Seen(box, true) elseif home.reads then l, b, r, t = Seen(frame) end
				if l then out[home.id] = { x = l, y = b, w = r - l, h = t - b } end
			elseif type(saved) == "table" and saved.x then
				-- A piece without a saved place isn't drawn.
				local w, h, k = Size(box)
				out[home.id] = { x = saved.x * k, y = saved.y * k, w = w, h = h }
			end
		end
	end
	return out
end

local function Card(parent, key, says)
	local UI, C = Shy.UI, Shy.UI.colors
	local G = UI.GALLERY
	local card = UI.GalleryCard(parent)
	card.key = key
	local scene = CreateFrame("Frame", nil, card)
	scene:SetClipsChildren(true)
	UI.Skin(scene, G.PICTURE.field, C.rowEdge)
	local ground = scene:CreateTexture(nil, "BACKGROUND", nil, 1)
	ground:SetPoint("TOPLEFT", 1, -1)
	ground:SetPoint("BOTTOMRIGHT", -1, 1)
	UI.Paint(ground, G.PICTURE.ground)
	card.picture, card.scene = scene, scene
	UI.GalleryCardWords(card)
	card.name:SetText(says.title)
	card.short:SetText(says.short)
	card.mini = UI.MiniScreen(scene)
	function card:Size(wide)
		local tall = math.floor((wide - 2 * G.EDGE) * G.SHAPE + 0.5)
		self.wide, self.tall = wide - 2 * G.EDGE, tall
		UI.GalleryCardSize(self, wide, tall)
	end
	-- Draws the whole screen, scaled down and centered.
	function card:Draw()
		local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
		local k = math.min(self.wide / sw, self.tall / sh)
		local ox, oy = (self.wide - sw * k) / 2, (self.tall - sh * k) / 2
		local mini = self.mini
		mini:Begin(self.wide, self.tall)
		local function Put(x, y, w, h, kind)
			local l, b = ox + x * k, oy + y * k
			mini:Put(kind, l, b, l + math.max(ROOM.LEAST, w * k), b + math.max(ROOM.LEAST, h * k))
		end
		local l, b, r, t = PictureBars()
		Put(l, b, r - l, t - b, "bars")
		local F = Shy.HUD.Frames
		local legend = F and F.LegendUp and F.LegendUp() and Shy.HUD.Find(F.LEGEND.id)
		if legend then
			local ll, lb, lr, lt = Shy.UI.ScreenRect(legend, true)
			if ll then Put(ll, lb, lr - ll, lt - lb, "window") end
		end
		-- shows: a column's current height, which can be less than its spot.
		local def = ARRANGED[self.key]
		for id, spot in pairs(Spots(self.key)) do
			local home = def and def.homes.by[id]
			if not spot.off and not (home and home.drawn and not home.drawn()) then
				local tall = spot.shows or spot.h
				Put(spot.x, spot.y + spot.h - tall, spot.w, tall, ROOM.KINDS[id] or "window")
			end
		end
		mini:Done()
	end
	-- on: whether this one is in use.
	function card:Paint(on)
		self.on = on
		UI.GalleryCardLit(self, on, self.hover)
		UI.GalleryCardUsed(self, on and ROOM.USED or nil)
	end
	card:SetScript("OnEnter", function(self)
		self.hover = true
		UI.GalleryCardLit(self, self.on, true)
	end)
	card:SetScript("OnLeave", function(self)
		self.hover = false
		UI.GalleryCardLit(self, self.on, false)
	end)
	return card
end

-- Builds the page. Returns its frame and a refresh function, or nil if there's nothing to place, and then the page
-- shows its default text.
P.Room = function(page, top)
	if not P.Arranges() then return nil end
	local UI, C = Shy.UI, Shy.UI.colors
	local f = CreateFrame("Frame", nil, page)
	f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -6)
	local wide = page.width
	f.cards = {}
	local list = { { key = P.ARRANGE.YOURS, says = ROOM.YOURS } }
	for _, def in ipairs(P.ARRANGED) do list[#list + 1] = { key = def.key, says = def } end
	local each = math.floor((wide - (#list - 1) * ROOM.GAP) / #list)
	local G = UI.GALLERY
	local under = G.CAPTION + G.CAPTION_UNDER
	f.caption = CreateFrame("Frame", nil, f)
	f.caption:SetSize(wide, G.CAPTION)
	f.caption:SetPoint("TOPLEFT")
	UI.GalleryCaptions(f.caption, { hn = 1, heads = { { title = ROOM.CAPTION, col = 0, span = #list } } }, each + ROOM.GAP)
	f.why = UI.Text(f, "", UI.TYPE.body, false, C.bad)
	local function Read()
		local on = P.Arranged()
		for _, card in ipairs(f.cards) do
			card:Paint(card.key == on)
			card:Draw()
		end
		f.says:SetText((ARRANGED[on] or ROOM.YOURS).says)
		f:Fit()
	end
	for i, item in ipairs(list) do
		local card = Card(f, item.key, item.says)
		card:Size(each)
		card:SetPoint("TOPLEFT", (i - 1) * (each + ROOM.GAP), -under)
		card:SetScript("OnClick", function(self)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			local ok, why = P.Arrange(self.key)
			f.why:SetText(ok and "" or P.WHY[why] or P.WHY.none)
			Read()
		end)
		f.cards[i] = card
	end
	f.says = UI.Text(f, "", UI.TYPE.body, false, C.text)
	f.says:SetJustifyH("LEFT")
	f.says:SetWordWrap(true)
	f.says:SetWidth(wide)
	f.says:SetPoint("TOPLEFT", f.cards[1], "BOTTOMLEFT", 0, -ROOM.UNDER)
	f.why:SetJustifyH("LEFT")
	f.why:SetWordWrap(true)
	f.why:SetWidth(wide)
	f.why:SetPoint("TOPLEFT", f.says, "BOTTOMLEFT", 0, -4)
	f.edit = Shy.HUD.LayoutButton(f, ROOM.BUTTON[1])
	f.edit:SetHeight(ROOM.BUTTON[2])
	f.edit:SetPoint("TOPLEFT", f.why, "BOTTOMLEFT", 0, -ROOM.UNDER)
	f.editSays = UI.Text(f, ROOM.EDIT, UI.TYPE.body, false, C.dim)
	f.editSays:SetJustifyH("LEFT")
	f.editSays:SetWordWrap(true)
	f.editSays:SetWidth(wide - ROOM.BUTTON[1] - 14)
	f.editSays:SetPoint("LEFT", f.edit, "RIGHT", 14, 0)
	function f:Fit()
		local why = self.why:GetText() ~= "" and (self.why:GetStringHeight() or 0) or 0
		self:SetSize(wide, under + self.cards[1]:GetHeight() + ROOM.UNDER + (self.says:GetStringHeight() or 0) + 4 + why
			+ ROOM.UNDER + ROOM.BUTTON[2])
	end
	Read()
	-- For changes made elsewhere, such as in Settings or Edit Mode.
	local function Follow() if f:IsVisible() then Read() end end
	Shy:On("SHY_PAD_ARRANGED", Follow)
	Shy:On("SHY_PAD_HOMES", Follow)
	Shy:On("SHY_HUD_LAYOUT", function(on) if not on then Follow() end end)
	return f, function()
		f.why:SetText("")
		Read()
	end
end
if Shy.HubPad then Shy.HubPad("screen", P.Room) end

local owed   -- work left for after combat: true, or "switch" if a piece may have been switched on or off
local Switched   -- defined below
local events = CreateFrame("Frame")
events:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("CVAR_UPDATE")
events:SetScript("OnEvent", function(_, event, name)
	if event == "CVAR_UPDATE" then
		if name == "damageMeterEnabled" then Switched() end
		return
	end
	if event == "PLAYER_REGEN_ENABLED" then
		if owed then
			local switch = owed == "switch"
			owed = nil
			P.Home()
			P.Relaid(switch)
			P.Rooms()
		end
		return
	end
	if event == "INPUT_DEVICE_INTERFACE_TRANSITION" then
		Shy.Visible.Refresh()
		Shy.Settings.Refresh()
		Shy:Fire("SHY_PAD_SCREEN", P.On())
	end
	if not P.On() then return end
	C_Timer.After(P.HOME.wait, function()
		if InCombatLockdown() then
			owed = owed or true
		else
			-- Without `switched`: at login, a piece that isn't made yet would look switched off.
			P.Home()
			P.Relaid()
			P.Rooms()
		end
	end)
end)
-- In Edit Mode you may have moved the legend or switched a piece on or off.
Shy:On("SHY_HUD_LAYOUT", function(on)
	if on or not P.On() then return end
	if InCombatLockdown() then owed = "switch" else P.Relaid(true) end
end)
-- Any setting may have switched a piece on or off, so this checks once, shortly after the last change or after combat.
local switched = false
function Switched()
	if switched or not P.On() or not Arranging() then return end
	switched = true
	C_Timer.After(P.HOME.soon, function()
		switched = false
		-- Closing Edit Mode does it.
		if Shy.HUD.IsUnlocked() then return end
		if InCombatLockdown() then owed = "switch" else P.Relaid(true) end
	end)
end
Shy:On("SHY_SWITCH", Switched)
Shy:On("SHY_SETTING", Switched)
Shy.Entered(events)

-- Offering to switch, at login or when you plug a gamepad in or out. The card's button sets the game's Gamepad UI
-- setting, and the game reloads the UI for that. The setting only takes straight from a click, so the card runs this
-- job first (switches = true below).
local SWITCH = {
	-- Seconds to wait after GAME_PAD_DISCONNECTED. The game still lists the device for about a second.
	gone = 2,
	TO = {
		pad = { title = "Gamepad connected", yes = "Switch", keep = "Not now", label = "Switch to the gamepad screen",
			says = "Your gamepad is connected. Switch to the gamepad screen?" },
		keys = { title = "Gamepad unplugged", yes = "Switch back", keep = "Stay", label = "Switch back to keys and mouse",
			says = "Your gamepad is unplugged. Switch back to keys and mouse?" },
	},
}
P.SWITCH = SWITCH
local along, alongOrder, declined = {}, {}, {}   -- declined: "pad" or "keys" -> true until the next login or reload

function P.Along(key, spec)
	if not along[key] then alongOrder[#alongOrder + 1] = key end
	along[key] = spec
	if Shy.Changes then Shy.Changes.Check() end
end

-- Returns an addon's line for the card, or nil.
local function Said(key)
	local ok, words = pcall(along[key].says)
	if ok and type(words) == "string" and words ~= "" then return words end
	if not ok then geterrorhandler()(words) end
end

-- Whether a gamepad is plugged in. The game always lists a combined device too, but that one has no name.
function P.Plugged()
	for _, id in ipairs(C_GamePad.GetAllDeviceIDs() or {}) do
		local raw = C_GamePad.GetDeviceRawState(id)
		if raw and type(raw.name) == "string" and raw.name ~= "" then return true end
	end
	return false
end

-- Returns the switch to offer: "pad", "keys", or nil if the screen already matches, the setting is off or you declined.
function P.Due()
	if core.db.pad and core.db.pad.noOffer then return nil end
	local to
	if P.On() then
		if not P.Plugged() then to = "keys" end
	elseif P.Plugged() then
		to = "pad"
	end
	if to and not declined[to] then return to end
	return nil
end

-- Switches to "pad" or "keys", and the game reloads. Runs the addons' P.Along work first, because nothing runs after.
-- chosen: which choices were ticked, by row id ("along." .. key). Returns false in combat.
function P.Switch(to, chosen)
	if InCombatLockdown() then return false end
	if to == "pad" then
		for _, key in ipairs(alongOrder) do
			local spec = along[key]
			if Said(key) and (not spec.choice or (chosen and chosen["along." .. key])) then
				local ok, err = pcall(spec.take)
				if not ok then geterrorhandler()(err) end
			end
		end
	end
	local style = Enum.InputDeviceInterfaceType
	SetCVar("InputDeviceInterfaceStyle", to == "pad" and style.Gamepad or style.Mkb)
	return true
end

-- Returns the card's rows, or nil if there's nothing to offer.
local function Rows()
	local to = P.Due()
	if not to then return nil end
	local says = SWITCH.TO[to]
	local rows = { { id = to, main = true, label = says.label, says = says.says } }
	if to == "pad" then
		local lines = {}
		for _, key in ipairs(alongOrder) do
			local words = Said(key)
			if words and along[key].choice then
				rows[#rows + 1] = { id = "along." .. key, label = along[key].choice, words = words, on = false, needs = to }
			elseif words then
				lines[#lines + 1] = words
			end
		end
		if #lines > 0 then rows[1].words = table.concat(lines, " ") end
	end
	return rows
end

local function Say(field)
	return function()
		local to = P.Due()
		return to and SWITCH.TO[to][field] or nil
	end
end

-- With keys and mouse on, pressing A on the gamepad doesn't count as a click for this.
Shy.Changes.Add({
	id = "pad", order = 90, switches = true,
	title = Say("title"), yes = Say("yes"), keep = Say("keep"),
	rows = Rows,
	apply = function(chosen, rows) return P.Switch(rows[1].id, chosen) end,
	skip = function(rows) declined[rows[1].id] = true end,
})

local plug = CreateFrame("Frame")
plug:RegisterEvent("GAME_PAD_CONNECTED")
plug:RegisterEvent("GAME_PAD_DISCONNECTED")
plug:SetScript("OnEvent", function(_, event)
	if event == "GAME_PAD_CONNECTED" then
		Shy.Changes.Check()
	else
		C_Timer.After(SWITCH.gone, Shy.Changes.Check)
	end
end)
