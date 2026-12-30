-- The map window has two sides: "world" (the map) and "dungeons" (the dungeon journal, DungeonWindow.lua). This file
-- switches between them.
--
-- For the dungeons side, the journal is laid on a frame of ours (`host`) that covers the map and its row, but not the
-- window's header. With the map closed the journal is in a separate window, and switching to the world from there opens
-- the map. Dungeons are identified by their instance map ID.
--
--   Sides.Switch(parent, mine) -> frame   makes the two-button switch. mine: the side it's drawn on
--   Sides.Now() -> "world" | "dungeons"   the side the map window shows
--   Sides.MapUp() -> bool                 whether the map window is open and using our view
--   Sides.Turn(side)                      switches the open map window to a side
--   Sides.Enter(dungeon, x, y)            zooms in on x, y of the shown map and opens the journal on the dungeon
--   Sides.Back(dungeon) -> bool           undoes Enter: the world, with the view where it was. False if you didn't
--                                         come in that way
--   Sides.CanBack(dungeon) -> bool        whether Back would do that
--   Sides.Forget()                        Back no longer works. Call it when the journal leaves the dungeon
--   Sides.ToDoor(dungeon)                 shows the dungeon's entrance on the map
--   Sides.Door(dungeon) -> { map, x, y }  the entrance on the game's zone maps, or nil

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors

local Sides = {}
ns.Sides = Sides

local S = {
	tall = 22, glyph = 12,     -- the switch: its height, and the size of a half's picture
	pad = 8, gap = 5,          -- in a half: space at both ends, and between the picture and the word
	fade = UI.MOTION.slow,     -- seconds the journal takes to fade in
	deep = 2.2,                -- the least zoom on an entrance (1 shows the whole map)
	fresh = 1,                 -- seconds before `after` is ignored
}
local side = "world"
local host                   -- the frame in the map window that holds the journal
local stay                   -- { map, side }: the side you picked by hand while inside the dungeon `map`
local doors                  -- dungeon -> { map, x, y }
local after                  -- { dungeon, at }: OpenWorld is opening the window. dungeon: whose entrance to show, or nil
local came                   -- { dungeon, map, x, y, zoom }: the view before Sides.Enter

local function View() return ns.View end
local function Window() return ns.Window end

function Sides.Now() return side end

function Sides.MapUp()
	local window = Window()
	return window ~= nil and window.Shown() == true and View().InUse() == true
end

---------------------------------------------------------------------------
-- The host
---------------------------------------------------------------------------
-- Places the host. Returns its width, its height, and the inset that lines the journal's bar up with the map's edge,
-- so the switch is at the same spot on both sides.
local function Stand()
	local box, body, top, pad = Window().Room()
	if not host then
		host = CreateFrame("Frame", nil, box)
		-- Above the map's controls, below menus and tooltips.
		host:SetFrameStrata("DIALOG")
		host:SetFrameLevel(20)
		host:EnableMouse(true)
		host:EnableMouseWheel(true)
		host:SetScript("OnMouseWheel", function() end)
		host.ground = host:CreateTexture(nil, "BACKGROUND", nil, -8)
		host.ground:SetAllPoints()
		host.ground:SetColorTexture(0, 0, 0, 1)
		host:Hide()
	end
	-- How far the theme's border reaches into the body.
	local l, r, b = UI.BodyFlush(box)
	host:ClearAllPoints()
	host:SetPoint("TOPLEFT", body, "TOPLEFT", l, -top)
	host:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -r, b)
	return body:GetWidth() - l - r, body:GetHeight() - top - b, math.max(0, pad - l)
end

-- The journal covers the map, whose controls stay visible under it. A gamepad must not stop on those.
local under = {}
local function Cover(on)
	if not on then
		for frame in pairs(under) do UI.PadSkip(frame, false) end
		wipe(under)
		return
	end
	local box = Window().Box()
	for _, frame in ipairs({ box:GetChildren() }) do
		local holds = frame == host
		local head = box.head
		while head and not holds do
			holds = head == frame
			head = head:GetParent()
		end
		if not holds and not under[frame] then
			under[frame] = true
			UI.PadSkip(frame, true, true)
		end
	end
end

local sizing = false   -- laying the journal out can resize things and call Sized again
local function Sized()
	if sizing or side ~= "dungeons" or not (host and host:IsShown()) then return end
	sizing = true
	local width, height, x = Stand()
	ns.Journal.Home(host, width, height, x, Shy.Maps.OVER)
	sizing = false
end

function Sides.Turn(to)
	if to == "dungeons" then
		if not Sides.MapUp() then return end
		local was = side
		side = "dungeons"
		sizing = true
		local width, height, x = Stand()
		host:Show()
		Cover(true)
		ns.Journal.Home(host, width, height, x, Shy.Maps.OVER)
		sizing = false
		if was ~= "dungeons" then UI.FadeIn(host, S.fade) end
	else
		side, came = "world", nil
		if host then
			host:Hide()
			Cover(false)
		end
	end
