-- Gold Ledger window: net worth, daily gold history across this character and all alts,
-- best profit sources, top earning items, character breakdown, and source-attributed activity.
-- Built lazily on first Open() (zero frames created at login). Zero steady-state OnUpdate.
--   LedgerWindow.Open([guid])   LedgerWindow.Close()   LedgerWindow.Toggle([guid])   LedgerWindow.IsShown()

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local Theme = Shy.Theme
local C = UI.colors
local Store, Ledger = ns.Store, ns.Ledger

local LedgerWindow = {}
ns.LedgerWindow = LedgerWindow

local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local pairs, ipairs, tostring = pairs, ipairs, tostring

local L = {
	w = 700, h = 520, minW = 620, minH = 440,
	pad = 10, top = 36, gap = 8, colGap = 10,
	barH = 24, kpiH = 56, chartH = 144,
	panelHead = 28, leftRow = 34, actRow = 30,
	slot = 22, dropW = 220,
}

local PERIODS = {
	{ days = 7, label = "7 days" },
	{ days = 30, label = "30 days" },
	{ days = nil, label = "All time" },
}
local PERIOD_LABELS = { "7 days", "30 days", "All time" }
local LEFT_LABELS = { "Sources", "Top items", "Characters" }
local ACT_FILTERS = { "all", "in", "out" }
local ACT_LABELS = { "All", "In", "Out" }

local WORDS = {
	title = "Gold Ledger",
	allChars = "All characters",
	chartHead = "GOLD HISTORY",
	chartEmpty = "Check back tomorrow \226\128\148 your gold curve builds as you play.",
	noSources = "No gold flow recorded in this period.",
	noItems = "No auction sales recorded in this period.",
	noChars = "No characters saved on this realm yet.",
	noActivity = "No transactions in this period.",
	activity = "ACTIVITY",
}

local STROKE_ART = Shy.MEDIA .. "Stroke"
local AREA_ART = Shy.MEDIA .. "Area"
local DOT_ART = (Shy.Skin and Shy.Skin.GLYPH and Shy.Skin.GLYPH.dot) or (Shy.MEDIA .. "GlyphDot")
local GLOW_ART = (Shy.Brand and Shy.Brand.GLOW) or (Shy.MEDIA .. "Glow")
local STROKE_STEP = math.log(48 / 2.5) / 31

local win, body
local P = {}
local state = {
	open = false,
	scope = "all",
	period = 2,      -- 30 days
	leftTab = 1,     -- Sources
	actFilter = 1,   -- All
	stale = true,
	building = false,
	hooked = false,
}

local function Coins(copper, short, size, at)
	local mag = floor(abs(copper or 0) + 0.5)
	return UI.Money(mag, short, size or 11, at)
end

local function SignedCoins(copper, short, size, at)
	local n = floor((copper or 0) + 0.5)
	if n == 0 then return Coins(0, short, size, at), C.dim end
	local sign = n > 0 and "+" or "-"
	return sign .. Coins(n, short, size, at), n > 0 and C.good or C.bad
end

local classHexCache = {}
local function ClassHex(class)
	if not class then return nil end
	local hit = classHexCache[class]
	if hit ~= nil then return hit or nil end
	local col = Shy.ClassColor(class)
	if col then
		hit = ("%02x%02x%02x"):format(floor(col.r * 255 + 0.5), floor(col.g * 255 + 0.5), floor(col.b * 255 + 0.5))
		classHexCache[class] = hit
		return hit
	end
	classHexCache[class] = false
	return nil
end

local function InkIf(fs, color)
	if fs.shyLedgerInk == color then return end
	fs.shyLedgerInk = color
	UI.Ink(fs, color)
end

local function PaintClass(fs, class)
	local col = class and Shy.ClassColor(class)
	if col then fs:SetTextColor(col.r, col.g, col.b) else UI.Ink(fs, C.text) end
end

local function PaintQuality(fs, quality)
	local col = quality and ColorManager and ColorManager.GetColorDataForItemQuality(quality)
	if col then fs:SetTextColor(col.r, col.g, col.b) else UI.Ink(fs, C.text) end
end

local function ShortAgo(when)
	local s = max(0, ns.Now() - (when or 0))
	if s < 90 then return "now" end
	if s < 3600 then return floor(s / 60 + 0.5) .. "m" end
	if s < 86400 then return floor(s / 3600 + 0.5) .. "h" end
	return floor(s / 86400 + 0.5) .. "d"
end

local function Words(parent, size, color, justify)
	return UI.Words(parent, size or 11, color, { justify = justify or "LEFT", wrap = false })
end

local function NameWords(parent, size, justify)
	return UI.Words(parent, UI.NameFont(size or UI.TYPE.body), nil, { justify = justify or "LEFT", wrap = false })
end

local function Unsnap(region)
	if region.SetSnapToPixelGrid then region:SetSnapToPixelGrid(false) end
	if region.SetTexelSnappingBias then region:SetTexelSnappingBias(0) end
	return region
end

local function Lift(r, g, b, by)
	return r + (1 - r) * by, g + (1 - g) * by, b + (1 - b) * by
end

local function ShowReg(reg)
	if reg.hidden then
		reg.hidden = nil
		reg:Show()
	end
end

local function SetShown(reg, on)
	if on then
		if reg.hidden then
			reg.hidden = nil
			reg:Show()
		end
	else
		if not reg.hidden then
			reg.hidden = true
			reg:Hide()
		end
	end
end

local function HideReg(reg)
	SetShown(reg, false)
end

local function Reanchor(reg)
	if reg.anchored then
		reg:ClearAllPoints()
	else
		reg.anchored = true
	end
end

---------------------------------------------------------------------------
-- Interactive Gold History Chart (pooled textures, zero-alloc on hover)
---------------------------------------------------------------------------

local chartScratch = { x = {}, y = {}, d = {}, m = {}, show = {} }

local function PrepareSpline(xs, ys, n)
	local d, m = chartScratch.d, chartScratch.m
	for i = 1, n - 1 do
		local dx = xs[i + 1] - xs[i]
		d[i] = dx > 1e-6 and ((ys[i + 1] - ys[i]) / dx) or 0
	end
	if n == 2 then
		m[1], m[2] = d[1] * 0.45, d[1] * 0.45
		return
	end
	m[1], m[n] = d[1], d[n - 1]
	for i = 2, n - 1 do
		local d0, d1 = d[i - 1], d[i]
		if d0 * d1 <= 0 then
			m[i] = 0
		else
			m[i] = (2 * d0 * d1) / (d0 + d1)
		end
	end
end

local function SampleSpline(xs, ys, n, x)
	if x <= xs[1] then return ys[1] end
	if x >= xs[n] then return ys[n] end
	local k = 1
	while k < n - 1 and x > xs[k + 1] do k = k + 1 end
	local h = xs[k + 1] - xs[k]
	if h <= 1e-6 then return ys[k] end
	local m = chartScratch.m
	local t = (x - xs[k]) / h
	local t2 = t * t
	local t3 = t2 * t
	return (2 * t3 - 3 * t2 + 1) * ys[k] + (t3 - 2 * t2 + t) * h * m[k]
		+ (-2 * t3 + 3 * t2) * ys[k + 1] + (t3 - t2) * h * m[k + 1]
end

