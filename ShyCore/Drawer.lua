-- Shy.Drawer: groups of frames you tuck away with a click (side bars, the deck of tools under the map).
--
-- Words used here:
--   bay      the area the drawer's frames fill
--   pull     the button that opens and closes it, on the bay's `side`. The drawer slides toward that side to close.
--   panel    the background that slides
--   upright  a pull on the left or right: a small handle in the middle, clickable along its whole height
--   level    a pull on the top or bottom: a strip with the drawer's title
--   joined   a level pull with `grip` is the panel's header. It folds at once, like other pieces, with no slide. If
--            its box opens upward (Shy.HUD.OpensUp), the panel grows up and carries the header with it.
--   pinned   open. Saved per layout, with the pieces (ShyCoreDB.hud)
--
-- The drawer's frames can be protected, so they're only ever faded with SetAlpha. That works in combat. Never show,
-- hide, move or reparent them, and never anchor the pull, the panel or the catcher to a game frame. While they're
-- faded out, the catcher covers them so you can't click what you can't see. Their keys still work.
--
-- All drawers are open while you arrange the screen, except an `over` drawer in Shy's Edit Mode: it opens while its box
-- (`carry`) or one of its frames is picked, so it doesn't cover the pieces under it. Don't also give a drawer's frames to Immersion's fade: it fades
-- UIParent, so they fade with it already.
--
--   Shy.Drawer.Create{ id, title,
--                      side = "top", "bottom", "left", "right", or a function returning one if it can change,
--                      default = "open" or "tucked",
--                      frames = { frame, ... }, or a function returning that,
--                      rect = function() return left, bottom, right, top end,   -- the bay, in UIParent units.
--                                                -- nil: nothing to show. false: secret, so keep the last one
--                      grip = function() return left, bottom, right, top end,   -- where the pull goes. Without it,
--                                                -- the pull is a strip along the inside of the bay
--                      near = function() return true end,   -- show the pull only while this is true, or the mouse is
--                                                -- on the pull or the open drawer. Without it, always
--                      by = function() return frame end,    -- a frame to follow, for a drawer without `carry`
--                      carry = box,              -- a Shy.HUD box: dragging the pull moves it
--                      housing = frame,          -- the caller's background, hidden because the drawer draws one
--                      wrap = housing,           -- a Shy.Housings housing to slide instead of drawing a panel. The bay
--                                                -- must be its whole rect (h:Rect)
--                      over = true,              -- opens on top of other pieces, so its panel is solid while it slides
--                      pad = 5,                  -- how far the panel reaches past the bay
--                      bars = true,              -- it holds action bars: use the look's action bar frame
--                      held = function() return false end,     -- true: always open, with no pull
--                      paneled = function() return true end,   -- false: no panel
--                      catch = function() return true end,     -- false: no catcher
--                      help = "...",             -- the pull's tooltip
--                      onOut = function(d) end,       -- before it starts to open
--                      onTucked = function(d) end,    -- once it's fully closed
--                      shown = function() return true end }    -- false: not in use, frames shown as normal
--   d:Touch()        measures again next frame, and again once the frames have settled
--   d:Apply()        measures now, and jumps to open or closed without sliding
--   d:Sync()         measures now, and lets a slide carry on
--   d:SetShown(on)   false: takes it out of use, and restores the frames' alpha
--   d:IsOpen()       whether it's pinned open
--   d:Pin(open)      opens or closes it, and saves that for this layout
--   d:Toggle()
--   Shy.Drawer.Find(id)   Shy.Drawer.SetDefault(id, mode)   Shy.Drawer.Reset(id, mode)   Shy.Drawer.ApplyAll()
--   Shy.Drawer.Holding(frame) -> d, pull   the drawer holding this frame or one of its parents, if its pull is showing
--   Shy.Drawer.Tick(dt)   one step of the animation
-- Bus: "SHY_DRAWER" (id, open) when a drawer is opened or closed.

local Shy = Shy
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors
local max, min, floor = math.max, math.min, math.floor

local D = {}
Shy.Drawer = D

D.STRIP = 12            -- the pull's thickness
D.PIN = 30              -- length of a pull without `grip` while the drawer is open
D.LINGER = Shy.UI.MOTION.linger   -- seconds before it closes once nothing holds it open. A click skips this
D.OUT, D.BACK = Shy.UI.MOTION.slow, Shy.UI.MOTION.fade    -- seconds to open and to close
D.SHOW, D.HIDE = Shy.UI.MOTION.quick, 0.25   -- seconds for a pull to fade in and out
local PAD = 5           -- default for `pad`
local SETTLE = 0.3      -- seconds until the frames are laid out
local STEP = 0.02       -- seconds between checks while waiting for something
local resting = false   -- the last step left nothing moving
local stirred = false   -- take another step soon
local EMPTY = {}
local scratch = {}      -- reused by Measure

local drawers, order = {}, {}
local fading = {}       -- frame -> the drawer fading it
local base = {}         -- frame -> the alpha its owner set
local hooked = {}       -- frames with a SetAlpha hook
local overrides = {}    -- id -> "open" | "tucked", from D.SetDefault
local writing = false   -- the SetAlpha calls are ours
local editing, unlocked = false, false   -- arranging the screen: the game's Edit Mode, ours
local picked            -- the HUD box picked in our Edit Mode
local covered = false   -- the world map fills the screen
local driver

