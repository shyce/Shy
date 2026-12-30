-- Shy.Build: the leveling builds of your class (Data/Builds.lua), which one your talents match, and the one you picked.
--
-- "Followed" is the build the talent suggestions use: your pick, or the best match if you haven't picked. "Played" is
-- the one your keys, role and gear use: the followed build while your talents still fit it, or the best match.
--
--   Shy.Build.Played()     { id, name, role, goal, tab }, or nil for a class without builds
--   Shy.Build.Followed()   the entry in Data/Builds.lua, or nil
--   Shy.Build.Picked()     the id you picked, or nil
--   Shy.Build.Choose(id)   saves a pick; nil goes back to the best match
--   Shy.Build.Pick(id)     Choose, plus the cooldown manager layout and its reload prompt
--   Shy.Build.Spent()      talent points spent. At 0, Played is only a default
--   Shy.Build.Specs()      each talent group (dual spec): { { group, active, build, spent } }, build as from Played.
--                          nil before the game has talent data
--   Shy.Build.Planned(plan)   the build picked in a setup plan, as from Played, or nil
--   Shy.Build.Now()        everything read from the talents, or nil before the game has the data:
--                            unspent, spent, earned     talent points
--                            build, played, fits        followed, played and best match
--                            chosen                     true if the followed build is your pick
--                            off, offs[id]              points outside the followed build, and outside each one
--                            strayed                    off is more than STRAYED
--                            next, plan                 the next talent to buy, and the next few:
--                                                       { node, name, icon, tab, row, rank, ranks, count }
--                            ended                      every talent of the build is bought
--                            want[node], over[node]     the followed build's ranks there, and yours beyond that
--                            name, why, note            the followed build's words
--                            tree, treeIcon, group      its tab
--                            config, treeID             for C_Traits calls
--   Shy.Build.Stale()      makes the next call read the talents again. Call it right after buying one
--   Shy.Build.Class()      this class's data: { tree, tabs, icons, nodes, builds }, or nil
--   Shy.Build.Find(id)     a build of this class, or nil
--   Shy.Build.Builds()     for a picker: { { build, tag, on, reset } }. reset: your talents don't fit it
--   Shy.Build.Tabs()       the three talent tabs: { { name, icon }, ... }, or nil until the game has them
--   Shy.Build.Icon(build)  its tab's icon, available before Tabs
--   Shy.Build.Lineup(id)   writes the cooldown manager layout for a build. True if it will show after a reload
--   Shy.Build.Over(want, have)   ranks beyond the build's
--   Shy.Build.OverSays(name, want, have, reset)   tooltip lines for such a talent: { { text, color }, ... }.
--                          reset: the window has a Reset button
--   Shy.Build.OverRing(parent, out)   the red frame around such a talent, `out` pixels outside `parent`
--
-- Bus: SHY_BUILD when the played build changes, and SHY_BUILD "picked" on every pick.
--
-- C_Traits has no data until the spellbook is first read (SHY_SPELLS) or a trait event has fired.

local P = Shy.Profiles

local B = {}
Shy.Build = B

B.STRAYED = 5                -- with more points than this outside a build, your talents don't fit it
B.AHEAD = 3                  -- talents listed after the next one

local ready = false          -- spell or trait data has loaded
local stale = true
local state                  -- what Now returns
local specs                  -- what Specs returns, or nil to read again
local names = {}             -- node -> { name, icon }
local tabs
local counts = {}            -- build -> { [node] = ranks }
local told                   -- the played build's id at the last SHY_BUILD

function B.Class()
	local all = Shy.TalentBuilds
	local class = UnitClassBase("player")
	return all and class and all[class] or nil
end

function B.Find(id)
	local spec = B.Class()
	for _, build in ipairs(spec and spec.builds or {}) do
		if build.id == id then return build end
	end
end

-- Your picks, by character.
local function Picks()
	local db = ShyCoreDB
	db.builds = db.builds or {}
	return db.builds
