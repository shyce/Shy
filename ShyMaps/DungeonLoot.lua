-- Item rows for the journal: icon, name, item type, ShyGear's verdict, drop chance, and a star to get told when it
-- drops. Also adds "Drops from" lines to item tooltips.
--   Loot.Lay(parent, y, width, rows, x) -> y   adds rows from J.Loot or J.Rewards at y and returns the y below them.
--                                       A row's `note` goes before its item type ("Choose one")
--   Loot.Clear(parent)                  hides every row on a page
--   Loot.Pick(rows) -> rows, hidden     filters and sorts by the player's choices. hidden: how many were left out.
--                                       "For me" keeps items ShyGear has no verdict for, like recipes and bags
--   Loot.BySource(rows) -> { { key, rows, kills } }   splits into "here" (this game) and "classic"
--   Loot.Bar(parent, onChange) -> frame   the buttons for those choices, or nil without ShyGear
--   Loot.Verdict(item) -> verdict       ShyGear's, or nil when there's none or the item is still loading
--   Loot.OnLate(fn)                     fn runs when an item finishes loading, so the list can be picked again

local ADDON, ns = ...
local T = ns.T
local J = ns.Dungeons
local UI = Shy.UI
local C = UI.colors
local Slot = Shy.Slot

ns.Journal = ns.Journal or {}
local Loot = {}
ns.Journal.Loot = Loot

local L = {
	row = 32, gap = 0, icon = 24, pad = 4, words = 8,    -- words: from the icon to the name
	line = 3,                  -- from the row's top to the name, and from its bottom to the second line
	star = 11, starRoom = 22,  -- the star, and its clickable width
	chance = 44,               -- width of the drop chance bar
	bar = 2,                   -- height of that bar
	least = 56,                -- smallest width for the item type
	arrow = 9,                 -- upgrade arrow
	choices = 20,              -- height of the "For me" and sort buttons
	late = 0.2,                -- seconds to wait for more items before running OnLate
	most = 2,                  -- places listed in a tooltip
}
local VERDICT = { later = "Later", same = "About the same", worse = "Worse than yours", cant = "Can't use" }
local NOT_MINE = { same = true, worse = true, cant = true }   -- what "For me" leaves out

-- Styles any journal row: a line below it, and row:Glow(on) for the mouseover highlight.
function ns.Journal.Line(row)
	row.rule = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.rule:SetPoint("BOTTOMLEFT", 0, 0)
	row.rule:SetPoint("BOTTOMRIGHT", 0, 0)
	row.rule:SetHeight(1)
	UI.Paint(row.rule, C.border, UI.RULE.row)
	row.wash = row:CreateTexture(nil, "BACKGROUND", nil, 2)
	row.wash:SetPoint("TOPLEFT", 0, 0)
	row.wash:SetPoint("BOTTOMRIGHT", 0, 1)
	row.wash:SetColorTexture(1, 1, 1, 1)
	row.wash:Hide()
	row.bar = row:CreateTexture(nil, "BACKGROUND", nil, 3)
	row.bar:SetPoint("TOPLEFT", 0, 0)
	row.bar:SetPoint("BOTTOMLEFT", 0, 1)
	row.bar:SetWidth(2)
	UI.Paint(row.bar, Shy.Theme.Accent)
	row.bar:Hide()
	function row:Glow(on)
		on = on and true or false
		if self.glowing == on then return end
		self.glowing = on
		if on then
			local r, g, b = Shy.Theme.Accent()
			Shy.Gradient(self.wash, "HORIZONTAL", r, g, b, 0.24, r, g, b, 0)
		end
		self.wash:SetShown(on)
		self.bar:SetShown(on)
	end
	return row
end

-- Frame pools: Rest hides them all, and Take returns the next one, made if needed.
function ns.Journal.Take(pool, make, parent)
	pool.used = (pool.used or 0) + 1
	local piece = pool[pool.used]
	if not piece then
		piece = make(parent)
		pool[pool.used] = piece
	end
	piece:Show()
	return piece
end

function ns.Journal.Rest(pool)
	for i = 1, #pool do pool[i]:Hide() end
	pool.used = 0
end

