-- You, your group, your corpse and your map pin on the map.
--
-- ns.Person draws a player: a dot in their class color with their name. Friends.lua uses it too, and its tooltip and
-- menu are used here. In a raid only your own party gets names, because 40 would cover the map.

local ADDON, ns = ...
local T, View = ns.T, ns.View
local UI = Shy.UI

local LOOK = 0.05             -- seconds between reads while you move
-- No event says a group member moved, so their positions are read every BEAT seconds. Dots glide between reads if
-- they moved at least STEP, or jump if they moved JUMP or more (both in pin units).
local GROUP = { BEAT = 0.2, STEP = 1, JUMP = 80 }
local ME = 26                 -- size of your arrow
-- Returns the texture size that makes a pin look the size Shy.Maps.MARKER gives its class. `share` is how much of
-- the texture the drawing fills, or nil for our painted icons.
ns.MARKS = { skull = 0.98 }
function ns.MarkSide(class, share)
	return Shy.Maps.MARKER.map[class] / (share or Shy.Art.fill)
end
local BODY = { size = ns.MarkSide("body", ns.MARKS.skull), you = 11 }   -- you: radius of your arrow
local PING = 1.1              -- seconds per ring
local PINGS = 2

local me, light, ring         -- your arrow, the glow under it and the ping ring
local mates = {}              -- group dots, reused
local corpse, pin
local lookAt, pingAt = 0, nil  -- when the next read is due, and when the ping started (GetTime)
local groupAt = 0             -- when the group is next read
local gliding = 0             -- how many dots are gliding

local group = {}              -- reused by Members
local UNITS = { raid = {}, party = {}, none = {}, RAID = 40, PARTY = 4 }
for i = 1, UNITS.RAID do UNITS.raid[i] = "raid" .. i end
for i = 1, UNITS.PARTY do UNITS.party[i] = "party" .. i end

-- Returns the unit IDs of your group, without you.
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

--   Person.Dress(pin) -> pin               makes a pin look like a player. The caller anchors pin.label.
--   Person.Paint(pin, name, r, g, b)       sets the name (nil for none) and color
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

-- Runs several times a second, so it returns early if nothing changed.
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

-- Returns the name and surname joined the way chat and the friends list do, or nil if they're secret.
local function FullName(unit)
	local name, surname = UnitNameUnmodified(unit)
	if issecretvalue(name) or issecretvalue(surname) or not name then return nil end
	if surname and surname ~= "" then
		return name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
	end
	return name
end
ns.FullName = FullName

-- True if the unit gets a name on the map.
local function Named(unit, raid)
	if not raid then return true end
	local mine = UnitInParty(unit)
	return not issecretvalue(mine) and mine == true
end

-- Friends.lua loads after this file, so look it up when needed.
local function MateTip(self)
	if ns.Friends then ns.Friends.Tip(self) end
end
local function MateClick(self, button)
	if ns.Friends then ns.Friends.Click(self, button) end
end

-- Returns your map pin's map ID, x, y (0 to 1) and a text like "Durotar 50.0, 40.0", or nil.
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
	Shy.Hover.Show(self, content)
end

-- Also used by the share button in Shares.lua.
function ns.PinMenu(root)
	local share = Shy.Way.Share
	if not Shy.Way.missing and share and share.Write then share.Write(root, share.Pin, "Share with") end
	UI.TellMenu(root, "Link in chat", function() return "Meet me here:" end, function()
		local map, x, y = PinPlace()
		return map, x, y
	end)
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
	-- On the lift, your arrow stays visible when View.Focus dims everything else.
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

-- Converts a position on map `from` to one on `map`. The result can be outside 0 to 1.
local function Carry(map, from, x, y)
	if x == nil or y == nil or issecretvalue(x) or issecretvalue(y) then return nil end
	local world, n0, w0, n1, w1 = View.World(from)
	if not world then return nil end
	return ns.OnMap(map, world, n0 + y * (n1 - n0), w0 + x * (w1 - w0))
end

-- Moves a dot to x, y, gliding if the step is big enough to see (GROUP). `cut` skips the glide, for a new map or when
-- the dot now shows someone else.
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

