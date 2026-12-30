-- Talent suggestions. With a point to spend, a row on the card names the next talent of the leveling build
-- (Shy.Build in ShyCore), and the game's talent window marks the next few.
--   The build is the one the player picked, or else the one their talents fit best. With more than STRAYED points
--     outside it, the row says so instead of naming a talent.
--   Points are only spent from the row's menu (Spec.Learn).
--   The game's talent window must be opened by a secure click on TalentMicroButton (Spec.KeyOver). Opening it from
--     addon code taints it and the spellbook in the same frame, and spells clicked there are blocked.
--   The marks are our frames on top of the talent buttons. The game's glow is a field on its buttons, and
--     writing that would taint them. With ShySkin, its TalentBuild.lua draws the marks instead.

local ADDON, ns = ...
local T = ns.T
local R = ns.Route
local UI = Shy.UI
local C = UI.colors
local Build = Shy.Build

local Spec = {}
ns.Spec = Spec

T.defaults.spec = { on = true }

local LEAD_FOR = 30          -- seconds a new point keeps the row first, counted from the end of combat
local FIRST_FOR = 120        -- the same for the character's first point
local STRAYED = Build and Build.STRAYED or 5   -- with more points than this outside the build, stop naming talents
local AHEAD = Build and Build.AHEAD or 3       -- talents listed after the next one
local PIN = 20               -- size of a numbered pin
local RING = 5               -- how far the ring on the next talent sticks out
local OVER = 3               -- the same for the red ring on a talent with more ranks than the build wants
local PLACE = { "next", "2nd", "3rd", "4th" }    -- for tooltips. Needs AHEAD + 1 entries

-- Talents can't be read before the first spell or trait event. It has already come when this addon is turned on after
-- login.
local ready = Shy.Spells() > 0
local fresh                  -- a point just arrived: { span = seconds, calmAt = when combat was over }

-- { tree, tabs, from, nodes, builds } for the player's class, or nil.
local function Class()
	return Build and Build.Class() or nil
end

-- Saved per character, counted in talent points earned:
--   seen      at the last look, to notice a new one
--   skip      when the player chose "not now"
--   first     when the first point was announced
--   greeted   true once that was done
local function Mine()
	if not ns.char then return nil end
	local mine = ns.char.spec
	if not mine then
		mine = {}
		ns.char.spec = mine
	end
	-- The picked build used to be saved here. Move it to ShyCore.
	if mine.build ~= nil and Build then
		if Build.Picked() == nil then Build.Choose(mine.build) end
		mine.build = nil
	end
	return mine
end

local function Calm()
	return not InCombatLockdown() and not UnitAffectingCombat("player") and not UnitOnTaxi("player")
		and not UnitIsDeadOrGhost("player")
end

local function Points(count)
	return count == 1 and "1 point to spend" or ("%d points to spend"):format(count)
end

-- Shy.Build.Now, or nil while the talents can't be read. See ShyCore/Build.lua for its fields.
function Spec.Now()
	if not ready or not Build or not Mine() then return nil end
	return Build.Now()
end

-- Notices a new point, see Leads.
local function Fresh()
	local now, mine = Spec.Now(), Mine()
	if not now or not mine then return end
	if mine.seen and now.earned > mine.seen then fresh = { span = LEAD_FOR } end
	mine.seen = now.earned
	if now.unspent <= 0 then fresh = nil end
end

-- "x2 · row 3". The tree is named only when it isn't the build's main one.
local function Where(talent, tree)
	local where = talent.tab == tree and ("row %d"):format(talent.row) or ("%s, row %d"):format(talent.tab, talent.row)
	return talent.count > 1 and ("x%d  \194\183  %s"):format(talent.count, where) or where
end

-- In the talent window

local marks = {}             -- our frames on the talent buttons, in the order to take the talents
local flag                   -- "LEVELING BUILD" under the heading of the build's tree
local trouble                -- the last error from marking the window

-- The game's talent window while it's showing, or nil. The game loads it on first use.
local function Window()
	local spells = PlayerSpellsFrame
	local window = spells and spells.TalentsFrame
	return window and window:IsVisible() and window or nil
end

