-- A countdown bar under the "your battleground is ready" dialog (PVPReadyDialog). The dialog doesn't show how long you
-- have to answer. The bar turns gold for the last few seconds.

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors

local HIGH = 16          -- the bar's height
local INSET = 10
local GAP = 4
local SOON = 10          -- gold when this many seconds are left
local LOOK = 0.5         -- seconds between checks of the game's time
-- Seconds between redraws. It's timed so the bar moves about a pixel each time, within these limits. MOST is 1 so the
-- text doesn't skip a second.
local STEP = { LEAST = 0.1, MOST = 1 }

local bar, dialog
local span, ends, read = 0, 0, 0   -- the longest time left we've seen, and GetTime() of the end and the last check
local soon   -- whether it's gold now

local function Left()
	local index = dialog.activeIndex   -- which battleground queue it's for
	if not index then return 0 end
	return GetBattlefieldPortExpiration(index) or 0
end

-- Turns seconds into "1:24" or "42".
local function Words(left)
	left = math.max(0, math.ceil(left))
	if left >= 60 then return ("%d:%02d"):format(math.floor(left / 60), left % 60) end
	return tostring(left)
end

local function Tone(gold)
	if soon == gold then return end
	soon = gold
	UI.Tint(bar.fill:GetStatusBarTexture(), gold and C.alert or C.hot)
	UI.Ink(bar.time, gold and C.alert or C.text)
end

-- Checks the game's time. The bar counts down by itself, and only follows the game if they're over a second apart, so it
-- doesn't jump. Returns false if the time is up.
local function Look(now)
	read = now
	local left = Left()
	if left <= 0 then
		bar:Hide()
		return false
	end
	if left > span then span = left end
	if math.abs((ends - now) - left) > 1 then ends = now + left end
	return true
end

local function Run(self)
	local now = GetTime()
	if now - read >= LOOK and not Look(now) then return end
	local left = math.max(0, ends - now)
	self.fill:SetValue(left)
	self.time:SetText(Words(left))
	Tone(left <= SOON)
end

-- Starting or hiding the bar adds 1 to `turn`, which cancels the timer already waiting.
local turn = 0
local Step
local function Next()
	if not bar:IsShown() then return end
	local width = math.max(1, bar.fill:GetWidth())
	local wait = math.max(STEP.LEAST, math.min(STEP.MOST, span / width))
	local mine = turn
	C_Timer.After(wait, function()
		if mine == turn then Step() end
	end)
end
Step = Shy.Clocked("group: the queue's countdown", function()
	Run(bar)
	Next()
end)

local function Start()
	turn = turn + 1
	if Shy.Asleep(ns.T) then
		bar:Hide()
		return
	end
	span, ends, soon = 0, 0, nil
	bar.index = dialog.activeIndex
	if not Look(GetTime()) then return end
	bar.fill:SetMinMaxValues(0, span)
	bar:Show()
	Run(bar)
	Next()
end

local function Build()
	bar = CreateFrame("Frame", nil, UIParent)
	bar:SetFrameStrata("DIALOG")
	bar:SetHeight(HIGH)
	bar:SetPoint("TOPLEFT", dialog, "BOTTOMLEFT", INSET, -GAP)
	bar:SetPoint("TOPRIGHT", dialog, "BOTTOMRIGHT", -INSET, -GAP)
	bar:Hide()
	UI.Skin(bar, Shy.Theme.skin.well, C.border)
	local shade = bar:CreateTexture(nil, "BORDER", nil, 1)
	shade:SetPoint("TOPLEFT", 1, -1)
	shade:SetPoint("TOPRIGHT", -1, -1)
	shade:SetHeight(2)
	shade:SetColorTexture(0, 0, 0, 0.35)
	local fill = CreateFrame("StatusBar", nil, bar)
	fill:SetPoint("TOPLEFT", 2, -2)
	fill:SetPoint("BOTTOMRIGHT", -2, 2)
	Shy.Skin.HatchBar(fill)
	fill:SetMinMaxValues(0, 1)
	bar.fill = fill
	local time = UI.Words(fill, UI.NameFont(UI.TYPE.note))
	time:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
	bar.time = time
	Tone(false)
	dialog:HookScript("OnShow", Start)
	dialog:HookScript("OnHide", function()
		turn = turn + 1
		bar:Hide()
	end)
	-- If you're in two queues, the dialog can switch to the other one without hiding.
	local events = CreateFrame("Frame")
	events:RegisterEvent("UPDATE_BATTLEFIELD_STATUS")
	events:SetScript("OnEvent", function()
		if dialog:IsShown() and (dialog.activeIndex ~= bar.index or not bar:IsShown()) then Start() end
	end)
	if dialog:IsShown() then Start() end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
Shy.Entered(boot)   -- sends the event if the addon was loaded after login
boot:SetScript("OnEvent", function(self)
	self:UnregisterEvent("PLAYER_LOGIN")
	dialog = PVPReadyDialog
	if dialog then Build() end
end)

-- Update runs when the addon is switched on or off. Bar and Words are for tests.
ns.Ready = {
	Update = function()
		if bar and dialog:IsShown() then Start() end
	end,
	Bar = function() return bar end,
	Words = Words,
}
