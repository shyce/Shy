-- Restyles Blizzard's UI. Each part is a module that hides Blizzard's art and draws ours through a Shy.Skin kit.
-- A kit only touches regions, so it's safe in combat and on protected buttons, and it can put everything back.
--
-- ns.Module{...}, optional fields marked with *:
--   id, title, desc      its settings switch (/shy skin <id> flips it too)
--   group                "screen", "window", or "rebuilt" (a window we made ourselves, in place of the game's)
--   words *              extra search words for the settings
--   options *            { { key, label, desc, default }, ... }, shown in the settings while the module is on
--   shown() *            false leaves it out of the settings
--   shows *              { id = <Shy.HUD box id>, label }: adds the "when it shows" settings for that box
--   Showable() *         false and a reason greys those settings out
--   yields() *           true while something else does this module's job
--   keepsGameArt *       true, or a function: off in looks that keep the game's art
--   made *               it reshapes the game's frame instead of just coloring it
--   console, plate *     also on with one of our screen layouts, or our cooldown manager (`plate`), while the
--                        restyle as a whole is off
--   Ready(m) *           false until the Blizzard frames it needs are loaded
--   Switch(m, on) *      runs on every refresh, even before Ready
--   opens() *            the windows it dresses. While they're all closed, painting waits until one opens. If the
--                        game lays the window out as it shows, hook something earlier and call ns.Open(m) there
--   Hook(m) *            runs once, the first time it's on: post-hooks where Blizzard redraws
--   Paint(m, kit)        can run again at any time
--   Clear(m) *           restores what the kit doesn't track. m.on is already the new state
--   paintsOver *         true if Paint redoes everything Clear undoes, so a repaint can skip Clear
--   Recolor(m, kit) *    runs on a theme change instead of Paint. Slots, plates and keys update by themselves
--   Recolors(m) *        false makes a theme change run Paint after all
--   slotStyle *          true repaints on a new slot style, or function(m, kit) to do just that update
--   sized() *            frames whose size Paint reads. It repaints if one changed after Edit Mode or a loading screen
--   fills *              true if Paint uses the bar fill as kit art, so it repaints on a new fill (SHY_BAR)
-- m.opt.<key> reads an option. m.on is true while it's painted.
--
-- Read colors while painting and never keep a copy: a theme change repaints over the old art (kit:Repaint).
--
-- Widgets.lua has the painters for Blizzard's stock controls.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShySkin\\Media\\"
local UI = Shy.UI

local T = Shy:NewAddon(ADDON, {
	suffix = "Skin",
	category = "interface",
	icon = MEDIA .. "ShySkin",
	smallIcon = MEDIA .. "ShySkinSmall",
	savedVariables = "ShySkinDB",
	-- What a shared setup code includes (`settings`) and leaves out (`mine`).
	share = { settings = "modules moveCorners moveWindows on options", mine = "alone frames guild mapShut themed" },
	-- on: the restyle as a whole.
	-- modules: each module's switch while `on` is true. alone: the same while it's false.
	-- themed: whether a window with a rebuilt version wears your theme. Unset, it follows the restyle (ns.Themed).
	defaults = { on = true, modules = {}, options = {}, sent = {}, alone = {}, themed = {},
		moveWindows = true, moveCorners = true, frames = {},   -- Move.lua
		mapShut = false },   -- the square minimap is folded (Minimap.lua)
	-- sent: who each character has mailed (Mail.lua). The rest mark one-time migrations as done.
	keep = { sent = true, picked = true, madeBack = true, windowsBack = true, framesAdopted = true },
	-- For characters set up before `on` existed.
	before = { on = true },
})
ns.T = T

-- For other addons, as Shy.addons.Skin.owns: true while a module here does that job, so they shouldn't.
-- SHY_SKIN_OWNS fires on a change.
--   trainAll   the trainer window's "Train all" button (ShyTweaks has one too)
--   gamemenu   the button on the game menu (ShyCore has one too)
--   flights    the guide's flight at the flight master. ShyQuest won't take it by itself
T.owns = {}

function ns.Claim(piece, on)
	on = on and true or nil
	if T.owns[piece] == on then return end
	T.owns[piece] = on
	Shy:Fire("SHY_SKIN_OWNS", piece, on == true)
end

ns.modules = {}
local byId = {}
local NONE = {}   -- read only
local started = false

-- Combat lockdown: a frame that a protected frame is anchored to can't be moved or resized in combat either.

local jobs, order = {}, {}   -- key -> function, and the keys in the order they came
local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function()
	if #order == 0 then return end
	local todo, keys = jobs, order
	jobs, order = {}, {}
	for _, key in ipairs(keys) do todo[key]() end
end)