-- False while the window shows an inspected player, or the other spec of a dual spec.
local function Ours(window, now)
	return not window:IsInspecting() and window:GetConfigID() == now.config and window:GetTalentTreeID() == now.treeID
end

-- The nth red ring, for a talent with more ranks than the build wants.
local overs = {}
local function Over(n)
	local ring = overs[n]
	if ring then return ring end
	ring = CreateFrame("Frame", nil, UIParent)
	ring:Hide()
	ring.edge = Build.OverRing(ring, OVER)
	overs[n] = ring
	return ring
end

-- The numbered pin for a talent. The first one also has a pulsing ring.
local function Mark(index)
	local mark = marks[index]
	if mark then return mark end
	mark = CreateFrame("Frame", nil, UIParent)
	mark:Hide()
	if index == 1 then
		local slice = Shy.Skin.FRAME_SLICE
		local ring = mark:CreateTexture(nil, "ARTWORK")
		ring:SetTexture(Shy.Skin.FRAME)
		ring:SetTextureSliceMargins(slice, slice, slice, slice)
		ring:SetPoint("TOPLEFT", -RING, RING)
		ring:SetPoint("BOTTOMRIGHT", RING, -RING)
		-- Not the accent color, which already marks talents you have.
		UI.Tint(ring, ns.MARK.route)
		local breathe = ring:CreateAnimationGroup()
		breathe:SetLooping("BOUNCE")
		local fade = breathe:CreateAnimation("Alpha")
		fade:SetFromAlpha(1)
		fade:SetToAlpha(0.35)
		fade:SetDuration(0.8)
		fade:SetSmoothing("IN_OUT")
		mark.ring, mark.breathe = ring, breathe
	end
	mark.pin = ns.CreateMark(mark, PIN)
	mark.pin:SetPoint("CENTER", mark, "TOPLEFT", 2, -2)
	marks[index] = mark
	return mark
end

local function Flag()
	if flag then return flag end
	flag = CreateFrame("Frame", nil, UIParent)
	flag:SetSize(120, 12)
	flag.text = UI.Text(flag, "LEVELING BUILD", UI.TYPE.small, true, C.hot)
	flag.text:SetPoint("LEFT")
	return flag
end

-- Places every mark again. The window reuses its buttons and headings for other talents, so none can stay put.
local function Lay()
	for index = 1, AHEAD + 1 do
		if marks[index] then marks[index]:Hide() end
	end
	if flag then flag:Hide() end
	for _, ring in pairs(overs) do ring:Hide() end
	-- ShySkin marks the window itself while owns.talentMarks is set.
	local skin = Shy.addons.Skin
	if skin and skin.owns and skin.owns.talentMarks then return end
	local window = Window()
	local now = window and T.db.spec.on and Spec.Now() or nil
	if not now or not Ours(window, now) then return end
	for _, header in ipairs(window.treeHeaders or {}) do
		local shown = header.displayInfo
		if shown and shown.groupID == now.group then
			local f = Flag()
			f:SetParent(header)
			f:SetFrameLevel(header:GetFrameLevel() + 1)
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", header.Name, "BOTTOMLEFT", 0, -2)
			f:Show()
		end
	end
	if now.strayed then return end
	local n = 0
	for node in pairs(now.over or {}) do
		local button = window:GetTalentButtonByNodeID(node)
		if button then
			n = n + 1
			local ring = Over(n)
			ring:SetParent(button)
			ring:SetFrameLevel(button:GetFrameLevel() + 4)
			ring:ClearAllPoints()
			ring:SetAllPoints(button)
			ring:Show()
		end
	end
	-- The plan can name a talent twice. Only the first gets a mark.
	local worn = {}
	for index, talent in ipairs(now.plan) do
		local button = not worn[talent.node] and window:GetTalentButtonByNodeID(talent.node)
		worn[talent.node] = true
		if button then
			local mark = Mark(index)
			mark:SetParent(button)
			mark:SetFrameLevel(button:GetFrameLevel() + 5)
			mark:ClearAllPoints()
			mark:SetAllPoints(button)
			mark.pin:Set("step", index == 1, index)
			if mark.ring then
				local lit = now.unspent > 0
				mark.ring:SetShown(lit)
				-- Don't restart a pulse that's already playing.
				if not lit then mark.breathe:Stop() elseif not mark.breathe:IsPlaying() then mark.breathe:Play() end
			end
			mark:Show()
		end
	end
