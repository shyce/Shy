-- Your "Never show" list: spells our rows never show, by spell ID (T.db.never), every rank of a name together.
-- The rows and the shelf pass it to the game as a filter, so it holds in combat wherever the game filters by spell:
-- buffs on you and your group, debuffs on enemies.

local ADDON, ns = ...
local T, B = ns.T, ns.GroupBuffs
local UI = Shy.UI
local C = UI.colors

local N = {}
ns.Never = N

local ROW, HEAD, ROWS = 26, 20, 9    -- spell row height, heading height, rows visible
local ICON, PIP = 18, 5
local WORDS, SEARCH, GAP = 18, 28, 6
local FIND = 240
local CROP = 0.08                    -- trims the border baked into spell icons
local LIVE = { { "player", "On you now" }, { "target", "On your target now" }, { "focus", "On your focus now" } }

local stamp = 0
local set, stamped                   -- the list as last given to the rows, and the stamp it was copied at
local sections = setmetatable({}, { __mode = "k" })

-- The list as the filter takes it: nil while empty, so rows aren't told about spells for nothing. It's a copy made
-- when the list changes, so a row keeps what it was given until it's given a new one.
function N.Set()
	if not next(T.db.never) then return nil end
	if stamped ~= stamp then
		set, stamped = {}, stamp
		for id in pairs(T.db.never) do set[id] = true end
	end
	return set
end

-- A number that changes with the list.
function N.Stamp()
	return stamp
end

function N.Has(id)
	return T.db.never[id] == true
end

-- Every rank of the aura `id` belongs to, from the class spell data. Otherwise just `id`.
local ranks
local function Ranks(id)
	if not ranks then
		ranks = {}
		for _, rows in pairs(ns.Upkeep and ns.Upkeep.auras or {}) do
			for _, row in ipairs(rows) do
				for _, rank in ipairs(row) do ranks[rank] = row end
			end
		end
	end
	return ranks[id]
end

local function Changed()
	stamp = stamp + 1
	Shy:Fire("SHY_BUFFS_NEVER")
	for section in pairs(sections) do
		if section:IsVisible() then section:Refresh() end
	end
end

-- Hides a spell, every rank of it, from every row. on = false shows it again.
function N.Put(id, on)
	local list = Ranks(id)
	if list then
		for _, rank in ipairs(list) do T.db.never[rank] = on and true or nil end
	end
	T.db.never[id] = on and true or nil
	Changed()
end

function N.Clear()
	wipe(T.db.never)
	Changed()
end

