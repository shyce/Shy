-- Places the game's damage meter while nothing else does: no layout of ours is active (Arrange.lua places it
-- there) and no gamepad preset places it (Shy.PadScreen.Meters: the preset does, and this file stands down).
-- One place: the bottom right, straight across from chat, at chat's size. Enabled or not.
-- Side bars down the screen's right edge there: it ends beside them, its left side still across from chat's.
-- The quests above it get the room down to it (box.room), so a long list never runs into it.
-- It is placed if we turned it on, you picked ours (ns.char.meterPlaced), or on the gamepad screen with our
-- cooldown manager. A meter you had on before setup (ns.char.meterHad) or moved in Edit Mode is left alone.
-- It never moves during combat.
-- ShyThreat's meter sits on top of the damage meter at the same width. With the game's meter off it keeps that
-- place, and the meter's stays empty.
--   M.Apply()         place it now (M.Soon(): on the next frame)
--   M.Homed()         true while it is at a place of ours: set here, or by a gamepad preset
--   T:MeterCorner()   the place itself (left, bottom, right, top of its border), for a preset. Places nothing
-- Bus: "SHY_METER_HOMED" (homed) when that changes.

local ADDON, ns = ...
local HUD = Shy.HUD

local M = {}
ns.Meter = M

local THREAT = "shythreat"
local homed = false
local said = false   -- what SHY_METER_HOMED last told
local owed = false   -- Apply was asked for in combat and runs when it ends

-- Whether a gamepad preset places the meters. It is their one owner then.
local function Preset()
	local P = Shy.PadScreen
	return P ~= nil and P.Meters ~= nil and P.Meters() == true
end

function M.Homed() return homed or Preset() end

-- Tells the family when Homed changed.
local function Say()
	local now = M.Homed()
	if now == said then return end
	said = now
	Shy:Fire("SHY_METER_HOMED", now)
end

-- A frame's rect in UIParent units (left, bottom, right, top), or nil.
local function Rect(frame)
	if not (frame and frame.GetScaledRect) then return nil end
	local l, b, r, t = Shy.UI.ScreenRect(frame, true)
	if not l then return nil end
	return l, b, r, t
end

-- The rect of the border its look draws (Shy.HUD.Face), else the frame's own.
local function Edges(frame)
	local box = frame and HUD.Adopted(frame)
	return Rect(box and HUD.Face(box) or frame)
end

-- True when you moved or changed the meter in Edit Mode, in the active layout.
local METER_SYS
local function Yours()
	if not METER_SYS then METER_SYS = { { Enum.EditModeSystem.DamageMeter } } end
	return ns.Layout.AsShipped(METER_SYS) == false
end

-- Whether chat (its border: l, b, r, t) stands in the screen's bottom left quarter.
local function Cornered(l, b, r, t)
	return (l + r) / 2 < UIParent:GetWidth() / 2 and (b + t) / 2 < UIParent:GetHeight() / 2
end

-- Whether chat stands where the game ships it: not placed by you, its Edit Mode entry untouched.
local CHAT_SYS
local function Untouched()
	if not CHAT_SYS then CHAT_SYS = { { Enum.EditModeSystem.ChatFrame } } end
	local chat = HUD.Adopted(ChatFrame1)
	return not ((chat ~= nil and ns.Placed(chat)) or ns.Layout.AsShipped(CHAT_SYS) == false)
end

-- Returns chat's frame offset as the game ships it, or l, b when that can't be read.
local function Shipped(l, b)
	local a = ns.Layout.ShippedAnchor(Enum.EditModeSystem.ChatFrame)
	if a and a.point == "BOTTOMLEFT" and a.relativePoint == "BOTTOMLEFT" and type(a.offsetX) == "number" and type(a.offsetY) == "number" then
		return a.offsetX, a.offsetY
	end
	return l, b
end

-- The rect for the meter's border (left, bottom, right, top): straight across from chat, at chat's size.
-- Chat moved out of the bottom left: across from where the game ships chat. Nil while chat can't be read.
-- anew: placed by a pick. Else a character from before this rule keeps its old place (across only from untouched chat).
local function Place(anew)
	local cl, cb, cr, ct = Edges(ChatFrame1)
	local fl, fb = Rect(ChatFrame1)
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

-- The place cut short of the side bars that stand down the screen's right edge in it (Shy.Bars.Stands: one hidden for a
-- moment counts). Too narrow then: moved left at its least width.
local SIDE_BARS = { "bar4", "bar5" }
M.LEAST = 200   -- the narrowest the game lets its meter be
local function Beside(l, b, r, t)
	if not l then return l, b, r, t end
	local edge
	for _, id in ipairs(SIDE_BARS) do
		local bar = Shy.Bars.Get(id)
		if bar and bar.frame and Shy.Bars.Stands(id) then
			local bl, bb, br, bt = Rect(bar.frame)
			if bl and bt - bb > br - bl and bl > UIParent:GetWidth() / 2 and bl < r and br > l and bb < t and bt > b then
				edge = math.min(edge or bl, bl)
			end
		end
	end
	if not edge then return l, b, r, t end
	r = edge - (ns.T:Reach() or 0) - ns.Console.SEAM
	return math.min(l, r - M.LEAST), b, r, t
end

-- Gives the quests above the meter the room down to `top`, where they stand between l and r. No l: all of it back.
-- (Quests you placed yourself, or a layout of ours seats, are left alone.)
local QUESTS = { shyquest = true, ["shyquest-objectives"] = true }
local roomed = {}   -- id -> true: its room was given here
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

