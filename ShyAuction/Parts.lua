-- The parts the pages share: an item row, a trend line, a price chart, wells, and how a price compares with market.
--   P.Row(parent, opts)        an item row: slot, name in its quality color, a second line, money at the right with a
--                              word under it, and a trend line. row:Item(id, count), row:Say(name, sub),
--                              row:Price(copper, word, color), row:Trend(prices, color), row:Pick(on).
--                              opts.height, opts.click(row)
--   P.Versus(unit, market)     text for a price against the market, and its color: "16% under market" (good)
--   P.Spark(parent)            a trend line: spark:Set(prices, width, height, color)
--   P.Name(item, key)          the item's name, quality and icon (asked from the game when missing), and whether the
--                              game knew them (row.known after row:Item)
--   P.Gear(item, key, target)  ShyGear's verdict, mark ("upgrade" | "later") and addon, or nil
--   P.GearLink(link, target)   ShyGear's verdict on one listing's own link (random-suffix rolls differ)
--   P.JudgeRungs(ladder, target)  each listing's verdict and text. Returns true when the listings differ
--   P.Well(parent, opts)       a dark sunken well, so lists stay readable on busy looks
--   P.Owned(item)              how many you already have in bags and bank ("14 in bags", "6 in bags · 20 in bank")
--   P.Divider(parent)          a vertical divider in the current look's style (UI.Divider)

local ADDON, ns = ...
local UI = Shy.UI
local Theme = Shy.Theme
local C = UI.colors
local Shop = Shy.Shop

local P = {}
ns.Parts = P

-- Uncached items requested via RequestLoadItemDataByID. Redraws only when one of ours arrives.
local pendingItems = {}
if Shy.Memory then
	Shy.Memory.Cache("auction: pending item names", function() wipe(pendingItems) end)
end
do
	local itemEvents = CreateFrame("Frame")
	itemEvents:RegisterEvent("ITEM_DATA_LOAD_RESULT")
	itemEvents:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	itemEvents:SetScript("OnEvent", Shy.Clocked("auction: item names", function(_, _, itemID, success)
		if type(itemID) ~= "number" or issecretvalue(itemID) or not pendingItems[itemID] then return end
		pendingItems[itemID] = nil
		if success == false then return end
		if ns.Book and ns.Book.RecheckDeal then ns.Book.RecheckDeal(itemID) end
		if ns.Window and ns.Window.IsUp and ns.Window.IsUp() then ns.Window.Stale() end
		if ns.WatchPage and ns.WatchPage.RefreshStandalone then ns.WatchPage.RefreshStandalone() end
	end))
end

-- With the auction house's item key, uses the auction house's name and quality (gear gets its item level).
function P.Name(item, key)
	if key then
		local info = C_AuctionHouse.GetItemKeyInfo(key)
		if info and info.itemName and not issecretvalue(info.itemName) then
			local level = info.isEquipment and key.itemLevel and key.itemLevel > 0 and (" (%d)"):format(key.itemLevel) or ""
			return info.itemName .. level, info.quality or 1, info.iconFileID, true
		end
	end
	local name, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(item)
	if not name then
		if type(item) == "number" and not pendingItems[item] then
			pendingItems[item] = true
			C_Item.RequestLoadItemDataByID(item)
		end
		local q = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(item)
		if issecretvalue(q) or type(q) ~= "number" then q = 1 end
		return C_Item.GetItemNameByID(item) or ("Item " .. item), q, C_Item.GetItemIconByID(item), false
	end
	pendingItems[item] = nil
	return name, quality or 1, icon, true
end

function P.Gear(item, key, target)
	local gear = Shy.addons.Gear
	if not (gear and item) then return nil end
	if C_Item.IsEquippableItem and not C_Item.IsEquippableItem(item) then return nil end
	local verdict
	if key and gear.JudgeKey then
		local ok, v = pcall(gear.JudgeKey, gear, key, target)
		if ok then verdict = v end
	elseif gear.Judge then
		local _, link = C_Item.GetItemInfo(item)
		if not link then
			C_Item.RequestLoadItemDataByID(item)
			return nil, nil, gear
		end
		local ok, v = pcall(gear.Judge, gear, link, target)
		if ok then verdict = v end
	end
	local mark = verdict and gear.MarkFor and gear:MarkFor(verdict) or nil
	return verdict, mark, gear
end

-- A random-suffix group ("of the Boar") holds rolls with different stats, and its key describes only one of them.
function P.GearLink(link, target)
	local gear = Shy.addons.Gear
	if not (gear and gear.Judge) or type(link) ~= "string" or issecretvalue(link) then return nil end
	local ok, v = pcall(gear.Judge, gear, link, target)
	return ok and v or nil
end

function P.JudgeRungs(ladder, target)
	local gear = Shy.addons.Gear
	local firstWords, firstScore, varies
	for _, rung in ipairs(ladder) do
		local v = rung.link and P.GearLink(rung.link, target) or nil
		rung.verdict = v
		rung.words = v and gear and gear.Words and gear:Words(v) or nil
		if v then
			local score = v.score or 0
			if firstScore == nil then
				firstWords, firstScore = rung.words, score
			elseif rung.words ~= firstWords or math.abs(score - firstScore) > 0.05 then
				varies = true
			end
		end
	end
	return varies or false
end

function P.Owned(item)
	if not (item and C_Item.GetItemCount) then return nil end
	local bags = C_Item.GetItemCount(item, false) or 0
	local total = C_Item.GetItemCount(item, true) or bags
	if issecretvalue(bags) or issecretvalue(total) then return nil end
	local bank = math.max(0, total - bags)
	if bags > 0 and bank > 0 then
		return ("%d in bags · %d in bank"):format(bags, bank)
	elseif bags > 0 then
		return ("%d in your bags"):format(bags)
	elseif bank > 0 then
		return ("%d in your bank"):format(bank)
	end
	return nil
end

local wells = setmetatable({}, { __mode = "k" })
local function DressWell(w)
	local look = Theme.Look and Theme.Look() or nil
	local zone = look and UI.LOOK_ZONES and UI.LOOK_ZONES[look]
	local spec = zone and zone.well
	local alpha = w.card and 0.80 or 0.72
	w.fill:SetColorTexture(0.022, 0.024, 0.030, alpha)
	if spec and spec.art and UI.Mipped then
		UI.Mipped(w.rim, spec.art)
		local s = spec.slice or 4
		w.rim:SetTextureSliceMargins(s, s, s, s)
		w.rim:SetAlpha(0.85)
		w.rim:Show()
	elseif UI.LookArt and UI.LookArt.METAL_WELL and UI.Mipped then
		UI.Mipped(w.rim, UI.LookArt.METAL_WELL)
		local s = UI.LookArt.WELL_SLICE or 4
		w.rim:SetTextureSliceMargins(s, s, s, s)
		w.rim:SetAlpha(0.55)
		w.rim:Show()
	else
		w.rim:Hide()
	end
end
Shy:On("SHY_THEME", function()
	for w in pairs(wells) do DressWell(w) end
end)

