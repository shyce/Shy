-- Shy.Reload (the panel that asks for a reload), Shy.ReloadButton, and Shy.Queue (windows that open by themselves after
-- login, one at a time).

local _, ns = ...
local P = ns.ui
local UI, B, C = Shy.UI, Shy.Brand, Shy.UI.colors

-- The client blocks C_UI.Reload() from addon code, even on a click ("Interface action failed because of an AddOn"). It only
-- allows ReloadUI() from a typed slash command, or a secure button that runs /reload. So Shy.Reload shows a panel with such a
-- button. The button is protected, so in combat the panel waits until combat ends.
--   Shy.Reload(words, patient, key)   asks for a reload. words: the reason, one sentence. Reasons add up until the reload.
--                          patient: true shows no panel if setup is about to be offered, because setup reloads too.
--                          key: for Shy.Unreload
--   Shy.Unreload(key)      removes the reasons with that key, when the change was undone
--   Shy.ReloadOwed()       whether a reload is needed
--   Shy.ReloadAsk()        shows the panel if a reload is needed. Not while setup is open: finishing setup reloads.
--   Shy.ReloadAway()       hides the panel and keeps the reasons. Does nothing in combat.
--   Shy.ReloadSaid()       the reasons as text, one per line. nil while the panel is hidden.
--   Shy.ReloadBack(fn)     runs fn. Reloads it asks for count as undoing a change, and the panel's text says so if all are.
--   Shy.HoldReload(on) -> asked   true keeps the panel hidden, for code that reloads with a different secure button. Returns
--                          whether anything asked for a reload since the last call.
-- Fires SHY_RELOAD for every new reason.

-- frame: the panel. waiting: show it after combat. reasons: a list of texts. keys: reason -> key. back: reason -> true if it
-- undoes a change. backing: inside Shy.ReloadBack. held, asked: see Shy.HoldReload.
local reload = { frame = nil, waiting = nil, reasons = {}, keys = {}, back = {} }

-- The panel. W: width. GAP: space under the text. BAND: the height of the bottom bar. MANY: the text for several reasons.
-- BACK_TITLE, BACK_MANY: when all reasons undo a change.
local RELOAD = { W = 400, PAD = 16, GAP = 18, BAND = 48, TITLE = "Almost done", MANY = "One quick reload and you're all set.",
	BACK_TITLE = "Nearly back", BACK_MANY = "One quick reload puts your game back how it was." }

local function BuildReload()
	local K = RELOAD
	local f = CreateFrame("Frame", "ShyReloadPrompt", UIParent)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)   -- Raise does nothing without it
	f:EnableMouse(true)   -- so clicks don't fall through to the world
	f:Hide()
	UI.Head(f, { size = "window", brand = "" })
	local body = UI.Body(f)   -- the area inside the look's border art
	local inner = K.W - 2 * K.PAD
	local top = 36
	f.title = UI.Text(body, K.TITLE, UI.TYPE.page, true, C.hot)
	f.title:SetPoint("TOPLEFT", K.PAD, -top)
	f.rule = B.CreateLine(body, 72, 2, 16, true)
	f.rule:SetPoint("TOPLEFT", K.PAD, -(top + 28))
	f.top = top + 40
	f.lead = UI.Text(body, "", UI.TYPE.label, false, C.text)
	f.lead:SetPoint("TOPLEFT", K.PAD, -f.top)
	f.lead:SetWidth(inner)
	f.lead:SetJustifyH("LEFT")
	f.lead:SetWordWrap(true)

	f.band = CreateFrame("Frame", nil, body)
	UI.PlaceFoot(f.band, f, 0, K.BAND)
	local fill = f.band:CreateTexture(nil, "BACKGROUND")
	fill:SetAllPoints()
	UI.Paint(fill, C.bg, 0.55)
	local seam = f.band:CreateTexture(nil, "BORDER")
	seam:SetPoint("TOPLEFT")
	seam:SetPoint("TOPRIGHT")
	seam:SetHeight(1)
	UI.Paint(seam, C.border, UI.RULE.line)
	f.later = UI.Button(f.band, "Later", 86, function()
		if InCombatLockdown() then return end
		f:Hide()
	end)
	f.later:SetPoint("LEFT", K.PAD, 0)
	f.when = UI.Text(f.band, "Takes a few seconds.", UI.TYPE.note, false, C.dim)
	f.when:SetPoint("LEFT", f.later, "RIGHT", 12, 0)
	local go = CreateFrame("Button", nil, f.band, "SecureActionButtonTemplate")
	go:SetSize(120, 24)
	go:SetPoint("RIGHT", -K.PAD, 0)
	go:RegisterForClicks("AnyUp", "AnyDown")
	go:SetAttribute("type", "macro")
	go:SetAttribute("macrotext", SLASH_RELOAD1)
	UI.ButtonFace(go, "Reload", C.fill)
	go:SetScript("OnEnter", function(self) UI.SetBorder(self, C.hot) end)
	go:SetScript("OnLeave", function(self) UI.SetBorder(self, C.border) end)
	f.go = go
	-- The game's gamepad navigation calls this for B.
	f.SmartNavigationCloseHandler = function()
		if not InCombatLockdown() then f:Hide() end
		return true
	end
	f:SetScript("OnShow", function(self) UI.PadShow(self, true, go) end)
	f:SetScript("OnHide", function(self) UI.PadHideSoon(self) end)
	return f
