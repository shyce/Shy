-- ShyGear: compares an item with what is equipped and marks upgrades, weighed for your talent build.
-- API (Shy.addons.Gear): :Judge(link) verdict or nil, :Words(verdict) "+4% damage, +2% survival",
-- :Parts(verdict) and :Trade(link, wornLinks) what each stat changed is worth to you (Model.lua),
-- :Counted(key) whether a GetItemStats key is weighed at all, :Weighs(link, wornLink) false when your
-- build would never put the item in that worn item's place (a tank's shield),
-- :StatName(key) a GetItemStats key as the game words it ("Nature Resistance"),
-- :TakeReward() reward index or nil, :PickReward(choices) the pick among { { link =, count = }, ... } (Rewards.lua),
-- :MarkFor(verdict) mark kind or nil, :Mark(host) mark with :Set(kind), :Overall(verdict) its whole in one figure
-- ("+6%"), :ScaleTargets() the builds and roles there are weights for (Model.lua), :OwnScale(target) how many weights
-- of it are yours, :OtherSpec() your other talent group's build { target ("spec:2"), name } or nil, :OpenWeights(). Bus: SHY_GEAR when verdicts may
-- have changed (ask again then: a verdict is nil while the game is still loading what it needs). :Stamp() a number
-- that goes up when every verdict may have (your gear, stats, talents, level, settings), not when one item's came in.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyGear\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Gear",
	category = "items",
	rest = { tooltip = false, bags = false, reward = "off" },   -- off with no reload: nothing marked
	icon = MEDIA .. "ShyGear",
	smallIcon = MEDIA .. "ShyGearSmall",
	savedVariables = "ShyGearDB",
	-- What a code of your setup carries. `mine` stays yours: a reward is never picked for you by someone's code.
	share = { settings = "bags lean reward tooltip detail worse", mine = "take" },
	defaults = {
		lean = "balanced",   -- damage | balanced | tough
		tooltip = true,
		detail = "verdict",  -- the tooltip's: verdict ("+6%") | changes ("+4% damage") | stats (every stat, always)
		worse = false,       -- tooltip line on items that are no upgrade
		bags = true,
		reward = "select",   -- off | mark | select
		take = false,        -- let ShyQuest take a clear pick at turn-in
	},
})
ns.T = T
ns.MEDIA = MEDIA

-- Hand-written: the client has no table of what a class gears for. First entry is the default.
ns.FOCUS = {
	WARRIOR = { "melee", "tank" },
	ROGUE = { "melee" },
	HUNTER = { "ranged" },
	PALADIN = { "melee", "tank", "healer" },
	SHAMAN = { "melee", "caster", "healer" },
	DRUID = { "melee", "tank", "caster", "healer" },
	MAGE = { "caster" },
	WARLOCK = { "caster" },
	PRIEST = { "caster", "healer" },
}
local ANY_CLASS = { "melee", "caster" }

-- Your weights' section in the /shy window's Play room (Weights.lua), by its heading.
ns.WEIGHTS_HEAD = "Stat weights"

ns.FOCUS_NAME = {
	melee = "Melee damage",
	ranged = "Ranged damage",
	tank = "Tanking",
	caster = "Spell damage",
	healer = "Healing",
}

local class   -- UnitClass can be secret; keep the last readable one
function ns.Class()
	local _, token = UnitClass("player")
	if not issecretvalue(token) then class = token end
	return class
end

function ns.Focuses()
	return ns.FOCUS[ns.Class()] or ANY_CLASS
end

