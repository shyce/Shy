-- The dungeons step of character setup (Shy.Setup): which dungeons the guide may ask about.
-- A dungeon's steps lead only once you add it (the question in Run.lua) or run it.
-- T.db.guide.dungeonPlan:
--   "ready"    dungeons at your level, plus the ticked ones at any level
--   "ticked"   only the ticked ones
--   "never"    none
-- Below that, a card for every dungeon and raid in Shy.Instances. Only those with guide steps for this faction
-- (ns.Detours, matched by instance map) can be ticked.
-- The picks are profile settings. If setup changes the profile, they wait for the reload (Shy.Setup.Wait, Later).

local _, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors

local Dungeons = {}
ns.Dungeons = Dungeons

-- `say` must fit one line of a tile.
local WAYS = {
	{ value = "ready", name = "At my level", glyph = "up", say = "Asked about each at its level, and any you tick" },
	{ value = "ticked", name = "The ones I pick", glyph = "star", say = "Asked only about the ones you tick below" },
	{ value = "never", name = "None", glyph = "go", say = "Never asked about a dungeon" },
}
local TILE_H, GAP, BREAK = 58, 8, 10   -- tile height, gap between tiles and cards, gap between sections
local PER = 4                          -- cards per row
local CAPTION = 18

-- Every entry of Shy.Instances.List: { map, name, kind ("dungeon" | "raid"), low, high, players, file, cut },
-- plus `dungeon`, its entry in ns.Detours. No `dungeon`: no guide steps for this faction.
local instances
function Dungeons.Instances()
	if instances then return instances end
	instances = {}
	local guided = {}
	for _, dungeon in ipairs(ns.Detours()) do
		if dungeon.map then guided[dungeon.map] = dungeon end
	end
	for _, shared in ipairs(Shy.Instances and Shy.Instances.List() or {}) do
		local one = { map = shared.map, name = shared.name, kind = shared.kind, low = shared.low, high = shared.high,
			players = shared.players, file = shared.file, cut = shared.cut, dungeon = guided[shared.map] }
		if one.dungeon then one.name = one.dungeon.name end
		instances[#instances + 1] = one
	end
	return instances
end
-- ns.Detours changes with the guides.
ns.OnApply(function() instances = nil end)

-- The levels as text (with the group size for a raid), and the lowest one.
local function Levels(one)
	local low, high = one.low, one.high
	if one.dungeon then low, high = ns.DungeonRange(one.dungeon) end
	local levels = high > 0 and high ~= low and (low .. "-" .. high) or tostring(low)
	if one.kind == "raid" and one.players > 0 then levels = levels .. "  \194\183  " .. one.players .. " players" end
	return levels, low
end

-- One instance's card. Refresh(p) shows setup's plan, or the live settings when p is nil.
function Dungeons.Card(parent, width, one, onClick)
	local b = Shy.Instances.Card(parent, width, one)
	b.dungeon = one.dungeon

	-- why: the word after the levels. dimmed: the card can't be clicked.
	function b:Paint(on, why, dimmed)
		local levels = Levels(one)
		self:Say(why and (levels .. "  \194\183  " .. why) or levels)
		self:Lit(on, dimmed)
	end
	function b:Refresh(p)
		local way = p and p.plan or T.db.guide.dungeonPlan
		local dungeon = one.dungeon
		if not dungeon then
			self:Paint(false, "no guide yet", true)
			return
		end
		local ticked = p and p.ticked[dungeon.short] or (not p and T.db.guide.dungeons[dungeon.short] == true)
		if way == "never" then
			self:Paint(false, nil, true)
		elseif ticked then
			self:Paint(true, "in your guide", false)
		elseif way == "ready" then
			local _, low = Levels(one)
			if ns.DungeonReady(dungeon) then
				self:Paint(true, "at your level", false)
			elseif UnitLevel("player") < low then
				self:Paint(false, "from level " .. low, false)
			else
				self:Paint(false, "outgrown", false)
			end
		else
			self:Paint(false, nil, false)
		end
	end
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onClick(one.dungeon)
	end)
	b:SetScript("OnEnter", function(self)
		self.hover = true
		UI.SetBorder(self, C.hot)
		local words
		if not one.dungeon then
			words = "No guide steps for it yet. They'll come in a later update."
		else
			words = ("Adds its quests to your guide, with where to pick them up, what to do inside and where to turn them in. Click to %s."):format(
				self.on and "take it out" or "keep it in at any level")
		end
		UI.Tip(self, one.name, words, { side = "RIGHT" })
	end)
	b:SetScript("OnLeave", function(self)
		self.hover = false
		UI.SetBorder(self, self.on and C.hot or C.border)
		UI.TipHide(self)
	end)
	return b
end

