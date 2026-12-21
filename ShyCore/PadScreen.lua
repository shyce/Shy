-- Shy.PadScreen: the screen in the game's gamepad mode. Pieces that only serve keys and mouse (the micro menu, the
-- bag bar, the gryphons at the bar's ends) go away as the mode turns on and come back as it turns off, with no
-- reload. Each has its own switch for gamepad mode, in the Settings room and in the piece's Edit Mode panel, kept in
-- ShyCoreDB.pad.shown. Away is a Shy.Visible rule that nothing brings up: the frames fade out and stop taking the
-- mouse, so they never come up under the cursor and a click there reaches the world. The game's frames are never
-- hidden or moved (that would taint Edit Mode). Put away, a piece takes no room: Edit Mode leaves it out, and what lays
-- pieces out asks Gone first. Our own pieces for keys and mouse (the bars, their ends) are hidden outright.
--
--   Shy.PadScreen.On()               the game's gamepad mode is on
--   Shy.PadScreen.Shown(key)         whether a piece shows in gamepad mode: its switch, else off
--   Shy.PadScreen.SetShown(key, on)
--   Shy.PadScreen.Away(key)          put away now: the mode is on and the piece's switch is off
--   Shy.PadScreen.Gone(frame)        whether it is a frame of a piece put away now, or the piece's box (by its id). The
--                                    game still calls it visible, but it is faded out, so it takes no room on the screen
--   Shy.PadScreen.Frames(key, fn)    an addon gives the frames of a piece it draws (fn() -> a frame, a list or nil)
--   Shy.PadScreen.PIECES             the pieces: { key, title, piece (its Edit Mode id or ids), frames(), needs }
--   Shy.PadScreen.Along(key, spec)   what an addon brings along as you switch (below): spec.says() -> a line for
--                                    the switch, or nil for nothing; spec.take() runs as you press the card's button.
--                                    spec.choice = a label: the line is a choice of its own, a box off each time the
--                                    card comes up, its line under it; take() runs only if you tick it
--   Shy.PadScreen.ARRANGED           the presets: { key, title, short, says, homes, meters, narrow }
--   Shy.PadScreen.Arranged()         the one on in this layout, by its key, or "yours"
--   Shy.PadScreen.Arrange(key)       put one on, or "yours" back -> true, or false and why (Shy.PadScreen.WHY):
--                                    "keys" (not in gamepad mode), "fight", "bars" (the bars aren't up), "none"
--   Shy.PadScreen.Arranges()         whether a preset has a piece to place on this screen
--   Shy.PadScreen.Homes(l, b, r, t, stays, homes) -> spots by id, blocks: where a list of homes plans every piece
--   Shy.PadScreen.Plan(key)          -> spots by id: where that preset plans every piece now, on or off
--   Shy.PadScreen.Meters()           the preset in use places the damage meter and the threat meter
--   Shy.PadScreen.Relaid(switched)   lays the preset in use again if the legend moved, or (switched) a switch changed
--   Shy.PadScreen.Rooms()            gives the preset's pieces their room, width and size again (after a reload)
--   Shy.PadScreen.Known()            a gamepad is plugged in or in use, or this profile has a gamepad screen
-- Bus: "SHY_PAD_SCREEN" (on) after the mode turned and the pieces were put away or back.
--      "SHY_PAD_SHOWN" (key) after a piece's switch was set.
--      "SHY_PAD_HOMES" after a gamepad layout's pieces were given their homes.
--      "SHY_PAD_METERS" when who places the meters changed, before a preset is laid (Shy.PadScreen.Meters).
--      "SHY_PAD_ARRANGED" (key) after an arrangement was put on (Shy.PadScreen.Arrange, under "Arrangements").
--
-- The switch, a job on the family's change card (Shy.Changes): a gamepad plugged in on keys and mouse offers the
-- game's gamepad screen, at login too; none left plugged in in gamepad mode offers keys and mouse back. The card's
-- button sets the game's own Gamepad UI setting, first of the card's jobs (the game takes it only straight off the
-- click), and the game reloads the UI to change over (its only way, measured in game: from an addon too). That is
-- the card's one reload: what the other jobs and the addons bring along is done in the same click. "Not now" holds
-- until the next login. A setting turns it off.
-- (Measured in game: the device list still names an unplugged pad as the game says it went, and is empty a second
-- later. The game's combined device is listed too, with no name: only a device with a name is a pad.)

local Shy = Shy
local core = Shy.core

local P = {}
Shy.PadScreen = P

-- The rule a piece wears while it is away: no condition, nothing left of it.
local AWAY = { when = {}, rest = 0 }
P.TAKES = "It's put away in gamepad mode."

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
			-- (A list of frames, not one.)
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

-- Away, a piece gives the mouse away: its frames and everything in them stop taking it, so a click there reaches the
-- world and nothing comes up under the cursor. What was taken is given back as the piece is wanted again.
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

-- Each piece wears its rule while it is away and no other's on the same frames (`takes`).
for _, def in ipairs(P.PIECES) do
	local key = def.key
	Shy.Visible.Wear("pad." .. key, {
		title = def.title, frames = def.frames, takes = P.TAKES, firm = true, stays = true, mouse = Mouse(def),
		rule = function() return P.Away(key) and AWAY or nil end,
	})
end

-- Their switches: one row each, in the Settings room and on the piece's own panel.
-- (The arrangements' choice, the Screen room's cards as a row: its items are filled in under P.ARRANGED.)
local arrangeItems = { { value = "yours", text = "Yours" } }
local list = {
	{ section = "In gamepad mode" },
	{ id = "pad.arrange", label = "Screen preset", items = arrangeItems, default = "yours", dropdown = true,
		words = "gamepad controller layout arrange arrangement preset unit frames player target quests party beside over top corner yours",
		desc = "Where your frames, quests and party sit round your gamepad's buttons. Yours is how you had them before you picked one.",
		get = function() return P.Arranged() end,
		set = function(key)
			local ok, why = P.Arrange(key)
			if not ok then core:Print(P.WHY[why] or P.WHY.none) end
		end,
		shown = function() return P.On() and P.Arranges() end },
	{ note = "These go away while you play with a gamepad. Tick one to keep it on your screen." },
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
-- (The switch's own: whether a gamepad plugged in or out offers the other screen.)
list[#list + 1] = {
	id = "pad.offer", label = "Offer to switch", default = true, words = "gamepad controller plug unplug switch",
	desc = "Plug a gamepad in or out and Shy offers the screen that goes with it.",
	get = function() return not (core.db.pad and core.db.pad.noOffer) end,
	set = function(on)
		Kept()
		core.db.pad.noOffer = (not on) or nil
		if Shy.Changes then Shy.Changes.Check() end
		Shy.Settings.Refresh()
	end,
}
core:Settings(list)

-- First-time homes round the gamepad's bars, given once per gamepad layout (ShyCoreDB.pad.homed). Never in combat.
--   gap: between a frame and the bars or another frame. edge: off the screen's edge. wait: seconds after the mode turned.
--   version: the newest `since` in P.HOMES. least: the least room a column piece gets. soon: seconds before a re-lay.
--   thin: a piece thinner than this blocks nothing.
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

-- The gamepad's bars on the screen: left, bottom, right, top (UIParent units), or nil while they don't show.
function P.Bars()
	local bars = _G.GamepadMainActionBarFrame
	if not bars then return nil end
	local l, b, r, t = Shy.UI.ScreenRect(bars)
	if not l then return nil end
	return l, b, r, t
end

-- The layout in use is the game's gamepad layout or one made for the gamepad, and its key (Editor.lua's).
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

local function Size(box)
	local k = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return box:GetWidth() * k, box:GetHeight() * k, k
end

-- Returns how far from the screen's middle a frame over the bars goes to clear the pieces across the middle.
-- Asks HUD.InLayout, so a hidden cast bar or cooldown manager counts and a later re-lay gives the same places.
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

-- Returns whether a rect overlaps a planned spot or block. Its rise over its top counts.
local function Hits(x, y, w, h, o)
	return x < o.x + o.w and x + w > o.x and y < o.y + o.h + (o.rise or 0) and y + h > o.y
end

-- Returns what a rect would overlap: a spot planned before it or a block.
-- slot: spots sharing it are skipped. twin: spots of the mirrored pair are skipped.
local NONE = {}   -- no blocks
local function On(at, homes, blocks, x, y, w, h, slot, twin)
	for _, each in ipairs(homes) do
		local o = at[each.id]
		if o and not (slot and o.slot == slot) and not (twin and o.paired) and Hits(x, y, w, h, o) then return o end
	end
	for _, o in ipairs(blocks) do
		if Hits(x, y, w, h, o) then return o end
	end
end

-- Returns the bottom at which a rect overlaps nothing, stepping over (way 1) or under (-1) each thing in its way.
-- Nil when that way leaves the screen or never comes clear.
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

-- Returns the bottom at which a rect and its mirror across the screen's middle are both clear, or nil.
-- You and your target stay level when only one side is in the way.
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

-- A home's fields. Its place is worked out from the bars and the spots planned before it.
--   id                          the piece's id (the spot's name for a `frame`)
--   frame = name                the piece is that game frame
--   side = "left" | "right"     beside the bars at that end, level with them
--   above = "left" | "right"    over the bars, that side of the screen's middle
--   corner = "topleft"          in the screen's corner
--   under, over = id            under or over that spot, flush with its end
--   beside = id                 beside that spot on its outer side, level with its bottom
--   column = id                 right under that spot, flush with its right edge, its room down to what is under it
--   edge = "left"               at the left edge, half way up
--   down = "left"               at the left edge, from the top down
--   mirror = frame name         as far from the right edge as that frame is from the left
--   sized = true                a game frame placed at the spot's size too: its border fills the spot
--   place = fn                  fn() -> left, bottom, right, top, or nil for the other rules
--   wide = id                   as wide as that spot (Shy.HUD.Fit)
--   dock = true                 docked to the spot it is placed by, a seam off it (HUD.DockTo)
--   seam = true                 a seam off it, not docked
--   rise = fn                   fn() -> how far its marks rise over its top
--   slot = name                 pieces that take turns in one place: they don't block each other
--   drawn = fn                  in a card's picture only while fn() is true
--   on = fn                     switched on only while fn() is true
--   wakes = fn                  fn() true: a preset that places it brings it into use, so it counts before then
--   blank = true                planned with no piece too: its place is kept while its frame isn't made
--   reads = true                not moved: read where it is, and the rest keeps clear of it
--   rides = id                  docked to that spot by its own dock: goes where that spot goes
-- A switched-off piece is planned too (spot.off): nothing closes up into its place. It is not placed or drawn.
-- A `side` spot that can't stand beside the bars says so (spot.fell): off the screen, or on a spot planned before it.

-- Returns a home's piece (nil: none), whether it is switched on, and its game frame.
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

-- Returns a home's piece while it is switched on.
local function Box(home)
	local box, on = Piece(home)
	if on then return box end
end
P.Box = Box

-- Returns the pieces a list of homes names, keyed by box and by id.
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

-- Returns a region's rect on screen (left, bottom, right, top), hidden or not. Nil while it can't be read.
-- piece: it is a HUD piece, read by the border its look draws.
local function Seen(region, piece)
	local HUD = Shy.HUD
	local l, b, r, t = Shy.UI.ScreenRect(piece and HUD.Face and HUD.Face(region) or region, true)
	if not l then return nil end
	return l, b, r, t
end

-- Returns what no piece is planned on: the legend's reach and, for a preset, the bars and every other piece.
local function Blocks(l, b, r, t, homes, own)
	local HUD, blocks = Shy.HUD, {}
	local F = HUD.Frames
	if F and F.LegendReach then
		local ll, lb, lr, lt = F.LegendReach()
		if ll then blocks[1] = { x = ll, y = lb, w = lr - ll, h = lt - lb } end
	end
	if not homes.around then return blocks end
	blocks[#blocks + 1] = { x = l, y = b, w = r - l, h = t - b }
	local legend, thin = F and F.LEGEND and F.LEGEND.id, P.HOME.thin
	HUD.Each(function(box)
		if own[box] or not box.id or box.id == legend or box.window or box.still or box.carried or box.leader then return end
		if P.ARRANGE.FREE[box.id] or not HUD.InLayout(box) then return end
		-- (Docked to a piece the preset places: it goes with that piece.)
		local host = HUD.HostOf(box)
		if host and own[host] then return end
		local x, y, x2, y2 = Seen(box, true)
		if x and x2 - x >= thin and y2 - y >= thin then blocks[#blocks + 1] = { x = x, y = y, w = x2 - x, h = y2 - y, id = box.id } end
	end)
	-- A column's least room under the piece it hangs from is kept: what is planned before it steps round it.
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

-- Returns the spot of a piece that stays where it is, or nil while it can't be read.
local function Stood(home, box, frame)
	local l, b, r, t
	if box then l, b, r, t = Seen(box, true) elseif frame then l, b, r, t = Seen(frame) end
	if not l then return nil end
	return { x = l, y = b, w = r - l, h = t - b, side = home.side, stays = true, reads = home.reads or home.rides }
end

-- Returns the rect of the frame a home mirrors, by the border its look draws. Nil while it can't be read.
local function Mirrored(name)
	local frame = rawget(_G, name)
	if not frame then return nil end
	local box = Shy.HUD.Adopted(frame)
	if box then return Seen(box, true) end
	return Seen(frame)
end

-- Returns the top of the highest thing under `top` across x to x + w: a spot planned before, a block, or 0.
-- A thing nearer the top than the least room is skipped: no size could keep clear of it.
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

-- Returns a piece's planned spot by its home's rule, or nil when the rule has nothing to go by.
-- A spot keeps `side` (the end what is under or over it is flush with) and `out` (the way what is beside it goes).
local function Planned(home, box, at, blocks, homes, own, l, b, r, t)
	local gap, edge, seam = P.HOME.gap, P.HOME.edge, Shy.HUD.SEAM
	local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
	-- (A sized game frame takes the spot's size: its own may be secret, and isn't read.)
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
		-- (Placed by its own addon there.)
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
		-- (A sized frame with nothing to mirror has no size to take: no rule.)
		if cl or not home.sized then x, y, fixed = sw - (cl or edge) - w, cb or edge, true end
	elseif home.column and by then
		-- Its room: from under the spot it hangs from down to the highest thing under it.
		local top = by.y - apart
		x = by.x + by.w - w
		room = math.max(P.HOME.least, top - Floor(at, homes, blocks, x, w, top, home.slot) - gap)
		y, fixed, docks, level = top - room, true, "BOTTOM", "RIGHT"
	elseif home.under and by then
		local right = by.side == "right"
		x, y = by.x + (right and by.w - w or 0), by.y - apart - h - rise
		docks, level = "BOTTOM", right and "RIGHT" or "LEFT"
		-- (What rises over it needs more than a dock's seam.)
		if rise > 0 then docks = nil end
	elseif home.over and by then
		local right = by.side ~= "right"
		x, y = by.x + (right and by.w - w or 0), by.y + by.h + over + apart
		docks, level = "TOP", right and "RIGHT" or "LEFT"
		if over > 0 then docks = nil end
	elseif home.beside and by then
		-- Beside it toward the screen's edge. No room there: over it, flush with that end, and not docked.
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
	-- Not beside the bars: past the screen's edge there, or on a spot planned before it (chat, the meters).
	local fell = home.side ~= nil and (x < edge or x + w > sw - edge or On(at, homes, NONE, x, y, w, h + rise) ~= nil)
	local tall = h
	if room then h = room end
	if not fixed then
		-- (As wide as the spot it goes by, it keeps flush with it.)
		if not wide then x = math.max(edge, math.min(x, sw - edge - w)) end
		y = math.max(edge, math.min(y, sh - edge - h - rise))
		-- Never on a spot planned before it or a block: stepped over it, or under where there is no room over.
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
	-- Docked only to a piece that is switched on: a host that is off holds nothing.
	if home.dock and docks and by and by.box and not by.off then
		spot.dock = { host = by.box, side = docks, level = level }
	end
	return spot
end

-- Returns every piece's planned spot by id ({ box, x, y, w, h, ... }, UIParent units), then the blocks.
-- stays(home) true: the piece stays where it is now and the rest goes by that. homes: P.HOMES unless given.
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
				-- (No rule to go by: it stays where it is.)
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

-- The homes given to the gamepad layout in use, once. True when they were given now.
function P.Home()
	if not P.On() or InCombatLockdown() then return false end
	local key = PadLayout()
	if not key or key ~= core.db.layoutKey then return false end
	local pad = core.db.pad or {}
	core.db.pad = pad
	pad.homed = type(pad.homed) == "table" and pad.homed or {}
	-- (The newest home it was given: true from before homes had versions.)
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

-- Presets: every piece of the gamepad screen planned round the bars, picked in the Screen room. Picking one places
-- our pieces only (Shy.HUD.SetSpot, Shy.HUD.DockTo): nothing of the game's layout is written, so no reload.
-- Yours is each piece as it was before the first preset moved it (ShyCoreDB.pad.arranged[layout].yours).
--   half: from the screen's middle to a frame over the bars, as the game's gamepad layout has it.
--   FREE: pieces the rest doesn't keep clear of (the game's tracker is a tall, mostly empty frame).
--   plan: the presets' version, kept with a preset as it is laid. One laid by an older plan is left as it stands.
P.ARRANGE = { half = 185, YOURS = "yours", FREE = { ["shyquest-tracker"] = true }, plan = 3 }

-- Returns the damage meter's corner as ShyDock has it (chat's border mirrored), or nil without ShyDock.
local function MeterCorner()
	local dock = Shy.addons.Dock
	if dock and dock.MeterCorner then return dock:MeterCorner() end
end

-- Returns whether the game's damage meter is switched on.
local function MeterOn()
	local D = Shy.HUD.Docks
	if D and D.MeterOn then return D.MeterOn() end
	return C_CVar.GetCVarBool("damageMeterEnabled") == true
end

-- Returns whether ShyDock keeps the meter's piece in use while a preset places it.
local function MeterWakes()
	return Shy.addons.Dock ~= nil
end

-- Returns how far over your frame and your target's the combo points and buff icons rise.
local function FrameRise()
	local frames = Shy.addons.Frames
	return frames and frames.Overhang and frames:Overhang() or 0
end

-- What every preset has first: the pieces that stay where they are (read).
P.AROUND = {
	{ id = "minimap", frame = "MinimapCluster", reads = true },
	{ id = "chat", frame = "ChatFrame1", reads = true },
}
-- The meters as a preset has them unless it gives its own: the damage meter straight across from chat, at chat's
-- size, the threat meter docked on top of it at its width. Off, each keeps its place blank.
P.METERS = {
	{ id = "meter", frame = "DamageMeter", place = MeterCorner, mirror = "ChatFrame1", sized = true, blank = true,
		on = MeterOn, wakes = MeterWakes },
	{ id = "shythreat", over = "meter", wide = "meter", dock = true },
}
-- The info bars docked to chat and the meter: each goes where its host goes.
P.RIDES = {
	{ id = "shypanel.left", rides = "chat" },
	{ id = "shypanel.right", rides = "meter" },
}
-- What every preset has last: the quests under the minimap down to the threat meter, the party down the left edge.
-- The raid takes the party's place: one of the two is up at a time.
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
		says = "You and your target over your buttons, at either side of the middle. The game's own gamepad screen has them there.",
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
	fight = "Not in a fight. Pick it again after.",
	bars = "Your gamepad's buttons aren't on screen yet. Try again in a moment.",
	none = "There's nothing to arrange here yet.",
}
local ARRANGED = {}
for _, def in ipairs(P.ARRANGED) do
	-- Each preset's list: what stays, its meters, the info bars, its own frames, then the columns.
	-- `around`: every other piece blocks. `by`: its homes by id.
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

-- What is kept for the layout in use (nil: nothing), made if `make`.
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

-- Returns whether a preset has a piece to place here. Without one there is nothing to pick.
function P.Arranges()
	for _, def in ipairs(P.ARRANGED) do
		for _, home in ipairs(def.homes) do
			if not (home.reads or home.rides) and Piece(home) then return true end
		end
	end
	return false
end

-- Returns whether the preset in use places the meters. One laid by the plan before they were pieces doesn't.
function P.Meters()
	local kept = P.On() and Arranging() or nil
	return kept ~= nil and ARRANGED[kept.key] ~= nil and kept.plan ~= nil
end

-- Returns the homes a preset goes by round the bars (l, b, r, t): its own, or its `narrow` preset's where a frame
-- of its own can't stand beside the bars (spot.fell). Both name the same pieces.
local function HomesOf(def, l, b, r, t)
	local narrow = def.narrow and ARRANGED[def.narrow]
	if narrow then
		for _, spot in pairs((P.Homes(l, b, r, t, nil, def.homes))) do
			if spot.fell then return narrow.homes end
		end
	end
	return def.homes
end

-- Returns which of a preset's pieces exist and are switched on, as one string.
local function Ons(def)
	local out = {}
	for i, home in ipairs(def.homes) do
		local box, on = Piece(home)
		out[i] = box and (on and "1" or "0") or "-"
	end
	return table.concat(out)
end

-- Places a game frame so the border its look draws fills the planned spot: its place and its size.
-- Returns what was written, or nil while the frame can't be measured.
local function PutSized(box, spot)
	local HUD, frame = Shy.HUD, box.foreign
	local fl, fb, fr, ft = Seen(frame)
	local el, eb, er, et = Seen(box, true)
	local k = frame:GetEffectiveScale()
	if not (fl and el) or issecretvalue(k) or k <= 0 then return nil end
	k = k / UIParent:GetEffectiveScale()
	-- (The frame stands as far outside its border as it does now.)
	local x, y = (spot.x - (el - fl)) / k, (spot.y - (eb - fb)) / k
	local w, h = (spot.w + (el - fl) + (fr - er)) / k, (spot.h + (eb - fb) + (ft - et)) / k
	HUD.Sized(frame)
	local saved = HUD.Entry(box, true)
	saved.w, saved.h = w, h
	HUD.SetSpot(box, { x = x, y = y, scale = saved.scale })
	return { x = x, y = y, w = w, h = h }
end

-- Places a piece at its planned spot, docked where the plan docks it. Returns what was written.
-- fits: the width each piece had before a spot gave it one, by id (what Yours gives back).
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
		-- (Its host's own seat for it takes no offset: StickAt answers false there.)
		HUD.StickAt(box, 0, dock.level)
		return { dock = dock.host.id, wide = wide }
	end
	local saved = HUD.Entry(box)
	local top = spot.y + spot.h
	local x, y = spot.x / k, (spot.shows and top - spot.shows or spot.y) / k
	-- (Its place alone: the size you gave it stays. One that hangs keeps its top.)
	HUD.SetSpot(box, { x = x, y = y, scale = saved and saved.scale, top = box.hang and top / k or nil })
	return { x = x, y = y, wide = wide }
end

-- Returns the legend's reach now as a string ("none": it isn't in use).
local function ReachNow()
	local F = Shy.HUD.Frames
	local l, b, r, t
	if F and F.LegendReach then l, b, r, t = F.LegendReach() end
	if not l then return "none" end
	return ("%d %d %d %d"):format(math.floor(l + 0.5), math.floor(b + 0.5), math.floor(r + 0.5), math.floor(t + 0.5))
end

-- Places a preset's pieces round the bars (l, b, r, t). Keeps what was written for each (kept.laid, by id), the
-- legend's reach (kept.reach) and which pieces were on (kept.ons).
-- again: laid over itself. A piece moved by hand since stays where it is, and the rest goes by that.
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
		-- (Sized by hand since: its size is yours too.)
		return was.w ~= nil and not (saved.w and math.abs(saved.w - was.w) < 0.5 and math.abs(saved.h - was.h) < 0.5)
	end
	local put, places = {}, nil
	kept.yours, kept.fits = kept.yours or {}, kept.fits or {}
	local homes = HomesOf(def, l, b, r, t)
	local at = P.Homes(l, b, r, t, again and Stays or nil, homes)
	-- In the list's order: a host is placed before what docks to it.
	for _, home in ipairs(homes) do
		local id, spot = home.id, at[home.id]
		local box = spot and spot.box
		if not box or spot.reads or spot.rides then
			-- (Not placed here.)
		elseif spot.stays or spot.off then
			put[id] = laid and laid[id] or nil
		else
			-- Its entry before the first preset moved it: what Yours puts back.
			if kept.yours[box.id] == nil then
				places = places or HUD.Places()
				kept.yours[box.id] = places[box.id] or false
			end
			put[id] = Put(box, spot, kept.fits)
		end
	end
	kept.laid, kept.reach, kept.ons = put, ReachNow(), Ons(def)
end

-- Lays the preset in use again when the legend's reach changed, or (switched) a piece was switched on or off.
-- A preset laid by an older plan is left as it stands until it is picked again. Returns true when laid again.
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

-- Gives the pieces the preset in use placed what isn't saved, after a reload: a column piece its room, a piece
-- fitted to another its width, a sized game frame its size. Nothing is moved.
function P.Rooms()
	if not P.On() then return end
	local HUD = Shy.HUD
	local kept = Arranging()
	local def = kept and ARRANGED[kept.key]
	local l, b, r, t = P.Bars()
	if not (def and l) then return end
	-- (One laid by an older plan goes by its own homes, as it was laid.)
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
		-- (The meters are the preset's from here: ShyDock lets go of them before the plan reads where they are.)
		Shy:Fire("SHY_PAD_METERS")
		Lay(kept, def, l, b, r, t)
		-- (Arranged by your pick: the homes a gamepad layout is given the first time aren't given over it.)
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
			-- (Once more: a piece docked to one put back after it goes by where that one is now.)
			for _, box in ipairs(back) do HUD.Apply(box) end
		end
		-- (The width a piece had before a spot gave it one.)
		for id, width in pairs(kept and kept.fits or {}) do
			local box = HUD.Find(id)
			if box then HUD.Fit(box, width, true) end
		end
		if kept then
			core.db.pad.arranged[layout] = nil
			-- (The meters are ShyDock's to place again.)
			Shy:Fire("SHY_PAD_METERS")
		end
	end
	-- (Another arrangement altogether: a step from before it would put pieces back into one that is gone.)
	if HUD.Undo then HUD.Undo.Restart() end
	Shy.Settings.Refresh()
	Shy:Fire("SHY_PAD_HOMES")
	Shy:Fire("SHY_PAD_ARRANGED", key)
	return true
end

-- A gamepad is about: one is plugged in or in use now, or this profile has a gamepad screen from before. (The
-- Screen room says which screen it is showing only then.)
function P.Known()
	if P.On() or C_GamePad.IsEnabled() == true or P.Plugged() then return true end
	local pad = core.db.pad
	return type(pad) == "table" and ((type(pad.homed) == "table" and next(pad.homed) ~= nil)
		or (type(pad.arranged) == "table" and next(pad.arranged) ~= nil))
end

-- The Screen room in gamepad mode (Shy.HubPad): Yours and the arrangements as cards, each a small picture of the
-- screen with the gamepad's buttons and your frames where that one stands them, drawn from the same rules that
-- place them. A click puts one on at once. Under them what the one on does, then Edit Mode's button.
-- The cards are the core's gallery cards (UI.GalleryCard), under a caption as a gallery's rows have: the page reads
-- as the keys and mouse one does. The one on is lit and wears "In use".
--   GAP: between cards. UNDER: from the cards to the words, and on to the button. BUTTON: Edit Mode's, wide and high.
--   BARS: the bars' width, foot and height in a picture, while they aren't up to be measured.
--   LEAST: the least a piece is drawn, so the smallest is still seen. CAPTION: over the cards. USED: the badge.
--   KINDS: a piece's kind of block in a picture (the rest plain). INKS: a kind's color (the rest in the picture's ink).
local ROOM = { GAP = Shy.UI.GALLERY.GAP, UNDER = 14, BUTTON = { 180, 30 }, BARS = { 600, 110, 150 }, LEAST = 2,
	CAPTION = "Where your pieces sit", USED = "In use",
	YOURS = { title = "Yours", short = "As you had them",
		says = "Your pieces as you had them before you picked one of these. What you move in Edit Mode on Yours is kept here too." },
	EDIT = "Move any piece yourself, the gamepad's legend too. What you move here stays on your gamepad screen.",
	KINDS = { ["shyframes-player"] = "you", ["shyframes-pet"] = "you", ["shyframes-target"] = "target",
		["shyframes-targettarget"] = "target", ["shyframes-focus"] = "focus", ["shyframes-party"] = "group",
		meter = "meter", shythreat = "meter", ["shypanel.right"] = "meter" },
	INKS = { bars = Shy.Theme.Accent, you = Shy.UI.SCENE.health, target = Shy.UI.colors.bad, group = Shy.Theme.POWER[0] },
}
P.ROOM = ROOM

-- The bars as a picture draws them: where they are, else where the game's gamepad layout has them.
local function PictureBars()
	local l, b, r, t = P.Bars()
	if l then return l, b, r, t end
	local w, foot, h = ROOM.BARS[1], ROOM.BARS[2], ROOM.BARS[3]
	local across = UIParent:GetWidth() / 2
	return across - w / 2, foot, across + w / 2, foot + h
end

-- Returns where a preset plans every piece now, by id ({ x, y, w, h, off }, UIParent units). Nil: no such preset.
function P.Plan(key)
	local def = ARRANGED[key]
	if not def then return nil end
	local l, b, r, t = PictureBars()
	return (P.Homes(l, b, r, t, nil, HomesOf(def, l, b, r, t)))
end

-- Returns a card's spots by id ({ x, y, w, h }, UIParent units). A preset's by its plan. Yours as it is kept: a
-- piece a preset moved where it was before, the rest where it is now.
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
				-- (Switched off, or drawn already.)
			elseif saved == nil then
				local l, b, r, t
				if box then l, b, r, t = Seen(box, true) elseif home.reads then l, b, r, t = Seen(frame) end
				if l then out[home.id] = { x = l, y = b, w = r - l, h = t - b } end
			elseif type(saved) == "table" and saved.x then
				-- (A piece with no place of its own before has none to draw.)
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
	-- The picture: the screen in small, in the blocks every picture of a layout is told in.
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
	-- The pieces drawn: each a flat block in its kind's color.
	card.drawn = {}
	local function Piece(i)
		local p = card.drawn[i]
		if p then return p end
		p = { block = scene:CreateTexture(nil, "ARTWORK") }
		card.drawn[i] = p
		return p
	end
	function card:Size(wide)
		local tall = math.floor((wide - 2 * G.EDGE) * G.SHAPE + 0.5)
		self.wide, self.tall = wide - 2 * G.EDGE, tall
		UI.GalleryCardSize(self, wide, tall)
	end
	-- The screen in small, whole and in the picture's middle: the gamepad's buttons in the accent, then each piece
	-- where this card stands it.
	function card:Draw()
		local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
		local k = math.min(self.wide / sw, self.tall / sh)
		local ox, oy = (self.wide - sw * k) / 2, (self.tall - sh * k) / 2
		local n = 0
		local function Put(x, y, w, h, kind)
			n = n + 1
			local p = Piece(n)
			p.block:ClearAllPoints()
			p.block:SetPoint("BOTTOMLEFT", scene, "BOTTOMLEFT", math.floor(ox + x * k + 0.5), math.floor(oy + y * k + 0.5))
			p.block:SetSize(math.max(ROOM.LEAST, math.floor(w * k + 0.5)), math.max(ROOM.LEAST, math.floor(h * k + 0.5)))
			UI.Paint(p.block, ROOM.INKS[kind] or G.PICTURE.ink, G.PICTURE.strong[kind])
			p.block:Show()
		end
		local l, b, r, t = PictureBars()
		Put(l, b, r - l, t - b, "bars")
		-- (The gamepad's legend where it hangs, faint: what a piece in that corner stands under.)
		local F = Shy.HUD.Frames
		local legend = F and F.LegendUp and F.LegendUp() and Shy.HUD.Find(F.LEGEND.id)
		if legend then
			local ll, lb, lr, lt = Shy.UI.ScreenRect(legend, true)
			if ll then Put(ll, lb, lr - ll, lt - lb, "window") end
		end
		-- A switched-off piece isn't drawn: its place stays empty. A column piece is drawn at the size it has.
		local def = ARRANGED[self.key]
		for id, spot in pairs(Spots(self.key)) do
			local home = def and def.homes.by[id]
			if not spot.off and not (home and home.drawn and not home.drawn()) then
				local tall = spot.shows or spot.h
				Put(spot.x, spot.y + spot.h - tall, spot.w, tall, ROOM.KINDS[id] or "window")
			end
		end
		for i = n + 1, #self.drawn do self.drawn[i].block:Hide() end
	end
	-- on: this one is on the screen. Lit, and badged as the layout in use is with keys and mouse.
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

-- Nothing of ours to arrange (no unit frames of the family's): the room says so in its own two lines.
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
	-- (The cards under a caption and its hairline, as a gallery's row is.)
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
	-- (Put on from anywhere, the Settings row too, or a piece given a home: the cards follow while they show.)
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

-- The mode turns: every piece put away or back at once, and the family told. In the gamepad's layout, its homes.
local owed
local Switched   -- defined below
local events = CreateFrame("Frame")
events:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("CVAR_UPDATE")
events:SetScript("OnEvent", function(_, event, name)
	if event == "CVAR_UPDATE" then
		-- (The game's damage meter switched on or off: its preset places it, or leaves its place blank.)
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
			-- (No switch compare at login: a piece not made yet would read as switched off.)
			P.Home()
			P.Relaid()
			P.Rooms()
		end
	end)
end)
-- Edit Mode closed: the legend may have moved, or a piece was switched there.
Shy:On("SHY_HUD_LAYOUT", function(on)
	if on or not P.On() then return end
	if InCombatLockdown() then owed = "switch" else P.Relaid(true) end
end)
-- A piece switched on or off by the player: the preset in use gives it its place (after combat, in combat).
local switched = false
function Switched()
	if switched or not P.On() or not Arranging() then return end
	switched = true
	C_Timer.After(P.HOME.soon, function()
		switched = false
		-- (In Edit Mode it waits: closing Edit Mode lays it again.)
		if Shy.HUD.IsUnlocked() then return end
		if InCombatLockdown() then owed = "switch" else P.Relaid(true) end
	end)
end
Shy:On("SHY_SWITCH", Switched)
Shy:On("SHY_SETTING", Switched)
Shy.Entered(events)

-- The switch: the gamepad's screen offered while one is plugged in, keys and mouse while none is in gamepad mode.
local SWITCH = {
	-- gone: seconds after the game says one went before its list is read (it still names it for about a second).
	gone = 2,
	TO = {
		pad = { title = "Gamepad connected", yes = "Switch", keep = "Not now", label = "Switch to the gamepad screen",
			says = "Your gamepad is connected. Switch to the gamepad screen?" },
		keys = { title = "Gamepad unplugged", yes = "Switch back", keep = "Stay", label = "Switch back to keys and mouse",
			says = "Your gamepad is unplugged. Switch back to keys and mouse?" },
	},
}
P.SWITCH = SWITCH
local along, alongOrder, declined = {}, {}, {}

function P.Along(key, spec)
	if not along[key] then alongOrder[#alongOrder + 1] = key end
	along[key] = spec
	if Shy.Changes then Shy.Changes.Check() end
end

-- What an addon says for a switch to the gamepad now, or nil.
local function Said(key)
	local ok, words = pcall(along[key].says)
	if ok and type(words) == "string" and words ~= "" then return words end
	if not ok then geterrorhandler()(words) end
end

-- A gamepad plugged in: a device the game lists with a name (its combined device has none).
function P.Plugged()
	for _, id in ipairs(C_GamePad.GetAllDeviceIDs() or {}) do
		local raw = C_GamePad.GetDeviceRawState(id)
		if raw and type(raw.name) == "string" and raw.name ~= "" then return true end
	end
	return false
end

-- The way a switch goes now: "pad", "keys", or nil (the screen fits what's plugged in, the setting is off, or you
-- said not now).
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

-- The game's own Gamepad UI setting, as its options set it. The game reloads the UI to change over. Going to the
-- gamepad, what the addons bring along is taken first: each line, and each choice in `chosen` ("along." .. key).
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

-- The card's rows: the switch, what comes along under it, and each choice an addon brings, off each time.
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

-- (The game switches screens only on a click of yours: with keys and mouse on, the pad's A isn't one.)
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
		-- (The game still lists the pad as it says it went: read again once it's gone from the list.)
		C_Timer.After(SWITCH.gone, Shy.Changes.Check)
	end
end)
