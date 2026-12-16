-- The cooldown manager's icons: a gold frame on an ability that's on, and a fill for one you lack the power for.
-- They wear the kit's art (Skin.Armed, Skin.Afford), the same the action buttons wear (ShyBars).
--
-- Only textures (and one status bar an icon) are added to the game's icons; nothing of theirs is moved, sized,
-- shown or hidden, so it is safe in combat.
-- UnitPower can be secret, so `afford` never does arithmetic with it: the value goes straight to a status bar, and the
-- shade and line anchor to the end of its fill.

local ADDON, ns = ...
local Skin = Shy.Skin

local RECHECK = 0.2    -- seconds between re-checks of lit icons
local SMOOTH = Enum.StatusBarInterpolation.ExponentialEaseOut
local VIEWERS = { { name = "EssentialCooldownViewer", size = 50 }, { name = "UtilityCooldownViewer", size = 30 } }

local armed, afford

local holders = {}   -- icon -> its state
local viewers        -- the two cooldown viewers, once Blizzard_CooldownViewer has loaded

local SyncItems

-- A secret value counts as false.
local function Yes(value)
	if issecretvalue(value) then return false end
	return value and true or false
end

-- Runs fn once on the next frame, however often it is asked for.
local waiting, runners = {}, {}   -- key -> what runs next frame; key -> the one closure that runs it
local function Later(key, fn)
	if waiting[key] then return end
	waiting[key] = fn
	local run = runners[key]
	if not run then
		run = function()
			local job = waiting[key]
			waiting[key] = nil
			job()
		end
		runners[key] = run
	end
	C_Timer.After(0, run)
end