local function CrispLine(parent, sub, corePx)
	local line = Unsnap(parent:CreateLine(nil, "ARTWORK", nil, sub or 2))
	local span = corePx + 2
	local k = min(32, max(1, floor(math.log(max(span, 2.5) / 2.5) / STROKE_STEP + 1.5)))
	local u = (k - 0.5) * 4 / 128
	line:SetTexture(STROKE_ART, "CLAMP", "CLAMP")
	line:SetTexCoord(u, u, 0, 1)
	line:SetThickness(span)
	return line
end

local function GlowLine(parent, sub, widePx)
	local line = Unsnap(parent:CreateLine(nil, "ARTWORK", nil, sub or 1))
	line:SetTexture(AREA_ART)
	line:SetTexCoord(0.49, 0.51, 0, 1)
	line:SetThickness(widePx)
	return line
end

local function CircleTex(parent, sub, size)
	local tex = Unsnap(parent:CreateTexture(nil, "OVERLAY", nil, sub or 1))
	tex:SetSize(size, size)
	tex:SetTexture(DOT_ART, nil, nil, "TRILINEAR")
	return tex
end

local function GlowTex(parent, sub, size)
	local tex = Unsnap(parent:CreateTexture(nil, "OVERLAY", nil, sub or 0))
	tex:SetSize(size, size)
	tex:SetTexture(GLOW_ART, nil, nil, "TRILINEAR")
	return tex
end

local function ChartColor()
	return C.hot
end

local function UpdateChartReadout(chart, pt)
	local pts = chart.points
	local n = pts and #pts or 0
	if pt then
		chart.headLeft:SetText(pt.label or "")
		UI.Ink(chart.headLeft, C.head)
		local bal = Coins(pt.gold, true, 10, chart.headRight)
		if pt.delta and pt.delta ~= 0 then
			local deltaText, tone = SignedCoins(pt.delta, true, 10, chart.headRight)
			chart.headRight:SetText(bal .. "   " .. Theme.Wrap(tone, "(" .. deltaText .. ")"))
		else
			chart.headRight:SetText(bal)
		end
		UI.Ink(chart.headRight, C.text)
		return
	end
	chart.headLeft:SetText(WORDS.chartHead)
	UI.Ink(chart.headLeft, C.dim)
	if n >= 2 then
		local lo = Coins(chart.low, true, 10, chart.headRight)
		local hi = Coins(chart.high, true, 10, chart.headRight)
		if chart.flat then
			chart.headRight:SetText(Theme.Wrap(C.dim, "Steady  ") .. lo)
		else
			chart.headRight:SetText(Theme.Wrap(C.dim, "Low ") .. lo .. Theme.Wrap(C.dim, "  \194\183  High ") .. hi)
		end
		UI.Ink(chart.headRight, C.text)
	elseif n == 1 then
		chart.headRight:SetText(Theme.Wrap(C.dim, "Today ") .. Coins(pts[1].gold, true, 10, chart.headRight))
		UI.Ink(chart.headRight, C.text)
	else
		chart.headRight:SetText("")
	end
end

local function HideChartCursor(chart)
	if not chart then return end
	chart.hoverIdx = nil
	if chart.cursorReady then
		HideReg(chart.cursorV)
		HideReg(chart.cursorGlow)
		HideReg(chart.cursorRing)
		HideReg(chart.cursorCore)
	end
	UpdateChartReadout(chart, nil)
end

local function EnsureChartCursor(chart)
	if chart.cursorReady then return end
	chart.cursorReady = true
	chart.cursorV = Unsnap(chart:CreateTexture(nil, "OVERLAY", nil, 2))
	chart.cursorV:SetWidth(1)
	chart.cursorV:SetColorTexture(1, 1, 1, 0.30)
	chart.cursorGlow = GlowTex(chart, 3, 18)
	chart.cursorRing = CircleTex(chart, 4, 9)
	chart.cursorRing:SetVertexColor(1, 1, 1, 0.95)
	chart.cursorCore = CircleTex(chart, 5, 4.8)
	chart.cursorCore:SetPoint("CENTER", chart.cursorRing, "CENTER")
	chart.cursorGlow:SetPoint("CENTER", chart.cursorRing, "CENTER")
	HideReg(chart.cursorV)
	HideReg(chart.cursorGlow)
	HideReg(chart.cursorRing)
	HideReg(chart.cursorCore)
end

local function ShowChartPoint(chart, idx)
	local pt = chart.points and chart.points[idx]
	if not pt then return end
	EnsureChartCursor(chart)
	local px, py = chart.pxs[idx], chart.pys[idx]
	local col = ChartColor()
	Reanchor(chart.cursorV)
	chart.cursorV:SetPoint("BOTTOM", chart, "BOTTOMLEFT", px, chart.axisH)
	chart.cursorV:SetHeight(chart.plotH)
	ShowReg(chart.cursorV)
	Reanchor(chart.cursorRing)
	chart.cursorRing:SetPoint("CENTER", chart, "BOTTOMLEFT", px, py)
	chart.cursorCore:SetVertexColor(col[1], col[2], col[3], 1)
	chart.cursorGlow:SetVertexColor(col[1], col[2], col[3], 0.55)
	ShowReg(chart.cursorGlow)
	ShowReg(chart.cursorRing)
	ShowReg(chart.cursorCore)
	UpdateChartReadout(chart, pt)
end

