-- The bar widget, used everywhere our bars are. It shows XP or the tracked reputation: bar.source is "xp" or "rep", or
-- nil to follow S.Mode().
--
-- Some looks have art for the XP bar (UI.PieceDress "xp"). It's called the dress here, and replaces our fill,
-- rested band and bubble lines.

local ADDON, ns = ...
local T, S = ns.T, ns.Stats
local B, UI, Theme = Shy.Brand, Shy.UI, Shy.Theme

local BUBBLES = 20
local STRETCH = { fewest = 5, least = 20 }   -- fewest bubbles to draw, and the narrowest one in units
local BAND = { rested = 0.3, resting = 0.55, ready = 0.6, log = 0.55 }   -- opacity. resting: rested XP while you rest

ns.bars = setmetatable({}, { __mode = "k" })

-- How many bubbles to draw on a bar `w` wide: `most`, halved until each is at least `least` wide, but never under 5.
local function Stretches(w, most, least)
	while most > STRETCH.fewest and w / most < least do most = most / 2 end
	return most
end

local function Rested() return B.Ramp(1) end
local WHITE = { 1, 1, 1 }

-- With a wash (see bar:Wash), the wash gets the color and the fill stays white. The wash multiplies what's under it, so
-- the fill still comes out in that color.
local function Color(bar, color)
	if bar.wash and bar.wash.on then
		UI.Tint(bar.fill, WHITE)
		UI.Tint(bar.wash, color)
	else
		UI.Tint(bar.fill, color)
	end
end

-- The dress: bar.dress is the look's data (`D` below), bar.dressed the textures made for it (`d`).
--   ground, fill, frame   three-part textures (UI.DressThree)
--   coming, pip           where rested XP will take you, and the mark at its end
--   ticks, caps           the bubble lines and the end pieces
local Dressed = {}
function Dressed.Build(bar)
	local d = { ticks = {}, cut = {}, caps = {}, marks = 0 }
	d.coming = bar:CreateTexture(nil, "BACKGROUND", nil, 0)
	d.coming:SetPoint("TOPLEFT")
	d.coming:SetPoint("BOTTOMLEFT")
	d.coming:Hide()
	d.ground = UI.DressThree(bar, "BACKGROUND", 1)
	d.fill = UI.DressThree(bar, "ARTWORK", 6)
	d.fill.squeeze = true
	-- The fill's colors mean something, so the theme never tints them.
	d.fill.tint, d.ground.tint = false, UI.NATIVE_GROUND_LIT
	d.frame = UI.DressThree(bar, "OVERLAY", 0)
	d.pip = bar:CreateTexture(nil, "OVERLAY", nil, 4)
	d.pip:Hide()
	return d
end
function Dressed.Show(d, on)
	d.ground:SetShown(on)
	d.fill:SetShown(on)
	d.frame:SetShown(on)
	-- The last look may have had more ticks, or caps when this one has none.
	local marks, caps = d.marks or 0, d.capped == true
	for i, t in ipairs(d.ticks) do t:SetShown(on and i <= marks) end
	for _, t in ipairs(d.caps) do t:SetShown(on and caps) end
	if not on then
		d.coming:Hide()
		d.pip:Hide()
	end
end
-- The dress's sizes are for a bar D.tall high, so everything is scaled by `k`.
function Dressed.Lay(bar)
	local D, d = bar.dress, bar.dressed
	local w, tall = bar:GetWidth(), bar:GetHeight()
	if not (w and tall) or w <= 0 or tall <= 0 then return end
	if d.w == w and d.tall == tall and d.of == D then return end
	d.w, d.tall, d.of = w, tall, D
	local k = tall / D.tall
	local F = D.frame
	d.k, d.restIn = k, nil   -- nil makes Dressed.Step lay out the rested part again
	d.ground:Stand(bar, 0, 0, tall, k)
	d.ground:SetWidth(w)
	d.fill:Stand(bar, 0, 0, tall, k)
	d.frame:Stand(bar, -F.left * k, -F.top * k, F.tall * k, k)
	d.frame:SetWidth(w + (F.left + F.right) * k)
	local marks = Stretches(w, F.ticks + 1, F.least * k) - 1
	d.marks = marks
	for i, t in ipairs(d.ticks) do t:SetShown(i <= marks) end
	for i = 1, marks do
		local t = d.ticks[i]
		if not t then
			t = bar:CreateTexture(nil, "OVERLAY", nil, 1)
			d.ticks[i] = t
		end
		if d.cut[i] ~= D then
			d.cut[i] = D
			UI.DressCut(t, D, F.art, F.tick[1], F.tick[2])
		end
		t:ClearAllPoints()
		t:SetSize((F.tick[2] - F.tick[1]) * k, F.tall * k)
		t:SetPoint("TOP", bar, "TOPLEFT", w * i / (marks + 1), F.top * k)
	end
	-- Four caps, a top and a bottom at each end: 1 and 2 on the left, 3 and 4 on the right.
	local caps = F.caps
	if caps then
		for i, t in ipairs(d.caps) do
			local right, foot = i > 2, i % 2 == 0
			t:ClearAllPoints()
			t:SetSize(caps.w * k, caps.h * k)
			t:SetPoint("TOP", bar, right and "TOPRIGHT" or "TOPLEFT", (right and -caps.x or caps.x) * k,
				(F.top + caps.y - (foot and caps.h or 0)) * k)
		end
	end
	d.pip:SetSize(D.pip.w * k, D.pip.h * k)
