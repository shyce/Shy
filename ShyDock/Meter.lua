-- Places the game's damage meter while none of our layouts is in use (they place it themselves) and no gamepad preset
-- does (Shy.PadScreen.Meters).
--
-- It goes at the bottom right, opposite chat and the same size, and gets smaller to clear side bars and your target's
-- and focus frames. ShyThreat's meter goes on top of it at the same width. On a short screen both get shorter to leave
-- room for the quests above, and the quests get a height limit. Nothing moves in combat.
--
-- Only a meter we turned on, or one you asked us to place, is moved (Ours). One you moved in Edit Mode is left alone.
--
--   M.Apply()         places it now. M.Soon() does next frame.
--   M.Homed()         true while it's in our place, or a gamepad preset's
--   T:MeterCorner()   returns the place without moving anything, for a gamepad preset
-- Bus: "SHY_METER_HOMED" (homed) when that changes.

local ADDON, ns = ...
local HUD = Shy.HUD

local M = {}
ns.Meter = M

local THREAT = "shythreat"
local homed = false
local said = false   -- the last SHY_METER_HOMED
local owed = false   -- run Apply after combat

-- Whether a gamepad preset places both meters.
local function Preset()
	local P = Shy.PadScreen
	return P ~= nil and P.Meters ~= nil and P.Meters() == true
end

function M.Homed() return homed or Preset() end

local function Say()
	local now = M.Homed()
	if now == said then return end
	said = now
	Shy:Fire("SHY_METER_HOMED", now)
end

-- Returns left, bottom, right, top in UIParent units, or nil. Every rect below is in this order.
local function Rect(frame)
	if not (frame and frame.GetScaledRect) then return nil end
	local l, b, r, t = Shy.UI.ScreenRect(frame, true)
	if not l then return nil end
	return l, b, r, t
end

-- The rect of the visible border, which can be bigger than the frame.
local function Edges(frame)
	local box = frame and HUD.Adopted(frame)
	return Rect(box and HUD.Face(box) or frame)
end

-- While M.Picture runs: the rects of another layout, used instead of the ones on your screen. See there.
local drawn

-- Returns the left and bottom of chat's frame, then the rect of its border. nil if it can't be read.
local function Chat()
	local fl, fb, fr, ft = Rect(ChatFrame1)
	local cl, cb, cr, ct = Edges(ChatFrame1)
	if not drawn then return fl, fb, cl, cb, cr, ct end
	local at = drawn.chat
	if not at then return nil end
	if not (fl and cl) then return at[1], at[2], at[1], at[2], at[3], at[4] end
	return at[1], at[2], at[1] + cl - fl, at[2] + cb - fb, at[3] + cr - fr, at[4] + ct - ft
end

-- Whether you moved or changed the meter in Edit Mode.
local METER_SYS
local function Yours()
	if not METER_SYS then METER_SYS = { { Enum.EditModeSystem.DamageMeter } } end
	return ns.Layout.AsShipped(METER_SYS) == false
end

-- Whether a rect is in the screen's bottom left quarter.
local function Cornered(l, b, r, t)
	return (l + r) / 2 < UIParent:GetWidth() / 2 and (b + t) / 2 < UIParent:GetHeight() / 2
end

-- Whether chat is still in the game's default place.
local CHAT_SYS
local function Untouched()
	if not CHAT_SYS then CHAT_SYS = { { Enum.EditModeSystem.ChatFrame } } end
	local chat = HUD.Adopted(ChatFrame1)
	return not ((chat ~= nil and ns.Placed(chat)) or ns.Layout.AsShipped(CHAT_SYS) == false)
end

-- Returns the left and bottom of chat's default place, or l, b if it can't be read.
local function Shipped(l, b)
	local a = ns.Layout.ShippedAnchor(Enum.EditModeSystem.ChatFrame)
	if a and a.point == "BOTTOMLEFT" and a.relativePoint == "BOTTOMLEFT" and type(a.offsetX) == "number" and type(a.offsetY) == "number" then
		return a.offsetX, a.offsetY
	end
	return l, b
end

