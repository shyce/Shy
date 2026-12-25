-- Two errands: sitting by a campfire, and cooking on a boat, zeppelin or tram.
--
-- camp: a campfire nearby puts an aura on you. Sitting there for a minute gives Camp Benefits for an hour. The row
-- shows while you have the first aura and not the benefits, and hides while you sit.
--
-- cook: shows on a ride if you can build a fire and have raw food that still raises Cooking.
--
-- The spell and item ids are in ns.data.camp (Data/Kit.lua). Auras are secret in combat, so they're only read
-- outside it.

local ADDON, ns = ...
local T = ns.T
local R = ns.Route
local UI = Shy.UI
local C = UI.colors

local Camp = {}
ns.Camp = Camp

T.defaults.camp = { on = true }      -- both rows

local SLIM = 0.3             -- recipes with a lower chance of a skill point are skipped
local WORTH = 2              -- the row needs at least this many expected skill points

-- { spell, item, count, yellow, grey, auto, needs = { { id, count } } }. `auto` recipes come with the skill.
local recipes
local fires = {}             -- [item] = true for campfire kits
local put                    -- true after "Not now", until you leave the fire
local seen                   -- the last result of Says
local begun                  -- the recipe you're cooking. Its row stays until the food runs out

local function Data()
	return ns.data.camp
end

