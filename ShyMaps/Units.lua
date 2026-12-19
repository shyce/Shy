-- Who and what stands on the map: you (the game's arrow, turned as you face, on a soft light, with a
-- ping as the map opens or turns), your group, your corpse and your map pin (a click tracks it, a right click
-- shares it or takes it away).
--
-- Someone on the map looks one way, whoever they are (ns.Person): a dot in their class color on a soft ring of it,
-- their name under it. Your group stands so here, your friends and your guild in Friends.lua, with the one hover
-- and the one menu (Friends.Tip, Friends.Click). In a raid only your own party is named: forty names hide the map.

local ADDON, ns = ...
local T, View = ns.T, ns.View
local UI = Shy.UI

local LOOK = 0.05             -- seconds between places read while you move (the view runs then anyway)
-- Your group moves with no word of it, so it is looked at a beat apart while you stand. A dot that moved far enough
-- on screen to show the step glides to its new place over the beat (STEP: pin units); one that jumped (JUMP) is
-- stood there at once.
local GROUP = { BEAT = 0.2, STEP = 1, JUMP = 80 }
local ME = 26                 -- your arrow, in units on screen
-- Your body: the family's skull (Shy.Maps.Body), as ShyQuest marks it. While ShyQuest's mark stands on the map, this
-- one stays off. It gives way as your arrow comes over it (Shy.Maps.Clear). size: its picture's side; you: your
-- arrow's reach from its middle.
--
-- A marker stands so what is drawn of it is its class's size (Shy.Maps.MARKER), as large as the game's own beside
-- it. What is drawn is a share of the picture's square: Shy.Art.fill of a painted picture's, `skull` of the skull's.
ns.MARKS = { skull = 0.98 }
function ns.MarkSide(class, share)
	return Shy.Maps.MARKER.map[class] / (share or Shy.Art.fill)
end
local BODY = { size = ns.MarkSide("body", ns.MARKS.skull), you = 11 }
local PING = 1.1              -- seconds a ping ring takes
local PINGS = 2

local me, light, ring         -- your arrow's frame, the light under it, the ping's ring
local mates = {}
local corpse, pin
local lookAt, pingAt = 0, nil  -- when the next read is due (game time), the ping's start
local groupAt = 0             -- when the others are next read (Read)
local gliding = 0             -- dots gliding to their new place

-- Your group but you, in one list kept for every read.
local group = {}
local UNITS = { raid = {}, party = {}, none = {}, RAID = 40, PARTY = 4 }
for i = 1, UNITS.RAID do UNITS.raid[i] = "raid" .. i end
for i = 1, UNITS.PARTY do UNITS.party[i] = "party" .. i end

local function Members()
	local raid = IsInRaid()
	local names = raid and UNITS.raid or UNITS.party
	local n = 0
	for i = 1, raid and GetNumGroupMembers() or GetNumSubgroupMembers() do
		local unit = names[i]
		local same = unit and UnitIsUnit(unit, "player")
		if unit and (issecretvalue(same) or not same) then
			n = n + 1
			group[n] = unit
		end
	end
	for i = #group, n + 1, -1 do group[i] = nil end
	return group
end

-- Someone on the map (see the top).
--   Person.Dress(pin) -> pin               a pin with an icon made a person's: the dot, .ring and .label (placed by its owner)
--   Person.Paint(pin, name, r, g, b)       who it is and their color; `name` nil for a dot with no name
local Person = { DOT = 14, RING = 2.4, FONT = UI.TYPE.small }
ns.Person = Person

function Person.Dress(pin)
	pin.icon:SetAtlas("WhiteCircle-RaidBlips")
	pin.ring = pin:CreateTexture(nil, "BACKGROUND")
	pin.ring:SetTexture(Shy.MEDIA .. "Glow")
	pin.ring:SetPoint("CENTER")
	pin.ring:SetSize(Person.DOT * Person.RING, Person.DOT * Person.RING)
	pin.label = UI.Words(pin, UI.NameFont(Person.FONT, "OUTLINE"), nil, { world = true, justify = "CENTER" })
	return pin
