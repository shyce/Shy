-- The scan bar along the bottom of the window: your market at the left, the scan's progress bar in the middle,
-- and the scan button at the right.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local Theme = Shy.Theme
local C = UI.colors
local Shop = Shy.Shop

local F = {}
ns.Foot = F

-- market: the left part's smallest width (wider text widens it: Fit). button: the right button's width and height.
-- gap: from the progress bar to the text and the button beside it. under: from the bar and the title down to the small
-- line below each. A page's Foot uses these too.
local L = { market = 200, button = 132, buttonHeight = 26, bar = 18, pad = 12, emblem = 26, gap = 12, under = 2 }
F.L = L
local foot, ticker, lastPadText
local Ticking

local EMBLEM = { Alliance = "communities-icon-faction-alliance", Horde = "communities-icon-faction-horde" }
local SIDE = { Alliance = "Alliance auction house", Horde = "Horde auction house", Neutral = "Neutral auction house" }

-- The band behind the scan bar or a page's Foot. Its top is `tall` above the body's foot.
function F.Band(body, tall)
	local band = UI.FootBand(CreateFrame("Frame", nil, body))
	UI.PlaceFoot(band, body:GetParent(), 0, tall)
	return band
end

function F.Shown(on)
	if not foot then return end
	foot:SetShown(on)
	if on and foot.button and UI.PadSkip then UI.PadSkip(foot.button, true) end
end

function F.PadText()
	if not (foot and foot:IsVisible()) then return nil end
	if ns.Scan.State() then return "Stop scan" end
	if ns.Scan.CAN and ns.Scan.IsOpen() and (ns.Scan.Wait() or 0) <= 0 then return "Scan" end
	return nil
end

function F.PadRun()
	if not (foot and foot:IsVisible() and foot.button) then return end
	if ns.Scan.State() or (ns.Scan.CAN and ns.Scan.IsOpen() and (ns.Scan.Wait() or 0) <= 0) then
		foot.button:Click()
		if UI.PadFootSoon then UI.PadFootSoon() end
	end
end

function F.Build(body, tall)
	foot = F.Band(body, tall)

	foot.emblem = foot:CreateTexture(nil, "ARTWORK")
	foot.emblem:SetSize(L.emblem, L.emblem)
	foot.emblem:SetPoint("LEFT", L.pad, 0)
	foot.house = Shop.Text(foot, UI.TitleFont(UI.TYPE.title), C.head)
	foot.house:SetPoint("BOTTOMLEFT", foot.emblem, "RIGHT", 8, 0)
	foot.where = Shop.Text(foot, UI.TextFont(UI.TYPE.small), C.dim)
	foot.where:SetPoint("TOPLEFT", foot.house, "BOTTOMLEFT", 0, -L.under)

	-- The bar's bottom is level with the title's, so the small lines under both are level too. Fit sets its left edge.
	foot.bar = CreateFrame("Frame", nil, foot)
	foot.bar:SetHeight(L.bar)
	foot.bar:SetPoint("BOTTOMLEFT", foot, "LEFT", L.market, 0)
	foot.bar:SetPoint("BOTTOMRIGHT", foot, "RIGHT", -(L.pad + L.button + L.gap), 0)
	foot.well = foot.bar:CreateTexture(nil, "BACKGROUND")
	foot.well:SetAllPoints()
	foot.well:SetColorTexture(0, 0, 0, 0.55)
	foot.fill = foot.bar:CreateTexture(nil, "ARTWORK")
	foot.fill:SetPoint("TOPLEFT")
	foot.fill:SetPoint("BOTTOMLEFT")
	Shy.Skin.Hatch(foot.fill, L.bar)
	foot.tip = foot.bar:CreateTexture(nil, "OVERLAY")
	foot.tip:SetSize(2, L.bar + 4)
	foot.tip:SetPoint("CENTER", foot.fill, "RIGHT", 0, 0)
	foot.tip:SetColorTexture(1, 1, 1, 0.9)
	foot.edge = CreateFrame("Frame", nil, foot.bar)
	foot.edge:SetAllPoints()
	UI.Skin(foot.edge, { 0, 0, 0, 0 }, C.border)
	foot.words = Shop.Text(foot.bar, UI.NameFont(UI.TYPE.note), C.text)
	foot.words:SetPoint("CENTER", 0, 0)
	foot.left = Shop.Text(foot, UI.TextFont(UI.TYPE.small), C.dim)
	foot.left:SetPoint("TOPLEFT", foot.bar, "BOTTOMLEFT", 0, -L.under)
	foot.right = Shop.Text(foot, UI.TextFont(UI.TYPE.small), C.dim)
	foot.right:SetPoint("TOPRIGHT", foot.bar, "BOTTOMRIGHT", 0, -L.under)
	foot.right:SetJustifyH("RIGHT")

	foot.button = UI.Button(foot, "Scan Prices", L.button, function()
		if ns.Scan.State() then ns.Scan.Stop() return end
		local ok, why = ns.Scan.Full()
		if not ok then T:Print(why) end
		F.Draw()
	end)
	foot.button:SetHeight(L.buttonHeight)
	foot.button:SetPoint("RIGHT", -L.pad, 0)
	if UI.PadSkip then UI.PadSkip(foot.button, true) end

	foot:SetScript("OnShow", function() F.Draw() end)
	foot:SetScript("OnHide", function() Ticking(nil) end)
	Shy:On("SHY_FONT", function()
		foot.market = nil   -- fitted again by the next Draw
		F.Draw()
	end)