-- Runs fn now, or when combat ends. A newer fn replaces a waiting one with the same key.
-- Returns true if it ran now.
function ns.AfterCombat(key, fn)
	if not InCombatLockdown() then
		fn()
		return true
	end
	if not jobs[key] then order[#order + 1] = key end
	jobs[key] = fn
	return false
end

-- Our regions

local made = setmetatable({}, { __mode = "k" })   -- owner -> key -> region
local worn = setmetatable({}, { __mode = "k" })   -- kit -> the regions it shows

-- Shows and returns our region on `owner`, created with build(owner) the first time. It's hidden when the module
-- is turned off, or when a repaint doesn't ask for it.
function ns.Own(kit, owner, key, build)
	local regions = made[owner]
	if not regions then
		regions = {}
		made[owner] = regions
	end
	local region = regions[key]
	if not region then
		region = build(owner)
		regions[key] = region
	end
	local showing = worn[kit]
	if not showing then
		showing = {}
		worn[kit] = showing
	end
	showing[region] = true
	region:Show()
	return region
end

local function HideOwn(kit)
	local showing = worn[kit]
	if not showing then return end
	for region in pairs(showing) do region:Hide() end
	wipe(showing)
end

-- Around a repaint: hides the regions the new paint didn't use.
local heldOwn = setmetatable({}, { __mode = "k" })   -- kit -> the regions it showed before this paint
local function BeginOwn(kit)
	local held = heldOwn[kit]
	if held then
		for region in pairs(worn[kit] or NONE) do held[region] = true end
	else
		heldOwn[kit] = worn[kit] or {}
	end
	worn[kit] = nil
end
local function FinishOwn(kit)
	local held = heldOwn[kit]
	if not held then return end
	heldOwn[kit] = nil
	local showing = worn[kit]
	for region in pairs(held) do
		if not (showing and showing[region]) then region:Hide() end
	end
end

-- A highlight across the top of a strip or button.
-- opts: key (for a second one on the same frame), over (the region to cover, `owner` by default),
-- x, y or inset = { l, t, r, b }, layer, sublevel, alpha.
local glossLayer, glossSub   -- for MakeGloss, which ns.Own calls with the owner only
local function MakeGloss(owner)
	local t = owner:CreateTexture(nil, glossLayer or "ARTWORK", nil, glossSub or 0)
	UI.Mipped(t, UI.GLOSS)
	return t
end
function ns.Gloss(kit, owner, opts)
	opts = opts or NONE
	glossLayer, glossSub = opts.layer, opts.sublevel
	local gloss = ns.Own(kit, owner, opts.key or "gloss", MakeGloss)
	local over = opts.over or owner
	local x, y = opts.x or 0, opts.y or 0
	local inset = opts.inset
	local l, t, r, b = x, y, x, y
	if inset then l, t, r, b = inset[1], inset[2], inset[3], inset[4] end
	-- Every button of every bar comes through here on each paint, so skip what didn't change.
	local at = gloss.shyAt
	if not (at and at[1] == over and at[2] == l and at[3] == t and at[4] == r and at[5] == b) then
		at = at or {}
		at[1], at[2], at[3], at[4], at[5] = over, l, t, r, b
		gloss.shyAt = at
		gloss:ClearAllPoints()
		gloss:SetPoint("TOPLEFT", over, "TOPLEFT", l, -t)
		gloss:SetPoint("BOTTOMRIGHT", over, "BOTTOMRIGHT", -r, b)
	end
	local alpha = opts.alpha or 1
	if gloss.shyAlpha ~= alpha then
		gloss.shyAlpha = alpha
		gloss:SetAlpha(alpha)
	end
	return gloss
end

-- Modules

local ModuleMixin = {}

-- Whether it should be painted. The saved switch isn't the whole answer: T.asleep (the addon is turned off), yields,
-- the look and the screen layout count too.
function ModuleMixin:IsOn()
	if T.asleep then return false end
	if self.yields and self.yields() then return false end
	if ns.KeepsGameArt(self) then return false end
	-- With one of our screen layouts (or our cooldown manager, for `plate`) these are on unless you turned them off.
	if self.console and (Shy.Console.Active() or (self.plate and Shy.Console.Plated())) then
		if T.db.on == true then return T.db.modules[self.id] ~= false end
		return T.db.alone[self.id] ~= false
	end
	if T.db.on == true then return T.db.modules[self.id] end
	-- With the restyle off, rebuilt windows are on unless turned off. The rest are off unless turned on.
	if self.group == "rebuilt" then return T.db.alone[self.id] ~= false end
	return T.db.alone[self.id] == true
end

-- The screen layout or cooldown manager changed, which IsOn depends on.
local function Console()
	for _, m in ipairs(ns.modules) do
		local follows = m.console or type(m.keepsGameArt) == "function"
		if follows and m.on ~= (m:IsOn() and true or false) then m:Refresh() end
	end
end
Shy:On("SHY_CONSOLE", Console)
Shy:On("SHY_COCKPIT", Console)

-- The settings row's get and set.
function ModuleMixin:Restyled() return self:IsOn() and true or false end
function ModuleMixin:SetRestyled(on)
	on = on and true or false
	if T.db.on == true then T.db.modules[self.id] = on else T.db.alone[self.id] = on end
	-- Silver.lua tints some of the same art. It has to let go first, or the module saves its tint as the original.
	if ns.Silver then ns.Silver(true) end
	self:Refresh()
	if self.group == "rebuilt" and ns.Framed then ns.Framed() end   -- the game's window may be back, and need a frame
	if ns.Silver then ns.Silver() end
	Shy.Settings.Refresh()
end

local function Paint(m)
	if m.Clear and not m.paintsOver then m:Clear() end
	m:Paint(m.kit)
	ns.PadDress(m, true)
end
local function PaintOver(m)
	BeginOwn(m.kit)
	local ok, err = pcall(Paint, m)
	FinishOwn(m.kit)
	if not ok then error(err, 0) end
end

-- Painting for a hidden module waits until one of its frames shows (Shy.WhenSeen). m.owed is true meanwhile.
local function Owed(m)
	if m.owed then m:Refresh(true) end
end
-- WhenSeen waits on one frame per key, so the frame itself is the key. All frames of a module share one function.
local opened = {}   -- module -> function
local function Opened(m)
	local fn = opened[m]
	if not fn then
		fn = function() Owed(m) end
		opened[m] = fn
	end
	return fn
end

-- Returns how many of these windows exist, or false if one is visible.
local function AllShut(...)
	local n = 0
	for i = 1, select("#", ...) do
		local frame = select(i, ...)
		if frame then
			local v = frame:IsVisible()
			if issecretvalue(v) or v then return false end
			n = n + 1
		end
	end
	return n
end
local function WaitOn(job, ...)
	for i = 1, select("#", ...) do
		local frame = select(i, ...)
		if frame and not Shy.WhenSeen(frame, frame, job) then return false end
	end
	return true
end
-- True if all the module's windows are closed. It then paints when one opens.
local opening = {}   -- modules inside ns.Open
local function Closed(m)
	if opening[m] then return false end
	local n = AllShut(m.opens())
	if not n or n == 0 then return false end
	return WaitOn(Opened(m), m.opens())
end
-- Paints a waiting module now. Call it from a hook that runs before the game lays out a window that's about to show.
function ns.Open(m)
	if not m.owed then return end
	opening[m] = true
	m:Refresh(true)
	opening[m] = nil
end

-- The size and scale of a module's `sized` frames when it painted, in m.marks as frame, w, h, scale, frame, ...
-- Secret numbers are saved as false.
local function Measure(frame)
	local w, h = frame:GetSize()
	local s = frame:GetEffectiveScale()
	if issecretvalue(w) or issecretvalue(h) or issecretvalue(s) then return end
	return w, h, s
end
local function Note(list, ...)
	local n = 0
	for i = 1, select("#", ...) do
		local frame = select(i, ...)
		if frame then
			local w, h, s = Measure(frame)
			list[n + 1], list[n + 2], list[n + 3], list[n + 4] = frame, w or false, h or false, s or false
			n = n + 4
		end
	end
	for k = #list, n + 1, -1 do list[k] = nil end
end
local function Mark(m)
	if not m.sized then return end
	m.marks = m.marks or {}
	Note(m.marks, m.sized())
end
local function Resized(m)
	local list = m.marks
	if not list then return false end
	for i = 1, #list, 4 do
		local w, h, s = Measure(list[i])
		if w and list[i + 1] and (w ~= list[i + 1] or h ~= list[i + 2] or s ~= list[i + 3]) then return true end
	end
	return false
end

-- Gamepad mode: hides the game's focus glow around the window, and swaps its footer for ours (UI.PadGame).
-- Rebuilt windows already have our footer.
local function Glows(kit, ...)
	for i = 1, select("#", ...) do
		local frame = select(i, ...)
		if frame then
			local key = rawget(frame, "FocusFrameParent")
			local root = key and rawget(frame, key) or frame
			local glow = type(root) == "table" and rawget(root, "FrameGlow") or nil
			for _, t in ipairs(type(glow) == "table" and rawget(glow, "glowTextures") or NONE) do kit:Hide(t) end
		end
	end
end
local function Footed(on, ...)
	for i = 1, select("#", ...) do
		local frame = select(i, ...)
		if frame then Shy.UI.PadGame(frame, on) end
	end
end
local function PadDress(m, on)
	if not m.opens then return end
	if on then Glows(m.kit, m.opens()) end
	if m.group ~= "rebuilt" then Footed(on, m.opens()) end
end
ns.PadDress = PadDress

-- Restores Blizzard's art, then paints if the module is on. With `over`, a module that stays on repaints without
-- restoring first. Returns true if it painted or restored anything.
local function Sync(m, over)
	if not started then return end
	if m.Switch then m.Switch(m, m:IsOn() and true or false) end
	if m.Ready and not m:Ready() then return end
	local on = m:IsOn()
	if not on and not m.on then
		m.owed = nil
		return
	end
	-- Closed() hooks OnShow through WhenSeen. It has to come before m:Hook, so the paint runs ahead of those hooks.
	if on and not m.on and m.opens and Closed(m) then
		m.owed = true
		if not m.hooked then
			m.hooked = true
			if m.Hook then m:Hook() end
		end
		return
	end
	if not m.hooked then
		m.hooked = true
		if m.Hook then m:Hook() end
	end
	m.owed = nil
	local was = m.on
	-- Most painters do nothing in a look that keeps the game's art, so a repaint wouldn't undo what they did for the
	-- look before. Going to or from such a look restores first.
	local art = ns.GameArt()
	local sameArt = m.paintedArt == art
	m.paintedArt = art
	if over and was and on and sameArt then
		m.kit:Repaint(PaintOver, m)
		Mark(m)
		return true
	end
	m.kit:Restore()
	HideOwn(m.kit)
	m.on = on
	if was and m.Clear then m:Clear() end
	if on then
		m:Paint(m.kit)
		Mark(m)
	end
	PadDress(m, on)
	return true
end

-- Times the paint for the task manager.
local function Lap(m, from, heap)
	local clock = m.clock
	if not clock then
		clock = Shy.Clock("skin: " .. m.id .. " dressed")
		m.clock = clock
	end
	clock:Lap(debugprofilestop() - from, heap and collectgarbage("count") - heap or nil)
end
local function Heap() return Shy.ClockDetail() and collectgarbage("count") or nil end

local themeDue, loginDue = {}, {}   -- what still waits for its turn after a theme change (Themed) or login (Begin)
local SILVER_KEY = {}
local silverOver = false   -- the waiting Silver update can repaint instead of restoring first
-- The pcall keeps one module's error from stopping the others.
function ModuleMixin:Refresh(over)
	themeDue[self], loginDue[self] = nil, nil
	local from, heap = debugprofilestop(), Heap()
	local ok, err = pcall(Sync, self, over)
	if not ok then geterrorhandler()(err) elseif err then Lap(self, from, heap) end
end

ModuleMixin.SetOn = ModuleMixin.SetRestyled

function ModuleMixin:SetOption(key, value)
	T.db.options[self.id][key] = value
	self:Refresh()
	Shy.Settings.Refresh()
end

local KEEPS_ART = "Your theme keeps the game's art here."

function ns.Module(def)
	local m = Mixin(def, ModuleMixin)
	m.kit = Shy.Skin.NewKit()
	m.on = false
	m.opt = setmetatable({}, { __index = function(_, key) return T.db.options[m.id][key] end })
	T.defaults.modules[m.id] = true
	local optDefaults = {}
	for _, o in ipairs(m.options or {}) do optDefaults[o.key] = o.default end
	T.defaults.options[m.id] = optDefaults
	table.insert(ns.modules, m)
	byId[m.id] = m
	T:Command(m.id, nil, function()
		local on = not m:Restyled()
		if on and ns.KeepsGameArt(m) then return T:Print(m.title .. ": " .. KEEPS_ART) end
		Shy.Settings.Change("Skin", "modules." .. m.id, on)
		T:Print(m.title .. (m:Restyled() and ": restyled." or ": back to default."))
	end)
	return m
end

function ns.Get(id) return byId[id] end

-- For setup's Start page (ShyCore's Features.lua). Returns whether a module can be turned on now, or false and why.
-- Its setting is "modules.<id>".
function T:CanDress(id)
	local m = byId[id]
	if not m or (m.shown and not m.shown()) then return false, "Not in this game." end
	if ns.KeepsGameArt(m) then return false, KEEPS_ART end
	return true