-- Wakes the driver. It hides itself when nothing is moving.
local function Stir()
	if stirred and driver then return end
	stirred = true
	if driver then driver:Show() end
end

local function Shown(frame)
	if type(frame) ~= "table" or not frame.IsShown then return false end
	local shown = frame:IsVisible()
	return not issecretvalue(shown) and shown == true
end

local function Over(frame)
	if not Shown(frame) or not frame.IsMouseOver then return false end
	local over = frame:IsMouseOver()
	return not issecretvalue(over) and over == true
end

-- Fast start, slow end. Public so other sliding pieces can match.
local function Ease(p)
	return 1 - (1 - p) * (1 - p)
end
D.Ease = Ease

-- The frames fade in over the second half of the slide, once the panel is behind them.
local function Fade(p)
	if p <= 0.5 then return 0 end
	return (p - 0.5) * 2
end

-- Cached, since every step reads it.
local function Key(d)
	local key = d.key
	if not key then
		key = "drawer:" .. d.id
		d.key = key
	end
	return key
end

local function Saved(d)
	local hud = Shy.core and Shy.core.db and Shy.core.db.hud
	return hud and hud[Key(d)]
end

-- As saved for this layout, else the default.
local function Pinned(d)
	local saved = Saved(d)
	if saved and saved.open ~= nil then return saved.open == true end
	return (overrides[d.id] or d.default) == "open"
end

local function Held(d)
	return d.held ~= nil and d.held() == true
end

-- Whether Edit Mode opens it. See the top of the file for `over` drawers.
local function Arranged(d)
	if editing or not unlocked then return editing end
	if not d.over then return true end
	if picked == nil then return false end
	if picked == d.carry then return true end
	for _, frame in ipairs(d.list) do
		if Shy.HUD.Adopted(frame) == picked then return true end
	end
	return false
end

-- Whether it should be open right now.
local function Out(d)
	return not covered and (Pinned(d) or Arranged(d) or Held(d))
end

-- Whether the pull is the panel's header right now (see the top of the file). The panel is then as wide as the pull,
-- and only covers the pull while closed. A held drawer has no pull, so no header.
local function Joined(d)
	return d.gripRect ~= nil and (d.side == "top" or d.side == "bottom") and not Held(d)
end

-- Places one of the drawer's frames at x, y in UIParent units. It's anchored to the box that carries the drawer
-- (d.by, whose corner was at d.ox, d.oy), so the two stay together in a drag. Sets nothing if nothing changed. After
-- placing the frame any other way, call Unstood.
local function Put(d, frame, x, y, w, h)
	local by = d.by or UIParent
	if by ~= UIParent then x, y = x - d.ox, y - d.oy end
	local was = frame.shyStood
	if not was then
		was = {}
		frame.shyStood = was
	end
	if was.by ~= by or was.x ~= x or was.y ~= y then
		was.by, was.x, was.y = by, x, y
		frame:ClearAllPoints()
		frame:SetPoint("BOTTOMLEFT", by, "BOTTOMLEFT", x, y)
	end
	if was.w ~= w or was.h ~= h then
		was.w, was.h = w, h
		frame:SetSize(w, h)
	end
end
local function Unstood(frame)
	frame.shyStood = nil
	frame:ClearAllPoints()
end

-- Moves the header along with a panel that opens upward.
local function Ride(d, g, bottom)
	local gh = g[4] - g[2]
	Put(d, d.pull, g[1], bottom, g[3] - g[1], gh)
	d.at[2], d.at[4] = bottom, bottom + gh
end

-- Draws the panel `p` of the way open (0 to 1).
local function Slide(d, p)
	if d.wrap then
		if d.paneled == nil or d.paneled() == true then d.wrap:Out(d.side, Ease(p)) else d.wrap:Out(d.side, 0) end
		return
	end
	local panel, l, b, r, t = d.panel, d.bay[1], d.bay[2], d.bay[3], d.bay[4]
	local side, k = d.side, Ease(p)
	local W, H = UIParent:GetWidth(), UIParent:GetHeight()
	local pad = d.pad
	local pl, pb, pr, pt
	if Joined(d) then
		local g = d.gripRect
		pl, pr = g[1], g[3]
		local _, foot = nil, nil
		if side == "top" and d.carry and Shy.HUD.OpensUp(d.carry) then _, foot = Shy.HUD.Act.Rect(d.carry) end
		if foot then
			-- Opens upward: the bottom stays put and the header moves.
			local gh, full = g[4] - g[2], g[4] - (b - pad)
			pb, pt = foot, foot + gh + max(0, full - gh) * k
			Ride(d, g, pt - gh)
		elseif side == "top" then
			pt, pb = g[4], g[2] - (g[2] - (b - pad)) * k
		else
			pb, pt = g[2], g[4] + (t + pad - g[4]) * k
		end
	else
		if side == "left" then r = l + (r - l) * k
		elseif side == "right" then l = r - (r - l) * k
		elseif side == "top" then b = t - (t - b) * k
		else t = b + (t - b) * k end
		pl, pb, pr, pt = l - pad, b - pad, r + pad, t + pad
	end
	pl, pb, pr, pt = max(0, pl), max(0, pb), min(W, pr), min(H, pt)
	Put(d, panel, pl, pb, max(1, pr - pl), max(1, pt - pb))
	-- Tells the look how far in from each edge the frames are, so it can draw its rim around them. Never less than
	-- when fully open, so the rim keeps its width during the slide. A joined panel uses the look's header zone.
	local h, holds, bay = d.panel.shyLook, d.holds, d.bay
	if holds and not Joined(d) then
		-- The distances when fully open.
		local ol, ob = holds[1] - max(0, bay[1] - pad), holds[2] - max(0, bay[2] - pad)
		local orr, ot = min(W, bay[3] + pad) - holds[3], min(H, bay[4] + pad) - holds[4]
		-- Reused, since this runs every frame of a slide.
		local keep = d.keepIn or {}
		d.keepIn = keep
		keep[1], keep[2], keep[3], keep[4] = max(holds[1] - pl, ol), max(pt - holds[4], ot), max(pr - holds[3], orr), max(holds[2] - pb, ob)
		UI.LookContent(h, keep)
	else
		UI.LookContent(h, nil)
	end
	-- A joined panel is the pull's background too, so it shows whenever the pull does. The line under the header only
	-- shows when there's something below it.
	if Joined(d) then
		panel:SetAlpha(p > 0.001 and 1 or d.reveal)
		panel:SetShown(p > 0.001 or d.reveal > 0)
		UI.FoldLine(panel, p > 0.001)
	else
		panel:SetAlpha(1)
		panel:SetShown(p > 0.001 and (d.paneled == nil or d.paneled() == true))
	end
