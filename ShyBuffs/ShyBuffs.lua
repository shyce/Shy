-- ShyBuffs: your buffs and debuffs. What matters in combat goes on your frame. The rest sits by the minimap.
-- Auras are secret in combat, so every icon is drawn by the game's aura container (Blizzard_AuraContainer).
-- Its buttons can't be changed while auras are secret, so settings wait until combat ends (ns.WhenFree).

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyBuffs\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Buffs",
	category = "combat",
	icon = MEDIA .. "ShyBuffs",
	smallIcon = MEDIA .. "ShyBuffsSmall",
	savedVariables = "ShyBuffsDB",
	-- What a shared setup code carries. `mine` stays personal: who you ask for buffs, and how.
	share = { settings = "buffsGrow buffsWrap cure cureRun debuffs debuffsGrow debuffsWrap fadeHandles frames frameText give look missing missingGrow missingWrap offer remind rows shelf size", places = "fit",
		mine = "askAgain askBlessings askFare askNear askNext askNowThen askRank askStones askThanks askVoice never wish",
		range = { ["rows.target.most"] = { 4, 24 }, fit = { 1, 40 }, size = { 20, 44 } },
		items = { buffsGrow = { "auto", "LEFT", "RIGHT" }, buffsWrap = { "DOWN", "UP" },
			debuffsGrow = { "auto", "LEFT", "RIGHT" }, debuffsWrap = { "DOWN", "UP" },
			missingGrow = { "auto", "LEFT", "RIGHT" }, missingWrap = { "auto", "DOWN", "UP" }, cureRun = { "across", "down" },
			remind = { "all", "group", "off" }, ["rows.target.lead"] = { "mine", "only", "all" }, ["rows.focus.lead"] = { "mine", "only", "all", "off" },
			["rows.target.buffs"] = { "all", "magic", "off" }, ["rows.focus.buffs"] = { "all", "magic", "off" },
			["rows.target.size"] = { "small", "normal", "large" } } },
	-- Everything off, without a reload.
	rest = { look = "off", debuffs = false, missing = false, give = false, offer = false, cure = false, frames = false },
	defaults = {
		shelf = true,          -- long buffs beside the minimap
		look = "run",          -- their style: "run", "pills", "bars" or "watch" (Shelf.lua)
		debuffs = true,        -- every debuff on you in a row under them
		buffsGrow = "auto",    -- horizontal growth: "auto", "LEFT" or "RIGHT"
		buffsWrap = "DOWN",    -- vertical wrap: "DOWN" or "UP"
		debuffsGrow = "auto",
		debuffsWrap = "DOWN",
		missingGrow = "auto",
		missingWrap = "auto",  -- also "auto": the direction of the layout's place for them, else down
		fadeHandles = true,    -- fade out toggle handles until hovered or tucked away
		frames = true,
		missing = true,        -- what you lack that someone with you can cast
		askNear = true,        -- people near you can be asked too, not just your group and target
		askRank = "close",     -- who's worth asking: "close" to your best, your "best" only, or "any"
		askVoice = "friendly", -- how you ask: "friendly", "short" or "polite"
		askThanks = true,
		askNext = 60,          -- seconds after an ask before the ask button lights again
		askAgain = 2,          -- minutes someone you asked stays marked in the list
		askBlessings = true,
		askNowThen = true,     -- breathing under water, walking on it, Fear Ward, seeing the unseen
		askFare = true,        -- water and food
		askStones = true,
		give = true,           -- the buffs you can give, with how many near you need each
		offer = true,          -- what you can cast on your friendly target, in a row below
		cure = true,           -- a button for each party member that lights up when you can cure them
		cureRun = "across",    -- those in a row ("across") or a column ("down")
		wish = "auto",         -- the blessing you'd like: "auto" (as your build has it), or "kings", "might", "wisdom"
		size = 32,             -- icon size by the minimap
		frameText = 11,        -- max size of the timers on frame icons
		fit = {},              -- window sizes as you set them: icons per line and lines, for buffs and debuffs
		-- What your class keeps up, each by its key (Remind.lua): "all" everywhere, "group" in dungeons and raids, "off".
		remind = {
			righteousFury = "all", paladinAura = "all", seal = "group", innerFire = "all", shadowguard = "off",
			touchOfWeakness = "off", mageArmor = "all", demonArmor = "all", lightningShield = "all", hunterAspect = "all",
			trueshotAura = "all", imbue = "all", poison = "all", coat = "group", food = "group", pet = "all",
		},
		-- The icon rows on your frames (Plates.lua). lead: whose debuffs, "mine" first, "only" yours, or "all" in order
		-- ("off" on focus hides the row). buffs: "all", "magic" or "off". size: "small", "normal" or "large" (one big
		-- row). most: max debuffs. removable: only debuffs someone can dispel.
		rows = {
			target = { lead = "mine", buffs = "all", size = "normal", most = 24 },
			focus = { lead = "off", buffs = "off" },
			player = { short = true },
			party = { buffs = true, removable = false },
		},
		never = {},            -- spells never shown, by ID (Never.lua)
		-- Buffs that never expire, by spell. Learned while auras are readable.
		known = { forever = {} },
		wore = {},             -- for spells that replace each other, the one you last used, by reminder
	},
	keep = { known = true, assign = true, wore = true },
})
ns.T = T