-- Returns the rect for the meter's border, opposite chat, or nil while chat can't be read. If chat isn't at the bottom
-- left, it goes opposite chat's default place.
-- Older characters (no char.meterAcross) only get it opposite chat while chat hasn't been moved, so an update doesn't
-- move their meter. `anew` skips that.
local function Place(anew)
	local fl, fb, cl, cb, cr, ct = Chat()
	if not (cl and fl) then return nil end
	local x, y = cl, cb
	local across = Cornered(cl, cb, cr, ct)
	if not anew and ns.char.meterAcross ~= true then across = Untouched() end
	if not across then
		x, y = Shipped(fl, fb)
		x, y = x + cl - fl, y + cb - fb
	end
	local right = UIParent:GetWidth() - x
	return right - (cr - cl), y, right, y + ct - cb
end

-- Narrows a rect to end left of any side bars in it. Moves it left if that's less than M.LEAST.
local SIDE_BARS = { "bar4", "bar5" }
M.LEAST = 200   -- the narrowest the game lets its meter be
local function SideRect(id)
	if drawn then
		local at = drawn[id]
		if at then return at[1], at[2], at[3], at[4] end
		return nil
	end
	local bar = Shy.Bars.Get(id)
	if bar and bar.frame and Shy.Bars.Stands(id) then return Rect(bar.frame) end
end
local function Beside(l, b, r, t)
	if not l then return l, b, r, t end
	local edge
	for _, id in ipairs(SIDE_BARS) do
		local bl, bb, br, bt = SideRect(id)
		if bl and bt - bb > br - bl and bl > UIParent:GetWidth() / 2 and bl < r and br > l and bb < t and bt > b then
			edge = math.min(edge or bl, bl)
		end
	end
	if not edge then return l, b, r, t end
	r = edge - (ns.T:Reach() or 0) - ns.Console.SEAM
	return math.min(l, r - M.LEAST), b, r, t
end

-- Narrows a rect from the left to clear unit frames in it, or lowers its top if that's too narrow. Frames you moved
-- there yourself are ignored.
local UNITS = { "shyframes-target", "shyframes-targettarget", "shyframes-focus" }
local GAMES = { ["shyframes-target"] = "TargetFrame", ["shyframes-targettarget"] = "TargetFrame", ["shyframes-focus"] = "FocusFrame" }
local ACROSS, UP = { LEFT = 0, RIGHT = 1 }, { BOTTOM = 0, TOP = 1 }
-- Where an anchor point is on a rect: 0 to 1 from the left, and from the bottom.
local function Corner(point)
	return ACROSS[point:match("LEFT$") or point:match("RIGHT$") or ""] or 0.5, UP[point:match("^BOTTOM") or point:match("^TOP") or ""] or 0.5
end
-- How far the game's frame on `id` is from its place in the game's Modern layout. 0, 0 if you're not on Classic.
-- Only the unit frames differ between the two, so on Classic the meters go where they would on Modern.
local function FromModern(id)
	local Which, L = Enum.EditModePresetLayouts, ns.Layout
	if not L.OnPreset(Which.Classic) then return 0, 0 end
	local frame, modern = _G[GAMES[id]], L.Shipped(Which.Modern)
	local a = frame and modern and L.ShippedAt(modern, frame)
	local l, b, r, t = Rect(frame)
	if not (a and l) then return 0, 0 end
	local fx, fy = Corner(a.point)
	local sx, sy = Corner(a.relativePoint)
	return sx * UIParent:GetWidth() + (a.offsetX or 0) - fx * (r - l) - l, sy * UIParent:GetHeight() + (a.offsetY or 0) - fy * (t - b) - b
end
local function UnitRect(id)
	if drawn then
		local at = drawn.units and drawn.units[id:match("%-(%a+)$")]
		if at then return at[1], at[2], at[3], at[4] end
		return nil
	end
	local box = HUD.Find(id)
	if not (box and HUD.InLayout(box)) then return nil end
	-- On the gamepad screen ShyCore saves a place for every frame, so a saved place doesn't mean you moved it.
	if HUD.IsPlaced(box) and not (Shy.PadScreen and Shy.PadScreen.On()) then return nil end
	local l, b, r, t = Rect(box)
	if not l then return nil end
	local x, y = FromModern(id)
	return l + x, b + y, r + x, t + y