end

-- Draws the drawer at its current level: the frames' alpha, the panel and the catcher.
local function Paint(d)
	local fade = Fade(d.level)
	writing = true
	for _, frame in ipairs(d.list) do frame:SetAlpha((base[frame] or 1) * fade) end
	if d.house then d.house:SetAlpha(0) end
	writing = false
	if d.bay then Slide(d, d.level) end
	if d.pull.plate then d.pull.plate:SetShown(not (d.bay ~= nil and Joined(d))) end
	-- Off under the full-screen map, where it would take the map's clicks.
	d.catcher:SetShown(d.bay ~= nil and fade <= 0 and not covered and (d.catch == nil or d.catch() == true))
end

-- Calls onOut and onTucked.
local function Tell(d)
	local out = d.want == true or d.level > 0
	if out == d.told then return end
	d.told = out
	local fn = out and d.onOut or d.onTucked
	if fn then fn(d) end
end

-- After someone else sets a frame's alpha: remember it, and apply the drawer's fade on top. The game does this to
-- action bars constantly, so only this frame is redrawn.
local function Followed(frame, a)
	if writing or issecretvalue(a) then return end
	base[frame] = a
	local d = fading[frame]
	if not d then return end
	local to = a * Fade(d.level)
	if frame == d.house then to = 0 end
	if to == a then return end
	writing = true
	frame:SetAlpha(to)
	writing = false
end

local function Follow(frame, d)
	if fading[frame] == d then return end
	fading[frame] = d
	if not hooked[frame] then
		hooked[frame] = true
		local a = frame:GetAlpha()
		base[frame] = (a == nil or issecretvalue(a)) and 1 or a
		hooksecurefunc(frame, "SetAlpha", Shy.Clocked("drawer: a frame's alpha set", Followed))
	end
end

local function Release(frame)
	fading[frame] = nil
	writing = true
	frame:SetAlpha(base[frame] or 1)
	writing = false
end

-- The handle's size. Its art (PullRim, PullFill) has two texels to a unit.
local KNOB_W, KNOB_H = 10, 40
local CARET_STRIP = 10   -- the caret art's size
-- The caret points the way a click moves the drawer: AWAY from the pull's side while closed, BACK while open.
local TURN = { right = math.pi / 2, left = -math.pi / 2, up = math.pi, down = 0 }
local AWAY = { left = "right", right = "left", top = "down", bottom = "up" }
local BACK = { left = "left", right = "right", top = "up", bottom = "down" }
local PUSH = { right = { 1, 0 }, left = { -1, 0 }, up = { 0, 1 }, down = { 0, -1 } }

local HANDLE = {
	ends = 10,       -- texels at the top and bottom that never stretch (the round ends)
	sides = 4,       -- the same, left and right
	shade = 0.55,    -- alpha of the caret's shadow
	glow = 0.16,     -- alpha of the light under the mouse
	lamp = 0.24,     -- alpha of your accent color while open
	dark = 0.5,      -- brightness while closed
}

-- `color` at `k` of its brightness. A function, so UI.Tint can follow theme changes.
local function Dark(color, k)
	return function() return color[1] * k, color[2] * k, color[3] * k end
end

-- One screen pixel, in the pull's units.
local function Px(pull)
	local per = Shy.Per(pull)
	return per and 1 / per or 1
end

-- Places the caret. While pressed, it moves a pixel the way it points.
local function Seat(pull)
	local px = Px(pull)
	local push = pull.pressed and PUSH[pull.way or "right"] or nil
	local x, y = push and push[1] * px or 0, push and push[2] * px or 0
	pull.caret:ClearAllPoints()
	pull.caret:SetPoint("CENTER", pull.fill, "CENTER", x, y)
	if pull.shade then
		pull.shade:ClearAllPoints()
		pull.shade:SetPoint("CENTER", pull.fill, "CENTER", x, y - px)
	end
end