end

function B.Picked()
	local id = Picks()[P.Character()]
	return B.Find(id) and id or nil
end

-- Returns { [node] = ranks }. `order` lists a node once per rank.
local function Counts(build)
	local most = counts[build]
	if most then return most end
	most = {}
	for _, node in ipairs(build.order) do most[node] = (most[node] or 0) + 1 end
	counts[build] = most
	return most
end

-- Returns a talent's name and icon, or nil while the game hasn't loaded them. An empty override is "" or 0, not nil.
local function Named(config, node)
	local known = names[node]
	if known then return known[1], known[2] end
	local at = C_Traits.GetNodeInfo(config, node)
	local entry = at and ((at.activeEntry and at.activeEntry.entryID) or (at.entryIDs and at.entryIDs[1]))
	local info = entry and C_Traits.GetEntryInfo(config, entry)
	local talent = info and info.definitionID and C_Traits.GetDefinitionInfo(info.definitionID)
	if not talent then return nil end
	local spell = talent.spellID
	local name = (talent.overrideName ~= "" and talent.overrideName) or (spell and C_Spell.GetSpellName(spell))
	local icon = (talent.overrideIcon ~= 0 and talent.overrideIcon) or (spell and C_Spell.GetSpellTexture(spell))
	if not name or name == "" then return nil end
	names[node] = { name, icon }
	return name, icon
end

function B.Icon(build)
	local spec = build and B.Class()
	return spec and spec.icons and spec.icons[build.tab] or nil
end

function B.Tabs()
	if tabs then return tabs end
	local spec = B.Class()
	if not spec then return nil end
	local out = {}
	for _, shown in ipairs(C_Traits.GetGroupDisplayInfoByTreeID(spec.tree) or {}) do
		for index, group in ipairs(spec.tabs) do
			if shown.groupID == group then out[index] = { name = shown.displayName, icon = shown.icon } end
		end
	end
	if not (out[1] and out[2] and out[3]) then return nil end
	tabs = out
	return out
end

-- One entry of `plan`. have: ranks bought. count: points to spend here in a row. ranks: the game's maximum, or nil
-- to use the data's. The tab's name and icon are used until the talent's have loaded.
local function Entry(spec, config, node, have, count, ranks)
	local name, icon = Named(config, node)
	local about = spec.nodes[node]
	local tab = B.Tabs()[about[1]]
	return { node = node, name = name or tab.name, icon = icon or tab.icon, tab = tab.name, row = about[2],
		rank = have + 1, ranks = ranks or about[3], count = count }
end

