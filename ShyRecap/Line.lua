-- The on-screen recap line (a Shy.HUD box) and the ledger a click on it opens.
-- The line is a row in the drawer under the head at the top middle (Shy.Top's tray).
-- The ledger never opens unasked. A click opens it, another closes it, Shift-click shares.

local ADDON, ns = ...
local T = ns.T
local HUD = Shy.HUD
local LINE = ns.LINE

local GAP = 5    -- between the line and the ledger
local HOME = { "TOP", "TOP", 0, -4 }   -- until the column places it

local box, line, ledger
local tray             -- the line's tray: in the head's drawer, or alone
local hold             -- the ledger's own box, hung from the line but sized apart from it
local test             -- the sample view shown by "/shy recap test"
local viewing          -- an earlier death shown in the ledger instead of the line's

local function Current()
	if test then return test end
	local up = ns.char.up
	local death = up and T:IsOn() and ns.Latest() or nil
	-- "/shy recap" sets up = "asked" and shows any death. Otherwise the "creatures" filter applies.
	if death and (up == "asked" or ns.Wanted(death)) then return ns.View(death) end
end

local function Opened(open)
	line.open = open
	if line.view then line:Light() end
end

local function Fold()
	viewing = nil
	ledger:Hide()
	Opened(false)
	HUD.Update(hold)
end

-- The ledger hangs from the line's drawer, or from the line when it's alone. It opens above when there's no room
-- below, or when the column grows up (below would cover the head). Its grip scales it about where it hangs.
local function Hang()
	if not ledger:IsShown() then return end
	HUD.Resize(hold, ledger:GetWidth(), ledger:GetHeight())
	local hung = Shy.Top.Hung(box)
	local from = hung and Shy.Top.Drawer() or line
	local below = from:GetBottom()
	local over = (hung and Shy.Top.Up ~= nil and Shy.Top.Up())
		or (below ~= nil and (ledger:GetHeight() + GAP) * hold:GetScale() > below * from:GetEffectiveScale() / UIParent:GetEffectiveScale())
	hold.grip.hung = over and "BOTTOM" or "TOP"
	HUD.Attach(hold, from, over and "BOTTOM" or "TOP", over and "TOP" or "BOTTOM", 0, over and GAP or -GAP)
end

local function Tell(view)
	ledger:Set(view)
	Hang()
end

local function Unfold(view)
	ledger:Show()
	Opened(true)
	HUD.Update(hold)
	Tell(view)
end

local function Lay()
	if not (box and tray) then return end
	local width, left, top = tray:Fit(line:Need(), box:IsShown() and LINE.h or 0)
	line:SetWidth(width)
	line:ClearAllPoints()
	line:SetPoint("TOPLEFT", box, "TOPLEFT", left, -top)
	line:Rule(Shy.Top.Hung(box))
	line:Tick()
	Hang()
end

function ns.Refresh()
	if not box then return end
	local view = Current()
	if view then
		line:Set(view)
	elseif HUD.Sampling(box) then
		line:Set(ns.Death.Sample())   -- a death to lay it out by
	end
	HUD.Update(box)
	Lay()
	if not view then
		Fold()
	elseif ledger:IsShown() then
		Tell(viewing and ns.View(viewing) or view)
	end
end

-- With stay == "alive", hides the line once you're alive, unless a command opened it.
local function Rise()
	if ns.char.up ~= true or T.db.stay ~= "alive" then return end
	local dead = UnitIsDeadOrGhost("player")
	if issecretvalue(dead) or dead then return end
	ns.char.up = false
	ns.Refresh()
end

function ns.Open()
	if not (box and T:IsOn() and ns.Latest()) then return false end
	test = nil
	ns.char.up = "asked"
	ns.Refresh()
	return true
end

function ns.Test()
	if not box then return end
	if not T:IsOn() then
		T:Print("death recap is off.")
		return
	end
	Fold()
	test = ns.Death.Sample()
	ns.Refresh()
	T:Print("showing a sample death. Click the line to see every blow, or the x to close it.")
end

function ns.Parts()
	return box, line, ledger, hold
end

local function CloseLine()
	if test then test = nil else ns.char.up = false end
	Fold()
	ns.Refresh()
end

local function Menu(root)
	-- Not for the sample: it's nobody's death.
	local death = not test and line.view and line.view.death
	if death then
		Shy.UI.TellMenu(root, ns.Killer(death) and "Tell who killed you" or "Tell where you died",
			function() return ns.ShareText(death) end, function() return ns.Where(death) end, { tag = true })
	end
	-- The core adds the Settings entry.
	root:CreateButton("Close", CloseLine):SetIcon(Shy.UI.MenuGlyph("hide"))
end

-- The line as a picture for a drawing of the screen: a made-up death in a tray alone, not taking the mouse.
local function Picture(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:EnableMouse(false)
	local picture = ns.CreateLine(f)
	picture:Set(ns.Death.Sample())
	picture.close:EnableMouse(false)
	return Shy.Top.Make.Still(f, math.max(LINE.w, picture:Need()), { picture })
end

function ns.SetupLine()
	box = HUD.Create({
		id = "shyrecap", title = "Death recap",
		group = "alerts",
		width = LINE.w, height = LINE.h, point = HOME,
		shown = function() return Current() ~= nil end,
		sample = function(on)
			if on then Fold() end
			ns.Refresh()
		end,
		switch = {
			get = function() return T.db.on ~= false end,
			set = function(on) Shy.Settings.Change("Recap", "on", on) end,
			hint = "What killed you, when you die",
		},
		-- A row in the drawer under the head, after breath and fatigue.
		top = { order = 10, sample = Picture, passing = true, wrap = true },
	})
	line = ns.CreateLine(box)
	line:SetPoint("TOPLEFT")
	line.onClose = CloseLine
	tray = Shy.Top.Tray(box, { lay = Lay })

	-- The ledger's own box is carried. Hang places it on the line, and only its size is saved.
	hold = HUD.Create({
		id = "shyrecap.ledger", title = "Death recap",
		width = ns.LEDGER.w, height = 100, point = HOME, window = true,
		shown = function() return ledger ~= nil and ledger:IsShown() and box:IsShown() end,
	})
	hold:SetFrameStrata("DIALOG")
	HUD.SetCarried(hold, true)
	ledger = ns.CreateLedger(hold)
	ledger:SetPoint("TOPLEFT")
	ledger:Hide()
	hold.grip = { over = ledger, hung = "TOP" }
	HUD.Update(hold)
	ledger.onClose = Fold
	ledger.onEarlier = function(death)
		if test then return end   -- a sample's earlier deaths have no records
		viewing = death
		Tell(ns.View(death))
	end
	local function Rehang(which)
		if which == hold then Hang() end
	end
	Shy:On("SHY_HUD_RESIZED", Rehang)
	Shy:On("SHY_HUD_MOVED", Rehang)

	line:EnableMouse(true)
	line:SetScript("OnMouseUp", function(_, button)
		if button ~= "LeftButton" or HUD.WasDragged(box) or not line.view or HUD.IsUnlocked() then return end
		if IsShiftKeyDown() then
			ns.Share(line.view.death)
			return
		end
		if ledger:IsShown() then
			Fold()
			return
		end
		local death = line.view.death
		death.seen = true
		Unfold(line.view)
	end)
	HUD.Manage(box, line, Menu)

	box:HookScript("OnShow", Lay)
	box:HookScript("OnHide", Lay)

	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_ALIVE")
	events:RegisterEvent("PLAYER_UNGHOST")
	events:SetScript("OnEvent", function()
		-- Releasing fires PLAYER_ALIVE as a ghost; check again shortly in case the state updates late.
		Rise()
		C_Timer.After(0.5, Rise)
	end)
	local function RecolorLedger()
		if not ledger then return end
		local w0, h0 = ledger:GetWidth(), ledger:GetHeight()
		ledger:Recolor()
		if ledger:GetWidth() ~= w0 or ledger:GetHeight() ~= h0 then Hang() end
	end
	local function OnTheme()
		if not box then return end
		if Shy.WhenSeen(box, "theme", OnTheme) then return end
		if line.view then line:Light() end
		if ledger:IsShown() then
			RecolorLedger()
		else
			Shy.WhenSeen(ledger, "theme", RecolorLedger)
		end
	end
	Shy:On("SHY_THEME", OnTheme)
	ns.OnApply(function()
		if not T:IsOn() then test = nil end   -- switching off drops the sample too
		Rise()
		ns.Refresh()
	end)
	local clock
	local Ago = Shy.Clocked("recap: how long ago", function()
		line:Tick()
		if ledger:IsShown() then ledger:Tick() end
	end)
	local function Go()
		if not clock then clock = C_Timer.NewTicker(15, Ago) or true end
	end
	box:HookScript("OnShow", Go)
	box:HookScript("OnHide", function()
		if type(clock) == "table" then clock:Cancel() end
		clock = nil
	end)
	if box:IsShown() then Go() end

	Rise()
	ns.Refresh()
end
