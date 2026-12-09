-- Forever's camp as route errands: campfire benefits while a fire burns nearby, and cooking aboard a ship.
--   By the fire: a campfire someone built nearby puts an aura on you (Data/Kit.lua, ns.data.camp.near).
--     While you have it, are out of a fight and lack the camp's benefits, the row asks you to sit.
--     A minute by a welcoming fire gives the benefits for an hour (including the tent's rested XP,
--     once an hour). The row is gone while you sit (the game's own aura counts the minute) and
--     while the benefits last.
--   Cooking aboard: on a boat, a zeppelin or the tram (Shy.Way.Riding). You need Cooking, a way to
--     build a fire (a campfire kit in your bags, or the wood for the first one) and raw food that a
--     known recipe can still gain skill from. The row names what to cook and the points it should
--     bring, its count following the bags; a batch begun keeps its row until it's cooked. Clicking it
--     opens the recipe; "Do this now" cooks them (Card.lua, ns.MakeNow).
-- Auras are read only out of a fight (they are secret in one). Nothing is built for you, and nothing is
-- cooked until you ask.

local ADDON, ns = ...
local T = ns.T
local R = ns.Route
local UI = Shy.UI
local C = UI.colors

local Camp = {}
ns.Camp = Camp

T.defaults.camp = { on = true }      -- the campfire and cooking aboard as rows on the card

local SLIM = 0.3             -- a recipe less likely than this to raise the skill is not worth the food
local WORTH = 2              -- points of skill the food must be good for

local recipes                -- { spell, item, count, yellow, grey, auto, needs = { { id, count } } }
local fires = {}             -- campfire kits, by item
local put                    -- "Not now": no fire row until the fire is gone
local seen                   -- what the auras said last (Says)
local begun                  -- the recipe you're cooking a batch of: its row stays until the batch is cooked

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

-- An aura of the player's, by spell, out of a fight: the aura, false for none, nil when it can't be told.
local function Aura(spell)
	if InCombatLockdown() then return nil end
	local aura = C_UnitAuras.GetPlayerAuraBySpellID(spell)
	if aura == nil then return false end
	if issecretvalue(aura) then return nil end
	return aura
end

-- By the fire

-- What three auras say, as one number; nil while any can't be told (a fight): that is no change.
local function Says(near, benefits, sitting)
	if near == nil or benefits == nil or sitting == nil then return nil end
	return (near and 4 or 0) + (benefits and 2 or 0) + (sitting and 1 or 0)
end

local function Fire()
	local camp = Data()
	if not camp or not T.db.camp.on or UnitIsDeadOrGhost("player") or UnitOnTaxi("player") then return nil end
	local near, benefits, sitting = Aura(camp.near), Aura(camp.benefits), Aura(camp.sitting)
	seen = Says(near, benefits, sitting) or seen
	-- (Gone from the fire: "Not now" is over. In a fight it can't be told.)
	if near == false then put = nil end
	if not near then return nil end
	-- (Only once the benefits are gone: while they last, however little is left, there is no row.)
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

-- Cooking aboard

local function Known(recipe)
	return recipe.auto or C_SpellBook.IsSpellKnown(recipe.spell)
end

-- What the bags can cook that still raises the skill: { recipe, count, points }, or nil. A batch begun stays
-- however few points the rest is worth, until it's cooked.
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

-- A fire can be built: a campfire kit in the bags, or what the first one is made of (its recipe comes with
-- the skill).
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
	if not Shy.Way.Riding() then return nil end
	-- (Cooking already: a fire burns, whatever is left to build one.)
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
		hint = "Open the recipe",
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

-- The auras change often: the errands are fitted again only when what they say for these rows differs from
-- what the rows were last made from (Fire keeps that). The stops and the guide read none of it: they stand.
-- (The bags are the route's own to hear, ShyQuest.lua, cooking aboard among its errands.)
local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_AURA", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", Shy.Clocked("camp: your auras and casts looked at", function(_, event, _, _, spell)
	if not ns.char then return end
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		-- One cooked: a batch of it is begun. (The bags tell the row how many are left.)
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
		T.db.camp.on = not T.db.camp.on
		ns.Apply()
	end):SetDetail("by a fire, or aboard a ship")
end)

if R and R.AddErrand then
	R.AddErrand("camp", Fire, "Sitting by campfires")
	R.AddErrand("cook", Aboard, "Cooking aboard ship")
end
