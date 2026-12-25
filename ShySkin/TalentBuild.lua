-- Marks your build (Shy.Build) on the talent window, PlayerSpellsFrame.TalentsFrame:
--   numbers on the next talents to take, with a ring on the first that pulses while you have a point to spend
--   a red ring on talents you put more points in than the build does
--   a line in each marked talent's tooltip
-- Nothing is marked once more than Shy.Build.STRAYED points are outside the build. Points you've placed but not
-- applied yet count.
--
-- The marks are separate frames, parented to the game's talent buttons.
-- ShyQuest has marks like these. It hides them while T.owns.talentMarks is set.
--   ns.TalentBuild.On(on)    called by Spellbook.lua

local ADDON, ns = ...
local UI, Skin, Theme = Shy.UI, Shy.Skin, Shy.Theme
local C = UI.colors

local TB = {}
ns.TalentBuild = TB

local M = {
	steps = 6,                  -- how many talents get a number
	turn = 20, turnIn = 2,      -- the number's size, and how far its center is in from the button's top left corner
	ring = 4,                   -- how far the next talent's ring sits outside the button
	over = 3,                   -- the same for the red ring
}
local PLACE = { "next", "2nd", "3rd", "4th", "5th", "6th" }

local on = false
local hooked = false
local soon = false
local marks = {}            -- turn -> number frame. A turn is a talent's place in the order, 1 is next.
local overs = {}            -- red ring frames, reused
local plan                  -- from Planned, or nil

local function Num(v)
	if type(v) ~= "number" or issecretvalue(v) then return 0 end
	return v
end

local function Window()
	local f = PlayerSpellsFrame
	local window = f and f.TalentsFrame
	return window and window:IsVisible() and window or nil
end

-- True when the window shows your active talents, not someone else's or your other spec's.
local function Ours(window)
	if window:IsInspecting() then return false end
	local active = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(C_SpecializationInfo.GetActiveSpecGroup())
	return active ~= nil and window:GetConfigID() == active
end

