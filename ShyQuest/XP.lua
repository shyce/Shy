-- Your XP in the quest window (the "card") and the simple tracker, and XP amounts on steps. Does nothing without ShyXP,
-- and calls only what ShyXP/API.lua lists.
--
-- The "strip" is the block at the bottom with your level and ShyXP's bar. Past your XP the bar has two bands: XP from
-- quests ready to turn in, then from the rest of your log. The text under it says both, each next to its band's color.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors

local X = {}
ns.XP = X

local PAD = 10
local HEIGHT = 42
local REP_ROW = 26           -- extra height for the reputation row
local STRIP = {
	top = -14, under = -30,   -- the middle of each line, from the strip's top
	bar = 10,                 -- height
	gap = 8,                  -- around the bar, and at least this between the time left and the quest XP
	pip = 6, lead = 4,        -- the color swatch before each quest XP amount, and the gap after it
	apart = 12,               -- between the two amounts
	repTop = -4, repUnder = -17,   -- the middle of each line, from the reputation row's top
	repBar = 6,                    -- height
}
local EVERY = 5              -- seconds between refreshes, for the time left
local stale, refreshed = true, 0

local function Other()
	local xp = Shy.addons.XP
	if xp and xp.Stats and xp.CreateBar then return xp end
end

local function Levelling()
	local xp = Other()
	return xp ~= nil and xp.Stats.Active()
end

-- The reputation you're tracking, as xp:Reputation returns it (ShyXP/API.lua), or nil.
local function Watched()
	local xp = Other()
	return xp and xp.Reputation and xp:Reputation(true) or nil
end

-- Whether ShyXP is set to show its bars with your quests.
local function Here()
	local xp = Other()
	return xp ~= nil and (not xp.IsOn or xp:IsOn())
end

-- At max level only a tracked reputation is left to show.
local function Carried()
	return Here() and (Levelling() or Watched() ~= nil)
end

-- XP and a reputation: the reputation gets a second row.
local function Both()
	return Levelling() and Watched() ~= nil
end

function X.StripWanted()
	return Carried()
end

function X.OnSteps()
	return T.db.xp.steps and Levelling()
end

-- Step text

function X.Worth(id)
	if not X.OnSteps() then return nil end
	local xp = GetQuestLogRewardXP(id)
	return xp and xp > 0 and xp or nil
end

-- "+1,250 XP" for a turn-in, or nil.
function X.WorthRight(id)
	local xp = X.Worth(id)
	return xp and ("+%s XP"):format(Other().Stats.Number(xp)) or nil
end

-- The level you'd reach by turning in all these quests, or nil if they're not enough.
function X.LevelsTo(ids)
	if not X.OnSteps() then return nil end
	local total = 0
	for _, id in ipairs(ids) do total = total + (X.Worth(id) or 0) end
	local cur, max, level = Other().Stats.Progress()
	if total > 0 and cur + total >= max then return level + 1 end
end

-- The XP and time left for a guide's "grind to" step. `spec` is what the step asks for:
--   "14"        level 14
--   "14+1140"   1140 XP into level 14
--   "14-1200"   1200 XP short of level 14
--   "14.5"      halfway through level 14
-- Returns "" if it's more than a level away: the game only tells us how much XP the current level takes.
function X.ToGo(spec)
	if not X.OnSteps() then return "" end
	local S = Other().Stats
	local level, offset = spec:match("(%d+)([%+%.%-]?%d*)")
	level, offset = tonumber(level), tonumber(offset) or 0
	if not level then return "" end
	local cur, max, mine = S.Progress()
	local left
	if offset < 0 and mine == level - 1 then
		left = max + offset - cur
	elseif offset >= 1 and mine == level then
		left = offset - cur
	elseif offset > 0 and offset < 1 and mine == level then
		left = max * offset - cur
	elseif offset == 0 and mine == level - 1 then
		left = max - cur
	end
	if not left or left <= 0 then return "" end
	local text = ("%s XP to go"):format(S.Number(left))
	local pace = S.Pace()
	if pace and pace > 0 then text = text .. ", about " .. S.Duration(left / pace * 3600) end
	return "  " .. UI.Wrap(C.dim, text)
end