end

-- (Asked many times a second: set only where it changed.)
function Person.Paint(pin, name, r, g, b)
	pin.name = name
	if pin.said == name and pin.r == r and pin.g == g and pin.b == b then return end
	pin.said, pin.r, pin.g, pin.b = name, r, g, b
	pin.icon:SetVertexColor(r, g, b, 1)
	pin.ring:SetVertexColor(r, g, b, 0.5)
	if pin.caret then pin.caret:SetVertexColor(r, g, b, 1) end
	pin.label:SetText(name or "")
	pin.label:SetTextColor(r, g, b)
end

-- A unit's name as chat and the friends list have it: first name and surname joined. nil for a secret one.
local function FullName(unit)
	local name, surname = UnitNameUnmodified(unit)
	if issecretvalue(name) or issecretvalue(surname) or not name then return nil end
	if surname and surname ~= "" then
		return name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
	end
	return name
end
ns.FullName = FullName

-- Whether someone of a raid is named on the map: your own party is.
local function Named(unit, raid)
	if not raid then return true end
	local mine = UnitInParty(unit)
	return not issecretvalue(mine) and mine == true
end

-- (The hover and the menu a friend's pin has: Friends.lua.)
local function MateTip(self)
	if ns.Friends then ns.Friends.Tip(self) end
end
local function MateClick(self, button)
	if ns.Friends then ns.Friends.Click(self, button) end
end

-- Your pin as a place: its map, where on it (shares), and that in words.
local function PinPlace()
	local point = Shy.Waypoint.Get()
	local at = point and point.position
	if not (at and point.uiMapID and at.x and at.y) then return nil end
	local info = Shy.MapInfo(point.uiMapID)
	return point.uiMapID, at.x, at.y, ("%s %.1f, %.1f"):format(info and info.name or "", at.x * 100, at.y * 100)
end

local function RemovePin()
	Shy.Waypoint.Clear()
	Shy.Waypoint.Track(false)
	PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_REMOVE)
end