end
-- Returns the fill's art and its color (nil if the look has none): by standing for a reputation, by rested or not for
-- XP. PvP rank and Legacy have no standing, so they use the highest one's.
function Dressed.Art(bar)
	local F = bar.dress.fill
	local colors = F.colors
	if (bar.source or S.Mode()) == "rep" then
		local at = not ns.Rep.Kind() and F.rep[bar.lastReaction] and bar.lastReaction or #F.rep
		return F.rep[at], colors and colors.rep[at]
	end
	local kind = GetRestState() == F.rest and "rested" or "xp"
	return F[kind], colors and colors[kind]
end
-- Runs on every OnUpdate of a dressed bar.
function Dressed.Step(bar, width)
	local D, d = bar.dress, bar.dressed
	Dressed.Lay(bar)
	local art, color = Dressed.Art(bar)
	if d.art ~= art or d.color ~= color then
		d.art, d.color = art, color
		d.fill:Wear(D, art, D.fill.capL, D.fill.capR)
		d.fill:Color(color)
		local c = color or WHITE
		d.coming:SetVertexColor(c[1], c[2], c[3], D.coming.alpha or 1)
	end
	d.fill:SetWidth(bar.shown * width)
	-- Rested XP that goes past this level isn't drawn.
	local rest, P = bar.restShare, D.pip
	if rest == d.rest and width == d.restIn then return end
	d.rest, d.restIn = rest, width
	local coming = rest ~= nil and rest <= 1
	d.coming:SetShown(coming)
	if coming then
		UI.DressCut(d.coming, D, D.coming.art, 0, rest * d.comingArt, false)
		d.coming:SetWidth(rest * width)
	end
	local pip = rest ~= nil and rest >= P.least and rest <= P.most
	d.pip:SetShown(pip)
	if pip then
		d.pip:ClearAllPoints()
		d.pip:SetPoint("CENTER", bar, "LEFT", rest * width, P.y * d.k)
	end
end
-- `D` nil goes back to our default art.
function Dressed.Wear(bar, D)
	if bar.dress == D then
		if D then Dressed.Lay(bar) end
		return
	end
	bar.dress = D
	local d = bar.dressed
	-- Hidden rather than alpha 0, because setting a color resets the alpha.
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
	d.ground:Color(D.ground.color)
	d.frame:Wear(D, F.art, F.capL, F.capR, F.run[1], F.run[2], F.last)
	d.marks, d.capped = 0, F.caps ~= nil   -- Dressed.Lay adds the ticks
	if F.caps then
		for i = 1, 4 do
			local t = d.caps[i] or bar:CreateTexture(nil, "OVERLAY", nil, 2)
			d.caps[i] = t
			UI.DressArt(t, D, i % 2 == 0 and F.caps.foot or F.caps.art)
		end
	end
	UI.DressArt(d.pip, D, D.pip.art)
	d.comingArt = UI.DressArt(d.coming, D, D.coming.art, false, false) or 1
	d.art, d.color, d.of, d.restIn = nil, nil, nil, nil
	Dressed.Show(d, true)
	Dressed.Lay(bar)
end