-- Marks the current step's XP target on ShyXP's bars, or clears it if the target isn't on this level. A plain level
-- ("14") gets no mark, since that's the end of the bar.
function X.Goal()
	local xp = Other()
	if not (xp and xp.SetGoal) then return end
	local level, target
	if X.OnSteps() and ns.Guide then
		local S = xp.Stats
		for _, entry in ipairs(ns.Guide.active or {}) do
			for _, part in ipairs(entry.parts or {}) do
				local element = part.element
				if not level and element.command == "xp" and part.can and not part.done then
					local want, offset = (element.args or ""):match("(%d+)([%+%.%-]?%d*)")
					want, offset = tonumber(want), tonumber(offset) or 0
					local cur, max, mine = S.Progress()
					if want and offset < 0 and mine == want - 1 then
						level, target = mine, max + offset
					elseif want and offset >= 1 and mine == want then
						level, target = mine, offset
					elseif want and offset > 0 and offset < 1 and mine == want then
						level, target = mine, max * offset
					end
				end
			end
		end
	end
	xp:SetGoal(level, target)
end

-- The strip

local function CreateStrip(card)
	local xp = Other()
	local S = xp.Stats
	local strip = CreateFrame("Frame", nil, card)
	strip:SetHeight(HEIGHT)
	-- 2635 is "2.6k". The tooltip has the full number.
	local function Short(n)
		if n >= 1e6 then return ("%.1fm"):format(n / 1e6) end
		if n >= 1000 then return ("%.1fk"):format(n / 1e3) end
		return S.Number(n)
	end

	strip.rule = strip:CreateTexture(nil, "ARTWORK")
	strip.rule:SetHeight(1)
	strip.rule:SetPoint("TOPLEFT", PAD, 0)
	strip.rule:SetPoint("TOPRIGHT", -PAD, 0)
	UI.Paint(strip.rule, C.rowEdge, 0.8)

	strip.level = UI.Text(strip, "", UI.TYPE.card, true)
	strip.level:SetPoint("LEFT", strip, "TOPLEFT", PAD, STRIP.top)
	strip.percent = UI.Text(strip, "", UI.TYPE.body, true, C.hot)
	strip.percent:SetPoint("RIGHT", strip, "TOPRIGHT", -PAD, STRIP.top)

	strip.bar = xp:CreateBar(strip)
	strip.bar:SetHeight(STRIP.bar)
	strip.bar:SetPoint("LEFT", strip.level, "RIGHT", STRIP.gap, -1)
	strip.bar:SetPoint("RIGHT", strip.percent, "LEFT", -STRIP.gap, -1)

	-- A quest XP amount: a color swatch, then "2.6k ready".
	local function Figure(word)
		local figure = UI.Text(strip, "", UI.TYPE.note, false, C.dim)
		figure.word = word
		figure.pip = strip:CreateTexture(nil, "ARTWORK")
		figure.pip:SetSize(STRIP.pip, STRIP.pip)
		figure.pip:SetPoint("RIGHT", figure, "LEFT", -STRIP.lead, 0)
		return figure
	end
	strip.ready, strip.log = Figure("ready"), Figure("in log")
	strip.eta = UI.Text(strip, "", UI.TYPE.note, false, C.dim)
	strip.eta:SetWordWrap(false)

	-- Shows an amount at the right end, or left of `after`. With no XP it's hidden.
	-- Returns the leftmost amount shown, and the width this one takes.
	local function Stand(figure, xp, color, after)
		local on = xp > 0
		figure:SetShown(on)
		figure.pip:SetShown(on)
		if not on then return after, 0 end
		figure:SetText(UI.Wrap(C.text, Short(xp)) .. " " .. figure.word)
		figure.pip:SetColorTexture(color[1], color[2], color[3], 1)
		if figure.after ~= (after or false) then
			figure.after = after or false
			figure:ClearAllPoints()
			if after then
				figure:SetPoint("RIGHT", after.pip, "LEFT", -STRIP.apart, 0)
			else
				figure:SetPoint("RIGHT", strip, "TOPRIGHT", -PAD, STRIP.under)
			end
		end
		return figure, figure:GetStringWidth() + STRIP.lead + STRIP.pip + (after and STRIP.apart or 0)
	end

	-- The whole strip as a reputation bar, for when there's no XP to gain.
	local function Reputation(self, rep)
		self.level:SetText(UI.Wrap(rep.color, rep.word))
		self.percent:SetText(("%d%%"):format(math.floor(rep.into / rep.span * 100)))
		self.bar:Update()
		Stand(self.log, 0)
		Stand(self.ready, 0)
		if self.bound ~= false then
			self.bound = false
			self.eta:ClearAllPoints()
			self.eta:SetPoint("LEFT", self, "TOPLEFT", PAD, STRIP.under)
			self.eta:SetPoint("RIGHT", self, "TOPRIGHT", -PAD, STRIP.under)
		end
		local left = ""
		if rep.next then
			left = (rep.eta and ("~" .. S.Duration(rep.eta)) or Short(rep.span - rep.into)) .. " to " .. rep.next
		end
		self.eta:SetText(UI.Wrap(C.text, rep.name) .. (left ~= "" and ("  " .. left) or ""))
	end

	-- The reputation row under the XP.
	local function Second(self, rep)
		local row = self.second
		if not row then
			row = CreateFrame("Frame", nil, self)
			row:SetPoint("TOPLEFT", 0, -HEIGHT)
			row:SetPoint("TOPRIGHT", 0, -HEIGHT)
			row:SetHeight(REP_ROW)
			row.percent = UI.Text(row, "", UI.TYPE.note, true, C.hot)
			row.percent:SetPoint("RIGHT", row, "TOPRIGHT", -PAD, STRIP.repTop)
			row.bar = xp:CreateBar(row, "rep")
			row.bar:SetHeight(STRIP.repBar)
			-- Anchored to the XP bar so both are the same width. `drop` puts its middle on repTop. The 1 is the XP
			-- bar's offset.
			local drop = (HEIGHT - STRIP.repTop - STRIP.repBar / 2) - (1 - STRIP.top + STRIP.bar / 2)
			row.bar:SetPoint("TOPLEFT", self.bar, "BOTTOMLEFT", 0, -drop)
			row.bar:SetPoint("TOPRIGHT", self.bar, "BOTTOMRIGHT", 0, -drop)
			row.left = UI.Text(row, "", UI.TYPE.note, false, C.dim)
			row.left:SetPoint("RIGHT", row, "TOPRIGHT", -PAD, STRIP.repUnder)
			row.name = UI.Text(row, "", UI.TYPE.note, false, C.text)
			row.name:SetWordWrap(false)
			row.name:SetPoint("LEFT", row, "TOPLEFT", PAD, STRIP.repUnder)
			row.name:SetPoint("RIGHT", row.left, "LEFT", -STRIP.gap, 0)
			row:EnableMouse(true)
			row:SetScript("OnEnter", function(r) xp:ShowTooltip(r, "rep") end)
			row:SetScript("OnLeave", function(r) UI.TipHide(r) end)
			row:SetScript("OnMouseUp", function(r, button)
				if button == "RightButton" then xp:TrackMenu(r) end
			end)
			self.second = row
		end
		row.percent:SetText(("%d%%"):format(math.floor(rep.into / rep.span * 100)))
		row.bar:Update()
		row.name:SetText(rep.name .. "  " .. UI.Wrap(rep.color, rep.word))
		local left = ""
		if rep.next then
			left = UI.Wrap(C.text, rep.eta and ("~" .. S.Duration(rep.eta)) or Short(rep.span - rep.into)) .. " to " .. rep.next
		end
		row.left:SetText(left)
		-- No room for both: drop the standing. The text at the right already names the next one.
		local room = row:GetWidth() - PAD * 2 - row.left:GetStringWidth() - STRIP.gap
		if room > 0 and row.name:GetUnboundedStringWidth() > room then row.name:SetText(rep.name) end
		row:Show()
	end

	function strip:Refresh()
		local levelling = S.Active()
		self.bar.source = levelling and "xp" or "rep"
		local rep = Watched()
		self:SetHeight(X.Height())
		if not levelling then
			if self.second then self.second:Hide() end
			if rep then Reputation(self, rep) end
			return
		end
		if rep then Second(self, rep) elseif self.second then self.second:Hide() end
		local cur, max, level = S.Progress()
		self.level:SetText(tostring(level))
		self.percent:SetText(("%d%%"):format(math.floor(cur / max * 100)))
		self.bar:Update()

		-- `whole` includes `ready`, so it only shows when it's more.
		local ready, whole = (S.QuestXP()), (S.LogXP())
		local readyColor, logColor = S.QuestColors()
		local first, logRoom = Stand(self.log, whole > ready and whole or 0, logColor, nil)
		local readyRoom
		first, readyRoom = Stand(self.ready, ready, readyColor, first)

		-- Ends where the amounts start, so it never runs over them.
		if self.bound ~= (first or false) then
			self.bound = first or false
			self.eta:ClearAllPoints()
			self.eta:SetPoint("LEFT", self, "TOPLEFT", PAD, STRIP.under)
			if first then
				self.eta:SetPoint("RIGHT", first.pip, "LEFT", -STRIP.gap, 0)
			else
				self.eta:SetPoint("RIGHT", self, "TOPRIGHT", -PAD, STRIP.under)
			end
		end
		local eta = S.TimeToLevel()
		local left = UI.Wrap(C.text, eta and ("~" .. S.Duration(eta)) or Short(max - cur))
		self.eta:SetText(left .. " to go")
		local room = self:GetParent():GetWidth() - PAD * 2 - logRoom - readyRoom - (first and STRIP.gap or 0)
		-- Too long: drop "to go". The parent can have no width yet.
		if room > 0 and self.eta:GetUnboundedStringWidth() > room then self.eta:SetText(left) end
	end

	strip:EnableMouse(true)
	strip:SetScript("OnEnter", function(self) xp:ShowTooltip(self, self.bar.source) end)
	strip:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	strip:SetScript("OnMouseUp", function(self, button)
		if button == "RightButton" and xp.TrackMenu then xp:TrackMenu(self) end
	end)
	return strip