local function ScrubChart()
	local chart = P.chart
	if not (chart and chart.hovered and chart.points and #chart.points >= 2 and chart.pxs) then return end
	if not (GetCursorPosition and chart.GetLeft and chart.GetEffectiveScale) then return end
	local left = chart:GetLeft()
	local scale = chart:GetEffectiveScale()
	if not (left and scale and not issecretvalue(left) and not issecretvalue(scale) and scale > 0) then return end
	local cx = GetCursorPosition() / scale - left
	local bestIdx, bestDist = 1, math.huge
	local pxs = chart.pxs
	for i = 1, #chart.points do
		local d = abs((pxs[i] or 0) - cx)
		if d < bestDist then bestIdx, bestDist = i, d end
	end
	if chart.hoverIdx ~= bestIdx then
		chart.hoverIdx = bestIdx
		ShowChartPoint(chart, bestIdx)
	end
end

local function IsChartHovered()
	return P.chart ~= nil and P.chart.hovered == true and win ~= nil and win:IsShown() == true
end

local function MakeChart(parent)
	local chart = CreateFrame("Frame", nil, parent)
	UI.Skin(chart, C.bg, C.border)
	chart:EnableMouse(true)
	chart.bars, chart.lines, chart.glowLines, chart.nodes, chart.xLabels = {}, {}, {}, {}, {}
	chart.pxs, chart.pys = {}, {}

	chart.headRight = Words(chart, 10, C.text, "RIGHT")
	chart.headRight:SetPoint("TOPRIGHT", -8, -5)
	chart.headLeft = Words(chart, 9.5, C.dim, "LEFT")
	chart.headLeft:SetPoint("TOPLEFT", 8, -5)
	chart.headLeft:SetPoint("RIGHT", chart.headRight, "LEFT", -8, 0)

	chart.plotBg = chart:CreateTexture(nil, "BACKGROUND", nil, 1)
	chart.plotBg:SetColorTexture(0.012, 0.014, 0.019, 0.55)

	chart.grid25 = chart:CreateTexture(nil, "BACKGROUND", nil, 2)
	chart.grid25:SetHeight(1)
	UI.Paint(chart.grid25, C.border, 0.14)
	chart.grid50 = chart:CreateTexture(nil, "BACKGROUND", nil, 2)
	chart.grid50:SetHeight(1)
	UI.Paint(chart.grid50, C.border, 0.22)
	chart.grid75 = chart:CreateTexture(nil, "BACKGROUND", nil, 2)
	chart.grid75:SetHeight(1)
	UI.Paint(chart.grid75, C.border, 0.14)
	chart.axisRule = chart:CreateTexture(nil, "BORDER", nil, 1)
	chart.axisRule:SetHeight(1)
	UI.Paint(chart.axisRule, C.border, 0.55)

	chart.empty = UI.Text(chart, WORDS.chartEmpty, UI.TYPE.note, false, C.dim)
	chart.empty:SetPoint("CENTER", chart, "CENTER", 0, -4)
	chart.empty:SetJustifyH("CENTER")
	chart.empty:SetWordWrap(true)
	chart.empty:Hide()

	chart:SetScript("OnEnter", function(self)
		self.hovered = true
		self.hoverIdx = nil
		ScrubChart()
	end)
	chart:SetScript("OnLeave", function(self)
		self.hovered = false
		HideChartCursor(self)
	end)

	if Shy.Hover and Shy.Hover.OnCursor then
		Shy.Hover.OnCursor(ScrubChart, IsChartHovered)
	end
	return chart
end

local function DrawChart(chart, points, width, height)
	chart.points = points
	local n = points and #points or 0
	local statH, axisH = 20, 16
	local plotH = max(32, height - statH - axisH)
	chart.statH, chart.axisH, chart.plotH = statH, axisH, plotH

	local sizeChanged = chart.drawnW ~= width or chart.drawnH ~= height
	if sizeChanged then
		Reanchor(chart.plotBg)
		chart.plotBg:SetPoint("TOPLEFT", 1, -statH)
		chart.plotBg:SetPoint("BOTTOMRIGHT", -1, axisH)
		Reanchor(chart.grid25)
		chart.grid25:SetPoint("BOTTOMLEFT", 2, axisH + plotH * 0.25)
		chart.grid25:SetPoint("BOTTOMRIGHT", -2, axisH + plotH * 0.25)
		Reanchor(chart.grid50)
		chart.grid50:SetPoint("BOTTOMLEFT", 2, axisH + plotH * 0.50)
		chart.grid50:SetPoint("BOTTOMRIGHT", -2, axisH + plotH * 0.50)
		Reanchor(chart.grid75)
		chart.grid75:SetPoint("BOTTOMLEFT", 2, axisH + plotH * 0.75)
		chart.grid75:SetPoint("BOTTOMRIGHT", -2, axisH + plotH * 0.75)
		Reanchor(chart.axisRule)
		chart.axisRule:SetPoint("BOTTOMLEFT", 1, axisH)
		chart.axisRule:SetPoint("BOTTOMRIGHT", -1, axisH)
		chart.empty:SetWidth(max(120, width - 32))
	end

	if n < 2 then
		chart.drawnW, chart.drawnH, chart.drawnVer = width, height, nil
		for i = 1, #chart.bars do HideReg(chart.bars[i]) end
		for i = 1, #chart.lines do HideReg(chart.lines[i]) end
		for i = 1, #chart.glowLines do HideReg(chart.glowLines[i]) end
		for i = 1, #chart.nodes do HideReg(chart.nodes[i].rim); HideReg(chart.nodes[i].dot) end
		for i = 1, #chart.xLabels do chart.xLabels[i]:Hide() end
		HideChartCursor(chart)
		chart.empty:Show()
		UpdateChartReadout(chart, nil)
		return
	end

	chart.empty:Hide()

	local lo, hi, lowIdx, highIdx = points[1].gold, points[1].gold, 1, 1
	for i = 2, n do
		local g = points[i].gold
		if g < lo then lo, lowIdx = g, i end
		if g > hi then hi, highIdx = g, i end
	end
	chart.low, chart.high = lo, hi
	local flat = (hi - lo) < 1
	chart.flat = flat

	local ver = Ledger.Version()
	if chart.drawnVer == ver and chart.drawnScope == state.scope and chart.drawnPeriod == state.period
		and not sizeChanged and not chart.themeDirty then
		UpdateChartReadout(chart, chart.hovered and chart.hoverIdx and points[chart.hoverIdx] or nil)
		return
	end
	chart.drawnVer, chart.drawnScope, chart.drawnPeriod, chart.themeDirty = ver, state.scope, state.period, nil
	chart.drawnW, chart.drawnH = width, height

	local minY, maxY
	if flat then
		minY, maxY = max(0, lo * 0.9 - 1), hi * 1.1 + 1
	else
		local pad = (hi - lo) * 0.16
		minY, maxY = max(0, lo - pad * 0.8), hi + pad * 0.9
	end

	local padX, padY = 12, 8
	local spanX = max(16, width - padX * 2)
	local spanY = max(16, plotH - padY * 2)
	local up = spanY / max(1, maxY - minY)

	local xs, ys = chartScratch.x, chartScratch.y
	local pxs, pys = chart.pxs, chart.pys
	for i = 1, n do
		local px = padX + (i - 1) / (n - 1) * spanX
		local py = axisH + padY + (points[i].gold - minY) * up
		xs[i], ys[i] = px, py
		pxs[i], pys[i] = px, py
	end
	for i = n + 1, #pxs do pxs[i], pys[i] = nil, nil end
	if n >= 3 then PrepareSpline(xs, ys, n) end

	local col = ChartColor()
	local r, g, b = col[1], col[2], col[3]
	local lr, lg, lb = Lift(r, g, b, 0.22)
	local x0All, x1All = xs[1], xs[n]
	local curveW = max(1, x1All - x0All)
	local plotBottom = axisH + 1
	local segs = n == 2 and 1 or min(24, max(12, n - 1))

	for i = 1, max(segs, #chart.bars) do
		local bar = chart.bars[i]
		if i <= segs then
			if not bar then
				bar = Unsnap(chart:CreateTexture(nil, "BACKGROUND", nil, 3))
				bar:SetColorTexture(1, 1, 1, 1)
				chart.bars[i] = bar
			end
			local sx0, sx1, sy0, sy1
			if n == 2 then
				sx0, sy0, sx1, sy1 = xs[1], ys[1], xs[2], ys[2]
			else
				sx0 = x0All + (i - 1) / segs * curveW
				sx1 = x0All + i / segs * curveW
				sy0 = SampleSpline(xs, ys, n, sx0)
				sy1 = SampleSpline(xs, ys, n, sx1)
			end
			local h0 = max(1, sy0 - plotBottom)
			local h1 = max(1, sy1 - plotBottom)
			local topH = max(h0, h1)
			Reanchor(bar)
			bar:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", sx0, plotBottom)
			bar:SetSize(max(0.5, sx1 - sx0), topH)
			if bar.SetVertexOffset and UPPER_LEFT_VERTEX and UPPER_RIGHT_VERTEX then
				bar:SetVertexOffset(UPPER_LEFT_VERTEX, 0, h0 - topH)
				bar:SetVertexOffset(UPPER_RIGHT_VERTEX, 0, h1 - topH)
			end
			Shy.Gradient(bar, "VERTICAL", r, g, b, 0.02, r, g, b, 0.28)
			ShowReg(bar)
		elseif bar then
			HideReg(bar)
		end
	end

	for i = 1, max(segs, #chart.lines) do
		local line = chart.lines[i]
		local glow = chart.glowLines[i]
		if i <= segs then
			if not glow then
				glow = GlowLine(chart, 1, 7)
				chart.glowLines[i] = glow
			end
			if not line then
				line = CrispLine(chart, 2, 1.8)
				chart.lines[i] = line
			end
			local sx0, sx1, sy0, sy1
			if n == 2 then
				sx0, sy0, sx1, sy1 = xs[1], ys[1], xs[2], ys[2]
			else
				sx0 = x0All + (i - 1) / segs * curveW
				sx1 = x0All + i / segs * curveW
				sy0 = SampleSpline(xs, ys, n, sx0)
				sy1 = SampleSpline(xs, ys, n, sx1)
			end
			glow:SetStartPoint("BOTTOMLEFT", chart, sx0, sy0)
			glow:SetEndPoint("BOTTOMLEFT", chart, sx1, sy1)
			glow:SetVertexColor(r, g, b, 0.25)
			ShowReg(glow)
			line:SetStartPoint("BOTTOMLEFT", chart, sx0, sy0)
			line:SetEndPoint("BOTTOMLEFT", chart, sx1, sy1)
			line:SetVertexColor(lr, lg, lb, 1)
			ShowReg(line)
		else
			if line then HideReg(line) end
			if glow then HideReg(glow) end
		end
	end

	local show = chartScratch.show
	wipe(show)
	show[1], show[n], show[lowIdx], show[highIdx] = true, true, true, true
	local prevX = xs[1]
	for i = 2, n - 1 do
		if show[i] or ((xs[i] - prevX) >= 20 and (xs[n] - xs[i]) >= 20) then
			show[i] = true
			prevX = xs[i]
		end
	end
	for i = 1, max(n, #chart.nodes) do
		local node = chart.nodes[i]
		if i <= n and show[i] then
			if not node then
				node = { rim = CircleTex(chart, 1, 6.8), dot = CircleTex(chart, 2, 4.0) }
				node.rim:SetVertexColor(0.02, 0.025, 0.035, 0.95)
				node.dot:SetPoint("CENTER", node.rim, "CENTER")
				chart.nodes[i] = node
			end
			Reanchor(node.rim)
			node.rim:SetPoint("CENTER", chart, "BOTTOMLEFT", xs[i], ys[i])
			node.dot:SetVertexColor(lr, lg, lb, 1)
			ShowReg(node.rim)
			ShowReg(node.dot)
		elseif node then
			HideReg(node.rim)
			HideReg(node.dot)
		end
	end

	-- X-axis labels: first, middle (when wide enough), last.
	local labelIdxs = n >= 3 and { 1, floor((n + 1) / 2), n } or { 1, n }
	for i = 1, max(#labelIdxs, #chart.xLabels) do
		local fs = chart.xLabels[i]
		local idx = labelIdxs[i]
		if idx then
			if not fs then
				fs = Words(chart, 9, C.dim, "CENTER")
				chart.xLabels[i] = fs
			end
			fs:SetText(points[idx].label or "")
			Reanchor(fs)
			if i == 1 then
				fs:SetJustifyH("LEFT")
				fs:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 8, 3)
			elseif i == #labelIdxs then
				fs:SetJustifyH("RIGHT")
				fs:SetPoint("BOTTOMRIGHT", chart, "BOTTOMRIGHT", -8, 3)
			else
				fs:SetJustifyH("CENTER")
				fs:SetPoint("BOTTOM", chart, "BOTTOMLEFT", xs[idx], 3)
			end
			fs:Show()
		elseif fs then
			fs:Hide()
		end
	end

	UpdateChartReadout(chart, chart.hovered and chart.hoverIdx and points[chart.hoverIdx] or nil)
end

---------------------------------------------------------------------------
-- KPI strip & two-column virtual lists
---------------------------------------------------------------------------

local function MakeKpiTile(parent, idx)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(L.kpiH)
	if idx > 1 then
		f.rule = f:CreateTexture(nil, "ARTWORK")
		f.rule:SetWidth(1)
		f.rule:SetPoint("TOPLEFT", 0, -8)
		f.rule:SetPoint("BOTTOMLEFT", 0, 8)
		UI.Paint(f.rule, C.border, UI.RULE.faint)
	end
	f.label = Words(f, 9, C.dim, "LEFT")
	f.label:SetPoint("TOPLEFT", 10, -7)
	f.label:SetPoint("RIGHT", f, "RIGHT", -8, 0)
	f.value = Words(f, 14, C.text, "LEFT")
	f.value:SetPoint("TOPLEFT", 10, -20)
	f.value:SetPoint("RIGHT", f, "RIGHT", -8, 0)
	f.sub = Words(f, 9.5, C.dim, "LEFT")
	f.sub:SetPoint("BOTTOMLEFT", 10, 6)
	f.sub:SetPoint("RIGHT", f, "RIGHT", -8, 0)
	return f
end

local Refresh

local function SelectScope(guid)
	if guid ~= "all" and state.scope == guid then
		state.scope = "all"
	else
		state.scope = guid
	end
	Refresh()
end

local function MakeLeftRow(row)
	row:EnableMouse(true)
	row.hot = row:CreateTexture(nil, "BACKGROUND")
	row.hot:SetAllPoints()
	UI.Paint(row.hot, C.row)
	row.hot:Hide()
	row.sep = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.sep:SetPoint("BOTTOMLEFT", 4, 0)
	row.sep:SetPoint("BOTTOMRIGHT", -4, 0)
	row.sep:SetHeight(1)
	UI.Paint(row.sep, C.border, UI.RULE.faint)
	row.bar = row:CreateTexture(nil, "ARTWORK", nil, 0)
	row.bar:SetPoint("BOTTOMLEFT", 4, 1)
	row.bar:SetHeight(2.5)
	row.bar:SetColorTexture(1, 1, 1, 1)
	HideReg(row.bar)

	row.pic = CreateFrame("Frame", nil, row)
	row.pic:SetSize(L.slot, L.slot)
	row.pic:SetPoint("LEFT", 4, 0)
	row.icon = row.pic:CreateTexture(nil, "ARTWORK")
	row.icon:SetAllPoints()
	row.icon:SetTexCoord(unpack(UI.ICON_TRIM))
	row.slot = Shy.Slot.New(row.pic, { icon = row.icon, size = L.slot, hover = false })
	HideReg(row.pic)

	row.val = Words(row, 10.5, C.text, "RIGHT")
	row.val:SetPoint("TOPRIGHT", -4, -5)
	row.meta = Words(row, 9.5, C.dim, "RIGHT")
	row.meta:SetPoint("BOTTOMRIGHT", -4, 6)

	row.title = NameWords(row, 12, "LEFT")
	row.title:SetPoint("TOPLEFT", 6, -4)
	row.title:SetPoint("RIGHT", row.val, "LEFT", -8, 0)
	row.sub = Words(row, 9.5, C.dim, "LEFT")
	row.sub:SetPoint("BOTTOMLEFT", 6, 6)
	row.sub:SetPoint("RIGHT", row.meta, "LEFT", -8, 0)

	row:SetScript("OnEnter", function(self)
		self.hot:Show()
		if self.itemID then
			UI.GameTipAt(self)
			GameTooltip:SetItemByID(self.itemID)
			GameTooltip:Show()
		elseif self.charGuid then
			local c = Store.Char(self.charGuid)
			local isSelected = state.scope == self.charGuid
			UI.Tip(self, c and Store.Name(c) or "Character",
				isSelected and "Click to show all characters." or "Click to filter the ledger to this character.",
				{ side = "RIGHT" })
		end
	end)
	row:SetScript("OnLeave", function(self)
		self.hot:Hide()
		if self.itemID then GameTooltip:Hide() else UI.TipHide(self) end
	end)
	row:SetScript("OnMouseUp", function(self, button)
		if button ~= "LeftButton" then return end
		if self.charGuid then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			SelectScope(self.charGuid)
		elseif self.itemID then
			local at = Shy.addons.Auction
			if at and at.IsOpen and at:IsOpen() and at.Find then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				at:Find(self.itemID)
			end
		end
	end)
end

local function SetLeftTextInset(row, x)
	if row.textInset == x then return end
	row.textInset = x
	row.title:ClearAllPoints()
	row.title:SetPoint("TOPLEFT", x, -4)
	row.title:SetPoint("RIGHT", row.val, "LEFT", -8, 0)
	row.sub:ClearAllPoints()
	row.sub:SetPoint("BOTTOMLEFT", x, 6)
	row.sub:SetPoint("RIGHT", row.meta, "LEFT", -8, 0)
end

local function FillLeftRow(row, item)
	row.itemID, row.charGuid = nil, nil
	local maxBar = max(24, (row:GetWidth() or 220) - 8)
	local mode = P.leftMode or state.leftTab
	if mode == 1 then
		HideReg(row.pic)
		SetLeftTextInset(row, 6)
		row.title:SetText(item.label)
		InkIf(row.title, C.text)
		local sub
		if item.earned > 0 and item.spent > 0 then
			sub = "In " .. Coins(item.earned, true, 9, row.sub) .. "  \194\183  Out " .. Coins(item.spent, true, 9, row.sub)
		elseif item.earned > 0 then
			sub = "Earned"
		else
			sub = "Spent"
		end
		row.sub:SetText(sub)
		local valText, tone = SignedCoins(item.net, true, 10.5, row.val)
		row.val:SetText(valText)
		InkIf(row.val, tone)
		local pct = floor((item.share or 0) * 100 + 0.5)
		row.meta:SetText(pct > 0 and (pct .. "%") or "")
		InkIf(row.meta, C.dim)
		local ratio = P.leftMax and P.leftMax > 0 and min(1, abs(item.net) / P.leftMax) or 0
		if ratio > 0 then
			row.bar:SetWidth(max(3, maxBar * ratio))
			local bc = item.net >= 0 and C.good or C.bad
			Shy.Gradient(row.bar, "HORIZONTAL", bc[1], bc[2], bc[3], 0.85, bc[1], bc[2], bc[3], 0.25)
			ShowReg(row.bar)
		else
			HideReg(row.bar)
		end
	elseif mode == 2 then
		row.itemID = item.id
		ShowReg(row.pic)
		SetLeftTextInset(row, L.slot + 10)
		local quality, icon
		if item.id then
			local _, _, q, _, _, _, _, _, _, ic = C_Item.GetItemInfo(item.id)
			local sq = Store.Fact(item.id)
			quality = q or sq
			icon = ic or C_Item.GetItemIconByID(item.id)
		end
		row.icon:SetTexture(icon or 134400)
		row.slot:Quality(quality)
		row.title:SetText(item.name)
		row.title.shyLedgerInk = nil
		PaintQuality(row.title, quality)
		row.sub:SetText(("%d sold  \194\183  %s each"):format(item.count or 1, Coins(item.avg or 0, true, 9, row.sub)))
		row.val:SetText(Coins(item.gold, true, 10.5, row.val))
		InkIf(row.val, C.good)
		row.meta:SetText("")
		local ratio = P.leftMax and P.leftMax > 0 and min(1, (item.gold or 0) / P.leftMax) or 0
		if ratio > 0 then
			row.bar:SetWidth(max(3, maxBar * ratio))
			Shy.Gradient(row.bar, "HORIZONTAL", C.good[1], C.good[2], C.good[3], 0.8, C.good[1], C.good[2], C.good[3], 0.2)
			ShowReg(row.bar)
		else
			HideReg(row.bar)
		end
	else
		row.charGuid = item.guid
		HideReg(row.pic)
		SetLeftTextInset(row, 6)
		local active = state.scope == item.guid
		row.title:SetText(active and (item.name .. "  \194\183  filtered") or item.name)
		row.title.shyLedgerInk = nil
		PaintClass(row.title, item.class)
		local waiting = (item.mail or 0) + (item.sold or 0)
		row.sub:SetText(waiting > 0
			and ("In hand " .. Coins(item.hand, true, 9, row.sub) .. "  \194\183  +" .. Coins(waiting, true, 9, row.sub) .. " waiting")
			or "In hand")
		row.val:SetText(Coins(item.now, true, 10.5, row.val))
		InkIf(row.val, C.text)
		if item.net ~= 0 then
			local netText, tone = SignedCoins(item.net, true, 9.5, row.meta)
			row.meta:SetText(netText)
			InkIf(row.meta, tone)
		else
			row.meta:SetText("no change")
			InkIf(row.meta, C.dim)
		end
		local ratio = P.leftMax and P.leftMax > 0 and min(1, (item.now or 0) / P.leftMax) or 0
		if ratio > 0 then
			row.bar:SetWidth(max(3, maxBar * ratio))
			local col = (item.class and Shy.ClassColor(item.class)) or nil
			local r, g, b
			if col then r, g, b = col.r, col.g, col.b else
				local a = ChartColor()
				r, g, b = a[1], a[2], a[3]
			end
			Shy.Gradient(row.bar, "HORIZONTAL", r, g, b, 0.85, r, g, b, 0.25)
			ShowReg(row.bar)
		else
			HideReg(row.bar)
		end
	end
end

local function MakeActRow(row)
	row:EnableMouse(true)
	row.hot = row:CreateTexture(nil, "BACKGROUND")
	row.hot:SetAllPoints()
	UI.Paint(row.hot, C.row)
	row.hot:Hide()
	row.sep = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.sep:SetPoint("BOTTOMLEFT", 4, 0)
	row.sep:SetPoint("BOTTOMRIGHT", -4, 0)
	row.sep:SetHeight(1)
	UI.Paint(row.sep, C.border, UI.RULE.faint)

	row.amount = Words(row, 10.5, C.text, "RIGHT")
	row.amount:SetPoint("TOPRIGHT", -4, -4)
	row.ago = Words(row, 9, C.dim, "RIGHT")
	row.ago:SetPoint("BOTTOMRIGHT", -4, 4)

	row.what = NameWords(row, 11, "LEFT")
	row.what:SetPoint("TOPLEFT", 6, -3)
	row.what:SetPoint("RIGHT", row.amount, "LEFT", -8, 0)
	row.sub = Words(row, 9.5, C.dim, "LEFT")
	row.sub:SetPoint("BOTTOMLEFT", 6, 4)
	row.sub:SetPoint("RIGHT", row.ago, "LEFT", -8, 0)

	row:SetScript("OnEnter", function(self)
		self.hot:Show()
		local e = self.entry
		if not e then return end
		local rows = {
			{ text = "Source", color = C.dim, right = e.label, rightColor = C.text },
			{ text = "Character", color = C.dim, right = e.name, rightColor = C.text },
			{ text = "When", color = C.dim, right = ns.Ago(e.when), rightColor = C.dim },
		}
		if e.who and e.who ~= "" then
			rows[#rows + 1] = { text = e.kind == "sale" and "Buyer" or "With", color = C.dim, right = e.who, rightColor = C.text }
		end
		if e.cut and e.cut > 0 then
			rows[#rows + 1] = { text = "AH cut", color = C.dim, right = Coins(e.cut, false, 10), rightColor = C.bad }
		end
		if e.deposit and e.deposit > 0 then
			rows[#rows + 1] = { text = "Deposit back", color = C.dim, right = Coins(e.deposit, false, 10), rightColor = C.dim }
		end
		if e.excluded then
			rows[#rows + 1] = { text = "Note", color = C.dim, right = "Excluded from profit", rightColor = C.alert }
		end
		local title = (e.what and e.what ~= "") and e.what or e.label
		UI.Tip(self, title, nil, { side = "LEFT", sections = { { rows = rows } } })
	end)
	row:SetScript("OnLeave", function(self)
		self.hot:Hide()
		UI.TipHide(self)
	end)
end

local function FillActRow(row, e)
	row.entry = e
	local desc = (e.what and e.what ~= "") and e.what or e.label
	if (e.count or 1) > 1 then desc = desc .. " \195\151" .. e.count end
	row.what:SetText(desc)
	InkIf(row.what, e.excluded and C.dim or C.text)

	local sub = e.label
	if state.scope == "all" and e.name and e.name ~= "" then
		local hex = ClassHex(e.class)
		local whoText = hex and ("|cff" .. hex .. e.name .. "|r") or e.name
		sub = sub .. "  \194\183  " .. whoText
	end
	row.sub:SetText(sub)

	local amtText, tone = SignedCoins(e.gold, true, 10.5, row.amount)
	row.amount:SetText(amtText)
	InkIf(row.amount, e.excluded and C.dim or tone)
	row.ago:SetText(ShortAgo(e.when))
end

---------------------------------------------------------------------------
-- Layout & Refresh
---------------------------------------------------------------------------

local function ScopeItems()
	local items = {}
	local allSum = Ledger.Summary("all", PERIODS[state.period].days)
	items[1] = {
		value = "all",
		text = WORDS.allChars,
		sub = Coins(allSum.now, true, 10),
	}
	for _, ch in ipairs(Ledger.Characters(PERIODS[state.period].days)) do
		local hex = ClassHex(ch.class)
		items[#items + 1] = {
			value = ch.guid,
			text = hex and ("|cff" .. hex .. ch.name .. "|r") or ch.name,
			sub = Coins(ch.now, true, 10),
		}
	end
	return items
end

local function Layout(force)
	if not (win and body) then return end
	local l, t, r, b = UI.BodyIn(win)
	local bodyW = max(L.minW, win:GetWidth() - l - r)
	local bodyH = max(L.minH, win:GetHeight() - t - b)
	if not force and P.laidW == bodyW and P.laidH == bodyH then return end
	P.laidW, P.laidH = bodyW, bodyH
	local innerW = bodyW - 2 * L.pad

	-- Top control bar: size segmented via SetLeast so buttons and highlight pill stay strictly inside its border.
	P.periodSeg:SetLeast(max(176, UI.SegmentedNeeds(PERIOD_LABELS)))
	P.scopeDrop:ClearAllPoints()
	P.scopeDrop:SetPoint("TOPLEFT", body, "TOPLEFT", L.pad, -L.top)
	P.periodSeg:ClearAllPoints()
	P.periodSeg:SetPoint("TOPRIGHT", body, "TOPRIGHT", -L.pad, -(L.top + 1))

	-- KPI strip
	local kpiTop = L.top + L.barH + L.gap
	P.kpiWell:ClearAllPoints()
	P.kpiWell:SetPoint("TOPLEFT", body, "TOPLEFT", L.pad, -kpiTop)
	P.kpiWell:SetSize(innerW, L.kpiH)
	local tileW = floor(innerW / 4)
	for i, tile in ipairs(P.kpis) do
		tile:ClearAllPoints()
		tile:SetPoint("TOPLEFT", P.kpiWell, "TOPLEFT", (i - 1) * tileW, 0)
		tile:SetWidth(i == 4 and (innerW - tileW * 3) or tileW)
	end

	-- History chart
	local chartTop = kpiTop + L.kpiH + L.gap
	P.chart:ClearAllPoints()
	P.chart:SetPoint("TOPLEFT", body, "TOPLEFT", L.pad, -chartTop)
	P.chart:SetSize(innerW, L.chartH)

	-- Lower two columns: measure natural segmented widths first so wide fonts (monospace/ornate looks) never overhang.
	local lowerTop = chartTop + L.chartH + L.gap
	local lowerH = max(96, bodyH - lowerTop - L.pad)
	local avail = innerW - L.colGap
	P.leftSeg:SetLeast(max(168, UI.SegmentedNeeds(LEFT_LABELS)))
	P.actSeg:SetLeast(max(92, UI.SegmentedNeeds(ACT_LABELS)))
	local leftNeed = P.leftSeg:GetWidth() + 12
	local titleW = math.ceil(P.actTitle:GetUnboundedStringWidth() or 56)
	local rightNeed = 8 + titleW + 10 + P.actSeg:GetWidth() + 6
	local leftW = floor(avail * 0.48)
	if leftW < leftNeed then leftW = leftNeed end
	if avail - leftW < rightNeed then leftW = max(leftNeed, avail - rightNeed) end
	local rightW = max(rightNeed, avail - leftW)
	if leftW + rightW > avail then
		-- Ultra-wide font fallback: let segmented controls shrink to their exact label minimum.
		P.leftSeg:SetLeast(0)
		P.actSeg:SetLeast(0)
		leftNeed = P.leftSeg:GetWidth() + 12
		rightNeed = 8 + titleW + 8 + P.actSeg:GetWidth() + 6
		leftW = max(leftNeed, min(avail - rightNeed, floor(avail * 0.48)))
		rightW = max(80, avail - leftW)
	end

	local segY = -floor((L.panelHead - 20) / 2)
	P.leftWell:ClearAllPoints()
	P.leftWell:SetPoint("TOPLEFT", body, "TOPLEFT", L.pad, -lowerTop)
	P.leftWell:SetSize(leftW, lowerH)
	P.leftSeg:ClearAllPoints()
	P.leftSeg:SetPoint("TOPLEFT", P.leftWell, "TOPLEFT", 6, segY)

	local listH = max(L.leftRow, lowerH - L.panelHead - 6)
	P.leftList:ClearAllPoints()
	P.leftList:SetPoint("TOPLEFT", P.leftWell, "TOPLEFT", 4, -(L.panelHead + 3))
	P.leftList:SetPoint("RIGHT", P.leftWell, "RIGHT", -4, 0)
	local leftShown = listH / L.leftRow
	if P.leftShown ~= leftShown then
		P.leftShown = leftShown
		P.leftList:SetShownRows(leftShown)
	end

	P.rightWell:ClearAllPoints()
	P.rightWell:SetPoint("TOPLEFT", P.leftWell, "TOPRIGHT", L.colGap, 0)
	P.rightWell:SetSize(rightW, lowerH)
	P.actTitle:ClearAllPoints()
	P.actTitle:SetPoint("LEFT", P.rightWell, "TOPLEFT", 8, -floor(L.panelHead / 2))
	P.actSeg:ClearAllPoints()
	P.actSeg:SetPoint("TOPRIGHT", P.rightWell, "TOPRIGHT", -6, segY)

	local actListH = max(L.actRow, lowerH - L.panelHead - 6)
	P.rightList:ClearAllPoints()
	P.rightList:SetPoint("TOPLEFT", P.rightWell, "TOPLEFT", 4, -(L.panelHead + 3))
	P.rightList:SetPoint("RIGHT", P.rightWell, "RIGHT", -4, 0)
	local rightShown = actListH / L.actRow
	if P.rightShown ~= rightShown then
		P.rightShown = rightShown
		P.rightList:SetShownRows(rightShown)
	end

	P.innerW, P.chartH = innerW, L.chartH
end

Refresh = function()
	if not (win and win:IsShown()) then
		state.stale = true
		return
	end
	if state.building then return end
	state.stale = false

	-- Validate scope if a character was forgotten.
	if state.scope ~= "all" and not Store.Char(state.scope) then
		state.scope = "all"
	end

	Layout()

	local ver = Ledger.Version()
	local days = PERIODS[state.period].days

	if P.dropVer ~= ver or P.dropPeriod ~= state.period then
		P.dropVer, P.dropPeriod, P.dropScope = ver, state.period, state.scope
		P.scopeDrop:SetItems(ScopeItems())
	elseif P.dropScope ~= state.scope then
		P.dropScope = state.scope
		P.scopeDrop:Refresh()
	end
	if P.segPeriod ~= state.period then
		P.segPeriod = state.period
		P.periodSeg:Refresh()
	end
	if P.segLeft ~= state.leftTab then
		P.segLeft = state.leftTab
		P.leftSeg:Refresh()
	end
	if P.segAct ~= state.actFilter then
		P.segAct = state.actFilter
		P.actSeg:Refresh()
	end

	-- Hero KPI strip + History chart (only when data, scope, period, or size/theme changed)
	local sources
	if P.kpiVer ~= ver or P.kpiScope ~= state.scope or P.kpiPeriod ~= state.period then
		P.kpiVer, P.kpiScope, P.kpiPeriod = ver, state.scope, state.period
		local summary = Ledger.Summary(state.scope, days)
		sources = Ledger.Sources(state.scope, days)
		local k1, k2, k3, k4 = P.kpis[1], P.kpis[2], P.kpis[3], P.kpis[4]
		local waiting = (summary.mail or 0) + (summary.sold or 0)
		k1.value:SetText(Coins(summary.now, true, 14, k1.value))
		InkIf(k1.value, C.text)
		if waiting > 0 then
			k1.sub:SetText("+" .. Coins(waiting, true, 9.5, k1.sub) .. " waiting")
			InkIf(k1.sub, C.alert)
		else
			k1.sub:SetText("in hand")
			InkIf(k1.sub, C.dim)
		end

		local netText, netTone = SignedCoins(summary.net, true, 14, k2.value)
		k2.value:SetText(netText)
		InkIf(k2.value, netTone)
		if summary.perDay ~= 0 then
			local pdText = SignedCoins(summary.perDay, true, 9.5, k2.sub)
			k2.sub:SetText(pdText .. "/day")
		else
			k2.sub:SetText("steady")
		end
		InkIf(k2.sub, C.dim)

		k3.value:SetText(Coins(summary.earned, true, 14, k3.value))
		InkIf(k3.value, summary.earned > 0 and C.good or C.dim)
		local topGain, topLoss
		for _, s in ipairs(sources) do
			if s.net > 0 and not topGain then topGain = s end
			if s.net < 0 then topLoss = s end
		end
		k3.sub:SetText(topGain and ("Top: " .. topGain.label) or "no income")

		k4.value:SetText(Coins(summary.spent, true, 14, k4.value))
		InkIf(k4.value, summary.spent > 0 and C.bad or C.dim)
		k4.sub:SetText(topLoss and ("Top: " .. topLoss.label) or "no expenses")
	end

	DrawChart(P.chart, Ledger.History(state.scope, days), P.innerW or (L.w - 2 * L.pad), L.chartH)

	-- Left column list
	if P.leftVer ~= ver or P.leftScope ~= state.scope or P.leftPeriod ~= state.period or P.leftRenderedTab ~= state.leftTab then
		P.leftVer, P.leftScope, P.leftPeriod, P.leftRenderedTab = ver, state.scope, state.period, state.leftTab
		local leftThings, leftNone
		if state.leftTab == 1 then
			sources = sources or Ledger.Sources(state.scope, days)
			leftThings, leftNone = sources, WORDS.noSources
			P.leftMax = 0
			for _, s in ipairs(sources) do P.leftMax = max(P.leftMax, abs(s.net)) end
		elseif state.leftTab == 2 then
			leftThings, leftNone = Ledger.TopItems(state.scope, days), WORDS.noItems
			P.leftMax = leftThings[1] and leftThings[1].gold or 0
		else
			leftThings, leftNone = Ledger.Characters(days), WORDS.noChars
			P.leftMax = leftThings[1] and leftThings[1].now or 0
		end
		P.leftMode = state.leftTab
		P.leftEmpty:SetText(#leftThings == 0 and leftNone or "")
		SetShown(P.leftEmpty, #leftThings == 0)
		P.leftList:SetThings(leftThings)
	end

	-- Right column activity list
	if P.rightVer ~= ver or P.rightScope ~= state.scope or P.rightPeriod ~= state.period or P.rightRenderedFilter ~= state.actFilter then
		P.rightVer, P.rightScope, P.rightPeriod, P.rightRenderedFilter = ver, state.scope, state.period, state.actFilter
		local entries = Ledger.Entries(state.scope, ACT_FILTERS[state.actFilter], days)
		P.rightEmpty:SetText(#entries == 0 and WORDS.noActivity or "")
		SetShown(P.rightEmpty, #entries == 0)
		P.rightList:SetThings(entries)
	end
end

local function ApplyTheme()
	if not win then return end
	if P.chart then P.chart.themeDirty = true end
	P.laidW, P.laidH, P.dropVer, P.kpiVer, P.leftVer, P.rightVer = nil, nil, nil, nil, nil, nil
	if win:IsShown() then Refresh() else state.stale = true end
end

local function CyclePeriod(dir)
	state.period = (state.period - 1 + dir) % #PERIODS + 1
	Refresh()
end

local function ToggleScope()
	local me = Store.Guid()
	if state.scope == "all" and me then
		state.scope = me
	else
		state.scope = "all"
	end
	Refresh()
end

local function CycleLeftTab()
	state.leftTab = state.leftTab % #LEFT_LABELS + 1
	Refresh()
end

---------------------------------------------------------------------------
-- Lazy Window Construction (0 frames created until first Open)
---------------------------------------------------------------------------

local function Build()
	state.building = true
	win = UI.Window({
		id = "shybags.ledger",
		name = "ShyBagsLedgerWindow",
		title = WORDS.title,
		width = L.w,
		height = L.h,
		point = { "CENTER", "CENTER", 0, 20 },
		shown = function() return state.open end,
		grip = { min = { L.minW, L.minH }, flow = function() Refresh() end },
		onClose = function()
			state.open = false
			if P.chart then
				P.chart.hovered = false
				HideChartCursor(P.chart)
			end
		end,
		head = { size = "main", title = WORDS.title, icon = T.mark },
	})
	body = UI.Body(win)

	-- Top control bar
	P.scopeDrop = UI.Dropdown(body, nil, {}, function() return state.scope end, function(v)
		state.scope = v or "all"
		Refresh()
	end, { width = L.dropW })

	local periodW = max(176, UI.SegmentedNeeds(PERIOD_LABELS))
	P.periodSeg = UI.Segmented(body, PERIOD_LABELS, function() return state.period end, function(i)
		state.period = i
		Refresh()
	end, { width = periodW, height = 22 })

	-- Hero KPI strip
	P.kpiWell = CreateFrame("Frame", nil, body)
	UI.Skin(P.kpiWell, C.bg, C.border)
	P.kpis = {
		MakeKpiTile(P.kpiWell, 1),
		MakeKpiTile(P.kpiWell, 2),
		MakeKpiTile(P.kpiWell, 3),
		MakeKpiTile(P.kpiWell, 4),
	}
	P.kpis[1].label:SetText("NET WORTH")
	P.kpis[2].label:SetText("PERIOD NET")
	P.kpis[3].label:SetText("EARNED")
	P.kpis[4].label:SetText("SPENT")

	-- Interactive Gold History chart
	P.chart = MakeChart(body)

	-- Left column: Best Sources / Top Items / Characters
	P.leftWell = CreateFrame("Frame", nil, body)
	UI.Skin(P.leftWell, C.bg, C.border)
	P.leftSeg = UI.Segmented(P.leftWell, LEFT_LABELS, function() return state.leftTab end, function(i)
		state.leftTab = i
		Refresh()
	end, { width = max(168, UI.SegmentedNeeds(LEFT_LABELS)), height = 20, pages = true })
	local leftRule = P.leftWell:CreateTexture(nil, "ARTWORK")
	leftRule:SetPoint("TOPLEFT", 4, -L.panelHead)
	leftRule:SetPoint("TOPRIGHT", -4, -L.panelHead)
	leftRule:SetHeight(1)
	UI.Paint(leftRule, C.border, UI.RULE.faint)
	P.leftEmpty = UI.Text(P.leftWell, "", UI.TYPE.note, false, C.dim)
	P.leftEmpty:SetPoint("TOPLEFT", 10, -(L.panelHead + 10))
	P.leftEmpty:SetPoint("RIGHT", P.leftWell, "RIGHT", -10, 0)
	P.leftEmpty:SetWordWrap(true)
	P.leftList = ns.Rows.New(P.leftWell, L.leftRow, MakeLeftRow, FillLeftRow)

	-- Right column: Activity
	P.rightWell = CreateFrame("Frame", nil, body)
	UI.Skin(P.rightWell, C.bg, C.border)
	P.actTitle = Words(P.rightWell, 9.5, C.dim, "LEFT")
	P.actTitle:SetPoint("TOPLEFT", 8, -9)
	P.actTitle:SetText(WORDS.activity)
	P.actSeg = UI.Segmented(P.rightWell, ACT_LABELS, function() return state.actFilter end, function(i)
		state.actFilter = i
		Refresh()
	end, { width = max(92, UI.SegmentedNeeds(ACT_LABELS)), height = 20, pages = true })
	local rightRule = P.rightWell:CreateTexture(nil, "ARTWORK")
	rightRule:SetPoint("TOPLEFT", 4, -L.panelHead)
	rightRule:SetPoint("TOPRIGHT", -4, -L.panelHead)
	rightRule:SetHeight(1)
	UI.Paint(rightRule, C.border, UI.RULE.faint)
	P.rightEmpty = UI.Text(P.rightWell, "", UI.TYPE.note, false, C.dim)
	P.rightEmpty:SetPoint("TOPLEFT", 10, -(L.panelHead + 10))
	P.rightEmpty:SetPoint("RIGHT", P.rightWell, "RIGHT", -10, 0)
	P.rightEmpty:SetWordWrap(true)
	P.rightList = ns.Rows.New(P.rightWell, L.actRow, MakeActRow, FillActRow)

	-- GamepadUI actions
	if UI.PadAction then
		UI.PadAction(win, "LB", { text = "Earlier", pair = "Period", run = function() CyclePeriod(-1) end })
		UI.PadAction(win, "RB", { text = "Later", pair = "Period", run = function() CyclePeriod(1) end })
		UI.PadAction(win, "X", {
			text = function() return state.scope == "all" and "This character" or "All characters" end,
			run = ToggleScope,
		})
		UI.PadAction(win, "Y", { text = "Switch view", run = CycleLeftTab })
		UI.PadAction(win, "A", {
			text = function(at) return (state.leftTab == 3 and at and at.charGuid) and "Filter" or nil end,
			run = function(at)
				if state.leftTab == 3 and at and at.charGuid then SelectScope(at.charGuid) end
			end,
		})
	end
	if UI.PadFirst then
		UI.PadFirst(win, function()
			return (P.leftList and P.leftList.rows[1] and P.leftList.rows[1]:IsShown()) and P.leftList.rows[1]
				or (P.scopeDrop and P.scopeDrop.button)
		end)
	end

	-- Defer redraws when hidden (zero work while closed).
	win:HookScript("OnShow", function()
		if state.stale then Refresh() end
	end)

	if not state.hooked then
		state.hooked = true
		Shy:On("SHY_THEME", function()
			if win then Shy.WhenSeen(win, "ledger.theme", ApplyTheme) end
		end)
		Shy:On("SHY_FONT", function()
			if win then Shy.WhenSeen(win, "ledger.theme", ApplyTheme) end
		end)
		Shy:On("SHY_BODY", function(f)
			if f == win and win:IsShown() then Refresh() end
		end)
		Shy:On("SHY_BAGS_SCANNED", function(_, source)
			if source == "ledger" or source == "money" or source == "mail" or source == "auctions" or source == "forgotten" then
				if win and win:IsShown() then Refresh() else state.stale = true end
			end
		end)
		Shy:On("SHY_MONEY", function()
			if win and win:IsShown() then Refresh() else state.stale = true end
		end)
	end

	state.building = false
end

function LedgerWindow.Open(guid)
	if not win then Build() end
	if guid ~= nil then state.scope = guid end
	state.open = true
	state.stale = true
	Shy.HUD.Update(win)
	if not win:IsShown() then win:Show() end
	Refresh()
end

function LedgerWindow.Close()
	state.open = false
	if not win then return end
	if UI.PadLetGo then UI.PadLetGo(win) end
	win:Hide()
end

function LedgerWindow.Toggle(guid)
	if LedgerWindow.IsShown() then
		LedgerWindow.Close()
	else
		LedgerWindow.Open(guid)
	end
end

function LedgerWindow.IsShown()
	return win ~= nil and win:IsShown() == true
end

function LedgerWindow.Refresh()
	Refresh()
end

function LedgerWindow.SetScope(guid)
	state.scope = guid or "all"
	Refresh()
end

function LedgerWindow.SetPeriod(index)
	if PERIODS[index] then
		state.period = index
		Refresh()
	end
end

function LedgerWindow.SetLeftTab(index)
	if LEFT_LABELS[index] then
		state.leftTab = index
		Refresh()
	end
end

function LedgerWindow.SetActivityFilter(index)
	if ACT_FILTERS[index] then
		state.actFilter = index
		Refresh()
	end
end

function LedgerWindow.State()
	return {
		win = win,
		scope = state.scope,
		period = state.period,
		leftTab = state.leftTab,
		actFilter = state.actFilter,
		chart = P.chart,
		kpis = P.kpis,
		leftList = P.leftList,
		rightList = P.rightList,
		scopeDrop = P.scopeDrop,
		periodSeg = P.periodSeg,
		leftSeg = P.leftSeg,
		actSeg = P.actSeg,
		leftWell = P.leftWell,
		rightWell = P.rightWell,
		actTitle = P.actTitle,
	}
end

-- Registers command and public API only; zero frames created at login.
function LedgerWindow.Init()
	T:Command("ledger", "gold history and best sources of profit", function()
		LedgerWindow.Toggle()
	end)
	function T:Ledger(guid)
		LedgerWindow.Open(guid)
	end
end
