-- Shy.Waypoint: the game's map pin and its arrow. Every Shy addon sets them through here.
--
-- Changing either makes an open world map redraw its pins, and the game blocks that in combat if an addon caused it.
-- So with the map open in combat, changes wait until combat ends or the map closes. Only the latest pin and the
-- latest arrow target are kept, and the functions below already return them.
--
--   Shy.Waypoint.Set(map, x, y [, track])   x, y: 0 to 1 across the map. track: true points the arrow at the pin,
--                                           false takes it off, nil leaves it alone. Returns false if the map can't
--                                           have a pin.
--   Shy.Waypoint.Clear()                    removes the pin
--   Shy.Waypoint.Track(on)                  points the arrow at the pin, or takes it off
--   Shy.Waypoint.Quest(id [, before])       points the arrow at a quest (0 for none). before() runs just before it's
--                                           set, which may be after the wait.
--   Shy.Waypoint.Get() -> point or nil      the pin: { uiMapID, position = { x, y } }
--   Shy.Waypoint.Has()                      whether there's a pin
--   Shy.Waypoint.QuestID()                  the quest the arrow points at, or 0
--   Shy.Waypoint.Tracking()                 whether the arrow points at the pin
--   Shy.Waypoint.Held()                     whether a change made now would wait

local Waypoint = {}
Shy.Waypoint = Waypoint

local WAIT = 0.25   -- seconds between tries while a change waits

-- The changes that are waiting, nil if none.
local point         -- { map, x, y }, or false to remove the pin
local arrow         -- { quest = id, before = fn } or { pin = on }
local looking = false

function Waypoint.Held()
	if not InCombatLockdown() then return false end
	local map = WorldMapFrame
	return map ~= nil and map:IsVisible()
end

local function Apply()
	local pin, aim = point, arrow
	point, arrow = nil, nil
	if pin then
		C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(pin.map, pin.x, pin.y))
	elseif pin == false and C_Map.HasUserWaypoint() then
		C_Map.ClearUserWaypoint()
	end
	if not aim then return end
	if aim.quest then
		if aim.before then aim.before() end
		C_SuperTrack.SetSuperTrackedQuestID(aim.quest)
	else
		C_SuperTrack.SetSuperTrackedUserWaypoint(aim.pin)
	end
end

local Look
local function Go()
	if Waypoint.Held() then
		if not looking then
			looking = true
			C_Timer.After(WAIT, Look)
		end
		return
	end
	Apply()
end

function Look()
	looking = false
	if point ~= nil or arrow then Go() end
end

-- Taking the arrow off the pin doesn't cancel a quest that's waiting.
local function Aim(want)
	if want.pin == false and arrow and arrow.quest then return end
	arrow = want
end

function Waypoint.Set(map, x, y, track)
	if not (map and x and y and C_Map.CanSetUserWaypointOnMap(map)) then return false end
	point = { map = map, x = x, y = y }
	if track ~= nil then Aim({ pin = track }) end
	Go()
	return true
end

function Waypoint.Clear()
	if not Waypoint.Has() then return end
	point = false
	if arrow and arrow.pin then arrow = nil end
	Go()
end

function Waypoint.Track(on)
	Aim({ pin = on and true or false })
	Go()
end

function Waypoint.Quest(id, before)
	Aim({ quest = id or 0, before = before })
	Go()
end

function Waypoint.Get()
	if point then return { uiMapID = point.map, position = { x = point.x, y = point.y } } end
	if point == false or not C_Map.HasUserWaypoint() then return nil end
	return C_Map.GetUserWaypoint()
end

function Waypoint.Has()
	if point ~= nil then return point ~= false end
	return C_Map.HasUserWaypoint() == true
end

function Waypoint.QuestID()
	if arrow then
		if arrow.quest then return arrow.quest end
		if arrow.pin then return 0 end
	end
	return C_SuperTrack.GetSuperTrackedQuestID() or 0
end

function Waypoint.Tracking()
	if point == false then return false end
	if arrow then
		if arrow.pin ~= nil then return arrow.pin end
		if arrow.quest ~= 0 then return false end
	end
	return C_SuperTrack.IsSuperTrackingUserWaypoint() == true
end