-- Colors a pull. pull.open is nil for one that never shows open or closed.
local function Look(pull, over)
	pull.over = over
	local shut = pull.open == false and not over
	if pull.rim then
		UI.Tint(pull.rim, over and C.hot or shut and Dark(Theme.skin.metal, HANDLE.dark) or Theme.skin.metal)
		UI.Tint(pull.fill, shut and Dark(C.bg, HANDLE.dark) or C.bg)
	else
		UI.SetBorder(pull.plate, over and C.hot or Theme.skin.metal)
	end
	UI.Tint(pull.caret, over and Theme.skin.lit or shut and C.dim or Theme.skin.glyph)
	if pull.glow then
		local lamp = over and C.hot or pull.open == true and Theme.Accent or nil
		pull.glow:SetShown(lamp ~= nil)
		if lamp then UI.Tint(pull.glow, lamp, over and HANDLE.glow or HANDLE.lamp) end
	end
end

-- The handle every upright pull uses, for any button of yours.
--   Shy.Drawer.Handle(button)        draws it in the middle of the button (button.fill, .rim, .caret)
--   Shy.Drawer.HandleLook(button, over)   lit, for the mouse on it
--   Shy.Drawer.HandleOpen(button, open)   open: your accent color. Closed: dark
--   Shy.Drawer.HandlePoint(button, way, from, p)   points the caret "left", "right", "up" or "down". With from and p
--                                    (0 to 1), part of the way there from `from`
--   Shy.Drawer.HandleFit(button, tall)    sizes it for a button `tall` high, KNOB_H at most
D.KNOB_W = KNOB_W
function D.Handle(pull)
	local function Slices(t)
		t:SetTextureSliceMargins(HANDLE.sides, HANDLE.ends, HANDLE.sides, HANDLE.ends)
	end
	pull.fill = pull:CreateTexture(nil, "BACKGROUND")
	UI.Mipped(pull.fill, Shy.MEDIA .. "PullFill")
	Slices(pull.fill)
	pull.fill:SetSize(KNOB_W, KNOB_H)
	pull.fill:SetPoint("CENTER")
	UI.Tint(pull.fill, C.bg)
	pull.glow = pull:CreateTexture(nil, "BACKGROUND", nil, 1)
	UI.Mipped(pull.glow, Shy.MEDIA .. "PullFill")
	Slices(pull.glow)
	pull.glow:SetAllPoints(pull.fill)
	pull.glow:SetBlendMode("ADD")
	pull.glow:Hide()
	pull.rim = pull:CreateTexture(nil, "BORDER")
	UI.Mipped(pull.rim, Shy.MEDIA .. "PullRim")
	Slices(pull.rim)
	pull.rim:SetAllPoints(pull.fill)
	pull.shade = pull:CreateTexture(nil, "ARTWORK")
	UI.Mipped(pull.shade, Shy.MEDIA .. "GlyphCaret")
	pull.shade:SetSize(CARET_STRIP, CARET_STRIP)
	pull.shade:SetVertexColor(0, 0, 0, HANDLE.shade)
	pull.caret = pull:CreateTexture(nil, "OVERLAY")
	UI.Mipped(pull.caret, Shy.MEDIA .. "GlyphCaret")
	pull.caret:SetSize(CARET_STRIP, CARET_STRIP)
	Seat(pull)
	pull:HookScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		self.pressed = true
		Seat(self)
	end)
	pull:HookScript("OnMouseUp", function(self)
		self.pressed = false
		Seat(self)
	end)
	pull:HookScript("OnHide", function(self)
		self.pressed = false
	end)
	Look(pull, false)
	return pull
end
D.HandleLook = Look
function D.HandleOpen(pull, open)
	if pull.open == open then return end
	pull.open = open
	Look(pull, pull.over)
end
function D.HandlePoint(pull, way, from, p)
	local turn = TURN[way]
	if from and p and p < 1 then turn = TURN[from] + (turn - TURN[from]) * p end
	pull.caret:SetRotation(turn)
	pull.shade:SetRotation(turn)
	if pull.way ~= way then
		pull.way = way
		Seat(pull)
	end
end
function D.HandleFit(pull, tall)
	local px = Px(pull)
	local function Whole(v) return max(1, floor(v / px + 0.5)) * px end
	pull.fill:SetSize(Whole(KNOB_W), Whole(min(KNOB_H, max(1, tall - 4))))
	Seat(pull)
end

-- Places the bright line on a strip's inner edge, shown while the drawer is open.
local function Light(d)
	local light, side = d.pull.light, d.side
	if not light then return end
	light:ClearAllPoints()
	if side == "top" then
		light:SetPoint("BOTTOMLEFT", 2, 1)
		light:SetPoint("BOTTOMRIGHT", -2, 1)
		light:SetHeight(1)
	elseif side == "bottom" then
		light:SetPoint("TOPLEFT", 2, -1)
		light:SetPoint("TOPRIGHT", -2, -1)
		light:SetHeight(1)
	elseif side == "left" then
		light:SetPoint("TOPRIGHT", -1, -2)
		light:SetPoint("BOTTOMRIGHT", -1, 2)
		light:SetWidth(1)
	else
		light:SetPoint("TOPLEFT", 1, -2)
		light:SetPoint("BOTTOMLEFT", 1, 2)
		light:SetWidth(1)
	end
end