end
-- The rects of the unit frames that count, in UNITS' order. They're read once per placing, because Share compares them
-- for every row it tries. Set units.read to false when a frame may have moved.
local units = { read = false, count = 0 }
local function Units()
	if units.read then return units end
	units.read, units.count = true, 0
	for _, id in ipairs(UNITS) do
		local l, b, r, t = UnitRect(id)
		if l then
			local n = units.count + 1
			local rect = units[n] or {}
			units.count, units[n] = n, rect
			rect[1], rect[2], rect[3], rect[4] = l, b, r, t
		end
	end
	return units
end
M.LOW = 80   -- never shorter than this
local function Short(l, b, r, t)
	if not l then return l, b, r, t end
	local seam, near = ns.Console.SEAM, Units()
	for i = 1, near.count do
		local unit = near[i]
		local ul, ub, ur, ut = unit[1], unit[2], unit[3], unit[4]
		if ul < r and ur > l and ub < t and ut > b then
			if r - ur - seam >= M.LEAST then
				l = ur + seam
			elseif ub - seam - b >= M.LOW then
				t = ub - seam
			end
		end
	end
	return l, b, r, t
end
local function Free(...) return Short(Beside(...)) end

-- Limits quests between l and r to the height above `top`. No l lifts the limit. Quests you placed yourself, or that a
-- layout placed (box.arranged), are left alone.
local QUESTS = { shyquest = true, ["shyquest-objectives"] = true }
local roomed = {}   -- id -> true while limited from here
local function Room(l, r, top)
	for id in pairs(QUESTS) do
		local box = HUD.Find(id)
		if box and box.room and not box.arranged then
			local ql, _, qr, qt
			if l and not HUD.IsPlaced(box) then ql, _, qr, qt = Rect(box) end
			if ql and ql < r and qr > l and qt > top then
				roomed[id] = true
				box.room(qt - top - ns.Console.SEAM)
			elseif roomed[id] then
				roomed[id] = nil
				box.room(nil)
			end
		else
			roomed[id] = nil
		end
	end
end

-- The highest the threat meter may reach between l and r: the quests there keep their planned height (Console.QUESTS).
local function Ceiling(l, r)
	local ceiling = math.huge
	if drawn then
		local at = drawn.quests
		if at and at[1] < r and at[2] > l then ceiling = at[3] - ns.Console.QUESTS - ns.Console.SEAM end
		return ceiling
	end
	for id in pairs(QUESTS) do
		local box = HUD.Find(id)
		if box and box.room and not HUD.IsPlaced(box) then
			local ql, _, qr, qt = Rect(box)
			if ql and ql < r and qr > l then ceiling = math.min(ceiling, qt - ns.Console.QUESTS - ns.Console.SEAM) end
		end
	end
	return ceiling
end

-- Fits the threat meter on top of the damage meter, whose border is l, b, r, t. It keeps clear of your target's and
-- focus frames: narrower from the left if it stays wide enough, else above them. If the quests need the room, the damage
-- meter gets shorter (unless `fixed`) before the threat meter loses a row.
-- Returns the damage meter's new top, then the threat meter's left, bottom and rows. Only t without a threat meter.
M.SHORT = 120   -- the shortest the game lets its meter be
local function Share(l, b, r, t, fixed)
	local box, piece = HUD.Find(THREAT), drawn and drawn.threat or ns.Parts.ThreatPiece()
	if not (box and piece) or (not drawn and ns.Placed(box)) then return t end
	local seam, least = ns.Console.SEAM, ns.Parts.THREAT_LEAST
	local ceiling, near = Ceiling(l, r), Units()
	local function Over(top, rows)
		local x, y, tall = l, top + seam, (piece.head + rows * piece.row) * piece.scale
		local again = true
		while again do
			again = false
			for i = 1, near.count do
				local unit = near[i]
				local ul, ub, ur, ut = unit[1], unit[2], unit[3], unit[4]
				if ul < r and ur + seam > x and ub < y + tall and ut + seam > y then
					if r - ur - seam >= M.LEAST then x = ur + seam else y = ut + seam end
					again = true
				end
			end
		end
		return x, y, y + tall - ceiling
	end
	for rows = piece.rows, least, -1 do
		local x, y, past = Over(t, rows)
		if past <= 0 then return t, x, y, rows end
		local lower = t - past
		if not fixed and lower - b >= M.SHORT then
			x, y, past = Over(lower, rows)
			if past <= 0 then return lower, x, y, rows end
		end
	end
	local x, y = Over(t, least)
	return t, x, y, least
