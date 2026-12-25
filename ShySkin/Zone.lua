-- The zone name you see as you enter a new zone. The game still decides what to show and when. Its text is hidden, and
-- the notices at the top of the screen show the same words (Shy.Notices.Headline).
--
-- Names used here:
--   zone, area   the zone's name, and the place in it (the game's ZoneTextFrame and SubZoneTextFrame)
--   land         who holds the zone, like "(Horde Territory)"
--   kind         the same from C_PvP.GetZonePVPInfo, like "friendly". It picks the color.
--   alone        you entered a new area in the same zone, so only the area's name shows
--
-- Zone text can be a secret value. Pass it on, but check issecretvalue before you compare or change it.

local ADDON, ns = ...
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors

local ID = "game.zone"                    -- the piece ShyCore keeps for the game's zone text (Shy.Top)
-- Seconds. QUICK: the fade out when the game hides its text early.
local IN, OUT, QUICK = 0.25, 0.6, UI.MOTION.fade
local PACE = 1 / 30                       -- seconds between updates while fading

local on = false
local runner      -- an empty frame, shown while there are words. A driver only runs while its frame is shown.
-- mode: "zone" or "alone". name, area, land: the opacity of each.
local now = { mode = "zone", name = 0, area = 0, land = 0 }
local seenStart   -- the area frame's startTime at the last Read
local failed

local function Kind()
	local kind = C_PvP.GetZonePVPInfo()
	if issecretvalue(kind) then return nil end
	return kind
end

local function Tone(kind)
	if kind == "friendly" then return C.good end
	if kind == "hostile" or kind == "arena" or kind == "combat" then return C.bad end
	if kind == "contested" then return C.alert end
	if kind == "sanctuary" then return Theme.light end
	return Theme.Accent
end

-- Turns "(Contested Territory)" into "CONTESTED TERRITORY".
local function Caps(text)
	if issecretvalue(text) then return text end
	text = text:match("^%s*%((.-)%)%s*$") or text
	if text:find("|", 1, true) then return text end
	return (text:gsub("[a-z]+", string.upper))
end

local function Text(fs)
	local text = fs:GetText()
	if text == nil then return "" end
	return text
end

-- Secret values can't be compared, so two of them count as the same.
local function Same(a, b)
	if issecretvalue(a) or issecretvalue(b) then return issecretvalue(a) and issecretvalue(b) end
	return a == b
end

local function Empty(text)
	return not issecretvalue(text) and text == ""
end

-- Returns how many seconds the game's frame will still show, or nil if it's hidden.
local function Left(frame)
	if not frame:IsShown() or type(frame.startTime) ~= "number" then return nil end
	return FadingFrame_GetRemainingTime(frame)
end

-- Returns the next opacity. left: from Left. It fades out during the last OUT seconds, or quickly if the game hid its
-- text early.
local function Follow(alpha, left, elapsed)
	if not left then return math.max(0, alpha - elapsed / QUICK) end
	return math.max(0, math.min(1, alpha + elapsed / IN, left / OUT))
end

-- Reads the game's two frames. Returns { name, area, land, kind, alone, nameFrame, landFrame }.
-- nameFrame, landFrame: the game's frame that shows the name, and the one that shows the land.
local read = {}
local function Read()
	local zone, sub = ZoneTextFrame, SubZoneTextFrame
	local start = sub.startTime
	-- The game showed an area without the zone's name.
	if zone:IsShown() then
		now.mode = "zone"
	elseif sub:IsShown() and start ~= seenStart then
		now.mode = "alone"
	end
	seenStart = start
	local arena = Text(PVPArenaTextString)
	local s = read
	s.kind, s.alone = Kind(), now.mode == "alone"
	if s.alone then
		s.name, s.area, s.nameFrame = Text(SubZoneTextString), "", sub
	else
		s.name, s.area, s.nameFrame = Text(ZoneTextString), Text(SubZoneTextString), zone
	end
	if not Empty(arena) then
		s.land, s.landFrame = arena, sub
	elseif s.alone then
		s.land, s.landFrame = "", sub
	else
		s.land, s.landFrame = Text(PVPInfoTextString), zone
	end
	return s
end

-- What shows now. words: counts every change of text. landCaps, areaCaps: in capitals, nil when empty.
local said = {}

-- What the notices were given last. It's reused, because this runs on every fade step.
local telling = {}

-- Restores the notices' default text.
local function Drop()
	telling.told = nil
	Shy.Notices.Headline(nil)
end

-- Passes the words, color and opacities on to the notices. coming: the game still shows the name, so an opacity of 0
-- means it's about to fade in. Calling Drop then would flash the notices' default text.
local function Tell(s, coming)
	if Empty(s.name) or (now.name <= 0 and not coming) then return Drop() end
	local t = telling
	local color, side = Tone(s.kind), math.max(now.area, now.land)
	if t.told == s.words and t.color == color and t.alpha == now.name and t.side == side then return end
	t.told, t.name, t.land, t.area, t.color, t.alpha, t.side = s.words, s.name, s.landCaps, s.areaCaps, color, now.name, side
	Shy.Notices.Headline(t)
end

-- Returns how many seconds this opacity won't change, or nil while it's fading. empty: it has no text.
local function Holds(alpha, left, empty)
	if empty then return math.huge end
	if not left then return alpha == 0 and math.huge or nil end
	if alpha == 1 and left > OUT then return left - OUT end
	return nil
end

