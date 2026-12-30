-- The crates window, where you fill them anywhere once what they take is in your bags. Each row's Fill (or Open) is
-- a secure button. The shopping list along its foot says what's still to get.
-- A secure window, so it hides in combat and comes back after. Opened by /shy crates or the bags' rail button.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local Shop = Shy.Shop

local Window = {}
ns.Window = Window

-- foot: the shopping list band, sized like the auction house's scan bar (Wares.lua lays both out).
local L = { w = 640, h = 380, pad = 10, foot = 58, row = 44,
	measures = { pad = 12, market = 200, button = 124, buttonHeight = 26 } }
-- The body's minimum size, read by the grip. Draw measures it from what the list and the foot show.
local least = { 0, 0 }
local box, page, list, foot
local open = false

local function Top() return UI.HEAD.window.line + UI.LINE + 6 end

local function Wide(fs)
	local w = fs:GetUnboundedStringWidth()
	return (w and not issecretvalue(w)) and math.ceil(w) or 0
end

local function Draw()
	if not (box and box:IsVisible()) then return end
	local w, h = UI.BodySize(box)
	if issecretvalue(w) or issecretvalue(h) then return end
	list:Draw(math.floor(w) - L.pad * 2, math.floor(h) - Top() - L.foot - L.pad)
	foot:Draw(math.floor(w), list:Upcoming())
	local head = box.head
	local l, _, r = UI.BodyIn(box)
	least[1] = math.max(list:Least() + 2 * L.pad, foot:Least(), (head.x or 0) + Wide(head.title) + 10 + (head.right or 0) - l - r)
	least[2] = Top() + L.row + L.foot + L.pad
	-- Content outgrew the window. It grows to fit and redraws as it flows.
	if (w < least[1] - 0.5 or h < least[2] - 0.5) and not InCombatLockdown() then Shy.HUD.Made(box, L.w, L.h) end
end
local Stale = Shop.Later(Draw)

local function Build()
	box = UI.Window({
		id = "shycrates", portrait = "Interface\\Icons\\INV_Crate_01", name = "ShyCratesWindow", title = "Waylaid Crates", width = L.w, height = L.h,
		point = { "CENTER", "CENTER", 0, 60 },
		shown = function() return open end,
		secure = true,
		onClose = function()
			open = false
			ns.Rail.Refresh()
		end,
		head = { size = "window", title = "Waylaid Crates", icon = T.mark },
		grip = { flow = function() Stale() end, min = least },
	})
	local body = UI.Body(box)
	page = CreateFrame("Frame", nil, body)
	page:SetPoint("TOPLEFT", L.pad, -Top())
	page:SetPoint("BOTTOMRIGHT", -L.pad, L.foot + L.pad)
	list = ns.List.New(page, true)
	local band = CreateFrame("Frame", nil, body)
	UI.PlaceFoot(band, box, 0, L.foot)
	band.rule = Shop.Rule(band)
	band.rule:SetPoint("TOPLEFT")
	band.rule:SetPoint("TOPRIGHT")
	foot = ns.Wares.New(band, L.measures, "fill")
	-- During a cast, redraw only the row's button and Fill next each tenth. Redraw all as it ends.
	ns.Cast.Watch(function()
		if not box:IsVisible() then return end
		if ns.Cast.Now() then
			list:Tick()
			foot:Tick()
		else
			Stale()
		end
	end)
	box:HookScript("OnShow", Stale)
	-- Changes during combat waited, so redraw after.
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:SetScript("OnEvent", Stale)
	Shy:On("SHY_CRATES", Stale)
end

-- The window can't be built in combat, because its secure buttons couldn't be placed. It opens after instead, like
-- a built one that combat hid.
local later
local function OpenLater()
	if not later then
		later = CreateFrame("Frame")
		later:SetScript("OnEvent", function(self)
			self:UnregisterEvent("PLAYER_REGEN_ENABLED")
			if open then Window.Open() end
		end)
	end
	later:RegisterEvent("PLAYER_REGEN_ENABLED")
end

function Window.Open()
	open = true
	if box or not InCombatLockdown() then
		if not box then Build() end
		Shy.HUD.Update(box)
		Draw()
	else
		OpenLater()
	end
	ns.Rail.Refresh()
end

function Window.Close()
	open = false
	if not box then return end
	Shy.HUD.Update(box)
	ns.Rail.Refresh()
end

function Window.Toggle()
	if open then Window.Close() else Window.Open() end
end

function Window.Shown() return box ~= nil and box:IsShown() end
-- True while open, even while hidden for combat.
function Window.Up() return open end
function Window.List() return list end
function Window.Foot() return foot end