-- A section heading: the name, dim text after it (aside), and a line below.
function ns.Journal.Kicker(parent)
	local k = CreateFrame("Frame", nil, parent)
	k:SetHeight(15)
	k.text = UI.Words(k, UI.NameFont(UI.TYPE.small), C.text)
	k.text:SetPoint("TOPLEFT")
	k.aside = UI.Words(k, UI.NameFont(UI.TYPE.small), C.dim)
	k.aside:SetPoint("LEFT", k.text, "RIGHT", 7, 0)
	k.rule = k:CreateTexture(nil, "ARTWORK")
	k.rule:SetPoint("TOPLEFT", 0, -14)
	k.rule:SetPoint("TOPRIGHT", 0, -14)
	k.rule:SetHeight(1)
	k.rule:SetColorTexture(1, 1, 1, 1)
	-- quiet: a heading inside a section, dim and without the line.
	function k:Say(word, aside, quiet)
		self.text:SetText(word:upper())
		self.aside:SetText(aside or "")
		UI.Ink(self.text, quiet and C.dim or C.text)
		self.rule:SetShown(not quiet)
		local e = C.border
		Shy.Gradient(self.rule, "HORIZONTAL", e[1], e[2], e[3], 1, e[1], e[2], e[3], 0)
	end
	return k
end

local pools = {}             -- parent -> its rows, reused
local shown = {}             -- item -> { [row] = true }, repainted when the item loads
local verdicts = {}          -- item -> ShyGear's verdict or false, cleared when your gear changes
-- item -> true while Loot.Verdict waits for it to load, false if the game couldn't load it (it isn't requested again).
local asked, pending = {}, 0 -- pending: how many are true
local late = {}              -- OnLate callbacks
local waiting = false

local function Gear()
	local gear = Shy.addons.Gear
	return gear and gear.Judge and gear or nil
end

