-- ShySkin: restyles Blizzard's default UI. A module fades Blizzard's art and draws its own through a
-- Shy.Skin kit: regions only, so it is safe on protected buttons and in combat, and fully restorable.
--
-- ns.Module{...}:
--   id, title, desc                -- its switch in the settings: a label and a sentence (/shy skin <id> flips it too)
--   group, words                   -- where its switch stands there ("screen", "window" or "rebuilt"), more words to find it by
--   options = { { key =, label =, desc =, default = } }   -- switches of its own, under its switch while it is on
--   shown()         -- optional: false leaves its switch out (a piece this client doesn't have)
--   Ready(m)        -- optional: false while its Blizzard frames aren't loaded
--   Switch(m, on)   -- optional: on every refresh, before Ready is asked (what doesn't wait for the game's frames)
--   Hook(m)         -- once, on first switch-on: post-hooks where Blizzard redraws
--   Paint(m, kit)   -- must be safe to run again at any time
--   Clear(m)        -- optional: restore what the kit doesn't track (m.on is already the new state)
-- m.opt.<key> reads an option; m.on is true while the module is painting.
--
-- Kits are restored and repainted on SHY_THEME, so painters read colors as they run, never copies.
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
	-- on: the game's own look is restyled at all; the part is turned on to restyle it, so on as it ships.
	-- (alone: a part restyled on its own while the game as a whole isn't, by its id: the minimap, a window made new.
	-- Setup's Add more offers them.)
	-- (themed: a window made new, by its id: in your theme or the game's own look, its own window or ours. Unset, it
	-- follows the restyle as a whole: ns.Themed.)
	defaults = { on = true, modules = {}, options = {}, sent = {}, alone = {}, themed = {},
		moveWindows = true, moveCorners = true, frames = {} },   -- (the game's windows moved and sized: Move.lua)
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
--   barText    the action bars show or hide each button's key and macro name by their own switches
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

-- opts: key (for a second gloss on one frame), over (region to cover; defaults to owner),
-- x, y or inset = { l, t, r, b }, layer, sublevel, alpha.
function ns.Gloss(kit, owner, opts)
	opts = opts or {}
	local gloss = ns.Own(kit, owner, opts.key or "gloss", function()
		local t = owner:CreateTexture(nil, opts.layer or "ARTWORK", nil, opts.sublevel or 0)
		t:SetTexture(UI.GLOSS)
		return t
	end)
	local over = opts.over or owner
	local x, y = opts.x or 0, opts.y or 0
	local inset = opts.inset or { x, y, x, y }
	gloss:ClearAllPoints()
	gloss:SetPoint("TOPLEFT", over, "TOPLEFT", inset[1], -inset[2])
	gloss:SetPoint("BOTTOMRIGHT", over, "BOTTOMRIGHT", -inset[3], inset[4])
	gloss:SetAlpha(opts.alpha or 1)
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
	-- (Under a look that wears the game's art every part wears that look, each keeping the game's own art where it has
	-- some, as the bars keep their band and gryphons and the menu its band; a part whose whole job is to restyle the
	-- game's art (keepsGameArt) stands down for it.)
	if self.keepsGameArt and ns.GameArt() then return false end
	-- (A part of the console (`console`: the damage meter, a wing of it as chat is) is dressed while a console layout
	-- is in use, the game restyled or not, as chat beside it always is; unless you turned it off yourself.)
	if self.console and (ns.ConsoleUp() or (self.plate and ns.PlateUp())) then
		if T.db.on == true then return T.db.modules[self.id] ~= false end
		return T.db.alone[self.id] ~= false
	end
	if T.db.on == true then return T.db.modules[self.id] end
	-- (A window made new stands for the game's whether the game is restyled or not, as it did from the first: on
	-- unless you turned it off. The rest, restyled on its own, only when picked.)
	if self.group == "rebuilt" then return T.db.alone[self.id] ~= false end
	return T.db.alone[self.id] == true
end

-- Whether ShyDock's console layout is the one in use.
function ns.ConsoleUp()
	local dock = Shy.addons.Dock
	return dock ~= nil and dock.ConsoleActive ~= nil and dock:ConsoleActive() == true
end
-- Whether ShyDock's cooldown manager is ours under your character: the console's plate, or the plate alone. A part of
-- the plate's (`plate`: the cast bar, the cooldown rows) is dressed with it as with the console.
function ns.PlateUp()
	local dock = Shy.addons.Dock
	return dock ~= nil and dock.Plated ~= nil and dock:Plated() == true
end
-- (The console or the plate came or went: its parts dressed or let go.)
local function Console()
	for _, m in ipairs(ns.modules) do
		if m.console and m.on ~= (m:IsOn() and true or false) then m:Refresh() end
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

-- Restores Blizzard's art, then paints again if the module is on.
local function Sync(m)
	if not started then return end
	-- Whatever a module does before its Blizzard frames are loaded (windows of its own).
	if m.Switch then m.Switch(m, m:IsOn() and true or false) end
	if m.Ready and not m:Ready() then return end
	local on = m:IsOn()
	if not on and not m.on then return end   -- never on: nothing to restore
	if not m.hooked then
		m.hooked = true
		if m.Hook then m:Hook() end
	end
	m.kit:Restore()
	HideOwn(m.kit)
	local was = m.on
	m.on = on
	if was and m.Clear then m:Clear() end
	if on then m:Paint(m.kit) end
end

-- pcall: one module's error must not stop the others.
function ModuleMixin:Refresh()
	local ok, err = pcall(Sync, self)
	if not ok then geterrorhandler()(err) end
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
	if m.keepsGameArt and ns.GameArt() then return false, "The game's own look keeps the game's art here." end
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
	if ns.Silver then ns.Silver(true) end   -- (the silver lets go first: the parts may dress what it held)
	for _, m in ipairs(ns.modules) do m:Refresh() end
	if ns.Silver then ns.Silver() end
	if ns.WearAll then ns.WearAll() end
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
	return "native"
end
local function Wear(id)
	local look = ns.WindowLook(id)
	for _, box in ipairs(worn[id] or {}) do Shy.UI.SetLook(box, look) end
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
local function WearAll()
	for id in pairs(worn) do Wear(id) end
end
ns.WearAll = WearAll

-- Shared painters

-- Dividers are pooled and created as the bar lays out.
function ns.HideDividers(kit, bar)
	for _, key in ipairs({ "HorizontalDividersPool", "VerticalDividersPool" }) do
		local pool = bar[key]
		if pool then
			for divider in pool:EnumerateActive() do kit:Hide(divider) end
		end
	end
end

function ns.Number(kit, fontString)
	kit:Font(fontString, Shy.FONT_ROUNDED, nil, "OUTLINE")
end

-- The slot's glow in a color, following the slot shape.
function ns.Lit(kit, texture, button, color)
	kit:Lit(texture, button, color)
end

-- A window's close (or maximize, restore) button as the family's: a keyed square with its glyph drawn in it, the
-- size of its header's controls and their glyph (UI.HEAD: "window" unless told; a console piece's is "piece")
-- whatever the button's own. inset = { l, t, r, b }: where in the button the square stands (its middle the middle
-- of that rect). glyph: the cross unless told; size: the glyph's, the header's unless told.
function ns.Close(kit, button, inset, glyph, size, head)
	kit:Hide(button:GetNormalTexture())
	kit:Hide(button:GetPushedTexture())
	kit:Hide(button:GetHighlightTexture())
	kit:Hide(button:GetDisabledTexture())
	local make = UI.HEAD[head or "window"]
	local slot = make.control
	button:SetSize(slot, slot)
	return kit:Key(button, { inset = { 0, 0, 0, 0 }, size = slot, icon = glyph or UI.CLOSE_GLYPH, iconSize = size or make.glyph, own = true })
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
	self:Apply()
	-- Leaving Edit Mode lays every bar out again.
	EventRegistry:RegisterCallback("EditMode.Exit", function() T:Apply() end, T)
end

-- Kits hold the colors they painted with.
Shy:On("SHY_THEME", function() T:Apply() end)
-- Slots follow a shape change themselves; cooldown swipes are set by the painters.
Shy:On("SHY_SLOT", function() T:Apply() end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(events)
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", Shy.Clocked("skin: a game addon loaded, or the world entered", function(_, event, isLogin, isReload)
	-- (A login's or a reload's own entering of the world comes a moment after everything was painted at login,
	-- behind the same loading screen: painting it all a second time was half of what a login cost.)
	if event == "ADDON_LOADED" or (event == "PLAYER_ENTERING_WORLD" and (isLogin == true or isReload == true)) then
		-- Load-on-demand Blizzard addons, and frames the game made since login; modules already on are left alone.
		for _, m in ipairs(ns.modules) do
			if not m.on then m:Refresh() end
		end
	else
		T:Apply()
	end
end))
