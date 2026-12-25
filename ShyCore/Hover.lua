-- Shy.Hover: the tooltip all our addons use. The game's content stays in GameTooltip.
--
--   Shy.Hover.Show(owner, content, opts)   returns its frame, or nil if it isn't shown
--   Shy.Hover.Hide(owner, now)     closes it after a moment, or stays while the mouse is on it. `now` skips both
--   Shy.Hover.Close(frame)         closes it at once. Without a frame, the current one
--   Shy.Hover.Owner()              the current owner, or nil
--   Shy.Hover.Frame(n)             the current hover's frame, or the n-th Beside one. nil if it isn't shown
--   Shy.Hover.Away()               true after it closed because the mouse left the game's window, until it moves again
--   Shy.Hover.Keep(owner)          keeps the hover of the frame `owner` up until you click elsewhere. Needs opts.pin
--   Shy.Hover.Kept()               the kept hover or nil. kept.key is its opts.key
--   Shy.Hover.Refill(frame, content)   new content for a kept hover. nil closes it
--   Shy.Hover.Each(fn)             fn(frame) for every hover frame, shown or not
--   Shy.Hover.Restack()            for UI.Menu, when a menu opens or closes
--   Shy.Hover.Beside(n, content, opts)   a second or third hover next to the current one (n = 1 or 2), for comparisons.
--                                  opts.width, opts.count (how many there will be), opts.of = a Stay frame to use
--                                  instead of the current hover. nil content closes it
--   Shy.Hover.Stay(id, content, opts)    stays up at opts.at until you call it with nil content. opts.onClose adds a
--                                  close button, which only calls it. Other hovers move out of its way
--   Shy.Hover.Staying(id)          that frame, or nil if it isn't shown
--   Shy.Hover.Tip(owner, title, text, opts)     a title and a sentence. opts: color, note, sections, side, at, gap, width
--   Shy.Hover.Attach(frame, title, text, opts)  shows that when the mouse is on `frame`. title and text can be functions
--   (Addons call these as Shy.UI.Tip, Shy.UI.TipHide and Shy.UI.Help.)
--   Shy.Hover.Glyph(texture, name)   sets a texture to one of Hover.GLYPHS
--   Shy.Hover.GlyphText(name, color, size)   the same as inline text
--   Shy.Hover.OnCursor(fn, active), Shy.Hover.Cursor()   the cursor's position and movement, see below
--
--   content = {
--     title = "Webwood Spider",
--     strip = "Guide step",  note = "1-8 TELDRASSIL",     -- dim text right of the title. Without a title, strip is the
--                                                         -- title, in `color`
--     sub = "Step 12 of 56",  subHot = true,              -- the line under the title. subHot colors it in the accent
--     seat = { key =, set = function(frame) end },        -- an icon you draw, see "Seats"
--     dial = { yards = number | function, turn = function() return radians end, arrow = file,
--              says = function() return "38 yd" end },    -- an arrow at the right that points to something, and its
--                                   -- distance. turn: how far to rotate an up arrow, counterclockwise. nil hides it
--     text = "A sentence or two.",
--     textColor = { r, g, b },
--     sections = { {
--       title = "To do",
--       rows = { { glyph = "kill", text = "Kill Webwood Spiders", right = "0/10", count = { 0, 10 } }, ... },
--       story = "Long text",        -- instead of rows. Scrolls when it's taller than `most` (default CARD.story). `at`,
--                                   -- 0 to 1, starts it scrolled that far down
--       words = "Webwood Spider", more = "Teldrassil, to the north",   -- text under the rows. `more` is dim
--       bar = { have = 0.9, gain = 0.07 },
--     }, ... },
--     titleColor = { r, g, b },
--     light = { r, g, b }, pulse = 2,  -- color of the light in the top edge, and seconds per pulse
--     edge = { r, g, b },              -- border color, like an item's quality
--     wash = { r, g, b, 0.15 },        -- a color over the background
--     extras = { "words", { text =, color = }, ... },   -- dim lines at the bottom
--     card = true, plate = { },        -- content in the form it's drawn in: see "The card" and "The plate"
--   }
--   A row can start with a glyph (from Hover.GLYPHS, or "check"), an icon (a texture) or a seat. Also:
--     color, rightColor, tint (the glyph's color), indent = 1, count = { have, need } (what `right` shows)
--     lit = true       highlighted, for the current one
--     done = true      dim with a check mark
--     quiet = true     dim
--     wrap = false     one line, cut off
--     name = true      one line. A name that's too long is shortened to initials and its last word
--     caption = true   only text, in small dim capitals. Breaks into lines at its dots
--   A bar can be:
--     { have =, gain =, more =, color =, moreColor = }        have, then gain in gold, then more. Each is 0 to 1
--     { live = function() return 0 to 1 end, color = }        called every frame. The value can be secret
--
--   opts = {
--     side = "LEFT" | "RIGHT" | "TOP" | "BOTTOM"   default: where there's room
--            | "CURSOR"                            follows the cursor
--     dock = frame       opens from that frame's edge, level with the owner, so it covers nothing in the frame
--     outside = frame    next to that frame, never over it, like the minimap for a pin on it
--     at = { point, frame, relativePoint, x, y }   an exact position
--     gap = 5, width = 262 (the most it can be), scale = 1
--     keep = true        a click keeps it up, if Hover.pinning is on
--     keep = false       ignores the mouse
--     pin = true         can be kept even with pinning off: call Hover.Keep when its owner is clicked. Clicking the
--                        hover, clicking elsewhere or hiding the owner closes it
--     key = anything     a kept hover with this key isn't shown a second time
--     onKeep = function(frame, kept) end
--   }
--
--   Hovers built like a GameTooltip:
--     local lines = Shy.Hover.Lines()
--     lines:AddLine(text, r, g, b)      the first line is the title. A line with one space starts a section, and
--                                       Shy.Hover.Heading(text) after it gives that a heading
--     lines:AddDoubleLine(left, right, r, g, b, r2, g2, b2)
--                                       three leading spaces indent it. A count ("Wolf Meat: 3/8") moves to the right
--     Shy.Hover.ShowLines(owner, lines, opts)   opts.strip, note, color, side, gap, dock, width
--     Shy.Hover.FromLines(lines, opts)          returns the content instead of showing it
--
--   Seats: set(frame) gets a square frame to draw in, one per seat.key and size. It's called every time the hover is
--   filled, so keep what you create on the frame and reuse it.

local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors

local Hover = {}
Shy.Hover = Hover

-- Whether a click keeps a hover up when it asks for that (opts.keep = true). Off for now.
Hover.pinning = false

-- The icons in the HoverGlyphs texture, in order, eight across.
Hover.GLYPHS = { "kill", "loot", "talk", "go", "book", "bag", "up", "use", "fly", "home", "left", "right", "coin", "star", "clock", "note",
	-- Places and services.
	"inn", "repair", "mail", "bank", "auction", "stable", "profession", "trainers", "food", "reagents", "poisons", "ammo",
	"trade", "spirit", "stone", "object", "zone", "dungeon", "gold", "key", "letter",
	-- Info bar plugins.
	"pin", "gauge", "signal", "sound", "power", "hourglass", "muted" }
local CELL = {}
for index, name in ipairs(Hover.GLYPHS) do CELL[name] = index - 1 end
local ACROSS = 8
local DOWN = math.ceil(#Hover.GLYPHS / ACROSS)

local MEDIA = Shy.MEDIA
local WIDTH, TIP_WIDTH = 262, 224   -- the most a hover may be wide, with a title and without
local WAY = 18               -- size of a card's direction arrow, the same as on ShyQuest's card
local WAY_WIDEST = "88.8K YD" -- a card saves this much room for its distance, so nothing moves as it changes
local PICTURE = 224          -- width of a card with a picture
local BAR = 9                -- bar height with its rim
local FOOT_IN = 10           -- left inset of the text in the foot
local LIGHT = 12             -- height of the light in the top edge
local GAP = 5                -- default distance from the owner when not docked
local FADE = UI.MOTION.quick  -- fade-in seconds
local GRACE = 0.08           -- seconds a hover stays after the mouse leaves, so it can reach the hover or the next row
local WHITE = { 1, 1, 1 }
-- Tables and strings used again and again, so showing a hover makes no garbage.
local SCRATCH = {
	empty = {},
	coords = { 0, 1, 0, 1 },
	one = { { text = "" } },
	textKey = {},
	rulerKey = {},
	seatKey = {},
	caps = {},
	capsN = 0,
	inline = {},
	inlineN = 0,
	inlineParts = {},
	flatKey = { BACKGROUND = "flatBACKGROUND", BORDER = "flatBORDER", ARTWORK = "flatARTWORK", OVERLAY = "flatOVERLAY" },
}

function SCRATCH.SeatKey(key, size)
	local byKey = SCRATCH.seatKey[key]
	if not byKey then
		byKey = {}
		SCRATCH.seatKey[key] = byKey
	end
	local s = byKey[size]
	if not s then
		s = key .. ":" .. size
		byKey[size] = s
	end
	return s
end

-- Call before laying out a holder, and EndPools after. EndPools hides what the new layout didn't use.
function SCRATCH.BeginPools(holder)
	for _, pool in pairs(holder.pools) do
		pool.was, pool.n = pool.n, 0
	end
end

function SCRATCH.EndPools(holder)
	for _, pool in pairs(holder.pools) do
		local was = pool.was or 0
		for i = pool.n + 1, was do pool[i]:Hide() end
		pool.was = pool.n
	end
end

-- 48 pixels a cell. The smaller sizes in the file are drawn separately, not scaled down.
local GLYPHS, GLYPH_CELL = MEDIA .. "HoverGlyphs", 48

function Hover.Glyph(texture, name)
	if name == "check" then
		UI.Mipped(texture, MEDIA .. "GlyphCheck")
		texture:SetTexCoord(0, 1, 0, 1)
		return
	end
	local cell = CELL[name] or CELL.note
	local col, row = cell % ACROSS, math.floor(cell / ACROSS)
	UI.Mipped(texture, GLYPHS)
	texture:SetTexCoord(col / ACROSS, (col + 1) / ACROSS, row / DOWN, (row + 1) / DOWN)
end

-- Returns a glyph as inline text (|T...|t) in a color. At the start of a hover's line it becomes the row's icon.
function Hover.GlyphText(name, color, size)
	local cell = CELL[name] or CELL.note
	local col, row = cell % ACROSS, math.floor(cell / ACROSS)
	size = size or 12
	local px = GLYPH_CELL
	return ("|T%s:%d:%d:0:0:%d:%d:%d:%d:%d:%d:%d:%d:%d|t"):format(GLYPHS,
		size, size, px * ACROSS, px * DOWN, col * px, (col + 1) * px, row * px, (row + 1) * px,
		math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5))
end

-- Moves a count out of a row's text ("Tough Wolf Meat: 3/8", "3/8 Tough Wolf Meat") to its right side, and sets
-- row.count. Text that was at the right, like a drop chance, moves behind the name. Changes and returns `row`.
function Hover.Tally(row)
	local text, right = row.text or "", row.right
	local name, have, need
	if right and right ~= "" then have, need = right:match("^(%d+)/(%d+)$") end
	local moved = not have
	if moved then
		name, have, need = text:match("^(.-)%s*:%s*(%d+)/(%d+)$")
		if not name then have, need, name = text:match("^(%d+)/(%d+)%s+(.+)$") end
	end
	have, need = tonumber(have), tonumber(need)
	if not need or need <= 0 or name == "" then return row end
	if moved then
		if right and right ~= "" then name = name .. "  " .. UI.Wrap(row.rightColor or C.dim, right) end
		row.text, row.rightColor = name, nil
	end
	row.right, row.count = have .. "/" .. need, { have, need }
	return row
end

-- Upper-cases a to z only, since string.upper breaks UTF-8 names. Text with escape codes (|c, |T) is left alone.
local function Caps(text)
	local cached = SCRATCH.caps[text]
	if cached ~= nil then return cached end
	local out = text:find("|", 1, true) and text or (text:gsub("[a-z]+", string.upper))
	if SCRATCH.capsN >= 256 then
		wipe(SCRATCH.caps)
		SCRATCH.capsN = 0
	end
	SCRATCH.caps[text] = out
	SCRATCH.capsN = SCRATCH.capsN + 1
	return out
end

-- The current hover, the kept one, and a spare frame for reuse.
local wing, kept, spare
local owner, generation = nil, 0   -- generation goes up with each hover shown or closed
local beside = {}            -- Hover.Beside frames
local built = {}             -- every hover frame made, for Hover.Each

---------------------------------------------------------------------------
-- When the mouse leaves the game's window
---------------------------------------------------------------------------
-- The game fires no OnLeave for that and keeps reporting the last cursor position, so the hover would stay up. We
-- tell it from a mouse resting near the screen's edge by its last step: if a couple more like it would have left the
-- screen, the mouse is gone. The hover then closes after OUT_REST seconds. If the mouse comes back to the same
-- frame, the game fires no OnEnter either, so mouse.Back shows it again.
local OUT_REST = 0.5         -- seconds
local OUT_REACH = 2          -- how many more steps like the last. A mouse may be speeding up as it leaves
local OUT_RIM = 2            -- this close to the screen's edge counts as off it, in pixels
local mouse = { at = 0, stepX = 0, stepY = 0 }   -- x, y, the last step, and when it last moved
local away                   -- set while the mouse is gone: what mouse.Back needs to show the hover again

-- The cursor has no event, so this one frame checks it every frame for all addons.
--   Shy.Hover.OnCursor(fn[, active])   calls fn() on frames where the cursor moved, while active() is true (if given)
--   Shy.Hover.Cursor()                 x, y in screen pixels
-- Callbacks are grouped by addon so each addon's cost is timed as one.
local movers, moversBy = {}, {}
function Hover.OnCursor(fn, active)
	local addon = Shy.AddonOf(2)
	local group = moversBy[addon]
	if not group then
		local label = "hover: the cursor moved, for " .. addon
		Shy.Clock(label, addon)
		local fns, hit = {}, {}
		group = {
			fns = fns,
			checks = {},
			hit = hit,
			n = 0,
			run = Shy.Clocked(label, function()
				for i = 1, group.n do
					if hit[i] then fns[i]() end
				end
			end),
		}
		moversBy[addon] = group
		movers[#movers + 1] = group
	end
	group.n = group.n + 1
	group.fns[group.n] = fn
	group.checks[group.n] = active or false
	group.hit[group.n] = false
end
-- Runs once a frame, by OnUpdate or by the first Hover.Cursor() call before it. GetTime() is the same all frame.
mouse.Look = Shy.Clocked("hover: the cursor", function(now)
	mouse.seen = now
	local x, y = GetCursorPosition()
	if x == mouse.x and y == mouse.y then return end
	if mouse.x then mouse.stepX, mouse.stepY = x - mouse.x, y - mouse.y end
	mouse.x, mouse.y, mouse.at, mouse.moved = x, y, now, true
end)
function Hover.Cursor()
	local now = GetTime()
	if mouse.seen ~= now then
		mouse.Look(now)
		mouse.asked = true
	end
	return mouse.x, mouse.y
end
-- Shows the closed hover again if the mouse is still on its owner and nothing was shown since. Pool.Same checks that
-- the content table hasn't been reused for something else.
mouse.Back = Shy.Clocked("hover: up again as the mouse moves", function(back)
	if back.at == generation and Shy.Pool.Same(back.content, back.turn) and back.by:IsVisible() and back.by:IsMouseOver() then
		Hover.Show(back.by, back.content, back.opts)
	end
end)
local cursor = CreateFrame("Frame")
cursor:SetScript("OnUpdate", function()
	local now = GetTime()
	if not (mouse.asked and mouse.seen == now) then mouse.Look(now) end
	mouse.asked = false
	if not mouse.moved then return end
	mouse.moved = false
	for i = 1, #movers do
		local group = movers[i]
		local any, checks, hit = false, group.checks, group.hit
		for j = 1, group.n do
			local check = checks[j]
			local on = not check or (check() and true or false)
			hit[j] = on
			if on then any = true end
		end
		if any then group.run() end
	end
	local back = away
	away = nil
	if back then mouse.Back(back) end
end)

-- Whether the mouse seems to have left the window.
local function Left()
	if not mouse.x or GetTime() - mouse.at < OUT_REST then return false end
	local scale = UIParent:GetEffectiveScale()
	local wide, tall = (UIParent:GetWidth() or 0) * scale, (UIParent:GetHeight() or 0) * scale
	if wide <= 0 then return false end
	local x, y = mouse.x + OUT_REACH * mouse.stepX, mouse.y + OUT_REACH * mouse.stepY
	return x <= OUT_RIM or y <= OUT_RIM or x >= wide - OUT_RIM or y >= tall - OUT_RIM
end

-- Closes hover f if the mouse has left the window. Returns true if it did.
local function Gone(f)
	if not Left() then return false end
	local by, content, opts = f.owner, f.content, f.opts
	Hover.Close(f)
	away = { by = by, content = content, turn = Shy.Pool.Turn(content), opts = opts, at = generation }
	return true
end

-- True after a hover closed because the mouse left the window, until the mouse moves again.
function Hover.Away()
	return away ~= nil
end

---------------------------------------------------------------------------
-- Pieces
---------------------------------------------------------------------------

-- Shows a holder's seat (see the header), with one frame per seat key and size. nil hides them all.
local function Seat(holder, seat, size, point, to, toPoint, x, y)
	for _, frame in pairs(holder.seats) do frame:Hide() end
	if not seat then return nil end
	local key = SCRATCH.SeatKey(seat.key, size)
	local frame = holder.seats[key]
	if not frame then
		frame = CreateFrame("Frame", nil, holder)
		holder.seats[key] = frame
	end
	frame:SetSize(size, size)
	frame:ClearAllPoints()
	frame:SetPoint(point, to, toPoint, x, y)
	frame:Show()
	seat.set(frame)
	return frame
end

-- An inline icon at the start of a line of text is drawn as the row's icon instead (Hover.Lead).
--   Shy.Hover.Mark(prefix, seat)   lines starting with `prefix` get `seat` instead of the inline icon
local leads = {}

function Hover.Mark(prefix, seat)
	leads[prefix] = seat
end

-- Marks a line of text as a section heading, for tooltips drawn as a card and for Hover.Lines.
--   tip:AddLine(Shy.Hover.Heading("You also have"), r, g, b)   returns the text unchanged
--   Shy.Hover.Headed(text)                                     whether it was marked
local headings = {}

function Hover.Heading(text)
	headings[text] = true
	return text
end

function Hover.Headed(text)
	return headings[text] == true
end

-- Returns a seat that draws an inline icon. `lead` is its size when it asked for more than the usual 12, up to 16.
local function Inline(code, size, set)
	size = tonumber(size) or 0
	return { key = "hover-inline", sig = code, lead = size > 12 and math.min(size, 16) or nil, set = function(seat)
		if not seat.picture then
			seat.picture = seat:CreateTexture(nil, "ARTWORK")
			seat.picture:SetAllPoints()
		end
		set(seat.picture)
	end }
end

-- Returns the seat for a line that starts with an inline icon, and the rest of the line. nil without one.
function Hover.Lead(text)
	for prefix, seat in pairs(leads) do
		if text:sub(1, #prefix) == prefix then return seat, text:sub(#prefix + 1) end
	end
	local c1, c2 = text:byte(1, 2)
	if c1 ~= 124 or (c2 ~= 84 and c2 ~= 65) then return nil end   -- "|T" or "|A"
	local atlas = c2 == 65
	local code, rest = text:match(atlas and "^(|A.-|a) ?(.+)$" or "^(|T.-|t) ?(.+)$")
	if not code then return nil end
	local cached = SCRATCH.inline[code]
	if cached then return cached, rest end
	local f = SCRATCH.inlineParts
	local fn, pos, stop = 0, 3, #code - 2
	while pos <= stop + 1 do
		local sep = code:find(":", pos, true)
		fn = fn + 1
		if sep and sep <= stop then
			f[fn] = code:sub(pos, sep - 1)
			pos = sep + 1
		else
			f[fn] = pos <= stop and code:sub(pos, stop) or ""
			break
		end
	end
	for i = fn + 1, #f do f[i] = nil end
	local made
	if atlas then
		-- "|A:atlas:height:width|a"
		local atlasName = f[2]
		made = Inline(code, f[3], function(picture)
			picture:SetAtlas(atlasName)
			picture:SetVertexColor(1, 1, 1)
		end)
	else
		-- "|Tfile:height:width:x:y:sheetWidth:sheetHeight:left:right:top:bottom:r:g:b|t"
		local tex = tonumber(f[1]) or f[1]
		local sw, sh = tonumber(f[6]), tonumber(f[7])
		local l, r, t, b = tonumber(f[8]), tonumber(f[9]), tonumber(f[10]), tonumber(f[11])
		local cr, cg, cb = tonumber(f[12]), tonumber(f[13]), tonumber(f[14])
		local hasCoord = sw and sh and l and r and t and b
		local u0, u1, v0, v1
		if hasCoord then u0, u1, v0, v1 = l / sw, r / sw, t / sh, b / sh end
		local hasRGB = cr and cg and cb
		local rr, rg, rb = hasRGB and cr / 255 or 1, hasRGB and cg / 255 or 1, hasRGB and cb / 255 or 1
		made = Inline(code, f[2], function(picture)
			picture:SetTexture(tex)
			if hasCoord then picture:SetTexCoord(u0, u1, v0, v1) else picture:SetTexCoord(0, 1, 0, 1) end
			picture:SetVertexColor(rr, rg, rb)
		end)
	end
	if SCRATCH.inlineN >= 128 then
		wipe(SCRATCH.inline)
		SCRATCH.inlineN = 0
	end
	SCRATCH.inline[code] = made
	SCRATCH.inlineN = SCRATCH.inlineN + 1
	return made, rest
end

-- Content can be in any alphabet, so use font families (UI.TextFont), never a single font file.
local function Words(parent, size, color, named)
	return UI.Words(parent, named and UI.TitleFont(size) or UI.TextFont(size), color)
end

local function Sliced(owner, layer, sublevel, file, side, top, foot)
	local t = owner:CreateTexture(nil, layer, nil, sublevel)
	t:SetTexture(MEDIA .. file)
	t:SetTextureSliceMargins(side, top or side, side, foot or side)
	return t
end

local function NewBar(parent)
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetHeight(BAR)
	bar.bg = bar:CreateTexture(nil, "BACKGROUND")
	bar.bg:SetAllPoints()
	UI.Paint(bar.bg, C.bg)
	bar.have = bar:CreateTexture(nil, "ARTWORK")
	Shy.Skin.Hatch(bar.have)
	bar.have:SetPoint("TOPLEFT", 2, -2)
	bar.have:SetPoint("BOTTOMLEFT", 2, 2)
	bar.gain = bar:CreateTexture(nil, "ARTWORK")
	Shy.Skin.Hatch(bar.gain)
	bar.gain:SetPoint("TOPLEFT", bar.have, "TOPRIGHT")
	bar.gain:SetPoint("BOTTOMLEFT", bar.have, "BOTTOMRIGHT")
	bar.more = bar:CreateTexture(nil, "ARTWORK")
	Shy.Skin.Hatch(bar.more)
	bar.more:SetPoint("TOPLEFT", bar.gain, "TOPRIGHT")
	bar.more:SetPoint("BOTTOMLEFT", bar.gain, "BOTTOMRIGHT")
	bar.more:Hide()
	UI.Tint(bar.have, C.fill)
	UI.Tint(bar.gain, C.alert)
	bar.rim = Sliced(bar, "OVERLAY", 0, "HoverRim", 4)
	bar.rim:SetAllPoints()
	return bar
end

local LiveFeed = Shy.Clocked("hover: a live bar", function(self) self.status:SetValue(self.live()) end)

-- Sets up bar.live, a function called every frame. Its value can be secret (unit health), so it goes straight to a
-- StatusBar.
local function Live(bar, live, color)
	if not bar.status then
		local status = CreateFrame("StatusBar", nil, bar)
		status:SetPoint("TOPLEFT", 2, -2)
		status:SetPoint("BOTTOMRIGHT", -2, 2)
		Shy.Skin.HatchBar(status)
		status:SetMinMaxValues(0, 1)
		bar.status = status
	end
	bar.live = live
	bar.status:SetShown(live ~= nil)
	bar.have:SetShown(live == nil)
	bar:SetScript("OnUpdate", live and LiveFeed or nil)
	if not live then return end
	bar.gain:Hide()
	bar.more:Hide()
	UI.Tint(bar.status:GetStatusBarTexture(), color or C.fill)
	bar.status:SetValue(live())
end

---------------------------------------------------------------------------
-- The hover frame
---------------------------------------------------------------------------

local Keep                   -- defined below
local AtCursor               -- defined below

-- Dragging a hover keeps it up.
UI.Pull.On(function(f)
	if not (f.shyHoverFrame and f.pressed and not f.dragging) then return end
	f.dragging = true
	if not f.kept then Keep(f) end
	f.placed, f.under = true, false
	f:StartMoving()
end)

-- Sets the height: content (f.tall) plus foot (f.footTall, 0 without one).
local function Stand(f)
	local foot = f.footTall or 0
	f.foot:SetShown(foot > 0)
	f.foot:SetHeight(math.max(1, foot))
	f:SetHeight((f.tall or 1) + foot)
end

local PLATE   -- sizes for a unit's plate and the housing, set below

-- Adds the housing (background and border) in the current look, using the look's smaller border (`mini`). It reaches
-- PLATE.house past the frame on every side, to keep the border clear of the text. A card's tab gets one too.
local function Housed(f)
	local grow = { -PLATE.house, -PLATE.house, -PLATE.house, -PLATE.house }
	UI.Panel(f, { hud = true, mini = true, tip = true, brackets = false, line = false, fill = C.tip,
		looks = { to = f, inset = grow, fill = grow } })
	-- `tip` makes the look's background more solid, so paint the fill again.
	if f.shyLook then
		f.shyLook.tip = true
		UI.SetFill(f, C.tip)
	end
	f.shyEdge:SetTexture(MEDIA .. "HoverEdge")
	f.shyEdge:SetTextureSliceMargins(8, 8, 8, 8)
	f.shyEdge:ClearAllPoints()
	f.shyEdge:SetPoint("TOPLEFT", -PLATE.house, PLATE.house)
	f.shyEdge:SetPoint("BOTTOMRIGHT", PLATE.house, -PLATE.house)
end

local function HoverMouseDown(self, button)
	if button ~= "LeftButton" or not self.pins then return end
	self.pressed, self.dragging = true, false
	UI.Pull.Down(self)
end

local function HoverMouseUp(self, button)
	if button ~= "LeftButton" then return end
	local dragged = self.dragging
	self.pressed, self.dragging = false, false
	if not dragged then
		Keep(self)
		return
	end
	self:StopMovingOrSizing()
	-- Anchored by its top left corner, so it grows downward.
	local left, top = self:GetLeft(), self:GetTop()
	if left and top then
		self:ClearAllPoints()
		self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
	end
end

local HoverUpdate = Shy.Clocked("hover: a hover up (with a card's way)", function(self, elapsed)
	if self.rising then
		self.rising = self.rising + elapsed
		self:SetAlpha(math.min(1, self.rising / FADE))
		if self.rising >= FADE then self.rising = false end
	end
	-- An owner hidden under the mouse fires no OnLeave, so check it here. A hover kept with opts.pin closes with its
	-- owner too.
	if (not self.kept or (self.opts and self.opts.pin)) and self.owner and not self.owner:IsVisible() then
		Hover.Close(self)
		return
	end
	if self == wing and not self.kept and self.owner and Gone(self) then return end
	if self.side == "CURSOR" and not (self.kept or self.placed) then AtCursor(self) end
	local beat = self.content and self.content.pulse
	if beat then self.light:SetAlpha(0.6 + 0.4 * math.cos(GetTime() % beat / beat * 2 * math.pi)) end
	-- The mouse went from the owner to the hover. Close once it leaves both.
	if self.lingering and not self.kept then
		local held = self:IsMouseOver() or (self.owner and self.owner:IsVisible() and self.owner:IsMouseOver())
		self.away = held and 0 or (self.away or 0) + elapsed
		if self.away > GRACE then
			Hover.Close(self)
			return
		end
	end
	-- A card's direction arrow turns every frame. Its distance updates five times a second.
	local way = self.said and self.said.title and self.said.way
	if way and self.card then
		local turn = way.turn and way.turn()
		self.card.way:SetShown(turn ~= nil and way.arrow ~= nil)
		if turn then self.card.way:SetRotation(turn) end
		self.wayClock = (self.wayClock or 0) + elapsed
		if way.says and self.wayClock >= 0.2 then
			self.wayClock = 0
			self.card.word:SetText(Caps(way.says() or ""))
			self.card.word:Show()
		end
	end
	-- A live sample is redrawn a few times a second.
	local card = self.card
	local sample = card and card.sampleWith
	if sample and sample.live then
		card.sampleClock = card.sampleClock + elapsed
		if card.sampleClock >= card.sampleEvery then
			card.sampleClock = 0
			sample.set(card.sampled)
		end
	end
end)

local function Build()
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetFrameStrata("TOOLTIP")
	f:SetClampedToScreen(true)
	f:Hide()
	f.seats = {}
	built[#built + 1] = f

	Housed(f)
	-- content.wash. Drawn over the layer that tones down the look's art (UI.LookArt.CALM), or it would look dull.
	f.wash = f:CreateTexture(nil, "BACKGROUND", nil, UI.LookArt.CALM + 1)
	f.wash:SetPoint("TOPLEFT", 2, -2)
	f.wash:SetPoint("BOTTOMRIGHT", -2, 2)
	f.wash:Hide()
	f.light = f:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.Mipped(f.light, MEDIA .. "HoverLight")
	f.light:SetPoint("TOPLEFT", 4, 0)
	f.light:SetPoint("TOPRIGHT", -4, 0)
	f.light:SetHeight(LIGHT)

	-- The foot, a band at the bottom for the extra lines. Foot() moves it inside the look's border.
	local foot = CreateFrame("Frame", nil, f)
	foot:SetPoint("BOTTOMLEFT", 2, 2)
	foot:SetPoint("BOTTOMRIGHT", -2, 2)
	foot:SetClipsChildren(true)
	foot:Hide()
	local all = CreateFrame("Frame", nil, foot)
	all:SetPoint("BOTTOMLEFT")
	all:SetPoint("BOTTOMRIGHT")
	foot.all = all
	UI.FootBand(all)
	foot.floor, foot.groove, foot.lip = all.floor, all.groove, all.lip
	foot.lines = {}              -- for content.extras, made as needed
	f.foot = foot

	-- A click keeps the hover up, or closes a kept one. A drag keeps it where it's dropped (f.placed).
	f:EnableMouse(true)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f.shyHoverFrame = true
	f:SetScript("OnMouseDown", HoverMouseDown)
	f:SetScript("OnMouseUp", HoverMouseUp)
	f:SetScript("OnUpdate", HoverUpdate)
	return f
end

local Card                  -- defined below (content.card)
local PlateOff               -- defined below (content.plate)

-- Goes up when the theme changes, so cached sizes and layouts are redone.
local laidStamp = 0
for _, word in ipairs({ "SHY_THEME", "SHY_FONT", "SHY_SLOT_STYLE", "SHY_BAR", "SHY_HEALTH" }) do
	Shy:On(word, function() laidStamp = laidStamp + 1 end)
end

-- Lays out the foot: content.extras, each a string or { text =, color = }. Stand sets its height.
local function Foot(f, content, width)
	local foot = f.foot
	local extras = content.extras or SCRATCH.empty
	local look = f.shyLook or Theme.Look()
	if #extras == 0 and f.footTall == 0 and f.footStamp == laidStamp and f.footLook == look then return end
	-- Keep the foot inside the look's border (LookInside), which reaches PLATE.house past the hover.
	local l, _, r, b = UI.LookInside(look)
	local x, xr, y = math.max(2, l - PLATE.house), math.max(2, r - PLATE.house), math.max(2, b - PLATE.house)
	if f.footX ~= x or f.footXR ~= xr or f.footY ~= y then
		f.footX, f.footXR, f.footY = x, xr, y
		foot:ClearAllPoints()
		foot:SetPoint("BOTTOMLEFT", x, y)
		foot:SetPoint("BOTTOMRIGHT", -xr, y)
	end
	local left = math.max(0, FOOT_IN - x)
	local room = width - x - xr - left
	local over = 0
	for i = 1, math.max(#extras, #foot.lines) do
		local about, line = extras[i], foot.lines[i]
		if about and not line then
			line = Words(foot.all, UI.TYPE.small, C.dim)
			line:SetJustifyV("TOP")
			line:SetWordWrap(true)
			foot.lines[i] = line
		end
		if line then line:SetShown(about ~= nil) end
		if about then
			local text, color
			if type(about) == "string" then
				text, color = about, C.dim
			else
				text, color = about.text or "", about.color or C.dim
			end
			line:ClearAllPoints()
			line:SetPoint("TOPLEFT", left, -(6 + over))
			line:SetWidth(math.max(40, room - left))
			line:SetText(text)
			UI.Ink(line, color)
			over = over + math.max(11, math.ceil(line:GetStringHeight())) + 2
		end
	end
	local tall = over
	if tall > 0 then tall = tall + 9 end
	foot.all:SetHeight(math.max(1, tall))
	f.footTall, f.footStamp, f.footLook = tall, laidStamp, look
end

---------------------------------------------------------------------------
-- The card (content.card)
---------------------------------------------------------------------------
-- Every hover is drawn as a card: a head (icon, title, one line under it) over a body of blocks. The simpler content
-- in the header is turned into this (Said).
--
--   content = {
--     card = true,
--     about = anything,                 -- for the caller, kept on the frame
--     title =, titleColor =, seat =,
--     kind = "Spell",                   -- dim word at the right of the head
--     tab = "Equipped",                 -- a word on a tab above the card
--     way = { arrow = file, turn = function() return radians end, says = function() return "240 yd" end },
--                                       -- a direction arrow at the right of the head, with the distance before it
--     key = "words" | { { text =, color =, arrow = "up" | "down" }, ... },   -- the line under the title
--     least = 170,                      -- minimum width
--     fixed = true,                     -- this table never changes, so showing it again skips the layout. If you do
--                                       -- change one from a Shy.Pool, call Shy.Pool.Touch on it
--     body = { block, ... },            -- top to bottom, each one of:
--       { text = "What it does.", color = }
--       { title = "To do", rows = { row, ... } }
--                                       -- row: text, color, right, rightColor, indent, done, glyph, tint, icon, seat,
--                                       -- count, and one of item = id, spell = id or link = an item link. Those show
--                                       -- the game's tooltip under the mouse and can be linked or tried on
--       { band = { lead = "Replaces", seat =, title =, titleColor =, rows = { ... },
--                  others = { { seat =, title =, titleColor = }, ... } } }
--       { bar = { live =, color = } }
--       { model = { creature =, display =, file =, icon =, art =, color = } }   -- one per card, see NewStage
--       { picture = { file =, caption = } }   -- a square picture, one per card
--       { sample = { key =, tall =, wide =, set = function(frame) end, live = true } }   -- one per card
--                                       -- set(frame) draws into a frame as wide as the card and `tall` high. There's
--                                       -- one frame per key, never freed. `wide` is the width it would like. `live`
--                                       -- calls set again a few times a second
--       { foot = { left =, bar = 0 to 1, right = } }
--       { actions = { { text =, click = function() end, primary = true, tone = C.bad, close = true }, ... } }
--                                       -- buttons, for a kept hover only. `close` closes the hover when pressed
--     extras = { "words", { text =, color = }, ... },   -- dim lines in the foot
--     light =, pulse =, wash =,                         -- see the file header
--   }

local CARD = {
	side = 7, top = 5,             -- padding
	inset = 2,                     -- from the hover's frame to the card
	slot = 22, gap = 7, right = 9, -- head: icon size, gap after it, gap after the title
	name = UI.TYPE.body, key = UI.TYPE.small, small = UI.TYPE.micro, text = UI.TYPE.note,   -- font sizes
	line = 13.5,                   -- height of a body line
	lead = 12,                     -- size of a row's icon
	most = 240,                    -- maximum width
	story = 150,                   -- block.story scrolls when it's taller than this
	page = 6,                      -- how far a story's background reaches past its text
	-- A story's background. A function, so it follows the theme.
	ground = function() return C.tip[1], C.tip[2], C.tip[3], 1 end,
	lane = 10,                     -- room for the scroll thumb, right of a story's text
	again = 0.2,                   -- seconds between redraws of a live sample
}
-- The theme's color tables. Lit and the tint caches compare against these by table.
CARD.palette = { [WHITE] = true }
for _, list in ipairs({ UI.colors, Theme.skin }) do
	for _, c in pairs(list) do
		if type(c) == "table" then CARD.palette[c] = true end
	end
end
local BLACK = { 0, 0, 0 }
-- block.actions: button height, space above, gap between two, padding around a button's text and its font size.
local ACTIONS = { tall = 22, above = 7, gap = 6, pad = 24, words = 13 }

local TAB = { tall = 22, pad = 9, size = UI.TYPE.tiny, tick = 9, gap = 4 }   -- `gap` is between the tick and the text
-- Shows content.tab on the card's top edge, or hides it. The tab sits behind the card, so the card's edge covers its
-- bottom and the two look like one piece.
local function Tab(f, words, light)
	local tab = f.tab
	if not words then
		if tab and tab:IsShown() then
			tab:Hide()
			f:SetClampRectInsets(-PLATE.house, PLATE.house, PLATE.house, -PLATE.house)
		end
		return
	end
	if not tab then
		tab = CreateFrame("Frame", nil, f)
		Housed(tab)
		tab.light = tab:CreateTexture(nil, "ARTWORK", nil, 1)
		UI.Mipped(tab.light, MEDIA .. "HoverLight")
		tab.light:SetPoint("TOPLEFT", 4, 0)
		tab.light:SetPoint("TOPRIGHT", -4, 0)
		tab.light:SetHeight(LIGHT)
		-- Raised a little, to center it in the part above the card.
		tab.tick = tab:CreateTexture(nil, "OVERLAY")
		tab.tick:SetSize(TAB.tick, TAB.tick)
		tab.tick:SetPoint("LEFT", TAB.pad, PLATE.house)
		Hover.Glyph(tab.tick, "check", TAB.tick)
		tab.word = UI.Words(tab, UI.TextFont(TAB.size), C.text)
		tab.word:SetPoint("LEFT", tab.tick, "RIGHT", TAB.gap, 0)
		tab:SetPoint("BOTTOMLEFT", f, "TOPLEFT", CARD.side, -PLATE.house)
		tab:SetHeight(TAB.tall)
		f.tab = tab
	end
	local level = math.max(0, f:GetFrameLevel() - 1)
	if tab.level ~= level then
		tab.level = level
		tab:SetFrameLevel(level)
	end
	local changed = tab.said ~= words or tab.stamp ~= laidStamp
	if tab.said ~= words then
		tab.said = words
		tab.word:SetText(Caps(words))
	end
	if changed then
		tab:SetWidth(TAB.pad * 2 + TAB.tick + TAB.gap + math.ceil(tab.word:GetUnboundedStringWidth()))
	end
	local tintChanged = tab.stamp ~= laidStamp
	if not tintChanged then
		if type(light) == "table" and not CARD.palette[light] then
			tintChanged = tab.lightPal ~= false or tab.lightR ~= light[1] or tab.lightG ~= light[2] or tab.lightB ~= light[3]
		else
			tintChanged = tab.lightPal ~= light
		end
	end
	if tintChanged then
		if type(light) == "table" and not CARD.palette[light] then
			tab.lightPal, tab.lightR, tab.lightG, tab.lightB = false, light[1], light[2], light[3]
		else
			tab.lightPal = light
		end
		UI.Tint(tab.light, light)
	end
	if tab.stamp ~= laidStamp then
		UI.SetBorder(tab, Theme.skin.metal)
		tab.stamp = laidStamp
	end
	if not tab:IsShown() then
		tab:Show()
		f:SetClampRectInsets(-PLATE.house, PLATE.house, TAB.tall, -PLATE.house)
	end
end

-- Applies the content's tab and colors: the light in the top edge (white on a kept or staying hover), edge and wash.
-- Each is cached, since setting them on every refresh is slow.
local function Dress(f, content)
	if f.plateOn then PlateOff(f) end
	local light = (f.kept or f.stays) and WHITE or content.light or Theme.Accent
	local look = f.shyLook or Theme.Look()
	local lightChanged = f.lightStamp ~= laidStamp or f.lightLook ~= look
	if not lightChanged then
		if type(light) == "table" and not CARD.palette[light] then
			lightChanged = f.lightPal ~= false or f.lightR ~= light[1] or f.lightG ~= light[2] or f.lightB ~= light[3]
		else
			lightChanged = f.lightPal ~= light
		end
	end
	if lightChanged then
		f.lightStamp, f.lightLook = laidStamp, look
		if type(light) == "table" and not CARD.palette[light] then
			f.lightPal, f.lightR, f.lightG, f.lightB = false, light[1], light[2], light[3]
		else
			f.lightPal = light
		end
		UI.Tint(f.light, light)
	end
	f.light:SetAlpha(1)
	Tab(f, content.tab, light)
	-- content.edge, mixed a fifth toward white so the border's art stays visible.
	local edge = content.edge
	if edge then
		local er = edge[1] + (1 - edge[1]) * 0.2
		local eg = edge[2] + (1 - edge[2]) * 0.2
		local eb = edge[3] + (1 - edge[3]) * 0.2
		if not f.edgeCustom or f.edgeR ~= er or f.edgeG ~= eg or f.edgeB ~= eb or f.edgeStamp ~= laidStamp or f.edgeLook ~= look then
			local ec = f.edgeColor
			if not ec then
				ec = { 0, 0, 0 }
				f.edgeColor = ec
			end
			ec[1], ec[2], ec[3] = er, eg, eb
			f.edgeCustom, f.edgeR, f.edgeG, f.edgeB, f.edgeStamp, f.edgeLook = true, er, eg, eb, laidStamp, look
			UI.SetBorder(f, ec)
		end
	elseif f.edgeCustom ~= false or f.edgeStamp ~= laidStamp or f.edgeLook ~= look then
		f.edgeCustom, f.edgeStamp, f.edgeLook = false, laidStamp, look
		UI.SetBorder(f, Theme.skin.metal)
	end
	local wash = content.wash
	if wash then
		f.wash:SetColorTexture(wash[1], wash[2], wash[3], wash[4] or 0.15)
		if not f.washUp then
			f.washUp = true
			f.wash:Show()
		end
	elseif f.washUp ~= false then
		f.washUp = false
		f.wash:Hide()
	end
end

local function Face(size, face)
	if face == "lined" then return UI.TextFont(size, "OUTLINE") end   -- for text drawn over the world
	return face == "title" and UI.TitleFont(size) or face == "bold" and UI.NameFont(size) or UI.TextFont(size)
end

-- Returns the next unused piece of a kind, made with make(card, a, b) when the pool is empty. BeginPools resets it.
-- Pass a named function: one written in the call would be created again for every piece.
local function Pooled(card, kind, make, a, b)
	local pool = card.pools[kind]
	if not pool then
		pool = { n = 0, was = 0 }
		card.pools[kind] = pool
	end
	pool.n = pool.n + 1
	local thing = pool[pool.n]
	local created = false
	if not thing then
		thing = make(card, a, b)
		pool[pool.n] = thing
		created = true
	end
	thing:ClearAllPoints()
	if created or pool.n > (pool.was or 0) then thing:Show() end
	return thing
end

-- Returns r, g, b for a color that isn't the theme's (like item quality), changed only as much as it needs to be
-- readable on the hover's background. nil for a theme color, which is readable already.
local function Lit(color)
	if type(color) ~= "table" or CARD.palette[color] then return nil end
	local tip = C.tip
	local gr, gg, gb = UI.LookFill(Theme.Look(), tip[1], tip[2], tip[3], 1)
	return Theme.Vivid(color[1], color[2], color[3], gr, gg, gb, Theme.LC_LABEL)
end

-- Colors a font string through Lit, and skips it if nothing changed.
local function InkLit(fs, color)
	local look = Theme.Look()
	if type(color) == "table" and not CARD.palette[color] then
		local cr, cg, cb = color[1], color[2], color[3]
		if fs._inkPal == false and fs._inkR == cr and fs._inkG == cg and fs._inkB == cb and fs._inkStamp == laidStamp and fs._inkLook == look then
			return
		end
		fs._inkPal, fs._inkR, fs._inkG, fs._inkB, fs._inkStamp, fs._inkLook = false, cr, cg, cb, laidStamp, look
		local r, g, b = Lit(color)
		if r then UI.Ink(fs, r, g, b) else UI.Ink(fs, color) end
		return
	end
	if fs._inkPal == color and fs._inkStamp == laidStamp and fs._inkLook == look then return end
	fs._inkPal, fs._inkStamp, fs._inkLook = color, laidStamp, look
	UI.Ink(fs, color)
end

local function MakeText(c, size, face)
	local made = c:CreateFontString(nil, "OVERLAY")
	made:SetFontObject(Face(size, face))
	UI.Follow(made)   -- follows the theme's font
	-- Outlined text gets a thin shadow. A full one would double the outline.
	if face == "lined" then
		made:SetShadowOffset(UI.WORLD_SHADOW, -UI.WORLD_SHADOW)
		made:SetShadowColor(0, 0, 0, 1)
	else
		-- Apply the theme's text effect now, not next frame. The text is measured this frame, and a shadow added
		-- later would make it wider than that, so it would wrap.
		Theme.LetterNow(Theme.Wear(made))
	end
	made:SetJustifyV("TOP")
	return made
end

local function TextKey(size, face)
	local f = face or ""
	local byFace = SCRATCH.textKey[f]
	if not byFace then
		byFace = {}
		SCRATCH.textKey[f] = byFace
	end
	local key = byFace[size]
	if not key then
		key = "text" .. f .. size
		byFace[size] = key
	end
	return key
end

local function RulerKey(size, face)
	local f = face or ""
	local byFace = SCRATCH.rulerKey[f]
	if not byFace then
		byFace = {}
		SCRATCH.rulerKey[f] = byFace
	end
	local key = byFace[size]
	if not key then
		key = f .. size
		byFace[size] = key
	end
	return key
end

local function Text(card, size, face, color)
	local fs = Pooled(card, TextKey(size, face), MakeText, size, face)
	fs:SetJustifyH("LEFT")
	fs:SetWidth(0)
	fs:SetWordWrap(false)
	fs:SetSpacing(0)
	InkLit(fs, color or C.text)
	return fs
end

local function MakeFlat(c, layer) return c:CreateTexture(nil, layer) end

local function Flat(card, layer, color, alpha, x, y, wide, tall)
	local t = Pooled(card, SCRATCH.flatKey[layer] or ("flat" .. layer), MakeFlat, layer)
	if t._paintColor ~= color or t._paintAlpha ~= alpha or t._paintStamp ~= laidStamp then
		t._paintColor, t._paintAlpha, t._paintStamp = color, alpha, laidStamp
		UI.Paint(t, color, alpha)
	end
	t:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
	t:SetSize(wide, tall)
	return t
end

-- Returns the text's width on one line. Uses a hidden font string from MakeText, so font and shadow match.
local function Measure(card, size, face, text)
	if not text or text == "" then return 0 end
	local key = RulerKey(size, face)
	local ruler = card.rulers[key]
	if not ruler then
		ruler = MakeText(card, size, face)
		ruler:SetDrawLayer("BACKGROUND")
		ruler:SetPoint("TOPLEFT")
		ruler:SetAlpha(0)
		card.rulers[key] = ruler
	end
	ruler:SetText(text)
	return ruler:GetStringWidth()
end

-- Splits a long caption into lines at its dots. Pieces measures the parts, then Pack fits them into lines.
local Broken = { dot = " \194\183 ", pieces = {}, wides = {}, lines = {}, n = 0, gap = 0 }

-- Returns the width of the widest part. Skips the work if the caption is the same as last time.
function Broken.Pieces(text, card, size, face)
	local was = Broken.was
	if was and was.text == text and was.size == size and was.face == face and was.stamp == laidStamp then return was.widest end
	local dot, pieces, wides, n, widest = Broken.dot, Broken.pieces, Broken.wides, 0, 0
	local dotLen, len, from = #dot, #text, 1
	while from <= len do
		local at = text:find(dot, from, true)
		local piece
		if at then
			piece = at > from and text:sub(from, at - 1) or ""
			from = at + dotLen
		else
			piece = from == 1 and text or text:sub(from)
			from = len + 1
		end
		if piece ~= "" then
			n = n + 1
			pieces[n], wides[n] = piece, Measure(card, size, face, piece)
			widest = math.max(widest, wides[n])
		end
	end
	Broken.n, Broken.gap, Broken.packedRoom = n, Measure(card, size, face, dot), nil
	was = was or {}
	Broken.was = was
	was.text, was.size, was.face, was.stamp, was.widest = text, size, face, laidStamp, widest
	return widest
end

-- Spacing around captions, measured from the capitals themselves: above the first, between lines, after the last.
-- `top` and `foot` say where capitals sit in a line, in font sizes, when Theme.Capitals can't tell.
local CAPTION = { above = 2, between = 3, after = 2, top = 0.3, foot = 1 }

-- Whether a block has only captions.
local function Leading(block)
	if not block.rows or #block.rows == 0 or block.title then return false end
	for _, row in ipairs(block.rows) do
		if not row.caption then return false end
	end
	return true
end

-- Returns the lines for a width of `room`, reusing one table. A part wider than that gets a line to itself.
function Broken.Pack(room)
	if Broken.packedRoom == room then return Broken.lines end
	local dot, pieces, wides, lines, gap = Broken.dot, Broken.pieces, Broken.wides, Broken.lines, Broken.gap
	local n, at = 0, 0
	for i = 1, Broken.n do
		if n > 0 and at + gap + wides[i] <= room then
			lines[n], at = lines[n] .. dot .. pieces[i], at + gap + wides[i]
		else
			n = n + 1
			lines[n], at = pieces[i], wides[i]
		end
	end
	for i = n + 1, #lines do lines[i] = nil end
	Broken.packedRoom = room
	return lines
end

local function MakeArrow(c)
	local made = c:CreateTexture(nil, "OVERLAY")
	UI.Mipped(made, Shy.Skin.GLYPH.caret)
	return made
end

local function Arrow(card, way, color, size, x, y)
	local arrow = Pooled(card, "arrow", MakeArrow)
	arrow:SetSize(size, size)
	arrow:SetRotation(way == "up" and math.pi or 0)
	UI.Tint(arrow, color or C.text)
	arrow:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
end

local JOINED = { { text = "" } }
local JOINED_WORDS = {}

-- Joins colored parts into one string with color codes, unless there's an arrow between them. An outlined font pads
-- both ends of a string, so separate strings would leave uneven gaps.
local function Joined(parts)
	if #parts < 2 then return parts end
	local base = parts[1].color
	for _, part in ipairs(parts) do
		if part.arrow or (part.color ~= nil and type(part.color) ~= "table") then return parts end
	end
	local words = JOINED_WORDS
	for i, part in ipairs(parts) do
		local text = part.text or ""
		words[i] = (part.color and part.color ~= base) and UI.Wrap(part.color, text) or text
	end
	for i = #parts + 1, #words do words[i] = nil end
	local one = JOINED[1]
	one.text, one.color = table.concat(words), base
	return JOINED
end

-- Draws a string or colored parts on one line, cut off at `room`. Returns the width used.
local function Phrase(card, parts, size, x, y, room, face)
	if type(parts) == "string" then
		local one = SCRATCH.one
		one[1].text, one[1].color, one[1].arrow = parts, nil, nil
		parts = one
	end
	parts = Joined(parts)
	local at = x
	for _, part in ipairs(parts) do
		if part.arrow then
			Arrow(card, part.arrow, part.color, size * 0.7, at + 3, y + size * 0.25)
			at = at + size * 0.7 + 5
		end
		local fs = Text(card, size, face, part.color)
		fs:SetText(part.text or "")
		fs:SetPoint("TOPLEFT", card, "TOPLEFT", at, -y)
		local wide = fs:GetStringWidth()
		if at + wide > x + room then
			wide = math.max(10, x + room - at)
			fs:SetWidth(wide)
		end
		at = at + wide
	end
	return at - x
end

local function Led(row)
	return row.done or row.glyph or row.icon or row.seat
end

-- Returns the size of a row's icon, 0 without one. seat.lead can ask for a larger one.
local function LeadSize(row)
	if not Led(row) then return 0 end
	return (not row.done and row.seat and row.seat.lead) or CARD.lead
end

local function MakeLead(c)
	local made = CreateFrame("Frame", nil, c)
	made:SetSize(CARD.lead, CARD.lead)
	made.seats = {}
	made.glyph = made:CreateTexture(nil, "ARTWORK")
	made.glyph:SetAllPoints()
	made.icon = CreateFrame("Frame", nil, made)
	made.icon:SetAllPoints()
	made.icon.picture = made.icon:CreateTexture(nil, "ARTWORK")
	made.icon.picture:SetAllPoints()
	made.icon.slot = Shy.Slot.New(made.icon, { icon = made.icon.picture, size = CARD.lead, hover = false })
	return made
end

local function Lead(card, about, x, y)
	local lead = Pooled(card, "lead", MakeLead)
	lead:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
	lead.glyph:Hide()
	lead.icon:Hide()
	if Seat(lead, not about.done and about.seat or nil, LeadSize(about), "LEFT", lead, "LEFT", 0, 0) then
		return lead   -- drawn by the caller
	elseif about.done then
		Hover.Glyph(lead.glyph, "check", CARD.lead)
		UI.Tint(lead.glyph, C.good)
		lead.glyph:Show()
	elseif about.icon then
		lead.icon.picture:SetTexture(about.icon)
		lead.icon:Show()
	elseif about.glyph then
		Hover.Glyph(lead.glyph, about.glyph, CARD.lead)
		UI.Tint(lead.glyph, about.tint or (about.quiet and C.dim) or C.text)
		lead.glyph:Show()
	end
	return lead
end

-- Lines up indented rows with the text of the row above them, not its icon. Returns this row's extra inset, and the
-- `under` to pass for the next row.
local function Hang(row, under)
	if (row.indent or 0) > 0 then return under, under end
	return 0, Led(row) and LeadSize(row) + 4 - 8 or 0
end

-- Returns a name that fits in `wide`, shortened to initials and the last word if it's too long. A single word can't
-- be shortened, so it's cut off.
local function Named(card, name, wide)
	if not name:find(" ") or name:find("|", 1, true) or Measure(card, CARD.text, nil, name) <= wide then return name end
	return UI.ShortName(name, UI.Letters(name) - 1)
end

-- The button over a row with row.item, row.spell or row.link. It shows the game's tooltip, and a modified click links
-- the item or tries it on. Works only on a hover that takes the mouse.
local function ThingEnter(self)
	UI.Paint(self.light, C.hot, UI.HOVER.row)
	self.light:Show()
	local tip = UI.GameTipAt(self)
	if self.spell then
		tip:SetSpellByID(self.spell)
	elseif self.link then
		tip:SetHyperlink(self.link)
	else
		tip:SetItemByID(self.item)
	end
	GameTooltip:Show()
end
local function ThingLeave(self)
	self.light:Hide()
	GameTooltip:Hide()
end
local function ThingClick(self)
	local link = self.link or (self.item and select(2, C_Item.GetItemInfo(self.item)))
	if link and IsModifiedClick() then HandleModifiedItemClick(link) end
end
local function MakeThing(c)
	local made = CreateFrame("Button", nil, c)
	made.light = made:CreateTexture(nil, "BACKGROUND")
	made.light:SetAllPoints()
	made.light:Hide()
	made:SetScript("OnEnter", ThingEnter)
	made:SetScript("OnLeave", ThingLeave)
	made:SetScript("OnClick", ThingClick)
	return made
end

-- A button for block.actions.
local function MakeAction(c)
	return UI.Button(c, "", 100, function(self)
		local done = self.act
		if done and done.click then done.click() end
		local f = done and done.close and c:GetParent()
		if f and f:IsShown() then Hover.Close(f) end
	end)
end

local function Thing(card, about, x, y, room, tall)
	local hit = Pooled(card, "thing", MakeThing)
	hit.item, hit.spell, hit.link = about.item, about.spell, about.link
	hit.light:Hide()
	hit:SetPoint("TOPLEFT", card, "TOPLEFT", x - 3, -y)
	hit:SetSize(room + 6, tall)
	hit:SetFrameLevel(card:GetFrameLevel() + 3)
end

-- Draws one row and returns its height. See the header for the row's fields.
local function Line(card, about, x, y, room, inset)
	local top = y
	local at = x + (about.indent or 0) * 8 + (inset or 0)
	-- A larger icon makes the row taller, with the text centered on it.
	local size = LeadSize(about)
	local more = math.max(0, size - CARD.lead)
	y = y + more / 2
	if size > 0 then
		Lead(card, about, at, y)
		at = at + size + 4
	end
	local taken = 0
	if about.right and about.right ~= "" then
		local right = Text(card, CARD.text, nil, about.rightColor or (about.done and C.dim) or C.text)
		right:SetJustifyH("RIGHT")
		right:SetText(UI.MoneyFit(about.right, right))
		right:SetPoint("TOPRIGHT", card, "TOPLEFT", x + room, -y)
		taken = math.ceil(right:GetStringWidth()) + 10
	end
	local text = Text(card, CARD.text, nil, about.color or ((about.quiet or about.done) and C.dim) or C.text)
	text:SetPoint("TOPLEFT", card, "TOPLEFT", at, -y)
	local wide = math.max(40, x + room - at - taken)
	local single = about.wrap == false or about.name
	text:SetWidth(wide)
	text:SetWordWrap(not single)
	text:SetSpacing(1.5)
	local words = about.text or ""
	if about.name then words = Named(card, words, wide) end
	text:SetText(UI.MoneyFit(words, text))   -- after SetSpacing, which changes where coin icons sit
	local high = text:GetStringHeight()
	local ink = card.ink
	-- One line is CARD.line tall. Wrapped lines add the font's line spacing. Using the full text height would add the
	-- empty space under the last line to every row.
	local tall = single and CARD.line or (ink and math.max(CARD.line, high - ink.line + CARD.line))
		or math.max(CARD.line, math.ceil(high) + 2.5)
	tall = tall + more
	-- The baseline of the last line, for the card's bottom padding (Blocks).
	card.base = ink and (y + (single and ink.line or high) - ink.line + ink.foot) or nil
	if about.lit then
		Flat(card, "BACKGROUND", C.hot, 0.10, 0, top - 2, x + room + CARD.side, tall)
		Flat(card, "ARTWORK", C.hot, 1, 0, top - 2, 2, tall)
	end
	if about.item or about.spell or about.link then Thing(card, about, x, top - 1, room, tall + 2) end
	return tall
end

-- Returns the width a block would like, with padding.
local function Natural(card, block)
	local sides = CARD.side * 2
	if block.picture then
		return PICTURE + sides
	elseif block.sample then
		return (block.sample.wide or 0) + sides
	elseif block.text or block.story then
		return Measure(card, CARD.text, nil, block.text or block.story) + sides
	elseif block.rows or block.band then
		local band = block.band
		local widest = band and Measure(card, CARD.small, nil, Caps(band.lead or ""))
			or (block.title and Measure(card, CARD.small, nil, Caps(block.title)) + 20) or 0
		if band then
			local others = band.others
			for i = 0, others and #others or 0 do
				local named = i == 0 and band or others[i]
				widest = math.max(widest, (named.seat and CARD.lead + 5 or 0) + Measure(card, CARD.key, "title", named.title))
			end
		end
		local under = 0
		local rows = block.rows or (band and band.rows)
		if rows then
			for i = 1, #rows do
				local row = rows[i]
				local inset
				inset, under = Hang(row, under)
				-- A caption can break at its dots, so it needs only its widest part.
				local wide = row.caption and Broken.Pieces(Caps(row.text), card, CARD.small)
					or (row.indent or 0) * 8 + inset + (Led(row) and LeadSize(row) + 4 or 0) + Measure(card, CARD.text, nil, row.text)
				if row.right and row.right ~= "" and not row.caption then wide = wide + Measure(card, CARD.text, nil, row.right) + 12 end
				widest = math.max(widest, wide)
			end
		end
		return widest + sides
	elseif block.foot then
		local foot = block.foot
		return Measure(card, CARD.key, nil, foot.left) + (foot.bar and 46 or 0) + Measure(card, CARD.key, nil, foot.right) + 14 + sides
	elseif block.actions then
		local wide = 0
		for i, act in ipairs(block.actions) do
			wide = wide + Measure(card, ACTIONS.words, "title", act.text) + ACTIONS.pad + (i > 1 and ACTIONS.gap or 0)
		end
		return wide + sides
	end
	return 0
end

-- block.model: a slowly turning 3D model on a dark background (Shy.Model). One per card.
--   model = { creature = id, display = id, file = id, icon = file, art = { file, coords = { l, r, t, b }, color },
--             color = { r, g, b } }
-- Give `display` for a creature if you know it: the game can draw that right away, but `creature` only once it has
-- seen one. Use `file` for objects. `icon` or `art` shows until the model loads, or if there isn't one. `color` is the
-- glow behind it.
local STAGE = { tall = 104, turn = 0.45, icon = 40 }

-- Makes the scroll area for block.story, long text like a quest's. It scrolls once it's taller than CARD.story or
-- block.most. One per card.
local function NewStory(card)
	-- The game only knows the scroll range a moment after the text is set, so the starting position waits in `pending`.
	local area = UI.ScrollArea(card, 100, 100, { smooth = true, shades = C.tip, quiet = true, onScroll = function(self)
		local goal = self.pending
		if goal and self:Range() >= goal - 0.5 then
			self.pending = nil
			self:SetVerticalScroll(goal)
			self:Update()
		end
	end })
	-- A solid background with a thin edge, so a look's art doesn't show behind a paragraph.
	local page = CreateFrame("Frame", nil, card)
	page:SetFrameLevel(math.max(0, area:GetFrameLevel() - 1))
	page.fill = page:CreateTexture(nil, "BACKGROUND")
	page.fill:SetAllPoints()
	for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local edge = page:CreateTexture(nil, "BORDER")
		edge:SetPoint(side[1])
		edge:SetPoint(side[2])
		if i <= 2 then edge:SetHeight(1) else edge:SetWidth(1) end
		edge:SetColorTexture(1, 1, 1, i == 1 and 0.07 or 0.04)
	end
	page:Hide()
	area:HookScript("OnShow", function() page:Show() end)
	area:HookScript("OnHide", function() page:Hide() end)
	area.page = page
	local words = area.content:CreateFontString(nil, "OVERLAY")
	words:SetFontObject(Face(CARD.text))
	UI.Follow(words)
	Theme.Wear(words)
	words:SetJustifyH("LEFT")
	words:SetJustifyV("TOP")
	words:SetWordWrap(true)
	words:SetSpacing(2)
	words:SetPoint("TOPLEFT")
	area.words = words
	return area
end

-- Lays out block.story at x, y. Returns its height.
local function Story(area, block, card, x, y, room)
	local words = area.words
	words:SetText(block.story)
	UI.Paint(area.page.fill, CARD.ground)
	UI.FaceInk(words, area.page, CARD.ground, block.color or C.text)   -- readable on the page in every theme
	-- Full width if it fits, else narrower to leave room for the scroll thumb.
	words:SetWidth(room)
	local most = block.most or CARD.story
	local tall = math.ceil(words:GetStringHeight())
	if tall > most then
		words:SetWidth(room - CARD.lane)
		tall = math.ceil(words:GetStringHeight())
	end
	local view = math.min(tall, most)
	local pad = CARD.page
	area.page:ClearAllPoints()
	area.page:SetPoint("TOPLEFT", card, "TOPLEFT", x - pad, -y)
	area.page:SetSize(room + 2 * pad, view + 2 * pad)
	y = y + pad
	area:ClearAllPoints()
	area:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
	area:SetSize(room, view)
	area.content:SetSize(room, math.max(1, tall))
	-- New text starts at the top, or with block.at (0 to 1 of the text's height) a third of the way down the view. The
	-- same text keeps its scroll position.
	if area.said ~= block.story then
		area.said = block.story
		area:SetVerticalScroll(0)
		area.pending = block.at and tall > view and math.max(0, math.min(tall - view, block.at * tall - view / 3)) or nil
	end
	area:Show()
	area.page:Show()
	area:Update()
	return view + 2 * pad
end

local function NewStage(parent)
	local stage = CreateFrame("Frame", nil, parent)
	stage:SetHeight(STAGE.tall)
	stage.well = stage:CreateTexture(nil, "BACKGROUND")
	stage.well:SetAllPoints()
	UI.Paint(stage.well, BLACK, 0.32)
	stage.halo = stage:CreateTexture(nil, "BORDER")
	stage.halo:SetTexture(Shy.Brand.GLOW)
	stage.halo:SetSize(STAGE.tall * 1.3, STAGE.tall * 1.1)
	stage.halo:SetPoint("CENTER", 0, -4)
	stage.rule = stage:CreateTexture(nil, "BORDER", nil, 1)
	stage.rule:SetPoint("BOTTOMLEFT")
	stage.rule:SetPoint("BOTTOMRIGHT")
	stage.rule:SetHeight(1)
	UI.Paint(stage.rule, C.border, UI.RULE.faint)
	stage.icon = CreateFrame("Frame", nil, stage)
	stage.icon:SetSize(STAGE.icon, STAGE.icon)
	stage.icon:SetPoint("CENTER")
	stage.icon.picture = stage.icon:CreateTexture(nil, "ARTWORK")
	stage.icon.picture:SetAllPoints()
	stage.icon.slot = Shy.Slot.New(stage.icon, { icon = stage.icon.picture, hover = false })
	stage.art = stage:CreateTexture(nil, "ARTWORK")
	stage.art:SetSize(STAGE.icon + 8, STAGE.icon + 8)
	stage.art:SetPoint("CENTER")
	stage.view = Shy.Model.New(stage)
	stage.view:SetPoint("TOPLEFT", 1, -1)
	stage.view:SetPoint("BOTTOMRIGHT", -1, 1)
	stage.view.turn = STAGE.turn
	stage.view.onDrawn = function()
		stage.icon:Hide()
		stage.art:Hide()
	end
	return stage
end

local function Stage(stage, at)
	UI.Tint(stage.halo, at.color or C.hot, 0.22)
	-- The picture shows until the model has loaded.
	stage.icon:SetShown(at.icon ~= nil)
	if at.icon then stage.icon.picture:SetTexture(at.icon) end
	stage.art:SetShown(at.icon == nil and at.art ~= nil)
	if at.art and not at.icon then
		UI.Mipped(stage.art, at.art[1])
		stage.art:SetTexCoord(unpack(at.art.coords or SCRATCH.coords))
		UI.Tint(stage.art, at.art.color or WHITE)
	end
	stage.view:Set(at)   -- keeps the model if it's the same one
	if stage.view:Drawn() then
		stage.icon:Hide()
		stage.art:Hide()
	end
end

-- Lays out the body from y down. Returns where it ends.
local function Blocks(card, blocks, y, wide)
	local x, room = CARD.side, wide - CARD.side * 2
	-- card.ink: the height of one line of row text and its baseline, or false when Theme.Capitals doesn't know the font.
	if card.inkStamp ~= laidStamp then
		card.inkStamp = laidStamp
		Measure(card, CARD.text, nil, "H")
		local ruler = card.rulers[RulerKey(CARD.text)]
		local _, foot = Theme.Capitals(ruler)
		local line = ruler:GetStringHeight()
		local ink = card.inkStore
		if not ink then
			ink = {}
			card.inkStore = ink
		end
		if foot and type(line) == "number" and not issecretvalue(line) and line > 0 then
			ink.line, ink.foot = line, foot
			card.ink = ink
		else
			card.ink = false
		end
	end
	card.base = nil
	local last
	local staged, pictured, storied = false, false, false
	local was = card.sampled
	card.sampled = nil
	for _, block in ipairs(blocks) do
		if block.sample then
			if not card.sampled then
				y = y + 6
				local s = block.sample
				card.samples = card.samples or {}
				local frame = card.samples[s.key]
				if not frame then
					frame = CreateFrame("Frame", nil, card)
					card.samples[s.key] = frame
				end
				frame:ClearAllPoints()
				frame:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
				frame:SetSize(room, s.tall)
				frame:Show()
				s.set(frame)
				card.sampled, card.sampleWith, card.sampleClock, card.sampleEvery = frame, s, 0, CARD.again
				y = y + s.tall
			end
		elseif block.model then
			local stage = card.stage or NewStage(card)
			card.stage = stage
			if not staged then
				staged = true
				y = y + ((last and last.rows) and 7 or 1)
				stage:ClearAllPoints()
				stage:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -y)
				stage:SetWidth(wide)
				Stage(stage, block.model)
				stage:Show()
				y = y + STAGE.tall
			end
		elseif block.picture then
			local picture = card.picture
			if not picture then
				picture = card:CreateTexture(nil, "ARTWORK")
				card.picture = picture
			end
			if not pictured then
				pictured = true
				y = y + 6
				local wide = room
				picture:ClearAllPoints()
				picture:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
				picture:SetSize(wide, wide)
				picture:SetTexture(block.picture.file)
				picture:Show()
				y = y + wide
				if block.picture.caption then
					y = y + 4
					local caption = Text(card, CARD.text, nil, C.dim)
					caption:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
					caption:SetWidth(room)
					caption:SetWordWrap(true)
					caption:SetText(block.picture.caption)
					y = y + math.max(CARD.text, math.ceil(caption:GetStringHeight()))
				end
			end
		elseif block.text then
			y = y + 6
			local text = Text(card, CARD.text, nil, block.color)
			text:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
			text:SetWidth(room)
			text:SetWordWrap(true)
			text:SetSpacing(2)
			text:SetText(UI.MoneyFit(block.text, text))
			y = y + math.max(CARD.text, math.ceil(text:GetStringHeight()))
		elseif block.story then
			local area = card.story or NewStory(card)
			card.story = area
			if not storied then
				storied = true
				y = y + ((last and (last.rows or last.story)) and 6 or 4)
				if block.title then
					local heading = Text(card, CARD.small, nil, C.dim)
					heading:SetText(Caps(block.title))
					heading:SetPoint("TOPLEFT", card, "TOPLEFT", x, -(y + 1))
					local after = math.ceil(heading:GetStringWidth()) + 6
					if after < room then Flat(card, "BORDER", C.border, UI.RULE.faint, x + after, y + 5, room - after, 1) end
					y = y + CARD.small + 6
				end
				y = y + Story(area, block, card, x, y, room)
			end
		elseif block.rows then
			-- A block with only captions gets no space above it and little below.
			local lead = Leading(block)
			y = y + ((last and Leading(last)) and CAPTION.after or (last and last.rows) and 6 or lead and 0 or 4)
			if block.title then
				local heading = Text(card, CARD.small, nil, C.dim)
				heading:SetText(Caps(block.title))
				heading:SetPoint("TOPLEFT", card, "TOPLEFT", x, -(y + 1))
				local after = math.ceil(heading:GetStringWidth()) + 6
				if after < room then Flat(card, "BORDER", C.border, UI.RULE.faint, x + after, y + 5, room - after, 1) end
				y = y + CARD.small + 6
			end
			local under, capped = 0, false
			for _, row in ipairs(block.rows) do
				if row.caption then
					-- Spaced by the capitals, since the string's height includes room they don't use.
					Broken.Pieces(Caps(row.text), card, CARD.small)
					y = y + CAPTION.above
					for i, line in ipairs((Broken.Pack(room))) do
						local caption = Text(card, CARD.small, nil, C.dim)
						caption:SetText(line)
						local top, foot = Theme.Capitals(caption)
						top, foot = top or CARD.small * CAPTION.top, foot or CARD.small * CAPTION.foot
						if i > 1 then y = y + CAPTION.between end
						caption:SetPoint("TOPLEFT", card, "TOPLEFT", x, -(y - top))
						if caption:GetStringWidth() > room then caption:SetWidth(room) end
						y = y + foot - top
					end
					capped = true
				else
					if capped then y, capped = y + CAPTION.after, false end
					local inset
					inset, under = Hang(row, under)
					y = y + Line(card, row, x, y, room, inset)
				end
			end
		elseif block.band then
			-- A darker band across the card, for the item being compared with.
			local band = block.band
			y = y + 7
			local top = y
			local shade = Flat(card, "BACKGROUND", BLACK, 0.22, 0, y, wide, 1)
			Flat(card, "BORDER", C.border, UI.RULE.faint, 0, y, wide, 1)
			y = y + 6
			local lead = Text(card, CARD.small, nil, C.dim)
			lead:SetText(Caps(band.lead or ""))
			lead:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
			y = y + CARD.small + 4
			-- The item, then any others it's compared with (your other hand).
			local others = band.others
			for i = 0, others and #others or 0 do
				local named = i == 0 and band or others[i]
				local at = x
				if named.seat then
					Lead(card, named, at, y - 1)
					at = at + CARD.lead + 5
				end
				local title = Text(card, CARD.key, "title", named.titleColor)
				title:SetPoint("TOPLEFT", card, "TOPLEFT", at, -y)
				title:SetWidth(math.max(20, x + room - at))
				title:SetWordWrap(true)
				title:SetSpacing(1.5)
				title:SetText(named.title or "")
				y = y + math.max(CARD.lead, math.ceil(title:GetStringHeight())) + 3
			end
			local rows = band.rows
			if rows then
				for i = 1, #rows do y = y + Line(card, rows[i], x, y, room) end
			end
			y = y + 5
			shade:SetHeight(y - top)
		elseif block.bar then
			y = y + 5
			local bar = Pooled(card, "bar", NewBar)
			bar:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
			bar:SetWidth(room)
			Live(bar, block.bar.live, block.bar.color)
			if not block.bar.live then
				local have = math.max(0, math.min(1, block.bar.have or 0))
				local gain = math.max(0, math.min(1 - have, block.bar.gain or 0))
				local more = math.max(0, math.min(1 - have - gain, block.bar.more or 0))
				bar.have:SetWidth(math.max(0.01, (room - 2) * have))
				bar.gain:SetWidth(math.max(0.01, (room - 2) * gain))
				bar.gain:SetShown(gain > 0)
				bar.more:SetWidth(math.max(0.01, (room - 2) * more))
				bar.more:SetShown(more > 0)
				UI.Tint(bar.have, block.bar.color or C.fill)
				UI.Tint(bar.more, block.bar.moreColor or C.dim)
			end
			y = y + BAR
		elseif block.foot then
			local foot = block.foot
			y = y + ((last and last.band) and 0 or 6)
			if not (last and last.band) then Flat(card, "BORDER", C.border, UI.RULE.faint, x, y, room, 1) end
			y = y + 4
			local left = Text(card, CARD.key, nil, C.dim)
			left:SetText(foot.left or "")
			left:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
			if foot.bar then
				local at = x + left:GetStringWidth() + 6
				Flat(card, "BACKGROUND", C.border, 1, at - 1, y + 3, 40, 5)
				Flat(card, "BORDER", BLACK, 1, at, y + 4, 38, 3)
				local have = math.max(0, math.min(1, foot.bar))
				if have > 0 then Flat(card, "ARTWORK", C.dim, 1, at, y + 4, 38 * have, 3) end
			end
			local right = Text(card, CARD.key, nil, C.dim)
			right:SetJustifyH("RIGHT")
			right:SetText(foot.right or "")
			right:SetPoint("TOPRIGHT", card, "TOPLEFT", x + room, -y)
			y = y + 12
		elseif block.actions then
			y = y + 7
			Flat(card, "BORDER", C.border, UI.RULE.faint, x, y, room, 1)
			y = y + ACTIONS.above
			-- Side by side if every button's text fits, else stacked. A button's text is never cut off.
			local n = #block.actions
			local each = (room - ACTIONS.gap * (n - 1)) / math.max(1, n)
			local stacked = false
			for _, act in ipairs(block.actions) do
				if Measure(card, ACTIONS.words, "title", act.text) + ACTIONS.pad > each then stacked = true end
			end
			if stacked then each = room end
			for i, act in ipairs(block.actions) do
				local button = Pooled(card, "action", MakeAction)
				button.act = act
				button:SetSize(each, ACTIONS.tall)
				button:SetLabel(act.text or "")
				button:SetPrimary(act.primary == true)
				button:SetTone(act.tone)
				button:SetFrameLevel(card:GetFrameLevel() + 3)
				if stacked then
					button:SetPoint("TOPLEFT", card, "TOPLEFT", x, -(y + (i - 1) * (ACTIONS.tall + ACTIONS.gap)))
				else
					button:SetPoint("TOPLEFT", card, "TOPLEFT", x + (i - 1) * (each + ACTIONS.gap), -y)
				end
			end
			y = y + ACTIONS.tall + (stacked and (n - 1) * (ACTIONS.tall + ACTIONS.gap) or 0)
		end
		last = block
	end
	if was and was ~= card.sampled then was:Hide() end
	if not card.sampled then card.sampleWith = nil end
	if card.picture and not pictured then card.picture:Hide() end
	if card.story and not storied then card.story:Hide() end
	if card.stage and not staged then
		card.stage:Hide()
		card.stage.view:Set(nil)
	end
	-- A band or model at the end fills the card to its edge, so it gets no padding and no line under it.
	if card.stage and staged then card.stage.rule:SetShown(not (last and last.model)) end
	if last and not (last.band or last.model) then
		-- After text, the padding counts from its baseline, so it looks the same as at the sides.
		local row = last.rows and last.rows[#last.rows]
		if row and row.caption then
			y = y + CARD.side
		elseif row and card.base then
			y = card.base + CARD.side
		else
			y = y + 7
		end
	end
	return y
end

local function NewCard(f)
	local card = CreateFrame("Frame", nil, f)
	card:SetPoint("TOPLEFT", CARD.inset, -CARD.inset)
	card:SetPoint("BOTTOMRIGHT", -CARD.inset, CARD.inset)
	card:SetClipsChildren(true)
	card.seats, card.pools, card.rulers = {}, {}, {}
	card.name = card:CreateFontString(nil, "OVERLAY")
	UI.TitleFace(card.name, CARD.name)
	card.name:SetJustifyH("LEFT")
	card.name:SetWordWrap(false)
	card.word = UI.Words(card, UI.TextFont(CARD.small), C.dim, { justify = "RIGHT" })
	card.way = card:CreateTexture(nil, "OVERLAY")
	card.way:SetSize(WAY, WAY)
	card.way:Hide()
	-- The colored band behind the head, the line under it and a soft shadow below that (see Band). They're on the hover,
	-- not the card, so they reach its border. Their sublevels put them under the look's art and the top light.
	card.band = f:CreateTexture(nil, "ARTWORK", nil, -4)
	UI.Mipped(card.band, MEDIA .. "HoverBand")
	card.line = f:CreateTexture(nil, "ARTWORK", nil, -2)
	UI.Mipped(card.line, MEDIA .. "HoverBandLine")
	card.drop = f:CreateTexture(nil, "ARTWORK", nil, -3)
	card.drop:SetColorTexture(1, 1, 1)
	card.parts = { card.band, card.line, card.drop }
	f.card = card
	return card
end

-- The head's band: its alpha, the line's alpha and how much whiter it is, the shadow's alpha and height, and the space
-- added below.
local BAND = { top = 0.20, line = 0.9, lift = 0.25, shadow = 0.55, fall = 6, after = 3 }

local function Lifted(r, g, b)
	return r + (1 - r) * BAND.lift, g + (1 - g) * BAND.lift, b + (1 - b) * BAND.lift
end
-- The line's color when the band uses the accent. With a gradient accent, Theme lifts each of its colors.
BAND.lit = Theme.Tone(function() return Lifted(Theme.Accent()) end, Lifted)

-- Shows the head's band, `head` tall, in `color` (a table or Theme.Accent), or hides it with nil. Returns the height
-- it adds below the head.
local function Band(f, head, color)
	local card = f.card
	local parts = card.parts
	f.bandHead = color and head or nil
	if not color then
		for _, t in ipairs(parts) do t:Hide() end
		return 0
	end
	local inL, _, inR = UI.LookHeadSides(f.shyLook or Theme.Look())
	local left, right, top = inL - PLATE.house, PLATE.house - inR, -CARD.inset
	card.band:ClearAllPoints()
	card.band:SetPoint("TOPLEFT", f, "TOPLEFT", left, top)
	card.band:SetPoint("TOPRIGHT", f, "TOPRIGHT", right, top)
	card.band:SetHeight(head)
	card.line:ClearAllPoints()
	card.line:SetPoint("TOPLEFT", f, "TOPLEFT", left, top - head)
	card.line:SetPoint("TOPRIGHT", f, "TOPRIGHT", right, top - head)
	card.line:SetHeight(1)
	-- The theme keeps an accent tint current. A color table may have new values in it, so tint again.
	if color ~= Theme.Accent or card.bandColor ~= color then
		card.bandColor = color
		local lit = BAND.lit
		if color ~= Theme.Accent then
			lit = card.lit or {}
			card.lit = lit
			lit[1], lit[2], lit[3] = Lifted(color[1], color[2], color[3])
		end
		Theme.Tint(card.band, color, BAND.top)
		Theme.Tint(card.line, lit, BAND.line)
	end
	card.drop:ClearAllPoints()
	card.drop:SetPoint("TOPLEFT", f, "TOPLEFT", left, top - head - 1)
	card.drop:SetPoint("TOPRIGHT", f, "TOPRIGHT", right, top - head - 1)
	card.drop:SetHeight(BAND.fall)
	if not card.bandDropSet then
		card.bandDropSet = true
		Shy.Gradient(card.drop, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, BAND.shadow)
	end
	for _, t in ipairs(parts) do t:Show() end
	return BAND.after
end

---------------------------------------------------------------------------
-- The plate (content.plate)
---------------------------------------------------------------------------
-- A unit's hover: a health bar with the level on a tab at its left end and the name on it. The card hangs below, or if
-- there's no body, a line of text does.
--
--   content = { card = true, about =, body = { ... },
--     plate = {
--       title = "Deep Juices",  level = "6",  levelColor =,   -- levelColor colors the tab
--       titleColor = { r, g, b },                       -- default white. Lightened if it's hard to read on the bar
--       crest = "Alliance" | "Horde" | "FFA",           -- a PvP crest before the name
--       rank = "elite" | "rare" | "rareelite" | "boss",  -- an icon on the tab
--       dead = true,                                    -- grey, with an empty bar
--       health = { live = function() return 0 to 1 end, color = { r, g, b } },   -- live may be secret
--       percent = function() return 0 to 100 end,       -- may be secret
--       hurt = function() return 0 or 1 end,            -- the percent's alpha, 0 at full health. May be secret
--       power = function() return now, most, kind end,  -- a thin line at the bottom of the bar. now and most may be
--                                                       -- secret, kind (Enum.PowerType) may not
--       line = "words" | { parts, like a card's key },  -- the line of text, for a plate with no body
--       seat =,                                         -- an icon before that line
--       marks = { seat, ... },                          -- icons at the right end. If a seat has live(frame), it's
--                                                       -- called again and again, and false hides the icon
--       danger = { color =, tab = "+3" },               -- colors the level's tab, with a label under it
--       lit = true,                                     -- a white edge on the tab, for a kept hover
--     } }
-- The hover's frame (f) is the card. The plate is drawn above and left of it, and Place goes by the plate.

PLATE = {
	start = 4, cap = 22, seam = 2,   -- the level's tab: its left edge, its width, and the gap to the bar
	rank = 12,                       -- size of the rank icon
	high = 26,                       -- height of the plate with its frame
	tall = 18, top = 4, point = 8,   -- the bar: height, distance from the plate's top, and room kept free at its right end
	power = 2, groove = 1, sheen = 0.4,   -- the resource line: height, the dark line above it, and its shine's alpha
	reads = 78, far = 50,          -- contrast for white text on the bar, at its left and right end (PlateShade)
	capital = 0.7,                 -- height of capitals per font size
	name = UI.TYPE.body, level = UI.TYPE.body, percent = UI.TYPE.tiny, line = UI.TYPE.small,   -- font sizes
	crest = 16,                    -- height of the PvP crest
	mark = 16, gap = 4, check = 0.2,   -- marks: size, gap, and seconds between calls to `live`
	said = 6,                      -- from the percent to the bar's right end
	caption = 9, row = 11,         -- the line under the plate: font size and line height
	from = 3, short = -1,          -- the card's left and right edge, measured in from the plate's. With PLATE.house, the
	                               -- card's housing lines up with the plate's frame
	hang = 13,                     -- the card's top is this far below the plate's top
	body = 13.5,                   -- the card's content starts at least this low, since the plate covers what's above
	shut = 6,                      -- card height without a body, hidden behind the plate
	rim = 1,                       -- the plate's frame reaches this far past the bar and tab
	house = 3,                     -- every hover's housing reaches this far past its content
	least = 110, most = 264,       -- width of the plate
	mask = 256,                    -- width of the health bar's mask
}
PLATE.at = PLATE.start + PLATE.cap + PLATE.seam   -- where the bar starts
local DEAD_INK = Theme.SIGN.dead          -- color of a dead unit's name and level
local LINE_INK = { 0.78, 0.78, 0.82 }     -- default color of the line under the plate
local CAPTION_CLEAR = 6                   -- room kept free at the end of that line

-- Hides the card's housing under a plate that has no card, without losing each texture's alpha. It scales the alpha by
-- `share` and remembers the original in Veil.own. Hooks follow alphas that the theme sets meanwhile. SetVertexColor and
-- SetGradient count too, since they change the same alpha.
-- Tables by region: share, own (the original alpha) and stands (the alpha now set). `writing` marks our SetAlpha.
local Veil = { share = setmetatable({}, { __mode = "k" }), own = setmetatable({}, { __mode = "k" }),
	stands = setmetatable({}, { __mode = "k" }), writing = false }
function Veil.Write(region, share)
	local a = Veil.own[region] * share
	Veil.stands[region] = a
	Veil.writing = true
	region:SetAlpha(a)
	Veil.writing = false
end
-- Someone else set a region's alpha to `a`, or nil if the call didn't say, so it's read. Setting the alpha it already
-- has changes nothing.
function Veil.Followed(region, a)
	local share = Veil.share[region]
	if Veil.writing or not share then return end
	local secret = issecretvalue(a)
	if not secret and a == nil then
		a = region:GetAlpha()
		secret = issecretvalue(a)
	end
	if secret or type(a) ~= "number" or math.abs(a - Veil.stands[region]) < 0.001 then return end
	Veil.own[region] = a
	Veil.Write(region, share)
end
function Veil.Alpha(region, a) Veil.Followed(region, a) end
function Veil.Color(region, _, _, _, a) Veil.Followed(region, a) end
function Veil.Blend(region) Veil.Followed(region) end
function Veil.Region(region, share)
	local was = Veil.share[region]
	if share >= 1 then
		if was then
			Veil.share[region] = nil
			Veil.Write(region, 1)
		end
		return
	end
	if was == share then return end
	if not was then
		if Veil.own[region] == nil then
			hooksecurefunc(region, "SetAlpha", Veil.Alpha)
			if region.SetVertexColor then hooksecurefunc(region, "SetVertexColor", Veil.Color) end
			if region.SetGradient then hooksecurefunc(region, "SetGradient", Veil.Blend) end
		end
		local a = region:GetAlpha()
		Veil.own[region] = (issecretvalue(a) or type(a) ~= "number") and 1 or a
	end
	Veil.share[region] = share
	Veil.Write(region, share)
end
-- `share` is 1 to show the housing, 0 to hide it.
local function House(f, share)
	for _, region in ipairs(f.shyHousing) do Veil.Region(region, share) end
	Veil.Region(f.wash, share)
end

function PlateOff(f)
	f.plateOn, f.plateBox = false, nil
	if f.plate then f.plate:Hide() end
	House(f, 1)
	f:SetClampRectInsets(-PLATE.house, PLATE.house, PLATE.house, -PLATE.house)
end

-- Lines up the visible marks at the plate's right end and widens its frame to hold them. Returns the width they take.
local function PlateMarks(plate)
	local x = 0
	for _, slot in ipairs(plate.slots) do
		local seat = slot.seat
		local frame = seat and slot.seats[SCRATCH.SeatKey(seat.key, PLATE.mark)]
		local shown = frame ~= nil
		if shown and seat.live then
			-- pcall because the caller's functions can error once the unit is gone. The mark then stays as it was.
			local ok, there = pcall(seat.live, frame)
			if ok then slot.there = there ~= false end
			shown = slot.there == true
		end
		slot:SetShown(shown)
		if shown then
			x = x + PLATE.gap
			slot:ClearAllPoints()
			slot:SetPoint("LEFT", plate.tip, "RIGHT", x, 0)
			-- A seat can set frame.after, extra room for something beside its icon like a count.
			x = x + PLATE.mark + (frame.after or 0)
		end
	end
	if x > 0 then x = x + PLATE.gap end
	if x ~= plate.held then
		plate.held = x
		local out = plate.out
		plate.area:SetPoint("BOTTOMRIGHT", plate.bar, "BOTTOMRIGHT", out[3] + x, -out[4])
		plate.groove:SetShown(x > 0)
		plate.seam:SetShown(x > 0)
	end
	plate.reach:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", x, 0)
	return x
end

-- These run every frame, each in a pcall (bar.Feed). The values can be secret, so they go straight to the widget.
local function FeedValue(bar) bar:SetValue(bar.live()) end
local function FeedPercent(bar) bar.said:SetFormattedText("%.0f%%", bar.percent()) end
local function FeedHurt(bar) bar.said:SetAlpha(bar.hurt()) end

local function FeedPower(power, of)
	local now, most, kind = of()
	power:SetMinMaxValues(0, most)
	power:SetValue(now)
	if kind ~= power.kind and not issecretvalue(kind) then
		power.kind = kind
		power:GetStatusBarTexture():SetVertexColor(Theme.Power(kind))
	end
end

-- Settings for the shade that darkens the health bar so white text is readable on it. Its color is a dark version of
-- the bar's (Theme.Deep at `sink`, times `ink`). A bar with a secret color gets a black shade with the `blind` alphas.
local SHADE = { ink = 0.55, sink = 100, blind = 0.45, blindFar = 0.25 }

-- Colors the health bar and its shade. The shade is a gradient, darkest on the left under the name, and only as dark as
-- the color needs. It spans the whole bar but is clipped where the health ends (plate.window), so it works with secret
-- health.
local function PlateShade(plate, color)
	local fill, shade, of = plate.bar:GetStatusBarTexture(), plate.shade, plate.shaded
	local r, g, b
	if type(color) == "function" then r, g, b = color() else r, g, b = color[1], color[2], color[3] end
	if issecretvalue(r) or issecretvalue(g) or issecretvalue(b) or type(r) ~= "number" then
		plate.fr = nil
		UI.Tint(fill, color)
		Shy.Gradient(shade, "HORIZONTAL", 0, 0, 0, SHADE.blind, 0, 0, 0, SHADE.blindFar)
		shade:Show()
		return
	end
	if r == plate.fr and g == plate.fg and b == plate.fb then return end
	plate.fr, plate.fg, plate.fb = r, g, b
	UI.Tint(fill, color)
	local ir, ig, ib = Theme.Deep(r, g, b, SHADE.sink)
	ir, ig, ib = ir * SHADE.ink, ig * SHADE.ink, ib * SHADE.ink
	of[1], of[2], of[3] = ir, ig, ib
	of.near, of.far = Theme.Veil(r, g, b, ir, ig, ib, PLATE.reads), Theme.Veil(r, g, b, ir, ig, ib, PLATE.far)
	shade:SetShown(of.near > 0)
	Shy.Gradient(shade, "HORIZONTAL", ir, ig, ib, of.near, ir, ig, ib, of.far)
end

-- Returns the shaded bar's color at `t`, from 0 at its left end to 1 at its right. nil if the bar's color is secret.
local function PlateGround(plate, t)
	local r, g, b, of = plate.fr, plate.fg, plate.fb, plate.shaded
	if not r then return nil end
	local a = of.near + (of.far - of.near) * math.max(0, math.min(1, t))
	return r + (of[1] - r) * a, g + (of[2] - g) * a, b + (of[3] - b) * a
end

-- Fills in the level's tab, which looks like the one on nameplates (UI.LEVEL_TAB).
local function PlateCap(plate, about, dead)
	local danger = about.danger
	local r, g, b = UI.LevelTabFace(plate.capFace, (dead and DEAD_INK) or about.levelColor or (danger and danger.color) or nil)
	local face = plate.capColor or {}
	face[1], face[2], face[3] = r, g, b
	plate.capColor = face
	plate.level:SetText(about.level or "")
	UI.Ink(plate.level, WHITE)
	Theme.Centre(plate.level, plate.cap)
	plate.rankMark = UI.LevelTabMark(plate.rank, not dead and about.rank or nil)
end

PLATE.Watch = Shy.Clocked("hover: a unit's marks", function(self, elapsed)
	self.since = (self.since or 0) + elapsed
	if self.since < PLATE.check then return end
	self.since = 0
	PlateMarks(self)
end)

local function NewPlate(f)
	local plate = CreateFrame("Frame", nil, f)
	plate:SetFrameLevel(f:GetFrameLevel() + 6)
	plate.slots = {}
	-- As wide as the plate and its marks, for things that open beside it.
	plate.reach = CreateFrame("Frame", nil, plate)
	plate.reach:SetPoint("TOPLEFT")
	plate.reach:SetPoint("BOTTOMRIGHT")
	plate:SetScript("OnUpdate", PLATE.Watch)
	plate.tip = plate:CreateTexture(nil, "BACKGROUND")
	UI.Mipped(plate.tip, MEDIA .. "HoverPlaqueEnd")
	plate.tip:SetSize(PLATE.point, PLATE.tall)
	plate.tip:SetPoint("TOPRIGHT", 0, -PLATE.top)
	plate.mid = plate:CreateTexture(nil, "BACKGROUND")
	UI.Mipped(plate.mid, MEDIA .. "HoverPlaqueMid")
	plate.mid:SetPoint("TOPLEFT", PLATE.at, -PLATE.top)
	plate.mid:SetPoint("BOTTOMRIGHT", plate.tip, "BOTTOMLEFT")
	-- `mid` and `tip` aren't visible. Other pieces are anchored to them.
	plate.mid:SetAlpha(0)
	plate.tip:SetAlpha(0)
	-- The level's tab.
	local cap = CreateFrame("Frame", nil, plate)
	cap:SetPoint("TOPLEFT", PLATE.start, -PLATE.top)
	cap:SetSize(PLATE.cap, PLATE.tall)
	plate.cap = cap
	plate.capFace = cap:CreateTexture(nil, "ARTWORK")
	plate.capFace:SetAllPoints()
	plate.capFace:SetColorTexture(1, 1, 1, 1)
	-- The health bar.
	local bar = CreateFrame("StatusBar", nil, plate)
	bar:SetPoint("TOPLEFT", PLATE.at, -PLATE.top)
	bar:SetPoint("BOTTOMRIGHT", plate, "TOPRIGHT", 0, -(PLATE.top + PLATE.tall))
	Shy.Skin.HatchBar(bar)
	bar:SetMinMaxValues(0, 1)
	-- The frame around the tab and the bar, in the look's smaller border. It sits under them.
	local area = CreateFrame("Frame", nil, plate)
	area:SetPoint("TOPLEFT", cap, "TOPLEFT", -PLATE.rim, PLATE.rim)
	area:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", PLATE.rim, -PLATE.rim)
	area:SetFrameLevel(plate:GetFrameLevel())
	bar:SetFrameLevel(area:GetFrameLevel() + 1)
	cap:SetFrameLevel(area:GetFrameLevel() + 1)
	UI.Panel(area, { hud = true, mini = true, tip = true, brackets = false, line = false, fill = C.tip })
	plate.area = area
	plate.out = { PLATE.rim, PLATE.rim, PLATE.rim, PLATE.rim }   -- how far it reaches past them (PlateFrame)
	-- The divider between the bar and the marks: a dark line and a light one.
	local seams = CreateFrame("Frame", nil, plate)
	seams:SetAllPoints(bar)
	seams:SetFrameLevel(bar:GetFrameLevel() + 1)
	plate.groove = seams:CreateTexture(nil, "OVERLAY")
	plate.groove:SetColorTexture(0, 0, 0, 0.6)
	plate.groove:SetPoint("TOPLEFT", bar, "TOPRIGHT", 0, 0)
	plate.groove:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, 0)
	plate.seam = seams:CreateTexture(nil, "OVERLAY", nil, 1)
	plate.seam:SetColorTexture(1, 1, 1, 1)
	plate.seam:SetPoint("TOPLEFT", plate.groove, "TOPRIGHT")
	plate.seam:SetPoint("BOTTOMRIGHT", plate.groove, "BOTTOMRIGHT", 1, 0)
	plate.groove:Hide()
	plate.seam:Hide()
	-- The divider between the tab and the bar: a light line, then a dark one.
	plate.capSeam = seams:CreateTexture(nil, "OVERLAY", nil, 1)
	plate.capSeam:SetColorTexture(1, 1, 1, 1)
	plate.capSeam:SetPoint("TOPLEFT", cap, "TOPRIGHT")
	plate.capSeam:SetPoint("BOTTOMRIGHT", cap, "BOTTOMRIGHT", 1, 0)
	plate.capGroove = seams:CreateTexture(nil, "OVERLAY")
	plate.capGroove:SetColorTexture(0, 0, 0, 0.6)
	plate.capGroove:SetPoint("TOPLEFT", plate.capSeam, "TOPRIGHT")
	plate.capGroove:SetPoint("BOTTOMRIGHT", plate.capSeam, "BOTTOMRIGHT", 1, 0)
	bar.mask = bar:CreateMaskTexture()
	UI.Mipped(bar.mask, MEDIA .. "HoverPlaqueMid", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	bar.mask:SetSize(PLATE.mask, PLATE.tall)
	bar.mask:SetPoint("RIGHT", bar, "RIGHT")
	bar:GetStatusBarTexture():AddMaskTexture(bar.mask)
	plate.bar = bar
	-- The shade (PlateShade) is as long as the bar. The window clips it where the health ends, and above the resource line.
	local window = CreateFrame("Frame", nil, bar)
	window:EnableMouse(false)
	window:SetClipsChildren(true)
	window:SetPoint("TOPLEFT", bar, "TOPLEFT")
	window:SetPoint("BOTTOMRIGHT", bar:GetStatusBarTexture(), "BOTTOMRIGHT")
	plate.shade = window:CreateTexture(nil, "ARTWORK")
	plate.shade:SetPoint("TOPLEFT", bar, "TOPLEFT")
	plate.shade:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
	plate.shade:SetColorTexture(1, 1, 1, 1)
	plate.shade:Hide()
	plate.window, plate.shaded, plate.ink = window, { 0, 0, 0, near = 0, far = 0 }, {}
	-- The resource line at the bottom of the bar.
	local power = CreateFrame("StatusBar", nil, bar)
	power:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
	power:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
	power:SetHeight(PLATE.power)
	power:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	power:SetMinMaxValues(0, 1)
	local groove = power:CreateTexture(nil, "BACKGROUND")
	groove:SetAllPoints()
	groove:SetColorTexture(0, 0, 0, 0.85)
	local hairline = power:CreateTexture(nil, "OVERLAY")
	hairline:SetPoint("BOTTOMLEFT", power, "TOPLEFT")
	hairline:SetPoint("BOTTOMRIGHT", power, "TOPRIGHT")
	hairline:SetHeight(PLATE.groove)
	hairline:SetColorTexture(0, 0, 0, 0.85)
	local sheen = power:CreateTexture(nil, "ARTWORK", nil, 1)
	sheen:SetPoint("TOPLEFT", power:GetStatusBarTexture(), "TOPLEFT")
	sheen:SetPoint("BOTTOMRIGHT", power:GetStatusBarTexture(), "RIGHT")
	sheen:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(sheen, "VERTICAL", 1, 1, 1, 0, 1, 1, 1, PLATE.sheen)
	power:Hide()
	plate.power = power
	local top = CreateFrame("Frame", nil, plate)
	top:SetAllPoints()
	top:SetFrameLevel(bar:GetFrameLevel() + 2)
	-- The rank icon, on the tab's top left corner.
	plate.rank = top:CreateTexture(nil, "OVERLAY", nil, 4)
	UI.Mipped(plate.rank, UI.LEVEL_TAB.glyphs)
	plate.rank:SetSize(PLATE.rank, PLATE.rank)
	plate.rank:SetPoint("CENTER", cap, "TOPLEFT", 1, -1)
	plate.rank:Hide()
	plate.level = Words(top, PLATE.level, WHITE, true)
	plate.level:SetJustifyH("CENTER")
	plate.level:SetPoint("CENTER", cap, "CENTER", 0, 0)
	plate.name = Words(top, PLATE.name, WHITE, true)
	plate.name:SetWordWrap(false)
	plate.crest = top:CreateTexture(nil, "ARTWORK", nil, 2)
	plate.crest:SetPoint("LEFT", plate, "TOPLEFT", PLATE.at + 4, -(PLATE.top + PLATE.tall / 2))
	plate.crest:Hide()
	bar.said = UI.Words(top, UI.NameFont(PLATE.percent), WHITE)
	bar.said:SetPoint("RIGHT", bar, "RIGHT", -PLATE.said, UI.NameLift(PLATE.percent))
	-- pcall because the caller's functions can error once the unit is gone. The last values then stay.
	bar.Feed = function(self)
		if self.live then pcall(FeedValue, self) end
		if self.percent then pcall(FeedPercent, self) end
		if self.hurt then pcall(FeedHurt, self) end
		if self.powerOf then pcall(FeedPower, plate.power, self.powerOf) end
	end
	bar:SetScript("OnUpdate", Shy.Clocked("hover: a unit's health", bar.Feed))
	-- danger.tab, the small label under the level's tab.
	plate.tabEdge = top:CreateTexture(nil, "OVERLAY", nil, 1)
	UI.Paint(plate.tabEdge, C.track)
	plate.tab = top:CreateTexture(nil, "OVERLAY", nil, 2)
	plate.tabText = top:CreateFontString(nil, "OVERLAY", nil, 3)
	plate.tabText:SetFontObject(UI.NameFont(PLATE.percent))
	plate.tabText:SetTextColor(1, 1, 1)
	plate.tabText:SetPoint("TOP", cap, "BOTTOM", 0, -2)
	plate.tab:SetPoint("TOPLEFT", plate.tabText, "TOPLEFT", -2.5, 1)
	plate.tab:SetPoint("BOTTOMRIGHT", plate.tabText, "BOTTOMRIGHT", 2.5, -1)
	plate.tabEdge:SetPoint("TOPLEFT", plate.tab, "TOPLEFT", -1, 1)
	plate.tabEdge:SetPoint("BOTTOMRIGHT", plate.tab, "BOTTOMRIGHT", 1, -1)
	-- The line of text under a plate that has no card, with a soft shade behind it.
	plate.under = CreateFrame("Frame", nil, plate)
	plate.under:SetAllPoints()
	plate.under.pools, plate.under.rulers = {}, {}
	local shaded = CreateFrame("Frame", nil, plate.under)
	shaded:SetAllPoints()
	shaded:SetFrameLevel(plate:GetFrameLevel() - 1)
	plate.pool = UI.WordShade(shaded)
	plate.pool:Hide()
	f.plate = plate
	return plate
end

-- Fits the plate's frame to the look: a look with a wide border reaches further out, so the bar keeps its size. Clearing
-- plate.held makes PlateMarks place its end again.
local function PlateFrame(plate)
	local h = plate.area.shyLook
	local l, t, r, b = 0, 0, 0, 0
	if h then l, t, r, b = UI.LookBorder(h) end
	local rim = PLATE.rim
	l, t, r, b = math.max(rim, l), math.max(rim, t), math.max(rim, r), math.max(rim, b)
	-- Cuts the tab's corners to match the frame's.
	UI.LevelTabCut(plate.capFace, plate.cap, h and UI.LookCut(h) or 0)
	local out = plate.out
	if out[1] == l and out[2] == t and out[3] == r and out[4] == b then return end
	out[1], out[2], out[3], out[4] = l, t, r, b
	plate.area:ClearAllPoints()
	plate.area:SetPoint("TOPLEFT", plate.cap, "TOPLEFT", -l, t)
	plate.area:SetPoint("BOTTOMRIGHT", plate.bar, "BOTTOMRIGHT", r, -b)
	plate.held = nil
end

-- Lays out the plate over a card `wide` across. Returns the width the card should be.
local function Plate(f, about, wide)
	local plate = f.plate or NewPlate(f)
	PlateFrame(plate)

	local bar = plate.bar
	f.plateOn = true
	if f.tab then f.tab:Hide() end
	plate:Show()
	f.light:SetAlpha(0)
	local after = (about.percent and 30 or 6) + PLATE.point + 2   -- room right of the name
	local lead = PLATE.at + 6                                     -- where the name starts, after a crest
	local crest = about.crest
	local cw, ch = UI.Crest(plate.crest, crest, PLATE.crest)
	if crest then lead = PLATE.at + 4 + cw + 3 end
	local dead = about.dead == true
	-- The text is centered on the bar, or on what's left of it above a resource line.
	local powered = not dead and about.power ~= nil
	local foot = powered and (PLATE.groove + PLATE.power) or 0
	local middle = -(PLATE.top + (PLATE.tall - foot) / 2)
	-- The crest is centered the same way, and rounded to a screen pixel to keep it sharp.
	if crest then
		local per = UI.Per(plate) or 1
		local floor = math.floor
		plate.crest:ClearAllPoints()
		plate.crest:SetPoint("TOPLEFT", plate, "TOPLEFT", floor((PLATE.at + 4) * per + 0.5) / per,
			floor((middle + ch / 2) * per + 0.5) / per)
	end
	plate.name:ClearAllPoints()
	plate.name:SetPoint("LEFT", plate, "TOPLEFT", lead, middle + UI.TitleLift(PLATE.name))
	plate.name:SetWidth(0)
	plate.name:SetText(about.title or "")
	-- The percent is smaller, so it's moved down to share the name's baseline.
	bar.said:ClearAllPoints()
	bar.said:SetPoint("RIGHT", plate, "TOPRIGHT", -PLATE.said,
		middle - (PLATE.name - PLATE.percent) * PLATE.capital / 2 + UI.NameLift(PLATE.percent))
	-- `long` is the plate's width: enough for the name, and later for the line under it and the card.
	local named = plate.name:GetStringWidth()
	local long = math.max(PLATE.least, lead + named + after)
	-- The line under the plate, in capitals. It breaks at its dots ("Night Elf Rogue" over the guild) and widens the
	-- plate only for a part that doesn't fit, up to PLATE.most.
	local under = plate.under
	SCRATCH.BeginPools(under)
	local x = PLATE.at + 3
	if about.seat then
		Lead(under, about, x, PLATE.high - 1.5)
		x = x + CARD.lead + 3
	end
	local lines, said = 0, 0   -- how many lines, and the width of the widest
	local from = about.seat and x or lead
	if about.line then
		local parts = about.line
		if type(parts) == "string" then
			local one = SCRATCH.one
			one[1].text, one[1].color, one[1].arrow = parts, nil, nil
			parts = one
		end
		local caps, capsPool = plate.caps, plate.capsPool
		if not caps then
			caps, capsPool = {}, {}
			plate.caps, plate.capsPool = caps, capsPool
		end
		for i = 1, #parts do
			local part = parts[i]
			local cap = capsPool[i]
			if not cap then
				cap = {}
				capsPool[i] = cap
			end
			caps[i] = cap
			cap.text, cap.color, cap.arrow = Caps(part.text or ""), part.color or LINE_INK, part.arrow
		end
		for i = #parts + 1, #caps do caps[i] = nil end
		local clear = PLATE.point + CAPTION_CLEAR
		local joined = Joined(caps)
		if #joined == 1 then
			local text, ink = joined[1].text, joined[1].color
			long = math.max(long, from + Broken.Pieces(text, under, PLATE.caption, "lined") + clear)
			local room = math.min(PLATE.most, math.ceil(long)) - from - clear
			local one = plate.caption or { {} }
			plate.caption = one
			-- Drawn with more room than it was packed for, and the plate widened to match. Otherwise a tiny measuring
			-- difference could cut off a line that fits.
			for i, line in ipairs((Broken.Pack(room))) do
				one[1].text, one[1].color = line, ink
				said = math.max(said, Phrase(under, one, PLATE.caption, from, PLATE.high + 0.5 + (i - 1) * PLATE.row,
					PLATE.most - clear - from, "lined"))
				lines = i
			end
			long = math.max(long, from + said + clear)
		else
			-- Parts with an arrow between them stay on one line.
			said = Phrase(under, caps, PLATE.caption, from, PLATE.high + 0.5, PLATE.most - clear - from, "lined")
			long = math.max(long, from + said + clear)
			lines = 1
		end
	end
	SCRATCH.EndPools(under)
	-- The shade behind the line, so it's readable over the world. It reaches as far below the letters and past their ends
	-- as the gap between them and the plate. Its top is hidden under the plate.
	local pool = plate.pool
	pool:SetShown(lines > 0)
	if lines > 0 then
		local ruler = under.rulers[RulerKey(PLATE.caption, "lined")]
		local top, foot
		if ruler then top, foot = Theme.Capitals(ruler) end
		top, foot = top or 2, foot or PLATE.caption
		local y = PLATE.high + 0.5
		local frame = PLATE.top + PLATE.tall + plate.out[4]
		local gap = math.max(1, y + top - frame) + UI.WORD_SHADE.fade / 2
		local start = about.seat and PLATE.at + 3 or from
		pool:ClearAllPoints()
		pool:SetPoint("TOPLEFT", plate, "TOPLEFT", start - gap, -(frame - UI.WORD_SHADE.fade))
		pool:SetPoint("BOTTOMRIGHT", plate, "TOPLEFT", from + said + gap, -(y + (lines - 1) * PLATE.row + foot + gap))
	end
	long = math.max(math.min(PLATE.most, math.ceil(long)), wide + 4 + PLATE.from + PLATE.short)
	plate.name:SetWidth(long - lead - after)
	plate:SetSize(long, PLATE.high)
	plate:ClearAllPoints()
	plate:SetPoint("TOPLEFT", f, "TOPLEFT", -PLATE.from, PLATE.hang)
	local health = about.health or SCRATCH.empty
	bar.live, bar.percent = (not dead) and health.live or nil, (not dead) and about.percent or nil
	bar.hurt = (not dead) and about.hurt or nil
	if not bar.hurt then bar.said:SetAlpha(1) end
	bar.powerOf = powered and about.power or nil
	plate.power.kind = nil
	plate.power:SetShown(powered)
	-- Keeps the shade off the resource line.
	if plate.powered ~= powered then
		plate.powered = powered
		plate.window:SetPoint("BOTTOMRIGHT", bar:GetStatusBarTexture(), "BOTTOMRIGHT", 0, powered and (PLATE.power + PLATE.groove) or 0)
	end
	PlateShade(plate, health.color or C.good)
	-- A titleColor is moved toward white until it's readable at the name's right end, where the shade is lightest.
	local ink = dead and DEAD_INK or about.titleColor or WHITE
	if ink ~= WHITE and ink ~= DEAD_INK and type(ink) == "table" and plate.fr then
		local start = PLATE.at
		local ends = lead + math.min(named, long - lead - after)
		local gr, gg, gb = PlateGround(plate, (ends - start) / (long - start))
		local own = plate.ink
		own[1], own[2], own[3] = Theme.Readable(ink[1], ink[2], ink[3], gr, gg, gb, Theme.LC_LARGE, 1, 1, 1)
		ink = own
	end
	UI.Ink(plate.name, ink)
	if dead then bar:SetValue(0) elseif not health.live then bar:SetValue(1) end
	bar.said:SetShown(bar.percent ~= nil and not dead)
	bar.said:SetText("")
	bar:Feed()
	local danger = about.danger
	UI.Tint(plate.seam, Theme.skin.metal, 0.55)
	UI.Tint(plate.capSeam, about.lit and WHITE or Theme.skin.metal, about.lit and 1 or 0.55)
	PlateCap(plate, about, dead)
	local tab = danger and danger.tab
	plate.tab:SetShown(tab ~= nil)
	plate.tabEdge:SetShown(tab ~= nil)
	plate.tabText:SetShown(tab ~= nil)
	if tab then
		plate.tabText:SetText(tab)
		plate.tab:SetColorTexture(danger.color[1], danger.color[2], danger.color[3], 1)
		UI.FaceInk(plate.tabText, plate, danger.color, WHITE)
	end
	local marks = about.marks or SCRATCH.empty
	for index = 1, math.max(#marks, #plate.slots) do
		local slot = plate.slots[index]
		if not slot then
			slot = CreateFrame("Frame", nil, plate)
			slot:SetSize(PLATE.mark, PLATE.mark)
			slot.seats = {}
			plate.slots[index] = slot
		end
		slot.seat, slot.there = marks[index], nil
		Seat(slot, marks[index], PLATE.mark, "CENTER", slot, "CENTER", 0, 0)
	end
	local past = PlateMarks(plate)
	-- Place and the screen clamp go by the plate, not the card.
	local card = long - PLATE.from - PLATE.short
	local box = f.plateKept or {}
	f.plateKept, f.plateBox = box, box
	box.wide = long + past
	f:SetClampRectInsets(-PLATE.from, math.max(PLATE.house, PLATE.short + past), PLATE.hang, -PLATE.house)
	return card - 4
end

local BARE = {}   -- content without extras, for no foot
-- Sets the hover's size and foot after the card is laid out, or when its last layout is reused.
local function CardState(f, content, asked, blocks, plate, wide, tall)
	f.width = wide + 4
	-- Content turned into a card (Said) has no `about`. Leave f.about alone then, since a caller may use it.
	if not asked then f.about = content.about end
	-- A plate with no body has no card, only a small strip hidden behind it.
	local card = not plate or #blocks > 0
	f.tall = (card and tall or PLATE.shut) + 4
	f:SetWidth(wide + 4)
	-- Keep the band's shadow inside the card.
	local head = f.bandHead
	if head then
		local room = f.tall - 2 * CARD.inset - head - 1
		f.card.drop:SetShown(room >= 1)
		if room >= 1 then f.card.drop:SetHeight(math.min(BAND.fall, room)) end
	end
	Foot(f, card and content or BARE, wide + 4)
	Stand(f)
	-- Under a plate, show either the card's housing or the line of text.
	if f.plateOn and f.plate then
		House(f, card and 1 or 0)
		f.plate.under:SetAlpha(card and 0 or 1)
	end
end

-- Lays out card content and returns its height. When Said made `content`, `asked` is what the caller passed in: that goes
-- in f.content, and what's drawn in f.said.
function Card(f, content, width, asked)
	local card = f.card or NewCard(f)
	Dress(f, content)
	f.content, f.said = asked or content, content
	card:Show()
	local blocks = content.body or SCRATCH.empty
	local plate = content.plate
	-- Skip the layout if this frame already shows the same `fixed` content. Pool.Same checks that a pooled table hasn't
	-- been reused for another card.
	local laid = f.laid
	if content.fixed and not plate and not content.way and laid and laid.content == content and Shy.Pool.Same(content, laid.turn)
		and laid.width == width and laid.stamp == laidStamp then
		CardState(f, content, asked, blocks, nil, laid.wide, laid.tall)
		return f.tall
	end
	local most = content.most or CARD.most
	SCRATCH.BeginPools(card)

	-- The head: icon, title, key line.
	local x = CARD.side
	local keyed = content.key ~= nil and content.key ~= ""
	local seat = Seat(card, content.seat, CARD.slot, "TOPLEFT", card, "TOPLEFT", CARD.top, -CARD.top)
	if seat then x = CARD.top + CARD.slot + CARD.gap end
	local head, wide, nameTop = 0, 0, 0
	local way = content.title and content.way or nil
	card.name:SetShown(content.title ~= nil)
	card.word:SetShown(content.title ~= nil and content.kind ~= nil)
	card.way:Hide()          -- HoverUpdate shows it once there's a direction
	if content.title then
		head = (seat or keyed) and (CARD.top * 2 + CARD.slot) or 23
		local kind = content.kind and Caps(content.kind) or ""
		local kindWide = kind ~= "" and (Measure(card, CARD.small, nil, kind) + 10) or 0
		-- HoverUpdate puts the distance where the kind word is, so leave room for the widest one.
		if way and way.says then kindWide = math.max(kindWide, Measure(card, CARD.small, nil, WAY_WIDEST) + 10) end
		if way and way.arrow then kindWide = kindWide + WAY + 4 end
		if f.stays then kindWide = kindWide + 13 end   -- room for the close button
		local room = most - x - CARD.right
		card.name:SetWidth(0)
		card.name:SetText(content.title)
		InkLit(card.name, content.titleColor or WHITE)
		-- Apply the outline before measuring, since it makes the title wider.
		Theme.LetterNow(card.name)
		local name = math.min(card.name:GetStringWidth(), room - kindWide)
		card.name:SetWidth(name)
		card.name:ClearAllPoints()
		nameTop = keyed and 3.5 or (head - CARD.name - 2) / 2
		card.name:SetPoint("TOPLEFT", card, "TOPLEFT", x, -nameTop)
		local key = keyed and Phrase(card, content.key, CARD.key, x, 18.5, room) or 0
		wide = x + math.max(name, key) + CARD.right
		wide = math.max(wide, x + name + kindWide + CARD.right)
		card.word:SetText(kind)
	end

	for _, block in ipairs(blocks) do wide = math.max(wide, Natural(card, block)) end
	wide = math.min(most, math.ceil(wide))
	if content.least then wide = math.max(wide, math.min(most, content.least)) end
	if plate then
		wide = math.max(wide, Plate(f, plate, wide))
		-- The same space above the text as below it, between the plate and the card's border.
		local _, _, _, inner = UI.LookInside(f.shyLook or Theme.Look())
		local under = CARD.side + CARD.inset + PLATE.house - inner
		head = math.max(PLATE.body, PLATE.high - PLATE.hang - CARD.inset + under - CAPTION.above)
	end
	local right = wide - CARD.side - (f.stays and 13 or 0)
	if way and way.arrow then
		UI.Mipped(card.way, way.arrow)
		UI.Tint(card.way, C.hot)
		card.way:ClearAllPoints()
		card.way:SetPoint("TOPRIGHT", card, "TOPLEFT", right, -math.floor((head - WAY) / 2))
		right = right - WAY - 4
	end
	card.word:ClearAllPoints()
	card.word:SetPoint("RIGHT", card, "TOPLEFT", right, -(nameTop + (CARD.name + 2) / 2))
	local banded = content.title ~= nil and not plate and #blocks > 0
	local tint = banded and (content.light or Theme.Accent) or nil
	-- Run Blocks even with no blocks. It hides the model, story and picture left from the last content.
	local tall = Blocks(card, blocks, head + Band(f, head, tint), wide)
	SCRATCH.EndPools(card)
	laid = laid or {}
	f.laid = laid
	laid.content, laid.turn, laid.width, laid.stamp = content, Shy.Pool.Turn(content), width, laidStamp
	laid.wide, laid.tall = wide, tall
	CardState(f, content, asked, blocks, plate, wide, tall)
	return f.tall
end

-- A strip longer than this, with no title, is shown as body text. As a title it would be cut off.
local NAME_MOST = 40

-- Returns body block `bn` of the buffer, emptied.
function SCRATCH.SaidBlock(buf, bn)
	local b = buf.blocks[bn]
	if not b then
		b = {}
		buf.blocks[bn] = b
	else
		b.text, b.color, b.title, b.story, b.most, b.at, b.rows, b.bar = nil, nil, nil, nil, nil, nil, nil, nil
	end
	buf.body[bn] = b
	return b
end

-- Turns the simpler content from the file header into card content. strip and note become the word at the right of the
-- head, sub the line under the title, and dial the arrow and distance. Without a title, strip becomes the title.
-- `width` is the most it may be wide. Returns a table kept on `f` and refilled each time.
local function Said(f, content, width)
	local buf = f.saidBuf
	if not buf then
		local wayBuf = {}
		wayBuf.yardSays = function()
			local dial = wayBuf.dial
			local yards = dial and (type(dial.yards) == "function" and dial.yards() or dial.yards)
			return yards and (yards >= 1000 and ("%.1fk yd"):format(yards / 1000) or ("%d yd"):format(math.floor(yards + 0.5))) or nil
		end
		buf = { card = true, body = {}, keyBuf = { {} }, wayBuf = wayBuf, blocks = {} }
		f.saidBuf = buf
	end
	buf.seat, buf.light, buf.pulse, buf.edge, buf.wash, buf.tab = content.seat, content.light, content.pulse, content.edge, content.wash, content.tab
	buf.extras = content.extras
	buf.most = math.max(CARD.most, (width or WIDTH) - 4)
	buf.title, buf.titleColor, buf.kind, buf.key, buf.way = nil, nil, nil, nil, nil
	local body, bn, nextBlock = buf.body, 0, SCRATCH.SaidBlock
	local strip = content.strip ~= "" and content.strip or nil
	local note = content.note ~= "" and content.note or nil
	if content.title then
		buf.title, buf.titleColor = content.title, content.titleColor
		buf.kind = strip and note and (strip .. "  \194\183  " .. note) or strip or note
		if content.sub and content.sub ~= "" then
			local kp = buf.keyBuf[1]
			kp.text, kp.color = content.sub, content.subHot and C.hot or C.dim
			buf.key = buf.keyBuf
		end
		local dial = content.dial
		if dial and not dial.seated then
			local wayBuf = buf.wayBuf
			wayBuf.dial, wayBuf.arrow, wayBuf.turn = dial, dial.arrow, dial.turn
			wayBuf.says = dial.says or (dial.yards and wayBuf.yardSays or nil)
			buf.way = wayBuf
		end
	elseif strip and #UI.PlainText(strip) <= NAME_MOST then
		buf.title, buf.titleColor, buf.kind = strip, content.color, note
	elseif strip then
		bn = bn + 1
		local b = nextBlock(buf, bn)
		b.text, b.color = strip, content.color
	end
	if content.text and content.text ~= "" then
		bn = bn + 1
		local b = nextBlock(buf, bn)
		b.text, b.color = content.text, content.textColor
	end
	local sections = content.sections
	if sections then
		for i = 1, #sections do
			local section = sections[i]
			if section.story then
				bn = bn + 1
				local b = nextBlock(buf, bn)
				b.title, b.story, b.most, b.at = section.title, section.story, section.most, section.at
			elseif section.title or (section.rows and #section.rows > 0) then
				bn = bn + 1
				local b = nextBlock(buf, bn)
				b.title, b.rows = section.title, section.rows or SCRATCH.empty
			end
			if section.words and section.words ~= "" then
				bn = bn + 1
				local b = nextBlock(buf, bn)
				b.text = section.words
			end
			if section.more and section.more ~= "" then
				bn = bn + 1
				local b = nextBlock(buf, bn)
				b.text, b.color = section.more, C.dim
			end
			if section.bar then
				bn = bn + 1
				local b = nextBlock(buf, bn)
				b.bar = section.bar
			end
		end
	end
	for i = bn + 1, #body do body[i] = nil end
	return buf
end

-- Lays out any content and returns its height.
local function Fill(f, content, width)
	if content.card then return Card(f, content, width) end
	return Card(f, Said(f, content, width), width, content)
end

---------------------------------------------------------------------------
-- Placement
---------------------------------------------------------------------------

local OFF = 14               -- distance from the cursor's tip
local UNDER = 30             -- the same when the hover is below, to clear the cursor's picture
-- Places a side = "CURSOR" hover up and right of the cursor, or left or below near the screen's edges, so it never
-- covers what you point at. Runs every frame.
function AtCursor(f)
	local scale = f:GetEffectiveScale()
	local x, y = GetCursorPosition()
	x, y = x / scale, y / scale
	local screen = UIParent:GetEffectiveScale() / scale
	local right = x + OFF + f:GetWidth() <= (UIParent:GetWidth() or 0) * screen
	local up = y + OFF + f:GetHeight() <= (UIParent:GetHeight() or 0) * screen
	local point = up and (right and "BOTTOMLEFT" or "BOTTOMRIGHT") or (right and "TOPLEFT" or "TOPRIGHT")
	x = right and x + OFF or x - OFF
	y = up and y + OFF or y - (right and UNDER or OFF)
	if f.cursorAt == point and f.cursorX == x and f.cursorY == y then return end
	f.cursorAt, f.cursorX, f.cursorY = point, x, y
	f:ClearAllPoints()
	f:SetPoint(point, UIParent, "BOTTOMLEFT", x, y)
end

local staying = {}           -- Hover.Stay frames by id

-- Returns left, bottom, right, top in UIParent's units, or nil if the frame can't be measured.
local function Rect(frame)
	local l, b, w, h = frame:GetRect()
	if not (l and b and w and h) or issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h) then return nil end
	local s = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return l * s, b * s, (l + w) * s, (b + h) * s
end

-- Moves a hover that would overlap a Stay card below it, or above if there's no room or side is "TOP". l, b, r, t is
-- where it would be. The edge next to its owner stays lined up. `ratio` is the hover's scale.
local function Slot(f, side, ratio, l, b, r, t)
	local tall, room = t - b, UIParent:GetHeight() or 0
	for _ = 1, 4 do   -- it may then overlap the next one
		local s, sl, sb, sr, st
		for _, card in pairs(staying) do
			if card ~= f and card:IsShown() then
				local cl, cb, cr, ct = Rect(card)
				if cl and l < cr and cl < r and b < ct and cb < t then
					s, sl, sb, sr, st = card, cl, cb, cr, ct
					break
				end
			end
		end
		if not s then return end
		local gap = GAP * ratio
		local over = side == "TOP" or sb - gap - tall < 0
		if over and st + gap + tall > room then over = false end   -- no room either way
		local pBot, pTop = "BOTTOM", "TOP"
		local dx = (l + r) / 2 - (sl + sr) / 2
		if side == "LEFT" then
			pBot, pTop, dx = "BOTTOMRIGHT", "TOPRIGHT", r - sr
		elseif side == "RIGHT" then
			pBot, pTop, dx = "BOTTOMLEFT", "TOPLEFT", l - sl
		end
		f:ClearAllPoints()
		if over then
			f:SetPoint(pBot, s, pTop, dx / ratio, GAP)
			b, t = st + gap, st + gap + tall
		else
			f:SetPoint(pTop, s, pBot, dx / ratio, -GAP)
			b, t = sb - gap - tall, sb - gap
		end
	end
end

-- Positions a hover next to `to`: the dock, opts.outside or its owner. See the header for `opts`.
local function Place(f, to, opts, width)
	local dock = opts.dock
	-- A docked hover uses the dock's scale. Others ignore the scale of the frame under the mouse: it can be a zoomed map pin.
	local unit = to:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local ratio = dock and unit or opts.scale or 1
	f:SetScale(ratio)
	f:ClearAllPoints()
	f.under, f.cursorAt = false, false
	-- Go below a kept hover on the same dock, unless it was dragged away.
	if dock and kept and kept ~= f and kept:IsShown() and kept.dock == dock and not kept.placed then
		f:SetPoint(kept.side == "LEFT" and "TOPRIGHT" or "TOPLEFT", kept, kept.side == "LEFT" and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -2)
		f.side = kept.side
		f.under = kept   -- Keep needs to know
		return
	end
	-- Don't measure anything for opts.at. Its frame may be a restricted region.
	local at = opts.at
	if at then
		local p = type(at[1]) == "string" and at[1] or ""
		f.side = p:find("RIGHT", 1, true) and "LEFT" or p:find("LEFT", 1, true) and "RIGHT" or nil
		local box = f.plateBox
		if box then
			-- Put the plate itself at the point, ignoring the card or line of text below it.
			local point = at[1]
			local x = point:find("LEFT", 1, true) and 0 or point:find("RIGHT", 1, true) and -box.wide or -box.wide / 2
			local y = point:find("TOP", 1, true) and 0 or point:find("BOTTOM", 1, true) and PLATE.high or PLATE.high / 2
			f:SetPoint("TOPLEFT", at[2], at[3] or point, (at[4] or 0) + x + PLATE.from, (at[5] or 0) + y - PLATE.hang)
			return
		end
		f:SetPoint(at[1], at[2], at[3] or at[1], at[4] or 0, at[5] or 0)
		return
	end
	local side = opts.side
	local left, right = (to:GetLeft() or 0) * unit, (to:GetRight() or 0) * unit
	local need = (width + GAP) * ratio
	local roomLeft, roomRight = left, (UIParent:GetWidth() or 0) - right
	if not side and opts.outside and roomLeft < need and roomRight < need then
		-- No room beside it, so go below or above, whichever has more.
		side = (to:GetBottom() or 0) * unit >= (UIParent:GetHeight() or 0) - (to:GetTop() or 0) * unit and "BOTTOM" or "TOP"
	elseif not side then
		side = (dock and roomLeft >= need) and "LEFT" or (roomRight >= need or roomLeft < need) and "RIGHT" or "LEFT"
	elseif side == "RIGHT" and roomRight < need and roomLeft >= need then
		side = "LEFT"
	elseif side == "LEFT" and roomLeft < need and roomRight >= need then
		side = "RIGHT"
	elseif side == "TOP" or side == "BOTTOM" then
		-- Without room, the screen clamp would push it over its owner, so switch sides.
		local tall = (f:GetHeight() + GAP) * ratio
		local over, under = (UIParent:GetHeight() or 0) - (to:GetTop() or 0) * unit, (to:GetBottom() or 0) * unit
		if side == "TOP" and over < tall and under >= tall then
			side = "BOTTOM"
		elseif side == "BOTTOM" and under < tall and over >= tall then
			side = "TOP"
		end
	end
	f.side = side
	local gap = dock and -1 or opts.gap or GAP
	-- A docked hover lines up with the top of its owner, a row in the dock. `rise` is in the dock's units.
	local rise = 0
	local row = dock and (side == "LEFT" or side == "RIGHT") and f.owner
	if row and row ~= to and row.GetTop then
		local top, own = to:GetTop(), row:GetTop()
		if top and own then rise = own * row:GetEffectiveScale() / to:GetEffectiveScale() - top end
	end
	if side == "CURSOR" then
		AtCursor(f)
	elseif side == "LEFT" then
		f:SetPoint("TOPRIGHT", to, "TOPLEFT", -gap, rise)
	elseif side == "TOP" then
		f:SetPoint("BOTTOM", to, "TOP", 0, GAP)
	elseif side == "BOTTOM" then
		f:SetPoint("TOP", to, "BOTTOM", 0, -GAP)
	else
		f:SetPoint("TOPLEFT", to, "TOPRIGHT", gap, rise)
	end
	if side == "CURSOR" or not next(staying) then return end
	-- Work out where that is, in UIParent's units, and move it off any Stay card.
	local top, bottom = ((to:GetTop() or 0) + rise) * unit, (to:GetBottom() or 0) * unit
	local wide, tall = width * ratio, f:GetHeight() * ratio
	local l, t
	if side == "LEFT" then
		l, t = left - gap * ratio - wide, top
	elseif side == "TOP" then
		l, t = (left + right) / 2 - wide / 2, top + GAP * ratio + tall
	elseif side == "BOTTOM" then
		l, t = (left + right) / 2 - wide / 2, bottom - GAP * ratio
	else
		l, t = right + gap * ratio, top
	end
	Slot(f, side, ratio, l, t - tall, l + wide, t)
end

-- Puts a hover below an open menu, unless it belongs to one of the menu's rows.
local function Stack(f)
	local by = f.owner or (f.of and f.of.owner)
	local want = (UI.MenuOwner() and not UI.InMenu(by)) and "FULLSCREEN" or "TOOLTIP"
	if f:GetFrameStrata() ~= want then f:SetFrameStrata(want) end
end

-- UI.Menu calls this when a menu opens or closes.
function Hover.Restack()
	for _, f in ipairs(built) do Stack(f) end
end

---------------------------------------------------------------------------
-- Showing, hiding, keeping
---------------------------------------------------------------------------

function Hover.Owner()
	return wing and wing:IsShown() and owner or nil
end

-- Includes hidden frames, and the kept, Beside and Stay ones.
function Hover.Each(fn)
	for _, f in ipairs(built) do fn(f) end
end

function Hover.Frame(index)
	if index then
		local f = beside[index]
		return f and f:IsShown() and f or nil
	end
	return wing and wing:IsShown() and wing or nil
end

-- Hides the Beside frames attached to f.
local function Alone(f)
	for _, other in pairs(beside) do
		if other.of == f then
			other:Hide()
			other.content, other.of = false, false
		end
	end
end

-- Returns the hover's frame. nil while you drag something in Edit Mode, or while `by` has its menu open.
function Hover.Show(by, content, opts)
	if Shy.HUD and Shy.HUD.InHand and Shy.HUD.InHand() then return nil end
	if UI.MenuHolds and UI.MenuHolds(by) then return nil end
	opts = opts or SCRATCH.empty
	-- A kept hover already shows this.
	if kept and kept:IsShown() and kept.key ~= nil and kept.key == opts.key then return kept end
	wing = wing or spare or Build()
	if wing == spare then spare = nil end
	generation = generation + 1
	local fresh = not wing:IsShown()
	if owner ~= by then Alone(wing) end
	owner = by
	local width = opts.width or (content.title and WIDTH or TIP_WIDTH)
	wing.owner, wing.dock, wing.opts, wing.key = by, opts.dock, opts, opts.key
	wing.keeps = opts.keep ~= false and content.title ~= nil
	wing.pins = (opts.pin == true or (Hover.pinning and opts.keep == true)) and wing.keeps
	wing.kept, wing.lingering, wing.away = false, false, 0
	wing.placed, wing.pressed, wing.dragging = false, false, false
	-- One without a title, or with keep = false, ignores the mouse. It may cover the next thing you want to click.
	wing:EnableMouse(wing.keeps)
	wing:SetWidth(width)
	Fill(wing, content, width)
	Stand(wing)
	Place(wing, opts.dock or opts.outside or by, opts, width)
	Stack(wing)
	if fresh then
		wing.rising = 0
		wing:SetAlpha(0)
	end
	wing:Show()
	return wing
end

-- Fields are cleared to false, not nil. Adding a removed key again can make Lua rebuild the frame's whole table.
function Hover.Close(f)
	f = f or wing
	if not f then return end
	local was = f.kept
	f:Hide()
	Alone(f)
	f.content, f.kept, f.lingering = false, false, false
	if f == wing then
		generation = generation + 1
		owner = nil
	elseif f == kept then
		kept = nil
		if not spare then spare = f end
	end
	if was and f.opts and f.opts.onKeep then f.opts.onKeep(f, false) end
end

local hideAsked, hideDue = 0, 0
local function HideCheck()
	if not wing or hideAsked ~= generation or GetTime() < hideDue then return end
	-- It stays while the mouse is on it (HoverUpdate).
	if wing.keeps and wing:IsMouseOver() then
		wing.lingering, wing.away = true, 0
	else
		Hover.Close(wing)
	end
end

-- Does nothing if `by` isn't the current owner. `now` skips the grace period.
function Hover.Hide(by, now)
	if not wing or (by and by ~= owner) then return end
	if now then
		Hover.Close(wing)
		return
	end
	hideAsked = generation
	hideDue = GetTime() + GRACE
	C_Timer.After(GRACE, HideCheck)
end

-- Closes a kept hover when you press a mouse button anywhere else. The game's tooltip that one of its rows opened
-- doesn't count as elsewhere.
local away = CreateFrame("Frame")
away:SetScript("OnEvent", Shy.Clocked("hover: a press away from a kept one", function(self)
	local f = kept
	if not (f and f:IsShown()) then
		self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		return
	end
	if f:IsMouseOver() or (f.owner and f.owner:IsVisible() and f.owner:IsMouseOver()) then return end
	if GameTooltip:IsShown() and GameTooltip:IsMouseOver() then return end
	self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
	Hover.Close(f)
end))

-- Keeps a hover up, or closes it if it's already kept.
function Keep(f)
	if f.kept then
		Hover.Close(f)
		return
	end
	if not f.pins then return end
	if kept and kept ~= f then Hover.Close(kept) end
	kept, wing, owner = f, nil, nil
	generation = generation + 1
	f.kept, f.lingering = true, false
	away:RegisterEvent("GLOBAL_MOUSE_DOWN")
	Fill(f, f.content, f.width)
	Stand(f)
	-- It's anchored below the hover that was kept before. That one is now the spare, and will be anchored below this one
	-- when it's next shown. Frames can't be anchored to each other, so place this one again.
	if f.under then Place(f, f.dock or f.owner, f.opts or SCRATCH.empty, f.width) end
	if f.opts and f.opts.onKeep then f.opts.onKeep(f, true) end
end

function Hover.Refill(f, content)
	if not f or not f:IsShown() then return end
	if not content then
		Hover.Close(f)
		return
	end
	Fill(f, content, (f.opts and f.opts.width) or (content.title and WIDTH or TIP_WIDTH))
	Stand(f)
end

function Hover.Kept()
	return kept and kept:IsShown() and kept or nil
end

-- Returns true if it was kept. False if `by` isn't the current owner or the hover doesn't allow it.
function Hover.Keep(by)
	if not (wing and wing:IsShown() and owner == by and wing.pins) then return false end
	Keep(wing)
	return true
end

---------------------------------------------------------------------------
-- Beside and Stay: hovers that ignore the mouse, for item comparisons and links clicked in chat. The caller hides them
---------------------------------------------------------------------------

-- Fills such a frame. Returns its width.
local function Picture(f, content, opts)
	local width = opts.width or (content.title and WIDTH or TIP_WIDTH)
	f.owner, f.dock, f.opts, f.key = nil, nil, opts, nil
	f.keeps, f.pins, f.kept, f.lingering = false, false, false, false
	f:EnableMouse(false)
	f:SetWidth(width)
	Fill(f, content, width)
	Stand(f)
	return width
end

local function Edges(frame)
	return frame:GetLeft(), frame:GetRight()
end

-- Returns the side of `of` with `need` room, "LEFT" or "RIGHT". Measuring a restricted frame can error or give a secret
-- value, and then it returns `prefer`.
local function Roomy(of, need, prefer)
	local ok, left, right = pcall(Edges, of)
	if not ok or issecretvalue(left) or issecretvalue(right) or not left or not right then return prefer or "RIGHT" end
	local unit = of:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local roomLeft, roomRight = left * unit, (UIParent:GetWidth() or 0) - right * unit
	if prefer == "LEFT" and (roomLeft >= need or roomLeft >= roomRight) then return "LEFT" end
	return (roomRight >= need or roomRight >= roomLeft) and "RIGHT" or "LEFT"
end

function Hover.Beside(index, content, opts)
	opts = opts or SCRATCH.empty
	local f = beside[index]
	local of = opts.of or wing
	if not content or not (of and of:IsShown()) then
		if f then
			f:Hide()
			f.content, f.of = false, false
		end
		return nil
	end
	if not f then
		f = Build()
		beside[index] = f
	end
	local width = Picture(f, content, opts)
	local scale = of:GetScale()
	f.of = of
	f:SetScale(scale)
	f:ClearAllPoints()
	-- Both housings reach PLATE.house past their frames. This leaves 2 between them.
	local gap = 2 * PLATE.house + 2
	local first, to = beside[1], of
	if first and first ~= f and first:IsShown() and first.of == of then
		to, f.side = first, first.side
	else
		f.side = Roomy(of, (width + gap) * (opts.count or 1) * scale, of.side)
	end
	if f.side == "LEFT" then
		f:SetPoint("TOPRIGHT", to, "TOPLEFT", -gap, 0)
	else
		f:SetPoint("TOPLEFT", to, "TOPRIGHT", gap, 0)
	end
	f.rising = of.rising or false   -- fades in together with the main one
	f:SetAlpha(of.rising and of:GetAlpha() or 1)
	Stack(f)
	f:Show()
	return f
end

function Hover.Stay(id, content, opts)
	local f = staying[id]
	if not content then
		if f and f:IsShown() then
			Alone(f)
			f:Hide()
			f.content = false
		end
		return nil
	end
	opts = opts or SCRATCH.empty
	if not f then
		f = Build()
		f.stays = true
		staying[id] = f
		local x = CreateFrame("Button", nil, f)
		x:SetSize(16, 16)
		x:SetPoint("TOPRIGHT", -4, -3)
		x.text = Words(x, UI.TYPE.card, C.dim, true)
		x.text:SetPoint("CENTER", 0, 0)
		x.text:SetText("\195\151")
		x:SetScript("OnEnter", function(self) UI.Ink(self.text, C.hot) end)
		x:SetScript("OnLeave", function(self) UI.Ink(self.text, C.dim) end)
		x:SetScript("OnClick", function()
			local close = f.opts and f.opts.onClose
			if close then close(f) end
		end)
		f.x = x
	end
	local fresh = not f:IsShown()
	local width = Picture(f, content, opts)
	f.x:SetShown(opts.onClose ~= nil)
	if opts.at then
		Place(f, UIParent, opts, width)
	else
		f:SetScale(opts.scale or 1)
		f:ClearAllPoints()
		f:SetPoint("CENTER", UIParent, "CENTER")
	end
	if fresh then
		f.rising = 0
		f:SetAlpha(0)
	end
	Stack(f)
	f:Show()
	return f
end

function Hover.Staying(id)
	local f = staying[id]
	return f and f:IsShown() and f or nil
end

---------------------------------------------------------------------------
-- Tip, Attach and Lines
---------------------------------------------------------------------------

function Hover.Tip(by, title, text, opts)
	opts = opts or SCRATCH.empty
	return Hover.Show(by, { strip = title, color = opts.color, note = opts.note, text = text, sections = opts.sections },
		{ side = opts.side, at = opts.at, gap = opts.gap, width = opts.width, keep = false })
end

function Hover.Attach(frame, title, text, opts)
	frame:HookScript("OnEnter", function(self)
		local name, says = title, text
		if type(name) == "function" then name = name(self) end
		if type(says) == "function" then says = says(self) end
		if not name then return end
		Hover.Tip(self, name, says, opts)
	end)
	frame:HookScript("OnLeave", function(self) Hover.Hide(self) end)
end

local LinesMixin = {}
LinesMixin.__index = LinesMixin

function LinesMixin:AddLine(text, r, g, b, wrap)
	self[#self + 1] = { text = text or "", color = r and { r, g, b } or nil, wrap = wrap }
end

function LinesMixin:AddDoubleLine(left, right, r, g, b, r2, g2, b2)
	self[#self + 1] = { text = left or "", right = right, color = r and { r, g, b } or nil, rightColor = r2 and { r2, g2, b2 } or nil }
end

-- These are here so code written for a GameTooltip works too.
function LinesMixin:SetText(text, r, g, b)
	self:AddLine(text, r, g, b)
end

function LinesMixin:NumLines() return #self end
function LinesMixin:Show() end

function Hover.Lines()
	return setmetatable({}, LinesMixin)
end

-- Returns hover content made from Hover.Lines. The first line becomes the title and note, unless opts.strip is given.
function Hover.FromLines(lines, opts)
	opts = opts or SCRATCH.empty
	local content = { strip = opts.strip, note = opts.note, sections = {} }
	local section
	for index, line in ipairs(lines) do
		local text = line.text
		if index == 1 and not content.strip then
			content.strip = UI.PlainText and UI.PlainText(text) or text
			content.note = content.note or (line.right ~= "" and line.right or nil)
		elseif text == " " or text == "" then
			section = nil
		elseif not line.right and Hover.Headed(text) then
			section = { title = text, rows = {} }
			content.sections[#content.sections + 1] = section
		else
			if not section then
				section = { rows = {} }
				content.sections[#content.sections + 1] = section
			end
			local blanks = #text:match("^ *")
			local words = text:sub(blanks + 1)
			local seat, rest = Hover.Lead(words)
			section.rows[#section.rows + 1] = Hover.Tally({ text = rest or words, seat = seat, indent = math.floor(blanks / 3), color = line.color,
				right = line.right, rightColor = line.rightColor })
		end
	end
	return content
end

function Hover.ShowLines(by, lines, opts)
	opts = opts or SCRATCH.empty
	local content = Hover.FromLines(lines, opts)
	content.color = opts.color
	return Hover.Show(by, content, { side = opts.side, gap = opts.gap, dock = opts.dock, width = opts.width or WIDTH, keep = false })
end

-- Builds the hover and both comparison frames after login, out of combat, so the first hover doesn't cause a hitch. The
-- first step makes the frames, the second their cards.
local AHEAD = { wait = 6, turn = 0.5 }   -- seconds after login, and between steps
function AHEAD.Step()
	if InCombatLockdown() then
		AHEAD.fight = AHEAD.fight or CreateFrame("Frame")
		AHEAD.fight:RegisterEvent("PLAYER_REGEN_ENABLED")
		AHEAD.fight:SetScript("OnEvent", function(self)
			self:UnregisterAllEvents()
			C_Timer.After(AHEAD.turn, AHEAD.Step)
		end)
		return
	end
	if (not spare and not wing) or not beside[1] or not beside[2] then
		if not spare and not wing then spare = Build() end
		if not beside[1] then beside[1] = Build() end
		if not beside[2] then beside[2] = Build() end
		C_Timer.After(AHEAD.turn, AHEAD.Step)
	else
		if spare and not spare.card and not wing then NewCard(spare) end
		if beside[1] and not beside[1].card then NewCard(beside[1]) end
		if beside[2] and not beside[2].card then NewCard(beside[2]) end
	end
end
AHEAD.Step = Shy.Clocked("hover: the first one made ahead", AHEAD.Step)
Shy:On("SHY_LOGIN", function() C_Timer.After(AHEAD.wait, AHEAD.Step) end)
