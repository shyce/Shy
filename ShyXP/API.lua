-- Functions for other addons, as Shy.addons.XP. It's nil while ShyXP is off.
--
-- `source` is "xp" or "rep". nil means whichever the bars show.
--
--   xp.Stats                      the functions in ShyXP.lua: Active, Progress, Pace, QuestXP, Duration, Mode...
--   xp:CreateBar(parent, source)  a bar. Call bar:Update() when XP changes
--   xp:ShowTooltip(owner, source) the stats card. Call it from OnEnter. It hides itself on leave
--   xp:Share()                    puts your progress in the chat box
--   xp:TrackMenu(owner)           opens the menu that picks what to track
--   xp:Reputation(any)            { name, word, color, next, into, span, eta } of the reputation the bar shows, or
--                                 nil. `any`: also one that's only watched
--   xp:SetGoal(level, xp)         marks that much XP on every bar while you're that level. nil clears it
--
-- Where the bars are:
--   xp:IsOn()                     true if they belong under your quests, where ShyQuest draws them
--   xp:SetDocked(by, docked)      `by` draws the bars now, so the stats window doesn't stand in for them
--   xp:IsDocked(by)               `by` nil: anyone
--   xp:UnderRoom()                the height our frame under the action bars needs, with the gap below it. nil when
--                                 it's not in use
--   xp:UnderFree()                true if ShyPanel's info bar can use that frame
--   xp:UnderLabel()               its name ("XP bar", "Info bar"), and whether it has XP bars in it. nil when it's
--                                 not in use
--
-- Fires SHY_XP_MODE, SHY_XP_DOCKED, SHY_XP_SWITCH (IsOn changed) and SHY_XP_PLACE (the bars moved).

local ADDON, ns = ...
local T, S = ns.T, ns.Stats

T.Stats = S

function T:IsOn()
	return ns.Place() == "quest"
end

function T:CreateBar(parent, source)
	local bar = ns.CreateXPBar(parent)
	bar.source = source
	return bar
end

function T:ShowTooltip(owner, source)
	ns.ShowSummaryTooltip(owner, source)
end

function T:Share()
	ns.Share()
end

function T:Reputation(any)
	local Rep = ns.Rep
	if not (Rep and (Rep.On() or (any and Rep.Watched()))) then return nil end
	local into, span, data = Rep.Progress()
	local word, color = Rep.Standing(data.reaction)
	return { name = data.name, word = word, color = color, next = Rep.Next(data.reaction),
		into = into, span = span, eta = Rep.TimeToNext() }
end

function T:UnderRoom()
	return ns.Under and ns.Under.Room() or nil
end

function T:UnderFree()
	return ns.Under ~= nil and ns.Under.Free()
end

function T:UnderLabel()
	if ns.Under then return ns.Under.Label() end
end

function T:TrackMenu(owner)
	if ns.Rep then Shy.UI.ContextMenu(owner, ns.Rep.Menu) end
end

local docks = {}   -- by -> true

function T:SetDocked(by, docked)
	docked = docked and true or nil
	if docks[by] == docked then return end
	docks[by] = docked
	ns.dockedBy = next(docks)
	ns.UpdateBox()
	if ns.ApplyBlizzardBar then ns.ApplyBlizzardBar() end
	-- The stats window's settings only show while it's in use.
	if ns.RefreshOptions then ns.RefreshOptions() end
	Shy:Fire("SHY_XP_DOCKED")
end

function T:IsDocked(by)
	if by then return docks[by] == true end
	return ns.dockedBy ~= nil
end

function T:SetGoal(level, xp)
	local goal = level and xp and { level = level, xp = xp } or nil
	if goal == nil and ns.goal == nil then return end
	if goal and ns.goal and goal.level == ns.goal.level and goal.xp == ns.goal.xp then return end
	ns.goal = goal
	for bar in pairs(ns.bars) do bar:Update() end
	if ns.Update then ns.Update() end
end