end

-- Shy.ReloadButton(parent, label, width, first) -> a UI.Button that runs first() and then reloads, in one click. If first()
-- returns false, it doesn't reload. If first() calls Shy.Reload, no panel shows. The secure button is a separate one over it
-- (Shy.HUD.ReloadKey), so the window can still be closed in combat. In combat it's not there: a click only runs first(), and
-- the panel shows after combat.
function Shy.ReloadButton(parent, label, width, first)
	local b = UI.Button(parent, label, width, first)
	Shy.HUD.ReloadKey(b, function() return true end, first)
	return b
end

local function ShowReload()
	local K = RELOAD
	local f = reload.frame or BuildReload()
	reload.frame = f
	local n = #reload.reasons
	local back = true
	for _, reason in ipairs(reload.reasons) do
		if not reload.back[reason] then back = false end
	end
	f.title:SetText(back and K.BACK_TITLE or K.TITLE)
	f.lead:SetText(n == 1 and reload.reasons[1] or (back and K.BACK_MANY or K.MANY))
	UI.BodyFit(f, K.W, f.top + f.lead:GetStringHeight() + K.GAP + K.BAND)
	f:Show()
	f:Raise()   -- the window that asked for the reload has the same strata and may cover the buttons
end

function Shy.ReloadSaid()
	local f = reload.frame
	if not (f and f:IsShown()) then return nil end
	return table.concat(reload.reasons, "\n")
end

function Shy.ReloadOwed() return #reload.reasons > 0 end

function Shy.ReloadAway()
	local f = reload.frame
	if f and f:IsShown() and not InCombatLockdown() then f:Hide() end
end

function Shy.ReloadAsk()
	if #reload.reasons == 0 or reload.held then return end
	-- If setup is closed without finishing, it calls this again.
	local setup = Shy.Setup
	if setup and setup.Holding and setup.Holding() then return end
	if InCombatLockdown() then
		if not reload.waiting then Shy.core:Print("you need to reload to finish. The Reload button shows up after combat.") end
		reload.waiting = true
		return
	end
	ShowReload()
end

function Shy.Unreload(key)
	if key == nil then return end
	local reasons = reload.reasons
	for i = #reasons, 1, -1 do
		if reload.keys[reasons[i]] == key then
			reload.keys[reasons[i]] = nil
			table.remove(reasons, i)
		end
	end
	local f = reload.frame
	if not (f and f:IsShown()) then return end
	if InCombatLockdown() then
		reload.waiting = true
		return
	end
	if #reasons == 0 then f:Hide() else ShowReload() end
end

