-- The damage meter on the game's own bars (no layout of ours in use), once we turned it on or you picked ours (setup's
-- Start page: ns.char.meterPlaced): chat's pair, at chat's size, where there is room for it. One you had on before setup
-- started is yours until then: left where you have it (ns.char.meterHad, looked at once as setup starts). On the
-- gamepad's screen with our cooldown manager it is ours all the same: our layout came along there, as the console
-- seats it with keys and mouse. Tried in turn, the first that stands on the screen clear of everything there (what
-- hangs from the meter itself, its info bar, moves with it and doesn't count):
--   the bottom right, as far in from the edge as chat stands from the left (where the game puts chat, once you moved it)
--   the same, slid left past what stands there (side bars), never past the middle nor onto the gamepad's bars
--   just above chat and its tabs
-- With none, it stays where the game puts it (the top left). One you placed stays yours: moved or changed in Edit
-- Mode it is Edit Mode's, and dragged or sized in layout mode it keeps your place or size (Shy.HUD's own). A layout
-- of ours seats it in the console instead.
--   M.Apply()    placed as it should be now (soon: M.Soon())
--   M.Homed()    standing at a place of ours now: ShySkin's meter box stays in use for it
-- Bus: "SHY_METER_HOMED" (homed) as it comes to a place of ours or leaves it (ShyPanel's bar docks under it).

local ADDON, ns = ...
local HUD = Shy.HUD

local M = {}
ns.Meter = M

-- The game's pieces it keeps clear of (ours too: every piece of ours on the screen but windows).
local GAME = { "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft", "MultiBar5",
	"MultiBar6", "MultiBar7", "StanceBar", "PetActionBar", "PossessActionBar", "MicroMenuContainer", "BagsBar",
	"MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer", "ChatFrame1", "ChatFrame1Tab",
	"PlayerFrame", "TargetFrame", "MinimapCluster" }
local SLIDES = 8   -- the most things it slides past
local homed = false

function M.Homed() return homed end

-- A frame's rect in UIParent units (left, bottom, right, top), or nil while it can't be read.
local function Rect(frame)
	if not (frame and frame.GetScaledRect) then return nil end
	local l, b, r, t = Shy.UI.ScreenRect(frame, true)
	if not l then return nil end
	return l, b, r, t
end

-- Its edges as every piece lines up by: the border its look draws (Shy.HUD.Face), else the frame's own.
local function Edges(frame)
	local box = frame and HUD.Adopted(frame)
	return Rect(box and HUD.Face(box) or frame)
end

local function Visible(frame)
	if not (frame and frame.IsVisible) then return false end
	local up = frame:IsVisible()
	if issecretvalue(up) or not up then return false end
	-- (Put away, it only looks shown to the game: its place is free.)
	return not ns.Layout.PutAway(frame)
end

-- Whether a box hangs from the meter, docked to it or to what is docked to it: it moves with the meter.
local HANGS = 8   -- the most hosts walked up
local function Hangs(box, mbox)
	for _ = 1, HANGS do
		box = HUD.HostOf(box)
		if not box then return false end
		if box == mbox then return true end
	end
	return false
end

-- What stands on the screen now, as rects.
local function Taken(meter)
	local out = {}
	local mbox = HUD.Adopted(meter)
	local function Add(frame)
		if frame == meter or not Visible(frame) then return end
		local l, b, r, t = Edges(frame)
		if l then out[#out + 1] = { l, b, r, t } end
	end
	for _, name in ipairs(GAME) do Add(rawget(_G, name)) end
	HUD.Each(function(box)
		if not box.foreign and not box.window and Visible(box) and not (mbox and Hangs(box, mbox)) then
			local l, b, r, t = Rect(HUD.Face(box))
			if l then out[#out + 1] = { l, b, r, t } end
		end
	end)
	-- The gamepad's bars and what hangs from them, shown yet or not.
	local pad = ns.Layout.PadBlock()
	if pad then
		local half = UIParent:GetWidth() / 2
		out[#out + 1] = { pad[1] + half, pad[2], pad[3] + half, pad[4] }
	end
	return out
end

-- The first rect in `taken` that `l, b, r, t` comes within a seam of, or nil.
local function Hit(taken, l, b, r, t)
	local seam = ns.Console.SEAM
	for _, o in ipairs(taken) do
		if l < o[3] + seam and o[1] < r + seam and b < o[4] + seam and o[2] < t + seam then return o end
	end
end

-- Moved or changed in Edit Mode, in the layout in use: Edit Mode's to place.
local function Yours()
	return ns.Layout.AsShipped({ { Enum.EditModeSystem.DamageMeter } }) == false
end

-- How far in from the screen's corner chat stands: where it is, or where the game puts it once you moved it.
local function Inset(l, b)
	local chat = HUD.Adopted(ChatFrame1)
	local moved = (chat ~= nil and ns.Placed(chat)) or ns.Layout.AsShipped({ { Enum.EditModeSystem.ChatFrame } }) == false
	if not moved then return l, b end
	local a = ns.Layout.ShippedAnchor(Enum.EditModeSystem.ChatFrame)
	if a and a.point == "BOTTOMLEFT" and a.relativePoint == "BOTTOMLEFT" and type(a.offsetX) == "number" and type(a.offsetY) == "number" then
		return a.offsetX, a.offsetY
	end
	return l, b
end

-- Where its border stands: left, bottom, right and top in UIParent units, or nil with no room anywhere. Chat's
-- border and the meter's are what line up (Edges), as they do when you drag one to the other.
local function Place(meter)
	local cl, cb, cr, ct = Edges(ChatFrame1)
	local fl, fb = Rect(ChatFrame1)
	if not (cl and fl) then return nil end
	local w, h = cr - cl, ct - cb
	local screen, tall = UIParent:GetWidth(), UIParent:GetHeight()
	local taken = Taken(meter)
	-- (Where the game puts chat goes by its frame: its border stands as far off that as it does now.)
	local x, y = Inset(fl, fb)
	x, y = x + cl - fl, y + cb - fb
	-- The bottom right, slid left past what stands there.
	local right = screen - x
	for _ = 1, SLIDES do
		local l = right - w
		if l < screen / 2 or y < 0 or y + h > tall then break end
		local o = Hit(taken, l, y, right, y + h)
		if not o then return l, y, right, y + h end
		right = o[1] - ns.Console.SEAM
	end
	-- Above chat and its tabs.
	local top = ct
	local _, _, _, tabTop = Rect(ChatFrame1Tab)
	if tabTop and Visible(ChatFrame1Tab) then top = math.max(top, tabTop) end
	local b = top + ns.Console.SEAM
	if b + h <= tall and cl >= 0 and cl + w <= screen and not Hit(taken, cl, b, cl + w, b + h) then return cl, b, cl + w, b + h end
	return nil
end

-- Where the meter's frame stands for its border to stand at Place: left, bottom, right and top, or nil.
local function Spot(meter)
	local l, b, r, t = Place(meter)
	local ml, mb, mr, mt = Rect(meter)
	local el, eb, er, et = Edges(meter)
	if not (l and ml and el) then return nil end
	return l - (el - ml), b - (eb - mb), r + (mr - er), t + (mt - et)
end

-- Its place changed: our cooldown manager alone on the game's bars plans its tracked bars clear of it.
local at = {}   -- where it was last placed: left, bottom, width, height
local function Told(l, b, w, h)
	if at[1] == l and at[2] == b and at[3] == w and at[4] == h then return end
	at[1], at[2], at[3], at[4] = l, b, w, h
	if ns.char.plate and not ns.Layout.IsActive() and ns.Move and ns.Move.Touch then ns.Move.Touch() end
end

local function Away(box)
	if not homed then return end
	homed = false
	HUD.SetHome(box, nil, nil, nil)
	Told()
	Shy:Fire("SHY_METER_HOMED", false)
end

-- Whether it is ours to place: we turned it on, you picked ours, or our layout came along to the gamepad's screen.
local function Ours()
	if ns.char.meterHad == false or ns.char.meterPlaced == true then return true end
	return ns.Layout.Pad() and ns.Layout.Plated()
end

function M.Apply()
	local meter = rawget(_G, "DamageMeter")
	local box = meter and HUD.Adopted(meter)
	if not box then return end
	if ns.Left() or ns.Layout.IsActive() or not Ours() or Yours() then return Away(box) end
	local l, b, r, t = Spot(meter)
	-- (The home is in UIParent's units; the size in the frame's own.)
	local s = meter:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if not l or issecretvalue(s) or s <= 0 then return Away(box) end
	local came = not homed
	homed = true
	HUD.Sized(meter)
	HUD.SetHome(box, { "BOTTOMLEFT", "BOTTOMLEFT", l, b }, nil, { (r - l) / s, (t - b) / s })
	Told(l, b, r - l, t - b)
	if came then Shy:Fire("SHY_METER_HOMED", true) end
end

local soon = false
local function Soon()
	soon = false
	-- (A piece in your hand: placed once you let go of it.)
	local A = ns.Arrange
	if A and A.AfterDrop and A.AfterDrop(M.Apply) then return end
	M.Apply()
end
function M.Soon()
	if soon then return end
	soon = true
	C_Timer.After(0, Soon)
end

-- Chat or a piece moved or sized, another layout in use, the screen's size, the wings, gamepad mode turned, one of its
-- pieces shown or its layout's homes given: placed again. And once the screen has settled after you come in.
M.SETTLE = 2   -- seconds
function M.Start()
	-- (Setup starting: whether you had the meter on before it.)
	if ns.char.meterHad == nil and not Shy.Setup.Done() then
		ns.char.meterHad = C_CVar.GetCVarBool("damageMeterEnabled") == true
	end
	for _, event in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_RESIZED", "SHY_SCREEN", "SHY_WINGS", "SHY_PAD_SCREEN", "SHY_PAD_SHOWN",
		"SHY_PAD_HOMES" }) do Shy:On(event, M.Soon) end
	local events = CreateFrame("Frame")
	events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(events)
	events:SetScript("OnEvent", function(_, event)
		M.Soon()
		if event == "PLAYER_ENTERING_WORLD" then C_Timer.After(M.SETTLE, M.Soon) end
	end)
	EventRegistry:RegisterCallback("EditMode.Exit", M.Soon, M)
	M.Apply()
end