end

local holders = {}           -- every frame with a strip

-- Returns the strip of `card` (the quest window or the simple tracker's list), or nil if there's nothing to show.
-- The caller places it.
function X.Strip(card)
	if not X.StripWanted() then
		if card.strip then card.strip:Hide() end
		return nil
	end
	if not card.strip then
		card.strip = CreateStrip(card)
		holders[card] = true
		if X.onStrip then X.onStrip(card, card.strip) end
	end
	return card.strip
end

function X.Height()
	return HEIGHT + (Both() and REP_ROW or 0)
end

-- Makes ShyXP hide its bars while the quest window or the simple tracker shows them.
function X.Apply()
	local xp = Other()
	local tracker = ns.OurTracker ~= nil and ns.OurTracker.Wanted()
	if xp then xp:SetDocked("ShyQuest", (T.db.card.shown or tracker) and Carried() or false) end
	stale = true
end

function X.Share()
	local xp = Other()
	if xp then xp:Share() end
end

-- Runs at login, also without ShyXP, because ShyXP can be turned on later. It fires SHY_XP_SWITCH then.
function X.Setup()
	X.Apply()
	Shy:On("SHY_XP_DOCKED", function()
		X.Apply()
		ns.ApplyCard()
	end)
	-- ShyXP's bars were moved here or away.
	Shy:On("SHY_XP_SWITCH", function()
		X.Apply()
		ns.ApplyCard()
	end)
	-- The bars changed between XP, a reputation and nothing.
	Shy:On("SHY_XP_MODE", function()
		X.Apply()
		ns.ApplyCard()
	end)

	local events = CreateFrame("Frame")
	-- Not PLAYER_LEVEL_UP: UnitLevel still returns the old level then.
	for _, event in ipairs({ "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_CHANGED", "PLAYER_UPDATE_RESTING", "UPDATE_FACTION" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", function(_, event)
		stale = true
		if event == "UPDATE_FACTION" or not Other() then return end
		-- Every kill gives XP, so don't rebuild the route for it. Guide.lua does that itself when a step waits on XP.
		if event ~= "UPDATE_EXHAUSTION" and event ~= "PLAYER_UPDATE_RESTING" then
			-- A new level changes which quests are too high or gray.
			if event == "PLAYER_LEVEL_CHANGED" then ns.Refresh() end
			X.Goal()
			-- Only turn-in rows show XP, so without one there's nothing to redraw.
			local handIn = false
			for _, stop in ipairs(ns.Route and ns.Route.stops or {}) do
				if stop.kind == "turnin" then
					handIn = true
					break
				end
			end
			if handIn and ns.Recount then ns.Recount() end
		end
	end)
	if ns.Guide and ns.Guide.OnLive then ns.Guide.OnLive(X.Goal) end

	-- The time to level changes without any event.
	ns.OnRoute(function(rebuilt)
		local now = GetTime()
		if not (stale or rebuilt or now - refreshed >= EVERY) then return end
		stale, refreshed = false, now
		for holder in pairs(holders) do
			if holder.strip:IsShown() then holder.strip:Refresh() end
		end
	end)
end