end

-- Returns how far the meter's border is inside its frame: left, bottom, right, top. Folded, or shrunk to fit its bars
-- (box.tallAs), the border ends well above the frame's bottom, so the last normal value is used for that side.
local inset = { foot = 0 }
local function Insets(meter)
	local ml, mb, mr, mt = Rect(meter)
	local el, eb, er, et = Edges(meter)
	if not (ml and el) then return nil end
	local box = HUD.Adopted(meter)
	if not (box and (box.folded or box.tallAs)) then inset.foot = eb - mb end
	return el - ml, inset.foot, mr - er, mt - et
end

-- Returns the rect for the meter's frame, then the one for its border, then the threat meter's left, bottom and rows.
-- nil while something can't be read. s: the meter's scale.
local function Spot(meter, box, s)
	local l, b, r, t = Free(Place())
	local left, foot, right, top = Insets(meter)
	if not (l and left) then return nil end
	-- A size you gave it stays. The left edge holds unless that would push the right one past its place.
	local saved = HUD.Entry(box)
	local yours = saved ~= nil and saved.w ~= nil and saved.h ~= nil
	if yours then
		local wide = saved.w * s - left - right
		l = math.min(l, r - wide)
		r, t = l + wide, b - foot - top + saved.h * s
	end
	local x, y, rows
	t, x, y, rows = Share(l, b, r, t, yours)
	return l - left, b - foot, r + right, t + top, l, b, r, t, x, y, rows
end

-- Places the threat meter between l and r with its bottom at y and at most `rows` rows. No l gives it back the place and
-- width it had before.
local threat = { on = false }   -- on: placed here. width: its width before that. rows: its most rows
local function Threat(l, r, y, rows)
	local box = HUD.Find(THREAT)
	threat.rows = l and rows or nil
	if not box then return end
	if not l then
		if not threat.on then return end
		local width = threat.width
		threat.on, threat.width = false, nil
		HUD.SetHome(box, box.madePoint)
		if width then HUD.Fit(box, width, true) end
		-- The layout places it from now on.
		if ns.Layout.IsActive() and ns.Arrange and ns.Arrange.Soon then ns.Arrange.Soon("threat meter") end
		return
	end
	threat.on = true
	local x = r - UIParent:GetWidth()
	local at = box.defaultPoint
	local same = at and at[1] == "BOTTOMRIGHT" and at[2] == "BOTTOMRIGHT" and math.abs(at[3] - x) < 0.05 and math.abs(at[4] - y) < 0.05
	if not same then HUD.SetHome(box, { "BOTTOMRIGHT", "BOTTOMRIGHT", x, y }) end
	if not ns.Placed(box) then
		threat.width = threat.width or box:GetWidth()
		HUD.Fit(box, (r - l) / box:GetScale())
		if Shy.addons.Threat and Shy.addons.Threat.Room then Shy.addons.Threat:Room() end
	end
end

-- The most rows the threat meter has room for here (T:MeterRows). nil while it isn't placed here.
function M.Rows() return threat.rows end