-- The talent build you play (ShyCore's: what your talents are): { id, name, role, goal }, or nil.
function ns.Build()
	return Shy.Build and Shy.Build.Played() or nil
end

-- What gear is weighed for with no role picked: "build" (the talent build, when its weights are known),
-- else the build's role, else the class's first role.
function ns.Follows()
	local list = ns.Focuses()
	local build = ns.Build()
	if build then
		local known = ns.BUILDS and ns.BUILDS[ns.Class()]
		if known and known[build.id] then return "build" end
		for _, focus in ipairs(list) do
			if focus == build.role then return focus end
		end
	end
	return list[1]
end

-- What gear is weighed for: a role picked in the settings, else what it follows.
function ns.Focus()
	local picked = ShyGearCharDB and ShyGearCharDB.focus
	if picked then
		for _, focus in ipairs(ns.Focuses()) do
			if focus == picked then return focus end
		end
	end
	return ns.Follows()
end

function ns.Money(copper)
	return Shy.UI.Money(copper)
end

-- Functions run when verdicts may have changed, at most once a frame. Other addons hear SHY_GEAR.
ns.refreshers = {}
ns.awaited = {}     -- item ID -> true: an item a verdict waits on, not yet loaded (Items.lua)
local pending
local RETRY = 1     -- seconds before asking again for verdicts that waited on the game
local TRIES = 30    -- times a verdict is asked again before it is left for the next look
local retrying, blind
local stamp = 0     -- goes up as what every verdict goes by changes (T:Stamp)
local waiting, round = {}, {}   -- link -> times asked: verdicts that waited, and the ones asked again now

local function RunRefreshers()
	pending = false
	for _, fn in ipairs(ns.refreshers) do fn() end
	Shy:Fire("SHY_GEAR")
end

-- Verdicts that couldn't be given may be ready now: everything showing one asks again.
function ns.Tell()
	if not pending then
		pending = true
		C_Timer.After(0, RunRefreshers)
	end
end

-- What a verdict goes by has changed.
function ns.Refresh()
	stamp = stamp + 1
	if ns.Stale then ns.Stale() end
	ns.Tell()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- A verdict waited on the game (an item's tooltip, the gear worn, stats kept back): ask again soon. Everything
-- showing one is told only once one of them is given: asking again for what still waits changes nothing.
local function Retry()
	retrying = false
	waiting, round = round, waiting
	local given = blind
	-- (What you wear or your stats couldn't be read: every verdict may be another now.)
	if blind then stamp = stamp + 1 end
	blind = nil
	for link, tries in pairs(round) do
		if type(link) == "table" and ns.JudgeKey then ns.JudgeKey(link) else ns.Judge(link) end
		if not waiting[link] then
			given = true
		elseif tries >= TRIES then
			waiting[link] = nil
		else
			waiting[link] = tries + 1
		end
	end
	wipe(round)
	if given then ns.Tell() end
end

function ns.Later(link)
	if type(link) == "string" or (type(link) == "table" and link.itemID) then
		waiting[link] = waiting[link] or 1
	else
		blind = true
	end
	if retrying then return end
	retrying = true
	C_Timer.After(RETRY, Retry)
end

function T:Stamp() return stamp end
function T:Judge(link, target) return ns.Judge(link, target) end
function T:JudgeKey(key, target) return ns.JudgeKey(key, target) end
function T:TargetInfo(target) return ns.TargetInfo(target) end
function T:SlotSummary(target) return ns.SlotSummary(target) end
function T:SlotFilters(slot, target) return ns.SlotFilters(slot, target) end
function T:ForName(target) return ns.ForName(target) end
function T:Words(verdict, loss) return ns.Words(verdict, loss) end
function T:Parts(verdict) return ns.Parts(verdict) end
function T:Trade(link, worn) return ns.Trade(link, worn) end
function T:Counted(key) return ns.Counted(key) end
function T:Weighs(link, wornLink) return ns.Weighs(link, wornLink) end
function T:StatName(key) return ns.StatName(key) end
function T:TakeReward() return ns.TakeReward() end
function T:PickReward(choices) return ns.PickReward(choices) end
function T:MarkFor(verdict, link) return ns.MarkFor(verdict, link) end
function T:Mark(host, anchor, size) return ns.CreateMark(host, anchor, size) end
function T:Overall(verdict) return ns.Overall(verdict) end
function T:ScaleTargets() return ns.ScaleTargets() end
function T:OwnScale(target) return ns.OwnScale(target) end
function T:OtherSpec() return ns.OtherSpec() end
function T:OpenWeights(target) ns.OpenWeights(target) end

function T:OnLoad()
	ShyGearCharDB = ShyGearCharDB or {}
	-- (A draft kept stat weights for the whole account by class, and survival weights by character: each class's
	-- go to the first of its characters to log in, the old ones go.)
	ShyGearCharDB.weights = nil
	local old = T.db.scales
	local class = old and select(2, UnitClass("player"))
	if class and not issecretvalue(class) and old[class] then
		ShyGearCharDB.scales = ShyGearCharDB.scales or old[class]
		old[class] = nil
		if next(old) == nil then T.db.scales = nil end
	end
end

function T:OnLogin()
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
	events:RegisterEvent("PLAYER_LEVEL_UP")
	events:RegisterEvent("SKILL_LINES_CHANGED")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(events)
	events:RegisterUnitEvent("UNIT_STATS", "player")   -- stats update a moment after the gear does
	events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	-- Talents change what a stat is worth (Model.lua reads them from the tree).
	local TALENTS = { TRAIT_CONFIG_UPDATED = true, PLAYER_TALENT_UPDATE = true, ACTIVE_COMBAT_CONFIG_CHANGED = true,
		ACTIVE_TALENT_GROUP_CHANGED = true }
	-- (The spellbook from ShyCore, said only when it really changed: a talent's spell learned.)
	Shy:On("SHY_SPELLS", function()
		if ns.ForgetTalents then ns.ForgetTalents() end
		ns.Refresh()
	end)
	for event in pairs(TALENTS) do events:RegisterEvent(event) end
	events:SetScript("OnEvent", function(_, event, id)
		-- Item data arrives all the while (loot, chat links, tooltips): only an item a verdict waits on is news.
		if event == "GET_ITEM_INFO_RECEIVED" then
			if id and ns.awaited[id] then
				ns.awaited[id] = nil
				ns.Tell()
			end
			return
		end
		if TALENTS[event] then
			if ns.ForgetTalents then ns.ForgetTalents() end
			return ns.Refresh()
		end
		-- A new level or weapon skill changes which items are usable.
		if event ~= "PLAYER_EQUIPMENT_CHANGED" and event ~= "UNIT_STATS" then ns.Forget() end
		ns.Refresh()
	end)
	Shy:On("SHY_BUILD", ns.Refresh)   -- the talent build you play changed
	Shy:On("SHY_TALENTS", function()  -- talents staged or changed in our talent window
		if ns.ForgetTalents then ns.ForgetTalents() end
		ns.Refresh()
	end)
	ns.SetupTooltip()
	ns.SetupRewards()
	ns.SetupBags()
end

-- What a point of each stat gives you, then every number a verdict goes by, to read or copy.
function ns.ShowReport()
	local text, rates = ns.Report(), ns.Rates()
	if rates then
		text = "What your stats give, for your class at your level:\n" .. table.concat(rates, "\n") .. "\n\n" .. text
	end
	Shy.UI.ShowCopyBox("How your gear is weighed", text)
end

-- For finding faults: how your gear is weighed, to copy. Not listed.
T:Command("report", nil, function() ns.ShowReport() end)