end

-- The index in now.plan and the talent of a button in the window, or nil.
local function Marked(window, now, button)
	if now.strayed then return nil end
	for index, talent in ipairs(now.plan) do
		if window:GetTalentButtonByNodeID(talent.node) == button then return index, talent end
	end
end

-- Adds a line to the tooltip of a marked talent.
local function Tell(button, tip)
	local skin = Shy.addons.Skin
	if skin and skin.owns and skin.owns.talentMarks then return end
	local window = Window()
	local now = window and T.db.spec.on and Spec.Now() or nil
	if not now or not Ours(window, now) then return end
	local node = not now.strayed and button.GetNodeID and button:GetNodeID()
	if node and now.over and now.over[node] then
		for _, line in ipairs(Build.OverSays(now.name, now.want[node] or 0, (now.want[node] or 0) + now.over[node])) do
			tip:AddLine(line.text, line.color[1], line.color[2], line.color[3], true)
		end
		tip:Show()
		return
	end
	local index, talent = Marked(window, now, button)
	if not index then return end
	local line = "Leveling build: " .. PLACE[index]
	if talent.count > 1 then line = ("%s, %d points"):format(line, talent.count) end
	tip:AddLine(line, C.hot[1], C.hot[2], C.hot[3])
	tip:Show()
end

-- Wraps an EventRegistry callback, dropping its first argument (the owner).
local function Guarded(fn)
	return function(_, ...)
		local ok, err = pcall(fn, ...)
		if ok then return end
		err = tostring(err)
		-- The window updates often, so report the same error only once.
		if err ~= trouble then geterrorhandler()(err) end
		trouble = err
	end
end
local Dress = Guarded(Lay)

EventRegistry:RegisterCallback("TalentFrameBase.ButtonsUpdated", Dress, Spec)
EventRegistry:RegisterCallback("PlayerSpellsFrame.TalentTab.Show", Dress, Spec)
EventRegistry:RegisterCallback("TalentDisplay.TooltipCreated", Guarded(Tell), Spec)
Shy:On("SHY_SKIN_OWNS", function(piece) if piece == "talentMarks" then Dress() end end)