end

-- Starts the bar clear of the text at the left. Needed when that text or the font changes, not on every redraw: measuring
-- text is slow.
local function Fit()
	local words = math.max(foot.house:GetUnboundedStringWidth(), foot.where:GetUnboundedStringWidth())
	local market = math.max(L.market, L.pad + L.emblem + 8 + math.ceil(words) + L.gap)
	if market == foot.market then return end
	foot.market = market
	foot.bar:SetPoint("BOTTOMLEFT", foot, "LEFT", market, 0)
end

local function Fill(share, color)
	local width = foot.bar:GetWidth()
	if issecretvalue(width) or not width or width <= 0 then width = 300 end
	share = math.max(0, math.min(1, share))
	foot.fill:SetWidth(math.max(1, width * share))
	foot.fill:SetShown(share > 0)
	foot.tip:SetShown(share > 0 and share < 1)
	if share <= 0 then return end
	if color == "accent" then Theme.Tint(foot.fill, Theme.Accent) else Theme.Tint(foot.fill, color or C.dim) end
end

local function Count(n)
	return BreakUpLargeNumbers(math.floor(n + 0.5))
end

-- Text is set only when it changed, since the bar redraws often while it moves. Returns true if it did.
local said = setmetatable({}, { __mode = "k" })
local function Say(fs, text)
	if said[fs] == text then return false end
	said[fs] = text
	fs:SetText(text)
	return true
end

-- Redraws 5 times a second while listings are read, once a second while the next scan counts down, otherwise never.
local tickEvery
function Ticking(every)
	if every == tickEvery then return end
	if ticker then ticker:Cancel() ticker = nil end
	tickEvery = every
	if every then ticker = C_Timer.NewTicker(every, Shy.Clocked("auction: the scan bar", function() F.Draw() end)) end
end

