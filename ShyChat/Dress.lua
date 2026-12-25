-- Some looks draw chat as one of the game's clients does (the look's "chat" dress, UI.PieceDress). The game's windows
-- then keep the client's art (Look.lua). The tabs in the row (Row.lua) are ours, so this file gives them that art and
-- the colors of the game's tab for their window.
--
--   D.Worn()                 the current look's chat dress, or nil
--   D.Room(tab)              what a tab is wide besides its name, or nil with no dress
--   D.Slot(slot, worn)       dresses a row's tab. With `worn` nil it's undressed
--   D.Fit(slot, tab)         places its words and sets its width
--   D.Ink(slot, tab)         colors it and its icon
--   D.Set(slot, open, news)  shows the picked tab's light, and the glow of a new message
--   D.Fade(list, tab)        fades a row's tabs with the game's fade of its picked window's tab
--   D.Hover(slot)            lights the tab under the mouse. nil: none

local _, ns = ...
local UI = Shy.UI
local D = {}
ns.Dress = D

local TAB = "Interface\\ChatFrame\\ChatFrameTab-"
-- Sizes from the game's ChatTabArtTemplate. WORDS and TELL: how high over the tab's foot the middle of a name stands,
-- a whisper's one lower. IN: the glow stands this far inside the tab's ends. BEAT: seconds the glow takes up or down.
local K = { END = 16, TALL = 32, GLOW = 16, IN = 8, WORDS = 11, TELL = 10, BEAT = 1,
	PARTS = { "Left", "Mid", "Right" }, LAYERS = { { "BG", "BACKGROUND" }, { "Selected", "BORDER" }, { "Highlight", "OVERLAY", 7 } } }

function D.Worn()
	return UI.Dressed and UI.Dressed("chat") or nil
end

function D.Room(tab)
	local worn = D.Worn()
	return worn and worn.tab.sides + (tab and tab.sizePadding or 0) or nil
end

-- Left, middle and right of one of the tab's pictures. All but the first add their light to what is under them.
local function Three(tab, name, layer, sub)
	local three = {}
	for i, part in ipairs(K.PARTS) do
		local t = tab:CreateTexture(nil, layer, nil, sub)
		t:SetHeight(K.TALL)
		if i == 2 then
			t:SetTexture(TAB .. name .. part, "REPEAT", "CLAMP")
			t:SetHorizTile(true)
		else
			t:SetTexture(TAB .. name .. part)
			t:SetWidth(K.END)
		end
		if name ~= "BG" then
			t:SetBlendMode("ADD")
			t:Hide()
		end
		three[i] = t
	end
	three[2]:SetPoint("BOTTOMLEFT", three[1], "BOTTOMRIGHT")
	three[2]:SetPoint("BOTTOMRIGHT", three[3], "BOTTOMLEFT")
	return three
end

local function Show(three, on)
	for i = 1, 3 do three[i]:SetShown(on) end
end

local function Make(slot)
	local tab, art = slot.tab, {}
	for i, layer in ipairs(K.LAYERS) do art[i] = Three(tab, layer[1], layer[2], layer[3]) end
	art.ground, art.lit, art.over = art[1], art[2], art[3]
	for i = 1, 3 do UI.GameTint(art.ground[i]) end
	art.glow = tab:CreateTexture(nil, "BORDER", nil, 1)
	art.glow:SetTexture(TAB .. "NewMessage")
	art.glow:SetBlendMode("ADD")
	art.glow:SetHeight(K.GLOW)
	art.glow:Hide()
	local beat = art.glow:CreateAnimationGroup()
	beat:SetLooping("REPEAT")
	for i = 1, 2 do
		local part = beat:CreateAnimation("Alpha")
		part:SetOrder(i)
		part:SetDuration(K.BEAT)
		part:SetFromAlpha(i - 1)
		part:SetToAlpha(2 - i)
	end
	art.beat = beat
	art.icon = tab:CreateTexture(nil, "ARTWORK")
	art.icon:Hide()
	-- Replaces the tab's usual measuring when the theme's font changes. That doesn't know this art's width.
	UI.KeyWords(slot.tabs, function(tabs)
		if slot.worn then D.Fit(slot, slot.fits) else tabs:Measure() end
	end)
	slot.art = art
	return art
end

-- How far above the row's bottom a tab's foot goes, so it meets the window's top. The row starts a little under it.
local function Foot()
	return UI.LINE - ns.Look.STRIP_FOOT
end