-- Compares the build with the talents in the window. Returns nil when there's no build to show, or:
--   left       points you can spend
--   steps      what to buy next, in order: { node, count }
--   turns      node -> its first index in steps
--   ranks      node -> the ranks you have
--   want       node -> the ranks the build takes
--   over       node -> your ranks beyond that
--   strayed    true when too many points are outside the build
local function Planned(window)
	local Build = Shy.Build
	local spec = Build and Build.Class()
	if not spec or not Ours(window) then return nil end
	local config, tree = window:GetConfigID(), window:GetTalentTreeID()
	if tree ~= spec.tree then return nil end
	local build = Build.Followed()
	if not (build and build.order) then return nil end
	local purse = (C_Traits.GetTreeCurrencyInfo(config, tree, false) or {})[1]
	local want, over = {}, {}
	local p = { name = build.name, left = purse and Num(purse.quantity) or 0, turns = {}, steps = {}, want = want, over = over }
	local ranks, off = {}, 0
	for _, node in ipairs(build.order) do want[node] = (want[node] or 0) + 1 end
	for _, id in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
		local n = C_Traits.GetNodeInfo(config, id)
		if n and n.ID ~= 0 then
			ranks[id] = Num(n.ranksPurchased)
			local extra = math.max(0, ranks[id] - (want[id] or 0))
			if extra > 0 then off, over[id] = off + extra, extra end
		end
	end
	local seen = {}
	for _, id in ipairs(build.order) do
		seen[id] = (seen[id] or 0) + 1
		local have = ranks[id]
		if have and seen[id] > have then
			local last = p.steps[#p.steps]
			if last and last.node == id then
				last.count = last.count + 1
			else
				p.steps[#p.steps + 1] = { node = id, count = 1 }
				p.turns[id] = p.turns[id] or #p.steps
			end
		end
	end
	p.strayed = off > Build.STRAYED
	p.ranks = ranks
	return p
end

local function Over(n)
	local ring = overs[n]
	if ring then return ring end
	ring = CreateFrame("Frame", nil, UIParent)
	ring:Hide()
	ring.edge = Shy.Build.OverRing(ring, M.over)
	overs[n] = ring
	return ring
end

local function Mark(turn)
	local mark = marks[turn]
	if mark then return mark end
	mark = CreateFrame("Frame", nil, UIParent)
	mark:Hide()
	mark.plate = UI.NumberMark(mark, M.turn)
	mark.plate:SetPoint("CENTER", mark, "TOPLEFT", M.turnIn, -M.turnIn)
	mark.plate:Set(turn, turn == 1)
	local next = turn == 1
	if next then
		local slice = Skin.FRAME_SLICE
		local ring = mark:CreateTexture(nil, "OVERLAY")
		ring:SetTexture(Skin.FRAME)
		ring:SetTextureSliceMargins(slice, slice, slice, slice)
		ring:SetPoint("TOPLEFT", -M.ring, M.ring)
		ring:SetPoint("BOTTOMRIGHT", M.ring, -M.ring)
		Theme.Tint(ring, Theme.Accent)
		local breathe = ring:CreateAnimationGroup()
		breathe:SetLooping("BOUNCE")
		local fade = breathe:CreateAnimation("Alpha")
		fade:SetFromAlpha(1)
		fade:SetToAlpha(0.35)
		fade:SetDuration(0.8)
		fade:SetSmoothing("IN_OUT")
		mark.ring, mark.breathe = ring, breathe
	end
	marks[turn] = mark
	return mark
end

-- Puts the marks on the right buttons. The game reuses its buttons, so all of them are placed again each time.
local function Lay()
	for _, mark in pairs(marks) do mark:Hide() end
	for _, ring in pairs(overs) do ring:Hide() end
	local window = on and Window() or nil
	plan = window and Planned(window) or nil
	if ns.Talents and ns.Talents.RefreshGuide then ns.Talents.RefreshGuide() end
	if not (plan and not plan.strayed) then return end
	local n = 0
	for node in pairs(plan.over) do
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
	for turn, step in ipairs(plan.steps) do
		if turn > M.steps then break end
		local button = plan.turns[step.node] == turn and window:GetTalentButtonByNodeID(step.node)
		if button then
			local mark = Mark(turn)
			mark:SetParent(button)
			mark:SetFrameLevel(button:GetFrameLevel() + 5)
			mark:ClearAllPoints()
			mark:SetAllPoints(button)
			if mark.breathe then
				-- Playing it again would restart the pulse.
				if plan.left <= 0 then mark.breathe:Stop() elseif not mark.breathe:IsPlaying() then mark.breathe:Play() end
			end
			mark:Show()
		end
	end
end

-- One Lay for all the events of a frame.
local function Soon()
	if soon then return end
	soon = true
	C_Timer.After(0, function()
		soon = false
		Lay()
	end)
end

-- Adds our line to a talent's tooltip.
local function Tell(_, button, tooltip)
	if not (on and plan and not plan.strayed and button and button.GetNodeID) then return end
	local node = button:GetNodeID()
	if plan.over[node] then
		for _, line in ipairs(Shy.Build.OverSays(plan.name, plan.want[node] or 0, plan.ranks[node] or 0)) do
			tooltip:AddLine(line.text, line.color[1], line.color[2], line.color[3], true)
		end
		tooltip:Show()
		return
	end
	local turn = plan.turns[node]
	if not turn or turn > M.steps then return end
	local say = ("%s: %s"):format(plan.name, PLACE[turn] or turn)
	local step = plan.steps[turn]
	if step and step.count > 1 then say = ("%s, %d points"):format(say, step.count) end
	tooltip:AddLine(say, C.hot[1], C.hot[2], C.hot[3])
	tooltip:Show()
end

local function Hook()
	if hooked then return end
	hooked = true
	EventRegistry:RegisterCallback("TalentFrameBase.ButtonsUpdated", Soon, TB)
	EventRegistry:RegisterCallback("PlayerSpellsFrame.TalentTab.Show", Soon, TB)
	EventRegistry:RegisterCallback("TalentDisplay.TooltipCreated", Tell, TB)
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "TRAIT_NODE_CHANGED", "TRAIT_CONFIG_UPDATED", "TRAIT_TREE_CURRENCY_INFO_UPDATED",
		"ACTIVE_COMBAT_CONFIG_CHANGED" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", function() if on then Soon() end end)
	Shy:On("SHY_BUILD", function() if on then Soon() end end)
	local window = PlayerSpellsFrame.TalentsFrame
	if window then window:HookScript("OnShow", function() if on then Soon() end end) end
end

function TB.On(want)
	want = want and true or false
	if want and PlayerSpellsFrame then Hook() end
	if want == on then
		if on then Soon() end
		return
	end
	on = want
	ns.Claim("talentMarks", on)
	Lay()
end

-- Talents.lua uses Plan. The others are for tests.
function TB.Plan() return plan end
function TB.Mark(turn) return marks[turn] end
function TB.Over(n) return overs[n] end