-- Places the threat meter on top of the damage meter, or on top of its empty place while that's turned off. Then
-- limits the quests above. l, b, r, t is the border just set, or nil to read where it is. x, y, rows: from Spot.
local function Stand(meter, l, b, r, t, x, y, rows)
	local off = C_CVar.GetCVarBool("damageMeterEnabled") ~= true
	local box = HUD.Adopted(meter)
	local ours = not off and l ~= nil and not (box and ns.Placed(box))
	if off then
		if not l then l, b, r, t = Free(Place()) end
	elseif not l or (box and HUD.IsPlaced(box)) then
		l, b, r, t = Edges(meter)
		x = nil
	end
	if l and not x then t, x, y, rows = Share(l, b, r, t, true) end
	Threat(l and (x or l), r, y or t and t + ns.Console.SEAM, rows)
	if not ours then return Room() end
	-- Counts the threat meter even while it's hidden, because it shows in combat.
	local over = HUD.Find(THREAT)
	if over and HUD.InLayout(over) and not ns.Placed(over) then
		t = (y or t + ns.Console.SEAM) + over:GetHeight() * over:GetScale()
	end
	Room(l, r, t)
end

-- Makes our cooldown manager place itself again when the meter's place changed.
local at = {}   -- last left, bottom, width, height
local function Told(l, b, w, h)
	if at[1] == l and at[2] == b and at[3] == w and at[4] == h then return end
	at[1], at[2], at[3], at[4] = l, b, w, h
	if ns.char.plate and not ns.Layout.IsActive() and ns.Move and ns.Move.Touch then ns.Move.Touch() end
end

-- Gives the meter back to the game.
local function Away(box)
	if not homed then return end
	homed = false
	HUD.SetHome(box, nil, nil, nil)
	units.read = false
	Told()
end

-- Whether we may place the meter. meterHad: it was already on before setup. meterPlaced: you picked our place for it.
local function Ours()
	if ns.char.meterHad == false or ns.char.meterPlaced == true then return true end
	return ns.Layout.Pad() and ns.Layout.Plated()
end

-- Returns the rect opposite chat for the meter's border, or nil.
function ns.T:MeterCorner()
	return Place(true)
end

