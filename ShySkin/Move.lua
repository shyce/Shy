-- Lets you move the game's windows by the title bar and resize them by the edges. Covers everything in UIPanelWindows,
-- plus the world map. Works while the restyle is on (T.db.on) and `moveWindows` is.
--
-- The game places a window again every time it opens, so a hook on SetPoint puts your position back.
-- frame.shyApplying is true while we move a frame ourselves, so that hook skips it.
--
-- Some of our windows replace one of the game's (UI.WindowIn). The game's stays open but empty, with ours as its child.
-- While ours is shown, the game's can't be moved or resized, and its saved position and scale aren't applied: a child
-- gets its parent's scale, and our window's handles can't change that.

local ADDON, ns = ...
local T = ns.T
local abs, max, min = math.abs, math.max, math.min

local MOVE = {
	extra = { "WorldMapFrame" },
	strip = 24,   -- height of the drag area on a window with no TitleContainer
	clear = 30,   -- space left for the close button
	edge = 6,     -- least gap to the screen's edge, in UIParent units: borders are drawn a little outside the frame
}
local hooked, handles, gripped = {}, {}, {}   -- by frame. handles: the drag areas. gripped: the grips from HUD.GripFrame
local scaled = {}   -- frame -> true while it has a scale set here
local on = false
local later = {}   -- key -> function to run after combat

-- Runs fn now, or after combat. The newest fn wins for each key.
local function Later(key, fn)
	if InCombatLockdown() then later[key] = fn else fn() end
end
local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function()
	for key, fn in pairs(later) do
		later[key] = nil
		fn()
	end
end)

local function Saved(frame) return T.db.frames[frame:GetName()] end
local function Locked(frame) return InCombatLockdown() and frame:IsProtected() end

-- Our window that replaces this one, or nil if there is none or it's turned off.
local function Ours(frame)
	local box = Shy.UI.WindowInside(frame)
	return box and box:IsShown() and box or nil
end

-- Where a point sits on a rectangle, as a share of its width and height from the bottom left.
local SHARE = {
	BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 },
	LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 }, RIGHT = { 1, 0.5 },
	TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 },
}

-- One axis of a window on a screen of another size: the free space around it is split the way it was.
-- `was` is the screen's size when the window was saved, or nil if that isn't known. The window stays on the screen,
-- `edge` from its sides. `over`: how much more it needs at the right or the top.
local function Along(at, size, was, now, edge, over)
	if was and was > size then at = at / (was - size) * (now - size) end
	return max(edge, min(at, now - size - edge - over))
end

-- Returns the window's left and top from the screen's bottom left, in the frame's units, or nil if they can't be
-- worked out. The same window can be taller than when you placed it (our version of it, another tab), so its title bar
-- is what stays where you put it. saved.tall is its height then, saved.at its scale. Older places have neither.
local function Spot(frame, saved)
	local w, h = UIParent:GetSize()
	local scale = frame:GetScale()
	local wide, tall = frame:GetWidth() * scale, frame:GetHeight() * scale
	local own, rel = SHARE[saved.point], SHARE[saved.relPoint]
	if wide <= 0 or tall <= 0 or not own or not rel then return nil end
	local fromW, fromH, at = saved.w or w, saved.h or h, saved.scale or saved.at or scale
	local was = saved.tall or tall
	local left = rel[1] * fromW + saved.x * at - own[1] * wide
	local bottom = rel[2] * fromH + saved.y * at + (1 - own[2]) * was - tall
	local same = saved.w and abs(saved.w - w) < 1 and abs(saved.h - h) < 1
	-- The frame can fit exactly while its border and its title bar, which reach past it, don't. Leave room for those too.
	local edge, rise = max(MOVE.edge, Shy.UI.LookOut(Shy.Theme.Look())), ns.HeadRise(frame) * scale
	left = Along(left, wide, not same and saved.w or nil, w, edge, 0)
	bottom = Along(bottom, tall, not same and saved.h or nil, h, edge, rise)
	-- Too tall for the screen: the title bar stays in reach.
	if tall > h - 2 * edge - rise then bottom = h - edge - rise - tall end
	return left / scale, (bottom + tall) / scale