function P.Well(parent, opts)
	opts = opts or {}
	local w = CreateFrame("Frame", nil, parent)
	w.card = opts.card == true
	UI.Skin(w, { 0, 0, 0, 0 }, C.border)
	w.fill = w:CreateTexture(nil, "BACKGROUND", nil, -2)
	w.fill:SetPoint("TOPLEFT", 1, -1)
	w.fill:SetPoint("BOTTOMRIGHT", -1, 1)
	w.shadow = w:CreateTexture(nil, "BACKGROUND", nil, -1)
	w.shadow:SetPoint("TOPLEFT", 1, -1)
	w.shadow:SetPoint("TOPRIGHT", -1, -1)
	w.shadow:SetHeight(14)
	w.shadow:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(w.shadow, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.36)
	w.lip = w:CreateTexture(nil, "BORDER", nil, 2)
	w.lip:SetPoint("BOTTOMLEFT", 1, 0)
	w.lip:SetPoint("BOTTOMRIGHT", -1, 0)
	w.lip:SetHeight(1)
	w.lip:SetColorTexture(1, 1, 1, 0.05)
	w.rim = w:CreateTexture(nil, "BORDER", nil, 1)
	w.rim:SetAllPoints()
	wells[w] = true
	DressWell(w)
	return w
end

local dividers = setmetatable({}, { __mode = "k" })
Shy:On("SHY_THEME", function()
	for d in pairs(dividers) do d:Dress() end
end)
function P.Divider(parent)
	if UI.Divider then
		local d = UI.Divider(parent)
		d:Dress()
		dividers[d] = true
		return d
	end
	local line = parent:CreateTexture(nil, "ARTWORK")
	line:SetWidth(1)
	UI.Paint(line, C.border, UI.RULE.line)
	return {
		Dress = function() end,
		Lay = function(_, x, tall)
			line:ClearAllPoints()
			line:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -6)
			line:SetHeight(math.max(1, tall - 12))
		end,
		SetShown = function(_, on) line:SetShown(on) end,
		Hide = function() line:Hide() end,
	}
end

function P.Versus(unit, market)
	if not (unit and market and market > 0) then return "", C.dim end
	local off = (unit - market) / market
	if math.abs(off) < 0.04 then return "at market", C.dim end
	if off < 0 then return ("%d%% under market"):format(math.floor(-off * 100 + 0.5)), C.good end
	return ("%d%% over"):format(math.floor(off * 100 + 0.5)), C.bad
end

-- Monotonic cubic Hermite interpolation (Fritsch-Carlson): a smooth curve through (xs, ys) that stays in range.
local splineD, splineM = {}, {}
local function PrepareSpline(xs, ys, n)
	for i = 1, n - 1 do
		local dx = xs[i + 1] - xs[i]
		splineD[i] = dx > 1e-6 and ((ys[i + 1] - ys[i]) / dx) or 0
	end
	if n == 2 then
		splineM[1], splineM[2] = splineD[1] * 0.45, splineD[1] * 0.45
		return
	end
	splineM[1], splineM[n] = splineD[1], splineD[n - 1]
	for i = 2, n - 1 do
		local d0, d1 = splineD[i - 1], splineD[i]
		if d0 * d1 <= 0 then
			splineM[i] = 0
		else
			splineM[i] = (2 * d0 * d1) / (d0 + d1)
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
	local t = (x - xs[k]) / h
	local t2 = t * t
	local t3 = t2 * t
	local h00 = 2 * t3 - 3 * t2 + 1
	local h10 = t3 - 2 * t2 + t
	local h01 = -2 * t3 + 3 * t2
	local h11 = t3 - t2
	return h00 * ys[k] + h10 * h * splineM[k] + h01 * ys[k + 1] + h11 * h * splineM[k + 1]
end

function P.Truncated(fs)
	if not (fs and fs.IsShown and fs:IsShown()) then return false end
	if fs.IsTruncated and fs:IsTruncated() then return true end
	local w = fs.GetWidth and fs:GetWidth()
	local sw = fs.GetStringWidth and fs:GetStringWidth()
	if w and sw and not issecretvalue(w) and not issecretvalue(sw) and w > 1 and sw > w + 0.5 then
		return true
	end
	return false
end

local STROKE_ART = Shy.MEDIA .. "Stroke"
local AREA_ART = Shy.MEDIA .. "Area"
local DOT_ART = (Shy.Skin and Shy.Skin.GLYPH and Shy.Skin.GLYPH.dot) or (Shy.MEDIA .. "GlyphDot")
local GLOW_ART = (Shy.Brand and Shy.Brand.GLOW) or (Shy.MEDIA .. "Glow")
local STROKE_STEP = math.log(48 / 2.5) / 31

local function Unsnap(region)
	if region.SetSnapToPixelGrid then region:SetSnapToPixelGrid(false) end
	if region.SetTexelSnappingBias then region:SetTexelSnappingBias(0) end
	return region
end

local function Lift(r, g, b, by)
	return r + (1 - r) * by, g + (1 - g) * by, b + (1 - b) * by
end

local function CircleTex(parent, layer, sub, size)
	local tex = parent:CreateTexture(nil, layer or "OVERLAY", nil, sub or 1)
	if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
	tex:SetSize(size, size)
	tex:SetTexture(DOT_ART, nil, nil, "TRILINEAR")
	return tex
end

local function GlowTex(parent, layer, sub, size)
	local tex = parent:CreateTexture(nil, layer or "OVERLAY", nil, sub or 0)
	if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
	tex:SetSize(size, size)
	tex:SetTexture(GLOW_ART, nil, nil, "TRILINEAR")
	return tex
end

-- An antialiased line with a 1px feathered edge, using ShyCore's multi-band Stroke cross-section texture.
local function CrispLine(parent, layer, sub, corePx)
	local line = Unsnap(parent:CreateLine(nil, layer or "ARTWORK", nil, sub or 2))
	local span = corePx + 2
	local k = math.min(32, math.max(1, math.floor(math.log(math.max(span, 2.5) / 2.5) / STROKE_STEP + 1.5)))
	local u = (k - 0.5) * 4 / 128
	line:SetTexture(STROKE_ART, "CLAMP", "CLAMP")
	line:SetTexCoord(u, u, 0, 1)
	line:SetThickness(span)
	return line
end

-- A soft gaussian glow drawn under a stroke, using ShyCore's Area ribbon cross-section.
local function GlowLine(parent, layer, sub, widePx)
	local line = Unsnap(parent:CreateLine(nil, layer or "ARTWORK", nil, sub or 1))
	line:SetTexture(AREA_ART)
	line:SetTexCoord(0.49, 0.51, 0, 1)
	line:SetThickness(widePx)
	return line
end

local function CompactPrice(copper, into)
	local c = math.floor((copper or 0) + 0.5)
	if c >= (COPPER_PER_GOLD or 10000) then
		local silv = COPPER_PER_SILVER or 100
		c = math.floor((c + silv * 0.5) / silv) * silv
	end
	return UI.Money(c, true, 9, into)
end

local function ShowReg(reg)
	if reg.hidden then
		reg.hidden = nil
		reg:Show()
	end
end

local function HideReg(reg)
	if not reg.hidden then
		reg.hidden = true
		reg:Hide()
	end
end

local function Reanchor(reg)
	if reg.anchored then
		reg:ClearAllPoints()
	else
		reg.anchored = true
	end
end

