-- Shy.Reload (the reload panel and the one-press reload button) and Shy.Queue (the windows that come up
-- by themselves once you're in).
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, B, C = Shy.UI, Shy.Brand, Shy.UI.colors

-- Shy.Reload("Why, in a sentence.")
--
-- This client blocks C_UI.Reload() from addon code, even on a hardware click ("Interface action failed
-- because of an AddOn"). A secure macro button running /reload works, so this shows a small panel with
-- that button. The button is protected, so the panel waits until combat ends.
--
-- Shy.HoldReload(true) ... Shy.HoldReload(false): for a caller that reloads itself with a secure button
-- of its own (the setup window's Finish). Meanwhile Shy.Reload only notes it was asked; the second call
-- returns whether it was.
-- From a button, a timer or an event, call this. ReloadUI() does work from a typed slash command (/rl).
--
-- Every reason asked for is kept until the reload: one reload answers them together. The panel says one alone as it
-- is, and several as one plain line. Shy.Reload(words, patient, key): `key` names what asked, so Shy.Unreload(key)
-- takes the reason back once that is undone (a part turned on, then put back to sleep). Shy.Reload(words, true): one that can wait. A character about to be offered setup (Shy.Setup.Pending) is shown
-- no panel for it: setup's own reload is that reload. While setup is up (Shy.Setup.Holding) none is shown at all:
-- its Finish reloads.
--   Shy.ReloadOwed()   whether a reason waits       Shy.ReloadAsk()   the panel now, if one does (setup put away)
--   Shy.ReloadAway()   the panel put away, its reasons kept
--   Shy.ReloadBack(fn) runs fn: the reasons it asks for put things back (setup closed before Finish). While every
--                      reason waiting is one, the panel says so.
-- Bus SHY_RELOAD when a new reason waits.

local reload = { frame = nil, waiting = nil, reasons = {}, keys = {}, back = {} }

-- The panel: its headline under a line, what waits in a sentence, and its foot: Later, and Reload (a secure macro
-- button: the click runs /reload). W: its width; GAP: under the sentence; BAND: the foot. TITLE, MANY: the headline,
-- and the sentence for several reasons. BACK_TITLE, BACK_MANY: the same while everything waiting puts things back.
local RELOAD = { W = 400, PAD = 16, GAP = 18, BAND = 48, TITLE = "Almost done", MANY = "One quick reload and you're all set.",
	BACK_TITLE = "Nearly back", BACK_MANY = "One quick reload puts your game back how it was." }

local function BuildReload()
	local K = RELOAD
	local f = CreateFrame("Frame", "ShyReloadPrompt", UIParent)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	f:SetFrameStrata("DIALOG")
	f:EnableMouse(true)   -- so clicks don't fall through to the world
	f:Hide()
	UI.Head(f, { size = "window", brand = "" })
	-- Its words and buttons on its body: clear of the look's work round the edge, the prompt that much bigger.
	local body = UI.Body(f)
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

	-- (inside the look's frame and its work round the edge, its top where the lines' room ends: UI.PlaceFoot)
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
	-- In the game's gamepad mode its navigation has the panel while it is up, on Reload first; B is Later.
	f.SmartNavigationCloseHandler = function()
		if not InCombatLockdown() then f:Hide() end
		return true
	end
	f:SetScript("OnShow", function(self) UI.PadShow(self, true, go) end)
	f:SetScript("OnHide", function(self) UI.PadHideSoon(self) end)
	return f
end

-- A button that does something and reloads in the one press, for a change that only a reload shows (the reload
-- panel would be a second press for the same thing). A plain button of ours with the screen's secure key laid
-- over it (Shy.HUD.ReloadKey), so its window stays free to close in a fight. first() runs as it is pressed,
-- before the reload; false from it (it couldn't: it said why) and nothing reloads. Its own reason for a reload is
-- no panel meanwhile. In a fight the key isn't laid: the click is first() alone, and the panel says what waits.
--   Shy.ReloadButton(parent, label, width, first) -> the button (a UI.Button)
function Shy.ReloadButton(parent, label, width, first)
	local b = UI.Button(parent, label, width, first)
	Shy.HUD.ReloadKey(b, function() return true end, first)
	return b
end

-- The panel: one reason as it is, several as one plain line. Nobody reads a list to press one button.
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
end

-- What the panel says, a reason a line (for whoever asks what it holds).
function Shy.ReloadSaid()
	local f = reload.frame
	if not (f and f:IsShown()) then return nil end
	return table.concat(reload.reasons, "\n")
end

function Shy.ReloadOwed() return #reload.reasons > 0 end

-- The panel put away, its reasons kept (setup came up: its Finish reloads).
function Shy.ReloadAway()
	local f = reload.frame
	if f and f:IsShown() and not InCombatLockdown() then f:Hide() end
end

function Shy.ReloadAsk()
	if #reload.reasons == 0 or reload.held then return end
	-- (Setup is up: its Finish reloads. Put away without it, it asks then.)
	local setup = Shy.Setup
	if setup and setup.Holding and setup.Holding() then return end
	if InCombatLockdown() then
		if not reload.waiting then Shy.core:Print("you need to reload to finish. The Reload button shows up after combat.") end
		reload.waiting = true
		return
	end
	ShowReload()
end

-- A reason taken back: what asked for it (`key`) was undone. With none left the panel goes.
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
	if not (f and f:IsShown()) or InCombatLockdown() then return end
	if #reasons == 0 then f:Hide() else ShowReload() end
end

function Shy.Reload(words, patient, key)
	words = words or "A reload is needed to apply this."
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
	Shy.ReloadAsk()
end)

-- Shy.Queue: the windows that come up by themselves once you're in (the send-off, Your addons, What's new), one
-- at a time. Each asks for its turn; the next comes when the one up is closed, never in a fight.
--   Shy.Queue.Ask(key, order, open, isOpen)   lower order first. open(): show it, true when it did (false: it has
--                                             nothing to show, and its turn is over). isOpen(): whether it is up
--   Shy.Queue.Hold(fn)                        nothing comes up while fn() says so (setup about to be offered, or open)
--   Shy.Queue.Up()                            the key of the one up, or nil
-- WAIT: seconds after logging in before the first. STEP: how often it looks, while one waits.
local queue = { list = {}, holds = {}, run = 0, WAIT = 4, STEP = 0.5 }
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

-- (Rests while nothing waits: the one up is looked at again when the next asks.)
Serve = Shy.Clocked("ShyCore queue", function()
	if #queue.list == 0 then return end
	local up = queue.up
	if (up and up.isOpen()) or not queue.from or GetTime() < queue.from or Held() then return Arm() end
	queue.up = nil
	-- (One with nothing to show gives its turn to the next at once.)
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

-- (A new session owes nothing, and nothing waits.)
Shy:On("SHY_ADDON_LOADED", function(a)
	if a == Shy.core then
		wipe(reload.reasons)
		reload.waiting = nil
		wipe(queue.list)
		queue.up, queue.from, queue.armed, queue.at = nil, nil, false, nil
	end
end)