-- The pin's hover: where it is and how long the way there takes (ShyWay), and what a click does.
local function PinTip(self)
	local map, x, y, where = PinPlace()
	local content = { title = MAP_PIN }
	local rows = {}
	if where then rows[#rows + 1] = { glyph = "go", text = where } end
	local share = Shy.Way.Share
	local seconds, yards
	if map and share and share.Away then seconds, yards = share.Away({ map = map, x = x, y = y }) end
	if seconds then
		rows[#rows + 1] = { glyph = "clock", text = seconds < 60 and "Under a minute away" or ("%d min away"):format(math.floor(seconds / 60 + 0.5)) }
	elseif yards then
		rows[#rows + 1] = { glyph = "clock", text = ("%d yd away"):format(math.floor(yards + 0.5)) }
	end
	if #rows > 0 then content.sections = { { rows = rows } } end
	content.hints = {
		{ "left", Shy.Waypoint.Tracking() and "Stop tracking" or "Track" },
		{ "right", "Share or remove" },
	}
	Shy.Hover.Show(self, content)
end

-- The pin's menu: who to send it to as a route of theirs, its link for any chat, and taking it away.
-- (ns.PinMenu: the bar's share button writes the same rows.)
function ns.PinMenu(root)
	local share = Shy.Way.Share
	if not Shy.Way.missing and share and share.Write then share.Write(root, share.Pin, "Share with") end
	UI.TellMenu(root, "Link in chat", function() return "Meet me here:" end, function()
		local map, x, y = PinPlace()
		return map, x, y
	end)
	-- (Apart and marked. One click: a pin is put back with one click on the map.)
	root:CreateDivider()
	root:CreateButton("Remove pin", RemovePin):SetDanger()
end

local function PinClick(self, button)
	if IsModifiedClick("CHATLINK") then
		ChatFrameUtil.InsertLink(C_Map.GetUserWaypointHyperlink())
		PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_CHAT_SHARE)
	elseif button == "RightButton" then
		UI.TipHide(self)
		UI.ContextMenu(self, function(root)
			root:CreateTitle(MAP_PIN)
			ns.PinMenu(root)
		end)
	else
		local track = not Shy.Waypoint.Tracking()
		Shy.Waypoint.Track(track)
		PlaySound(track and SOUNDKIT.UI_MAP_WAYPOINT_SUPER_TRACK_ON or SOUNDKIT.UI_MAP_WAYPOINT_SUPER_TRACK_OFF)
	end
end

local function Build()
	me = View.Pin("PIN_FRAME_LEVEL_GROUP_MEMBER", ME)
	-- (On the lift: you stay in sight while one thing is looked at alone.)
	me:SetParent(View.Lift())
	me:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_GROUP_MEMBER") + 5)
	me.icon:SetAtlas("UI-WorldMapArrow")
	light = me:CreateTexture(nil, "BACKGROUND")
	light:SetTexture(Shy.MEDIA .. "Glow")
	light:SetPoint("CENTER")
	light:SetSize(ME * 2.2, ME * 2.2)
	ring = me:CreateTexture(nil, "OVERLAY")
	ring:SetTexture("Interface\\minimap\\UI-Minimap-Ping-Expand")
	ring:SetBlendMode("ADD")
	ring:SetPoint("CENTER")
	ring:Hide()

	corpse = View.Pin("PIN_FRAME_LEVEL_CORPSE", BODY.size, function(self) UI.Tip(self, CORPSE) end)
	corpse.icon:Hide()
	Shy.Maps.Body(corpse, BODY.size):SetPoint("CENTER")

	pin = View.Pin("PIN_FRAME_LEVEL_TOPMOST", 26, PinTip, PinClick)
end

local function Mate(i)
	local dot = mates[i]
	if not dot then
		dot = Person.Dress(View.Pin("PIN_FRAME_LEVEL_GROUP_MEMBER", Person.DOT, MateTip, MateClick))
		dot.label:SetPoint("TOP", dot, "BOTTOM", 0, -1)
		mates[i] = dot
	end
	return dot
end

local function Ping()
	pingAt = GetTime()
end

local function XY(pos)
	if pos then return pos:GetXY() end
end

-- A place on map `from` (shares of it), as shares of the map shown: past its edges too.
local function Carry(map, from, x, y)
	if x == nil or y == nil or issecretvalue(x) or issecretvalue(y) then return nil end
	local world, n0, w0, n1, w1 = View.World(from)
	if not world then return nil end
	return ns.OnMap(map, world, n0 + y * (n1 - n0), w0 + x * (w1 - w0))
end

-- A dot to (x, y) of the map shown: it glides there over the beat where the step would show (GROUP), else stands
-- there. cut: stood at once (another map, the same dot for someone else).
local function Place(dot, x, y, cut)
	local from = not cut and dot:IsShown() and dot.x
	if from then
		local w, h = View.Size()
		local step = math.sqrt(((x - dot.x) * w) ^ 2 + ((y - dot.y) * h) ^ 2) * View.Scale() / View.Grow()
		if step >= GROUP.STEP and step < GROUP.JUMP then
			if not dot.glide then gliding = gliding + 1 end
			dot.glide, dot.fx, dot.fy, dot.tx, dot.ty = 0, dot.x, dot.y, x, y
			return
		end
	end
	if dot.glide then
		dot.glide = nil
		gliding = gliding - 1
	end
	View.Stand(dot, x, y)
end

-- The gliding dots a step on (dt seconds).
local function Glide(dt)
	for _, dot in ipairs(mates) do
		local t = dot.glide
		if t then
			t = math.min(1, t + dt / GROUP.BEAT)
			View.Stand(dot, dot.fx + (dot.tx - dot.fx) * t, dot.fy + (dot.ty - dot.fy) * t)
			if t >= 1 then
				dot.glide = nil
				gliding = gliding - 1
			else
				dot.glide = t
			end
		end
	end
end

-- Your body gives way as your arrow (at mx, my) comes over it.
local function Clear(mx, my)
	local clear = 1
	if mx then
		-- (How far apart the two stand, in a pin's own units.)
		local w, h = View.Size()
		local far = math.sqrt(((corpse.x - mx) * w) ^ 2 + ((corpse.y - my) * h) ^ 2) * View.Scale() / View.Grow()
		clear = math.floor(Shy.Maps.Clear(far, BODY.you + BODY.size * Shy.Maps.BODY.half) * 100 + 0.5) / 100
	end
	if corpse.clear ~= clear then
		corpse.clear = clear
		corpse:SetAlpha(clear)
	end
end

-- Your corpse and your pin on the map shown. The game answers each with a new place, and neither moves while you
-- walk: read for each map, when the game says one changed (Forget), and STILL.EVERY seconds apart besides.
local STILL = { EVERY = 0.5, map = nil, wide = nil, at = 0 }
function STILL.Forget() STILL.map = nil end
function STILL.Read(map, wide)
	local now = GetTime()
	if STILL.map == map and STILL.wide == wide and now - STILL.at < STILL.EVERY then return end
	STILL.map, STILL.wide, STILL.at = map, wide, now
	local body = C_DeathInfo.GetCorpseMapPosition(map)
	local bx, by
	if body then
		bx, by = body:GetXY()
	elseif wide then
		bx, by = Carry(map, wide, XY(C_DeathInfo.GetCorpseMapPosition(wide)))
	end
	STILL.bx, STILL.by = bx, by
	-- (No pin set: nothing to ask after.)
	local mark = C_Map.HasUserWaypoint() and C_Map.GetUserWaypointPositionForMap(map)
	local px, py
	if mark then
		px, py = mark:GetXY()
	elseif wide and Shy.Waypoint.Has() then
		-- (Your pin says its own map.)
		local point = Shy.Waypoint.Get()
		local at = point and point.position
		if at and point.uiMapID then px, py = Carry(map, point.uiMapID, at.x, at.y) end
	end
	STILL.px, STILL.py = px, py
end

-- alone: the others left where they are. While you move they are read a beat apart (GROUP.BEAT), not at every
-- look: each of them asked of the game is a new place, and in a raid that was most of a frame's cost.
local function Read(cut, alone)
	local map = View.Map()
	if not (map and me) then return end
	local light3 = Shy.Theme.light
	if light.r ~= light3[1] or light.g ~= light3[2] or light.b ~= light3[3] then
		light.r, light.g, light.b = light3[1], light3[2], light3[3]
		light:SetVertexColor(light3[1], light3[2], light3[3], 0.45)
	end
	-- (Past the map's edges too: the map shown may be the zone next to yours, with you still in sight.)
	local mx, my = View.PlayerAt(map, true)
	View.Stand(me, mx, my)
	-- The game places the others only on the map itself. Where the view shows the land round it, whoever isn't on
	-- it is asked of its continent, and stands where that puts them.
	local wide = View:GetBeyond() > 0 and ns.Steps.Continent(map) or nil
	if wide == map then wide = nil end

	local used, raid = 0, IsInRaid()
	for _, unit in ipairs(alone and UNITS.none or Members()) do
		local pos = C_Map.GetPlayerMapPosition(map, unit)
		local x, y
		if pos then
			x, y = pos:GetXY()
		elseif wide then
			x, y = Carry(map, wide, XY(C_Map.GetPlayerMapPosition(wide, unit)))
		end
		if x then
			used = used + 1
			local dot = Mate(used)
			local _, class = UnitClass(unit)
			local color = class and Shy.ClassColor(class)
			dot.unit = unit
			-- Cache joined name+surname per pin slot to avoid per-beat string allocations in raids.
			local rawName, rawSur = UnitNameUnmodified(unit)
			if issecretvalue(rawName) or issecretvalue(rawSur) or not rawName then
				dot._rawName, dot._rawSur, dot.who = nil, nil, nil
			elseif dot._rawName ~= rawName or dot._rawSur ~= rawSur then
				dot._rawName, dot._rawSur = rawName, rawSur
				if rawSur and rawSur ~= "" then
					dot.who = rawName .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. rawSur
				else
					dot.who = rawName
				end
			end
			local r, g, b = 1, 1, 1
			if color then r, g, b = color.r, color.g, color.b end
			-- (Someone else on this dot than at the last read: stood at once.)
			local same = dot.read == dot.who
			dot.read = dot.who
			Person.Paint(dot, Named(unit, raid) and dot.who or nil, r, g, b)
			Place(dot, x, y, cut or not same)
		end
	end
	-- (Left alone, the others stay where they were read.)
	for i = alone and #mates + 1 or used + 1, #mates do
		local dot = mates[i]
		if dot.glide then
			dot.glide = nil
			gliding = gliding - 1
		end
		View.Stand(dot, nil)
	end

	local quest = Shy.addons.Quest
	local marked = quest and quest.MarksBody and quest:MarksBody()
	STILL.Read(map, wide)
	local bx, by
	if not marked then bx, by = STILL.bx, STILL.by end
	View.Stand(corpse, bx, by)
	if bx then Clear(mx, my) end

	local px, py = STILL.px, STILL.py
	if px then
		local atlas = C_SuperTrack.IsSuperTrackingUserWaypoint() and "Waypoint-MapPin-Tracked" or "Waypoint-MapPin-Untracked"
		if pin.atlas ~= atlas then
			pin.atlas = atlas
			pin.icon:SetAtlas(atlas)
		end
	end
	View.Stand(pin, px, py)
end

-- The zoom changed: each stays where it was read, at its size on screen (read again within LOOK).
local function Restand()
	if not me then return end
	if me:IsShown() then View.Stand(me, me.x, me.y) end
	if corpse:IsShown() then View.Stand(corpse, corpse.x, corpse.y) end
	if pin:IsShown() then View.Stand(pin, pin.x, pin.y) end
	for _, dot in ipairs(mates) do
		if dot:IsShown() then View.Stand(dot, dot.x, dot.y) end
	end
end

local function Turn(dt)
	-- (Turned only as you turn.)
	local facing = GetPlayerFacing()
	if facing and facing ~= me.facing then
		me.facing = facing
		me.icon:SetRotation(facing)
	end
	if pingAt then
		local t = (GetTime() - pingAt) / PING
		if t >= PINGS then
			pingAt = nil
			ring:Hide()
		else
			local f = t % 1
			ring:SetSize(ME * (0.8 + f * 2.4), ME * (0.8 + f * 2.4))
			ring:SetAlpha((1 - f) * 0.9)
			ring:Show()
		end
	end
end

ns.Layer({
	id = "units",
	Use = function(on) if on and not me then Build() end end,
	Map = function()
		STILL.Forget()
		Read(true)
		Ping()
	end,
	Scale = Restand,
	Open = function() Ping() end,
	-- (Read LOOK apart while you move, GROUP.BEAT apart while you stand with a group: a look a beat on, the
	-- frames between only while a dot glides.)
	Tick = function(dt)
		local now = GetTime()
		if gliding > 0 then Glide(dt) end
		if now >= lookAt then
			local moving = Shy.Moving()
			lookAt = now + (moving and LOOK or GROUP.BEAT)
			-- (While you move, the others still a beat apart: they glide over it. Standing, every look is a beat.)
			local all = not moving or now >= groupAt
			if all then groupAt = now + GROUP.BEAT end
			Read(nil, not all)
		end
		Turn(dt)
		if pingAt ~= nil or gliding > 0 then return true end
		if #group > 0 then return math.max(0, lookAt - now) end
		return false
	end,
})

-- What stands still on the map until the game says otherwise: your corpse and your pin.
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "USER_WAYPOINT_UPDATED", "SUPER_TRACKING_CHANGED",
	"GROUP_ROSTER_UPDATE" }) do
	events:RegisterEvent(event)
end
local function Again()
	-- (Your corpse or your pin may have moved: read again at the next look.)
	STILL.Forget()
	if not View.IsOpen() then return end
	lookAt, groupAt = 0, 0
	View.Wake()
end
events:SetScript("OnEvent", Again)
-- (Your light wears the theme's.)
Shy:On("SHY_THEME", Again)