-- One step. Returns nil while something is moving, or false once everything is gone. Otherwise returns how many seconds
-- nothing will change: math.huge means until the game changes its text.
local function Tick(elapsed)
	local s = Read()
	-- New text fades in from 0. The same text shown again stays.
	if not Same(s.name, said.name) or s.alone ~= said.alone then now.name = 0 end
	if not Same(s.area, said.area) then now.area = 0 end
	if not Same(s.land, said.land) then now.land = 0 end
	if not (Same(s.name, said.name) and Same(s.area, said.area) and Same(s.land, said.land) and s.kind == said.kind and s.alone == said.alone) then
		said.name, said.area, said.land, said.kind, said.alone = s.name, s.area, s.land, s.kind, s.alone
		said.landCaps = not Empty(s.land) and Caps(s.land) or nil
		said.areaCaps = not s.alone and not Empty(s.area) and Caps(s.area) or nil
		said.words = (said.words or 0) + 1
	end
	local nameLeft, areaLeft, landLeft = Left(s.nameFrame), Left(SubZoneTextFrame), Left(s.landFrame)
	local noName, noArea, noLand = Empty(s.name), s.alone or Empty(s.area), Empty(s.land)
	now.name = noName and 0 or Follow(now.name, nameLeft, elapsed)
	now.area = noArea and 0 or Follow(now.area, areaLeft, elapsed)
	now.land = noLand and 0 or Follow(now.land, landLeft, elapsed)
	if not (ZoneTextFrame:IsShown() or SubZoneTextFrame:IsShown()) and now.name == 0 and now.area == 0 and now.land == 0 then
		Drop()
		runner:Hide()
		return false
	end
	Tell(said, nameLeft ~= nil)
	local a = Holds(now.name, nameLeft, noName)
	local b = Holds(now.area, areaLeft, noArea)
	local c = Holds(now.land, landLeft, noLand)
	if not (a and b and c) then return nil end
	return math.min(a, b, c)
end

-- Calls fn and returns its result. If it fails, the notices' default text is restored, the first error is reported, and
-- it returns false.
local function Safe(fn, ...)
	local ok, err = pcall(fn, ...)
	if ok then return err end
	if runner then runner:Hide() end
	pcall(Drop)
	if not failed then
		failed = tostring(err)
		geterrorhandler()(err)
	end
	return false
end

-- The driver (Shy.Driver) only runs Tick while something is fading. A timer wakes it when the fade out starts, and Stir
-- wakes it when the game changes its text.
local driver
local nap = { at = nil }   -- when that timer is due, or nil
local Rested = Shy.Clocked("skin: the zone's name woken", function()
	local at = nap.at
	if not at or GetTime() < at - 0.01 then return end   -- an old timer
	nap.at = nil
	driver:Wake()
end)
local function Step(elapsed)
	local rest = Safe(Tick, elapsed)
	if rest == nil then return true end
	if rest and rest < math.huge then
		nap.at = GetTime() + rest
		C_Timer.After(rest, Rested)
	else
		nap.at = nil
	end
	return false
end
-- The game showed or hid its text, or changed it.
local function Stir()
	nap.at = nil
	if driver and runner:IsShown() then driver:Wake() end
end

local function Wake()
	-- Headline fails until the notices are built.
	if not (on and runner and Shy.Notices.Plate()) then return end
	if runner:IsShown() then return Stir() end
	now.name, now.area, now.land = 0, 0, 0
	nap.at = nil
	runner:Show()
end

local function Build()
	if runner then return end
	runner = CreateFrame("Frame", nil, UIParent)
	runner:Hide()
	driver = Shy.Driver(runner, "skin: the zone's name coming and going", Step, false, PACE)
	-- The game shows both frames with FadingFrame_Show, and calls it again to restart their time. Their text changes on
	-- the zone events.
	hooksecurefunc("FadingFrame_Show", Shy.Clocked("skin: the zone's name shown", function(frame)
		if frame == ZoneTextFrame or frame == SubZoneTextFrame then Safe(Wake) end
	end))
	for _, frame in ipairs({ ZoneTextFrame, SubZoneTextFrame }) do hooksecurefunc(frame, "Hide", Stir) end
	local zoned = CreateFrame("Frame")
	for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do zoned:RegisterEvent(event) end
	zoned:SetScript("OnEvent", Stir)
end

-- Shy.Top.Look only takes a look that has a picture.
local function Blank(parent) return CreateFrame("Frame", nil, parent) end

-- Takes the room the game's zone text has at the top of the screen, or gives it back. The notices show the name, so it
-- needs none while this is on.
local function KeepRoom(keep)
	if keep then
		Shy.Top.Look(ID)
	else
		Shy.Top.Look(ID, Blank, nil, nil, true)
	end
end

ns.Module({
	id = "zone",
	title = "Zone name",
	desc = "A zone's name shows at the top as you enter, in the color of who holds it.",
	group = "screen",
	words = "area subzone",

	Ready = function() return ZoneTextFrame ~= nil and SubZoneTextFrame ~= nil end,

	Hook = function() Build() end,

	Paint = function(m, kit)
		kit:Hide(ZoneTextString)
		kit:Hide(PVPInfoTextString)
		kit:Hide(SubZoneTextString)
		kit:Hide(PVPArenaTextString)
		if on then return end
		on = true
		KeepRoom(false)
		if ZoneTextFrame:IsShown() or SubZoneTextFrame:IsShown() then Safe(Wake) end
	end,

	Clear = function(m)
		if m.on then return end
		on = false
		if runner then runner:Hide() end
		Drop()
		KeepRoom(true)
	end,
})
