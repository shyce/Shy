-- Move and size the game's windows (every UIPanelWindows entry, and the world map): dragged by the title bar, each
-- corner and side sizing it with the core's grip, lining up as the family's pieces do. On while the game wears our
-- look (Windows and bars: ShyUI), in any look, the game's own too; its own switch in Settings (moveWindows).
-- The panel manager anchors a window again each time it opens: a post-hook on SetPoint puts the saved spot back.
-- Switched off, a window you moved goes back to the game's size and spot, and its title bar drags nothing.

local ADDON, ns = ...
local T = ns.T

local MOVE = {
	extra = { "WorldMapFrame" },
	strip = 24,   -- the drag strip's height on a window with no TitleContainer
	clear = 30,   -- room left for the close button in its corner
}
local hooked, handles, gripped = {}, {}, {}
local on = false
local later = {}   -- what waits for the fight to end, by key

-- Run fn now, or once the fight ends (a protected window can't move in one).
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

local function Apply(frame)
	local saved = Saved(frame)
	if not on or not saved or frame.shyApplying then return end
	if frame == WorldMapFrame and WorldMapFrame:IsMaximized() then return end
	if Locked(frame) then
		Later(frame, function() Apply(frame) end)
		return
	end
	frame.shyApplying = true
	if saved.scale then frame:SetScale(saved.scale) end
	if saved.point then
		frame:ClearAllPoints()
		frame:SetPoint(saved.point, UIParent, saved.relPoint, saved.x, saved.y)
	end
	frame.shyApplying = false
end

local function Remember(frame)
	local saved = T.db.frames[frame:GetName()] or {}
	local point, _, relPoint, x, y = frame:GetPoint(1)
	saved.point, saved.relPoint, saved.x, saved.y = point, relPoint, x, y
	T.db.frames[frame:GetName()] = saved
	Shy.Settings.Refresh()
end

-- While a window moves, the guides show what it lines up with; let go of, it snaps there.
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
	-- The position is saved here, not in the client's layout cache.
	frame:SetUserPlaced(false)
	Remember(frame)
end

-- Every corner and side of an open window sizes it (the core's grip), what lies opposite staying put. Made as a window
-- first shows: most are never opened.
local function Grip(frame)
	if gripped[frame] or not on or not Shy.HUD.GripFrame then return end
	-- A window that shapes itself (the dressed spellbook flows: more spells, not larger ones) keeps its own handles. It
	-- is asked again each time it shows: its owner may take hold of it later, or let go.
	if Shy.HUD.ShapesItself and Shy.HUD.ShapesItself(frame) then return end
	gripped[frame] = true
	Shy.HUD.GripFrame(frame, {
		title = function()
			local text = frame.TitleContainer and frame.TitleContainer.TitleText and frame.TitleContainer.TitleText:GetText()
			-- A dialog's header (DialogHeaderTemplate: the game menu's).
			if not text and frame.Header and frame.Header.Text then text = frame.Header.Text:GetText() end
			if type(text) == "string" and not issecretvalue(text) and text ~= "" then return text end
			return "Window"
		end,
		-- Its panel where one is drawn for it larger than the frame.
		over = function() return Shy.HUD.HousingOf(frame) or frame end,
		shown = function()
			return on and T.db.moveCorners ~= false and not (frame == WorldMapFrame and WorldMapFrame:IsMaximized())
		end,
		held = function(_, holding) frame.shyApplying = holding end,
		kept = function()
			Remember(frame)
			T.db.frames[frame:GetName()].scale = frame:GetScale()
		end,
	})
end

-- Over the title bar only: with the whole window registered, scroll bar thumbs and sliders start a window drag. A
-- window with a panel drawn for it larger than itself (Shy.HUD.SetHousing: the game menu's) is dragged by that panel's
-- title strip, placed again as it shows.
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

local function Hook(frame)
	if hooked[frame] or not frame.GetName or not frame:GetName() then return end
	-- A load-on-demand window can load in a fight; a protected one waits.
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
	handle:EnableMouse(on)
	handle:RegisterForDrag("LeftButton")
	handle:SetScript("OnDragStart", function() OnDragStart(frame) end)
	handle:SetScript("OnDragStop", function() OnDragStop(frame) end)
	frame:HookScript("OnHide", OnDragStop)
	frame:HookScript("OnShow", Apply)
	frame:HookScript("OnShow", Grip)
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

-- A window back as the game has it: its own size at once, and an open one at the default spot (the panel manager
-- places it properly on its next open). In a fight a protected one waits for the end of it.
local function Home(frame)
	if Locked(frame) then
		Later("home:" .. frame:GetName(), function()
			if not (on and Saved(frame)) then Home(frame) end
		end)
		return
	end
	frame.shyApplying = true
	frame:SetScale(1)
	if frame:IsShown() then
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
	end
	frame.shyApplying = false
end

-- For Settings (Options.lua): every window you moved back where the game opens it, at its own size; and which those are.
function ns.ResetWindows()
	for name in pairs(T.db.frames) do
		T.db.frames[name] = nil
		local frame = _G[name]
		if type(frame) == "table" and frame.SetScale then Home(frame) end
	end
	Shy.Settings.Refresh()
end
function T:ResetWindows() ns.ResetWindows() end   -- (for ShyTweaks' /resetwindows)
function ns.MovedWindows()
	local list = {}
	for name in pairs(T.db.frames) do list[#list + 1] = name end
	table.sort(list)
	return list
end

-- Whether windows move now: the game wears our look (its Windows and bars: ShyUI), the part is awake, and you left the
-- switch on.
local function Wanted() return not T.asleep and T.db.on == true and T.db.moveWindows ~= false end

-- On or off as that says: the handles take the mouse or let it be, and the windows go to their spots or back home.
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
	for frame, handle in pairs(handles) do
		handle:EnableMouse(on)
		if on then
			Apply(frame)
			if frame:IsShown() then Grip(frame) end
		elseif Saved(frame) then
			Home(frame)
		end
	end
end

-- The places ShyTweaks kept, once (moving windows was a tweak of its own before it came here).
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

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ADDON_LOADED")
-- This client sometimes never delivers the mouse-up to a dragged window.
events:RegisterEvent("GLOBAL_MOUSE_UP")
Shy.Entered(events)
events:SetScript("OnEvent", function(_, event)
	if event == "GLOBAL_MOUSE_UP" then
		for frame in pairs(hooked) do
			if frame.shyMoving then OnDragStop(frame) end
		end
	elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
		Adopt()
		ns.Move()
	elseif on then
		HookAll()   -- (a part of the game loaded later: its windows too)
	end
end)
Shy:On("SHY_SETTING", function(addon, key)
	if addon == T and (key == "on" or key == "moveWindows") then ns.Move() end
end)
Shy:On("SHY_SLEPT", function(a) if a == T then ns.Move() end end)
Shy:On("SHY_JOINED", function() ns.Move() end)