end

local function Apply(frame)
	if frame.shyApplying then return end
	local saved, box = Saved(frame), Ours(frame)
	if box then
		if not scaled[frame] then return end
	elseif not on or not saved then
		return
	end
	if frame == WorldMapFrame and WorldMapFrame:IsMaximized() then return end
	if Locked(frame) then
		Later(frame, function() Apply(frame) end)
		return
	end
	frame.shyApplying = true
	if box then
		scaled[frame] = nil
		frame:SetScale(1)
		frame.shyApplying = false
		Shy.HUD.Apply(box)   -- its anchor offsets depend on its effective scale
		return
	end
	if saved.scale then
		scaled[frame] = true
		frame:SetScale(saved.scale)
	end
	if saved.point then
		local x, top = Spot(frame, saved)
		frame:ClearAllPoints()
		if x then
			-- By its top, so a window that grows in combat, when we can't move it, grows down.
			frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, top)
		else
			frame:SetPoint(saved.point, UIParent, saved.relPoint, saved.x, saved.y)
		end
	end
	frame.shyApplying = false
end

-- Its title bar now reaches further above the frame, or less far (ns.HeadRise). A hidden window is placed as it opens.
function ns.WindowGrew(frame)
	if frame:IsShown() and not frame.shyMoving then Apply(frame) end
end

local function Remember(frame)
	local saved = T.db.frames[frame:GetName()] or {}
	local point, _, relPoint, x, y = frame:GetPoint(1)
	saved.point, saved.relPoint, saved.x, saved.y = point, relPoint, x, y
	saved.w, saved.h = UIParent:GetSize()   -- the screen it was placed on
	saved.at = frame:GetScale()
	saved.tall = frame:GetHeight() * saved.at
	T.db.frames[frame:GetName()] = saved
	Shy.Settings.Refresh()
end

-- Shows the snap lines while you drag.
local guideDriver = CreateFrame("Frame")

local function OnDragStart(frame)
	if not on or Locked(frame) then return end
	if frame == WorldMapFrame and WorldMapFrame:IsMaximized() then return end
	frame.shyWasClamped = frame:IsClampedToScreen()
	frame:SetClampedToScreen(true)
	frame:StartMoving()
	frame.shyMoving = true
	guideDriver:SetScript("OnUpdate", function() Shy.HUD.Guide(frame) end)
end

local function OnDragStop(frame)
	if not frame.shyMoving then return end
	frame.shyMoving = false
	guideDriver:SetScript("OnUpdate", nil)
	frame:StopMovingOrSizing()
	local x, y = Shy.HUD.Guide(frame)
	Shy.HUD.Unguide()
	if x and not Locked(frame) then
		frame.shyApplying = true
		frame:ClearAllPoints()
		frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
		frame.shyApplying = false
	end
	frame:SetClampedToScreen(frame.shyWasClamped)
	-- Keeps the client from saving the position too.
	frame:SetUserPlaced(false)
	Remember(frame)
	Apply(frame)   -- dropped against the screen's edge: moves in until its border shows
end

-- Adds the resize handles, the first time a window shows.
local function Grip(frame)
	if gripped[frame] or not on or not Shy.HUD.GripFrame then return end
	-- Some restyled windows, like the spellbook, already have handles. That can change, so check on every show.
	if Shy.HUD.ShapesItself and Shy.HUD.ShapesItself(frame) then return end
	gripped[frame] = Shy.HUD.GripFrame(frame, {
		title = function()
			local text = frame.TitleContainer and frame.TitleContainer.TitleText and frame.TitleContainer.TitleText:GetText()
			-- DialogHeaderTemplate, which the game menu uses.
			if not text and frame.Header and frame.Header.Text then text = frame.Header.Text:GetText() end
			if type(text) == "string" and not issecretvalue(text) and text ~= "" then return text end
			return "Window"
		end,
		over = function() return Shy.HUD.HousingOf(frame) or frame end,
		shown = function()
			return on and T.db.moveCorners ~= false and not Ours(frame)
				and not (frame == WorldMapFrame and WorldMapFrame:IsMaximized())
		end,
		held = function(_, holding) frame.shyApplying = holding end,
		kept = function()
			Remember(frame)
			T.db.frames[frame:GetName()].scale = frame:GetScale()
			scaled[frame] = true
		end,
	})
