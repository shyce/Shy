-- The game's XP and reputation bars, the hover cards, and the updates for every bar.
--
-- The game has two status bar slots ("containers"), each with an XP bar and a reputation bar inside, and shows one of
-- them at a time. All are hooked. In our style, one of our bars covers the game's. In the game's style, the XP bar gets
-- quest bands and progress text.

local ADDON, ns = ...
local T, S = ns.T, ns.Stats
local UI = Shy.UI
local C = UI.colors

local bars = {}   -- the game's XP bar -> what we added to it

local function ExpBars()
	local list = {}
	for _, container in ipairs(StatusTrackingBarManager.barContainers) do
		local bar = container.bars and container.bars[StatusTrackingBarInfo.BarsEnum.Experience]
		if bar then list[#list + 1] = bar end
	end
	return list
end

local GOLD = ns.BANDS.quest

local leaves = setmetatable({}, { __mode = "k" })   -- owners whose OnLeave is hooked

-- Where that much XP would put you: "64%", or "level 24".
local function Reach(xp, max, level)
	if xp >= max then return "level " .. (level + 1) end
	return math.floor(xp / max * 100) .. "%"
end

local function Row(rows, text, right, rightColor)
	rows[#rows + 1] = { text = text, right = right, color = C.dim, rightColor = rightColor or C.text }
end

local function Under(rows, text)
	rows[#rows + 1] = { text = text, quiet = true, indent = 1 }
end

local function Leaves(owner)
	if not leaves[owner] then
		leaves[owner] = true
		owner:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	end
end

-- The labels for a faction. A kind's labels are in kind.words (Tracks.lua).
local FACTION = { per = "Reputation per hour", amount = "Reputation", steps = "Standings", as = "As %s", gains = "Kills or quests" }
function ns.ShowRepTooltip(owner)
	Leaves(owner)
	local Rep = ns.Rep
	local into, span, data = Rep.Progress()
	if not data then return end
	local kind = Rep.Kind()
	local words = kind and kind.words or FACTION
	local word, color = Rep.Standing(data.reaction)
	local next_ = Rep.Next(data.reaction)
	local body = { { bar = { have = into / span, gain = 0, more = 0 } } }

	local ahead = {}
	if next_ then
		local eta = Rep.TimeToNext()
		if eta then Row(ahead, "Time", "~" .. S.Duration(eta)) end
		local pace = Rep.Pace()
		if pace then Row(ahead, words.per, S.Number(pace)) end
		local count, average = Rep.GainsToNext(), Rep.Average()
		if count then
			Row(ahead, words.gains, "~" .. S.Number(count))
			Under(ahead, ("+%s each, on average"):format(S.Number(average)))
		end
	end
	local ready, all = Rep.Quests()
	if all > 0 then
		Row(ahead, "Quests that raise it", ready > 0 and (ready .. " of " .. all .. " ready") or (all .. " in your log"), GOLD)
	end
	if #ahead > 0 then body[#body + 1] = { title = next_ and ("To " .. next_) or word, rows = ahead } end

	local more = {}
	for _, line in ipairs(kind and kind.Rows(data) or more) do
		if line.under then Under(more, line.under) else Row(more, line[1], line[2], line[3]) end
	end
	if #more > 0 then body[#body + 1] = { title = "Ahead", rows = more } end

	local time = Rep.Time()
	local rec = Rep.Record()
	local now = {}
	if rec then
		Row(now, "Time", S.Duration(time))
		if rec.gains > 0 then
			Row(now, words.gains, S.Number(rec.gains))
			Row(now, words.amount, "+" .. S.Number(rec.gained), C.good)
		end
		if not rec.whole then Under(now, "Since you began tracking it") end
	end
	local got = Rep.Session()
	if got > 0 then Row(now, "This session", "+" .. S.Number(got), C.good) end
	if #now > 0 then body[#body + 1] = { title = words.as:format(word), rows = now } end

	local splits = {}
	for _, split in ipairs(Rep.Splits()) do
		local was, wasColor = Rep.Standing(split.reaction)
		splits[#splits + 1] = { text = was, right = (split.whole and "" or "at least ") .. S.Duration(split.time),
			color = wasColor, rightColor = C.text }
	end
	if #splits > 0 then body[#body + 1] = { title = words.steps, rows = splits } end

	local key = { { text = ("%d%%"):format(math.floor(into / span * 100)), color = C.hot },
		{ text = "  \194\183  " .. word, color = color } }
	if next_ then key[3] = { text = "  \194\183  " .. S.Number(span - into) .. " to " .. next_, color = C.dim } end
	Shy.Hover.Show(owner, {
		card = true, title = data.name, body = body, least = 200, key = key,
	}, { keep = false })
end

-- The hover card for any bar. `source` as in API.lua.
function ns.ShowSummaryTooltip(owner, source)
	if not T.db.tooltip then return end
	if (source or S.Mode()) == "rep" then return ns.ShowRepTooltip(owner) end
	Leaves(owner)
	local on = T.db.lines
	local cur, max, level = S.Progress()
	local ready, quests = S.QuestXP()
	local whole, held = S.LogXP()
	local _, logColor = S.QuestColors()
	local body = { { bar = { have = cur / max, gain = on.quests and ready / max or 0,
		more = on.quests and (whole - ready) / max or 0, moreColor = logColor } } }

	local ahead = {}
	if on.eta then
		local eta = S.TimeToLevel()
		if eta then Row(ahead, "Time", "~" .. S.Duration(eta)) end
	end
	if on.pace then
		local pace = S.Pace()
		if pace then Row(ahead, "XP per hour", S.Number(pace)) end
	end
	if on.kills then
		local count = S.KillsToLevel()
		if count then Row(ahead, "Kills", "~" .. count) end
	end
	if on.bubbles then Row(ahead, "Bubbles", ("%.1f"):format(S.Bubbles())) end
	if on.quests and quests > 0 then
		Row(ahead, S.Count(quests, "quest") .. " to turn in", "+" .. S.Number(ready) .. " XP", GOLD)
		Under(ahead, "Puts you at " .. Reach(cur + ready, max, level))
	end
	if on.quests and held > quests and whole > ready then
		Row(ahead, S.Count(held, "quest") .. " in your log", "+" .. S.Number(whole) .. " XP", logColor)
		Under(ahead, "All done puts you at " .. Reach(cur + whole, max, level))
	end
	if on.rested then
		local rested, share, full = S.Rested()
		local Rest = ns.Rest
		if rested > 0 then
			Row(ahead, "Rested", S.Number(rested) .. " XP", C.hot)
			Under(ahead, ("%d%% of a level"):format(math.floor(share * 100)) .. (full and (", full in ~" .. S.Duration(full)) or ""))
			if Rest then
				local _, _, rank, faster, more = Rest.Rules()
				local name = rank > 0 and Rest.TalentName()
				if name then Under(ahead, ("%s: builds %d%% faster, holds %d%% more"):format(name, faster, more)) end
			end
		end
		if Rest then
			local bonus, stacks, most = Rest.Bag()
			if bonus > 0 then
				Row(ahead, "Sleeping bag", ("+%d%% XP"):format(bonus), C.good)
				if stacks < most then Under(ahead, ("%d of %d stacks"):format(stacks, most)) end
			end
			local back, near, tent = Rest.Tent()
			if back then
				Row(ahead, "Camp tent", "again in ~" .. S.Duration(back), C.dim)
			elseif near and share < tent then
				Row(ahead, "Camp tent", ("rested to %d%%"):format(math.floor(tent * 100 + 0.5)), C.hot)
				Under(ahead, "Sit by the fire a minute")
			end
		end
	end
	if #ahead > 0 then body[#body + 1] = { title = "To level " .. (level + 1), rows = ahead } end

	local now = {}
	if on.level then
		local time, kills, done = S.ThisLevel()
		Row(now, "Time", S.Duration(time))
		Row(now, "Kills", tostring(kills))
		Row(now, "Quests", tostring(done))
	end
	local from = on.splits and ns.Splits and ns.Splits.SourceText(level)
	if from then Under(now, "XP from " .. from) end
	if #now > 0 then body[#body + 1] = { title = "This level", rows = now } end

	if on.splits and ns.Splits then
		local splits, against = ns.Splits.Rows()
		if splits then body[#body + 1] = { title = against and ("Splits against " .. against) or "Splits", rows = splits } end
	end

	Shy.Hover.Show(owner, {
		card = true, title = "Level " .. level, body = body, least = 200,
		key = { { text = ("%d%%"):format(math.floor(cur / max * 100)), color = C.hot },
			{ text = "  \194\183  " .. S.Number(max - cur) .. " XP to go", color = C.dim } },
	}, { keep = false })
end

-- Replaces the game's tooltip with our card.
local function OnBar(owner)
	if not T.db.tooltip or not S.Active() then return end
	GameTooltip:Hide()
	ns.ShowSummaryTooltip(owner, "xp")
end

local function TrackMenu(owner, button)
	if button == "RightButton" and ns.Rep then UI.ContextMenu(owner, ns.Rep.Menu) end
end

local EXPERIENCE = StatusTrackingBarInfo.BarsEnum.Experience
local REPUTATION = StatusTrackingBarInfo.BarsEnum.Reputation
local hookedContainers = {}

-- True if our bar covers the game's reputation bar.
local function RepShy()
	return ns.Style() == "shy" and ns.Rep ~= nil and ns.Rep.Watched() ~= nil
end

-- The border and dividers belong to the container, so they're only hidden while our bar covers the one it shows.
local function StyleContainer(container)
	local shown = container.shownBarIndex
	local hide = ns.Style() == "shy" and ((shown == EXPERIENCE and S.Active()) or (shown == REPUTATION and RepShy()))
	container.BarFrameTexture:SetAlpha(hide and 0 or 1)
	for divider in container.HorizontalDividersPool:EnumerateActive() do
		divider:SetAlpha(hide and 0 or 1)
	end
end

-- Skips SetText when the text hasn't changed, because the bars update often.
local function Say(fs, text)
	if fs.said == text then return end
	fs.said = text
	fs:SetText(text)
end

-- Positions our bar over the game's and gives it the look's art, if it has any (see XPBar.lua). Some looks draw the
-- action bars on one slab with a rail along its top. There our bar goes in the rail, away from the game's bar.
local function Wear(shy, bar)
	local container = bar:GetParent()
	local Housings = Shy.Housings
	local rail = Housings and Housings.SlabRail and Housings.SlabRail(container) or nil
	local D = rail and UI.Dressed("xp rail") or UI.Dressed("xp") or nil
	if shy.stood and shy.dress == D and shy.rail == rail then return end
	if shy.rail ~= rail then
		-- In the rail's strata, so the gryphons at the slab's ends are drawn over it.
		shy:SetFrameStrata(rail and rail:GetFrameStrata() or "MEDIUM")
		shy:SetFrameLevel((rail or container):GetFrameLevel() + 10)
	end
	shy.stood, shy.rail = true, rail
	shy:ClearAllPoints()
	if rail then
		shy:SetAllPoints(rail)
	elseif D then
		shy:SetPoint("LEFT")
		shy:SetPoint("RIGHT")
		shy:SetHeight(math.min(D.tall, bar:GetHeight()))
	else
		shy:SetAllPoints()
	end
	shy.shyBg:SetShown(not D)
	for _, edge in ipairs(shy.shyEdges) do edge:SetShown(not D) end
	shy:Dress(D)
	UI.DressWords(shy.text, D and D.words)
end

-- A quest band on the game's bar: one of the bar's fills in gray, so it has the bar's shading in any color. That art
-- is about half as bright as a color texture, so a copy drawn with ADD makes up for it.
--   fill         the art. The yellow fill, because it's the brightest one in gray
--   ready, log   the alpha of the copy for quests that are ready to turn in, and for the whole log
local BAND = { fill = "UI-HUD-ExperienceBar-Fill-Reputation-Faction-Yellow", ready = 1, log = 0.25 }

-- sub: its sublevel. The copy is one above it. The background of the game's status bar covers everything on `bar`
-- itself, so a band goes on the status bar, between that background (BACKGROUND 0) and the XP fill (BORDER).
local function Band(bar, sub)
	local band = {}
	for i = 1, 2 do
		local t = bar.StatusBar:CreateTexture(nil, "BACKGROUND", nil, sub + i - 1)
		t:SetAtlas(BAND.fill)
		t:SetDesaturated(true)
		t:SetPoint("TOPLEFT")
		t:SetPoint("BOTTOMLEFT")
		t:Hide()
		band[i] = t
	end
	band[2]:SetBlendMode("ADD")
	return band
end

-- Returns how far along a bar that much XP reaches, at least 1 unit and at most its width.
local function Across(xp, max, width)
	return math.max(1, math.min(1, xp / max) * width)
end

-- Shows a band from the bar's left edge, `width` wide, or hides it (nil). glow: the alpha of its copy.
local function Lay(band, width, color, glow)
	for i, t in ipairs(band) do
		t:SetShown(width ~= nil)
		if width then
			t:SetWidth(width)
			t:SetVertexColor(color[1], color[2], color[3], i == 1 and 1 or glow)
		end
	end
end

local function UpdateBar(bar)
	local extra = bars[bar]
	local cur, max, level = S.Progress()
	local active = S.Active()
	local shy = active and ns.Style() == "shy"
	local showText = active and (T.db.barText == "always" or (T.db.barText == "hover" and extra.hovered))

	-- Alpha 0 rather than hidden, so the game's bar still gets the mouse.
	extra.shy:SetShown(shy)
	bar.StatusBar:SetAlpha(shy and 0 or 1)
	bar.ExhaustionLevelFillBar:SetAlpha(shy and 0 or 1)
	bar.ExhaustionTick:SetAlpha(shy and 0 or 1)
	bar.OverlayFrame.Text:SetAlpha((not shy and T.db.blizzText) and 1 or 0)
	StyleContainer(bar:GetParent())

	if shy then
		Wear(extra.shy, bar)
		extra.shy:Update()
		Say(extra.shy.text, ns.BarText("xp"))
		extra.shy.text:SetShown(showText)
		Lay(extra.log)
		Lay(extra.quest)
		extra.goal:Hide()
		extra.text:Hide()
		return
	end

	-- The game's style. The ready band covers the start of the log's.
	local ready, whole = (S.QuestXP()), (S.LogXP())
	local width = bar:GetWidth()
	local bands = active and T.db.questOverlay and width > 0
	local c, l = S.QuestColors()
	Lay(extra.quest, bands and ready > 0 and Across(cur + ready, max, width) or nil, c, BAND.ready)
	Lay(extra.log, bands and whole > ready and Across(cur + whole, max, width) or nil, l, BAND.log)

	local text = ("%d%%"):format(math.floor(cur / max * 100))
	local eta = S.TimeToLevel()
	if eta then text = text .. "  \194\183  ~" .. S.Duration(eta) .. " to " .. (level + 1) end
	Say(extra.text, text)
	extra.text:SetShown(showText)
	local goal = ns.goal
	local share = active and goal and goal.level == level and goal.xp > cur and goal.xp <= max and width > 0 and goal.xp / max or nil
	extra.goal:SetShown(share ~= nil)
	if share then
		extra.goal:ClearAllPoints()
		extra.goal:SetPoint("TOP", bar, "TOPLEFT", share * width, 0)
		extra.goal:SetPoint("BOTTOM", bar, "BOTTOMLEFT", share * width, 0)
	end
end

local function Hook(bar)
	if bars[bar] then return end
	local extra = {}
	bars[bar] = extra

	local container = bar:GetParent()
	if not hookedContainers[container] then
		hookedContainers[container] = true
		hooksecurefunc(container, "UpdateDividers", StyleContainer)
		hooksecurefunc(container, "ApplyPendingBarToShow", StyleContainer)
	end

	-- Above the container's border and dividers.
	extra.shy = ns.CreateXPBar(bar)
	extra.shy.source = "xp"
	extra.shy:SetAllPoints()
	extra.shy:SetFrameStrata("MEDIUM")
	extra.shy:SetFrameLevel(container:GetFrameLevel() + 10)

	extra.log = Band(bar, 2)
	extra.quest = Band(bar, 4)
	extra.goal = bar:CreateTexture(nil, "OVERLAY", nil, 3)
	extra.goal:SetColorTexture(1, 1, 1, 0.9)
	extra.goal:SetWidth(2)
	extra.goal:Hide()

	local layer = CreateFrame("Frame", nil, bar)
	layer:SetAllPoints()
	layer:SetFrameLevel(bar.StatusBar:GetFrameLevel() + 5)
	extra.text = layer:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
	extra.text:SetPoint("RIGHT", -6, 1)

	bar:HookScript("OnEnter", function()
		extra.hovered = true
		UpdateBar(bar)
		OnBar(bar)
	end)
	bar:HookScript("OnLeave", function()
		extra.hovered = false
		UpdateBar(bar)
	end)
	bar.ExhaustionTick:HookScript("OnEnter", OnBar)
	bar:HookScript("OnMouseUp", function(self, button)
		if button == "LeftButton" and IsShiftKeyDown() and S.Active() then ns.Share("xp") end
		TrackMenu(self, button)
	end)
	bar:HookScript("OnSizeChanged", function() UpdateBar(bar) end)
	UpdateBar(bar)
end

local repBars = {}   -- the game's reputation bar -> what we added to it

local function UpdateRepBar(bar)
	local extra = repBars[bar]
	local shy = RepShy()
	extra.shy:SetShown(shy)
	bar.StatusBar:SetAlpha(shy and 0 or 1)
	bar.OverlayFrame.Text:SetAlpha(shy and 0 or 1)
	StyleContainer(bar:GetParent())
	if not shy then return end
	Wear(extra.shy, bar)
	extra.shy:Update()
	Say(extra.shy.text, ns.BarText("rep"))
	extra.shy.text:SetShown(T.db.barText == "always" or (T.db.barText == "hover" and extra.hovered))
end

local function HookRep(bar)
	if repBars[bar] then return end
	local extra = {}
	repBars[bar] = extra
	local container = bar:GetParent()
	if not hookedContainers[container] then
		hookedContainers[container] = true
		hooksecurefunc(container, "UpdateDividers", StyleContainer)
		hooksecurefunc(container, "ApplyPendingBarToShow", StyleContainer)
	end
	extra.shy = ns.CreateXPBar(bar)
	extra.shy.source = "rep"
	extra.shy:SetAllPoints()
	extra.shy:SetFrameStrata("MEDIUM")
	extra.shy:SetFrameLevel(container:GetFrameLevel() + 10)
	bar:HookScript("OnEnter", function(self)
		extra.hovered = true
		UpdateRepBar(self)
		if T.db.tooltip and RepShy() then
			GameTooltip:Hide()
			ns.ShowRepTooltip(self)
		end
	end)
	bar:HookScript("OnLeave", function(self)
		extra.hovered = false
		UpdateRepBar(self)
	end)
	bar:HookScript("OnMouseUp", function(self, button)
		if button == "LeftButton" and IsShiftKeyDown() and RepShy() then ns.Share("rep") end
		TrackMenu(self, button)
	end)
	bar:HookScript("OnSizeChanged", function(self) UpdateRepBar(self) end)
	UpdateRepBar(bar)
end

local function RepBars()
	local list = {}
	for _, container in ipairs(StatusTrackingBarManager.barContainers) do
		local bar = container.bars and REPUTATION and container.bars[REPUTATION]
		if bar then list[#list + 1] = bar end
	end
	return list
end

-- Everything other addons lay out around: the place, the style, and whether ShyPanel's info bar is with our bars.
-- SHY_XP_PLACE fires when it changes.
local stood
local function Stand()
	local place = ns.Place()
	local panel = Shy.addons.Panel
	local facts = (panel and panel:Under()) and " facts" or ""
	local over = ns.OverGame() and " over" or ""
	return (place == "under" and (place .. " " .. ns.Style() .. over) or place) .. facts
end

-- Lays out and updates everything. Call it after a setting changes. When only the numbers changed, use ns.Update.
function ns.Refresh()
	if ns.Under then ns.Under.Place() end
	ns.ApplyBlizzardBar()
	for bar in pairs(bars) do UpdateBar(bar) end
	for bar in pairs(repBars) do UpdateRepBar(bar) end
	for card in pairs(ns.cards) do
		card:Layout()
		card:Refresh()
	end
	-- Also reaches bars made for other addons, like the ones under your quests.
	for bar in pairs(ns.bars) do
		if bar:IsVisible() then bar:Update() end
	end
	ns.UpdateBox()
	local stands = Stand()
	if stands ~= stood then
		stood = stands
		Shy:Fire("SHY_XP_PLACE")
	end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Updates the numbers without laying anything out.
local function Told(card) card:Refresh() end
function ns.Update()
	if ns.Under then ns.Under.Refresh() end
	for bar in pairs(bars) do UpdateBar(bar) end
	for bar in pairs(repBars) do UpdateRepBar(bar) end
	Shy.EachSeen(ns.cards, Told)
	ns.UpdateBox()
end

-- Updates once on the next frame, however often it's called. One kill fires several events.
local soon = false
function ns.Soon()
	if soon then return end
	soon = true
	C_Timer.After(0, function()
		soon = false
		ns.Update()
	end)
end

-- The game's containers are hidden while its bars aren't in use. They aren't protected, so that works in combat too.
-- The game shows them again in UpdateBarsShown, so Show is hooked to hide them again.
-- Never call the manager's UpdateBarsShown or the event EditModeManager.UpdateBottomActionBarPositions from here. Both
-- write fields on the game's bars (shownBarIndices, flyoutDirection), and written by an addon those stay tainted. The game
-- is then blocked from updating its pet bar and action bars in combat, until a reload.
local hiddenByUs = {}

local function WantBlizzardBar()
	if T.asleep then return true end
	return ns.OnGameBars()
end

-- True if the container is stuck at the top left of the screen. That happens when the Edit Mode layout changes while
-- it's hidden, because the game only positions visible bars (UpdateBottomActionBarPositions), and doesn't do it again
-- when one is shown.
local function Parked(container)
	if not (container.IsInDefaultPosition and container:IsInDefaultPosition()) then return false end
	local point, to, toPoint, x, y = container:GetPoint(1)
	return point == "TOPLEFT" and to == UIParent and toPoint == "TOPLEFT" and x == 0 and y == 0
end

-- Stacks the game's bottom bars again, as EditModeManagerFrame:UpdateBottomActionBarPositions does. The first bar in the
-- list is the base: it stays where it is, and the others go above it. Some of them are protected, so not in combat.
local function StackBottomBars()
	local list = EditModeUtil:GetBottomActionBars()
	local base = list[1]
	if not base then return end   -- the gamepad layouts have no stack
	local y = 0
	if base:IsShown() and not base:IsInDefaultPosition() then y = base:GetHeight() + BOTTOM_ACTION_BARS_SPACER_Y end
	for i, bar in ipairs(list) do
		if bar:IsShown() and bar:IsInDefaultPosition() and not bar.skipAutomaticPositioning then
			local anchor = EditModeManagerFrame:GetDefaultAnchor(bar)
			if bar ~= base then
				Shy.HUD.AnchorGame(bar, "BOTTOMLEFT", base, "BOTTOMLEFT", anchor and anchor.bottomBarOffsetX or 0, y)
			end
			if not (anchor and anchor.bottomBarExcludeFromStackIncrement) then
				-- With both tracking bars shown, the second is right under the first.
				local pair = bar == SecondaryStatusTrackingBarContainer and list[i + 1] == MainStatusTrackingBarContainer
				y = y + bar:GetHeight() + (pair and PRIMARY_AND_SECONDARY_STATUS_TRACKING_BAR_SPACER_Y or BOTTOM_ACTION_BARS_SPACER_Y)
			end
		end
	end
	-- ShyBars has fixed places for the bars over its rows.
	local bars = Shy.addons.Bars
	if bars and bars.Restack then bars:Restack() end
end

function ns.ApplyBlizzardBar()
	local manager = StatusTrackingBarManager
	if not manager then return end
	local want, parked = WantBlizzardBar(), false
	for _, container in ipairs(manager.barContainers) do
		if not want then
			if container:IsShown() then
				hiddenByUs[container] = true
				container:Hide()
			end
		elseif hiddenByUs[container] then
			hiddenByUs[container] = nil
			-- The game kept choosing the container's bar while it was hidden. It may have none now.
			if container.shownBarIndex ~= StatusTrackingBarInfo.BarsEnum.None then
				container:Show()
				parked = parked or Parked(container)
			end
		end
	end
	if parked and not InCombatLockdown() then StackBottomBars() end
end

local function HookBlizzardBar()
	local manager = StatusTrackingBarManager
	if not manager then return end
	for _, container in ipairs(manager.barContainers) do
		hooksecurefunc(container, "Show", function(self)
			if not WantBlizzardBar() and self:IsShown() then
				hiddenByUs[self] = true
				self:Hide()
			end
		end)
	end
end

local function Seen(set)
	for frame in pairs(set) do
		if frame:IsVisible() then return true end
	end
	return false
end

function ns.SetupBar()
	stood = Stand()
	for _, bar in ipairs(ExpBars()) do Hook(bar) end
	for _, bar in ipairs(RepBars()) do HookRep(bar) end
	HookBlizzardBar()
	ns.ApplyBlizzardBar()
	Shy:On("SHY_THEME", function()
		if ns.Style() ~= "shy" then return end
		for bar in pairs(bars) do UpdateBar(bar) end
		for bar in pairs(repBars) do UpdateRepBar(bar) end
	end)
	-- Rates and times change even when you gain nothing.
	C_Timer.NewTicker(10, Shy.Clocked("xp: rates as time goes", function()
		if Seen(bars) or Seen(repBars) or Seen(ns.cards) or (ns.Under and ns.Under.Seen and ns.Under.Seen()) then
			ns.Update()
		end
	end))
end
