-- Drawers: a piece of the screen that slides out of a pull and tucks away into it.
--
-- A drawer is a set of frames (the game's or ours) standing in a bay, a pull beside the bay, and a
-- panel of the console's make behind the frames that slides. The pull is on the bay's `side`, the edge
-- the drawer tucks toward: a drawer with its pull on the left slides out rightward and back leftward,
-- one with its pull on top slides down and back up. Tucked, only the pull shows. An upright pull is a
-- handle of steel in its middle (the rest takes the mouse unseen), a level one a strip saying what the
-- drawer holds; a level one at a grip of its own is the header of the panel, a console piece's, and folds as
-- every piece does (UI.PieceHead: its title, the caret after it pointing down while pinned out and onward while
-- tucked, the strip lit under the mouse); tucked, the panel is that header alone, UI.FOLDED tall, with no line
-- under it. The other pulls carry a chevron pointing the way a click sends the drawer.
-- A header whose box was let go of low on the screen (Shy.HUD.OpensUp) opens upward: the panel grows up from the box's
-- foot and the header rides on its top, so it never leaps to where it stands once out.
-- A click on the pull slides the drawer out (the panel grows from that edge, the frames fade in as it
-- covers them) and keeps it out; another click tucks it. Resting the mouse on it never moves it.
-- A header's click folds it as every piece folds (the quest card's): at once, with no slide, so what
-- hangs under it moves in that same frame and never jumps while the panel is still on its way.
-- The pin is kept per Edit Mode layout, beside Shy's pieces (ShyCoreDB.hud, the active layout's
-- table: Editor.lua switches it, Edit Mode's Revert puts it back).
--
--   Shy.Drawer.Create{ id, title, side = "top" | "bottom" | "left" | "right" | function() return side end,
--                      -- (a function: the side follows what it says, its pull turned to it as it is measured)
--                      default = "open" | "tucked",
--                      by = function() return frame end,   -- what the drawer hangs from (its pull, catcher and
--                                                          -- panel go where that goes, in the same frame), when it
--                                                          -- is carried by no box of its own
--                      frames = { frame, ... } | function() return { ... } end,
--                      rect = function() return left, bottom, right, top end,   -- the bay, UIParent units; nil:
--                                                                                -- nothing to show; false: secret, keep
--                      grip = function() return left, bottom, right, top end,   -- where the pull stands; without one
--                                                                                -- it is a strip inside the bay's side
--                      near = function() return true end,   -- the pull shows only while this says so (or the mouse
--                                                           -- is on the pull or the drawer); without one, always
--                      housing = frame | nil,   -- a panel of the caller's over the bay, kept out of sight
--                                               -- while the drawer draws its own, sliding one
--                      wrap = housing | nil,    -- a housing of the caller's (Shy.Housings): the drawer draws no
--                                               -- panel of its own and slides that one (h:Out), so there is one
--                                               -- frame behind what it holds and never a second one to go stale;
--                                               -- the bay is that housing's whole rect (h:Rect)
--                      over = true,             -- the drawer slides out over other pieces: its panel stands over
--                                               -- them, solid while it does (pinned or held out it has room
--                                               -- of its own, and the opacity setting's fill)
--                      pad = 5,                 -- the panel's reach past the bay (0: the bay is the panel)
--                      bars = true,             -- it holds action bars: its panel wears the look's bars' frame
--                      held = function() return false end,     -- true: out always, with no pull (a switch of
--                                                              -- the caller's turned the drawer off)
--                      paneled = function() return true end,   -- false: no panel is drawn
--                      help = "...",            -- a sentence for the pull's hover
--                      carry = box,             -- a Shy.HUD box the pull drags, like a window's title bar
--                                               -- (a click that ends a drag leaves the drawer as it is)
--                      catch = function() return true end,     -- false: no catcher is needed (the caller has put
--                                                              -- the frames out of the mouse's way itself)
--                      onOut = function(d) end,       -- the drawer starts out of its pull (before anything shows)
--                      onTucked = function(d) end,    -- the drawer is all the way in
--                      shown = function() return true end }   -- whether the drawer is in use at all
--   d:Touch()        measure again next frame and once settled (the frames laid out, a layout applied)
--   d:Apply()        measure now and show the drawer's state, with no motion
--   d:Sync()         measure now, keeping the drawer as it is (mid-slide, out under the mouse); its state is
--                    shown afresh only when it comes into use or goes out of it
--   d:SetShown(on)   off: the frames and the caller's panel get their own alpha back and the pull goes
--   d:IsOpen()       pinned out
--   d:Pin(open)      pin it out or tuck it, and keep that for this layout
--   d:Toggle()
--   Shy.Drawer.Find(id)   Shy.Drawer.SetDefault(id, mode)   Shy.Drawer.Reset(id, mode)   Shy.Drawer.ApplyAll()
--   Shy.Drawer.Holding(frame)   the drawer in use that holds this frame (or a frame it is in) and shows a pull,
--                    and that pull: what points at something a drawer may tuck away points at its pull
--   Shy.Drawer.Tick(dt)   a moment passes (the driver's OnUpdate)
-- Bus: "SHY_DRAWER" (id, open) when a drawer is pinned or tucked.
--
-- Rules. A frame is faded with SetAlpha and nothing else: never shown, hidden, moved or reparented,
-- so a protected frame (an action bar) can be in a drawer and tucked in a fight; what moves is the
-- drawer's own panel. While its frames are out of sight a catcher of ours lies over the bay, so no
-- button nobody can see is clicked. The pull, the catcher and the panel are plain frames placed by
-- coordinates, never anchored to a frame of the game's. A frame is in one fader: a drawer's frames
-- are not Immersion's pieces (its fade of UIParent multiplies into theirs by itself). The frames'
-- own alpha is followed through a post-hook on SetAlpha and laid under the drawer's, as Immersion
-- does. In Edit Mode and in layout mode every drawer is out. Keys still press what a tucked drawer holds.

local Shy = Shy
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors
local max, min, floor = math.max, math.min, math.floor

local D = {}
Shy.Drawer = D

D.STRIP = 12            -- the pull's thickness
D.PIN = 30              -- a pull with no grip of its own: the tab's length while pinned out
D.LINGER = Shy.UI.MOTION.linger   -- seconds the drawer stays out after the mouse leaves it
D.OUT, D.BACK = Shy.UI.MOTION.slow, Shy.UI.MOTION.fade    -- seconds to slide out and to slide back
D.SHOW, D.HIDE = Shy.UI.MOTION.quick, 0.25   -- seconds for a pull to come up and to go
local PAD = 5           -- the panel's reach past the bay, unless the caller says
local SETTLE = 0.3      -- the frames have laid out by now
local STEP = 0.02       -- the driver looks this often while anything is under way
local REST = 0.25       -- ... and this often while the mouse alone holds a drawer out
local resting = false   -- every drawer at rest, as the last step left them
local stirred = false   -- something was said to a drawer since: looked at on the next frame, mouse or no
local EMPTY = {}
local scratch = {}      -- Measure's own: the frames a drawer keeps, while it looks

local drawers, order = {}, {}
local fading = {}       -- frame -> the drawer fading it
local base = {}         -- frame -> its own alpha, the one its owner set
local hooked = {}       -- frames whose SetAlpha is followed
local overrides = {}    -- id -> "open" | "tucked", set by an addon over the drawer's own default
local writing = false
local editing, unlocked = false, false
local covered = false   -- the world map has the whole screen (Shy.HUD's SHY_HUD_COVERED)
local driver

-- Something was said to a drawer, or the mouse moved: the driver looks again (it rests with nothing under way).
-- (Stirred already, it is awake: it rests only once a look finds nothing stirred.)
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

-- The slide, eased: out quick and settling. Whatever else slides as a drawer does takes it (D.Ease, D.OUT, D.BACK).
local function Ease(p)
	return 1 - (1 - p) * (1 - p)
end
D.Ease = Ease

-- The frames come up over the second half of the slide, once the panel is under them.
local function Fade(p)
	if p <= 0.5 then return 0 end
	return (p - 0.5) * 2
end

-- (Kept on the drawer: read at every step, and joined each time it was a string made and thrown away.)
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

-- Pinned out: as saved for this layout, else as the addon or the drawer itself says.
local function Pinned(d)
	local saved = Saved(d)
	if saved and saved.open ~= nil then return saved.open == true end
	return (overrides[d.id] or d.default) == "open"
end

local function Held(d)
	return d.held ~= nil and d.held() == true
end

-- Under the world map at full screen (covered) every drawer is away: tucked, with no pull.
local function Out(d)
	return not covered and (Pinned(d) or editing or unlocked or Held(d))
end

-- A level pull standing at a grip of its own is the header of the panel's housing: the panel runs from the
-- pull's far edge and is exactly as wide as the pull, the pull's rect alone while tucked, so the two are one
-- piece (the pull's own housing steps aside, Paint). Held out there is no pull, and the panel is the bay's
-- alone, its header put away.
local function Joined(d)
	return d.gripRect ~= nil and (d.side == "top" or d.side == "bottom") and not Held(d)
end

-- Stood at x, y on the screen. Hung from the box that carries it, where it has one (d.by, its bottom left at
-- d.ox, d.oy as Measure found it): the engine moves the drawer with the box, so a drag never leaves it behind.
-- Sized w, h. Each of the drawer's own frames keeps where and how big it was put: a drawer measured again where it
-- stands (a piece let go where it was) sets nothing. (A pull laid another way forgets it: Unstood.)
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

-- A header that opens upward rides on its panel: the pull stands on the panel's top as it slides, from its box's
-- foot (where it is tucked) to where it stands once out.
local function Ride(d, g, bottom)
	local gh = g[4] - g[2]
	Put(d, d.pull, g[1], bottom, g[3] - g[1], gh)
	d.at[2], d.at[4] = bottom, bottom + gh
end

-- The panel slid out `p` of the way from the pull's edge across the bay.
local function Slide(d, p)
	-- (A housing of the caller's slides itself: tucked all the way it is hidden, never left at alpha 0.)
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
			-- Let go of low on the screen it opens upward: its foot stays, and the header rides up as the panel
			-- grows (and down as it tucks), never leaping to where it stands once out.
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
	-- The frames are the panel's content (a look with a well sinks them, its rim round them), never nearer an
	-- edge than they stand out (so the rim keeps its width while the panel slides). Headed by the pull, the
	-- panel's head and its well are the look's zones instead.
	local h, holds, bay = d.panel.shyLook, d.holds, d.bay
	if holds and not Joined(d) then
		-- Out all the way the panel is the bay and its pad: how far in the frames stand then, on each side.
		local ol, ob = holds[1] - max(0, bay[1] - pad), holds[2] - max(0, bay[2] - pad)
		local orr, ot = min(W, bay[3] + pad) - holds[3], min(H, bay[4] + pad) - holds[4]
		-- (One table a drawer, written over each step: a slide is many steps.)
		local keep = d.keepIn or {}
		d.keepIn = keep
		keep[1], keep[2], keep[3], keep[4] = max(holds[1] - pl, ol), max(pt - holds[4], ot), max(pr - holds[3], orr), max(holds[2] - pb, ob)
		UI.LookContent(h, keep)
	else
		UI.LookContent(h, nil)
	end
	-- Headed by the pull, the panel is the pull's housing too: there while the pull is, slid out or not; its line
	-- comes with the content under it, so tucked it is the header alone (UI.FoldLine).
	if Joined(d) then
		panel:SetAlpha(p > 0.001 and 1 or d.reveal)
		panel:SetShown(p > 0.001 or d.reveal > 0)
		UI.FoldLine(panel, p > 0.001)
	else
		panel:SetAlpha(1)
		panel:SetShown(p > 0.001 and (d.paneled == nil or d.paneled() == true))
	end
end

-- The frames' alpha: their own, times how far the drawer is out; the panel slid that far.
local function Paint(d)
	local fade = Fade(d.level)
	writing = true
	for _, frame in ipairs(d.list) do frame:SetAlpha((base[frame] or 1) * fade) end
	if d.house then d.house:SetAlpha(0) end
	writing = false
	if d.bay then Slide(d, d.level) end
	-- Joined to the panel, the pull's housing gives way to the panel's: one piece.
	if d.pull.plate then d.pull.plate:SetShown(not (d.bay ~= nil and Joined(d))) end
	-- No catcher under the full-screen map: it would lie over the map and take the map's clicks.
	d.catcher:SetShown(d.bay ~= nil and fade <= 0 and not covered and (d.catch == nil or d.catch() == true))
end

-- Says so when the drawer starts out of its pull, and when it is all the way in.
local function Tell(d)
	local out = d.want == true or d.level > 0
	if out == d.told then return end
	d.told = out
	local fn = out and d.onOut or d.onTucked
	if fn then fn(d) end
end

-- An owner setting its frame's alpha while it is in a drawer: kept as the frame's own, the drawer laid over it.
-- (Only that frame is laid again: the panel, the pull and the catcher stand as they did. The game sets a bar's
-- alpha again and again, and each time the whole drawer was painted and its panel's look fitted anew.)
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

-- A frame let out of a drawer gets its own alpha back.
local function Release(frame)
	fading[frame] = nil
	writing = true
	frame:SetAlpha(base[frame] or 1)
	writing = false
end

-- A pull's chevron points the way a click sends the drawer: out of the pull, or back into it while pinned.
-- An upright pull is a handle of steel standing in the seam (PullRim, PullFill: 10 x 40 at two texels a unit).
local KNOB_W, KNOB_H = 10, 40
local CARET_STRIP = 10   -- the caret glyph's own size
local TURN = { right = math.pi / 2, left = -math.pi / 2, up = math.pi, down = 0 }
local AWAY = { left = "right", right = "left", top = "down", bottom = "up" }
local BACK = { left = "left", right = "right", top = "up", bottom = "down" }
local PUSH = { right = { 1, 0 }, left = { -1, 0 }, up = { 0, 1 }, down = { 0, -1 } }

-- The handle: its round ends keep their shape at any height (only the straight middle stretches), and it stands on
-- whole pixels, so its edges stay crisp. The chevron is the glyph's own size, clear of the bevel, raised off the
-- steel by a shade a pixel under it. Open (what it pulls is out), the steel holds your color and the chevron is
-- bright; shut (put away), steel and chevron go dark, so either reads at a glance. Under the mouse the rim and
-- chevron light and the steel takes a glow; pressed, the chevron gives a pixel the way it points.
local HANDLE = {
	ends = 10,       -- texels the art's round ends take, top and bottom (its radius at two texels a unit)
	sides = 4,       -- texels at either side, drawn as they are
	shade = 0.55,    -- the chevron's shade
	glow = 0.16,     -- the steel's light under the mouse
	lamp = 0.24,     -- your color in the steel while open
	dark = 0.5,      -- the steel's and rim's light while shut
}

-- A color at `k` of its light, asked afresh as the theme changes.
local function Dark(color, k)
	return function() return color[1] * k, color[2] * k, color[3] * k end
end

local function Px(pull)
	local per = Shy.Per(pull)
	return per and 1 / per or 1
end

-- The chevron and its shade, a pixel the way it points while pressed.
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

-- The handle on a button of yours, the one every upright pull wears (a drawer's, the buffs' beside the minimap):
-- the steel in its middle, the chevron on it. The whole button takes the mouse.
--   Shy.Drawer.Handle(button)        makes it (button.fill, .rim, .caret)
--   Shy.Drawer.HandleLook(button, over)   lit under the mouse, or at rest
--   Shy.Drawer.HandleOpen(button, open)   what it pulls is out (your color in its steel) or put away (dark)
--   Shy.Drawer.HandlePoint(button, way)   the chevron points "left", "right", "up" or "down"
--   Shy.Drawer.HandlePoint(button, way, from, p)   turning from `from` to `way`, `p` of the way there (0 to 1)
--   Shy.Drawer.HandleFit(button, tall)    the steel no taller than the button, or KNOB_H at most, on whole pixels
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

-- The pull's light: a line along the edge facing the drawer, lit while the drawer is pinned out.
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

-- The panel of a drawer that slides out over other pieces is solid only while it is over them: out for
-- good (pinned, or held out), or a header tucked in, it stands in room of its own, as see-through as
-- every other panel.
local function Ground(d)
	if not d.over or d.wrap then return end
	local roomy = Pinned(d) or Held(d) or (d.headed ~= nil and d.level <= 0)
	if roomy == d.roomy then return end
	d.roomy = roomy
	if d.panel.shyStrip then d.panel.shyStripColor = roomy and C.hudStrip or C.bgHot end
	-- (Its own make, only the fill changed: the housing and its look stay as they are.)
	UI.SetFill(d.panel, roomy and C.hud or C.panel)
end

-- The pull: at its grip, or a strip inside the bay's side (a tab at the strip's end while pinned).
local function Dress(d)
	Ground(d)
	local pull, side, pinned = d.pull, d.side, Pinned(d)
	local upright = side == "left" or side == "right"
	local tall   -- an upright pull's height, for its handle
	-- (d.at: where the pull stands, left, bottom, right, top on the screen, for Lidded.)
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
	-- Heading the panel, the pull is the piece's header: the panel's strip and line (put away while there is
	-- none to head), the title and the chevron on its middle as on every piece.
	local joined = Joined(d)
	-- (Its header as tall as its dress says, where a look dresses a drawer's: UI.PieceDress "drawer".)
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
	-- A strip says what it holds; the short tab of a pinned one has room for the chevron alone. (The chevron is
	-- placed again only when it moves: a drawer measured where it stands sets nothing.)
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

-- Where the bay is now, and the handle over it.
-- Where the drawer's frames stand, all together: { left, bottom, right, top } in UIParent units, or nil (none on
-- screen, or a rect the game keeps to itself).
-- (One table a drawer, written over at each look: a drawer in hand is measured every frame.)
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

local Turn   -- (below, with the pulls it makes)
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
	if l == false then return end   -- secret: the handle stays where it was
	d.gripRect = nil
	if d.grip then
		local gl, gb, gr, gt = d.grip()
		if gl then
			local g = d.gripAt
			g[1], g[2], g[3], g[4] = gl, gb, gr, gt
			d.gripRect = g
		end
	end
	-- Clamped to the screen, like the console's housings. Not up and down for a header that opens upward: tucked low
	-- on the screen, its box is the header alone and what it holds hangs under it, past the screen's foot. That bay
	-- says how tall the panel grows, and the header stays where it stands.
	local W, H = UIParent:GetWidth(), UIParent:GetHeight()
	local upward = d.gripRect ~= nil and Joined(d) and d.side == "top" and d.carry ~= nil and Shy.HUD.OpensUp(d.carry)
	if l ~= nil then
		l, r = max(0, l), min(W, r)
		if not upward then b, t = max(0, b), min(H, t) end
	end
	if l == nil or #d.list == 0 or r - l < 1 or t - b < 1 then
		d.bay, d.gripRect = nil, nil
		d.handle:Hide()
		if not d.wrap then d.panel:Hide() end   -- (a housing of the caller's stays the caller's)
		return
	end
	local bay = d.bayAt
	bay[1], bay[2], bay[3], bay[4] = l, b, r, t
	d.bay = bay
	d.holds = Holds(d)
	-- Where the box that carries it stands now: everything of the drawer hangs from it (Put).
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

-- How much of the pull shows.
local function Reveal(d, reveal)
	d.reveal = reveal
	d.pull:SetAlpha(reveal)
	d.pull:EnableMouse(reveal > 0 and not d.yields)
	if d.bay and Joined(d) then Slide(d, d.level) end   -- the header is the panel's: it comes and goes with the pull
end

-- A window lies over the pieces of the screen, a drawer with them; the pull and the catcher stand a layer
-- above it, over the game's frames. So the mouse on a window is on nothing of a drawer's (Shy.HUD.OverWindow):
-- its catcher and its pull let the mouse through to the window, and it does not come out for it.
local function Yield(d, on)
	d.yields = on or nil
	d.catcher:EnableMouse(not on)
	d.pull:EnableMouse(d.reveal > 0 and not on)
end

-- And a pull a window lies over is away while it does: it would be drawn across the window.
local function Lidded(d)
	local at = d.at
	return at[1] ~= nil and Shy.HUD.WindowOn(at[1], at[2], at[3], at[4])
end

-- A moment passes: every drawer pinned out (or out while the screen is being arranged) slides out, and every
-- other slides back a moment after. The mouse moves none of them. A pull with a `near` shows only while that says
-- so, or while the mouse is on it or its drawer.
-- Returns whether anything is under way (a drawer sliding or waiting to slide back, a pull coming or going, a
-- piece in hand), and whether anything moved. With nothing under way the driver rests: it looks again as the mouse
-- moves, a window comes or goes, or something is said to a drawer.
function D.Tick(dt)
	if covered then return false, false end   -- away, as ApplyAll left them
	local busy, moved = false, false
	-- (While the screen is being arranged every drawer is out and its pull is the arranging's.)
	local arranging = editing or unlocked
	local windowed = not arranging and Shy.HUD.OverWindow()
	-- A piece dragged, or sized by a handle (the quest card's foot drawn down over the menu's pull): the mouse is
	-- that piece's until it is let go. A drawer goes on to where it was going, and neither comes out nor is let
	-- go of for a mouse that only passes over it; no pull comes up for it either.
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
				-- (The pull stands as it did while the panel slides: only the panel's ground follows the slide.)
				if turned then Dress(d) else Ground(d) end
				Paint(d)
				busy = true
			end
			-- (On its way out, or out with nothing holding it: it slides back once its moment is up.)
			if inHand or (want and level < 1) or (not want and level > 0) then busy = true end
			-- The pull: none while the drawer is held out, always while the screen is arranged, none under a window;
			-- else while it has nothing to be near, or is near it (as it was, while a piece is in hand: nil).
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

-- (Its two timers are made once a drawer: a touch makes nothing.)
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

-- The drawer's state as it stands, with no motion: out while pinned (or the screen is being arranged), else tucked.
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
	if self.wrap then self.wrap:Out(self.side, 1) else self.panel:Hide() end   -- (the caller's housing: all of it, theirs again)
	self.want, self.level = true, 1   -- no drawer: its frames are simply there
	Tell(self)
end

function Drawer:IsOpen() return Pinned(self) end

-- Pinned out or tucked by hand: the drawer slides there from where it is. Headed by its pull, it is there at
-- once: a piece's header folds it in one frame.
function Drawer:Pin(open)
	local hud = Shy.core and Shy.core.db and Shy.core.db.hud
	if hud then hud[Key(self)] = { open = open and true or false } end
	self.want = Out(self)
	self.linger = D.LINGER
	local folds = self.bay ~= nil and Joined(self)
	if folds then self.level = self.want and 1 or 0 end
	Stir()
	Tell(self)
	if self.bay then Dress(self) end   -- nothing on screen: dressed when it is measured there
	if folds then Paint(self) end
	Shy:Fire("SHY_DRAWER", self.id, Pinned(self))
end

function Drawer:Toggle() self:Pin(not Pinned(self)) end

local function Start()
	if driver then return end
	driver = CreateFrame("Frame")
	local waited, pace = 0, STEP
	-- With every drawer at rest nothing changes but by the mouse (onto a pull, off a drawer), by a window coming or
	-- going, or by something said to a drawer: each stirs the driver, which looks once and rests again, hidden.
	-- While the mouse alone holds a drawer out it looks every REST seconds too, for what goes from under a still mouse.
	-- While something moves (a panel sliding, a pull fading) it steps every frame: at STEP a fast screen showed each
	-- place two frames running, and the slide stuttered. Waiting (to tuck, for a piece let go) is STEP enough.
	driver:SetScript("OnUpdate", Shy.Clocked("drawer: each step", function(self, elapsed)
		waited = waited + elapsed
		if waited < (stirred and min(pace, STEP) or pace) then return end
		-- (Its first step after a rest is one step long: a drawer woken slides, it doesn't leap.)
		local dt = resting and STEP or waited
		stirred = false
		local busy, moved = D.Tick(dt)
		resting = not busy
		waited, pace = 0, (moved and 0) or (busy and STEP) or REST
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
		D.ApplyAll()
	end)
	Shy:On("SHY_HUD_COVERED", function(on)
		covered = on and true or false
		D.ApplyAll()
	end)
	-- Another layout's table, or one put back (Editor.lua's Follow and Revert, HUD.ResetAll): the pins re-read.
	hooksecurefunc(Shy.HUD.Act, "ApplyAll", D.ApplyAll)
	hooksecurefunc(Shy.HUD, "ResetAll", D.ApplyAll)
end

-- The pull for the drawer's side as it is now: an upright one (a handle) or a level one (a strip). A drawer whose
-- side follows its dock makes the other kind the first time it turns, and keeps both (d.pulls).
local function MakePull(d, def, heads)
	local upright = d.side == "left" or d.side == "right"
	local pull = CreateFrame("Button", nil, d.handle)
	pull:SetFrameLevel(d.handle:GetFrameLevel() + 2)
	-- A level pull's housing is a frame of its own (it gives way to the panel's, Paint), its words and
	-- chevron on a face over it.
	if upright then
		-- The whole pull takes the mouse; only the handle in its middle is drawn.
		D.Handle(pull)
	else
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

-- A drawer whose side follows its dock (def.side a function): turned to the side it says, its pull of that kind
-- shown and the other put away. Laid again from scratch (Dress places it).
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
	assert(def and def.id and not drawers[def.id], "a drawer needs an id of its own")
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
	-- Over the bay while its frames are out of sight: nothing nobody can see takes a click.
	local catcher = CreateFrame("Frame", nil, handle)
	catcher:SetAllPoints()
	catcher:EnableMouse(true)
	catcher:Hide()
	d.catcher = catcher
	local upright = d.side == "left" or d.side == "right"
	-- At a grip of its own a level pull may head the panel, folding it as every piece folds. (Not a housing of the
	-- caller's, nor a drawer that turns: that one is its own piece, with no header.)
	local heads = def.grip ~= nil and not upright and not def.wrap and not sideOf
	local pull = MakePull(d, def, heads)
	-- The sliding panel: the console's make, under the frames it carries. One that slides out over
	-- other pieces is solid and stands over them (the game's buttons are a level above still). One a
	-- level pull may head is a console piece with a header (d.headed: top edge to its line's foot).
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
	-- (Its make, kept: laid again with another fill as it slides over other pieces or stands in its own room, Ground.)
	if heads then
		d.make = { cap = true, title = UI.HEAD_STRIP, facets = false, hud = true, is = "drawer" }
	else
		d.make = { cap = true, facets = false, line = false, brackets = 10, hud = not def.over, bars = def.bars == true }
	end
	UI.Panel(panel, d.make)
	if def.carry and Shy.Chrome then Shy.Chrome.Bind(def.carry, panel) end
	if heads then
		d.headed = UI.HEAD_STRIP + UI.LINE
		d.fold = UI.PieceHead(panel, { button = pull, title = d.title, box = def.carry })   -- (its caret: up where its box opens upward)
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

-- An addon's own default for a drawer, over the one it was made with (a layout's choice).
function D.SetDefault(id, mode)
	overrides[id] = mode
	local d = drawers[id]
	if d then d:Apply() end
end

-- Back to a default: the pin kept for this layout is dropped.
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