-- How far the meter's border stands in from its frame, by side. Folded, or as tall as its bars in a column, the border
-- ends above the frame's foot: what is under it isn't border, so the foot last read whole counts (none read: the frame's).
local inset = { foot = 0 }
local function Insets(meter)
	local ml, mb, mr, mt = Rect(meter)
	local el, eb, er, et = Edges(meter)
	if not (ml and el) then return nil end
	local box = HUD.Adopted(meter)
	if not (box and (box.folded or box.tallAs)) then inset.foot = eb - mb end
	return el - ml, inset.foot, mr - er, mt - et
end

-- The rect for the meter's frame, then the rect for its border, or nil.
local function Spot(meter)
	local l, b, r, t = Beside(Place())
	local left, foot, right, top = Insets(meter)
	if not (l and left) then return nil end
	return l - left, b - foot, r + right, t + top, l, b, r, t
end

-- Homes the threat meter between l and r with its bottom at y, as wide as that. No l: its own home and width back.
local threat = { on = false }   -- on: homed here. width: its width before
local function Threat(l, r, y)
	local box = HUD.Find(THREAT)
	if not box then return end
	if not l then
		if not threat.on then return end
		local width = threat.width
		threat.on, threat.width = false, nil
		HUD.SetHome(box, box.madePoint)
		if width then HUD.Fit(box, width, true) end
		-- A layout of ours places it from here.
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
	end
end

-- Puts the threat meter on top of the damage meter. With the game's meter off: on top of the meter's empty place.
-- l, b, r, t: the meter's border as just placed. Without them, or on a meter you placed, where it really is.
local function Stand(meter, l, b, r, t)
	if C_CVar.GetCVarBool("damageMeterEnabled") ~= true then
		if not l then l, b, r, t = Beside(Place()) end
		Room()
		return Threat(l, r, t and t + ns.Console.SEAM)
	end
	local box = HUD.Adopted(meter)
	local ours = l ~= nil and not (box and ns.Placed(box))
	if not l or (box and HUD.IsPlaced(box)) then l, b, r, t = Edges(meter) end
	Threat(l, r, t and t + ns.Console.SEAM)
	if not ours then return Room() end
	-- (The threat meter's place counts whether it shows now or not: it comes up in a fight.)
	local over = HUD.Find(THREAT)
	if over and HUD.InLayout(over) and not ns.Placed(over) then
		t = t + ns.Console.SEAM + over:GetHeight() * over:GetScale()
	end
	Room(l, r, t)
end

-- Tells our cooldown manager when the meter's place changed.
local at = {}   -- last place: left, bottom, width, height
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
	Told()
end

-- Whether the meter is ours to place.
local function Ours()
	if ns.char.meterHad == false or ns.char.meterPlaced == true then return true end
	return ns.Layout.Pad() and ns.Layout.Plated()
end

-- Returns the meter's place as chat's mirror: left, bottom, right, top of its border, or nil. Places nothing.
function ns.T:MeterCorner()
	return Place(true)
end

local function Apply()
	local meter = rawget(_G, "DamageMeter")
	local box = meter and HUD.Adopted(meter)
	if (homed or threat.on) and InCombatLockdown() then
		owed = true
		return
	end
	owed = false
	if not box then
		-- (No meter yet. A preset still takes the threat meter.)
		if Preset() then Threat() end
		return
	end
	-- A layout of ours, the game's UI you went back to, or a gamepad preset that places both meters: they are
	-- let go of here.
	if ns.Left() or ns.Layout.IsActive() or Preset() then
		Away(box)
		Room()
		return Threat()
	end
	if not Ours() or Yours() then
		Away(box)
		return Stand(meter)
	end
	local l, b, r, t, bl, bb, br, bt = Spot(meter)
	-- The home is in UIParent's units, the size in the frame's own.
	local s = meter:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if not l or issecretvalue(s) or s <= 0 then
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
		Told(l, b, r - l, t - b)
	end
	Stand(meter, bl, bb, br, bt)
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

-- Once more after the bars and the quests have settled (the quests look for their place half a second on).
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

-- Chat, the side bars and the meter itself decide its place; the quests' own place decides their room.
local DECIDES = { ["shybars.bar4"] = true, ["shybars.bar5"] = true }
for id in pairs(QUESTS) do DECIDES[id] = true end
local function PieceChanged(box)
	local frame = box and box.foreign
	if frame == ChatFrame1 or frame == rawget(_G, "DamageMeter") then M.Soon() end
	if box and DECIDES[box.id] then M.SoonAndLate() end
end
-- (A quest list growing row by row changes nothing here.)
local function PieceSized(box)
	if box and QUESTS[box.id] then return end
	PieceChanged(box)
end

M.SETTLE = 2   -- seconds after login before one more pass
function M.Start()
	-- (A new character's meter stands across from chat. One from before keeps its place until it is placed anew.)
	if ns.char.meterAcross == nil then ns.char.meterAcross = ns.char.meterHad == nil and ns.char.meterPlaced == nil end
	if ns.char.meterHad == nil and not Shy.Setup.Done() then
		ns.char.meterHad = C_CVar.GetCVarBool("damageMeterEnabled") == true
	end
	Shy:On("SHY_HUD_MOVED", PieceChanged)
	Shy:On("SHY_HUD_RESIZED", PieceSized)
	Shy:On("SHY_BARS", function(what)
		if not ns.Paged(what) then M.SoonAndLate() end
	end)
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
	-- (At once: a preset reads where the meters are right after it takes them.)
	Shy:On("SHY_PAD_METERS", M.Apply)
	EventRegistry:RegisterCallback("EditMode.Exit", M.Soon, M)
	M.Apply()
end