end

-- Opens the map window on the world, at the dungeon's entrance if one is given. Shown finishes the job.
local function OpenWorld(dungeon)
	local window = Window()
	if not (window and T.db.on) then
		-- With our map switched off, Blizzard's is in use, and we don't open that one.
		T:Print("press your map key to see the world.")
		return
	end
	after = { dungeon = dungeon, at = GetTime() }
	local door = dungeon and ns.Journal.Door(dungeon)
	if door then View().Open(door.map) end
	window.Set(true)
end

---------------------------------------------------------------------------
-- The switch
---------------------------------------------------------------------------
-- `key` is the half clicked, `mine` the side the switch is on. Clicking Dungeons again opens the best one for you.
local function Pick(key, mine)
	local journal = ns.Journal
	if key == mine then
		if key == "dungeons" then journal.Open() end
		return
	end
	-- Inside a dungeon, the map keeps opening on the side you picked until you leave.
	local here = journal.Here()
	if here then stay = { map = here, side = key } end
	if key == "dungeons" then
		journal.Toggle(true)
	elseif Sides.MapUp() then
		Sides.Turn("world")
	else
		OpenWorld(nil)
	end
end

function Sides.Switch(parent, mine)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(S.tall)
	UI.Skin(f, C.bgHot)
	-- says: the tooltip, or nil for none.
	local function Half(key, label, says, hover)
		local b = CreateFrame("Button", nil, f)
		b.glyph = b:CreateTexture(nil, "ARTWORK")
		b.glyph:SetSize(S.glyph, S.glyph)
		b.glyph:SetPoint("LEFT", S.pad, 0)
		b.word = UI.Text(b, label, UI.TYPE.note, true, C.text)
		b.word:SetPoint("LEFT", b.glyph, "RIGHT", S.gap, 0)
		b:SetHeight(S.tall)
		if hover then
			Shy.Hover.Glyph(b.glyph, hover, S.glyph)
		else
			UI.Mipped(b.glyph, Shy.MEDIA .. "GlyphGlobe")
		end
		UI.Press(b, { fill = C.bgHot, bare = true, sink = { b.glyph } })
		function b:OnLook(s)
			if s.on and not s.down then UI.Paint(self.shyBg, C.fill) end
			UI.Tint(self.glyph, s.on and C.head or C.text)
			UI.Ink(self.word, s.on and C.head or C.text)
		end
		b:SetOn(key == mine)
		b:SetScript("OnClick", function() Pick(key, mine) end)
		if says then
			b:HookScript("OnEnter", function(self) UI.Tip(self, label, says, { side = "BOTTOM" }) end)
			b:HookScript("OnLeave", function(self) UI.TipHide(self) end)
		end
		return b
	end
	f.world = Half("world", "World")
	f.dungeons = Half("dungeons", "Dungeons", "Which dungeon suits you now, its map, its bosses and what they drop.", "kill")
	f.world:SetPoint("LEFT", f, "LEFT", 0, 0)
	f.dungeons:SetPoint("LEFT", f.world, "RIGHT", 0, 0)
	local function Fit()
		local wide = 0
		for _, half in ipairs({ f.world, f.dungeons }) do
			half:SetWidth(2 * S.pad + S.glyph + S.gap + math.ceil(half.word:GetStringWidth()))
			wide = wide + half:GetWidth()
		end
		f:SetWidth(wide)
	end
	Fit()
	-- Themes have different fonts.
	Shy:On("SHY_THEME", Fit)
	return f
end

-- The key binding (Bindings.xml) clicks this button.
local KEY = "ShyMapsDungeonsKey"
_G["BINDING_NAME_CLICK " .. KEY .. ":LeftButton"] = "Dungeon journal"
local key = CreateFrame("Button", KEY, UIParent)
key:Hide()
key:SetScript("OnClick", function()
	if ns.Journal and ns.Journal.Toggle then ns.Journal.Toggle() end
end)