-- An `over` drawer's panel is solid while it covers other pieces. Pinned, held, or closed down to its header, it's as
-- see-through as any other panel.
local function Ground(d)
	if not d.over or d.wrap then return end
	local roomy = Pinned(d) or Held(d) or (d.headed ~= nil and d.level <= 0)
	if roomy == d.roomy then return end
	d.roomy = roomy
	if d.panel.shyStrip then d.panel.shyStripColor = roomy and C.hudStrip or C.bgHot end
	UI.SetFill(d.panel, roomy and C.hud or C.panel)
end

-- Places and draws the pull. Without a grip, it's a strip along the bay that shrinks to a short tab while open.
local function Dress(d)
	Ground(d)
	local pull, side, pinned = d.pull, d.side, Pinned(d)
	local upright = side == "left" or side == "right"
	local tall   -- an upright pull's height
	-- `at` becomes the pull's place on the screen (left, bottom, right, top), for Lidded.
	local at, bay = d.at, d.bay
	if d.gripRect then
		local g = d.gripRect
		Put(d, pull, g[1], g[2], g[3] - g[1], g[4] - g[2])
		tall = g[4] - g[2]
		at[1], at[2], at[3], at[4] = g[1], g[2], g[3], g[4]
	elseif upright then
		Unstood(pull)
		pull:SetWidth(D.STRIP)
		pull:SetPoint(side == "left" and "TOPLEFT" or "TOPRIGHT")
		if pinned then pull:SetHeight(D.PIN) else pull:SetPoint(side == "left" and "BOTTOMLEFT" or "BOTTOMRIGHT") end
		tall = pinned and D.PIN or (bay[4] - bay[2])
		local left = side == "left" and bay[1] or bay[3] - D.STRIP
		at[1], at[2], at[3], at[4] = left, bay[4] - tall, left + D.STRIP, bay[4]
	else
		Unstood(pull)
		pull:SetHeight(D.STRIP)
		if pinned then
			pull:SetWidth(D.PIN)
			pull:SetPoint(side == "top" and "TOPRIGHT" or "BOTTOMRIGHT")
		else
			pull:SetPoint(side == "top" and "TOPLEFT" or "BOTTOMLEFT")
			pull:SetPoint(side == "top" and "TOPRIGHT" or "BOTTOMRIGHT")
		end
		local foot = side == "top" and bay[4] - D.STRIP or bay[2]
		at[1], at[2], at[3], at[4] = pinned and bay[3] - D.PIN or bay[1], foot, bay[3], foot + D.STRIP
	end
	if upright then
		D.HandlePoint(pull, (pinned and BACK or AWAY)[side])
		D.HandleOpen(pull, pinned)
		D.HandleFit(pull, tall)
		return
	end
	local turn = TURN[(pinned and BACK or AWAY)[side]]
	if pull.turned ~= turn then
		pull.turned = turn
		pull.caret:SetRotation(turn)
	end
	local joined = Joined(d)
	-- A look can set the height of a drawer's header.
	local dress = d.headed and UI.Dressed("drawer")
	local headed = dress and dress.head and dress.head.tall or d.headed
	if d.headed and (joined ~= d.joined or headed ~= d.headedAt) then
		d.joined, d.headedAt = joined, headed
		UI.PanelHead(d.panel, joined)
		UI.LookZones(d.panel.shyLook, joined and headed or 0)
	end
	if d.fold then
		d.fold:SetShown(joined)
		d.fold:Set(pinned)
	end
	pull.caret:SetShown(not joined)
	pull.label:SetShown(not joined)
	if joined then
		pull.light:Hide()
		return
	end
	-- The short tab of an open drawer only has room for the caret.
	local text, ink = (pinned and not d.gripRect) and "" or d.title, pinned and C.head or C.text
	if pull.said ~= text then
		pull.said = text
		pull.label:SetText(text)
	end
	if pull.inked ~= ink then
		pull.inked = ink
		UI.Ink(pull.label, ink)
	end
	local at = text == "" and "CENTER" or "RIGHT"
	if pull.caretAt ~= at then
		pull.caretAt = at
		pull.caret:ClearAllPoints()
		pull.caret:SetSize(CARET_STRIP, CARET_STRIP)
		if at == "CENTER" then pull.caret:SetPoint("CENTER") else pull.caret:SetPoint("RIGHT", -3, 0) end
	end
	pull.light:SetShown(pinned)
end

-- The rect around all the visible frames, { left, bottom, right, top } in UIParent units. nil if there are none, or one
-- is secret. The table is reused.
local function Holds(d)
	local out
	for _, frame in ipairs(d.list) do
		if Shown(frame) then
			local l, b, r, t = UI.ScreenRect(frame, true)
			if not l then return nil end
			if out then
				out[1], out[2], out[3], out[4] = min(out[1], l), min(out[2], b), max(out[3], r), max(out[4], t)
			else
				out = d.holdsAt or {}
				d.holdsAt = out
				out[1], out[2], out[3], out[4] = l, b, r, t
			end
		end
	end
	return out
end

local Turn   -- defined below