end

-- Only the title bar drags. If the whole window did, so would its scroll bars and sliders.
-- "Housing" is a panel of ours that's bigger than the window, like the game menu's (Shy.HUD.SetHousing).
local function PlaceHandle(frame)
	local handle = handles[frame]
	if not handle then return end
	handle:ClearAllPoints()
	local housing = Shy.HUD.HousingOf(frame)
	local title = frame.TitleContainer or (frame.BorderFrame and frame.BorderFrame.TitleContainer)
	if housing then
		handle:SetPoint("TOPLEFT", housing, "TOPLEFT", 0, 0)
		handle:SetPoint("TOPRIGHT", housing, "TOPRIGHT", 0, 0)
		handle:SetHeight(MOVE.strip)
		handle:SetFrameLevel(frame:GetFrameLevel() + 1)
	elseif title then
		handle:SetAllPoints(title)
		handle:SetFrameLevel(title:GetFrameLevel() + 1)
	else
		handle:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
		handle:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -MOVE.clear, 0)
		handle:SetHeight(MOVE.strip)
		handle:SetFrameLevel(frame:GetFrameLevel() + 1)
	end
end

-- Turns the drag area on or off.
local function Arm(frame)
	handles[frame]:EnableMouse(on and not Ours(frame))
end

local function Hook(frame)
	if hooked[frame] or not frame.GetName or not frame:GetName() then return end
	-- Its Blizzard addon may have loaded during combat.
	if Locked(frame) then
		Later("hook:" .. frame:GetName(), function() Hook(frame) end)
		return
	end
	hooked[frame] = true
	frame:SetMovable(true)
	local handle = CreateFrame("Frame", nil, frame)
	handles[frame] = handle
	PlaceHandle(frame)
	frame:HookScript("OnShow", PlaceHandle)
	Arm(frame)
	frame:HookScript("OnShow", Arm)   -- our window may have been turned on or off while this one was closed
	handle:RegisterForDrag("LeftButton")
	handle:SetScript("OnDragStart", function() OnDragStart(frame) end)
	handle:SetScript("OnDragStop", function() OnDragStop(frame) end)
	frame:HookScript("OnHide", OnDragStop)
	frame:HookScript("OnShow", Apply)
	frame:HookScript("OnShow", Grip)
	-- Another tab, or our version of the window, can be a different height.
	frame:HookScript("OnSizeChanged", function()
		if frame:IsShown() and not frame.shyMoving then Apply(frame) end
	end)
	hooksecurefunc(frame, "SetPoint", Apply)
	Apply(frame)
	if frame:IsShown() then Grip(frame) end
end

local function HookAll()
	for name in pairs(rawget(_G, "UIPanelWindows") or {}) do
		local frame = _G[name]
		if type(frame) == "table" then Hook(frame) end
	end
	for _, name in ipairs(MOVE.extra) do
		if _G[name] then Hook(_G[name]) end
	end
end

-- Puts a window back to the game's size and position. If it's open it goes to the default spot for now, and the game
-- places it properly the next time.
local function Home(frame)
	if Locked(frame) then
		Later("home:" .. frame:GetName(), function()
			if not (on and Saved(frame)) then Home(frame) end
		end)
		return
	end
	frame.shyApplying = true
	scaled[frame] = nil
	frame:SetScale(1)
	if frame:IsShown() then
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
	end
	frame.shyApplying = false