function D.Slot(slot, worn)
	local tab, art = slot.tab, slot.art
	if slot.worn == worn and not worn then return end
	-- ShyCore would show its glow and mark on an open tab.
	slot.tabs:SetBare(1, worn ~= nil and worn ~= false)
	slot.inkOf, slot.iconOf, slot.lit, slot.news = nil, nil, nil, nil
	if not worn then
		slot.worn = nil
		Show(art.ground, false)
		Show(art.lit, false)
		Show(art.over, false)
		art.icon:Hide()
		art.beat:Stop()
		art.glow:Hide()
		slot.faded = nil
		tab:SetAlpha(1)
		UI.DressWords(tab.text, nil)
		return
	end
	art = art or Make(slot)
	if slot.worn ~= worn then
		slot.worn = worn
		local out, foot = worn.tab.out, Foot()
		for i = 1, #K.LAYERS do
			art[i][1]:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", -out, foot)
			art[i][3]:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", out, foot)
		end
		art.glow:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", K.IN, foot)
		art.glow:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -K.IN, foot)
	end
	Show(art.ground, true)
	UI.DressWords(tab.text, worn.words)
end

function D.Fit(slot, tab)
	local worn, own = slot.worn, slot.tab
	if not worn then return end
	slot.fits = tab
	local words = own.text
	local wide = words:GetStringWidth()
	if issecretvalue(wide) then return end
	local width = math.max(2 * K.END, wide + D.Room(tab))
	own:SetWidth(width)
	slot.tabs:SetWidth(width)
	words:ClearAllPoints()
	if tab and tab.conversationIcon then
		words:SetPoint("LEFT", own, "BOTTOMLEFT", worn.tab.tell, Foot() + K.TELL)
	else
		words:SetPoint("CENTER", own, "BOTTOM", 0, Foot() + K.WORDS)
	end
end

-- tone: a color function from UI.GameTone. Theme.Tint then follows the theme's color by itself.
local function Tint(three, c, tone)
	for i = 1, 3 do
		if tone then Shy.Theme.Tint(three[i], tone) else three[i]:SetVertexColor(c.r, c.g, c.b) end
	end
end

function D.Ink(slot, tab)
	local art, own = slot.art, tab and tab.selectedColorTable or nil
	local icon = tab and tab.conversationIcon
	local info = icon and icon.iconDisplayInfo or nil
	-- A tab with a set color (a whisper's) keeps it. Only the default light uses the theme's.
	local tone = not own and UI.GameTone(1) or false
	if slot.inkOf == (own or false) and slot.iconOf == (info or false) and slot.tone == tone then return end
	slot.inkOf, slot.iconOf, slot.tone = own or false, info or false, tone
	local gold, lit = slot.worn.ink, own or DEFAULT_TAB_SELECTED_COLOR_TABLE
	local ink = slot.inkDress or {}
	slot.inkDress = ink
	ink[1], ink[2], ink[3] = own and own.r or gold[1], own and own.g or gold[2], own and own.b or gold[3]
	slot.tabs:SetInk(1, ink, ink)
	Tint(art.lit, lit, tone)
	Tint(art.over, lit, tone)
	art.glow:SetVertexColor(lit.r, lit.g, lit.b)
	local file = type(info) == "table" and info.icon or nil
	art.icon:SetShown(file ~= nil)
	if not file then return end
	art.icon:SetSize(info.width, info.height)
	if C_Texture.GetAtlasInfo(file) then art.icon:SetAtlas(file) else art.icon:SetTexture(file) end
	art.icon:SetPoint("RIGHT", slot.tab.text, "LEFT", info.xOffset, info.yOffset)
	if info.allowColorOverride then art.icon:SetVertexColor(lit.r, lit.g, lit.b) else art.icon:SetVertexColor(1, 1, 1) end
end

function D.Set(slot, open, news)
	local art = slot.art
	if not art then return end
	if slot.lit ~= open then
		slot.lit = open
		Show(art.lit, open)
	end
	if slot.news ~= news then
		slot.news = news
		art.glow:SetShown(news)
		if news then art.beat:Play() else art.beat:Stop() end
	end
end

-- A tab with news stays bright, as the game keeps one that flashes.
function D.Fade(list, tab)
	local high, low = CHAT_FRAME_TAB_SELECTED_MOUSEOVER_ALPHA, CHAT_FRAME_TAB_SELECTED_NOMOUSE_ALPHA
	local now = tab and tab:GetAlpha() or high
	if issecretvalue(now) then now = high end
	local share = math.max(0, math.min(1, (now - low) / (high - low)))
	local open = low + (high - low) * share
	local rest = CHAT_FRAME_TAB_NORMAL_NOMOUSE_ALPHA + (CHAT_FRAME_TAB_NORMAL_MOUSEOVER_ALPHA - CHAT_FRAME_TAB_NORMAL_NOMOUSE_ALPHA) * share
	for _, slot in ipairs(list) do
		local alpha = slot.open and open or slot.ink == 1 and CHAT_FRAME_TAB_ALERTING_NOMOUSE_ALPHA or rest
		if slot.worn and slot.faded ~= alpha then
			slot.faded = alpha
			slot.tab:SetAlpha(alpha)
		end
	end
end

local over
function D.Hover(slot)
	if slot and not slot.worn then slot = nil end
	if over == slot then return end
	if over and over.art then Show(over.art.over, false) end
	over = slot
	if slot then Show(slot.art.over, true) end
end