-- Fades the corpse mark as your arrow (at mx, my) covers it.
local function Clear(mx, my)
	local clear = 1
	if mx then
		-- Distance between them in pin units.
		local w, h = View.Size()
		local far = math.sqrt(((corpse.x - mx) * w) ^ 2 + ((corpse.y - my) * h) ^ 2) * View.Scale() / View.Grow()
		clear = math.floor(Shy.Maps.Clear(far, BODY.you + BODY.size * Shy.Maps.BODY.half) * 100 + 0.5) / 100
	end
	if corpse.clear ~= clear then
		corpse.clear = clear
		corpse:SetAlpha(clear)
	end
end

-- Caches your corpse (bx, by) and map pin (px, py) on `map`. Each API call creates a table, so they're only read on a
-- new map, after an event (Forget), or every EVERY seconds. `wide` is the continent to try when they're off `map`.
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
	local mark = C_Map.HasUserWaypoint() and C_Map.GetUserWaypointPositionForMap(map)
	local px, py
	if mark then
		px, py = mark:GetXY()
	elseif wide and Shy.Waypoint.Has() then
		local point = Shy.Waypoint.Get()
		local at = point and point.position
		if at and point.uiMapID then px, py = Carry(map, point.uiMapID, at.x, at.y) end
	end
	STILL.px, STILL.py = px, py
end

-- Reads everyone's position and places the pins. `cut` skips the glides. `alone` leaves the group where it is: each
-- position read creates a table, which adds up in a raid.
local function Read(cut, alone)
	local map = View.Map()
	if not (map and me) then return end
	local light3 = Shy.Theme.light
	if light.r ~= light3[1] or light.g ~= light3[2] or light.b ~= light3[3] then
		light.r, light.g, light.b = light3[1], light3[2], light3[3]
		light:SetVertexColor(light3[1], light3[2], light3[3], 0.45)
	end
	-- `true` allows positions past the edges. You can be in the next zone and still in view.
	local mx, my = View.PlayerAt(map, true)
	View.Stand(me, mx, my)
	-- The game returns no position for someone off this map. If the view shows land past its edges, use their position
	-- on the continent instead.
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
			-- FullName, cached on the dot. Joining strings for a whole raid several times a second makes garbage.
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
			local same = dot.read == dot.who
			dot.read = dot.who
			Person.Paint(dot, Named(unit, raid) and dot.who or nil, r, g, b)
			Place(dot, x, y, cut or not same)
		end
	end
	for i = alone and #mates + 1 or used + 1, #mates do
		local dot = mates[i]
		if dot.glide then
			dot.glide = nil
			gliding = gliding - 1
		end
		View.Stand(dot, nil)
	end

	-- ShyQuest can mark your corpse itself. Then this one hides.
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

-- After a zoom, places the pins again without reading positions.
local function Restand()
	if not me then return end
	if me:IsShown() then View.Stand(me, me.x, me.y) end
	if corpse:IsShown() then View.Stand(corpse, corpse.x, corpse.y) end
	if pin:IsShown() then View.Stand(pin, pin.x, pin.y) end
	for _, dot in ipairs(mates) do
		if dot:IsShown() then View.Stand(dot, dot.x, dot.y) end
	end
end

-- Turns your arrow and runs the ping.
local function Turn(dt)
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
	-- Returns true to run every frame, seconds until the next run, or false to rest.
	Tick = function(dt)
		local now = GetTime()
		if gliding > 0 then Glide(dt) end
		if now >= lookAt then
			local moving = Shy.Moving()
			lookAt = now + (moving and LOOK or GROUP.BEAT)
			-- The group is only read every BEAT, even while you move.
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

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "USER_WAYPOINT_UPDATED", "SUPER_TRACKING_CHANGED",
	"GROUP_ROSTER_UPDATE" }) do
	events:RegisterEvent(event)
end
local function Again()
	STILL.Forget()
	if not View.IsOpen() then return end
	lookAt, groupAt = 0, 0
	View.Wake()
end
events:SetScript("OnEvent", Again)
-- The glow under your arrow uses the theme's color.
Shy:On("SHY_THEME", Again)