end
function T:Dressed(id)
	local m = byId[id]
	return m ~= nil and m:Restyled()
end

-- The "Windows and bars" choice, on setup's Start page and in the settings. 1: the game's look. 2: our look.
-- 3: our look, plus our rebuilt windows. It sums up every module's switch, and sets them all at once.
-- Modules with `console` aren't counted: they have separate rows on the Start page.
local function Made()
	local out = {}
	for _, m in ipairs(ns.modules) do
		if m.group == "rebuilt" and (m.shown == nil or m.shown() == true) then out[#out + 1] = m end
	end
	return out
end
local function Ours(m) return m.id ~= "framed" and not m.console and (m.shown == nil or m.shown() == true) end
function T:LookChoice()
	if T.asleep then return 1 end
	for _, m in ipairs(Made()) do
		if m:IsOn() then return 3 end
	end
	if T:Restyled() then return 2 end
	-- One module or window frame turned on by itself counts as our look.
	for _, m in ipairs(ns.modules) do
		if Ours(m) and m:IsOn() then return 2 end
	end
	for _, on in pairs(T.db.themed) do
		if on then return 2 end
	end
	return 1
end
function T:SetLookChoice(choice)
	-- Picking the same choice again must not reset the modules you changed one by one.
	if choice == T:LookChoice() then return end
	-- If setup is open, its Finish button applies the plan, so the plan has to match.
	local plan = Shy.Setup and Shy.Setup.Current and Shy.Setup.Current()
	if plan and plan.skin then plan.skin.on, plan.skin.chosen = choice >= 2, true end
	Shy.Settings.Batch(function()
		if choice == 1 then
			for _, m in ipairs(ns.modules) do
				if Ours(m) then T.db.alone[m.id] = false end
			end
			T.db.themed = {}
		end
		Shy.Settings.Change("Skin", "on", choice >= 2)
		for _, m in ipairs(Made()) do Shy.Settings.Change("Skin", "modules." .. m.id, choice == 3) end
	end)
	if choice == 1 then
		self:Apply()
		if ns.Framed then ns.Framed() end
		Shy.Settings.Refresh()
	end
end

-- Whether any of these game frames is in use. Another addon can replace one by filtering its roleset, which leaves
-- IsShown true.
function ns.Theirs(...)
	for i = 1, select("#", ...) do
		local frame = select(i, ...)
		if frame and frame:IsShown() and frame:IsRolesetFiltered() ~= true then return true end
	end
	return false
end

function T:Apply()
	themeDue[SILVER_KEY] = nil
	if ns.Silver then ns.Silver(true) end
	for _, m in ipairs(ns.modules) do m:Refresh() end
	if ns.Silver then ns.Silver() end
	if ns.WearAll then ns.WearAll() end
end

-- While auras are secret, IsVisible can fail on frames the game made for its aura display. `secret` says to expect
-- that, and a failure counts as visible.
local function RegionSeen(region, secret)
	if not region then return false end
	if secret then
		local ok, v = pcall(region.IsVisible, region)
		return not ok or issecretvalue(v) or v
	end
	local v = region:IsVisible()
	return issecretvalue(v) or v
end

-- Whether anything the kit changed or drew is visible.
local function InSight(kit)
	local secret = Shy.AnyScriptless and Shy.AnyScriptless() and C_Secrets.ShouldAurasBeSecret()
	for region in pairs(kit.seen) do
		if RegionSeen(region, secret) then return true end
	end
	for set in pairs(kit.own) do
		if RegionSeen(set[1], secret) then return true end
	end
	for region in pairs(worn[kit] or NONE) do
		if RegionSeen(region, secret) then return true end
	end
	return false
end

-- Puts off a hidden module's repaint until one of its frames shows. Returns false if one is showing already.
local asked = {}   -- frames asked in this pass
local function Ask(region, job)
	local frame = region
	if not frame.RegisterEvent then   -- a texture or font string: ask its frame, as Shy.WhenSeen does
		if not frame.GetParent then return true end
		local ok, parent = pcall(frame.GetParent, frame)
		if not ok then return Shy.WhenSeen(region, region, job) end
		frame = parent
	end
	if not frame or asked[frame] then return true end
	asked[frame] = true
	return Shy.WhenSeen(frame, frame, job)
end
local function AskAll(m)
	local job = Opened(m)
	for region in pairs(m.kit.seen) do
		if not Ask(region, job) then return false end
	end
	for set in pairs(m.kit.own) do
		if set[1] and not Ask(set[1], job) then return false end
	end
	for region in pairs(worn[m.kit] or NONE) do
		if not Ask(region, job) then return false end
	end
	return next(asked) ~= nil   -- with nothing to wait on, paint now
end
-- Returns true if the module's repaint can wait.
local function Wait(m)
	if not (m.on and m.hooked) or not m:IsOn() then return false end
	if m.opens then
		if not Closed(m) then return false end
		m.owed = true
		return true
	end
	if InSight(m.kit) then return false end
	m.owed = true
	local waits = AskAll(m)
	wipe(asked)
	return waits
end

-- A theme change repaints a few modules per frame, through Shy.Turns. If the new look keeps the game's art and the old
-- one didn't (or the other way round), Silver has to restore first (RANK.first) and paint again last (RANK.late).
local gameArt    -- whether the look the modules were painted for keeps the game's art
local TURN = 4   -- ms per frame for painting at login
local function Recolor(m, fn)
	local from, heap = debugprofilestop(), Heap()
	local ok, err = pcall(fn or m.Recolor, m, m.kit)
	if not ok then geterrorhandler()(err) else Lap(m, from, heap) end
end
local function Dress(m)
	if Wait(m) then return end
	if m.Recolor and m.on and m:IsOn() and not (m.Recolors and not m:Recolors()) then
		Recolor(m)
	else
		m:Refresh(true)
	end
end
local function Served(m)
	if not themeDue[m] then return end
	themeDue[m] = nil
	Dress(m)
end
local function Due(m)
	themeDue[m] = true
	Shy.Turns.Do(Served, m, Shy.Turns.RANK.piece)
end
local SILVER_RELEASE_KEY, WEAR_KEY = {}, {}
local function ReleaseSilver()
	if not themeDue[SILVER_RELEASE_KEY] then return end
	themeDue[SILVER_RELEASE_KEY] = nil
	if ns.Silver then ns.Silver(true) end
end
local function ServeWearAll()
	if not themeDue[WEAR_KEY] then return end
	themeDue[WEAR_KEY] = nil
	if ns.WearAll then ns.WearAll(true) end
end
local function ServeSilver()
	if not themeDue[SILVER_KEY] then return end
	themeDue[SILVER_KEY] = nil
	if ns.Silver then ns.Silver(false, silverOver) end
end
local function Themed()
	local art = ns.GameArt()
	local hands = art ~= gameArt
	gameArt = art
	if hands then
		if ns.Silver then
			themeDue[SILVER_RELEASE_KEY] = true
			Shy.Turns.Do(ReleaseSilver, SILVER_RELEASE_KEY, Shy.Turns.RANK.first)
		end
		silverOver = false
	elseif not themeDue[SILVER_KEY] then
		silverOver = true
	end
	if ns.WearAll then
		themeDue[WEAR_KEY] = true
		Shy.Turns.Do(ServeWearAll, WEAR_KEY, Shy.Turns.RANK.piece)
	end
	for _, m in ipairs(ns.modules) do
		local on = m:IsOn()
		if m.on or on then
			if m.on and on and m.hooked and m.opens and Closed(m) then
				m.owed = true
			else
				Due(m)
			end
		end
	end
	if ns.Silver then
		themeDue[SILVER_KEY] = true
		Shy.Turns.Do(ServeSilver, SILVER_KEY, Shy.Turns.RANK.late)
	end
end

-- A new bar fill. Regions made with Skin.Hatch update by themselves.
local function Refilled()
	for _, m in ipairs(ns.modules) do
		if m.fills and m.on then Due(m) end
	end
end

-- A new slot style. Slots update by themselves.
local function Finished()
	for _, m in ipairs(ns.modules) do
		local style = m.slotStyle
		if style and m.on then
			if type(style) == "function" then
				if m:IsOn() then Recolor(m, style) end
			elseif not Wait(m) then
				m:Refresh(true)
			end
		end
	end
end

-- After a loading screen or Edit Mode. A module that isn't painted tries again, since the game may have made its
-- frames by now. One that is painted only repaints if a frame it measured changed size.
local SILVERED = { bars = true, minimap = true }   -- modules whose art Silver.lua tints while they're off
local function Settle()
	if not started then return end
	local silver = false
	for _, m in ipairs(ns.modules) do
		if SILVERED[m.id] and not m.owed and m.on ~= (m:IsOn() and true or false) then silver = true end
	end
	if silver and ns.Silver then ns.Silver(true) end
	for _, m in ipairs(ns.modules) do
		if loginDue[m] then
			-- ServeLogin will paint it.
		elseif not m.on or not m:IsOn() then
			m:Refresh()
		elseif Resized(m) and not Wait(m) then
			m:Refresh(true)
		end
	end
	if silver and ns.Silver then ns.Silver() end
end

-- The addon was turned off, or back on. IsOn checks T.asleep.
function T:OnSleep()
	self:Apply()
	if ns.Framed then ns.Framed() end
end
T.OnWake = T.OnSleep

-- The restyle as a whole. The modules' switches don't change.
function T:Restyled() return self.db.on == true end
function T:SetRestyled(on)
	on = on and true or false
	if self.db.on == on then return end
	self.db.on = on
	self:Apply()
	Shy.Settings.Refresh()
end

-- Whether the current look keeps the game's art, like the bar background and the gryphons.
function ns.GameArt() return Shy.UI.LookGameArt() end

-- Covers: a look can have art for a Blizzard atlas (UI.GamePiece). The game reads some of its textures back
-- (a scroll bar's thumb checks its atlas on every resize), so we never change them. We set theirs to alpha 0 and draw
-- ours on top, and hooks copy whatever the game does to its texture.
--
-- A texture is only covered if the picture comes out the same (COVER.Fits). A frame's textures are covered together
-- or not at all. If a module's kit changes one of them itself, the whole frame loses its covers until the next paint.
local COVER = {
	by = {},       -- game texture -> { over, kit, look, info, sx, sy, l, r, t, b, alpha, turn, taken }
	ours = {},     -- our textures, so they aren't covered too
	home = {},     -- game texture -> its frame, for frames with covers
	set = {},      -- frame -> its covered textures
	pieces = {},   -- reused list of one frame's textures
	TAKES = { "alpha", "art", "color", "crop", "mask", "blend", "sliced", "follows" },   -- kit changes that affect the picture
	size = {},     -- atlas -> this client's { width, height }, or false
	faces = {},    -- reused set of one button's state textures
	named = {},    -- state texture we changed -> its original atlas
	FACES = { "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture", "GetCheckedTexture",
		"GetDisabledCheckedTexture" },
}
function COVER.Size(atlas)
	local size = COVER.size[atlas]
	if size == nil then
		local game = C_Texture.GetAtlasInfo(atlas)
		size = game and { game.width, game.height } or false
		COVER.size[atlas] = size
	end
	return size
end
-- The texture's atlas, or nil.
function COVER.Name(texture)
	local atlas = texture:GetAtlas()
	if issecretvalue(atlas) or type(atlas) ~= "string" or atlas == "" then return nil end
	return atlas
end
-- Whether the look's art can replace this texture. Ours is stretched, so tiled art only works if its tile is 1 texel
-- long. The size has to match too, unless the texture takes its size from two or more anchors.
function COVER.Fits(texture, atlas, info)
	if info.sliced or ((info.tilesHorizontally or info.tilesVertically) and info.run ~= 1) then return false end
	local points = texture:GetNumPoints()
	if type(points) == "number" and not issecretvalue(points) and points >= 2 then return true end
	return COVER.Same(COVER.Size(atlas), info) or COVER.Sized(texture, info)
end
function COVER.Same(size, info)
	return size ~= false and size[1] == info.width and size[2] == info.height
end
-- Whether the texture is drawn at the art's size, even if its atlas isn't (the ends of a search box).
function COVER.Sized(texture, info)
	local w, h = texture:GetSize()
	if issecretvalue(w) or issecretvalue(h) or type(w) ~= "number" or type(h) ~= "number" then return false end
	return math.abs(w - info.width) < 0.5 and math.abs(h - info.height) < 0.5
end
-- Copies the game's tex coords. sx and sy correct for art of another size, so the same length is cut off.
function COVER.Cut(c)
	local info, l, r, top, bottom = c.info, c.l, c.r, c.t, c.b
	if not info then return c.over:SetTexCoord(l, r, top, bottom) end
	local sx, sy = c.sx, c.sy
	local w, h = info.rightTexCoord - info.leftTexCoord, info.bottomTexCoord - info.topTexCoord
	c.over:SetTexCoord(info.leftTexCoord + math.min(l * sx, 1) * w, info.leftTexCoord + math.min(r * sx, 1) * w,
		info.topTexCoord + math.min(top * sy, 1) * h, info.topTexCoord + math.min(bottom * sy, 1) * h)
end
-- Sets our texture's art to match the atlas the game's texture has now.
function COVER.Wear(c, texture)
	local over = c.over
	local atlas = COVER.Name(texture)
	local info = atlas and Shy.UI.GamePiece(atlas, c.look) or nil
	if info and not COVER.Fits(texture, atlas, info) then info = nil end
	c.info = info
	if info then
		local size = COVER.Size(atlas)
		c.sx, c.sy = size and size[1] / info.width or 1, size and size[2] / info.height or 1
		over:SetTexture(info.file)
		over:SetHorizTile(false)
		over:SetVertTile(false)
		COVER.Cut(c)
	elseif atlas then
		over:SetAtlas(atlas, false, nil, true)   -- the look has no art for this one, so use the game's
		COVER.Cut(c)
	else
		over:SetTexture(nil)
	end
	COVER.Tone(c, texture, atlas)
	if c.turn then over:SetRotation(c.turn) end
end
-- Gives our texture your color if the look is tinted, and the game's gray if not.
function COVER.Tone(c, texture, atlas)
	local UI = Shy.UI
	UI.GameTint(c.over, atlas and UI.GamePieceTint(atlas) or false, c.look or Shy.Theme.Look(), texture:IsDesaturated() == true)
end
-- Returns the texture's cover if it's in use. `putting` is true while the kit restores the game's art.
function COVER.On(texture)
	local c = COVER.by[texture]
	if c and not c.taken and not c.kit.putting and c.kit:Has(texture) then return c end
end
function COVER.Turn(texture, radians)
	local c = COVER.by[texture]
	if not c or type(radians) ~= "number" or issecretvalue(radians) then return end
	c.turn = radians ~= 0 and radians or nil
	if COVER.On(texture) then c.over:SetRotation(radians) end
end
-- Whether the kit changed how a texture looks, not just its position.
function COVER.Drawn(kit, texture)
	if not kit:Has(texture) then return false end
	for _, prop in ipairs(COVER.TAKES) do
		if kit:Has(texture, prop) then return true end
	end
	return false
end
-- Drops a cover. With `back`, the game's texture gets its alpha back.
-- COVER.hiding is true while we change that alpha ourselves, so COVER.Taken ignores it.
function COVER.Free(texture, back)
	local c = COVER.by[texture]
	if not c or c.taken then return end
	c.taken = true
	c.over:Hide()
	if back and type(c.alpha) == "number" and not issecretvalue(c.alpha) and c.kit:AlphaWas(texture) ~= nil then
		COVER.hiding = true
		c.kit:Fade(texture, c.alpha)
		COVER.hiding = nil
	end
end
-- Drops all of a frame's covers. `but` is a texture whose alpha the module is setting itself.
function COVER.FreeAll(frame, but)
	local set = COVER.set[frame]
	if not set then return end
	for i = 1, #set do COVER.Free(set[i], set[i] ~= but) end
end
-- Shy.Skin.Watch calls this when a kit changes a texture on a covered frame. A move is fine: ours is anchored to it.
function COVER.Taken(_, texture, prop)
	if COVER.hiding or prop == "points" then return end
	local frame = COVER.home[texture]
	if frame then COVER.FreeAll(frame, prop == "alpha" and texture or nil) end
end
function COVER.Shown(texture)
	local c = COVER.On(texture)
	if c then c.over:SetShown(texture:IsShown()) end
end
-- SetAtlas resets the tex coords. Saved even while the cover isn't in use, for when it's back.
function COVER.Named(texture)
	local c = COVER.by[texture]
	if not c then return end
	c.l, c.r, c.t, c.b = 0, 1, 0, 1
	if COVER.On(texture) then COVER.Wear(c, texture) end
end
-- Only the four-number form of SetTexCoord. The eight-number one isn't copied.
function COVER.Recut(texture, l, r, top, bottom, more)
	local c = COVER.by[texture]
	if not c or type(bottom) ~= "number" or more ~= nil then return end
	c.l, c.r, c.t, c.b = l, r, top, bottom
	if COVER.On(texture) then COVER.Cut(c) end
end
function COVER.Grey(texture, grey)
	local c = COVER.On(texture)
	if not c then return end
	c.over:SetDesaturated(grey)
	COVER.Tone(c, texture, COVER.Name(texture))
end
function COVER.Make(parent)
	local over = parent:CreateTexture()
	COVER.ours[over] = true
	Shy.Skin.Claim(over)
	return over
end

-- Covers one game texture. Returns false if the look has no art that fits. `look` nil means the current one.
function ns.LookCover(kit, texture, look)
	if type(texture) ~= "table" or not texture.GetAtlas or COVER.ours[texture] or not Shy.UI.GamePiece then return false end
	local atlas = COVER.Name(texture)
	local info = atlas and Shy.UI.GamePiece(atlas, look)
	if not info or not COVER.Fits(texture, atlas, info) then return false end
	local parent = texture:GetParent()
	if type(parent) ~= "table" or not parent.CreateTexture then return false end
	local c = COVER.by[texture]
	if not c then
		c = { l = 0, r = 1, t = 0, b = 1 }
		COVER.by[texture] = c
		local set = COVER.set[parent]
		if not set then
			set = {}
			COVER.set[parent] = set
		end
		set[#set + 1] = texture
		hooksecurefunc(texture, "SetAtlas", COVER.Named)
		hooksecurefunc(texture, "SetTexCoord", COVER.Recut)
		hooksecurefunc(texture, "Show", COVER.Shown)
		hooksecurefunc(texture, "Hide", COVER.Shown)
		hooksecurefunc(texture, "SetShown", COVER.Shown)
		hooksecurefunc(texture, "SetDesaturated", COVER.Grey)
		hooksecurefunc(texture, "SetRotation", COVER.Turn)
	end
	local over = ns.Own(kit, parent, texture, COVER.Make)
	-- Once the kit has hidden the texture, only the kit still knows its original alpha.
	c.alpha = kit:AlphaWas(texture) or texture:GetAlpha()
	c.over, c.kit, c.look, c.taken = over, kit, look, nil
	local turn = texture:GetRotation()
	if type(turn) == "number" and not issecretvalue(turn) then
		c.turn = turn ~= 0 and turn or nil
		over:SetRotation(turn)
	end
	local layer, sub = texture:GetDrawLayer()
	if layer then over:SetDrawLayer(layer, sub) end
	over:ClearAllPoints()
	over:SetAllPoints(texture)
	local blend = texture:GetBlendMode()
	if blend then over:SetBlendMode(blend) end
	over:SetDesaturated(texture:IsDesaturated() == true)
	local r, g, b = texture:GetVertexColor()
	if type(r) == "number" and not issecretvalue(r) then over:SetVertexColor(r, g, b) end
	if type(c.alpha) == "number" and not issecretvalue(c.alpha) then over:SetAlpha(c.alpha) end
	COVER.Wear(c, texture)
	COVER.hiding = true
	kit:Hide(texture)
	COVER.hiding = nil
	over:SetShown(texture:IsShown())
	return true
end

-- Our texture over one of the game's, or nil if it was never covered.
function ns.LookCoverOf(texture)
	local c = COVER.by[texture]
	return c and c.over or nil
end

-- Puts the look's art on a button's state textures (normal, pushed, ...). The engine shows and hides those itself, so
-- a cover can't follow them and we have to change them directly. Only use it on buttons whose textures the game never
-- reads or sets again: a window's close button and its maximize pair.
function ns.LookFaces(kit, button, look)
	if type(button) ~= "table" or not button.GetNormalTexture or not Shy.UI.GamePiece then return end
	local metal = Shy.UI.NativeMetal()
	for _, face in ipairs(COVER.FACES) do
		local get = button[face]
		local texture = get and get(button)
		if type(texture) == "table" then
			-- On a repaint it has our art and no atlas, so remember the original.
			local atlas = COVER.Name(texture) or COVER.named[texture]
			local info = atlas and Shy.UI.GamePiece(atlas, look)
			if info then
				COVER.named[texture] = atlas
				kit:Art(texture, info.file, info)
				if metal then kit:Tint(texture, metal) end
			end
		end
	end
end

-- Side tabs (LargeSideTabButtonTemplate) in a look with art for them (its `sideTabs`, S below). That art has another
-- size than the game's, so it's placed by the look's numbers. It goes straight on the game's textures, since the game
-- sets their atlas once and then only shows and hides them. The game does move, resize and crop the icon on every
-- click, so hooks put it back.
local SIDETAB = {
	-- tab -> { kit, spec, fill, base, x, y, busy }. fill: the icon fills the whole tab. busy: we're moving it ourselves.
	by = setmetatable({}, { __mode = "k" }),
	ART = { { "Background", "rest" }, { "SelectedTexture", "lit" }, { "TabGlow", "lit" }, { "HighlightTexture", "over" } },
}
function SIDETAB.Is(tab, S)
	if SIDETAB.by[tab] then return true end
	if type(rawget(tab, "Icon")) ~= "table" or type(tab.GetFinalIconAnchorOffsets) ~= "function" then return false end
	for _, part in ipairs(SIDETAB.ART) do
		if type(rawget(tab, part[1])) ~= "table" then return false end
	end
	local atlas = COVER.Name(tab.Background)
	return atlas ~= nil and atlas:lower() == S.rest
end
-- Returns the tab's entry while it has the look's art.
function SIDETAB.On(tab)
	local s = SIDETAB.by[tab]
	if s and not s.busy and not s.kit.putting and s.kit:Has(tab.Background, "art") then return s end
end
-- Places the icon. x, y: the game's offset from the tab's center, which changes while the tab is held down.
-- An icon that fills the tab gets the size of the tab's face, with tex coords that crop off the rest.
function SIDETAB.Seat(tab, s, x, y)
	local S, icon = s.spec, tab.Icon
	local I, F = S.ICON, S.FACE
	local cx = S.W / 2 + I.X + x - s.base
	s.x, s.y, s.busy = x, y, true
	icon:ClearAllPoints()
	if s.fill then
		local left, top = F[1] - (cx - I.FILL / 2), F[2] - (S.TALL / 2 - y - I.FILL / 2)
		local per = (1 - 2 * I.TRIM) / I.FILL
		icon:SetTexCoord(I.TRIM + left * per, I.TRIM + (left + F[3]) * per, I.TRIM + top * per, I.TRIM + (top + F[4]) * per)
		icon:SetSize(F[3], F[4])
		icon:SetPoint("CENTER", tab, "LEFT", F[1] + F[3] / 2, S.TALL / 2 - F[2] - F[4] / 2)
	else
		icon:SetPoint("CENTER", tab, "LEFT", cx, y)
	end
	s.busy = nil
end
-- After the game's icon:SetPoint("CENTER", x, y).
function SIDETAB.Moved(icon, _, x, y)
	local tab = icon:GetParent()
	local s = SIDETAB.On(tab)
	if not s or type(x) ~= "number" or type(y) ~= "number" or issecretvalue(x) or issecretvalue(y) then return end
	SIDETAB.Seat(tab, s, x, y)
end
-- After the game's SetSize or SetTexCoord.
function SIDETAB.Cut(icon)
	local tab = icon:GetParent()
	local s = SIDETAB.On(tab)
	if s and s.fill then SIDETAB.Seat(tab, s, s.x, s.y) end
end
function SIDETAB.Lay(kit, tab, look, S)
	local s, icon = SIDETAB.by[tab], tab.Icon
	if not s then
		s = {}
		SIDETAB.by[tab] = s
		hooksecurefunc(icon, "SetPoint", SIDETAB.Moved)
		hooksecurefunc(icon, "SetSize", SIDETAB.Cut)
		hooksecurefunc(icon, "SetTexCoord", SIDETAB.Cut)
	end
	s.kit, s.spec, s.fill = kit, S, rawget(tab, "fillToInterior") == true
	s.base = tab:GetIconAnchorOffsetsForTabArt()
	local x, y = tab:GetFinalIconAnchorOffsets()
	local middle = { "CENTER", tab, "LEFT", S.W / 2, 0 }
	local metal = Shy.UI.NativeMetal()
	for _, part in ipairs(SIDETAB.ART) do
		local info = Shy.UI.GamePiece(S[part[2]], look)
		if info then
			kit:Art(tab[part[1]], info.file, info)
			if metal then kit:Tint(tab[part[1]], metal) end
			kit:Place(tab[part[1]], info.width, info.height, middle)
		end
	end
	local mask = rawget(tab, "Mask")
	if type(mask) == "table" then kit:Place(mask, nil, nil, { "CENTER", tab, "LEFT", S.W / 2 + S.MASK, 0 }) end
	-- Seat moves the icon without the kit. Going through the kit once first saves the original to restore.
	s.busy = true
	kit:Place(icon, nil, nil, middle)
	if s.fill then kit:Crop(icon, 0, 1, 0, 1) end
	s.busy = nil
	SIDETAB.Seat(tab, s, x, y)
end

-- Top and bottom tabs (TabSystemButtonArtTemplate, PanelTabButtonTemplate) in a look whose tabs have another size
-- than the game's (its `gameTabs`, S below). Ours are new textures, and the game's are hidden. When you pick a tab the
-- game shows either its normal or its active pieces, and ours copy that.
local GAMETAB = {
	-- tab -> { kit, mark, words, rest, lit, over, busy }. mark: a texture of ours, visible while the tab has this art.
	-- words: the y of the tab's text. rest, lit: three pieces each. busy: we're moving the text ourselves.
	by = setmetatable({}, { __mode = "k" }),
	ART = { "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive", "LeftHighlight", "MiddleHighlight", "RightHighlight" },
	PLAIN = "uiframe-tab-left",
}
-- Whether a frame is one of these tabs, and no module has painted it itself.
function GAMETAB.Is(kit, tab)
	for _, key in ipairs(GAMETAB.ART) do
		if type(rawget(tab, key)) ~= "table" then return false end
	end
	if GAMETAB.by[tab] then return true end
	-- Hidden under one of our covers doesn't count as painted.
	local atlas, c = COVER.Name(tab.Left), COVER.by[tab.Left]
	return atlas ~= nil and atlas:lower() == GAMETAB.PLAIN and (c ~= nil and not c.taken or not COVER.Drawn(kit, tab.Left))
end
function GAMETAB.On(tab)
	local s = GAMETAB.by[tab]
	if s and not s.busy and s.mark:IsShown() and not s.kit.putting then return s end
end
function GAMETAB.Sync(tab)
	local s = GAMETAB.On(tab)
	if not s then return end
	local rest, lit = tab.Left:IsShown(), tab.LeftActive:IsShown()
	for i = 1, 3 do
		s.rest[i]:SetShown(rest)
		s.lit[i]:SetShown(lit)
	end
	s.over:SetShown(rest)
end
function GAMETAB.Picked(piece) GAMETAB.Sync(piece:GetParent()) end
-- The game moves the text each time you pick a tab.
function GAMETAB.Worded(text)
	local tab = text:GetParent()
	local s = GAMETAB.On(tab)
	if not s or not s.words then return end
	s.busy = true
	text:ClearAllPoints()
	text:SetPoint("CENTER", tab, "BOTTOM", 0, s.words)
	s.busy = nil
end
function GAMETAB.Region(layer)
	return function(tab)
		local t = tab:CreateTexture(nil, layer)
		COVER.ours[t] = true
		Shy.Skin.Claim(t)
		return t
	end
end
GAMETAB.Under, GAMETAB.Over = GAMETAB.Region("BACKGROUND"), GAMETAB.Region("HIGHLIGHT")
-- Draws one state, `key` "rest" or "lit": two ends of fixed size and a stretched middle.
-- put(parts, spec) sets their art and returns the widths of the ends.
function GAMETAB.State(kit, tab, key, spec, T, put)
	local s = GAMETAB.by[tab]
	local parts = s[key] or {}
	s[key] = parts
	for i = 1, 3 do parts[i] = ns.Own(kit, tab, "gameTab" .. key .. i, GAMETAB.Under) end
	local l, r = put(parts, spec)
	local left, right, down = T.EDGE .. "LEFT", T.EDGE .. "RIGHT", -spec.DROP
	for i = 1, 3 do parts[i]:ClearAllPoints() end
	parts[1]:SetPoint(left, tab, left, -T.OUT, down)
	parts[1]:SetSize(l, spec.tall)
	parts[3]:SetPoint(right, tab, right, T.OUT, down)
	parts[3]:SetSize(r, spec.tall)
	parts[2]:SetPoint("TOPLEFT", parts[1], "TOPRIGHT")
	parts[2]:SetPoint("BOTTOMRIGHT", parts[3], "BOTTOMLEFT")
end
function GAMETAB.Lay(kit, tab, S)
	local s, text = GAMETAB.by[tab], rawget(tab, "Text")
	if not s then
		s = {}
		GAMETAB.by[tab] = s
		for _, key in ipairs({ "Left", "LeftActive" }) do
			for _, method in ipairs({ "Show", "Hide", "SetShown" }) do hooksecurefunc(tab[key], method, GAMETAB.Picked) end
		end
		if type(text) == "table" then hooksecurefunc(text, "SetPoint", GAMETAB.Worded) end
	end
	-- The two templates name this field differently.
	local T = (rawget(tab, "isTabOnTop") == true or rawget(tab, "isTopTab") == true) and S.top or S.foot
	s.kit, s.words, s.busy = kit, T.WORDS, true
	s.mark = ns.Own(kit, tab, "gameTab", GAMETAB.Under)
	GAMETAB.State(kit, tab, "rest", T.rest, T, S.Put)
	GAMETAB.State(kit, tab, "lit", T.lit, T, S.Put)
	s.over = ns.Own(kit, tab, "gameTabOver", GAMETAB.Over)
	S.PutOver(s.over)
	s.over:SetBlendMode("ADD")
	s.over:ClearAllPoints()
	s.over:SetPoint("TOPLEFT", tab, "TOPLEFT", T.OVER[1], -T.OVER[2])
	s.over:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -T.OVER[3], T.OVER[4])
	for _, key in ipairs(GAMETAB.ART) do kit:Hide(tab[key]) end
	if T.WORDS and type(text) == "table" then kit:Place(text, nil, nil, { "CENTER", tab, "BOTTOM", 0, T.WORDS }) end
	s.busy = nil
	GAMETAB.Sync(tab)
end

-- Collects a frame's textures in `pieces`. Returns how many, and whether to cover them: at least one has art in the
-- look, all that do fit, and no module has painted any of them.
local function Weigh(kit, look, faces, pieces, ...)
	local n, whole, any = 0, true, false
	for i = 1, select("#", ...) do
		local region = select(i, ...)
		if not faces[region] and not COVER.ours[region] and region:IsObjectType("Texture") then
			n = n + 1
			pieces[n] = region
			local c = COVER.by[region]
			if (not c or c.taken) and COVER.Drawn(kit, region) then
				whole = false
			else
				local atlas = COVER.Name(region)
				local info = atlas and Shy.UI.GamePiece(atlas, look)
				if info then
					if COVER.Fits(region, atlas, info) then any = true else whole = false end
				end
			end
		end
	end
	return n, whole and any
end
local function CoverRegions(kit, look, frame, faces)
	local pieces = COVER.pieces
	local n, whole = Weigh(kit, look, faces, pieces, frame:GetRegions())
	if whole then
		for i = 1, n do
			local piece = pieces[i]
			if COVER.home[piece] == nil then
				COVER.home[piece] = frame
				if Shy.Skin.Watch then Shy.Skin.Watch(piece, COVER.Taken) end
			end
			ns.LookCover(kit, piece, look)
		end
	else
		COVER.FreeAll(frame)
	end
	wipe(pieces)
end
local function CoverChildren(kit, look, depth, rows, ...)
	for i = 1, select("#", ...) do
		local child = select(i, ...)
		if child ~= rows then ns.LookDress(kit, child, depth, look) end
	end
end
-- The game makes a list's rows as you scroll, so each is covered as it's filled. `mark` is a texture of ours that's
-- only visible while the list is painted, which tells COVER.Row to go on.
COVER.boxes = setmetatable({}, { __mode = "k" })   -- scroll box -> { kit, look, mark }
COVER.ROW_DEEP = 2   -- levels of children inside a row
function COVER.Row(s, row)
	if s.mark:IsShown() and not s.kit.putting then ns.LookDress(s.kit, row, COVER.ROW_DEEP, s.look) end
end
function COVER.RowNow(row) COVER.Row(COVER.rowsOf, row) end
function COVER.Rows(kit, box, look)
	if type(box.ForEachFrame) ~= "function" or type(box.RegisterCallback) ~= "function" or not ScrollBoxListMixin then return end
	local s = COVER.boxes[box]
	if not s then
		s = {}
		COVER.boxes[box] = s
		box:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, COVER.Row, s)
	end
	s.kit, s.look, s.mark = kit, look, ns.Own(kit, box, "lookRows", COVER.Make)
	if box:HasView() then
		local was = COVER.rowsOf
		COVER.rowsOf = s
		box:ForEachFrame(COVER.RowNow)
		COVER.rowsOf = was
	end
end
-- Puts the look's art on a game frame and its children, `depth` levels down. Does nothing in a look without
-- game art. Button state textures are skipped, except on check boxes the look has art for.
function ns.LookDress(kit, frame, depth, look)
	local UI = Shy.UI
	if type(frame) ~= "table" or not frame.GetRegions or not (UI.GameFrameOf and UI.GameFrameOf(look).own) then return end
	if frame.IsForbidden and frame:IsForbidden() then return end
	local faces = COVER.faces
	wipe(faces)
	if frame:IsObjectType("Button") then
		for _, face in ipairs(COVER.FACES) do
			local get = frame[face]
			local texture = get and get(frame)
			if texture then faces[texture] = true end
		end
		-- Safe on a check box: the game sets its textures once and never reads them.
		local check = UI.LookCheck and UI.LookCheck(look)
		local normal = check and frame:IsObjectType("CheckButton") and frame:GetNormalTexture() or nil
		local atlas = normal and (COVER.Name(normal) or COVER.named[normal]) or nil
		if atlas and atlas:lower() == check.PIECES.box then ns.LookFaces(kit, frame, look) end
	end
	local side, tabs = UI.LookSays("sideTabs", look), UI.LookSays("gameTabs", look)
	if side and SIDETAB.Is(frame, side) then
		SIDETAB.Lay(kit, frame, look, side)
	elseif tabs and GAMETAB.Is(kit, frame) then
		GAMETAB.Lay(kit, frame, tabs)
	else
		CoverRegions(kit, look, frame, faces)
	end
	if (depth or 0) > 0 and frame.GetChildren then
		local rows = rawget(frame, "ScrollTarget")
		CoverChildren(kit, look, depth - 1, rows, frame:GetChildren())
		if type(rows) == "table" then COVER.Rows(kit, frame, look) end
	end
end

-- Whether the look has art for side tabs. ns.Window draws them then, so a module shouldn't.
function ns.LookSideTabs(look)
	return Shy.UI.LookSays("sideTabs", look) ~= nil
end

-- Whether a module is off because the current look keeps the game's art.
function ns.KeepsGameArt(m)
	local keeps = m.keepsGameArt
	if type(keeps) == "function" then keeps = keeps() end
	return keeps == true and ns.GameArt()
end

-- Each window we rebuilt has a second switch: whether it wears your theme or the game's look. It counts for the
-- game's window too, which gets a theme frame while our version is off (Framed.lua).
--   ns.Themed(id), ns.SetThemed(id, on)
--   ns.WindowLook(id)   the look for our window: nil for the theme's, or the game's
--   ns.Worn(id, box)    registers our window, so it gets that look now and whenever it changes
function ns.Themed(id)
	if T.asleep then return false end
	local own = T.db.themed[id]
	if own ~= nil then return own == true end
	if T.db.on ~= true then return false end
	return T.db.modules.framed ~= false
end

local worn = {}   -- id -> { box, ... }. Not the `worn` at the top of the file.
function ns.WindowLook(id)
	if ns.Themed(id) then return nil end
	return Shy.Theme.GAME_LOOK
end
local function Rewear(box) Shy.UI.SetLook(box, box.shyLookFixed) end
-- `themed` is true on a theme change. Windows in the theme's look update by themselves then, and hidden ones wait.
local function Wear(id, themed)
	local look = ns.WindowLook(id)
	if themed and look == nil then return end
	for _, box in ipairs(worn[id] or NONE) do
		if not (themed and Shy.WhenSeen(box, box, Rewear)) then Shy.UI.SetLook(box, look) end
	end
end
function ns.Worn(id, box)
	if not box then return end
	worn[id] = worn[id] or {}
	for _, had in ipairs(worn[id]) do
		if had == box then return Wear(id) end
	end
	table.insert(worn[id], box)
	Wear(id)
end

function ns.SetThemed(id, on)
	T.db.themed[id] = on and true or false
	Wear(id)
	local m = ns.Get(id)
	if m then m:Refresh() end
	if ns.Framed then ns.Framed() end
	Shy.Settings.Refresh()
end

local function WearAll(themed)
	for id in pairs(worn) do Wear(id, themed) end
end
ns.WearAll = WearAll

-- Shared painters

-- The lines between a bar's buttons. The bar makes new ones when its layout changes, so call this again then.
local DIVIDER_POOLS = { "HorizontalDividersPool", "VerticalDividersPool" }
function ns.HideDividers(kit, bar)
	for _, key in ipairs(DIVIDER_POOLS) do
		local pool = bar[key]
		if pool then
			for divider in pool:EnumerateActive() do kit:Hide(divider) end
		end
	end
end

function ns.Number(kit, fontString)
	kit:Font(fontString, Shy.FONT_ROUNDED, nil, "OUTLINE")
end

-- Turns a pressed or active texture into the slot's glow.
function ns.Lit(kit, texture, button, color)
	kit:Lit(texture, button, color)
end

-- Resizes a button through the kit, so its size is restored. kit:Place sets anchors too, so it gets the same ones again.
local function Resize(kit, button, size)
	local anchors = {}
	for i = 1, button:GetNumPoints() do
		local point, to, relPoint, x, y = button:GetPoint(i)
		-- An anchor that was set without a relative point returns x and y in its place.
		if type(relPoint) == "number" then relPoint, x, y = point, relPoint, x end
		anchors[i] = { point, to, relPoint, x, y }
	end
	kit:Place(button, size, size, unpack(anchors))
end

-- Restyles a window's close, maximize or restore button. kit:HeadRail resizes it when it puts it on a header.
-- glyph: a cross by default. head: the UI.HEAD entry to match, "window" by default.
-- alone: it isn't on a header, so it's resized here.
local NO_INSET = { 0, 0, 0, 0 }
function ns.Close(kit, button, glyph, head, alone)
	kit:Hide(button:GetNormalTexture())
	kit:Hide(button:GetPushedTexture())
	kit:Hide(button:GetHighlightTexture())
	kit:Hide(button:GetDisabledTexture())
	local make = UI.HEAD[head or "window"]
	local slot = make.control
	if alone then Resize(kit, button, slot) end
	return kit:Key(button, { inset = NO_INSET, size = slot, icon = glyph or UI.CLOSE_GLYPH, iconSize = make.glyph, own = true })
end

function T:OnLoad()
	-- ShyMaps replaced this module.
	self.db.modules.worldmap, self.db.options.worldmap = nil, nil
	-- One-time migrations, run for every profile. The first turned off all `rebuilt` and `made` modules. The second
	-- took that back. The third turns rebuilt windows on whether or not the restyle is.
	self:Once("picked", function(db)
		for _, m in ipairs(ns.modules) do
			if m.group == "rebuilt" or m.made then
				if type(db.modules) == "table" then db.modules[m.id] = false end
				if type(db.alone) == "table" then db.alone[m.id] = nil end
			end
		end
	end)
	self:Once("madeBack", function(db)
		for _, m in ipairs(ns.modules) do
			if (m.group == "rebuilt" or m.made) and type(db.modules) == "table" then db.modules[m.id] = true end
		end
	end)
	self:Once("windowsBack", function(db)
		for _, m in ipairs(ns.modules) do
			if m.group == "rebuilt" then
				if type(db.modules) == "table" then db.modules[m.id] = true end
				if type(db.alone) == "table" then db.alone[m.id] = nil end
			end
		end
	end)
end

-- Turns every module on, for setup's Everything.
function T:Everything()
	Shy.Settings.Batch(function()
		Shy.Settings.Change("Skin", "on", true)
		-- Written directly, since a row won't change while the current look keeps the module off.
		for _, m in ipairs(ns.modules) do T.db.modules[m.id] = true end
		T.db.themed = {}   -- unset: every window gets your theme's frame (ns.Themed)
		-- The open setup's Finish applies its plan, so the plan has to match.
		local plan = Shy.Setup and Shy.Setup.Current and Shy.Setup.Current()
		if plan and plan.skin then plan.skin.on, plan.skin.chosen = true, true end
		T.db.options.minimap = T.db.options.minimap or {}
		T.db.options.minimap.square = true
	end)
	self:Apply()
	if ns.Framed then ns.Framed() end
	Shy.Settings.Refresh()
end

-- Painting at login: the action bars at once, the rest a few per frame behind the loading screen.
-- `all` paints whatever is left right away.
local FIRST = { bars = true }
local login = { later = false, owed = false }
local function ServeLogin(all)
	local from = debugprofilestop()
	for _, m in ipairs(ns.modules) do
		if loginDue[m] and FIRST[m.id] then m:Refresh() end
	end
	for _, m in ipairs(ns.modules) do
		if loginDue[m] then
			if not all and debugprofilestop() - from >= TURN then
				if not login.later then
					login.later = true
					C_Timer.After(0, login.Later)
				end
				return
			end
			m:Refresh()
		end
	end
	if login.owed then
		login.owed = false
		if ns.Silver then ns.Silver() end
		if ns.WearAll then ns.WearAll() end
	end
end
login.Later = Shy.Clocked("skin: the login served", function()
	login.later = false
	ServeLogin()
end)
local function Begin()
	if ns.Silver then ns.Silver(true) end
	for _, m in ipairs(ns.modules) do loginDue[m] = true end
	login.owed = true
	ServeLogin()
end

function T:OnLogin()
	started = true
	-- Choices made in setup before this addon was loaded.
	if Shy.Pended("everything.ShySkin") then self:Everything() end
	if Shy.Pended("square") then
		self.db.options.minimap = self.db.options.minimap or {}
		self.db.options.minimap.square = true
		if self:Restyled() then self.db.modules.minimap = true else self.db.alone.minimap = true end
	end
	local look = Shy.Pended("look")
	if look then C_Timer.After(0, function() self:SetLookChoice(look) end) end
	-- A character set up before modules had switches gets them all, like it had then.
	if Shy.Carrying and Shy.Carrying() then
		for _, m in ipairs(ns.modules) do
			self.db.modules[m.id] = true
			self.db.alone[m.id] = nil
		end
	end
	Begin()
	gameArt = ns.GameArt()
	EventRegistry:RegisterCallback("EditMode.Exit", function() Settle() end, T)
end

Shy:On("SHY_THEME", Themed)
Shy:On("SHY_BAR", Refilled)
Shy:On("SHY_SLOT_STYLE", Finished)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(events)
events:RegisterEvent("ADDON_LOADED")
-- The loading screen is gone, so paint whatever login still has waiting.
Shy:On("SHY_LOADING", function(up)
	if not up then ServeLogin(true) end
end)
events:SetScript("OnEvent", Shy.Clocked("skin: a game addon loaded, or the world entered", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" then return Settle() end
	-- A Blizzard addon loaded: its frames may be what a module was waiting for.
	for _, m in ipairs(ns.modules) do
		if not m.on and not loginDue[m] then m:Refresh() end
	end
end))