function Loot.OnLate(fn)
	late[#late + 1] = fn
end

local function Late()
	if waiting then return end
	waiting = true
	C_Timer.After(L.late, function()
		waiting = false
		for _, fn in ipairs(late) do
			local ok, err = pcall(fn)
			if not ok then geterrorhandler()(err) end
		end
	end)
end

function Loot.Verdict(item)
	local gear = Gear()
	if not gear then return nil end
	local v = verdicts[item]
	if v == nil then
		local _, link = C_Item.GetItemInfo(item)
		if not link then
			if asked[item] == nil then
				asked[item], pending = true, pending + 1
				C_Item.RequestLoadItemDataByID(item)
			end
			return nil
		end
		v = gear:Judge(link) or false
		verdicts[item] = v
	end
	return v or nil
end

function Loot.Pick(rows)
	local out, left = {}, 0
	local mine = T.db.journal.forMe and Gear() ~= nil
	for _, row in ipairs(rows) do
		local v = mine and Loot.Verdict(row.item)
		if v and NOT_MINE[v.kind] then
			left = left + 1
		else
			out[#out + 1] = row
		end
	end
	if T.db.journal.sort == "upgrade" and Gear() then
		local worth = {}
		for _, row in ipairs(out) do
			local v = Loot.Verdict(row.item)
			worth[row] = not v and -1000 or v.kind == "upgrade" and 1000 + (v.score or 0)
				or v.kind == "later" and 500 + (v.score or 0) or v.kind == "same" and 0 or -500
		end
		table.sort(out, function(x, y)
			if worth[x] ~= worth[y] then return worth[x] > worth[y] end
			if (x.chance or -1) ~= (y.chance or -1) then return (x.chance or -1) > (y.chance or -1) end
			return x.item < y.item
		end)
	end
	return out, left
end

function Loot.BySource(rows)
	local here, classic = { key = "here", rows = {}, kills = 0 }, { key = "classic", rows = {}, kills = 0 }
	for _, row in ipairs(rows) do
		local into = row.source == "classic" and classic or here
		into.rows[#into.rows + 1] = row
		into.kills = math.max(into.kills, row.kills or 0)
	end
	local out = {}
	if #here.rows > 0 then out[#out + 1] = here end
	if #classic.rows > 0 then out[#out + 1] = classic end
	return out
end

local function Percent(chance)
	if not chance then return "" end
	if chance >= 99.5 then return "100%" end
	if chance < 1 then return ("%.1f%%"):format(chance) end
	return ("%d%%"):format(math.floor(chance + 0.5))
end

local function Hex(color)
	return ("|cff%02x%02x%02x"):format(math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5))
end

-- Returns "Chest  ·  Mail", and a shorter version for narrow rows. `where` is an INVTYPE_ name.
local function What(kind, subKind, where)
	local slot = where and where ~= "" and _G[where] or nil
	if slot == "" then slot = nil end
	local what = subKind and subKind ~= "" and subKind ~= OTHER and subKind or nil
	local short = slot or what or kind or ""
	if slot and what and what ~= slot then return slot .. "  \194\183  " .. what, short end
	return short, short
end

local function Paint(row)
	local data = row.data
	local item = data.item
	local name, link, quality, _, _, kind, subKind, _, where, icon = C_Item.GetItemInfo(item)
	row.link = link
	local what, short = "", ""
	if not name then
		-- Still loading. GET_ITEM_INFO_RECEIVED repaints the row.
		C_Item.RequestLoadItemDataByID(item)
		row.icon:SetTexture(C_Item.GetItemIconByID(item))
		row.name:SetText("")
		row.slot:Quality(nil)
	else
		row.icon:SetTexture(icon)
		row.name:SetText(name)
		local color = ITEM_QUALITY_COLORS[quality or 1]
		row.name:SetTextColor(color.r, color.g, color.b)
		row.slot:Quality(quality)
		what, short = What(kind, subKind, where)
	end
	if data.note then
		what = Hex(C.text) .. data.note .. "|r" .. (what ~= "" and ("  \194\183  " .. what) or "")
		short = Hex(C.text) .. data.note .. "|r"
	end
	if data.mine then what = (what ~= "" and (what .. "  \194\183  ") or "") .. Hex(C.good) .. "You've seen it drop|r" end
	row.sub:SetText(what)
	local v = name and Loot.Verdict(item)
	local cant = v and v.kind == "cant"
	local words, color, arrow = "", C.dim, false
	if v then
		local gear = Gear()
		if v.kind == "upgrade" then
			words, color, arrow = gear.Words and gear:Words(v) or "", C.good, true
			if words == "" then words = "Upgrade" end
		else
			words = VERDICT[v.kind] or ""
			if v.kind == "later" then color = C.alert end
		end
	end
	row.verdict:SetText(words)
	UI.Ink(row.verdict, color)
	row.arrow:SetShown(arrow)
	row.icon:SetDesaturated(cant and true or false)
	row:SetAlpha(cant and 0.5 or 1)
	local chance = data.chance
	row.chance:SetText(Percent(chance))
	row.track:SetShown(chance ~= nil)
	row.fill:SetShown(chance ~= nil)
	if chance then row.fill:SetWidth(math.max(1, L.chance * math.min(chance, 100) / 100)) end
	local want = J.Wanted(item)
	UI.Tint(row.star.glyph, want and C.alert or C.dim, want and 1 or 0.3)
	-- On the second line the verdict gets its full width, and the item type gets the rest.
	local room = row.room or 200
	local mark = arrow and L.arrow + 5 or 0
	local said = words ~= "" and math.min(row.verdict:GetUnboundedStringWidth() + 2, room - mark - L.least) or 0
	row.verdict:SetWidth(math.max(1, said))
	row.name:SetWidth(room)
	UI.FitWords(row.name, room)
	local left = math.max(L.least - 12, room - said - mark - (said > 0 and 12 or 0))
	row.sub:SetWidth(left)
	if not data.mine and row.sub:GetUnboundedStringWidth() > left then row.sub:SetText(short) end
	UI.FitWords(row.sub, left)
end

-- saysWhere: the journal already shows where it drops, so its tooltip leaves out "Drops from".
local function Tip(row)
	row.saysWhere = true
	UI.GameTipAt(row):SetItemByID(row.data.item)
	GameTooltip:Show()
end

local function Make(parent)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(L.row)
	ns.Journal.Line(row)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(L.icon, L.icon)
	row.icon:SetPoint("LEFT", L.pad, 0)
	row.slot = Slot.New(row, { to = row.icon, icon = row.icon, hover = false })
	row.name = UI.Text(row, "", UI.TYPE.body, false, C.head)
	row.name:SetPoint("TOPLEFT", row, "TOPLEFT", L.pad + L.icon + L.words, -L.line)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.sub = UI.Text(row, "", UI.TYPE.small, false, C.dim)
	row.sub:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", L.pad + L.icon + L.words, L.line)
	row.sub:SetJustifyH("LEFT")
	row.sub:SetWordWrap(false)
	-- The rest is anchored from the right: star, chance, verdict, arrow.
	row.star = CreateFrame("Button", nil, row)
	row.star:SetSize(L.starRoom, L.row)
	row.star:SetPoint("RIGHT", 0, 0)
	row.star.glyph = row.star:CreateTexture(nil, "ARTWORK")
	row.star.glyph:SetSize(L.star, L.star)
	row.star.glyph:SetPoint("CENTER", -2, 0)
	Shy.Hover.Glyph(row.star.glyph, "star", L.star)
	row.star:SetScript("OnClick", function()
		local item = row.data.item
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		J.Want(item, not J.Wanted(item))
	end)
	row.star:SetScript("OnEnter", function(self)
		row:Glow(true)
		UI.Tip(self, J.Wanted(row.data.item) and "Starred" or "Star this drop",
			"You'll see starred drops on the dungeon's Overview, and get told when one drops.", { side = "LEFT" })
	end)
	row.star:SetScript("OnLeave", function(self)
		row:Glow(false)
		UI.TipHide(self)
	end)
	row.track = row:CreateTexture(nil, "ARTWORK")
	row.track:SetSize(L.chance, L.bar)
	row.track:SetPoint("BOTTOMRIGHT", row.star, "BOTTOMLEFT", -2, 7)
	UI.Paint(row.track, C.border, 0.7)
	row.fill = row:CreateTexture(nil, "ARTWORK", nil, 1)
	row.fill:SetHeight(L.bar)
	row.fill:SetPoint("BOTTOMLEFT", row.track, "BOTTOMLEFT")
	UI.Paint(row.fill, Shy.Theme.Accent)
	row.chance = UI.Words(row, UI.TYPE.body, C.head, { justify = "RIGHT" })
	row.chance:SetPoint("BOTTOMRIGHT", row.track, "TOPRIGHT", 0, 3)
	row.verdict = UI.Text(row, "", UI.TYPE.small, false, C.dim)
	row.verdict:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -(L.starRoom + 2 + L.chance + 14), L.line)
	row.verdict:SetJustifyH("RIGHT")
	row.verdict:SetWordWrap(false)
	row.arrow = row:CreateTexture(nil, "ARTWORK")
	row.arrow:SetSize(L.arrow, L.arrow)
	row.arrow:SetPoint("RIGHT", row.verdict, "LEFT", -5, 0)
	Shy.Hover.Glyph(row.arrow, "up", L.arrow)
	UI.Tint(row.arrow, C.good)
	row:SetScript("OnEnter", function(self)
		self:Glow(true)
		Tip(self)
	end)
	row:SetScript("OnLeave", function(self)
		self:Glow(false)
		GameTooltip:Hide()
	end)
	-- Shift-click links it in chat and Ctrl-click tries it on, by default.
	row:SetScript("OnClick", function(self)
		if self.link and IsModifiedClick() then HandleModifiedItemClick(self.link) end
	end)
	return row
end

function Loot.Clear(parent)
	local pool = pools[parent]
	if not pool then return end
	for _, row in ipairs(pool) do
		if row.data then
			local rows = shown[row.data.item]
			if rows then rows[row] = nil end
		end
		row.data = nil
		row:Hide()
	end
	pool.used = 0
end

function Loot.Lay(parent, y, width, rows, x)
	local pool = pools[parent]
	if not pool then
		pool = { used = 0 }
		pools[parent] = pool
	end
	for _, data in ipairs(rows) do
		pool.used = pool.used + 1
		local row = pool[pool.used]
		if not row then
			row = Make(parent)
			pool[pool.used] = row
		end
		row.data = data
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", x or 0, -y)
		row:SetWidth(width)
		row.room = width - L.pad - L.icon - L.words - 14 - L.chance - 2 - L.starRoom
		shown[data.item] = shown[data.item] or {}
		shown[data.item][row] = true
		Paint(row)
		row:Show()
		y = y + L.row + L.gap
	end
	return y
end

function Loot.Bar(parent, onChange)
	if not Gear() then return nil end
	local bar = CreateFrame("Frame", nil, parent)
	local telling = false    -- true while Refresh selects buttons, so it isn't taken for a click
	bar.mine = UI.Segments(bar, { "For me", "Everything" }, function(i)
		if telling then return end
		T.db.journal.forMe = i == 1
		onChange()
	end, { height = L.choices })
	bar.mine:SetPoint("RIGHT", 0, 0)
	bar.sort = UI.Segments(bar, { "Likeliest", "Best" }, function(i)
		if telling then return end
		T.db.journal.sort = i == 2 and "upgrade" or "chance"
		onChange()
	end, { height = L.choices })
	bar.sort:SetPoint("RIGHT", bar.mine, "LEFT", -8, 0)
	function bar:Refresh()
		-- Read each time: the buttons get wider or narrower with the theme's font.
		self:SetSize(self.mine:GetWidth() + 8 + self.sort:GetWidth(), L.choices)
		telling = true
		self.mine:Select(T.db.journal.forMe and 1 or 2)
		self.sort:Select(T.db.journal.sort == "upgrade" and 2 or 1)
		telling = false
	end
	bar:Refresh()
	return bar
end

-- "Drops from" lines in item tooltips, for the "Where items drop" setting (T.db.drops).
local function ByChance(x, y)
	return (x.chance or -1) > (y.chance or -1)
end
local function Where(about, tip)
	local item = about.id
	if type(item) ~= "number" then return end
	local drops = J.Drops(item)
	if not drops then return end
	if #drops > 1 then table.sort(drops, ByChance) end
	for i = 1, math.min(L.most, #drops) do
		local drop = drops[i]
		local from = drop.boss and (drop.boss .. ", " .. drop.name) or drop.name
		local chance = Percent(drop.chance)
		tip:AddDoubleLine("Drops from " .. from, chance ~= "" and (chance .. (drop.source == "classic" and " in Classic" or "")) or "",
			C.text[1], C.text[2], C.text[3], C.dim[1], C.dim[2], C.dim[3])
	end
	local more = #drops - L.most
	if more > 0 then tip:AddLine(more == 1 and "and 1 more place" or ("and %d more places"):format(more), C.dim[1], C.dim[2], C.dim[3]) end
end
-- Tooltips keep the lines until the stamp changes. What you loot yourself can add to them.
local stamp = 0
Shy:On("SHY_MAPS_SEEN", function() stamp = stamp + 1 end)
Shy.Tips.Add({ id = "where it drops", order = 30, on = function() return T.db ~= nil and T.db.drops == true and not T.asleep end,
	stamp = function() return stamp end, build = function(about, out)
		if not (type(about.owner) == "table" and about.owner.saysWhere) then Where(about, out) end
	end,
	per = function(about) return type(about.owner) == "table" and about.owner.saysWhere and 1 or 0 end })

-- An item finished loading. If its verdict was missing, the list may have been filtered wrong, so pick it again.
local events = CreateFrame("Frame")
events:RegisterEvent("GET_ITEM_INFO_RECEIVED")
events:SetScript("OnEvent", function(_, _, item, success)
	if item and asked[item] then
		if success then asked[item] = nil else asked[item] = false end
		pending = pending - 1
		-- What was worked out from missing verdicts is wrong, even if no visible row has the item. Runs once, after the
		-- last item.
		if pending == 0 then Late() end
	end
	-- Painting the row of an item that failed would request it again, and again.
	if not (item and success) then return end
	local missing = verdicts[item] == nil and Gear() ~= nil
	verdicts[item] = nil
	local any = false
	for row in pairs(shown[item] or {}) do
		if row.data and row.data.item == item then
			Paint(row)
			any = true
		end
	end
	if any and missing then Late() end
end)
Shy:On("SHY_GEAR", function()
	wipe(verdicts)
end)