-- Reads the frames, the bay and the grip again, and redraws.
local function Measure(d)
	Stir()
	if not d.on then return end
	if d.sideOf then Turn(d) end
	local frames = type(d.frames) == "function" and d.frames() or d.frames
	frames = frames or EMPTY
	local keep = scratch
	wipe(keep)
	for _, frame in ipairs(frames) do
		if type(frame) == "table" then
			keep[frame] = true
			Follow(frame, d)
		end
	end
	for i = #d.list, 1, -1 do
		if not keep[d.list[i]] then Release(d.list[i]) end
	end
	wipe(keep)
	wipe(d.list)
	for _, frame in ipairs(frames) do
		if type(frame) == "table" then d.list[#d.list + 1] = frame end
	end
	if type(d.housing) == "table" and d.house ~= d.housing then
		if d.house then Release(d.house) end
		d.house = d.housing
		Follow(d.house, d)
	end
	local l, b, r, t = d.rect()
	if l == false then return end   -- secret
	d.gripRect = nil
	if d.grip then
		local gl, gb, gr, gt = d.grip()
		if gl then
			local g = d.gripAt
			g[1], g[2], g[3], g[4] = gl, gb, gr, gt
			d.gripRect = g
		end
	end
	-- Kept on the screen, except up and down when it opens upward. That bay hangs below the screen while closed, and
	-- its height says how far the panel will grow.
	local W, H = UIParent:GetWidth(), UIParent:GetHeight()
	local upward = d.gripRect ~= nil and Joined(d) and d.side == "top" and d.carry ~= nil and Shy.HUD.OpensUp(d.carry)
	if l ~= nil then
		l, r = max(0, l), min(W, r)
		if not upward then b, t = max(0, b), min(H, t) end
	end
	if l == nil or #d.list == 0 or r - l < 1 or t - b < 1 then
		d.bay, d.gripRect = nil, nil
		d.handle:Hide()
		if not d.wrap then d.panel:Hide() end
		return
	end
	local bay = d.bayAt
	bay[1], bay[2], bay[3], bay[4] = l, b, r, t
	d.bay = bay
	d.holds = Holds(d)
	-- What Put anchors to.
	d.by = nil
	local carry = d.carry or (d.hangFrom and d.hangFrom())
	if carry and carry:IsShown() then
		local cl, cb = carry:GetLeft(), carry:GetBottom()
		if cl and cb and not issecretvalue(cl) and not issecretvalue(cb) then
			local k = carry:GetEffectiveScale() / UIParent:GetEffectiveScale()
			d.by, d.ox, d.oy = carry, cl * k, cb * k
		end
	end
	Put(d, d.handle, l, b, r - l, t - b)
	d.handle:Show()
	Dress(d)
	Paint(d)
end

-- Sets the pull's alpha.
local function Reveal(d, reveal)
	d.reveal = reveal
	d.pull:SetAlpha(reveal)
	d.pull:EnableMouse(reveal > 0 and not d.yields)
	if d.bay and Joined(d) then Slide(d, d.level) end   -- the panel is the header's background
end

-- Lets clicks through while the mouse is on a window, since the pull and the catcher are in a higher strata.
local function Yield(d, on)
	d.yields = on or nil
	d.catcher:EnableMouse(not on)
	d.pull:EnableMouse(d.reveal > 0 and not on)
end

-- Whether a window covers the pull. It hides then, or it would be drawn over the window.
local function Lidded(d)
	local at = d.at
	return at[1] ~= nil and Shy.HUD.WindowOn(at[1], at[2], at[3], at[4])
end

-- Moves every drawer and pull one step. The mouse can bring up a pull, but only a click opens a drawer.
-- Returns whether to keep going (something is moving, waiting to close, or being dragged), and whether anything moved.
function D.Tick(dt)
	if covered then return false, false end   -- ApplyAll closed them
	local busy, moved = false, false
	local arranging = editing or unlocked
	local windowed = not arranging and Shy.HUD.OverWindow()
	-- While you drag or resize a piece, the mouse doesn't count, and no drawer changes its mind.
	local inHand = not arranging and Shy.HUD.InHand()
	for _, d in ipairs(order) do
		if d.on and d.bay then
			if windowed ~= (d.yields == true) then Yield(d, windowed) end
			local hover, want = false, d.want == true
			if not inHand then
				hover = not windowed and d.reveal > 0 and Over(d.pull)
				if not hover and not windowed and d.level > 0 then
					hover = Over(d.panel)
					for _, frame in ipairs(d.list) do
						if hover then break end
						hover = Over(frame)
					end
				end
				want = Out(d)
			end
			local level = d.level
			if want then
				d.linger = nil
				level = min(1, level + dt / D.OUT)
			else
				d.linger = (d.linger or 0) + dt
				if d.linger >= D.LINGER then level = max(0, level - dt / D.BACK) end
			end
			if want ~= d.want or level ~= d.level then
				local turned = want ~= d.want
				if level ~= d.level then moved = true end
				d.want, d.level = want, level
				Tell(d)
				if turned then Dress(d) else Ground(d) end
				Paint(d)
				busy = true
			end
			if inHand or (want and level < 1) or (not want and level > 0) then busy = true end
			-- Whether to show the pull. nil leaves it alone.
			local near
			if Held(d) then
				near = false
			elseif arranging then
				near = true
			elseif Lidded(d) then
				near = false
			elseif d.near == nil then
				near = true
			elseif not inHand then
				near = hover or d.near() == true
			end
			if near ~= nil then
				local reveal = near and min(1, d.reveal + dt / D.SHOW) or max(0, d.reveal - dt / D.HIDE)
				if reveal ~= d.reveal then
					Reveal(d, reveal)
					busy, moved = true, true
				end
			end
		end
	end
	return busy, moved
end

local Drawer = {}
Drawer.__index = Drawer

function Drawer:Measure() Measure(self) end

function Drawer:Touch()
	if self.pending then return end
	self.pending = true
	if not self.touchNow then
		self.touchNow = function() Measure(self) end
		self.touchSettled = function()
			self.pending = nil
			Measure(self)
		end
	end
	C_Timer.After(0, self.touchNow)
	C_Timer.After(SETTLE, self.touchSettled)
end

function Drawer:Apply()
	self.on = self.shownFn == nil or self.shownFn() == true
	if not self.on then
		self:SetShown(false)
		return
	end
	self.want = Out(self)
	self.level = self.want and 1 or 0
	self.linger = nil
	Reveal(self, (covered or Held(self)) and 0 or (self.near == nil or editing or unlocked) and 1 or self.reveal)
	Tell(self)
	Measure(self)
end

function Drawer:Sync()
	local on = self.shownFn == nil or self.shownFn() == true
	if on ~= self.on then self:Apply() else Measure(self) end
end

function Drawer:SetShown(on)
	on = on and true or false
	if on then
		self.on = true
		self:Apply()
		return
	end
	self.on = false
	Stir()
	for _, frame in ipairs(self.list) do Release(frame) end
	wipe(self.list)
	if self.house then
		Release(self.house)
		self.house = nil
	end
	self.bay, self.gripRect = nil, nil
	self.handle:Hide()
	if self.wrap then self.wrap:Out(self.side, 1) else self.panel:Hide() end
	self.want, self.level = true, 1   -- the frames are fully shown
	Tell(self)
end

function Drawer:IsOpen() return Pinned(self) end

-- Slides from where it is, or jumps there if joined.
function Drawer:Pin(open)
	local hud = Shy.core and Shy.core.db and Shy.core.db.hud
	if hud then hud[Key(self)] = { open = open and true or false } end
	self.want = Out(self)
	self.linger = D.LINGER
	local folds = self.bay ~= nil and Joined(self)
	if folds then self.level = self.want and 1 or 0 end
	Stir()
	Tell(self)
	if self.bay then Dress(self) end
	if folds then Paint(self) end
	Shy:Fire("SHY_DRAWER", self.id, Pinned(self))
end

function Drawer:Toggle() self:Pin(not Pinned(self)) end

local function Start()
	if driver then return end
	driver = CreateFrame("Frame")
	local waited, pace = 0, STEP
	-- Runs every frame while something moves, every STEP while waiting, and hides itself otherwise. Moving every STEP
	-- stutters at high frame rates.
	driver:SetScript("OnUpdate", Shy.Clocked("drawer: each step", function(self, elapsed)
		waited = waited + elapsed
		if waited < pace then return end
		-- The first step after a rest is a short one, so the drawer doesn't jump.
		local dt = resting and STEP or waited
		stirred = false
		local busy, moved = D.Tick(dt)
		resting = not busy
		waited, pace = 0, moved and 0 or STEP
		if not (busy or stirred) then self:Hide() end
	end))
	if Shy.Hover and Shy.Hover.OnCursor then
		Shy.Hover.OnCursor(Stir, function() return not editing and not unlocked and not covered and #order > 0 end)
	end
	if Shy.HUD.WindowsChanged then hooksecurefunc(Shy.HUD, "WindowsChanged", Stir) end
	Shy:On("SHY_HUD_MOVED", Stir)
	Shy:On("SHY_HUD_RESIZED", Stir)
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		editing = true
		D.ApplyAll()
	end, D)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		editing = false
		D.ApplyAll()
	end, D)
	Shy:On("SHY_HUD_LAYOUT", function(on)
		unlocked = on and true or false
		if not unlocked then picked = nil end
		D.ApplyAll()
	end)
	Shy:On("SHY_HUD_PICKED", function(box)
		picked = box
		if not unlocked then return end
		for _, d in ipairs(order) do
			if d.on and d.over and Out(d) ~= (d.want == true) then d:Apply() end
		end
	end)
	Shy:On("SHY_HUD_COVERED", function(on)
		covered = on and true or false
		D.ApplyAll()
	end)
	-- Pins are saved per layout.
	hooksecurefunc(Shy.HUD.Act, "ApplyAll", D.ApplyAll)
	hooksecurefunc(Shy.HUD, "ResetAll", D.ApplyAll)