function F.Draw()
	if not (foot and foot:IsVisible()) then return end
	local key, at = ns.Book.Key(), ns.Book.ScannedAt()
	local region, ruleset, side = (key or ""):match("^(%a+)%-(%a+)%-(%a+)$")
	side = side or UnitFactionGroup("player") or "Neutral"
	if EMBLEM[side] then
		foot.emblem:SetAtlas(EMBLEM[side])
		foot.emblem:SetVertexColor(1, 1, 1)
	else
		Shy.Hover.Glyph(foot.emblem, "coin", 26)
		UI.Tint(foot.emblem, C.alert)
	end
	local changed = Say(foot.house, SIDE[side] or side)
	local fresh = at and (time() - at < 3 * 3600)
	local age = at and UI.Ago(at) or "no prices yet"
	changed = Say(foot.where, ("%s · %s  ·  |cff%s%s|r"):format(region or "", ruleset or "", fresh and "66ffc7" or "ffcf61", age)) or changed
	if changed or not foot.market then Fit() end

	local state, wait, last = ns.Scan.State(), ns.Scan.Wait(), ns.Scan.Last()
	local button = foot.button
	if not ns.Scan.CAN then
		Fill(0)
		Say(foot.words, "This game can't scan the whole auction house")
		Say(foot.left, ("%s items priced"):format(Count(ns.Book.Count())))
		Say(foot.right, "from your searches and other players")
		button:SetLabel("Scan Prices")
		button:SetUsable(false, "This game can't scan the whole auction house.")
		button:SetPrimary(false)
		Ticking(nil)
	elseif state then
		if state.state == "asked" then
			Fill(0.02, "accent")
			Say(foot.words, "Asking the auction house for every listing...")
			Say(foot.left, "")
			Say(foot.right, "")
		else
			Fill(state.of > 0 and state.done / state.of or 0, "accent")
			local left = state.left and (" · about %d s"):format(math.ceil(state.left)) or ""
			Say(foot.words, ("Reading listings %s of %s  |cffc8c8c8%d%%%s|r"):format(Count(state.done), Count(state.of),
				state.of > 0 and math.floor(state.done / state.of * 100) or 0, left))
			Say(foot.left, ("|cffe1eeff%s|r items so far"):format(Count(state.found)))
			Say(foot.right, ("|cffe1eeff%s|r cheaper than before"):format(Count(state.cheaper)))
		end
		button:SetLabel("Stop Scan")
		button:SetUsable(true)
		button:SetPrimary(false)
		Ticking(state.state == "reading" and 0.2 or 1)
	elseif ns.Scan.refused and time() - ns.Scan.refused < 120 then
		Fill(0)
		Say(foot.words, "The auction house didn't answer the scan  |cffc8c8c8try again|r")
		Say(foot.left, ("%s items priced"):format(Count(ns.Book.Count())))
		Say(foot.right, "")
		button:SetLabel("Scan Prices")
		button:SetUsable(ns.Scan.IsOpen(), "Open the auction house first.")
		button:SetPrimary(true)
		Ticking(nil)
	elseif wait > 0 then
		Fill(1 - wait / ns.Scan.K.EVERY, C.dim)
		Say(foot.words, ("Next scan in %d:%02d  |cffc8c8c8the server allows one per 15 min|r"):format(math.floor(wait / 60), wait % 60))
		Say(foot.left, ("%s items priced"):format(Count(ns.Book.Count())))
		Say(foot.right, at and ("Scanned %s"):format(UI.Ago(at)) or "")
		button:SetLabel(last and time() - last.at < 60 and "Prices Fresh" or "Scan Prices")
		button:SetUsable(false, ("The server allows the next scan in %d min."):format(math.ceil(wait / 60)))
		button:SetPrimary(false)
		Ticking(1)
	else
		Fill(0)
		Say(foot.words, at and ("Prices %s  |cffc8c8c8scan for fresh ones|r"):format(UI.Ago(at)) or "No prices yet  |cffc8c8c8scan to get some|r")
		Say(foot.left, ("%s items priced"):format(Count(ns.Book.Count())))
		Say(foot.right, "")
		button:SetLabel("Scan Prices")
		button:SetUsable(ns.Scan.IsOpen(), "Open the auction house first.")
		button:SetPrimary(true)
		Ticking(nil)
	end
	if last and time() - last.at < 60 and not state then
		Fill(1, C.good)
		Say(foot.words, ("%s items priced  |cffc8c8c8just now|r"):format(Count(last.count)))
		Say(foot.left, ("|cff66ffc7%s|r newly priced"):format(Count(last.new)))
		Say(foot.right, ("|cff66ffc7%s|r cheaper than before"):format(Count(last.deals)))
	end
	local padText = F.PadText()
	if padText ~= lastPadText then
		lastPadText = padText
		if UI.PadFootSoon then UI.PadFootSoon() end
	end
end