-- Reads the talent tree into `state`, or leaves it nil.
local function Work()
	stale, state = false, nil
	local spec = B.Class()
	if not spec then return end
	local config = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(C_SpecializationInfo.GetActiveSpecGroup())
	local info = config and C_Traits.GetConfigInfo(config)
	if not info then
		stale = true         -- not loaded yet, so try again next time
		return
	end
	-- The builds were written for another tree.
	if info.treeIDs[1] ~= spec.tree or not B.Tabs() then return end
	local purse = C_Traits.GetTreeCurrencyInfo(config, spec.tree, false)[1]
	if not purse or issecretvalue(purse.quantity) then return end
	local unspent = purse.quantity

	-- By node: ranks bought, whether a rank can be bought now, and the maximum. Where the game and the data disagree
	-- on a talent, the game's numbers are used.
	local have, can, most, spent = {}, {}, {}, 0
	local telling = false        -- canPurchaseRank is true for at least one node
	for _, node in ipairs(C_Traits.GetTreeNodes(spec.tree) or {}) do
		local at = C_Traits.GetNodeInfo(config, node)
		local ranks = at and at.ranksPurchased or 0
		if issecretvalue(ranks) then return end
		have[node], can[node] = ranks, at ~= nil and at.canPurchaseRank == true
		if at and at.ID ~= 0 and type(at.maxRanks) == "number" and at.maxRanks > 0 then most[node] = at.maxRanks end
		telling = telling or can[node]
		spent = spent + ranks
	end
	for node in pairs(spec.nodes) do
		have[node] = have[node] or 0
	end

	-- The followed build is your pick, or the best match. The first wins a tie, so with nothing bought that's the
	-- class's first build, for questing alone.
	local offs, build, fits = {}, nil, nil
	local picked = B.Picked()
	for _, one in ipairs(spec.builds) do
		local most, off = Counts(one), 0
		for node, ranks in pairs(have) do
			if ranks > (most[node] or 0) then off = off + ranks - (most[node] or 0) end
		end
		offs[one.id] = off
		if one.id == picked then build = one end
		if not fits or off < offs[fits.id] then fits = one end
	end
	local chosen = build ~= nil
	build = build or fits
	local off = offs[build.id]
	local played = (spent == 0 or off <= B.STRAYED) and build or fits

	-- The next few talents to buy, in the build's order. The first should be purchasable. If the game says it isn't, the
	-- first one it does allow (`lead`) moves to the front. If no node is purchasable at all, that flag isn't trusted.
	-- `waiting`: a name hasn't loaded, so the tree is read again next time.
	local lead
	if unspent > 0 and telling then
		local seen = {}
		for _, node in ipairs(build.order) do
			seen[node] = (seen[node] or 0) + 1
			if seen[node] > have[node] and can[node] then
				lead = node
				break
			end
		end
	end
	local plan, count, left, waiting = {}, {}, 0, false
	for _, node in ipairs(build.order) do
		count[node] = (count[node] or 0) + 1
		if count[node] > have[node] then
			left = left + 1
			local last = plan[#plan]
			if last and last.node == node and #plan <= B.AHEAD + 1 and not plan.full then
				last.count = last.count + 1
			elseif plan.full then
				-- Only counted in `left`.
			elseif #plan <= B.AHEAD then
				if not Named(config, node) then waiting = true end
				plan[#plan + 1] = Entry(spec, config, node, have[node], 1, most[node])
			else
				plan.full = true
			end
		end
	end
	plan.full = nil
	if lead and plan[1] and plan[1].node ~= lead then
		for i = 2, #plan do
			if plan[i].node == lead then
				table.insert(plan, 1, table.remove(plan, i))
				break
			end
		end
	end

	local want, over = Counts(build), {}
	for node, ranks in pairs(have) do
		if ranks > (want[node] or 0) then over[node] = ranks - (want[node] or 0) end
	end

	local tree = B.Tabs()[build.tab]
	state = {
		unspent = unspent, spent = spent, earned = spent + unspent, off = off, offs = offs,
		build = build, played = played, fits = fits, chosen = chosen, name = build.name, why = build.why, note = build.note,
		tree = tree.name, treeIcon = tree.icon,
		config = config, treeID = spec.tree, group = spec.tabs[build.tab],
		next = plan[1], plan = plan,
		ended = left == 0,
		strayed = off > B.STRAYED,
		want = want, over = over,
	}
	if waiting then stale = true end
end

function B.Now()
	if not ready then return nil end
	if stale then Work() end
	return state
end

function B.Stale()
	stale, specs = true, nil
end

-- Talents with more ranks than your build has there. Every talent window marks them with these.
function B.Over(want, have)
	return math.max(0, (have or 0) - (want or 0))
end

function B.OverSays(name, want, have, reset)
	local C = Shy.UI.colors
	local over = B.Over(want, have)
	if over == 0 then return {} end
	local first = (want or 0) == 0 and ("%s doesn't take this."):format(name)
		or ("%s takes %d of your %d ranks."):format(name, want, have)
	local point = over == 1 and "the point" or ("the %d points"):format(over)
	local second = reset and ("Reset frees %s. Then follow the numbers."):format(point)
		or ("Reset your talents to move %s."):format(point)
	return { { text = first, color = C.bad }, { text = second, color = C.dim } }
end

function B.OverRing(parent, out)
	local Skin = Shy.Skin
	local slice = Skin.FRAME_SLICE
	local ring = parent:CreateTexture(nil, "OVERLAY")
	ring:SetTexture(Skin.FRAME)
	ring:SetTextureSliceMargins(slice, slice, slice, slice)
	ring:SetPoint("TOPLEFT", -out, out)
	ring:SetPoint("BOTTOMRIGHT", out, -out)
	Shy.UI.Tint(ring, Shy.UI.colors.bad)
	return ring
end

function B.Followed()
	local now = B.Now()
	if now then return now.build end
	local spec = B.Class()
	if not spec then return nil end
	return B.Find(B.Picked()) or spec.builds[1]
end

local function Plain(build)
	if build then return { id = build.id, name = build.name, role = build.role, goal = build.goal, tab = build.tab } end
end

function B.Played()
	local now = B.Now()
	return Plain(now and now.played or B.Followed())
end

-- For a talent group you aren't in: its best matching build and the points spent, or nil if it can't be read.
local function SpecRead(spec, group)
	local config = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(group)
	local info = config and C_Traits.GetConfigInfo(config)
	if not info or info.treeIDs[1] ~= spec.tree then return nil end
	local have, spent = {}, 0
	for _, node in ipairs(C_Traits.GetTreeNodes(spec.tree) or {}) do
		local at = C_Traits.GetNodeInfo(config, node)
		local ranks = at and at.ranksPurchased or 0
		if issecretvalue(ranks) then return nil end
		have[node], spent = ranks, spent + ranks
	end
	local fits, least
	for _, one in ipairs(spec.builds) do
		local most, off = Counts(one), 0
		for node, ranks in pairs(have) do
			if ranks > (most[node] or 0) then off = off + ranks - (most[node] or 0) end
		end
		if not least or off < least then fits, least = one, off end
	end
	return fits, spent
end
function B.Specs()
	if not ready then return nil end
	if specs then return specs end
	local spec = B.Class()
	if not spec then return nil end
	local active = C_SpecializationInfo.GetActiveSpecGroup()
	local out = {}
	for group = 1, math.max(1, GetNumSpecGroups()) do
		if group == active then
			out[#out + 1] = { group = group, active = true, build = B.Played(), spent = B.Spent() }
		else
			local fits, spent = SpecRead(spec, group)
			if not fits then return nil end
			out[#out + 1] = { group = group, active = false, build = Plain(fits), spent = spent }
		end
	end
	specs = out
	return out
end

function B.Spent()
	local now = B.Now()
	return now and now.spent or 0
end

-- Lets setup's other steps use the pick (a healer's layout, say) before setup saves it.
function B.Planned(plan)
	return Plain(B.Find(plan and plan.talents and plan.talents.build))
end

-- Fires SHY_BUILD if the played build changed, or always when `why` ("picked") is given.
local function Tell(why)
	local played = B.Played()
	local id = played and played.id
	if why or id ~= told then
		told = id
		Shy:Fire("SHY_BUILD", why)
	end
end

function B.Choose(id)
	Picks()[P.Character()] = B.Find(id) and id or nil
	stale, specs = true, nil
	Tell("picked")
end

-- Talent and spellbook events come in bursts, so check once after them.
local looking = false
local Look = Shy.Clocked("ShyCore build", function()
	looking = false
	Tell()
	if Shy.Lineup then Shy.Lineup.Refresh() end
end)
local function Changed()
	ready, stale, specs = true, true, nil
	if looking then return end
	looking = true
	C_Timer.After(0.3, Look)
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "TRAIT_CONFIG_LIST_UPDATED", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED",
	"TRAIT_TREE_CURRENCY_INFO_UPDATED", "TRAIT_NODE_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "ACTIVE_COMBAT_CONFIG_CHANGED",
	"PLAYER_LEVEL_UP" }) do
	events:RegisterEvent(event)
end
events:SetScript("OnEvent", Changed)
Shy:On("SHY_SPELLS", Changed)

---------------------------------------------------------------------------
-- Picking a build
---------------------------------------------------------------------------

local UI = Shy.UI
local C = UI.colors

-- first: it's the class's first build.
local function Tag(build, first)
	if first then return "recommended" end
	if build.goal == "pvp" then return "PvP" end
	if build.goal ~= "dungeon" then return "questing" end
	return build.role == "healer" and "dungeon healer" or build.role == "tank" and "dungeon tank" or "dungeons"
end

function B.Builds()
	local spec, now, current = B.Class(), B.Now(), B.Followed()
	local out = {}
	for index, build in ipairs(spec and spec.builds or {}) do
		out[index] = { build = build, tag = Tag(build, index == 1), on = build == current,
			reset = now ~= nil and now.offs[build.id] > B.STRAYED }
	end
	return out
end

function B.Lineup(id)
	local lineup = Shy.Lineup
	if not (lineup and lineup.Has(id)) then return false end
	local one = B.Find(id)
	local ok, why = lineup.Write(id, one and one.name)
	if not ok then Shy.core:Print(why) end
	-- A cooldown layout you made stays in use, so there's nothing to reload for.
	if ok and why == "kept" then
		Shy.core:Print("your own cooldown layout stays. You can pick the one for your build in the game's Cooldown Settings.")
		return false
	end
	return ok
end

local RELOAD = "Your cooldown manager is laid out for your build. Reload to see it."

function B.Pick(id)
	B.Choose(id)
	Shy.Settings.Refresh()
	if B.Lineup(id) then Shy.Reload(RELOAD) end
end
B.RELOAD = RELOAD

Shy.core:Settings({
	{ section = "Talents", shown = function() return #B.Builds() >= 2 end },
	{ id = "build", label = "Leveling build", words = "spec talents build", shown = function() return #B.Builds() >= 2 end,
		-- What you'd get without a pick, so the row only shows as changed when you picked something else.
		default = function()
			local now, spec = B.Now(), B.Class()
			local build = now and now.fits or spec and spec.builds[1]
			return build and build.id
		end,
		items = function()
			local items = {}
			for index, one in ipairs(B.Builds()) do
				items[index] = { value = one.build.id, text = ("%s  (%s)"):format(one.build.name, one.tag) }
			end
			return items
		end,
		get = function()
			local build = B.Followed()
			return build and build.id
		end,
		set = function(v) B.Pick(v) end,
		desc = "Your keys, role and gear advice go by it. If your talents don't fit, a class trainer can reset them." },
})

-- The class's builds as tiles to click. With a setup plan the pick is kept in plan.talents until setup finishes.
-- Without one (the /shy window's Play room) a click picks the build right away.
--   opts.at        build them over several frames (UI.InTurns)
--   opts.slim      flat tiles: icon, name and role, with the reason in the tooltip
-- TILE is a tile's height (two lines of reason, two of caution), LEAST its minimum width.
local TILE, GAP, LEAST = 96, 8, 150

local RESET = "Needs a talent reset at your trainer."
-- With dual spec, marks the build of each talent group.
local SPECS = { active = "Active spec", other = "Other spec", both = "Both specs" }
-- Role -> its atlas and name.
local ROLE = { damage = { "roleicon-tiny-dps", "Damage" }, healer = { "roleicon-tiny-healer", "Healer" },
	tank = { "roleicon-tiny-tank", "Tank" } }

function B.Tiles(parent, width, plan, opts)
	opts = opts or {}
	local spec = B.Class()
	local builds = spec and spec.builds or {}
	-- Four to a row at most, in even rows: five are laid out as three and two, not four and one.
	local most = math.max(1, math.min(4, math.floor((width + GAP) / (LEAST + GAP))))
	local per = math.max(1, math.ceil(#builds / math.ceil(#builds / most)))
	local each = (width - (per - 1) * GAP) / per
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, math.ceil(#builds / per) * (TILE + GAP) - GAP)
	local function Held()
		if plan then return plan.talents and plan.talents.build end
		local build = B.Followed()
		return build and build.id
	end
	f.tiles = {}
	local function Make(index, build)
		local tile = Shy.Setup.Tile(f, each, nil, build.name, function()
			if plan then
				plan.talents = plan.talents or {}
				plan.talents.build, plan.talents.picked = build.id, true
				if Shy.Setup.Follow then Shy.Setup.Follow(plan) end
			else
				B.Pick(build.id)
			end
			f:Refresh()
		end, TILE, true, not opts.slim)
		local role = ROLE[build.role]
		if opts.slim then
			tile:HookScript("OnEnter", function(self) UI.Tip(self, build.name, build.why) end)
			tile:HookScript("OnLeave", function(self) UI.TipHide(self) end)
		else
			tile.say:SetText(build.why)
			if role and tile.SetKind then tile:SetKind(role[1], role[2]) end
		end
		f.tiles[index] = tile
	end
	-- Places the tiles once all are made, each as tall as the tallest needs. A short last row is centered. Returns the
	-- frame's height.
	local function Lay()
		if #f.tiles < #builds then return f:GetHeight() end
		local tall = opts.slim and 0 or TILE
		for _, tile in ipairs(f.tiles) do
			if opts.slim then
				tall = math.max(tall, tile:Wide(each))
			elseif tile.Fit then
				tall = math.max(tall, tile:Fit())
			end
		end
		local last = #f.tiles - (math.ceil(#f.tiles / per) - 1) * per
		for index, tile in ipairs(f.tiles) do
			local row = math.floor((index - 1) / per)
			local inset = row == math.ceil(#f.tiles / per) - 1 and math.floor((per - last) * (each + GAP) / 2) or 0
			tile:SetHeight(tall)
			tile:ClearAllPoints()
			tile:SetPoint("TOPLEFT", inset + ((index - 1) % per) * (each + GAP), -row * (tall + GAP))
		end
		local high = math.ceil(#builds / per) * (tall + GAP) - GAP
		f:SetHeight(high)
		return high
	end
	function f:Refresh()
		local held = Held()
		-- Outside setup, dual spec shows which builds your two groups play, in place of the tag.
		local active, other
		local specs = not plan and B.Specs()
		if specs and #specs > 1 then
			for _, one in ipairs(specs) do
				if one.build and one.active then active = one.build.id end
				if one.build and not one.active then other = one.build.id end
			end
		end
		for index, one in ipairs(B.Builds()) do
			local tile = self.tiles[index]
			if tile then
				tile:SetIcon(B.Icon(one.build))
				local note = one.build.note
				if one.reset then note = RESET .. (note and ("\n" .. note) or "") end
				tile.note:SetText(note or "")
				local id = one.build.id
				local tag, color = one.tag, index == 1 and C.hot or nil
				if id == active and id == other then
					tag, color = SPECS.both, C.hot
				elseif id == active then
					tag, color = SPECS.active, C.hot
				elseif id == other then
					tag, color = SPECS.other, C.good
				end
				if opts.slim then
					local role = ROLE[one.build.role]
					local spec = (id == active or id == other) and UI.Wrap(color, tag) or nil
					tile.say:SetText((role and role[2] or "") .. (spec and ((role and ", " or "") .. spec) or ""))
					tile:Paint(id == held, false)
				else
					tile:Paint(id == held, tag, false, color)
				end
			end
		end
		Lay()
	end
	-- One tile per UI.InTurns piece. They sit side by side, so only the last reports a height, for all of them.
	local pieces = {}
	for index, build in ipairs(builds) do
		local whole = index == #builds
		pieces[index] = { h = whole and f:GetHeight() or 0, make = function(_, later)
			Make(index, build)
			if not whole then return 0 end
			-- The room has already refreshed this frame once (readAt), so do it again. Refresh calls Lay.
			if later and f.readAt then
				f:Refresh()
				return f:GetHeight()
			end
			return Lay()
		end }
	end
	f.turns = UI.InTurns(f, pieces, opts.at, Shy.Hub and Shy.Hub.Grew)
	return f
end

local function Picked(plan)
	for _, one in ipairs(B.Builds()) do
		if one.build.id == plan.talents.build then return one.build end
	end
end

-- Setup's step for the build. It comes early because the layout, keys and gear advice depend on it. It isn't one of
-- the guided pages: you open it from the rail, under Play.
B.Step = {
	id = "talents", order = 12, title = "Play as",
	ask = "What do you want to play?",
	brief = function(plan)
		local build = Picked(plan)
		return build and build.name
	end,
	-- Whether you've spent a point or picked here. Before that the build is only a default, and Run doesn't save it.
	told = function(plan) return B.Spent() > 0 or (plan.talents ~= nil and plan.talents.picked == true) end,
	-- Talent points start at level 10, or earlier with the account's Talented bonus, which ShyQuest reads.
	lead = function()
		local quest = Shy.addons.Quest
		local from = quest and quest.TalentsFrom and quest:TalentsFrom() or 10
		if UnitLevel("player") >= from then return "Your layout, keys and gear advice go by it. You can change it any time in /shy." end
		return ("Your layout, keys and gear advice go by it. Talent points start at level %d."):format(from)
	end,
	-- `picked` marks a choice made in this setup. It's kept when the plan is filled in again.
	Plan = function(plan)
		local was = plan.talents
		if was and was.picked and B.Find(was.build) then return end
		local build = B.Followed()
		plan.talents = { build = build and build.id }
	end,
	Build = function(parent, width, plan) return B.Tiles(parent, width, plan) end,
	-- Saves the pick through its settings row, even if that build is already followed. The row asks for the reload
	-- the cooldown manager needs.
	Run = function(plan)
		-- Nothing is picked for you if you skipped this and have no points spent.
		if not Picked(plan) or not B.Step.told(plan) then return false end
		plan.talents.picked = nil
		Shy.Settings.Set(Shy.Settings.Entry("Core", "build"), plan.talents.build)
		return false
	end,
}
if Shy.Setup then Shy.Setup.Step(B.Step) end

-- The same tiles in the /shy window's Play room. They refresh on show only if `stamp` moved since the last time.
if Shy.Setup and Shy.HubSection then
	local read = { stamp = 1 }
	local function Stale() read.stamp = read.stamp + 1 end
	events:HookScript("OnEvent", Stale)
	for _, word in ipairs({ "SHY_SPELLS", "SHY_BUILD", "SHY_THEME", "SHY_FONT" }) do Shy:On(word, Stale) end
	-- The heading shows the followed build's name and an icon for each build while folded.
	Shy.HubSection("play", function(page, top)
		local builds = B.Builds()
		if #builds < 2 then return nil end
		local head, holder = Shy.HubFold(page, top, "What you play", { open = true })
		if Shy.HubTurn then Shy.HubTurn() end
		local section = B.Tiles(holder, page.width, nil,
			{ slim = true, at = { page = page, gap = (top == page.origin and 2 or 18) + head:GetHeight() + Shy.UI.FOLD_HEAD.under } })
		head:Hold(section)
		local function Say()
			builds = B.Builds()
			local said
			for i, entry in ipairs(builds) do
				local t = head:Mark(i)
				t:SetTexture(B.Icon(entry.build) or 134400)   -- question mark
				t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				if entry.on then said = entry.build.name end
			end
			head:Lay(head.open, said or "", #builds)
			for i, entry in ipairs(builds) do head:Light(i, entry.on) end
		end
		if Shy.HubTurn then Shy.HubTurn() end
		Say()
		return holder, function()
			if section.readAt == read.stamp then return end
			section.readAt = read.stamp
			Say()
			section:Refresh()
		end
	end, 5)
end