end

function ns.ResetWindows()
	for name in pairs(T.db.frames) do
		T.db.frames[name] = nil
		local frame = _G[name]
		if type(frame) == "table" and frame.SetScale then Home(frame) end
	end
	Shy.Settings.Refresh()
end
function T:ResetWindows() ns.ResetWindows() end   -- for ShyTweaks' /resetwindows
function ns.MovedWindows()
	local list = {}
	for name in pairs(T.db.frames) do list[#list + 1] = name end
	table.sort(list)
	return list
end

local function Wanted() return not T.asleep and T.db.on == true and T.db.moveWindows ~= false end

-- Turns moving on or off to match the settings.
function ns.Move()
	local want = Wanted()
	if want == on then return end
	if not want then
		for frame in pairs(hooked) do
			if frame.shyMoving then OnDragStop(frame) end
		end
	end
	on = want
	if on then HookAll() end
	for frame in pairs(handles) do
		Arm(frame)
		if on then
			Apply(frame)
			if frame:IsShown() then Grip(frame) end
		elseif Saved(frame) then
			Home(frame)
		end
	end
end

-- One-time import of the positions ShyTweaks saved, from when this was one of its features.
local function Adopt()
	if T.db.framesAdopted then return end
	T.db.framesAdopted = true
	local old = rawget(_G, "ShyTweaksDB")
	if type(old) ~= "table" or type(old.frames) ~= "table" then return end
	for name, saved in pairs(old.frames) do
		if T.db.frames[name] == nil and type(saved) == "table" then T.db.frames[name] = Shy.CopyTable(saved) end
	end
	if type(old.features) == "table" and old.features.moveWindows == false then T.db.moveWindows = false end
end

-- Positions from before the screen was saved with them: they count as placed on the screen you log in with.
local function Stamp()
	local w, h = UIParent:GetSize()
	for _, saved in pairs(T.db.frames) do
		if saved.point and not saved.w then saved.w, saved.h = w, h end
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ADDON_LOADED")
-- OnDragStop doesn't always fire in this client.
events:RegisterEvent("GLOBAL_MOUSE_UP")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
Shy.Entered(events)
events:SetScript("OnEvent", function(_, event)
	if event == "GLOBAL_MOUSE_UP" then
		for frame in pairs(hooked) do
			if frame.shyMoving then OnDragStop(frame) end
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- A protected window can't be dropped in combat, so drop it now, before combat locks it.
		for frame in pairs(hooked) do
			if frame.shyMoving and frame:IsProtected() then OnDragStop(frame) end
		end
	elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
		Adopt()
		if event == "PLAYER_ENTERING_WORLD" then Stamp() end
		ns.Move()
	elseif on then
		HookAll()   -- a Blizzard addon may have brought new windows
	end
end)
Shy:On("SHY_SETTING", function(addon, key)
	if addon == T and (key == "on" or key == "moveWindows") then ns.Move() end
end)
-- One of our windows was put inside a game window. Its OnShow and OnHide also run when it's turned on or off in Settings
-- while the game's window is open.
local watched = setmetatable({}, { __mode = "k" })   -- our windows that have the hooks
Shy:On("SHY_WINDOW_IN", function(box, frame)
	local function Switched()
		if not hooked[frame] then return end
		Arm(frame)
		Apply(frame)
		if gripped[frame] then gripped[frame]:Follow() end
	end
	if not watched[box] then
		watched[box] = true
		box:HookScript("OnShow", Switched)
		box:HookScript("OnHide", Switched)
	end
	Switched()
end)
-- The screen changed size: open windows move at once, the others when they open.
Shy:On("SHY_SCREEN", function()
	if not on then return end
	for frame in pairs(hooked) do
		if frame:IsShown() then Apply(frame) end
	end
end)
Shy:On("SHY_SLEPT", function(a) if a == T then ns.Move() end end)
Shy:On("SHY_JOINED", function() ns.Move() end)
