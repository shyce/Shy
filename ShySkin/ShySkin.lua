-- ShySkin: restyles Blizzard's default UI. A module fades Blizzard's art and draws its own through a
-- Shy.Skin kit: regions only, so it is safe on protected buttons and in combat, and fully restorable.
--
-- ns.Module{...}:
--   id, title, desc                -- its switch in the settings: a label and a sentence (/shy skin <id> flips it too)
--   group, words                   -- where its switch stands there ("screen", "window" or "rebuilt"), more words to find it by
--   options = { { key =, label =, desc =, default = } }   -- switches of its own, under its switch while it is on
--   shown()         -- optional: false leaves its switch out (a piece this client doesn't have)
--   shows = { id = "hud.id", label = "The armor stand" }   -- optional: a piece on screen that wears a "when it
--                   -- shows" rule (its Shy.HUD box's id): its rows stand under its name, labelled so.
--                   -- Showable() -> false, why: the rows are dimmed and say why
--   yields()        -- optional: true while another addon of the family does its job; it stands down then
--   Ready(m)        -- optional: false while its Blizzard frames aren't loaded
--   Switch(m, on)   -- optional: on every refresh, before Ready is asked (what doesn't wait for the game's frames)
--   opens()         -- optional: the game's windows that hold all it dresses. While every one is shut it is
--                   -- dressed as one first opens, not at login, and a new theme waits for one to open too. A window
--                   -- the game lays out as it shows is dressed from a hook the game runs before that layout:
--                   -- ns.Open(m) there
--   slotStyle       -- optional: true when its paint reads the slots' finish (SHY_SLOT_STYLE paints it again), or
--                   -- function(m, kit) doing only what the finish changes
--   sized()         -- optional: the game's frames whose size or scale its paint reads. Edit Mode or a loading screen
--                   -- that changed one has it paint again; nothing else does (its hooks follow the game's redraws)
--   Hook(m)         -- once, on first switch-on: post-hooks where Blizzard redraws
--   Paint(m, kit)   -- must be safe to run again at any time
--   Recolor(m, kit) -- optional: what a new theme asks of it while it stays on, in place of a whole paint. Slots,
--                   -- their pieces and the kit's plates and keys follow the theme on their own
--   Clear(m)        -- optional: restore what the kit doesn't track (m.on is already the new state)
--   paintsOver      -- optional: true when its Paint sets again all that Clear undoes; painting over itself skips Clear
--   fills           -- optional: true when its paint lays the bars' fill (Skin.HATCH) as kit art: a fill picked alone
--                   -- (SHY_BAR) dresses it again. Regions given to Skin.Hatch take a new fill by themselves
-- m.opt.<key> reads an option; m.on is true while the module is painting.
--
-- On SHY_THEME a part on paints again over what it wears (kit:Repaint): only what its paint leaves alone goes back. A
-- part out of sight does so as it comes into sight. Painters read colors as they run, never copies.
-- Each part's dressing is timed on a clock of its own ("skin: <id> dressed"): at login, on a new theme, as a window opens.
--
-- Shared helpers:
--   ns.HideDividers(kit, bar)              -- the lines between a bar's buttons
--   ns.Number(kit, fontString)             -- the rounded number font
--   ns.Lit(kit, texture, button, color)    -- pressed / active art as the slot's glow
--   ns.Close(kit, button, inset, glyph, size)   -- a window's close (or maximize, restore) as a keyed square
--   ns.Own(kit, owner, key, build)         -- our own region, made once per frame, hidden with the module
--   ns.Gloss(kit, owner, opts)             -- a highlight across the top of a strip or button
--   ns.AfterCombat(key, fn)                -- run now, or when combat ends
--   ns.Theirs(frame, ...)                  -- whether any of these game frames is on screen as the game's own
--
-- Widgets.lua has painters for Blizzard's stock controls. One module per file; Spellbook (with
-- Talents.lua) is the exception to "regions only": it lays its window out again (Shop.lua's attic; its
-- spells are secure buttons of ours). Merchant, Trainer, Mail, Professions, Social and Guild go further: a
-- window of our own in the game's emptied one.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShySkin\\Media\\"
local UI = Shy.UI

local T = Shy:NewAddon(ADDON, {
	suffix = "Skin",
	category = "interface",
	icon = MEDIA .. "ShySkin",
	smallIcon = MEDIA .. "ShySkinSmall",
	savedVariables = "ShySkinDB",
	-- What a code of your setup carries. `mine` stays yours: the windows you picked or moved, and how you left them.
	share = { settings = "modules moveCorners moveWindows on options", mine = "alone frames guild mapShut themed" },
	-- on: the game's own look is restyled at all; the part is turned on to restyle it, so on as it ships.
	-- (alone: a part restyled on its own while the game as a whole isn't, by its id: the minimap, a window made new.
	-- Setup's Add more offers them.)
	-- (themed: a window made new, by its id: in your theme or the game's own look, its own window or ours. Unset, it
	-- follows the restyle as a whole: ns.Themed.)
	defaults = { on = true, modules = {}, options = {}, sent = {}, alone = {}, themed = {},
		moveWindows = true, moveCorners = true, frames = {},   -- (the game's windows moved and sized: Move.lua)
		mapShut = false },   -- (the square minimap folded up to its strip: Minimap.lua)
	-- sent: whom each character sends letters to (Mail.lua), the account's. picked: the reshaping parts set off once.
	keep = { sent = true, picked = true, madeBack = true, windowsBack = true, framesAdopted = true },
	-- (A character set up before it was a switch had the game restyled.)
	before = { on = true },
})
ns.T = T

-- For other addons, through Shy.addons.Skin: .owns[piece] is true while a module here provides that
-- piece and the other addon should not (SHY_SKIN_OWNS fires on change).
--   trainAll   the trainer window has its own "Train all"; ShyTweaks hides its button
--   gamemenu   the game menu is dressed, with a button of its own; the core's button over the menu stands down
--   flights    the flight master's window offers the guide's flight; ShyQuest doesn't take it the moment the map opens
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

-- Combat lockdown: frames that protected frames are anchored to can't be moved or sized in combat.

local jobs, order = {}, {}   -- key -> job, and the keys in request order
local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function()
	if #order == 0 then return end
	local todo, keys = jobs, order
	jobs, order = {}, {}
	for _, key in ipairs(keys) do todo[key]() end
end)

-- Runs fn now, or when combat ends. One job per key: a newer one replaces the waiting one.
-- Returns true when it ran at once.
function ns.AfterCombat(key, fn)
	if not InCombatLockdown() then
		fn()
		return true
	end
	if not jobs[key] then order[#order + 1] = key end
	jobs[key] = fn
	return false
end

-- Our own regions: made once per frame, hidden when the kit is restored.

local made = setmetatable({}, { __mode = "k" })   -- owner -> key -> region
local worn = setmetatable({}, { __mode = "k" })   -- kit -> regions it is showing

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

-- A paint over itself: what it showed is held, and what this paint didn't show again is hidden at its end.
local heldOwn = setmetatable({}, { __mode = "k" })   -- kit -> regions it showed before this paint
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

-- opts: key (for a second gloss on one frame), over (region to cover; defaults to owner),
-- x, y or inset = { l, t, r, b }, layer, sublevel, alpha.
local glossLayer, glossSub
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
	-- (Laid again only when asked otherwise: a bar's every button comes here at each paint.)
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

-- On with the game restyled and its own switch on; or, the game as it ships, restyled on its own (T.db.alone).
-- Turned off with no reload (T.asleep): none of it. In a look that keeps the game's art (UI.LookGameArt: the game's
-- own) every part that dresses the game's own stands down, so the game is exactly the game; a window made new, picked,
-- stays (it wears the look's frame). Another look restyles the rest again.
function ModuleMixin:IsOn()
	if T.asleep then return false end
	if self.yields and self.yields() then return false end
	-- (Under a look that wears the game's art every part wears that look, each keeping the game's own art where it has
	-- some, as the bars keep their band and gryphons and the menu its band; a part whose whole job is to restyle the
	-- game's art (keepsGameArt) stands down for it.)
	if ns.KeepsGameArt(self) then return false end
	-- (A part of the console (`console`: the damage meter, a wing of it as chat is) is dressed while a console layout
	-- is in use, the game restyled or not, as chat beside it always is; unless you turned it off yourself.)
	-- (A part of the plate's, `plate`: the cast bar, the cooldown rows, is dressed with our cooldown manager alone too.)
	if self.console and (Shy.Console.Active() or (self.plate and Shy.Console.Plated())) then
		if T.db.on == true then return T.db.modules[self.id] ~= false end
		return T.db.alone[self.id] ~= false
	end
	if T.db.on == true then return T.db.modules[self.id] end
	-- (A window made new stands for the game's whether the game is restyled or not, as it did from the first: on
	-- unless you turned it off. The rest, restyled on its own, only when picked.)
	if self.group == "rebuilt" then return T.db.alone[self.id] ~= false end
	return T.db.alone[self.id] == true
end

-- (The console or the plate came or went: its parts dressed or let go, and those keeping the game's art only off it.)
local function Console()
	for _, m in ipairs(ns.modules) do
		local follows = m.console or type(m.keepsGameArt) == "function"
		if follows and m.on ~= (m:IsOn() and true or false) then m:Refresh() end
	end
end
Shy:On("SHY_CONSOLE", Console)
Shy:On("SHY_COCKPIT", Console)

-- Whether it is restyled now, and set so: its own switch while the game is restyled, else on its own.
function ModuleMixin:Restyled() return self:IsOn() and true or false end
function ModuleMixin:SetRestyled(on)
	on = on and true or false
	if T.db.on == true then T.db.modules[self.id] = on else T.db.alone[self.id] = on end
	if ns.Silver then ns.Silver(true) end   -- (the silver lets go of what this part may dress, and looks again after)
	self:Refresh()
	if self.group == "rebuilt" and ns.Framed then ns.Framed() end   -- (the game's window it stands in for, framed or let go)
	if ns.Silver then ns.Silver() end
	Shy.Settings.Refresh()
end

local function Paint(m)
	if m.Clear and not m.paintsOver then m:Clear() end
	m:Paint(m.kit)
	ns.PadDress(m, true)
end
-- (Its own pieces held too: what this paint doesn't show again is hidden at its end.)
local function PaintOver(m)
	BeginOwn(m.kit)
	local ok, err = pcall(Paint, m)
	FinishOwn(m.kit)
	if not ok then error(err, 0) end
end

-- A part out of sight waits for a window to open (Shy.WhenSeen), then paints over itself.
local function Owed(m)
	if m.owed then m:Refresh(true) end
end
-- (A job waits on one frame, so each frame is a job of its own: whichever shows first has the part paint. One job on
-- every frame would wait on the first alone, a page or a popup that may stay shut as the window opens.)
local opened = {}   -- part -> the job it waits with
local function Opened(m)
	local fn = opened[m]
	if not fn then
		fn = function() Owed(m) end
		opened[m] = fn
	end
	return fn
end

-- How many of these windows there are, and false when one is in sight.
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
-- Whether every window a part dresses (its `opens`) is shut and waited on: it paints as one opens. Not while one is
-- opening (ns.Open).
local opening = {}
local function Closed(m)
	if opening[m] then return false end
	local n = AllShut(m.opens())
	if not n or n == 0 then return false end
	return WaitOn(Opened(m), m.opens())
end
-- A part waiting on its windows dresses now: one is about to show, and the game lays it out after this.
function ns.Open(m)
	if not m.owed then return end
	opening[m] = true
	m:Refresh(true)
	opening[m] = nil
end

-- What a paint read of its `sized` frames: their size and scale, kept flat (frame, w, h, scale, ...).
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
			list[n + 1], list[n + 2], list[n + 3], list[n + 4] = frame, w or false, h or false, s or false   -- (secret: false)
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
-- Whether one of them is another size or scale now than when it was painted.
local function Resized(m)
	local list = m.marks
	if not list then return false end
	for i = 1, #list, 4 do
		local w, h, s = Measure(list[i])
		if w and list[i + 1] and (w ~= list[i + 1] or h ~= list[i + 2] or s ~= list[i + 3]) then return true end
	end
	return false
end

-- A dressed window in gamepad mode: the game's focus border round it faded (its glow's textures, the kit's own fade,
-- given back with the rest of the art), and our footer under it in place of the game's (UI.PadGame). A window made new
-- stands ours over the game's and has our footer already. The pointer is the game's and stays.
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

-- Restores Blizzard's art, then paints again if the module is on. over: a part that stays on paints over what it
-- wears instead (kit:Repaint), and only what this paint left alone goes back.
local function Sync(m, over)
	if not started then return end
	-- Whatever a module does before its Blizzard frames are loaded (windows of its own).
	if m.Switch then m.Switch(m, m:IsOn() and true or false) end
	if m.Ready and not m:Ready() then return end
	local on = m:IsOn()
	if not on and not m.on then   -- never on: nothing to restore
		m.owed = nil
		return
	end
	-- (Its windows all shut: dressed as one first opens. The wait is asked before its hooks, so it paints before they
	-- run as the window opens, as they would after a paint at login.)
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
	m.owed = nil   -- (painted now: its wait to come into sight has nothing left to do)
	local was = m.on
	if over and was and on then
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

-- A part's own clock, lapped only when it dressed or let go (a look that changed nothing is no call).
local function Lap(m, from, heap)
	local clock = m.clock
	if not clock then
		clock = Shy.Clock("skin: " .. m.id .. " dressed")
		m.clock = clock
	end
	clock:Lap(debugprofilestop() - from, heap and collectgarbage("count") - heap or nil)
end
local function Heap() return Shy.ClockDetail() and collectgarbage("count") or nil end

-- pcall: one module's error must not stop the others. A part painted whole owes a change of theme nothing (Themed),
-- nor the login (Begin).
local themeDue, loginDue = {}, {}
local SILVER_KEY = {}
local silverOver = false
function ModuleMixin:Refresh(over)
	themeDue[self], loginDue[self] = nil, nil
	local from, heap = debugprofilestop(), Heap()
	local ok, err = pcall(Sync, self, over)
	if not ok then geterrorhandler()(err) elseif err then Lap(self, from, heap) end
end

-- (Whoever switches it, a command too: the settings' rows read again.)
function ModuleMixin:SetOn(on)
	T.db.modules[self.id] = on
	if ns.Silver then ns.Silver(true) end
	self:Refresh()
	if self.group == "rebuilt" and ns.Framed then ns.Framed() end   -- (the game's window it stands in for, framed or let go)
	if ns.Silver then ns.Silver() end
	Shy.Settings.Refresh()
end

function ModuleMixin:SetOption(key, value)
	T.db.options[self.id][key] = value
	self:Refresh()
	Shy.Settings.Refresh()
end

function ns.Module(def)
	local m = Mixin(def, ModuleMixin)
	m.kit = Shy.Skin.NewKit()
	m.on = false
	m.opt = setmetatable({}, { __index = function(_, key) return T.db.options[m.id][key] end })
	-- (The game restyled, every part is on with it, the windows made new and the parts that reshape the game too: each
	-- yours to turn off. The game as it ships, a window made new is yours to pick on its own: T.db.alone.)
	T.defaults.modules[m.id] = true
	local optDefaults = {}
	for _, o in ipairs(m.options or {}) do optDefaults[o.key] = o.default end
	T.defaults.options[m.id] = optDefaults
	table.insert(ns.modules, m)
	byId[m.id] = m
	-- /shy skin <id>: the module on or off.
	T:Command(m.id, nil, function()
		m:SetOn(not m:IsOn())
		T:Print(m.title .. (m:IsOn() and ": restyled." or ": back to default."))
	end)
	return m
end

function ns.Get(id) return byId[id] end

-- For setup's Start page (ShyCore's Features.lua), through Shy.addons.Skin: whether our look can go on a part now
-- (false and why), and whether it is on. It is switched by the part's own setting ("modules.<id>").
function T:CanDress(id)
	local m = byId[id]
	if not m or (m.shown and not m.shown()) then return false, "Not in this game." end
	if ns.KeepsGameArt(m) then return false, "The game's own look keeps the game's art here." end
	return true
end
function T:Dressed(id)
	local m = byId[id]
	return m ~= nil and m:Restyled()
end

-- The game's own windows and bars as a whole: setup's Start page and the Settings room's one choice. 1: as the game
-- ships them; 2: our look on them, your theme's frame, title bar and accents; 3: and the windows we made new in the
-- game's place. Each piece's own pair stands in the table (Options.lua): this reads them, and sets them all at once.
-- (A piece of the console or our cooldown manager isn't this choice's: those have rows of their own on the Start page.)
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
	-- (The game as it ships, a piece or a window's frame picked on its own: our look, in part.)
	for _, m in ipairs(ns.modules) do
		if Ours(m) and m:IsOn() then return 2 end
	end
	for _, on in pairs(T.db.themed) do
		if on then return 2 end
	end
	return 1
end
function T:SetLookChoice(choice)
	-- (The choice it holds already changes nothing: each piece stays as you left it.)
	if choice == T:LookChoice() then return end
	-- (The open setup's plan follows, so its Finish keeps it.)
	local plan = Shy.Setup and Shy.Setup.Current and Shy.Setup.Current()
	if plan and plan.skin then plan.skin.on, plan.skin.chosen = choice >= 2, true end
	Shy.Settings.Batch(function()
		if choice == 1 then
			-- (Every piece the game's, each window's frame too: none picked on its own stays.)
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

-- Whether any of these game frames is on screen as the game's own: shown, and not stood down by its roles
-- (how another addon takes a default frame's place). A part's `shown` asks it: no switch for what you never see.
function ns.Theirs(...)
	for i = 1, select("#", ...) do
		local frame = select(i, ...)
		if frame and frame:IsShown() and frame:IsRolesetFiltered() ~= true then return true end
	end
	return false
end

function T:Apply()
	themeDue[SILVER_KEY] = nil
	if ns.Silver then ns.Silver(true) end   -- (the silver lets go first: the parts may dress what it held)
	for _, m in ipairs(ns.modules) do m:Refresh() end
	if ns.Silver then ns.Silver() end
	if ns.WearAll then ns.WearAll() end
end

-- Check visibility safely when sealed scriptless frames exist during aura restriction.
local function RegionSeen(region, secret)
	if not region then return false end
	if secret then
		local ok, v = pcall(region.IsVisible, region)
		return not ok or issecretvalue(v) or v
	end
	local v = region:IsVisible()
	return issecretvalue(v) or v
end

-- Whether any region a module dresses is visible on screen.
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

-- Defer hidden module regions to Shy.WhenSeen; scriptless frames are handled by WhenSeen without adding scripts.
local asked = {}   -- frame -> true, for the part being asked (wiped after)
local function Ask(region, job)
	local frame = region
	if not frame.HookScript then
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
	return next(asked) ~= nil   -- (a part that dresses nothing yet paints now)
end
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

-- Queue module theme updates through Shy.Turns so look swaps (including native gameArt transitions) never hitch.
-- When gameArt flips, Silver releases first, modules run at RANK.piece, and Silver re-applies at RANK.late.
local gameArt
local TURN = 4   -- ms of the login's dressing a frame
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

-- A bar fill picked alone: the regions the kit tiles take it by themselves (Skin.Hatch). Only a part that lays the
-- fill as its own art (`fills`) paints again.
local function Refilled()
	for _, m in ipairs(ns.modules) do
		if m.fills and m.on then Due(m) end
	end
end

-- A new finish for the slots: they dress themselves, and so do the pieces the kit laid as slot pieces. Only a part
-- whose paint reads the finish paints again, or does just what the finish changes (its slotStyle, a function).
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

-- Into the world (a loading screen, the login's own too) or out of Edit Mode. A part not on yet looks again (the game
-- may have made its frames since; one whose windows are shut keeps waiting), and one whose switch stands otherwise
-- now (a console layout came or went) follows it. A part on paints again only if a frame it measured changed size.
-- Nothing else: its hooks follow what the game draws again, as at the login's own entering of the world.
local SILVERED = { bars = true, minimap = true }   -- the parts whose art Silver.lua greys while they don't dress it
local function Settle()
	if not started then return end
	local silver = false
	for _, m in ipairs(ns.modules) do
		if SILVERED[m.id] and not m.owed and m.on ~= (m:IsOn() and true or false) then silver = true end
	end
	if silver and ns.Silver then ns.Silver(true) end
	for _, m in ipairs(ns.modules) do
		if loginDue[m] then
			-- (Its login turn is coming: Begin.)
		elseif not m.on or not m:IsOn() then
			m:Refresh()
		elseif Resized(m) and not Wait(m) then
			m:Refresh(true)
		end
	end
	if silver and ns.Silver then ns.Silver() end
end

-- Turned off with no reload: every part lets go, the windows made new too, and the game looks as it ships. Turned
-- on, each part is as its switch says.
function T:OnSleep()
	self:Apply()
	if ns.Framed then ns.Framed() end
end
T.OnWake = T.OnSleep

-- The game's own look restyled, or as the game ships it: every part at once. Each part keeps its own switch.
function T:Restyled() return self.db.on == true end
function T:SetRestyled(on)
	on = on and true or false
	if self.db.on == on then return end
	self.db.on = on
	self:Apply()
	Shy.Settings.Refresh()
end

-- Whether the look worn keeps the game's own art (UI.LookGameArt): the parts leave it where it is (the bars' band, the
-- gryphons, the micro menu's band).
function ns.GameArt() return Shy.UI.LookGameArt() end

-- Whether a part stands down for the look worn: it keeps the game's art (its `keepsGameArt`: always, or a function
-- saying whether now) and the look keeps it too.
function ns.KeepsGameArt(m)
	local keeps = m.keepsGameArt
	if type(keeps) == "function" then keeps = keeps() end
	return keeps == true and ns.GameArt()
end

-- A window with one made new (Standard and Enhanced, Options.lua's table): in your theme or not, whichever stands, the
-- game's own window or ours. Standard: the game's window in your theme's frame (Framed.lua). Enhanced: ours, in your
-- theme, or in the game's own look with the theme off. Unset, it follows the restyle as a whole ("Other windows").
--   ns.Themed(id)       in your theme
--   ns.SetThemed(id, on)
--   ns.WindowLook(id)   the look ours wears: nil for your theme's, "native" for the game's own
--   ns.Worn(id, box)    a window of ours made for that one: it wears that look, now and as it changes
function ns.Themed(id)
	if T.asleep then return false end
	local own = T.db.themed[id]
	if own ~= nil then return own == true end
	if T.db.on ~= true then return false end
	return T.db.modules.framed ~= false
end

local worn = {}   -- id -> { box, ... }
function ns.WindowLook(id)
	if ns.Themed(id) then return nil end
	return Shy.Theme.GAME_LOOK
end
local function Rewear(box) Shy.UI.SetLook(box, box.shyLookFixed) end
-- themed: for a change of the theme, when a window's look is its own (never the theme's, which dresses itself), and
-- one out of sight as it comes into sight.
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

-- (The restyle as a whole switched: the windows that follow it wear their look again.)
local function WearAll(themed)
	for id in pairs(worn) do Wear(id, themed) end
end
ns.WearAll = WearAll

-- Shared painters

-- Dividers are pooled and created as the bar lays out.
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

-- The slot's glow in a color, following the finish.
function ns.Lit(kit, texture, button, color)
	kit:Lit(texture, button, color)
end

-- A window's close (or maximize, restore) button as the family's: a keyed square with its glyph drawn in it, the
-- size of its header's controls and their glyph (UI.HEAD: "window" unless told; a console piece's is "piece")
-- whatever the button's own. inset = { l, t, r, b }: where in the button the square stands (its middle the middle
-- of that rect). glyph: the cross unless told; size: the glyph's, the header's unless told.
local NO_INSET = { 0, 0, 0, 0 }
function ns.Close(kit, button, inset, glyph, size, head)
	kit:Hide(button:GetNormalTexture())
	kit:Hide(button:GetPushedTexture())
	kit:Hide(button:GetHighlightTexture())
	kit:Hide(button:GetDisabledTexture())
	local make = UI.HEAD[head or "window"]
	local slot = make.control
	button:SetSize(slot, slot)
	return kit:Key(button, { inset = NO_INSET, size = slot, icon = glyph or UI.CLOSE_GLYPH, iconSize = size or make.glyph, own = true })
end

function T:OnLoad()
	-- (The game's world map is ShyMaps' now: the module that dressed it is gone, and its settings with it.)
	self.db.modules.worldmap, self.db.options.worldmap = nil, nil
	-- (A part that reshapes the game, or a window made new, came on with the rest before it was yours to pick: once,
	-- each goes off, the theme's frames, colors and icons staying.)
	self:Once("picked", function(db)
		for _, m in ipairs(ns.modules) do
			if m.group == "rebuilt" or m.made then
				if type(db.modules) == "table" then db.modules[m.id] = false end
				if type(db.alone) == "table" then db.alone[m.id] = nil end
			end
		end
	end)
	-- (That was undone: with the game restyled they are on with the rest again, as before it. Once, every profile.)
	self:Once("madeBack", function(db)
		for _, m in ipairs(ns.modules) do
			if (m.group == "rebuilt" or m.made) and type(db.modules) == "table" then db.modules[m.id] = true end
		end
	end)
	-- (And a window made new, the game not restyled: a tick there could land on the restyled game's switch instead, so
	-- one ticked never showed. Once, every profile: each window made new on again, restyled or not.)
	self:Once("windowsBack", function(db)
		for _, m in ipairs(ns.modules) do
			if m.group == "rebuilt" then
				if type(db.modules) == "table" then db.modules[m.id] = true end
				if type(db.alone) == "table" then db.alone[m.id] = nil end
			end
		end
	end)
end

-- Every redesign on (Turn on's Everything): each window made new and each part reshaped, the game restyled.
function T:Everything()
	Shy.Settings.Batch(function()
		Shy.Settings.Change("Skin", "on", true)
		-- (Every part: the windows made new and the screen's pieces, the damage meter with them. One that keeps the
		-- game's art stands down in its look all the same: IsOn.)
		-- (Written whole, not through each part's row: a part with no row of its own, the minimap among them, is on too.)
		for _, m in ipairs(ns.modules) do T.db.modules[m.id] = true end
		-- (The open setup's restyle tick follows, so its Finish keeps the restyle.)
		local plan = Shy.Setup and Shy.Setup.Current and Shy.Setup.Current()
		if plan and plan.skin then plan.skin.on, plan.skin.chosen = true, true end
		-- (The minimap restyled and square too, in any look.)
		T.db.options.minimap = T.db.options.minimap or {}
		T.db.options.minimap.square = true
	end)
	self:Apply()
	if ns.Framed then ns.Framed() end
	Shy.Settings.Refresh()
end

-- Dress action bars first during login, then slice remaining modules across frames under the loading screen.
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
	if ns.Silver then ns.Silver(true) end   -- (the silver lets go first: the parts may dress what it held)
	for _, m in ipairs(ns.modules) do loginDue[m] = true end
	login.owed = true
	ServeLogin()
end

function T:OnLogin()
	started = true
	if Shy.Pended("everything.ShySkin") then self:Everything() end   -- (picked before this was in)
	-- (Setup's Start page picked before this was in: the minimap square, our look on the game's windows and bars.)
	if Shy.Pended("square") then
		self.db.options.minimap = self.db.options.minimap or {}
		self.db.options.minimap.square = true
		if self:Restyled() then self.db.modules.minimap = true else self.db.alone.minimap = true end
	end
	local look = Shy.Pended("look")
	if look then C_Timer.After(0, function() self:SetLookChoice(look) end) end
	-- (Set up before the parts were switches: every part on, as it was then. The restyle itself is `before`.)
	if Shy.Carrying and Shy.Carrying() then
		for _, m in ipairs(ns.modules) do
			self.db.modules[m.id] = true
			self.db.alone[m.id] = nil
		end
	end
	Begin()
	gameArt = ns.GameArt()   -- (what the parts were dressed for: a theme that keeps it hands nothing over)
	-- Leaving Edit Mode: a frame may be another size or scale now.
	EventRegistry:RegisterCallback("EditMode.Exit", function() Settle() end, T)
end

-- Kits hold the colors they painted with.
Shy:On("SHY_THEME", Themed)
Shy:On("SHY_BAR", Refilled)
-- Slots follow a finish themselves; a part that dresses by it (where a debuff's color shows) paints again.
Shy:On("SHY_SLOT_STYLE", Finished)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(events)
events:RegisterEvent("ADDON_LOADED")
-- The loading screen comes down: the login's parts still waiting are dressed now.
Shy:On("SHY_LOADING", function(up)
	if not up then ServeLogin(true) end
end)
events:SetScript("OnEvent", Shy.Clocked("skin: a game addon loaded, or the world entered", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" then return Settle() end
	-- Load-on-demand Blizzard addons: a part waiting for its frames looks again; parts already on are left alone.
	for _, m in ipairs(ns.modules) do
		if not m.on and not loginDue[m] then m:Refresh() end
	end
end))