-- `bare`: no border or background, because the parent draws them.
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
	bar.log = Band(1)     -- XP from the whole log
	bar.log:Hide()
	bar.quest = Band(2)   -- XP from quests ready to turn in
	bar.quest:Hide()
	bar.fill = Band(3)
	Shy.Skin.Hatch(bar.fill)
	UI.Tint(bar.fill, Theme.Accent)
	bar.tint = Theme.Accent

	-- For looks with art on top of the bar, like snow or moss. The wash is a texture that tints that art where the bar is
	-- full. `over`: the art's frame, or nil for none. Returns the wash's frame level, or nil if there's no wash.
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

	-- Marks how much XP to reach on this level (ns.goal, set with xp:SetGoal).
	bar.goal = bar:CreateTexture(nil, "OVERLAY", nil, 3)
	bar.goal:SetColorTexture(1, 1, 1, 0.9)
	bar.goal:SetWidth(2)
	bar.goal:Hide()
	ns.bars[bar] = true

	bar.bubbles = {}
	local laid = {}   -- what the lines were last laid out for
	local function LayoutBubbles()
		local w, h, per = bar:GetWidth(), bar:GetHeight(), UI.Per(bar)
		-- A dress draws other bubble lines.
		local on = T.db.bubbles and not bar.dress
		if laid.w == w and laid.h == h and laid.per == per and laid.on == on then return end
		laid.w, laid.h, laid.per, laid.on = w, h, per, on
		bar.spark:SetSize(math.max(10, h * 1.4), h * 2.2)
		-- One screen pixel wide, on a whole pixel, so all the lines look the same.
		local thin = per and 1 / per or 1
		local count = Stretches(w, BUBBLES, STRETCH.least)
		for i = count, #bar.bubbles do bar.bubbles[i]:Hide() end
		for i = 1, count - 1 do
			local line = bar.bubbles[i]
			if not line then
				line = bar:CreateTexture(nil, "OVERLAY", nil, 1)
				line:SetColorTexture(0, 0, 0, UI.SEAM_DARK)
				bar.bubbles[i] = line
			end
			local x = UI.Px(w * i / count, per)
			line:SetWidth(thin)
			line:ClearAllPoints()
			line:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -inset)
			line:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x, inset)
			line:SetShown(on)
		end
	end
	-- `D` comes from UI.Dressed("xp"). nil goes back to our default art.
	function bar:Dress(D)
		if self.dress == D and not D then return end
		Dressed.Wear(self, D)
		LayoutBubbles()
		self:Wake()
	end
	-- OnUpdate only runs while something is animating. Call Wake after changing anything that Step draws.
	local Step
	function bar:Wake()
		self:SetScript("OnUpdate", Step)
	end
	bar:SetScript("OnSizeChanged", function(self)
		LayoutBubbles()
		if self.dress then Dressed.Lay(self) end
		self:Wake()
	end)

	-- Reads the numbers and sets the targets. Step moves the bar to them.
	--   target, restedTarget, questTarget, logTarget   where each band ends, 0 to 1
	--   shown       where the fill is now
	--   pulse       fades the spark after a gain
	--   surge       seconds left of the color cycle after a new level or standing
	--   goalShare, restShare   where the goal is and where rested XP reaches. restShare can be over 1. nil: none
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
		local resting = ns.Rest ~= nil and ns.Rest.Resting() or false
		if self.resting ~= resting then
			self.resting = resting
			UI.Paint(self.rested, Rested, resting and BAND.resting or BAND.rested)
		end
		self.target = cur / max
		self.restedTarget = math.min(1, (cur + rested) / max)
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
		if math.abs(self.target - self.shown) < 0.0001 then self.shown = self.target end
		local width = self:GetWidth() - 2 * inset
		if width <= 0 then
			self:SetScript("OnUpdate", nil)
			return
		end
		self.fill:SetWidth(math.max(1, self.shown * width))
		self.rested:SetWidth(math.max(1, self.restedTarget * width))
		-- A dress draws rested XP itself, and only shows the quest bands if it has `bands`.
		local dressed = self.dress ~= nil
		self.rested:SetShown(not dressed and self.restedTarget > self.target)
		if dressed then Dressed.Step(self, width) end
		-- The ready band covers the start of the log's.
		local bands = T.db.questOverlay and (not dressed or self.dress.bands == true)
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
				-- With a wash, the wash cycles and the fill stays white (see Color).
				local carrier = self.wash and self.wash.on and self.wash or self.fill
				if carrier ~= self.fill then self.fill:SetVertexColor(1, 1, 1) end
				carrier:SetVertexColor(B.Cycle(GetTime() * 1.6))
			else
				self.surge = nil
				Color(self, self.tint)   -- SetVertexColor above overrode the tint
			end
		end
		if self.shown == self.target and not self.pulse and not self.surge then self:SetScript("OnUpdate", nil) end
	end
	bar:Wake()

	return bar
end

-- The text for the bar's left and right ends:
--   "Level 23", "64.2% · ~1h 12m to 24"
--   "Stormwind  Honored", "45.0% · 6,600 to Revered"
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

-- The same in one line:
--   "Level 23 · 64.2% · 7.2 bubbles to go · ~1h 12m"
--   "Stormwind · Honored 45.0% · 6,600 to Revered · ~2h"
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