---------------------------------------------------------------------------
-- The door
---------------------------------------------------------------------------
-- Finds every dungeon's entrance on the game's zone maps, matched by name. That's many zones, so ns.Ahead does a few
-- at a time after login. limit: zones per call, nil for all. Returns true while there are more.
local doorScan = { zones = nil, at = 0, done = false, EACH = 6 }
local function ScanDoors(limit)
	if doorScan.done then return false end
	local J = ns.Dungeons
	if not (J and C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap and C_Map.GetFallbackWorldMapID
		and C_Map.GetMapChildrenInfo) then
		doorScan.done = true
		return false
	end
	if not doors then
		doors = {}
		doorScan.zones = C_Map.GetMapChildrenInfo(C_Map.GetFallbackWorldMapID(), Enum.UIMapType.Zone, true) or {}
		doorScan.at = 0
	end
	local zones = doorScan.zones
	local count = 0
	while doorScan.at < #zones do
		doorScan.at = doorScan.at + 1
		local zone = zones[doorScan.at]
		local list = C_EncounterJournal.GetDungeonEntrancesForMap(zone.mapID)
		if list then
			for i = 1, #list do
				local door = list[i]
				local map = J.ByName(door.name)
				if map and not doors[map] then
					local x, y = door.position:GetXY()
					doors[map] = { map = zone.mapID, x = x, y = y }
				end
			end
		end
		count = count + 1
		if limit and count >= limit then return doorScan.at < #zones end
	end
	doorScan.zones, doorScan.done = nil, true
	return false
end

if ns.Ahead then
	ns.Ahead(function() return ScanDoors(doorScan.EACH) end)
end

function Sides.Door(dungeon)
	if not doorScan.done then ScanDoors(nil) end
	return doors and doors[dungeon] or nil
end

-- Moves the view to the door's map, then zooms in on it.
local function Land(door)
	local view = View()
	local function Close()
		-- View.Fly can end on the continent instead of the zone. The door's x and y only fit its zone's map.
		if view.Map() ~= door.map and not view.Show(door.map, "into") then return end
		view.Glide(door.x, door.y, math.max(view.Scale() / view.Fit(), S.deep))
	end
	if view.Map() == door.map then
		Close()
	elseif not view.Fly(door.map, Close) then
		if view.Show(door.map, "into") then Close() end
	end
end

function Sides.Enter(dungeon, x, y)
	local view = View()
	local on = view.Map()
	local was
	if on then
		local cx, cy = view.Center()
		if cx and cy then was = { dungeon = dungeon, map = on, x = cx, y = cy, zoom = view.Scale() / view.Fit() } end
	end
	if x and y and on then view.Glide(x, y, math.max(view.Scale() / view.Fit(), S.deep)) end
	ns.Journal.Open(dungeon)
	came = was   -- after Open, which can call Sides.Forget
end

function Sides.Forget() came = nil end

function Sides.CanBack(dungeon)
	return came ~= nil and came.dungeon == dungeon and side == "dungeons" and Sides.MapUp()
end

function Sides.Back(dungeon)
	local was = came
	if not Sides.CanBack(dungeon) then return false end
	local here = ns.Journal.Here()
	if here then stay = { map = here, side = "world" } end
	Sides.Turn("world")
	local view = View()
	if view.Map() ~= was.map and not view.Show(was.map) then return true end
	view.Glide(was.x, was.y, was.zoom)
	return true
end

function Sides.ToDoor(dungeon)
	local door = ns.Journal.Door(dungeon)
	if not door then return end
	local here = ns.Journal.Here()
	if here then stay = { map = here, side = "world" } end
	if not Sides.MapUp() then
		OpenWorld(dungeon)
		return
	end
	Sides.Turn("world")
	Land(door)
end

---------------------------------------------------------------------------
-- The map's window
---------------------------------------------------------------------------
-- Picks the side the map window opens on: the world if OpenWorld opened it, the journal if you're inside a dungeon it
-- has (unless you switched to the world in there), else the world.
local function Shown()
	local journal = ns.Journal
	local asked = after
	after = nil
	if View().InUse() ~= true then
		side = "world"
		return
	end
	journal.Yield()
	if asked and GetTime() - asked.at <= S.fresh then
		Sides.Turn("world")
		local door = asked.dungeon and journal.Door(asked.dungeon)
		-- The view isn't open until the next frame.
		if door then C_Timer.After(0, function()
			if Sides.MapUp() and side == "world" then Land(door) end
		end) end
		return
	end
	local here = journal.Here()
	if not here then
		stay = nil
		Sides.Turn("world")
	elseif stay and stay.map == here and stay.side == "world" then
		Sides.Turn("world")
	else
		journal.Toggle(true)
	end
end

local function Hidden()
	side, came = "world", nil
	if host then host:Hide() end
end

if ns.Window then
	ns.Window.Tell(function(what)
		if what == "shown" then
			Shown()
		elseif what == "hidden" then
			Hidden()
		else
			Sized()
		end
	end)
	-- Themes have borders of different widths.
	Shy:On("SHY_THEME", function() Sized() end)
	-- Fires for every window whose body changed.
	Shy:On("SHY_BODY", function(f)
		if f == ns.Window.Box() then Sized() end
	end)
end

-- Our map was switched off with the journal showing.
ns.OnApply(function()
	if side == "dungeons" and not Sides.MapUp() then Hidden() end
end)
