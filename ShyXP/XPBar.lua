-- The XP bar widget: used in the stats window, under the action bars and on the quest window.
-- Layers: rested XP, what the whole quest log would add, what the quests ready to hand in add, the fill,
-- bubble dividers, a spark on each gain. The two quest bands start at the fill's end: the ready one reaches
-- where handing in would put you, the log's goes on from there to where every quest done would.
-- It shows what the bar is on (S.Mode): XP, or the reputation you track (the fill alone, through the
-- standing). bar.source = "xp" or "rep" holds it to one (over the game's own bar of that kind).

local ADDON, ns = ...
local T, S = ns.T, ns.Stats
local B, UI, Theme = Shy.Brand, Shy.UI, Shy.Theme

local BUBBLES = 20
local BAND = { rested = 0.3, resting = 0.55, ready = 0.6, log = 0.55 }   -- how solid each band is (resting: the rested band while you rest)

ns.bars = setmetatable({}, { __mode = "k" })   -- every bar made, for the goal to reach them all

local function Rested() return B.Ramp(1) end
local WHITE = { 1, 1, 1 }

-- The fill's color. Washed, the wash over the look's art wears it and the fill under it goes white: the two multiply
-- to the same color, and the art over the full part takes it too.
local function Color(bar, color)
	if bar.wash and bar.wash.on then
		UI.Tint(bar.fill, WHITE)
		UI.Tint(bar.wash, color)
	else
		UI.Tint(bar.fill, color)
	end
end

-- A bar in the make a look dresses the game's own bars in (UI.PieceDress "xp"): its ground, what rest will add, the
-- fill by what it shows, the rested mark and its frame over them, each cut from the look's art. Ours stays under it,
-- unseen: it still eases the fill and lights a gain.
local Dressed = {}
function Dressed.Build(bar)
	local d = { ticks = {} }
	d.coming = bar:CreateTexture(nil, "BACKGROUND", nil, 0)
	d.coming:SetPoint("TOPLEFT")
	d.coming:SetPoint("BOTTOMLEFT")
	d.coming:Hide()
	d.ground = UI.DressThree(bar, "BACKGROUND", 1)
	d.fill = UI.DressThree(bar, "ARTWORK", 6)
	d.fill.squeeze = true
	d.frame = UI.DressThree(bar, "OVERLAY", 0)
	d.pip = bar:CreateTexture(nil, "OVERLAY", nil, 4)
	d.pip:Hide()
	return d
end
function Dressed.Show(d, on)
	d.ground:SetShown(on)
	d.fill:SetShown(on)
	d.frame:SetShown(on)
	for _, t in ipairs(d.ticks) do t:SetShown(on) end
	if not on then
		d.coming:Hide()
		d.pip:Hide()
	end
end
-- Sized by the bar's height: every measure of the dress is for a bar `tall` high.
function Dressed.Lay(bar)
	local D, d = bar.dress, bar.dressed
	local w, tall = bar:GetWidth(), bar:GetHeight()
	if not (w and tall) or w <= 0 or tall <= 0 then return end
	if d.w == w and d.tall == tall and d.of == D then return end
	d.w, d.tall, d.of = w, tall, D
	local k = tall / D.tall
	local F = D.frame
	d.k, d.rest = k, nil
	d.ground:Stand(bar, 0, 0, tall, k)
	d.ground:SetWidth(w)
	d.fill:Stand(bar, 0, 0, tall, k)
	d.frame:Stand(bar, -F.left * k, -F.top * k, F.tall * k, k)
	d.frame:SetWidth(w + (F.left + F.right) * k)
	for i, t in ipairs(d.ticks) do
		t:ClearAllPoints()
		t:SetSize((F.tick[2] - F.tick[1]) * k, F.tall * k)
		t:SetPoint("TOP", bar, "TOPLEFT", w * i / (F.ticks + 1), F.top * k)
	end
	d.pip:SetSize(D.pip.w * k, D.pip.h * k)
end
-- The fill's art for what the bar shows now: a reputation's by standing, experience's by whether you are rested.
function Dressed.Art(bar)
	local F = bar.dress.fill
	if (bar.source or S.Mode()) == "rep" then return F.rep[bar.lastReaction] or F.rep[#F.rep] end
	return GetRestState() == F.rest and F.rested or F.xp
end
-- The fill as far as it has eased, in a bar `width` wide; what rest will add, and its mark, to where rest reaches.
function Dressed.Step(bar, width)
	local D, d = bar.dress, bar.dressed
	Dressed.Lay(bar)
	local art = Dressed.Art(bar)
	if d.art ~= art then
		d.art = art
		d.fill:Wear(D, art, D.fill.capL, D.fill.capR)
	end
	d.fill:SetWidth(bar.shown * width)
	-- (Rest that reaches past the level shows no stretch, and the mark stays off the bar's very ends.)
	local rest, P = bar.restShare, D.pip
	if rest == d.rest and width == d.restIn then return end
	d.rest, d.restIn = rest, width
	local coming = rest ~= nil and rest <= 1
	d.coming:SetShown(coming)
	if coming then
		UI.DressCut(d.coming, D, D.coming.art, 0, rest * d.comingArt)
		d.coming:SetWidth(rest * width)
	end
	local pip = rest ~= nil and rest >= P.least and rest <= P.most
	d.pip:SetShown(pip)
	if pip then
		d.pip:ClearAllPoints()
		d.pip:SetPoint("CENTER", bar, "LEFT", rest * width, P.y * d.k)
	end
end
function Dressed.Wear(bar, D)
	if bar.dress == D then
		if D then Dressed.Lay(bar) end
		return
	end
	bar.dress = D
	local d = bar.dressed
	-- (Hidden, not clear: a new color sets a texture's alpha again.)
	bar.fill:SetShown(not D)
	bar.gloss:SetShown(not D)
	if not D then
		if d then Dressed.Show(d, false) end
		return
	end
	if not d then
		d = Dressed.Build(bar)
		bar.dressed = d
	end
	local F = D.frame
	d.ground:Wear(D, D.ground.art, D.ground.cap, D.ground.cap)
	d.frame:Wear(D, F.art, F.capL, F.capR, F.run[1], F.run[2])
	for i = 1, F.ticks do
		local t = d.ticks[i] or bar:CreateTexture(nil, "OVERLAY", nil, 1)
		d.ticks[i] = t
		UI.DressCut(t, D, F.art, F.tick[1], F.tick[2])
	end
	UI.DressArt(d.pip, D, D.pip.art)
	d.comingArt = UI.DressArt(d.coming, D, D.coming.art) or 1
	d.art, d.of, d.rest = nil, nil, nil
	Dressed.Show(d, true)
	Dressed.Lay(bar)
end

-- bare: no edge or ground of its own, the fill to its very edges (a frame round it draws them: Under.lua).
function ns.CreateXPBar(parent, bare)
	local bar = CreateFrame("Frame", nil, parent)
	local inset = bare and 0 or 1
	if not bare then UI.Skin(bar) end

	local function Band(sublevel)
		local t = bar:CreateTexture(nil, "ARTWORK", nil, sublevel)
		t:SetPoint("TOPLEFT", inset, -inset)
		t:SetPoint("BOTTOMLEFT", inset, inset)
		t:SetWidth(1)
		return t
	end
	bar.rested = Band(0)
	UI.Paint(bar.rested, Rested, BAND.rested)
	bar.log = Band(1)     -- colored in Update from logColor
	bar.log:Hide()
	bar.quest = Band(2)   -- colored in Update from questColor
	bar.quest:Hide()
	bar.fill = Band(3)
	Shy.Skin.Hatch(bar.fill)   -- the bars' fill of the theme's look, or the one picked, kept current by the kit
	UI.Tint(bar.fill, Theme.Accent)
	bar.tint = Theme.Accent   -- the fill's color: the accent for XP, a reputation's standing for it

	-- Under a look's raised art (Under.lua): a wash over that art over the full part (UI.Wash). `over`: the art's
	-- frame, nil for none. Gives the level the wash stands at, nil while it is away.
	function bar:Wash(over)
		if not self.wash then
			if not over then return nil end
			self.wash = UI.Wash(self, function()
				if not self.surge then Color(self, self.tint) end
			end)
			self.wash:SetPoint("TOPLEFT", self.fill)
			self.wash:SetPoint("BOTTOMRIGHT", self.fill)
		end
		if not UI.WashOver(self.wash, over) then return nil end
		return self.wash.holder:GetFrameLevel()
	end

	bar.gloss = bar:CreateTexture(nil, "ARTWORK", nil, 4)
	UI.Mipped(bar.gloss, UI.GLOSS)
	bar.gloss:SetAllPoints(bar.fill)

	bar.spark = bar:CreateTexture(nil, "OVERLAY", nil, 2)
	bar.spark:SetAtlas("honorsystem-bar-spark")
	bar.spark:SetBlendMode("ADD")
	bar.spark:SetPoint("CENTER", bar.fill, "RIGHT")
	bar.spark:SetAlpha(0)

	bar.text = bar:CreateFontString(nil, "OVERLAY")
	UI.TitleFace(bar.text, UI.TYPE.note, "OUTLINE")
	bar.text:SetPoint("CENTER", 0, 1)
	bar.text:Hide()

	-- The goal (ns.goal, xp:SetGoal: a guide's grind target): a tick where it stands on this level.
	bar.goal = bar:CreateTexture(nil, "OVERLAY", nil, 3)
	bar.goal:SetColorTexture(1, 1, 1, 0.9)
	bar.goal:SetWidth(2)
	bar.goal:Hide()
	ns.bars[bar] = true

	bar.bubbles = {}
	-- Laid out again only when the bar's size or the bubbles setting has changed.
	local laid = {}
	local function LayoutBubbles()
		local w, h, per = bar:GetWidth(), bar:GetHeight(), UI.Per(bar)
		-- (Dressed, the dress's frame has the marks: none of ours.)
		local on = T.db.bubbles and not bar.dress
		if laid.w == w and laid.h == h and laid.per == per and laid.on == on then return end
		laid.w, laid.h, laid.per, laid.on = w, h, per, on
		bar.spark:SetSize(math.max(10, h * 1.4), h * 2.2)
		-- Each line one screen pixel wide on a whole pixel, so all nineteen look the same.
		local thin = per and 1 / per or 1
		for i = 1, BUBBLES - 1 do
			local line = bar.bubbles[i]
			if not line then
				line = bar:CreateTexture(nil, "OVERLAY", nil, 1)
				line:SetColorTexture(0, 0, 0, UI.SEAM_DARK)
				bar.bubbles[i] = line
			end
			local x = UI.Px(w * i / BUBBLES, per)
			line:SetWidth(thin)
			line:ClearAllPoints()
			line:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -inset)
			line:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x, inset)
			line:SetShown(on)
		end
	end
	-- In a look's own make of the game's bar (UI.PieceDress "xp"), in place of ours. nil: ours again.
	function bar:Dress(D)
		if self.dress == D and not D then return end
		Dressed.Wear(self, D)
		LayoutBubbles()
		self:Wake()
	end
	-- The fill eases toward its targets on the bar's OnUpdate, which runs only while something moves
	-- (the fill, a gain's spark, a level's surge of color): a bar at rest costs nothing a frame.
	local Step
	function bar:Wake()
		self:SetScript("OnUpdate", Step)
	end
	bar:SetScript("OnSizeChanged", function(self)
		LayoutBubbles()
		if self.dress then Dressed.Lay(self) end
		self:Wake()
	end)

	-- Sets targets; OnUpdate eases the fill toward them.
	function bar:Update()
		if (self.source or S.Mode()) == "rep" then
			local into, span, data = ns.Rep.Progress()
			if not data then return end
			local _, color = ns.Rep.Standing(data.reaction)
			if self.tint ~= color then
				self.tint = color
				if not self.surge then Color(self, color) end
			end
			self.target = into / span
			self.restedTarget, self.questTarget, self.logTarget = self.target, self.target, self.target
			self.goalShare, self.restShare = nil, nil
			-- A standing gained: the fill starts again from empty, in a surge of color.
			if self.lastReaction and self.lastFaction == data.factionID and data.reaction > self.lastReaction then
				self.shown = 0
				self.surge = 2.5
				self.pulse = 1
			elseif self.lastStanding and self.lastFaction == data.factionID and data.currentStanding > self.lastStanding then
				self.pulse = 1
			elseif self.lastFaction ~= data.factionID then
				self.shown = nil
			end
			self.lastFaction, self.lastReaction, self.lastStanding = data.factionID, data.reaction, data.currentStanding
			self.lastXP, self.lastLevel = nil, nil
			LayoutBubbles()
			self:Wake()
			return
		end
		self.lastFaction, self.lastReaction, self.lastStanding = nil, nil, nil
		if self.tint ~= Theme.Accent then
			self.tint = Theme.Accent
			if not self.surge then Color(self, Theme.Accent) end
		end
		local cur, max, level = S.Progress()
		local rested = GetXPExhaustion() or 0
		local ready, whole = (S.QuestXP()), (S.LogXP())
		-- Resting (an inn, a city, the camp): the rested band lights up.
		local resting = ns.Rest ~= nil and ns.Rest.Resting() or false
		if self.resting ~= resting then
			self.resting = resting
			UI.Paint(self.rested, Rested, resting and BAND.resting or BAND.rested)
		end
		self.target = cur / max
		self.restedTarget = math.min(1, (cur + rested) / max)
		-- (How far rest reaches, past the level too: nil with none.)
		self.restShare = rested > 0 and (cur + rested) / max or nil
		self.questTarget = math.min(1, (cur + ready) / max)
		self.logTarget = math.min(1, (cur + whole) / max)
		local c, l = S.QuestColors()
		self.quest:SetColorTexture(c[1], c[2], c[3], BAND.ready)
		self.log:SetColorTexture(l[1], l[2], l[3], BAND.log)
		if self.lastLevel and level > self.lastLevel then
			self.shown = 0
			self.surge = 2.5
			self.pulse = 1
		elseif self.lastXP and cur > self.lastXP then
			self.pulse = 1
		end
		self.lastXP, self.lastLevel = cur, level
		local goal = ns.goal
		self.goalShare = goal and goal.level == level and goal.xp > cur and goal.xp <= max and goal.xp / max or nil
		LayoutBubbles()
		self:Wake()
	end

	function Step(self, dt)
		if not self.target then
			self:SetScript("OnUpdate", nil)
			return
		end
		self.shown = self.shown or self.target
		self.shown = self.shown + (self.target - self.shown) * math.min(1, dt * 6)
		-- Within a ten-thousandth of the way it is there (under a pixel on any bar).
		if math.abs(self.target - self.shown) < 0.0001 then self.shown = self.target end
		local width = self:GetWidth() - 2 * inset
		if width <= 0 then
			self:SetScript("OnUpdate", nil)
			return
		end
		self.fill:SetWidth(math.max(1, self.shown * width))
		self.rested:SetWidth(math.max(1, self.restedTarget * width))
		-- (Dressed, the bar shows what the dress's does: rest by its own stretch and mark, no bands of ours.)
		local dressed = self.dress ~= nil
		self.rested:SetShown(not dressed and self.restedTarget > self.target)
		if dressed then Dressed.Step(self, width) end
		-- The ready band lies over the log's, so the log's shows only past it: what is still to be done.
		local bands = T.db.questOverlay and not dressed
		self.quest:SetWidth(math.max(1, self.questTarget * width))
		self.quest:SetShown(bands and self.questTarget > self.target)
		self.log:SetWidth(math.max(1, self.logTarget * width))
		self.log:SetShown(bands and self.logTarget > self.questTarget)
		if self.goalShare then
			self.goal:ClearAllPoints()
			self.goal:SetPoint("TOP", self, "TOPLEFT", inset + self.goalShare * width, -inset)
			self.goal:SetPoint("BOTTOM", self, "BOTTOMLEFT", inset + self.goalShare * width, inset)
			self.goal:Show()
		else
			self.goal:Hide()
		end
		if self.pulse then
			self.pulse = self.pulse - dt * 1.5
			self.spark:SetAlpha(math.max(0, self.pulse))
			if self.pulse <= 0 then self.pulse = nil end
		end
		if self.surge then
			self.surge = self.surge - dt
			if self.surge > 0 then
				-- (Washed, the wash carries it: the fill under it stays white.)
				local carrier = self.wash and self.wash.on and self.wash or self.fill
				if carrier ~= self.fill then self.fill:SetVertexColor(1, 1, 1) end
				carrier:SetVertexColor(B.Cycle(GetTime() * 1.6))
			else
				self.surge = nil
				Color(self, self.tint)   -- re-bind to its color after the direct SetVertexColor
			end
		end
		if self.shown == self.target and not self.pulse and not self.surge then self:SetScript("OnUpdate", nil) end
	end
	bar:Wake()

	return bar
end

-- A bar's words in two parts, for its two ends: what it is, and how far along. "Level 23" | "64.2% · ~1h 12m to 24";
-- "Stormwind Honored" | "45.0% · 6,600 to Revered". (The standing in the bar's own ink: its color is the fill it lies on.)
function ns.BarParts(source)
	local dot = "  \194\183  "
	if source == "rep" then
		local into, span, data = ns.Rep.Progress()
		if not data then return "", "" end
		local word = ns.Rep.Standing(data.reaction)
		local right = ("%.1f%%"):format(into / span * 100)
		local next_ = ns.Rep.Next(data.reaction)
		local eta = ns.Rep.TimeToNext()
		if next_ then right = right .. dot .. (eta and ("~" .. S.Duration(eta)) or S.Number(span - into)) .. " to " .. next_ end
		return data.name .. "  " .. word, right
	end
	local cur, max, level = S.Progress()
	local eta = S.TimeToLevel()
	local right = ("%.1f%%"):format(cur / max * 100) .. dot
		.. (eta and ("~" .. S.Duration(eta) .. " to " .. (level + 1)) or (S.Number(max - cur) .. " to go"))
	return "Level " .. level, right
end

-- "Level 23 · 64.2% · 7.2 bubbles to go · ~1h 12m"; "Stormwind · Honored 45.0% · 6,600 to Revered · ~2h"
function ns.BarText(source)
	if (source or S.Mode()) == "rep" then
		local into, span, data = ns.Rep.Progress()
		if not data then return "" end
		local parts = { data.name, ("%s %.1f%%"):format((ns.Rep.Standing(data.reaction)), into / span * 100) }
		local next_ = ns.Rep.Next(data.reaction)
		if next_ then parts[#parts + 1] = S.Number(span - into) .. " to " .. next_ end
		local eta = ns.Rep.TimeToNext()
		if eta then parts[#parts + 1] = "~" .. S.Duration(eta) end
		return table.concat(parts, "  \194\183  ")
	end
	local cur, max, level = S.Progress()
	local parts = { "Level " .. level, ("%.1f%%"):format(cur / max * 100) }
	if T.db.bubbles then parts[#parts + 1] = ("%.1f bubbles to go"):format(S.Bubbles()) end
	local eta = S.TimeToLevel()
	if eta then parts[#parts + 1] = "~" .. S.Duration(eta) end
	return table.concat(parts, "  \194\183  ")
end