local Judge   -- (afford's, below)

-- An icon's state, followed once: the game recolors it as it changes.
local function Holder(item, size)
	local h = holders[item]
	if not h then
		h = { frame = item, icon = item.Icon, size = size }
		holders[item] = h
		hooksecurefunc(item, "RefreshIconColor", function()
			if afford.running then Judge(h) end
		end)
	elseif h.size ~= size then
		h.size = size
		if h.armed then h.armed:Size(size) end
		if h.afford then h.afford:Size(size) end
	end
	return h
end

local function Viewers()
	if viewers then return viewers end
	local _, loaded = C_AddOns.IsAddOnLoaded("Blizzard_CooldownViewer")
	if not loaded then return nil end
	viewers = {}
	for i, v in ipairs(VIEWERS) do
		local frame = _G[v.name]
		viewers[i] = { frame = frame, size = v.size }
		hooksecurefunc(frame, "RefreshData", function() Later("items", SyncItems) end)
	end
	return viewers
end

-- Viewer icons are pooled, so the active ones are enumerated each time.
local function EachItem(fn)
	local rows = Viewers()
	if not rows then return end
	for _, v in ipairs(rows) do
		for item in v.frame.itemFramePool:EnumerateActive() do
			if not issecretvalue(item) then fn(Holder(item, v.size)) end
		end
	end
end

-- The spell an icon shows, which may override its base spell (a talent, a form).
local function Spell(h)
	local item = h.frame
	local ok, shown = pcall(item.GetSpellID, item)
	if ok and not issecretvalue(shown) and shown then return shown end
	return item:GetBaseSpellID()
end

-- Armed (active abilities)

-- Lit icons are looked at again every RECHECK seconds: the game says when an attack is queued, but no event is sure
-- to come for the swing that uses it.
local lit = {}   -- holders lit now
local watch = CreateFrame("Frame")
watch:Hide()

local function SetArmed(h, on)
	if on == (h.on or false) then return end
	h.on = on
	lit[h] = on or nil
	watch:SetShown(next(lit) ~= nil)
	if on and not h.armed then h.armed = Skin.Armed(h.frame, h.size) end
	if h.armed then h.armed:Lit(on) end
end

local function Current(spell)
	if not issecretvalue(spell) and not spell then return false end
	return Yes(C_Spell.IsCurrentSpell(spell)) or Yes(C_Spell.IsAutoRepeatSpell(spell))
end

local function SyncArmed(h)
	local item = h.frame
	local ok, shown = pcall(item.GetSpellID, item)
	SetArmed(h, Current(item:GetBaseSpellID()) or (ok and Current(shown)) or false)
end

local sinceWatch = 0
watch:SetScript("OnUpdate", Shy.Clocked("ShyTweaks armed: lit icons looked at", function(_, elapsed)
	sinceWatch = sinceWatch + elapsed
	if sinceWatch < RECHECK then return end
	sinceWatch = 0
	for h in pairs(lit) do SyncArmed(h) end
end))

local function ArmedItems()
	EachItem(SyncArmed)
end
-- (The game says these several times a frame: the icons are looked at once, the frame after.)
local function ArmedLater()
	if armed.running then ArmedItems() end
end
local function SyncArmedItems()
	Later("armed", ArmedLater)
end

armed = ns.Feature({
	id = "armed",
	category = "Combat",
	title = "Highlight active cooldowns",
	desc = "An ability in the cooldown manager that's queued, casting or on repeat gets a gold frame.",
	keywords = "armed queued toggle toggled active on checked heroic strike cleave maul raptor next swing auto shot casting highlight glow border ability cooldown manager essential utility",
	default = true,
	events = {
		CURRENT_SPELL_CAST_CHANGED = SyncArmedItems,
		ACTIONBAR_UPDATE_STATE = SyncArmedItems,
		START_AUTOREPEAT_SPELL = SyncArmedItems,
		STOP_AUTOREPEAT_SPELL = SyncArmedItems,
		PLAYER_ENTER_COMBAT = SyncArmedItems,
		PLAYER_LEAVE_COMBAT = SyncArmedItems,
	},
	Enable = ArmedItems,
	Disable = function()
		for _, h in pairs(holders) do SetArmed(h, false) end
	end,
})

-- Afford (power cost)

local costed = {}   -- holders whose spell costs power

local function Lacking(h)
	if h.frame.spellOutOfRange then return false end   -- (the game tints it red itself)
	local _, lacking = C_Spell.IsSpellUsable(h.spell)
	return Yes(lacking)
end

-- The game's "not enough power" blue is taken off the icon while it fills, and given back after.
local function Tint(h, clear)
	if clear then
		h.cleared = true
		h.icon:SetVertexColor(1, 1, 1)
	elseif h.cleared then
		h.cleared = nil
		if h.cost and Lacking(h) then
			h.icon:SetVertexColor(CooldownViewerConstants.ITEM_NOT_ENOUGH_MANA_COLOR:GetRGBA())
		end
	end
end

local function PaintAfford(h)
	local short = (afford.running and h.short) or false
	local a = h.afford
	if not a then
		if not short then return end
		a = Skin.Afford(h.frame, h.size)
		h.afford = a
	end
	if short and not h.dressed then
		a:Dress(afford.opt.style, afford.opt.color, h.power)
		a:Most(h.cost)
		a:Value(UnitPower("player", h.power))
		h.dressed = true
	end
	a:Show(short)
	Tint(h, short and afford.opt.style ~= "bar")
end

-- lacking: the game's answer when a hook has just had one, else nil.
function Judge(h, lacking)
	local short = false
	if h.cost then
		if lacking == nil then lacking = Lacking(h) else lacking = Yes(lacking) end
		short = lacking
		if short then
			-- Lacking, yet your power covers the cost read here: the cost is something else, so the game's look stays.
			local power = UnitPower("player", h.power)
			if not issecretvalue(power) and power >= h.cost then short = false end
		end
	end
	if short ~= (h.short or false) then h.dressed = nil end
	h.short = short
	PaintAfford(h)
end

local function Read(h)
	local spell = Spell(h)
	local cost, power = Skin.Cost(spell)
	if cost ~= h.cost or power ~= h.power then h.dressed = nil end
	h.spell, h.cost, h.power = spell, cost, power
	costed[h] = cost and true or nil
	Judge(h)
end

local function ReadAll()
	if afford.running then EachItem(Read) end
end

local function Reread()
	Later("costs", ReadAll)
end

local function Redress()
	for _, h in pairs(holders) do
		if h.afford then
			h.dressed = nil
			PaintAfford(h)
		end
	end
end

local function Power(_, _, unit)
	if issecretvalue(unit) or unit ~= "player" then return end
	for h in pairs(costed) do
		if h.short and h.afford then h.afford:Value(UnitPower("player", h.power), SMOOTH) end
	end
end

afford = ns.Feature({
	id = "afford",
	category = "Combat",
	title = "Cooldowns fill with power",
	desc = "An ability in the cooldown manager you can't afford yet fills as your rage, energy or mana comes in.",
	keywords = "afford cost rage energy mana power resource fill progress enough not enough usable ability cooldown manager essential utility line bar",
	default = true,
	options = {
		{ key = "style", kind = "dropdown", label = "Style", default = "fill",
			items = {
				{ value = "fill", text = "Icon fills" },
				{ value = "bar", text = "Bar under the icon" },
			},
			desc = "The icon itself fills, dark where you're short. Or a slim bar fills under it." },
		{ key = "color", kind = "dropdown", label = "Color", default = "theme",
			items = {
				{ value = "theme", text = "Your color" },
				{ value = "power", text = "The power's" },
			},
			desc = "The fill takes your color, or the color of the power it waits for." },
	},
	units = { UNIT_POWER_FREQUENT = "player" },
	events = {
		UNIT_POWER_FREQUENT = Power,
		SPELLS_CHANGED = Reread,
		UPDATE_SHAPESHIFT_FORM = Reread,
		PLAYER_ENTERING_WORLD = Reread,
		COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED = Reread,
	},
	Enable = ReadAll,
	Disable = function()
		for _, h in pairs(holders) do PaintAfford(h) end
	end,
	OnOptionChanged = Redress,
})

function SyncItems()
	if armed.running then ArmedItems() end
	if afford.running then EachItem(Read) end
end

-- The cooldown manager may load after the tweaks have started. Once it has, nothing more is listened for.
local late = CreateFrame("Frame")
late:RegisterEvent("ADDON_LOADED")
late:SetScript("OnEvent", function(self, _, name)
	if name ~= "Blizzard_CooldownViewer" then return end
	self:UnregisterEvent("ADDON_LOADED")
	Later("items", SyncItems)
end)

-- The fill's colors follow the theme. (The gold is the theme's alert: the kit's art follows it by itself.)
Shy:On("SHY_THEME", function()
	if afford.running then Redress() end
end)