-- For finding out why a talent isn't marked: what was read, as text.
function Spec.Report()
	local now = Spec.Now()
	local out = { ("Suggestions %s, talent data %s."):format(T.db.spec.on and "on" or "off", ready and "loaded" or "not loaded yet") }
	if not now then
		out[#out + 1] = "No reading of the tree: no builds for this class, another tree than theirs, or not loaded yet."
	else
		out[#out + 1] = ("Build %s (%s), %d of the class's."):format(now.name, now.chosen and "picked" or "fits the talents best", #Class().builds)
		out[#out + 1] = ("%d to spend, %d spent, %d outside the build%s. Tree %s (%d), config %s."):format(now.unspent, now.spent, now.off,
			now.strayed and " (strayed)" or "", now.tree, now.treeID, tostring(now.config))
	end
	local spells = PlayerSpellsFrame
	local window = spells and spells.TalentsFrame
	if not window then
		out[#out + 1] = "Talent window: not loaded yet. Open it once."
	else
		out[#out + 1] = ("Talent window: %s, config %s, tree %s%s."):format(window:IsVisible() and "showing" or "closed",
			tostring(window:GetConfigID()), tostring(window:GetTalentTreeID()), window:IsInspecting() and ", inspecting" or "")
		for index, talent in ipairs(now and not now.strayed and now.plan or {}) do
			local button = window:GetTalentButtonByNodeID(talent.node)
			local mark = marks[index]
			local on = button and mark and mark:IsShown() and mark:GetParent() == button
			out[#out + 1] = ("%d. %s (%d): %s"):format(index, talent.name, talent.node, not button and "no button"
				or not on and "button found, not marked" or mark.ring and mark.ring:IsShown() and "marked, ringed" or "marked")
		end
		out[#out + 1] = ("Tree headings: %d, flag %s."):format(#(window.treeHeaders or {}), flag and flag:IsShown() and "shown" or "not shown")
	end
	if trouble then out[#out + 1] = "Last error: " .. trouble end
	return table.concat(out, "\n")
end

-- Opening the window

local key                    -- the secure button over the card's row
local over                   -- the last row it was wanted on

local function Away()
	key.row, key.after = nil, nil
	key:Hide()
end

-- The one secure button. Never anchor or parent it to the row: that would make the card protected, so it couldn't
-- move in combat. It passes hover and right-clicks on to the row.
local function Key()
	if key then return key end
	key = CreateFrame("Button", "ShyQuestTalentsKey", UIParent, "SecureActionButtonTemplate")
	key:RegisterForClicks("AnyUp", "AnyDown")
	key:SetAttribute("type1", "click")
	key:Hide()
	local function Pass(script)
		return function(self, ...)
			local row = self.row
			local fn = row and row:GetScript(script)
			if fn then fn(row, ...) end
		end
	end
	local menu = Pass("OnMouseUp")
	key:SetScript("OnEnter", Pass("OnEnter"))
	key:SetScript("OnLeave", function(self)
		Pass("OnLeave")(self)
		if not InCombatLockdown() then Away() end
	end)
	key:HookScript("OnMouseUp", function(self, button)
		if button == "RightButton" then menu(self, button) end
	end)
	-- Hide it after a click, because a second one would close the window again.
	key:SetScript("PostClick", function(self, button, down)
		if button ~= "LeftButton" or down or InCombatLockdown() then return end
		local after = self.after
		Away()
		if after then after() end
	end)
	-- The card can give the row to another stop while the mouse is on it.
	key:SetScript("OnUpdate", Shy.Clocked("frame: spec key", function(self)
		local row = self.row
		if row and row.stop and row.stop.errand == self.errand and row:IsVisible() then return end
		if not InCombatLockdown() then Away() end
	end))
	return key
end

-- Puts the secure button over a card row, called while the mouse is on it. Does nothing in combat.
--   button   the frame to click, or nil with `spell`
--   errand   the row's errand id. The button hides when the row gets another one
--   open     true: the window is already open, and a click would close it, so do nothing
--   spell    a spell to cast instead
--   after    called once the click is done
function Spec.KeyOver(row, button, errand, open, spell, after)
	over = row
	if InCombatLockdown() or open then return end
	if key and key.row == row and key:IsShown() then
		key.after = after
		return
	end
	local left, bottom = row:GetLeft(), row:GetBottom()
	if not left then return end
	local k, s = Key(), row:GetEffectiveScale() / UIParent:GetEffectiveScale()
	k.row, k.errand, k.after = row, errand, after
	k:SetAttribute("type1", spell and "spell" or "click")
	k:SetAttribute("spell", spell)
	k:SetAttribute("clickbutton", button)
	k:SetFrameStrata(row:GetFrameStrata())
	k:SetFrameLevel(row:GetFrameLevel() + 20)
	k:ClearAllPoints()
	k:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * s, bottom * s)
	k:SetSize(row:GetWidth() * s, row:GetHeight() * s)
	k:Show()
end

local function Cover(row) Spec.KeyOver(row, TalentMicroButton, "spec", Window() ~= nil) end

-- Runs only when the secure button isn't there: in combat, or with the window open.
local function Click()
	if InCombatLockdown() and not Window() then
		T:Print("can't open talents from the card in combat.")
	end
end

-- Buys one rank of the next talent and commits it, as the window's Apply does. Returns whether it worked.
-- Refuses while the talent window has unapplied changes, because committing would apply those too.
function Spec.Learn()
	local now = Spec.Now()
	local talent = now and not now.strayed and now.next
	if not talent or now.unspent <= 0 or InCombatLockdown() then return false end
	local config = now.config
	if C_Traits.ConfigHasStagedChanges(config) then
		T:Print("apply or undo the changes in the talent window first.")
		return false
	end
	if not C_Traits.PurchaseRank(config, talent.node) then return false end
	if not C_ClassTalents.CommitConfig() then
		C_Traits.RollbackConfig(config)
		return false
	end
	Build.Stale()
	return true
end

-- The build

-- The build being followed, or nil for a class without any.
function Spec.Build()
	return Build and Build.Followed() or nil
end

-- The class's builds for a picker: { { build, tag, on, reset (needs a talent reset) }, ... }.
function Spec.Builds()
	return Build and Build.Builds() or {}
end

-- id nil: go back to whichever build the talents fit best.
function Spec.Choose(id)
	if Build then Build.Choose(id) end
end

Shy:On("SHY_BUILD", function(why)
	if why ~= "picked" then return end
	local mine = Mine()
	if mine then mine.skip = nil end
	Dress()
	ns.Refresh()
end)

-- For ShyCore: the level of the first talent point. 10, or less with the Legacy talent Talented.
function T:TalentsFrom()
	return ns.Legacy and ns.Legacy.TalentsFrom and ns.Legacy.TalentsFrom() or nil
end

-- For other addons: the next talents to take, or nil when there is nothing to suggest.
--   { name, config, tree (trait tree ID), group (the build's main tree), unspent, nodes = { { node, count }, ... } }
-- nodes is in the order to buy them, each talent once.
function T:TalentPlan()
	local now = T.db.spec.on and Spec.Now() or nil
	if not now or now.strayed then return nil end
	local nodes, seen = {}, {}
	for _, talent in ipairs(now.plan) do
		if not seen[talent.node] then
			seen[talent.node] = true
			nodes[#nodes + 1] = { node = talent.node, count = talent.count }
		end
	end
	return { name = now.name, config = now.config, tree = now.treeID, group = now.group, unspent = now.unspent, nodes = nodes }
end

-- Adds the "Leveling build" list to a menu.
function Spec.Menu(root)
	local builds = Spec.Builds()
	if #builds < 2 then return end
	local list = root:CreateButton("Leveling build")
	for _, one in ipairs(builds) do
		local build = one.build
		local entry = list:CreateRadio(build.name, function() return Spec.Build() == build end, function() Build.Pick(build.id) end)
		entry:SetDetail(one.reset and "needs a talent reset" or one.tag)
		entry:SetTooltip(build.note and (build.why .. " " .. build.note) or build.why)
	end
	local current = Spec.Build()
	if current and Shy.Lineup and Shy.Lineup.Has(current.id) then
		list:CreateDivider()
		local entry = list:CreateButton("Lay out cooldowns", function()
			if Build.Lineup(current.id) then Shy.Reload(Build.RELOAD) end
		end)
		entry:SetTooltip("Lays out your cooldown manager for " .. current.name .. ": main abilities first, buffs you keep up as bars.")
	end
end

-- On the card

-- Whether the row goes before the guide's step: while resting, or for a while after a new point.
local function Leads()
	if not Calm() then return false end
	if IsResting() then return true end
	if not fresh then return false end
	if not fresh.calmAt then
		fresh.calmAt = GetTime()
		-- The route only rebuilds on a change, so ask for one when the lead time ends.
		C_Timer.After(fresh.span + 0.5, function() ns.Refresh() end)
	end
	if GetTime() - fresh.calmAt <= fresh.span then return true end
	fresh = nil
	return false
end

-- The errand for a point to spend (R.AddErrand), or nil.
local function Find()
	if not T.db.spec.on then return nil end
	local now, mine = Spec.Now(), Mine()
	if not now or not mine or now.unspent <= 0 or (mine.skip or 0) >= now.earned then return nil end
	local level = UnitLevel("player")
	local why = { title = "Why " .. now.name, rows = { { glyph = "note", quiet = true, text = now.why } } }
	-- note: a warning, for a build that is a hard way to level.
	if now.note then why.rows[2] = { glyph = "note", tint = C.alert, color = C.alert, text = now.note } end
	local sooner = ns.Legacy and ns.Legacy.Sooner and ns.Legacy.Sooner() or nil
	local stop = {
		caption = (mine.first == now.earned and "LEVEL %d  \194\183  YOUR FIRST TALENT" or "LEVEL %d  \194\183  TALENTS"):format(level),
		mark = "talent",
		menu = function(root)
			ns.NotNow(root, "until your next point", function()
				Mine().skip = now.earned
				fresh = nil
				ns.Refresh()
			end)
			Spec.Menu(root)
		end,
		click = Click,
		over = Cover,
	}
	local talent = now.next
	if now.strayed or not talent then
		stop.title = now.unspent == 1 and "A talent point to spend" or ("%d talent points to spend"):format(now.unspent)
		if now.ended and now.off <= STRAYED then
			stop.lines = { ("%s has no more talents planned yet"):format(now.name) }
			stop.hover = function() return { why } end
		else
			local away = { title = "Not on this build", rows = { { glyph = "note", quiet = true,
				text = (now.chosen and "%d of your points aren't in %s. Reset your talents at a class trainer (it's on your card), or pick the build you play from this row's menu."
					or "%d of your points aren't in %s. Pick the build you play from this row's menu, or reset your talents at a class trainer."):format(now.off, now.name) } } }
			stop.lines = { ("Not on the %s build"):format(now.name) }
			stop.hover = function() return { away, why } end
		end
		stop.tip = function(tip)
			tip:AddLine(now.why, C.dim[1], C.dim[2], C.dim[3], true)
		end
		return stop
	end
	-- With the prefix, a longer name wouldn't fit the row.
	stop.title = #talent.name <= 22 and ("Talent: " .. talent.name) or talent.name
	local later = stop.menu
	stop.menu = function(root)
		local name = talent.ranks > 1 and ("%s (rank %d)"):format(talent.name, talent.rank) or talent.name
		root:CreateButton("Learn " .. name, function() Spec.Learn() end):SetPrimary()
		later(root)
	end
	stop.lines = {
		talent.ranks > 1 and ("%s, row %d  \194\183  rank %d of %d"):format(talent.tab, talent.row, talent.rank, talent.ranks)
			or ("%s, row %d"):format(talent.tab, talent.row),
		Points(now.unspent),
	}
	stop.first = Leads() or nil
	stop.hover = function()
		local rows = {}
		for index, other in ipairs(now.plan) do
			rows[index] = { icon = other.icon, glyph = "star", text = other.name, lit = index == 1 or nil,
				right = Where(other, now.tree), rightColor = C.dim }
		end
		return { { title = Points(now.unspent), rows = rows }, why, sooner }
	end
	stop.tip = function(tip)
		tip:AddLine(("%s: %s"):format(now.name, now.why), C.dim[1], C.dim[2], C.dim[3], true)
		local after = {}
		for index = 2, #now.plan do
			local other = now.plan[index]
			after[#after + 1] = other.count > 1 and ("%s x%d"):format(other.name, other.count) or other.name
		end
		if #after > 0 then tip:AddLine("Then " .. table.concat(after, ", "), 1, 1, 1, true) end
		tip:AddLine("Click to open talents.", C.dim[1], C.dim[2], C.dim[3], true)
	end
	return stop
end

-- The errand to reset talents at a class trainer, at any distance, or nil. For a player who picked a build their
-- talents don't fit.
local RESET_WORTH = 1200     -- yards of detour it's worth (R.Passing)
local function Reset(lead)
	if not T.db.spec.on then return nil end
	local now = Spec.Now()
	if not now or not now.chosen or now.off <= STRAYED then return nil end
	local at = ns.Train and ns.Train.Nearest and ns.Train.Nearest()
	if not at then return nil end
	local busy = InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
	local passing = not busy and R.Passing("reset", at.map, at.x, at.y, lead, nil, RESET_WORTH, true)
	return {
		title = "Reset talents",
		lines = { at.npc.name, ("For the %s build"):format(now.name) },
		caption = "TALENTS  \194\183  YOUR TRAINER",
		map = at.map, x = at.x, y = at.y, thing = at.npc, who = at.npc.name,
		mark = "reset",
		first = passing or nil,
		menu = function(root)
			root:CreateButton("Keep my talents", function() Spec.Choose(nil) end):SetDetail("follow the build they fit")
		end,
		hover = function()
			return { { title = "To do", rows = {
				{ glyph = "talk", text = ("Ask %s to unlearn your talents. You'll see the price before you agree."):format(at.npc.name) },
				{ glyph = "note", quiet = true, text = ("%d of your points aren't in %s."):format(now.off, now.name) },
			} } }
		end,
		tip = function(tip)
			tip:AddLine(("Unlearn your talents at a class trainer to follow %s. You'll see the price before you agree."):format(now.name),
				C.dim[1], C.dim[2], C.dim[3], true)
		end,
	}
end

-- The first point, and events

-- Announces a character's first talent point once, out of combat.
local function Greet()
	local now, mine = Spec.Now(), Mine()
	if not now or not mine or mine.greeted or not T.db.spec.on then return end
	if now.spent > 0 then
		mine.greeted = true
		return
	end
	if now.unspent <= 0 or not Calm() then return end
	mine.greeted, mine.first = true, now.earned
	fresh = { span = FIRST_FOR }
	T:Print(("you have your first talent point. Your leveling build is |cffffffff%s|r. %s"):format(now.name, now.why))
	local talent = now.next
	if talent then
		T:Print(("start with |cffffffff%s|r (%s, row %d). To level another way, right-click the card and pick Leveling build."):format(
			talent.name, talent.tab, talent.row))
	end
end

-- Talent and spellbook events come in bursts, so one Look shortly after covers them all.
local looking = false   -- a Look is coming
local routing = false   -- what it refreshes: "route" (just the errands) or "all" (the guide, if the talents changed)
local told = nil        -- Said() at the last rebuild
-- What the guide depends on, as text. It's only rebuilt when this changes.
local function Said()
	local now = Spec.Now()
	if not now then return "" end
	return ("%d %d %s %s"):format(now.unspent, now.spent, tostring(now.build.id), tostring(now.next and now.next.node))
end
local function Look()
	looking = false
	local route = routing
	routing = false
	if not ready or not ns.char then return end
	Fresh()
	Greet()
	Dress()
	local said = route == "all" and Said()
	if said and said ~= told then
		told = said
		ns.Refresh(nil, "talents")
	elseif route then
		ns.RefreshErrands()
	end
end
local function Soon(route)
	if route == "all" or (route and not routing) then routing = route end
	if looking then return end
	looking = true
	C_Timer.After(0.3, Look)
end

-- Whether the row is up. Combat and resting move it (Leads).
local function Spending()
	local now = T.db.spec.on and Spec.Now()
	return now and now.unspent > 0 or false
end

-- Events that don't mean talent data changed.
local QUIET = { PLAYER_REGEN_DISABLED = true, PLAYER_REGEN_ENABLED = true, PLAYER_UPDATE_RESTING = true }

local events = CreateFrame("Frame")
for _, event in ipairs({ "TRAIT_CONFIG_LIST_UPDATED", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED",
	"TRAIT_TREE_CURRENCY_INFO_UPDATED", "TRAIT_NODE_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "ACTIVE_COMBAT_CONFIG_CHANGED",
	"PLAYER_LEVEL_UP", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_UPDATE_RESTING" }) do
	events:RegisterEvent(event)
end
local function Seen(_, event)
	if event == "PLAYER_LEVEL_UP" then
		-- The game can count the new point a moment after this event.
		if Build then Build.Stale() end
		C_Timer.After(1.5, function()
			if Build then Build.Stale() end
			routing = "all"
			Look()
		end)
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- The last moment a protected button can be hidden.
		if key and key:IsShown() then Away() end
	elseif event == "PLAYER_REGEN_ENABLED" then
		-- The mouse may still be on the row, so put the button back.
		if over and over:IsVisible() and over:IsMouseOver() and over.stop and over.stop.over then over.stop.over(over) end
	elseif not QUIET[event] then
		ready = true
	end
	if not QUIET[event] then Soon("all") else Soon(Spending() and "route") end
end
events:SetScript("OnEvent", Seen)
Shy:On("SHY_SPELLS", function() Seen(nil, "SHY_SPELLS") end)
Shy:On("SHY_LOGIN", function() if ready then Soon("all") end end)

ns.OnApply(function() Dress() end)

ns.CardSwitch("advice", function(root)
	root:CreateCheckbox("Talents", function() return T.db.spec.on end, function()
		Shy.Settings.Change("Quest", "spec.on", not T.db.spec.on)
	end):SetDetail("which to take at each point")
	Spec.Menu(root)
end)

-- Which build to follow is in ShyCore's settings.
T:Settings({
	{ section = "Talents" },
	{ key = "spec.on", label = "Suggest talents",
		desc = "With a point to spend, the quest window names your build's next talent. The talent window numbers the next few." },
})

R.AddErrand("spec", Find, "Talent points", { bags = false })
R.AddErrand("reset", Reset, "Talent resets", { bags = false })