-- Where both meters go on one of the game's layouts, by the rules above, for its picture. Moves nothing. `with` has that
-- layout's rects, { left, bottom, right, top } from the screen's bottom left:
--   chat          the chat frame
--   bar4, bar5    the side bars, only if they're on
--   units         by ShyFrames' kind. For the game's Classic, the ones of Modern (see FromModern)
--   quests        { left, right, top } of the quests
--   meter         the damage meter, if we don't place it
--   threat        the threat meter's piece (Parts.ThreatPiece), its rows as tall as that layout's damage meter's
-- Returns { damage meter's border }, { threat meter }. Either can be nil.
function M.Picture(with)
	drawn, units.read = with, false
	local l, b, r, t
	local own = with.meter
	if own then l, b, r, t = own[1], own[2], own[3], own[4] else l, b, r, t = Free(Place(true)) end
	local on = C_CVar.GetCVarBool("damageMeterEnabled") == true
	local x, y, rows
	if l then t, x, y, rows = Share(l, b, r, t, own ~= nil or not on) end
	drawn, units.read = nil, false
	if not l then return nil end
	local piece = x and (with.threat or ns.Parts.ThreatPiece())
	return on and { l, b, r, t } or nil, piece and { x, y, r, y + (piece.head + rows * piece.row) * piece.scale } or nil
end
M.Ours = Ours

local function Apply()
	drawn, units.read = nil, false   -- drawn is still set if M.Picture failed halfway
	local meter = rawget(_G, "DamageMeter")
	local box = meter and HUD.Adopted(meter)
	if (homed or threat.on) and InCombatLockdown() then
		owed = true
		return
	end
	owed = false
	if not box then
		-- No damage meter yet, but a preset still needs the threat meter released.
		if Preset() then Threat() end
		return
	end
	-- Something else places both meters.
	if ns.Left() or ns.Layout.IsActive() or Preset() then
		Away(box)
		Room()
		return Threat()
	end
	if not Ours() or Yours() then
		Away(box)
		return Stand(meter)
	end
	-- SetHome takes the position in UIParent's units but the size in the frame's units.
	local s = meter:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local l, b, r, t, bl, bb, br, bt, x, y, rows
	if not issecretvalue(s) and s > 0 then l, b, r, t, bl, bb, br, bt, x, y, rows = Spot(meter, box, s) end
	if not l then
		Away(box)
		return Stand(meter)
	end
	local w, h = (r - l) / s, (t - b) / s
	local was, wasSize = box.given, box.givenSize
	local same = homed and was and was[1] == "BOTTOMLEFT" and was[2] == "BOTTOMLEFT"
		and math.abs(was[3] - l) < 0.05 and math.abs(was[4] - b) < 0.05
		and wasSize and math.abs(wasSize[1] - w) < 0.05 and math.abs(wasSize[2] - h) < 0.05
	if not same then
		homed = true
		HUD.Sized(meter)
		HUD.SetHome(box, { "BOTTOMLEFT", "BOTTOMLEFT", l, b }, nil, { w, h })
		units.read = false
		Told(l, b, r - l, t - b)
	end
	Stand(meter, bl, bb, br, bt, x, y, rows)
end

function M.Apply()
	Apply()
	Say()
end

-- True when Apply would do nothing.
local function Idle()
	if homed or threat.on or said ~= M.Homed() then return false end
	return ns.Left() or ns.Layout.IsActive() or (not Ours() and Shy.addons.Threat == nil)
end

local soon = false
local function Soon()
	soon = false
	if Idle() then return end
	local A = ns.Arrange
	if A and A.AfterDrop and A.AfterDrop(M.Apply) then return end
	M.Apply()
end
function M.Soon()
	if soon then return end
	if Idle() then return end
	soon = true
	C_Timer.After(0, Soon)
end

-- Runs next frame, and again after M.LATE seconds. The quests take half a second to find their place.
M.LATE = 0.8
local late = false
local function Late()
	late = false
	M.Soon()
end
function M.SoonAndLate()
	M.Soon()
	if late or Idle() then return end
	late = true
	C_Timer.After(M.LATE, Late)
end

-- Pieces that change the meter's place, or the quests' height, when they move.
local DECIDES = { ["shybars.bar4"] = true, ["shybars.bar5"] = true }
for id in pairs(QUESTS) do DECIDES[id] = true end
for _, id in ipairs(UNITS) do DECIDES[id] = true end
local function PieceChanged(box)
	local frame = box and box.foreign
	if frame == ChatFrame1 or frame == rawget(_G, "DamageMeter") then M.Soon() end
	if box and DECIDES[box.id] then M.SoonAndLate() end
end
-- Skips the quests, which resize with every row.
local function PieceSized(box)
	if box and QUESTS[box.id] then return end
	PieceChanged(box)
end

M.SETTLE = 2   -- seconds after login before one more pass
function M.Start()
	-- True for new characters. See Place.
	if ns.char.meterAcross == nil then ns.char.meterAcross = ns.char.meterHad == nil and ns.char.meterPlaced == nil end
	if ns.char.meterHad == nil and not Shy.Setup.Done() then
		ns.char.meterHad = C_CVar.GetCVarBool("damageMeterEnabled") == true
	end
	Shy:On("SHY_HUD_MOVED", PieceChanged)
	Shy:On("SHY_HUD_RESIZED", PieceSized)
	Shy:On("SHY_BARS", function(what)
		if not ns.Paged(what) then M.SoonAndLate() end
	end)
	-- Layouts place these without a bus event.
	for _, id in ipairs(SIDE_BARS) do HUD.WhenPlaced("shybars." .. id, M.SoonAndLate) end
	for _, id in ipairs(UNITS) do HUD.WhenPlaced(id, M.SoonAndLate) end
	for _, event in ipairs({ "SHY_SCREEN", "SHY_WINGS", "SHY_PAD_SCREEN", "SHY_PAD_HOMES", "SHY_PAD_ARRANGED", "SHY_THREAT_PIECE" }) do
		Shy:On(event, M.Soon)
	end
	local events = CreateFrame("Frame")
	events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	Shy.Entered(events)
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_ENABLED" then
			if owed then M.Soon() end
			return
		end
		M.SoonAndLate()
		if event == "PLAYER_ENTERING_WORLD" then C_Timer.After(M.SETTLE, M.Soon) end
	end)
	-- Not M.Soon: the preset reads where the meters are right after this.
	Shy:On("SHY_PAD_METERS", M.Apply)
	EventRegistry:RegisterCallback("EditMode.Exit", M.Soon, M)
	M.Apply()
end