local sparkX, sparkY = {}, {}
local function SparkSet(self, prices, width, height, color)
	local n = prices and #prices or 0
	if n < 2 then
		self.sigN = 0
		if self.ready then
			HideReg(self.startDot)
			HideReg(self.dot)
			for i = 1, #self.lines do HideReg(self.lines[i]) end
		end
		return
	end
	local p1, p2, pN = prices[1], prices[2], prices[n]
	if self.ready and self.sigN == n and self.sig1 == p1 and self.sig2 == p2 and self.sigLast == pN
		and self.sigW == width and self.sigH == height and self.sigC == color then
		return
	end
	if self.sigW ~= width or self.sigH ~= height then
		self:SetSize(width, height)
	end
	self.sigN, self.sig1, self.sig2, self.sigLast = n, p1, p2, pN
	self.sigW, self.sigH, self.sigC = width, height, color

	if not self.ready then
		self.ready = true
		self.startDot = CircleTex(self, "OVERLAY", 1, 3.5)
		self.dot = CircleTex(self, "OVERLAY", 2, 5.0)
	end

	local lo, hi = math.huge, 0
	for i = 1, n do
		local p = prices[i]
		if p < lo then lo = p end
		if p > hi then hi = p end
	end
	if hi - lo < 1 then
		lo, hi = lo - 1, hi + 1
	else
		local pad = (hi - lo) * 0.15
		lo, hi = lo - pad, hi + pad
	end
	local padL, padR, padY = 2.5, 3.5, 2.5
	local spanX = math.max(8, width - padL - padR)
	local spanY = math.max(6, height - padY * 2)
	local up = spanY / math.max(1, hi - lo)
	for i = 1, n do
		sparkX[i] = padL + (i - 1) / (n - 1) * spanX
		sparkY[i] = padY + (prices[i] - lo) * up
	end
	if n >= 3 then PrepareSpline(sparkX, sparkY, n) end

	local r, g, b = color[1], color[2], color[3]
	local lr, lg, lb = Lift(r, g, b, 0.16)
	local br, bgc, bb = Lift(r, g, b, 0.48)
	local segs = n == 2 and 1 or math.min(5, math.max(3, n))
	for i = 1, math.max(segs, #self.lines) do
		local line = self.lines[i]
		if i <= segs then
			if not line then
				line = CrispLine(self, "ARTWORK", 1, 1.5)
				self.lines[i] = line
			end
			local x0, x1, y0, y1
			if n == 2 then
				x0, y0, x1, y1 = sparkX[1], sparkY[1], sparkX[2], sparkY[2]
			else
				x0 = padL + (i - 1) / segs * spanX
				x1 = padL + i / segs * spanX
				y0 = SampleSpline(sparkX, sparkY, n, x0)
				y1 = SampleSpline(sparkX, sparkY, n, x1)
			end
			line:SetStartPoint("BOTTOMLEFT", self, x0, y0)
			line:SetEndPoint("BOTTOMLEFT", self, x1, y1)
			line:SetVertexColor(lr, lg, lb, 1)
			ShowReg(line)
		elseif line then
			HideReg(line)
		end
	end

	Reanchor(self.startDot)
	self.startDot:SetPoint("CENTER", self, "BOTTOMLEFT", sparkX[1], sparkY[1])
	self.startDot:SetVertexColor(r, g, b, 0.50)
	ShowReg(self.startDot)

	Reanchor(self.dot)
	self.dot:SetPoint("CENTER", self, "BOTTOMLEFT", sparkX[n], sparkY[n])
	self.dot:SetVertexColor(br, bgc, bb, 1)
	ShowReg(self.dot)
end
function P.Spark(parent)
	local spark = CreateFrame("Frame", nil, parent)
	spark.lines = {}
	spark.Set = SparkSet
	return spark
end

-- The price history chart. The area fill is SetVertexOffset trapezoids, so it has no stair steps.
local chartX, chartY, chosenIdxScratch, showNodeScratch = {}, {}, {}, {}
local function UpdateChartStats(chart, pt)
	local s = chart.series
	if not s then return end
	if pt then
		chart.statMid:Hide()
		chart.mktSwatch:Hide()
		local label = pt.kind == "now" and "Live lowest" or (pt.when or "Recorded")
		chart.statLeft:SetText(label)
		UI.Ink(chart.statLeft, C.head)
		local vs, tone = P.Versus(pt.price, s.market)
		local rightWord = UI.Money(pt.price, true, 9, chart.statRight)
		if vs ~= "" and vs ~= "at market" then
			rightWord = rightWord .. "  " .. (vs:gsub(" market", ""))
		end
		chart.statRight:SetText(rightWord)
		UI.Ink(chart.statRight, tone ~= C.dim and tone or C.text)
		chart.statLeft:Show()
		chart.statRight:Show()
		return
	end
	if chart.flat then
		chart.statLeft:SetText("|cff8d939eSteady|r")
		UI.Ink(chart.statLeft, C.dim)
		chart.statRight:SetText(CompactPrice(s.low, chart.statRight))
		UI.Ink(chart.statRight, C.text)
		chart.statMid:Hide()
		chart.mktSwatch:Hide()
	else
		chart.statLeft:SetText("|cff8d939eLow|r " .. CompactPrice(s.low, chart.statLeft))
		UI.Ink(chart.statLeft, C.good)
		chart.statRight:SetText("|cff8d939eHigh|r " .. CompactPrice(s.high, chart.statRight))
		UI.Ink(chart.statRight, C.text)
		local showMkt = (s.market and s.market > 0 and (chart.drawnW or 0) >= 210) == true
		chart.statMid:SetShown(showMkt)
		chart.mktSwatch:SetShown(showMkt)
	end
	chart.statLeft:Show()
	chart.statRight:Show()
end

local function EnsureChartCursor(chart)
	if chart.cursorReady then return end
	chart.cursorReady = true
	chart.cursorV = Unsnap(chart:CreateTexture(nil, "OVERLAY", nil, 2))
	chart.cursorV:SetWidth(1)
	chart.cursorV:SetColorTexture(1, 1, 1, 0.34)

	chart.cursorH = Unsnap(chart:CreateTexture(nil, "OVERLAY", nil, 2))
	chart.cursorH:SetHeight(1)
	chart.cursorH:SetColorTexture(1, 1, 1, 0.22)

	chart.cursorGlow = GlowTex(chart, "OVERLAY", 3, 20)
	chart.cursorRing = CircleTex(chart, "OVERLAY", 4, 9.5)
	chart.cursorRing:SetVertexColor(1, 1, 1, 0.96)
	chart.cursorCore = CircleTex(chart, "OVERLAY", 5, 5.0)
	chart.cursorCore:SetPoint("CENTER", chart.cursorRing, "CENTER")
	chart.cursorGlow:SetPoint("CENTER", chart.cursorRing, "CENTER")
end

local function EnsureChartChrome(chart)
	if chart.ready then return end
	chart.ready = true
	chart:EnableMouse(true)

	chart.statLeft = Shop.Text(chart, UI.NameFont(UI.TYPE.tiny), C.good)
	chart.statLeft:SetPoint("TOPLEFT", 1, -1)
	chart.statLeft:SetJustifyH("LEFT")
	chart.statLeft:SetWordWrap(false)

	chart.statRight = Shop.Text(chart, UI.NameFont(UI.TYPE.tiny), C.text)
	chart.statRight:SetPoint("TOPRIGHT", -1, -1)
	chart.statRight:SetJustifyH("RIGHT")
	chart.statRight:SetWordWrap(false)

	chart.statMid = Shop.Text(chart, UI.NameFont(UI.TYPE.tiny), C.alert)
	chart.statMid:SetText("Mkt")
	chart.statMid:SetAlpha(0.86)
	chart.statMid:SetPoint("TOP", 5, -1)
	chart.mktSwatch = Unsnap(chart:CreateTexture(nil, "ARTWORK"))
	chart.mktSwatch:SetSize(8, 1.4)
	chart.mktSwatch:SetColorTexture(C.alert[1], C.alert[2], C.alert[3], 0.8)
	chart.mktSwatch:SetPoint("RIGHT", chart.statMid, "LEFT", -3, 0)

	chart.bg = chart:CreateTexture(nil, "BACKGROUND", nil, -3)
	chart.bg:SetColorTexture(0.010, 0.012, 0.016, 0.72)
	chart.topShade = chart:CreateTexture(nil, "BACKGROUND", nil, -2)
	chart.topShade:SetColorTexture(1, 1, 1, 1)
	chart.topShade:SetPoint("TOPLEFT", chart.bg, "TOPLEFT", 1, -1)
	chart.topShade:SetPoint("TOPRIGHT", chart.bg, "TOPRIGHT", -1, -1)
	chart.topShade:SetHeight(12)
	Shy.Gradient(chart.topShade, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.34)

	chart.topRule = chart:CreateTexture(nil, "BORDER", nil, 0)
	chart.topRule:SetHeight(1)
	chart.topRule:SetPoint("TOPLEFT", chart.bg, "TOPLEFT")
	chart.topRule:SetPoint("TOPRIGHT", chart.bg, "TOPRIGHT")
	UI.Paint(chart.topRule, C.border, 0.38)
	chart.leftRule = chart:CreateTexture(nil, "BORDER", nil, 0)
	chart.leftRule:SetWidth(1)
	chart.leftRule:SetPoint("TOPLEFT", chart.bg, "TOPLEFT")
	chart.leftRule:SetPoint("BOTTOMLEFT", chart.bg, "BOTTOMLEFT")
	UI.Paint(chart.leftRule, C.border, 0.32)
	chart.rightRule = chart:CreateTexture(nil, "BORDER", nil, 0)
	chart.rightRule:SetWidth(1)
	chart.rightRule:SetPoint("TOPRIGHT", chart.bg, "TOPRIGHT")
	chart.rightRule:SetPoint("BOTTOMRIGHT", chart.bg, "BOTTOMRIGHT")
	UI.Paint(chart.rightRule, C.border, 0.32)
	chart.axisRule = chart:CreateTexture(nil, "BORDER", nil, 1)
	chart.axisRule:SetHeight(1)
	chart.axisRule:SetPoint("BOTTOMLEFT", chart.bg, "BOTTOMLEFT")
	chart.axisRule:SetPoint("BOTTOMRIGHT", chart.bg, "BOTTOMRIGHT")
	UI.Paint(chart.axisRule, C.border, 0.62)

	chart.grid25 = chart:CreateTexture(nil, "BACKGROUND", nil, -1)
	chart.grid25:SetHeight(1)
	UI.Paint(chart.grid25, C.border, 0.09)
	chart.grid50 = chart:CreateTexture(nil, "BACKGROUND", nil, -1)
	chart.grid50:SetHeight(1)
	chart.grid50:SetPoint("LEFT", chart.bg, "LEFT", 1, 0)
	chart.grid50:SetPoint("RIGHT", chart.bg, "RIGHT", -1, 0)
	UI.Paint(chart.grid50, C.border, 0.15)
	chart.grid75 = chart:CreateTexture(nil, "BACKGROUND", nil, -1)
	chart.grid75:SetHeight(1)
	UI.Paint(chart.grid75, C.border, 0.09)

	chart.liveGlow = GlowTex(chart, "OVERLAY", 0, 17)

	local function ShowPointTip(self, idx)
		local s = self.series
		local pt = s and s.points and s.points[idx]
		if not pt then return end
		EnsureChartCursor(self)
		local px, py = self.pxs[idx], self.pys[idx]
		local c = self.drawnColor or C.hot

		Reanchor(self.cursorV)
		self.cursorV:SetPoint("BOTTOM", self, "BOTTOMLEFT", px, self.axisH)
		self.cursorV:SetHeight(self.plotH)
		ShowReg(self.cursorV)

		Reanchor(self.cursorH)
		self.cursorH:SetPoint("LEFT", self, "BOTTOMLEFT", 1, py)
		self.cursorH:SetPoint("RIGHT", self, "BOTTOMRIGHT", -1, py)
		self.cursorH:SetColorTexture(c[1], c[2], c[3], 0.28)
		ShowReg(self.cursorH)

		Reanchor(self.cursorRing)
		self.cursorRing:SetPoint("CENTER", self, "BOTTOMLEFT", px, py)
		self.cursorCore:SetVertexColor(c[1], c[2], c[3], 1)
		self.cursorGlow:SetVertexColor(c[1], c[2], c[3], 0.55)
		ShowReg(self.cursorGlow)
		ShowReg(self.cursorRing)
		ShowReg(self.cursorCore)

		UpdateChartStats(self, pt)
		if self.onHover then self.onHover(pt, s) end

		local tip = UI.GameTipAt and UI.GameTipAt(self) or GameTooltip
		if tip and tip.SetOwner then
			if not UI.GameTipAt then tip:SetOwner(self, "ANCHOR_LEFT") end
			tip:ClearLines()
			tip:AddLine(pt.when or "Recorded price", 1, 0.82, 0)
			local vs = P.Versus(pt.price, s.market)
			local line = UI.Money(pt.price, true, 11) .. (vs ~= "" and ("  (" .. vs .. ")") or "")
			tip:AddLine(line, 0.93, 0.94, 0.96)
			if s.market and s.market > 0 then
				tip:AddLine("Market: " .. UI.Money(s.market, true, 10), 0.72, 0.74, 0.78)
			end
			if pt.kind ~= "now" and pt.scans and pt.scans > 0 then
				tip:AddLine(("%d %s that day"):format(pt.scans, pt.scans == 1 and "sighting" or "sightings"), 0.58, 0.62, 0.68)
			end
			if s.high > s.low then
				tip:AddLine(("Range: %s – %s"):format(UI.Money(s.low, true, 10), UI.Money(s.high, true, 10)), 0.52, 0.55, 0.62)
			end
			tip:Show()
		end
	end

	local function Scrub(self)
		local s = self.series
		if not (s and s.points and #s.points >= 2 and self.pxs) then return end
		if not (GetCursorPosition and self.GetLeft and self.GetEffectiveScale) then return end
		local left = self:GetLeft()
		local scale = self:GetEffectiveScale()
		if not (left and scale and not issecretvalue(left) and not issecretvalue(scale) and scale > 0) then return end
		local cx = GetCursorPosition() / scale - left
		local bestIdx, bestDist = 1, math.huge
		for i = 1, #s.points do
			local d = math.abs((self.pxs[i] or 0) - cx)
			if d < bestDist then bestIdx, bestDist = i, d end
		end
		if self.hoverIdx ~= bestIdx then
			self.hoverIdx = bestIdx
			ShowPointTip(self, bestIdx)
		end
	end

	chart:SetScript("OnEnter", function(self)
		self.hoverIdx = nil
		Scrub(self)
		self:SetScript("OnUpdate", Scrub)
	end)
	chart:SetScript("OnLeave", function(self)
		self:SetScript("OnUpdate", nil)
		self.hoverIdx = nil
		if self.cursorReady then
			HideReg(self.cursorV)
			HideReg(self.cursorH)
			HideReg(self.cursorGlow)
			HideReg(self.cursorRing)
			HideReg(self.cursorCore)
		end
		UpdateChartStats(self, nil)
		GameTooltip:Hide()
		if self.onHover then self.onHover(nil, self.series) end
	end)
end

function P.PriceChart(parent)
	local chart = CreateFrame("Frame", nil, parent)
	chart.lines, chart.glowLines, chart.bars, chart.mktDashes = {}, {}, {}, {}
	chart.nodes, chart.ticks, chart.vGrids, chart.xLabels = {}, {}, {}, {}

	function chart:Set(series, width, height, color, onHover)
		self.series, self.onHover = series, onHover
		self:SetSize(width, height)
		local pts = series and series.points
		local n = pts and #pts or 0
		if n < 2 then
			self.drawnStamp = nil
			if self.ready then
				for i = 1, #self.lines do HideReg(self.lines[i]) end
				for i = 1, #self.glowLines do HideReg(self.glowLines[i]) end
				for i = 1, #self.bars do HideReg(self.bars[i]) end
				for i = 1, #self.mktDashes do HideReg(self.mktDashes[i]) end
				for i = 1, #self.nodes do HideReg(self.nodes[i].rim); HideReg(self.nodes[i].dot) end
				for i = 1, #self.ticks do HideReg(self.ticks[i]) end
				for i = 1, #self.vGrids do HideReg(self.vGrids[i]) end
				for i = 1, #self.xLabels do self.xLabels[i]:Hide() end
				HideReg(self.liveGlow)
				self.statLeft:Hide()
				self.statMid:Hide()
				self.mktSwatch:Hide()
				self.statRight:Hide()
			end
			return
		end
		if self.ready and series.stamp and self.drawnStamp == series.stamp
			and self.drawnW == width and self.drawnH == height and self.drawnColor == color then
			return
		end
		local sizeChanged = self.drawnW ~= width or self.drawnH ~= height
		self.drawnStamp, self.drawnW, self.drawnH, self.drawnColor = series.stamp, width, height, color
		EnsureChartChrome(self)

		local statH = 16
		local axisH = 15
		local plotH = math.max(28, height - statH - axisH)
		self.statH, self.axisH, self.plotH = statH, axisH, plotH

		if sizeChanged then
			Reanchor(self.bg)
			self.bg:SetPoint("TOPLEFT", 0, -statH)
			self.bg:SetPoint("BOTTOMRIGHT", 0, axisH)
			Reanchor(self.grid25)
			self.grid25:SetPoint("BOTTOMLEFT", 1, axisH + plotH * 0.25)
			self.grid25:SetPoint("BOTTOMRIGHT", -1, axisH + plotH * 0.25)
			Reanchor(self.grid75)
			self.grid75:SetPoint("BOTTOMLEFT", 1, axisH + plotH * 0.75)
			self.grid75:SetPoint("BOTTOMRIGHT", -1, axisH + plotH * 0.75)
		end

		local lo, hi = series.low, series.high
		if series.market and series.market > 0 then
			if series.market < lo then lo = series.market end
			if series.market > hi then hi = series.market end
		end
		local flat = (hi - lo) < 1
		self.flat = flat
		local minY, maxY = lo, hi
		if flat then
			minY, maxY = math.max(0, lo * 0.9 - 1), hi * 1.1 + 1
		else
			local pad = (hi - lo) * 0.16
			minY, maxY = math.max(0, lo - pad * 0.8), hi + pad * 0.9
		end

		UpdateChartStats(self, self.hoverIdx and pts[self.hoverIdx] or nil)

		local padX = 9
		local padY = 6
		local spanX = math.max(12, width - padX * 2)
		local spanY = math.max(12, plotH - padY * 2)
		local up = spanY / math.max(1, maxY - minY)

		self.pxs = self.pxs or {}
		self.pys = self.pys or {}
		wipe(self.pxs)
		wipe(self.pys)
		for i = 1, n do
			local px = padX + (pts[i].t or ((i - 1) / (n - 1))) * spanX
			if i > 1 and px <= chartX[i - 1] + 0.5 then px = chartX[i - 1] + 0.5 end
			local py = axisH + padY + (pts[i].price - minY) * up
			chartX[i], chartY[i] = px, py
			self.pxs[i], self.pys[i] = px, py
		end
		if n >= 3 then PrepareSpline(chartX, chartY, n) end

		local dashes = 6
		if series.market and series.market > 0 then
			local my = axisH + padY + (series.market - minY) * up
			local innerW = math.max(10, width - 6)
			local stepW = innerW / dashes
			local dashW = math.max(4, stepW * 0.58)
			for i = 1, dashes do
				local d = self.mktDashes[i]
				if not d then
					d = Unsnap(self:CreateTexture(nil, "ARTWORK", nil, 0))
					d:SetHeight(1.2)
					self.mktDashes[i] = d
				end
				Reanchor(d)
				d:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 3 + (i - 1) * stepW, my)
				d:SetWidth(dashW)
				d:SetColorTexture(C.alert[1], C.alert[2], C.alert[3], 0.48)
				ShowReg(d)
			end
		else
			for i = 1, #self.mktDashes do HideReg(self.mktDashes[i]) end
		end

		local r, g, b = color[1], color[2], color[3]
		local lr, lg, lb = Lift(r, g, b, 0.22)
		local x0All, x1All = chartX[1], chartX[n]
		local curveW = math.max(1, x1All - x0All)
		local plotBottom = axisH + 1
		local segs = n == 2 and 1 or 11

		for i = 1, math.max(segs, #self.bars) do
			local bar = self.bars[i]
			if i <= segs then
				if not bar then
					bar = Unsnap(self:CreateTexture(nil, "BACKGROUND", nil, 0))
					bar:SetColorTexture(1, 1, 1, 1)
					self.bars[i] = bar
				end
				local sx0, sx1, sy0, sy1
				if n == 2 then
					sx0, sy0, sx1, sy1 = chartX[1], chartY[1], chartX[2], chartY[2]
				else
					sx0 = x0All + (i - 1) / segs * curveW
					sx1 = x0All + i / segs * curveW
					sy0 = SampleSpline(chartX, chartY, n, sx0)
					sy1 = SampleSpline(chartX, chartY, n, sx1)
				end
				local h0 = math.max(1, sy0 - plotBottom)
				local h1 = math.max(1, sy1 - plotBottom)
				local topH = math.max(h0, h1)
				Reanchor(bar)
				bar:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", sx0, plotBottom)
				bar:SetSize(math.max(0.5, sx1 - sx0), topH)
				if bar.SetVertexOffset and UPPER_LEFT_VERTEX then
					bar:SetVertexOffset(UPPER_LEFT_VERTEX, 0, h0 - topH)
					bar:SetVertexOffset(UPPER_RIGHT_VERTEX, 0, h1 - topH)
				end
				Shy.Gradient(bar, "VERTICAL", r, g, b, 0.015, r, g, b, 0.26)
				ShowReg(bar)
			elseif bar then
				HideReg(bar)
			end
		end

		for i = 1, math.max(segs, #self.lines) do
			local line = self.lines[i]
			local glow = self.glowLines[i]
			if i <= segs then
				if not glow then
					glow = GlowLine(self, "ARTWORK", 1, 7.5)
					self.glowLines[i] = glow
				end
				if not line then
					line = CrispLine(self, "ARTWORK", 2, 1.85)
					self.lines[i] = line
				end
				local sx0, sx1, sy0, sy1
				if n == 2 then
					sx0, sy0, sx1, sy1 = chartX[1], chartY[1], chartX[2], chartY[2]
				else
					sx0 = x0All + (i - 1) / segs * curveW
					sx1 = x0All + i / segs * curveW
					sy0 = SampleSpline(chartX, chartY, n, sx0)
					sy1 = SampleSpline(chartX, chartY, n, sx1)
				end
				glow:SetStartPoint("BOTTOMLEFT", self, sx0, sy0)
				glow:SetEndPoint("BOTTOMLEFT", self, sx1, sy1)
				glow:SetVertexColor(r, g, b, 0.28)
				ShowReg(glow)

				line:SetStartPoint("BOTTOMLEFT", self, sx0, sy0)
				line:SetEndPoint("BOTTOMLEFT", self, sx1, sy1)
				line:SetVertexColor(lr, lg, lb, 1)
				ShowReg(line)
			else
				if line then HideReg(line) end
				if glow then HideReg(glow) end
			end
		end

		-- The first, low, high and live dots always show. Others show when spaced apart.
		wipe(showNodeScratch)
		showNodeScratch[1], showNodeScratch[n] = true, true
		if series.lowIdx then showNodeScratch[series.lowIdx] = true end
		if series.highIdx then showNodeScratch[series.highIdx] = true end
		local prevShownX = chartX[1]
		for i = 2, n - 1 do
			if showNodeScratch[i] or ((chartX[i] - prevShownX) >= 16 and (chartX[n] - chartX[i]) >= 16) then
				showNodeScratch[i] = true
				prevShownX = chartX[i]
			end
		end

		for i = 1, math.max(n, #self.nodes) do
			local node = self.nodes[i]
			if i <= n and showNodeScratch[i] then
				if not node then
					node = {
						rim = CircleTex(self, "OVERLAY", 1, 7.2),
						dot = CircleTex(self, "OVERLAY", 2, 4.4),
					}
					node.rim:SetVertexColor(0.02, 0.025, 0.035, 0.96)
					node.dot:SetPoint("CENTER", node.rim, "CENTER")
					self.nodes[i] = node
				end
				Reanchor(node.rim)
				node.rim:SetPoint("CENTER", self, "BOTTOMLEFT", chartX[i], chartY[i])
				if i == n then
					node.rim:SetSize(8.6, 8.6)
					node.dot:SetSize(5.4, 5.4)
					local br, bgc, bb = Lift(r, g, b, 0.55)
					node.dot:SetVertexColor(br, bgc, bb, 1)
					Reanchor(self.liveGlow)
					self.liveGlow:SetPoint("CENTER", node.rim, "CENTER")
					self.liveGlow:SetVertexColor(r, g, b, 0.48)
					ShowReg(self.liveGlow)
				else
					node.rim:SetSize(7.0, 7.0)
					node.dot:SetSize(4.2, 4.2)
					node.dot:SetVertexColor(lr, lg, lb, 1)
				end
				ShowReg(node.rim)
				ShowReg(node.dot)
			elseif node then
				HideReg(node.rim)
				HideReg(node.dot)
			end
		end

		wipe(chosenIdxScratch)
		chosenIdxScratch[1] = 1
		if n >= 3 then
			local lastPlacedX = chartX[1]
			for i = 2, n - 1 do
				if pts[i].short and (chartX[i] - lastPlacedX) >= 48 and (chartX[n] - chartX[i]) >= 48 then
					chosenIdxScratch[#chosenIdxScratch + 1] = i
					lastPlacedX = chartX[i]
				end
			end
		end
		chosenIdxScratch[#chosenIdxScratch + 1] = n

		for k = 1, math.max(#chosenIdxScratch, #self.xLabels) do
			local lbl = self.xLabels[k]
			local tick = self.ticks[k]
			local vGrid = self.vGrids[k]
			local idx = chosenIdxScratch[k]
			if idx then
				if not lbl then
					lbl = Shop.Text(self, UI.NameFont(UI.TYPE.tiny), C.dim)
					self.xLabels[k] = lbl
				end
				if not tick then
					tick = Unsnap(self:CreateTexture(nil, "BORDER", nil, 2))
					tick:SetSize(1, 3)
					UI.Paint(tick, C.border, 0.72)
					self.ticks[k] = tick
				end
				local px = chartX[idx]
				Reanchor(tick)
				tick:SetPoint("TOP", self, "BOTTOMLEFT", px, axisH)
				ShowReg(tick)

				if k > 1 and k < #chosenIdxScratch then
					if not vGrid then
						vGrid = Unsnap(self:CreateTexture(nil, "BACKGROUND", nil, -1))
						vGrid:SetWidth(1)
						UI.Paint(vGrid, C.border, 0.08)
						self.vGrids[k] = vGrid
					end
					Reanchor(vGrid)
					vGrid:SetPoint("BOTTOM", self, "BOTTOMLEFT", px, axisH + 1)
					vGrid:SetHeight(plotH - 2)
					ShowReg(vGrid)
				elseif vGrid then
					HideReg(vGrid)
				end

				lbl:ClearAllPoints()
				lbl:SetText(pts[idx].short or "")
				UI.Ink(lbl, idx == n and C.text or C.dim)
				if k == 1 then
					lbl:SetJustifyH("LEFT")
					lbl:SetPoint("BOTTOMLEFT", 1, 1)
				elseif k == #chosenIdxScratch then
					lbl:SetJustifyH("RIGHT")
					lbl:SetPoint("BOTTOMRIGHT", -1, 1)
				else
					lbl:SetJustifyH("CENTER")
					lbl:SetPoint("BOTTOM", self, "BOTTOMLEFT", px, 1)
				end
				lbl:Show()
			else
				if lbl then lbl:Hide() end
				if tick then HideReg(tick) end
				if vGrid then HideReg(vGrid) end
			end
		end
	end
	return chart
end

-- The stripe is created only when an even row first needs it.
function P.Zebra(frame, even)
	if even and not frame.zebra then
		local z = frame:CreateTexture(nil, "BACKGROUND", nil, -2)
		z:SetAllPoints()
		z:SetColorTexture(1, 1, 1, 0.035)
		frame.zebra = z
	end
	if frame.zebra then
		frame.zebra:SetShown(even == true and not frame.picked)
	end
end

local function WashZebra(self, even)
	self.even = even == true
	P.Zebra(self, self.even)
end

local function WashPick(self, on)
	on = on == true
	if not on and self.picked == false then return end
	self.picked = on
	if on then
		if not self.wash then
			self.wash = self:CreateTexture(nil, "BACKGROUND")
			self.wash:SetAllPoints()
			self.wash:SetColorTexture(1, 1, 1, 1)
			self.edge = self:CreateTexture(nil, "BORDER")
			self.edge:SetPoint("TOPLEFT")
			self.edge:SetPoint("BOTTOMLEFT")
			self.edge:SetWidth(2)
		end
		self.wash:Show()
		self.edge:Show()
		local r, g, b = Theme.AccentSolid()
		if self.pickR ~= r or self.pickG ~= g or self.pickB ~= b then
			self.pickR, self.pickG, self.pickB = r, g, b
			Shy.Gradient(self.wash, "HORIZONTAL", r, g, b, 0.3, r, g, b, 0.06)
			self.edge:SetColorTexture(r, g, b, 1)
		end
	elseif self.wash then
		self.wash:Hide()
		self.edge:Hide()
	end
	if self.zebra then self.zebra:SetShown(self.even == true and not on) end
end

local function Wash(row)
	row.hot = row:CreateTexture(nil, "BACKGROUND")
	row.hot:SetAllPoints()
	UI.Paint(row.hot, C.hot, UI.HOVER.row)
	row.hot:Hide()
	row.picked = false
	row.Zebra = WashZebra
	row.Pick = WashPick
end
P.Wash = Wash

local TIP_RIGHT = { side = "RIGHT" }

local function ShowItemTip(tip, id, key, link)
	if type(link) == "string" and not issecretvalue(link) then
		tip:SetHyperlink(link)
	elseif key and tip.SetItemKey and ((key.itemSuffix and key.itemSuffix ~= 0) or (key.itemLevel and key.itemLevel > 0)) then
		local req = C_AuctionHouse and C_AuctionHouse.GetItemKeyRequiredLevel and C_AuctionHouse.GetItemKeyRequiredLevel(key) or nil
		tip:SetItemKey(key.itemID, key.itemLevel or 0, key.itemSuffix or 0, req)
	else
		tip:SetItemByID(id)
	end
	if not tip:IsShown() then GameTooltip:Show() end
end
P.ShowItemTip = ShowItemTip

local Enter = Shy.Clocked("auction: a row hovered", function(self)
	if self.follow then self.follow(self) end   -- in a list, the gamepad scrolls the next row into view
	self.hot:Show()
	self._shyTip, self._gameTip = nil, nil
	if not self.id then
		if UI.Tip and (P.Truncated(self.name) or P.Truncated(self.sub)) then
			self._shyTip = true
			UI.Tip(self, self.name:GetText(), self.sub:GetText(), TIP_RIGHT)
		end
		return
	end
	local tip = UI.GameTipAt(self, self.icon)
	if tip then
		self._gameTip = true
		ShowItemTip(tip, self.id, self.key)
	end
end)

local Leave = Shy.Clocked("auction: a row left", function(self)
	self.hot:Hide()
	if self._shyTip then
		self._shyTip = nil
		if UI.TipHide then UI.TipHide(self) end
	end
	if self._gameTip then
		self._gameTip = nil
		if GameTooltip:IsShown() then GameTooltip:Hide() end
	end
end)

local function RowItem(self, id, count, key, skipGear)
	self.id, self.key = id, key
	local name, quality, icon, known = P.Name(id, key)
	self.known = known
	self.icon:SetTexture(icon or 134400)
	self.slot:Quality(quality)
	local color = ITEM_QUALITY_COLORS[quality or 1]
	self.name:SetText(name)
	if color then self.name:SetTextColor(color.r, color.g, color.b) end
	local countText = count and count > 1 and count or ""
	if self.countText ~= countText then
		self.countText = countText
		self.count:SetText(countText)
	end
	if not skipGear then
		local _, mark = P.Gear(id, key, self.gearTarget)
		self:Mark(mark)
	end
end

local function RowMark(self, kind)
	if kind and not self.pin and Shy.Slot and Shy.Slot.Pin then
		self.pin = Shy.Slot.Pin(self, self.icon, "TOPLEFT")
	end
	if self.pin then self.pin:Set(kind) end
end

local function RowSay(self, sub, color)
	self.sub:SetText(sub or "")
	UI.Ink(self.sub, color or C.dim)
end

local function RowPrice(self, copper, word, color)
	self.money:SetText(copper and UI.Money(copper, true, 12, self.money) or "")
	local w = word or ""
	if self.wordText ~= w then
		self.wordText = w
		self.word:SetText(w)
	end
	UI.Ink(self.word, color or C.dim)
end

local function RowCompact(self, on)
	on = on == true
	if self.compact == on or not self.spark then return end
	self.compact = on
	self.spark:SetShown(not on)
	local right = on and -8 or -74
	self.money:ClearAllPoints()
	self.money:SetPoint("TOPRIGHT", right, -5)
	self.word:ClearAllPoints()
	self.word:SetPoint("BOTTOMRIGHT", right, 5)
end

local function RowTrend(self, prices, color)
	if not self.spark or self.compact then return end
	self.spark:Set(prices, 58, 18, color or C.hot)
end

local function RowClick(self, button)
	if self.id and IsModifiedClick then
		local link = (self.key and C_AuctionHouse and C_AuctionHouse.GetItemKeySampleLink and C_AuctionHouse.GetItemKeySampleLink(self.key))
			or select(2, C_Item.GetItemInfo(self.id))
		if link and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink and ChatEdit_InsertLink(link) then return end
		if link and IsModifiedClick("DRESSUP") and DressUpItemLink and DressUpItemLink(link) then return end
	end
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	if self._click then self._click(self, button) end
end

local EMPTY_OPTS = {}
function P.Row(parent, opts)
	opts = opts or EMPTY_OPTS
	local tall = opts.height or 34
	local hasSpark = opts.spark ~= false
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(tall)
	Wash(row)
	row.rule = Shop.Rule(row)
	row.rule:SetPoint("BOTTOMLEFT")
	row.rule:SetPoint("BOTTOMRIGHT")
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(tall - 8, tall - 8)
	row.icon:SetPoint("LEFT", 4, 0)
	row.slot = Shy.Slot.New(row, { to = row.icon, icon = row.icon, size = tall - 8, hover = false })
	row.count = Shop.Text(row, UI.NameFont(UI.TYPE.small), C.text)
	row.count:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 0, 1)
	row.name = Shop.Text(row, UI.NameFont(UI.TYPE.body), C.text)
	row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -2)
	row.sub = Shop.Text(row, UI.TextFont(UI.TYPE.small), C.dim)
	row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 1)
	if hasSpark then
		row.spark = P.Spark(row)
		row.spark:SetPoint("RIGHT", -8, 0)
	end
	row.money = Shop.Text(row, UI.NameFont(UI.TYPE.body), C.text)
	row.money:SetJustifyH("RIGHT")
	row.word = Shop.Text(row, UI.NameFont(UI.TYPE.small), C.dim)
	row.word:SetJustifyH("RIGHT")
	row.money:SetPoint("TOPRIGHT", -(hasSpark and 74 or 8), -5)
	row.word:SetPoint("BOTTOMRIGHT", -(hasSpark and 74 or 8), 5)
	row.name:SetPoint("RIGHT", row.money, "LEFT", -8, 0)
	row.name:SetWordWrap(false)
	row.sub:SetPoint("RIGHT", row.word, "LEFT", -8, 0)
	row.sub:SetWordWrap(false)

	row.countText, row.wordText, row._click = "", "", opts.click
	row.Item, row.Mark, row.Say, row.Price, row.Trend, row.Compact = RowItem, RowMark, RowSay, RowPrice, RowTrend, RowCompact
	row:SetScript("OnEnter", Enter)
	row:SetScript("OnLeave", Leave)
	row:SetScript("OnClick", RowClick)
	return row
end

-- Returns true when `frame` is `ancestor` or a descendant of it.
function P.In(frame, ancestor)
	if not (frame and ancestor) then return false end
	local up = frame
	while up do
		if up == ancestor then return true end
		up = up:GetParent()
	end
	return false
end

-- Scrolls a non-virtualized UI.ScrollArea so `item` (carrying .padY and .padH) stays in view.
function P.RevealItem(scroll, item, viewH, margin)
	if not (scroll and item and item.padY and item.padH) then return false end
	local view = viewH or scroll:GetHeight()
	if issecretvalue(view) or not view or view <= 0 then return false end
	local range = scroll:Range() or 0
	if range <= 0 and scroll.content then
		local ch = scroll.content:GetHeight()
		if ch and not issecretvalue(ch) and ch > view then range = ch - view end
	end
	if range <= 0 then return false end
	local at = scroll:At() or 0
	local y, h = item.padY, item.padH
	local pad = margin and h or 0
	local to
	if y + h > at + view - pad then
		to = y + h + pad - view
	elseif y < at + pad then
		to = y - pad
	end
	if not to then return false end
	to = math.max(0, math.min(range, to))
	if math.abs(to - at) < 0.5 then return false end
	scroll:SetVerticalScroll(to)
	scroll:Update()
	return true
end

function P.FollowItem(scroll, item, viewH)
	if not (UI.PadOn() and UI.PadAt() == item) then return end
	P.RevealItem(scroll, item, viewH, true)
end

-- Moves focus up/down along an ordered list of visible rows in a non-virtualized scroll area.
function P.ScrollEdge(scroll, items, dir, at, viewH)
	if (dir ~= "UP" and dir ~= "DOWN") or not (items and at) then return false end
	local idx
	for i = 1, #items do
		if items[i] == at then
			idx = i
			break
		end
	end
	if not idx then return false end
	local target = items[dir == "DOWN" and (idx + 1) or (idx - 1)]
	if not (target and target:IsVisible()) then return false end
	P.RevealItem(scroll, target, viewH, true)
	if AuctionHouseFrame then UI.PadAim(AuctionHouseFrame, target) end
	if UI.PadFootSoon then UI.PadFootSoon() end
	return true
end

-- A list in a scroll area that only holds the rows in view. list:Lay(n, fill(row, i)) says there are n entries and how
-- to fill each. When the area scrolls or resizes, the few visible rows are filled again for the entries under them.
--   P.List(scroll, opts)   scroll: a UI.ScrollArea. opts as for P.Row (height)
function P.List(scroll, opts)
	opts = opts or {}
	local tall = opts.height or 34
	local holder = scroll.content
	local list = { rows = {}, n = 0 }
	local Fill
	-- On a gamepad the pad moves from row to row, but only the visible rows exist. Landing on a row at the edge of the
	-- view scrolls the next one into view, and the pad stays on its entry (now one row further in).
	local function Follow(row)
		if not (UI.PadOn() and UI.PadAt() == row and AuctionHouseFrame) then return end
		local i = row.index
		if not i then return end
		local view = list.view or scroll:GetHeight()
		if issecretvalue(view) or not view or view <= 0 then return end
		local at = scroll:At() or 0
		local to
		if i < list.n and i * tall > at + view - tall then
			to = (i + 1) * tall - view
		elseif i * tall > at + view then
			to = i * tall - view
		elseif i > 1 and (i - 1) * tall < at + tall then
			to = (i - 2) * tall
		elseif (i - 1) * tall < at then
			to = (i - 1) * tall
		end
		if not to then return end
		to = math.max(0, math.min(math.max(0, list.n * tall - view), to))
		if math.abs(to - at) < 0.5 then return end
		scroll:SetVerticalScroll(to)
		scroll:Update()
		Fill()
		for _, other in ipairs(list.rows) do
			if other:IsShown() and other.index == i then
				UI.PadAim(AuctionHouseFrame, other)
				return
			end
		end
	end
	local filling, again = false, false
	Fill = function()
		if filling then
			again = true
			return
		end
		local fill = list.fill
		if not fill then return end
		filling = true
		repeat
			again = false
			local view = list.view or scroll:GetHeight()
			if issecretvalue(view) or not view or view <= 0 then view = 400 end
			local at = scroll:At() or 0
			local first = math.max(1, math.floor(at / tall) + 1)
			local count = math.ceil(view / tall) + 1
			for k = 1, math.max(count, #list.rows) do
				local i = first + k - 1
				local row = list.rows[k]
				if k <= count and i <= list.n then
					if not row then
						row = P.Row(holder, opts)
						row.follow = Follow
						row.shown = true
						list.rows[k] = row
					end
					if row.index ~= i or not row.shown then
						if row.index ~= nil then row:ClearAllPoints() end
						row:SetPoint("TOPLEFT", 0, -(i - 1) * tall)
						row:SetPoint("RIGHT")
						row.index = i
						row:Zebra(i % 2 == 0)
						if not row.shown then
							row.shown = true
							row:Show()
						end
					end
					fill(row, i)
				elseif row and row.shown then
					row.shown = false
					row:Hide()
				end
			end
			local nowView = list.view or scroll:GetHeight()
			if issecretvalue(nowView) or not nowView or nowView <= 0 then nowView = 400 end
		until not (again and (nowView ~= view or (scroll:At() or 0) ~= at))
		filling, again = false, false
	end
	list.Fill = Fill
	function list:Has(frame)
		return frame ~= nil and frame:GetParent() == holder
	end
	function list:First()
		local first
		for _, row in ipairs(self.rows) do
			if row:IsVisible() then
				if row.picked then return row end
				first = first or row
			end
		end
		return first
	end
	function list:Row(index)
		if not (index and index >= 1 and index <= self.n) then return nil end
		local view = self.view or scroll:GetHeight()
		if issecretvalue(view) or not view or view <= 0 then view = 400 end
		local at = scroll:At() or 0
		local top, bot = (index - 1) * tall, index * tall
		local to
		if bot > at + view then
			to = bot - view
		elseif top < at then
			to = top
		end
		if to then
			to = math.max(0, math.min(math.max(0, self.n * tall - view), to))
			if math.abs(to - at) >= 0.5 then
				scroll:SetVerticalScroll(to)
				scroll:Update()
				Fill()
			end
		end
		for _, row in ipairs(self.rows) do
			if row:IsVisible() and row.index == index then return row end
		end
		return self:First()
	end
	function list:PadEdge(dir, at)
		if (dir ~= "UP" and dir ~= "DOWN") or not self:Has(at) then return false end
		local i = at.index
		if not i then return false end
		local target = dir == "DOWN" and (i + 1) or (i - 1)
		if target < 1 or target > self.n then return false end
		local view = self.view or scroll:GetHeight()
		if issecretvalue(view) or not view or view <= 0 then view = 400 end
		local cur = scroll:At() or 0
		local maxScroll = math.max(0, self.n * tall - view)
		local to
		if dir == "DOWN" then
			local want = math.min(self.n, target + 1) * tall
			if want > cur + view then to = math.max(0, math.min(maxScroll, want - view)) end
		else
			local want = math.max(0, target - 2) * tall
			if want < cur then to = math.max(0, math.min(maxScroll, want)) end
		end
		if to and math.abs(to - cur) >= 0.5 then
			scroll:SetVerticalScroll(to)
			scroll:Update()
			Fill()
		end
		for _, other in ipairs(self.rows) do
			if other:IsShown() and other.index == target then
				if other == at then
					local enter = other:GetScript("OnEnter")
					if enter then enter(other) end
				end
				if AuctionHouseFrame then UI.PadAim(AuctionHouseFrame, other) end
				if UI.PadFootSoon then UI.PadFootSoon() end
				return true
			end
		end
		return false
	end
	-- Pre-creates hidden rows up to `target` (at most `step` per call) so the first tab draw creates none.
	function list:Warm(step, target)
		local goal = math.min(target or 14, #self.rows + (step or 3))
		for k = #self.rows + 1, goal do
			local row = P.Row(holder, opts)
			row.follow = Follow
			row.shown = false
			row:Hide()
			self.rows[k] = row
		end
	end
	-- view: the list area's height. The page knows it. The area's own height may not be set yet while it's laid out.
	function list:Lay(n, fill, view)
		self.n, self.fill, self.view = n, fill, view
		filling = true
		holder:SetHeight(math.max(1, n * tall))
		filling, again = false, false
		Fill()
	end
	scroll:HookScript("OnVerticalScroll", Fill)
	scroll:HookScript("OnSizeChanged", Fill)
	return list
end