-- What a unit has on it now, by spell: { id, name, icon }. Empty in combat or where auras are secret.
local WAYS = { "HELPFUL", "HARMFUL" }
local function Take(unit, out, seen, token, ...)
	for i = 1, select("#", ...) do
		local aura = C_UnitAuras.GetAuraDataBySlot(unit, (select(i, ...)))
		if aura and not issecretvalue(aura) then
			local id, name = aura.spellId, aura.name
			if not issecretvalue(id) and not issecretvalue(name) and id and name and not seen[name] then
				seen[name] = true
				out[#out + 1] = { id = id, name = name, icon = aura.icon }
			end
		end
	end
	return token
end

local function Worn(unit, out, seen)
	if not ns.Free() or not UnitExists(unit) then return end
	for _, filter in ipairs(WAYS) do
		local token
		repeat
			token = Take(unit, out, seen, C_UnitAuras.GetAuraSlots(unit, filter, nil, token))
		until token == nil
	end
end

-- Everything to pick from, under headings: { group, id, name, icon, key }. A spell can sit under several.
function N.List()
	local out = {}
	local hidden, named = {}, {}
	for id in pairs(T.db.never) do
		local name = B.Name(id)
		if name and not named[name] then
			named[name] = true
			hidden[#hidden + 1] = { group = "Hidden now", id = id, name = name, icon = C_Spell.GetSpellTexture(id) }
		end
	end
	table.sort(hidden, function(a, b) return a.name < b.name end)
	for _, entry in ipairs(hidden) do out[#out + 1] = entry end
	for _, live in ipairs(LIVE) do
		local worn = {}
		Worn(live[1], worn, {})
		table.sort(worn, function(a, b) return a.name < b.name end)
		for _, entry in ipairs(worn) do
			entry.group = live[2]
			out[#out + 1] = entry
		end
	end
	local _, mine = UnitClass("player")
	local order = { mine }
	for _, class in ipairs(B.CLASSES) do
		if class ~= mine then order[#order + 1] = class end
	end
	for _, class in ipairs(order) do
		local title = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
		for _, row in ipairs(ns.Upkeep and ns.Upkeep.auras[class] or {}) do
			local name = B.Name(row[1])
			if name then
				out[#out + 1] = { group = title, id = row[1], name = name, icon = C_Spell.GetSpellTexture(row[1]) }
			end
		end
	end
	for _, entry in ipairs(out) do entry.key = entry.group .. "\n" .. entry.name end
	return out
end

function N.Section(parent, width)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, WORDS + SEARCH + GAP + ROWS * ROW)

	local words = UI.Text(f, "Click a spell to hide it from your rows. Click it again to bring it back.", 12, false, C.dim)
	words:SetPoint("TOPLEFT")
	words:SetWidth(width)
	words:SetJustifyH("LEFT")
	words:SetWordWrap(false)

	local rowsOf, headsOf = {}, {}
	local items, entries, found = {}, {}, nil
	local index, list, box
	local ranges = {}

	local count = UI.Text(f, "", 11, false, C.dim)
	count:SetPoint("RIGHT", f, "TOPRIGHT", -2, -(WORDS + SEARCH / 2))
	local none = UI.Text(f, "No aura by that name.", 11, false, C.dim)

	local function Head(title)
		local head = headsOf[title]
		if head then return head end
		head = CreateFrame("Frame", nil, list.view)
		head:SetSize(width, HEAD)
		local text = UI.Text(head, title:upper(), 11, true, C.dim)
		text:SetPoint("BOTTOMLEFT", UI.ROW_INSET, 3)
		headsOf[title] = head
		return head
	end

	local function Fill(row, entry)
		row.entry = entry
		row.icon:SetTexture(entry.icon)
		local on = N.Has(entry.id)
		row.marks:Set(entry.name, found and index:Ranges(entry.name, 1, ranges, true) or nil)
		row.says:SetText(on and "Never shown" or "")
		row.pip:SetShown(on)
		row.icon:SetDesaturated(on)
	end

	local function Row(key)
		local row = rowsOf[key]
		if row then return row, false end
		row = CreateFrame("Button", nil, list.view)
		row:SetSize(width - 14, ROW)
		row.light = UI.RowLight(row)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(ICON, ICON)
		row.icon:SetPoint("LEFT", UI.ROW_INSET, 0)
		row.icon:SetTexCoord(CROP, 1 - CROP, CROP, 1 - CROP)
		row.name = UI.Text(row, "", 12, false, C.head)
		row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
		row.name:SetWordWrap(false)
		row.marks = UI.Marks(row.name)
		row.says = UI.Text(row, "", 11, false, C.head)
		row.says:SetPoint("RIGHT", -8, 0)
		row.pip = row:CreateTexture(nil, "ARTWORK")
		row.pip:SetSize(PIP, PIP)
		row.pip:SetPoint("RIGHT", row.says, "LEFT", -6, 0)
		row.pip:SetColorTexture(1, 1, 1)
		UI.Paint(row.pip, C.alert)
		local line = row:CreateTexture(nil, "BACKGROUND")
		line:SetHeight(1)
		line:SetPoint("BOTTOMLEFT")
		line:SetPoint("BOTTOMRIGHT")
		line:SetColorTexture(1, 1, 1)
		UI.Paint(line, C.border, UI.RULE.row)
		row:SetScript("OnEnter", function(self) self.light:Set(true, false) end)
		row:SetScript("OnLeave", function(self) self.light:Set(false, false) end)
		row:SetScript("OnClick", function(self)
			if self.entry then N.Put(self.entry.id, not N.Has(self.entry.id)) end
		end)
		rowsOf[key] = row
		return row, true
	end

	local function Draw(item, may)
		if item.head then return Head(item.head), false end
		local key = item.entry.key
		if not rowsOf[key] and not may then return nil end
		local row, made = Row(key)
		Fill(row, item.entry)
		return row, made
	end

	list = UI.List(f, width, ROWS * ROW, { draw = Draw })
	list.scroll:SetPoint("TOPLEFT", 0, -(WORDS + SEARCH + GAP))
	none:SetPoint("TOP", list.scroll, "TOP", 0, -24)

	local function Lay()
		local at, group, hidden = 0, nil, 0
		for _, entry in ipairs(entries) do
			if entry.group == "Hidden now" then hidden = hidden + 1 end
			if not found or found[entry.key] then
				if entry.group ~= group then
					group = entry.group
					at = at + 1
					items[at] = { head = group, h = HEAD }
				end
				at = at + 1
				items[at] = { entry = entry, h = ROW }
			end
		end
		for i = #items, at + 1, -1 do items[i] = nil end
		for _, row in pairs(rowsOf) do row:Hide() end
		for _, head in pairs(headsOf) do head:Hide() end
		count:SetText(hidden == 0 and "Nothing hidden" or (hidden .. " hidden"))
		none:SetShown(at == 0)
		list:SetItems(items)
	end

	local function Find(text)
		found = nil
		if text and text:find("%S") then
			found = {}
			local ids, n = index:Find(text)
			for i = 1, n do found[ids[i]] = true end
		end
		Lay()
	end

	box = UI.SearchBox(f, math.min(FIND, width - 80), { placeholder = "Find an aura", onChange = function(text)
		Find(text)
		list:Go(0, true)
	end })
	box:SetPoint("TOPLEFT", 0, -WORDS)

	function f:Refresh()
		entries = N.List()
		index = Shy.Search.New()
		for _, entry in ipairs(entries) do
			index:Add(entry.key, { { entry.name, 3 }, { entry.group, 1 } })
		end
		Find(box:GetText())
	end
	f.list, f.box = list, box
	-- For tests: a spell's row once drawn.
	function f:RowOf(key) return rowsOf[key] end

	sections[f] = true
	f:SetScript("OnShow", function(self) self:Refresh() end)
	f:Refresh()
	return f
end
N.HEIGHT = WORDS + SEARCH + GAP + ROWS * ROW