-- Always read plan.dungeons through P(). Setup makes a new one each time it opens, but keeps this page.
local function Page(parent, width, plan)
	local f = CreateFrame("Frame", nil, parent)
	local function P() return plan.dungeons end
	local each = (width - 2 * GAP) / #WAYS
	local ways = {}
	for i, way in ipairs(WAYS) do
		local tile = Shy.Setup.Tile(f, each, nil, way.name, function()
			local p = P()
			p.plan, p.touched = way.value, true
			f:Refresh()
		end, TILE_H)
		Shy.Hover.Glyph(tile.glyph, way.glyph)
		tile.say:SetText(way.say)
		tile:SetPoint("TOPLEFT", (i - 1) * (each + GAP), 0)
		tile.value = way.value
		ways[i] = tile
	end
	local y = TILE_H + BREAK
	local cardW = math.floor((width - (PER - 1) * GAP) / PER)
	local cardH = math.floor(cardW / 2 + 0.5)
	local cards = {}
	local function Tick(d)
		local p = P()
		p.ticked[d.short] = not p.ticked[d.short] or nil
		p.touched = true
		f:Refresh()
	end
	for _, kind in ipairs({ { "dungeon", "DUNGEONS" }, { "raid", "RAIDS" } }) do
		local count = 0
		for _, one in ipairs(Dungeons.Instances()) do
			if one.kind == kind[1] then
				if count == 0 then
					local caption = UI.Text(f, kind[2], UI.TYPE.note, true, C.dim)
					caption:SetPoint("TOPLEFT", 0, -y)
					y = y + CAPTION
				end
				local card = Dungeons.Card(f, cardW, one, Tick)
				card:SetPoint("TOPLEFT", (count % PER) * (cardW + GAP), -y - math.floor(count / PER) * (cardH + GAP))
				cards[#cards + 1] = card
				count = count + 1
			end
		end
		if count > 0 then y = y + math.ceil(count / PER) * (cardH + GAP) - GAP + BREAK end
	end
	f:SetSize(width, y - BREAK)
	f.ways, f.cards = ways, cards

	function f:Refresh()
		local p = P()
		for _, tile in ipairs(ways) do
			tile:Paint(tile.value == p.plan, tile.value == "ready" and "recommended" or false, false, C.good)
		end
		for _, card in ipairs(cards) do card:Refresh(p) end
	end
	f:Refresh()
	return f
end

-- "ticked" with nothing ticked is the default, so nothing was chosen yet: recommend "ready".
local function Plan(plan)
	local db = T.db.guide
	local ticked = {}
	for short, on in pairs(db.dungeons or {}) do
		if on == true then ticked[short] = true end
	end
	local way = db.dungeonPlan
	if way == "ticked" and next(ticked) == nil then way = "ready" end
	plan.dungeons = { plan = way, ticked = ticked, touched = false }
end

-- Batched so the guide is planned again only once.
local function Apply(answers)
	local S = Shy.Settings
	if ns.TellDungeons then ns.TellDungeons() end
	S.Batch(function()
		if answers.plan then S.Change("Quest", "guide.dungeonPlan", answers.plan) end
		if answers.ticked then
			for _, dungeon in ipairs(ns.Detours()) do
				local on = answers.ticked[dungeon.short] == true
				S.Change("Quest", "dungeon." .. dungeon.short, on)
				if on then ns.Unsnooze(dungeon.short) end   -- also when it was ticked already
			end
		end
	end)
end

-- Needs the quest window with leveling help (Zone or Guide). Without it, setup leaves the dungeon settings alone.
local function Offered()
	return ns.Routed() and ns.Levelling()
end

local function Run(plan)
	if not Offered() then return false end
	local p, act = plan.dungeons, Shy.Setup.Act(plan)
	-- Joining a profile keeps its dungeons unless the page was touched.
	if act == "use" and not p.touched then return false end
	local answers = { plan = p.plan, ticked = p.ticked }
	if act == "stay" then Apply(answers) else Shy.Setup.Wait("dungeons", answers) end
	return false
end

Dungeons.Step = {
	id = "dungeons", order = 24, title = "Dungeons",
	offered = Offered,
	ask = function() return ("Pick the dungeons you'll run, %s"):format(UnitName("player")) end,
	lead = "Your guide adds their quests, with where to pick them up, what to do inside and where to turn them in.",
	brief = function(plan)
		local p = plan.dungeons
		if p.plan == "never" then return "None" end
		if p.plan == "ready" then return "At your level" end
		local n = 0
		for _, dungeon in ipairs(ns.Detours()) do
			if p.ticked[dungeon.short] then n = n + 1 end
		end
		return n == 0 and "None ticked" or n == 1 and "1 dungeon" or (n .. " dungeons")
	end,
	Plan = Plan,
	Build = Page,
	Run = Run,
	Later = Apply,
}
if Shy.Setup then Shy.Setup.Step(Dungeons.Step) end