function Shy.Reload(words, patient, key)
	words = words or "Reload to apply this."
	local known = false
	for _, reason in ipairs(reload.reasons) do
		if reason == words then known = true end
	end
	if key ~= nil then reload.keys[words] = key end
	if reload.backing then reload.back[words] = true elseif not known then reload.back[words] = nil end
	if not known then
		reload.reasons[#reload.reasons + 1] = words
		Shy:Fire("SHY_RELOAD")
	end
	if reload.held then
		reload.asked = true
		return
	end
	local setup = Shy.Setup
	if patient and setup and setup.Pending and setup.Pending() then return end
	Shy.ReloadAsk()
end

function Shy.ReloadBack(fn)
	reload.backing = true
	local ok, err = pcall(fn)
	reload.backing = nil
	if not ok then geterrorhandler()(err) end
end

function Shy.HoldReload(on)
	local asked = reload.asked and true or false
	reload.held, reload.asked = on and true or nil, nil
	return asked
end

local reloadWait = CreateFrame("Frame")
reloadWait:RegisterEvent("PLAYER_REGEN_ENABLED")
reloadWait:SetScript("OnEvent", function()
	if not reload.waiting then return end
	reload.waiting = nil
	if #reload.reasons == 0 then Shy.ReloadAway() else Shy.ReloadAsk() end
end)

-- Shy.Queue opens windows by themselves after login, one at a time, such as What's new. The next one opens after the last one
-- is closed, never in combat.
--   Shy.Queue.Ask(key, order, open, isOpen)   adds a window, lowest order first. The same key replaces the old entry.
--                          open() shows it and returns true, or false if there's nothing to show. isOpen(): whether it's open
--   Shy.Queue.Hold(fn)     opens nothing while fn() returns true
--   Shy.Queue.Up()         the key of the open window, or nil
-- WAIT: seconds from login to the first window. STEP: seconds between checks while windows wait.
-- from: when windows may open, nil before login. armed: a timer is running. at: when it should check.
local queue = { list = {}, holds = {}, WAIT = 4, STEP = 0.5 }
Shy.Queue = {}

local Serve
local function QueueTick()
	queue.armed = false
	local left = (queue.at or 0) - GetTime()
	if left > 0.01 then
		queue.armed = true
		C_Timer.After(left, QueueTick)
		return
	end
	Serve()
end
local function Arm(after)
	queue.at = GetTime() + (after or queue.STEP)
	if queue.armed then return end
	queue.armed = true
	C_Timer.After(after or queue.STEP, QueueTick)
end

local function Held()
	if InCombatLockdown() then return true end
	for _, held in ipairs(queue.holds) do
		if held() then return true end
	end
	return false
end

-- No timer runs while the list is empty. Ask starts it again.
Serve = Shy.Clocked("ShyCore queue", function()
	if #queue.list == 0 then return end
	local up = queue.up
	if (up and up.isOpen()) or not queue.from or GetTime() < queue.from or Held() then return Arm() end
	queue.up = nil
	while #queue.list > 0 and not queue.up do
		local entry = table.remove(queue.list, 1)
		local ok, shown = pcall(entry.open)
		if not ok then geterrorhandler()(shown) end
		if ok and shown then queue.up = entry end
	end
	if #queue.list > 0 then Arm() end
end)

function Shy.Queue.Ask(key, order, open, isOpen)
	for i = #queue.list, 1, -1 do
		if queue.list[i].key == key then table.remove(queue.list, i) end
	end
	queue.list[#queue.list + 1] = { key = key, order = order, open = open, isOpen = isOpen }
	table.sort(queue.list, function(a, b) return a.order < b.order end)
	Arm(queue.from and math.max(queue.from - GetTime(), queue.STEP) or queue.STEP)
end

function Shy.Queue.Hold(fn) queue.holds[#queue.holds + 1] = fn end

function Shy.Queue.Up()
	local up = queue.up
	return up and up.isOpen() and up.key or nil
end

Shy:On("SHY_LOGIN", function()
	queue.from = GetTime() + queue.WAIT
	if #queue.list > 0 then Arm(queue.WAIT) end
end)

Shy:On("SHY_ADDON_LOADED", function(a)
	if a == Shy.core then
		wipe(reload.reasons)
		reload.waiting = nil
		wipe(queue.list)
		queue.up, queue.from, queue.armed, queue.at = nil, nil, false, nil
	end
end)