local started

-- Reported once. The container can refuse things we can't predict from its source.
local told
function ns.Try(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok and not told then
		told = true
		geterrorhandler()(err)
	end
	return ok
end

-- Whether auras are readable: out of combat, and not somewhere that keeps them secret.
function ns.Free()
	return not InCombatLockdown() and not C_Secrets.ShouldAurasBeSecret()
end

local jobs, order = {}, {}
local function Run()
	if not ns.Free() then return end
	local todo, keys = jobs, order
	jobs, order = {}, {}
	for _, key in ipairs(keys) do ns.Try(todo[key]) end
end

-- Runs fn now, or once auras can be read again. One job per key: a repeat replaces the queued one.
function ns.WhenFree(key, fn)
	if ns.Free() then
		ns.Try(fn)
		return
	end
	if not jobs[key] then order[#order + 1] = key end
	jobs[key] = fn
end

local waiter = CreateFrame("Frame")
waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
waiter:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
waiter:SetScript("OnEvent", function() C_Timer.After(0, Run) end)

-- Aura tooltips are the game's and can't be replaced, but we can give them our graphite colors.
local dressed = {}   -- the colors last applied, so we don't set the same ones again
-- The game copies what we pass, so the two colors and their table are made once and refilled.
local tipLook
local function DressTip()
	local fill, edge = Shy.UI.colors.tip, Shy.UI.colors.border
	local d = dressed
	if d[1] == fill[1] and d[2] == fill[2] and d[3] == fill[3] and d[4] == (fill[4] or 1) and d[5] == edge[1]
		and d[6] == edge[2] and d[7] == edge[3] then return end
	if not tipLook then
		tipLook = { layoutName = "TooltipDefaultLayout", centerColor = CreateColor(0, 0, 0, 1), borderColor = CreateColor(0, 0, 0, 1) }
	end
	local center, border = tipLook.centerColor, tipLook.borderColor
	center.r, center.g, center.b, center.a = fill[1], fill[2], fill[3], fill[4] or 1
	border.r, border.g, border.b, border.a = edge[1], edge[2], edge[3], 1
	local ok = ns.Try(AuraContainerInbound.SetTooltipNineSlice, tipLook)
	if ok then d[1], d[2], d[3], d[4], d[5], d[6], d[7] = fill[1], fill[2], fill[3], fill[4] or 1, edge[1], edge[2], edge[3] end
end
-- The game rebuilds the icons' built-in tooltip each time it's styled. Out of combat GameTooltip replaces it
-- (Caster.lua), so styling waits until it's about to show: right before combat, when Caster.lua calls ns.TipDue.
local tipDue = false
function ns.TipDue()
	if not tipDue then return end
	tipDue = false
	DressTip()
end
Shy:On("SHY_THEME", function()
	if not started then return end
	local kit = ns.Kit
	if kit and kit.Hidden and kit.Hidden() then
		tipDue = true
	else
		DressTip()
	end
end)

-- Applies every setting. Safe at any time.
function T:Apply()
	if not started then return end
	ns.Blizzard.Apply()
	ns.Shelf.Apply()
	ns.Plates.Apply()
	ns.Missing.Apply()
	if ns.Give then ns.Give.Apply() end
	if ns.Offer then ns.Offer.Apply() end
	if ns.Grid then ns.Grid.Apply() end
	if ns.Cure then ns.Cure.Apply() end
	if ns.Wish then ns.Wish.Changed() end
	-- Icons may have moved, so find the one under the mouse again.
	if ns.Caster and ns.Caster.Stir then ns.Caster.Stir() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Whether icon rows sit on ShyFrames' frames (ShyFrames then keeps space under your target's).
function T:Rows()
	return started and ns.Plates.On() and true or false
end

-- Whether an icon row sits on your focus frame (ShyFrames then keeps space above it).
function T:FocusRow()
	return started and ns.Plates.On() and self.db.rows.focus.lead ~= "off" or false
end

-- Which unit's icon rows the mouse is over. On the shelf, the box too ({ point, box, ... }).
function T:AuraUnderMouse()
	if not started then return nil end
	local unit, at = ns.Shelf.Under()
	if unit then return unit, at end
	return ns.Plates.Under()
end

function T:OnLoad()
	-- Moves an old saved bars switch over to the shelf's bars look.
	if self.db.bars ~= nil then
		if self.db.bars == true then self.db.look = "bars" end
		self.db.bars = nil
	end
	-- The shelf icons got bigger. A save still at the old default size gets the new one, once.
	if not self.db.grown then
		if self.db.size == 26 then self.db.size = 32 end
		self.db.grown = true
	end
end

-- "DOWN" was the default for the requests, so a save has it without anyone picking it. It becomes "auto" once, when a layout
-- is picked after version 6.3.0. Until then the setting stays as it was saved.
local function FollowLayout()
	if T.db.wrapped or Shy.Console.NewPlaces() ~= true then return end
	T.db.wrapped = true
	if T.db.missingWrap ~= "DOWN" then return end
	T.db.missingWrap = "auto"
	if started then ns.Shelf.Apply() end
end

function T:OnComm(msg, sender, channel)
	if started and ns.Wish then ns.Wish.Heard(msg, sender, channel) end
end

function T:OnLogin()
	-- Runs after every addon's login, so ShyFrames has built its frames by then.
	Shy:On("SHY_CONSOLE", FollowLayout)
	Shy:On("SHY_LOGIN", function()
		FollowLayout()
		started = true
		DressTip()
		ns.Learn.Start()
		ns.Shelf.Start()
		ns.Plates.Start()
		if ns.Remind then ns.Remind.Start(function() ns.Missing.Again() end) end
		ns.Missing.Start()
		if ns.Give then ns.Give.Start() end
		if ns.Offer then ns.Offer.Start() end
		if ns.Wish then ns.Wish.Start() end
		if ns.Ask then ns.Ask.Start() end
		ns.Caster.Start()
		if ns.Grid then ns.Grid.Start() end
		if ns.Cure then ns.Cure.Start() end
		T:Apply()
	end)
end

-- Copies what the tooltip last found on a buff, for when it names the wrong caster. Hover one first.
T:Command("who", nil, function()
	Shy.UI.ShowCopyBox("ShyBuffs: who cast a buff", ns.Caster.Report())
end)