end

-- Makes the kind of pull the drawer's side needs. One that changes sides ends up with both kinds in d.pulls.
-- heads: it will be the panel's header.
local function MakePull(d, def, heads)
	local upright = d.side == "left" or d.side == "right"
	local pull = CreateFrame("Button", nil, d.handle)
	pull:SetFrameLevel(d.handle:GetFrameLevel() + 2)
	if upright then
		D.Handle(pull)
	else
		-- The background is a separate frame so Paint can hide it when the panel takes over.
		pull.plate = CreateFrame("Frame", nil, pull)
		pull.plate:SetAllPoints()
		local face = CreateFrame("Frame", nil, pull)
		face:SetAllPoints()
		face:SetFrameLevel(pull.plate:GetFrameLevel() + 1)
		pull.caret = face:CreateTexture(nil, "OVERLAY")
		UI.Mipped(pull.caret, Shy.MEDIA .. "GlyphCaret")
		UI.Panel(pull.plate, { hud = true, line = false, brackets = false })
		if def.carry and Shy.Chrome then Shy.Chrome.Bind(def.carry, pull.plate, "header") end
		pull.label = UI.Text(face, d.title, UI.TYPE.small, true, C.text)
		pull.label:SetPoint("CENTER")
		pull.caret:SetSize(CARET_STRIP, CARET_STRIP)
		pull.light = face:CreateTexture(nil, "ARTWORK")
		UI.Paint(pull.light, Theme.Accent)
		pull.light:Hide()
	end
	Look(pull, false)
	pull:SetScript("OnClick", function()
		if def.carry and Shy.HUD.WasDragged(def.carry) then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		d:Toggle()
	end)
	pull:SetScript("OnEnter", function(self) Look(self, true) end)
	pull:SetScript("OnLeave", function(self) Look(self, false) end)
	if def.help and not heads then UI.Help(pull, d.title, def.help) end
	if def.carry then Shy.HUD.Carry(def.carry, pull) end
	d.pulls[upright and "upright" or "level"] = pull
	d.pull = pull
	Light(d)
	return pull