local function Load()
	if recipes then return end
	recipes = {}
	for spell, text in pairs(ns.data.cook or {}) do
		local f = {}
		for field in (text .. "^"):gmatch("(.-)%^") do f[#f + 1] = field end
		local recipe = { spell = spell, item = tonumber(f[1]), count = tonumber(f[2]) or 1, yellow = tonumber(f[3]) or 0,
			grey = tonumber(f[4]) or 0, auto = f[5] == "a", needs = {} }
		for id, many in (f[6] or ""):gmatch("(%d+):(%d+)") do recipe.needs[#recipe.needs + 1] = { tonumber(id), tonumber(many) } end
		recipes[#recipes + 1] = recipe
	end
	table.sort(recipes, function(a, b) return a.yellow > b.yellow end)
	for id in ((Data() or {}).fires or ""):gmatch("%d+") do fires[tonumber(id)] = true end
end

-- Your aura from this spell, false if you don't have it, or nil if it can't be read (combat).
local function Aura(spell)
	if InCombatLockdown() then return nil end
	local aura = C_UnitAuras.GetPlayerAuraBySpellID(spell)
	if aura == nil then return false end
	if issecretvalue(aura) then return nil end
	return aura
end

-- Sitting by a campfire

-- The three auras as one number, to spot a change. nil if any can't be read.
local function Says(near, benefits, sitting)
	if near == nil or benefits == nil or sitting == nil then return nil end
	return (near and 4 or 0) + (benefits and 2 or 0) + (sitting and 1 or 0)
end

local function Fire()
	local camp = Data()
	if not camp or not T.db.camp.on or UnitIsDeadOrGhost("player") or UnitOnTaxi("player") then return nil end
	local near, benefits, sitting = Aura(camp.near), Aura(camp.benefits), Aura(camp.sitting)
	seen = Says(near, benefits, sitting) or seen
	-- nil means combat, not that you left the fire.
	if near == false then put = nil end
	if not near then return nil end
	if put or sitting ~= false or benefits ~= false then return nil end
	local rested = Aura(camp.rested)
	local lines = { "Sit a minute for an hour of Camp Benefits" }
	if rested == false and not GameRulesUtil.IsPlayerAtEffectiveMaxLevel() then lines[2] = "You'll earn rested XP too" end
	return {
		title = "Sit by the campfire",
		lines = lines,
		caption = "CAMPFIRE NEARBY",
		strip = "Right here",
		mark = "home",
		first = true,
		menu = function(root)
			ns.NotNow(root, "until the next campfire", function()
				put = true
				ns.Refresh()
			end)
		end,
	}
end

-- Cooking on a ride

local function Known(recipe)
	return recipe.auto or C_SpellBook.IsSpellKnown(recipe.spell)
end

-- The first recipe your bags have food for that's worth cooking: { recipe, count, points }, or nil.
-- The one you've already started doesn't have to reach WORTH.
local function Cooking()
	local camp = Data()
	if not camp then return nil end
	local skill = C_SkillInfo.GetSkillLineInfoByID(camp.cooking)
	if not skill or (skill.rank or 0) <= 0 or skill.rank >= (skill.maxRank or 0) then return nil end
	Load()
	for _, recipe in ipairs(recipes) do
		local chance = ns.Aid and ns.Aid.Chance and ns.Aid.Chance(recipe, skill.rank) or 0
		if chance >= SLIM and Known(recipe) then
			local count = math.huge
			for _, need in ipairs(recipe.needs) do
				count = math.min(count, math.floor(C_Item.GetItemCount(need[1]) / need[2]))
			end
			if count > 0 and count < math.huge then
				local points = 0
				local at = skill.rank
				for _ = 1, count do
					if at >= skill.maxRank then break end
					local each = ns.Aid.Chance(recipe, at)
					points, at = points + each, at + each
				end
				if points >= WORTH or recipe.spell == begun then
					return { recipe = recipe, count = count, points = math.floor(points + 0.5) }
				end
			end
		end
	end
end
function Camp.Cooking()
	local cook = Cooking()
	if begun and not (cook and cook.recipe.spell == begun) then begun = nil end
	return cook
end

-- Whether you can build a fire: you have a campfire kit, or the wood for the basic one.
local function Buildable()
	Load()
	for id in pairs(fires) do
		if C_Item.GetItemCount(id) > 0 then return true end
	end
	local wood = Data().wood or ""
	if wood == "" then return false end
	for id, many in wood:gmatch("(%d+):(%d+)") do
		if C_Item.GetItemCount(tonumber(id)) < tonumber(many) then return false end
	end
	return true
end

local function Aboard()
	local camp = Data()
	if not camp or not T.db.camp.on or InCombatLockdown() then return nil end
	if not Shy.Way.Riding() then
		-- The fire is behind you, and cooking on land doesn't count.
		begun = nil
		return nil
	end
	-- If you've started cooking, there's already a fire.
	local cook = Camp.Cooking()
	if not cook or not (begun or Buildable()) then return nil end
	local recipe = cook.recipe
	local name = C_Item.GetItemNameByID(recipe.item) or "food"
	local make = { spell = recipe.spell, count = cook.count, skill = camp.cooking }
	return {
		title = ("Cook %d %s"):format(cook.count * recipe.count, name),
		lines = { ("About %d Cooking point%s on the way"):format(cook.points, cook.points == 1 and "" or "s") },
		caption = "ABOARD  \194\183  COOKING",
		mark = "train",
		first = true,
		make = make,
		over = function(row) ns.MakeOver(row, make, "cook") end,
		click = function() ns.MakeNow(make) end,
		hover = function()
			local rows = {}
			for i, need in ipairs(recipe.needs) do
				rows[i] = { icon = C_Item.GetItemIconByID(need[1]), glyph = "bag", text = C_Item.GetItemNameByID(need[1]) or "",
					right = ("%d"):format(C_Item.GetItemCount(need[1])), rightColor = C.dim }
			end
			return { { title = "Goes in", rows = rows } }
		end,
	}
end

-- Your auras change often, so the errands are only rebuilt when one of these three did.
-- Bag changes are handled in ShyQuest.lua.
local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_AURA", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", Shy.Clocked("camp: your auras and casts looked at", function(_, event, _, _, spell)
	if not ns.char then return end
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		if issecretvalue(spell) or spell == begun or not (ns.data.cook and ns.data.cook[spell]) then return end
		begun = spell
		ns.RefreshErrands()
		return
	end
	local camp = Data()
	if not camp or not T.db.camp.on or InCombatLockdown() then return end
	local now = Says(Aura(camp.near), Aura(camp.benefits), Aura(camp.sitting))
	if now and now ~= seen then
		seen = now
		ns.RefreshErrands()
	end
end))

ns.CardSwitch("way", function(root)
	root:CreateCheckbox("Campfires and cooking", function() return T.db.camp.on end, function()
		Shy.Settings.Change("Quest", "camp.on", not T.db.camp.on)
	end):SetDetail("by a fire, or aboard a ship")
end)

R.AddErrand("camp", Fire, "Sitting by campfires")
R.AddErrand("cook", Aboard, "Cooking aboard ship")