end

-- Switches to the side def.side() returns now, and to the right pull. Dress places it.
function Turn(d)
	local side = d.sideOf()
	if not side or side == d.side then return end
	d.side = side
	local was = d.pull
	local kind = (side == "left" or side == "right") and "upright" or "level"
	local pull = d.pulls[kind] or MakePull(d, d.def, false)
	if was ~= pull then
		was:Hide()
		was.shyStood = nil
		pull:Show()
		pull:SetAlpha(d.reveal)
		pull:EnableMouse(d.reveal > 0 and not d.yields)
	end
	d.pull = pull
	pull.shyStood, pull.turned = nil, nil
	Light(d)
end

function D.Create(def)
	assert(def and def.id and not drawers[def.id], "a drawer needs a unique id")
	Start()
	local sideOf = type(def.side) == "function" and def.side or nil
	local d = setmetatable({
		id = def.id, title = def.title or "", side = sideOf and (sideOf() or "left") or def.side or "top",
		default = def.default or "tucked", sideOf = sideOf, by = nil, hangFrom = def.by, def = def, pulls = {},
		frames = def.frames, rect = def.rect, grip = def.grip, near = def.near, housing = def.housing, wrap = def.wrap, shownFn = def.shown,
		pad = def.pad or PAD, held = def.held, paneled = def.paneled, catch = def.catch, onOut = def.onOut, onTucked = def.onTucked,
		carry = def.carry, list = {}, at = {}, bayAt = {}, gripAt = {}, level = 0, reveal = 0, want = false, on = false, over = def.over == true,
	}, Drawer)
	local handle = CreateFrame("Frame", "ShyDrawer" .. def.id:gsub("%W", ""), UIParent)
	handle:SetFrameStrata("HIGH")
	handle:EnableMouse(false)
	handle:Hide()
	d.handle = handle
	local catcher = CreateFrame("Frame", nil, handle)
	catcher:SetAllPoints()
	catcher:EnableMouse(true)
	catcher:Hide()
	d.catcher = catcher
	local upright = d.side == "left" or d.side == "right"
	local heads = def.grip ~= nil and not upright and not def.wrap and not sideOf
	local pull = MakePull(d, def, heads)
	if def.wrap then
		d.panel = def.wrap.frame
		drawers[def.id] = d
		order[#order + 1] = d
		return d
	end
	local panel = CreateFrame("Frame", nil, UIParent)
	panel:SetFrameStrata(def.over and "MEDIUM" or "LOW")
	panel:SetFrameLevel(def.over and 1 or 30)
	panel:EnableMouse(false)
	panel:Hide()
	if heads then
		d.make = { cap = true, title = UI.HEAD_STRIP, facets = false, hud = true, is = "drawer" }
	else
		d.make = { cap = true, facets = false, line = false, brackets = 10, hud = not def.over, bars = def.bars == true }
	end
	UI.Panel(panel, d.make)
	if def.carry and Shy.Chrome then Shy.Chrome.Bind(def.carry, panel) end
	if heads then
		d.headed = UI.HEAD_STRIP + UI.LINE   -- the header's height, with the line under it
		d.fold = UI.PieceHead(panel, { button = pull, title = d.title, box = def.carry })
		d.fold:SetShown(false)
	end
	d.panel = panel
	drawers[def.id] = d
	order[#order + 1] = d
	return d
end

function D.Find(id) return drawers[id] end

function D.Holding(frame)
	for _, d in ipairs(order) do
		if d.on and d.bay and not Held(d) and d.reveal > 0 then
			local f = frame
			while f do
				for _, held in ipairs(d.list) do
					if held == f then return d, d.pull end
				end
				f = f:GetParent()
			end
		end
	end
end

-- Replaces the drawer's default. nil goes back to the one it was made with. A pin saved for this layout still wins.
function D.SetDefault(id, mode)
	overrides[id] = mode
	local d = drawers[id]
	if d then d:Apply() end
end

-- SetDefault, and forgets the pin saved for this layout.
function D.Reset(id, mode)
	local d = drawers[id]
	local hud = Shy.core and Shy.core.db and Shy.core.db.hud
	if hud and d then hud[Key(d)] = nil end
	D.SetDefault(id, mode)
end

function D.ApplyAll()
	for _, d in ipairs(order) do
		if d.on or (d.shownFn and d.shownFn()) then d:Apply() end
	end
end
