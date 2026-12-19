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
local catalog, catalogIndex          -- static class-aura entries and their search index, built once
local liveVersion, liveWatcher = 0, nil

local function WatchLive()
	if liveWatcher then return end
	liveWatcher = CreateFrame("Frame")
	liveWatcher:RegisterUnitEvent("UNIT_AURA", "player", "target")
	local focusWatch = CreateFrame("Frame")
	focusWatch:RegisterUnitEvent("UNIT_AURA", "focus")
	local function Dirty() liveVersion = liveVersion + 1 end
	focusWatch:SetScript("OnEvent", Dirty)
	liveWatcher:RegisterEvent("PLAYER_TARGET_CHANGED")
	liveWatcher:RegisterEvent("PLAYER_FOCUS_CHANGED")
	liveWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
	liveWatcher:RegisterEvent("PLAYER_REGEN_DISABLED")
	liveWatcher:SetScript("OnEvent", Dirty)
end

local function Catalog(step)
	if catalog then return catalog end
	local list = {}
	local _, mine = UnitClass("player")
	local order = { mine }
	for _, class in ipairs(B.CLASSES) do
		if class ~= mine then order[#order + 1] = class end
	end
	local count = 0
	for _, class in ipairs(order) do
		local title = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
		for _, row in ipairs(ns.Upkeep and ns.Upkeep.auras[class] or {}) do
			local name = B.Name(row[1])
			if name then
				list[#list + 1] = { group = title, id = row[1], name = name, icon = C_Spell.GetSpellTexture(row[1]),
					key = title .. "\n" .. name }
				count = count + 1
				if step and count % 16 == 0 then step() end
			end
		end
	end
	catalog = list
	return catalog
end

local function CatalogIndex(step)
	if catalogIndex then return catalogIndex end
	local list = Catalog(step)
	local idx = Shy.Search.New()
	for i = 1, #list do
		local entry = list[i]
		idx:Add(entry.key, { { entry.name, 3 }, { entry.group, 1 } })
		if step and i % 16 == 0 then step() end
	end
	catalogIndex = idx
	return catalogIndex
end
if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("buffs: never-show class auras", function()
		catalog, catalogIndex = nil, nil
	end, function() return catalog and #catalog or 0 end)
end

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

-- Dynamic entries only: hidden spells plus live auras on player, target and focus.
local function SortByName(a, b) return a.name < b.name end
local function Dynamic(out)
	local hidden, named = {}, {}
	for id in pairs(T.db.never) do
		local name = B.Name(id)
		if name and not named[name] then
			named[name] = true
			hidden[#hidden + 1] = { group = "Hidden now", id = id, name = name, icon = C_Spell.GetSpellTexture(id) }
		end
	end
	table.sort(hidden, SortByName)
	for i = 1, #hidden do
		local entry = hidden[i]
		entry.key = entry.group .. "\n" .. entry.name
		out[#out + 1] = entry
	end
	for _, live in ipairs(LIVE) do
		local worn = {}
		Worn(live[1], worn, {})
		table.sort(worn, SortByName)
		for i = 1, #worn do
			local entry = worn[i]
			entry.group = live[2]
			entry.key = entry.group .. "\n" .. entry.name
			out[#out + 1] = entry
		end
	end
	return out
end

-- Everything to pick from, under headings: { group, id, name, icon, key }. A spell can sit under several.
function N.List()
	local out = Dynamic({})
	local base = Catalog()
	for i = 1, #base do out[#out + 1] = base[i] end
	return out
end

function N.Section(parent, width, step)
	WatchLive()
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, WORDS + SEARCH + GAP + ROWS * ROW)

	local words = UI.Text(f, "Click a spell to hide it from your rows. Click it again to bring it back.", 12, false, C.dim)
	words:SetPoint("TOPLEFT")
	words:SetWidth(width)
	words:SetJustifyH("LEFT")
	words:SetWordWrap(false)

	local rowsOf, headsOf = {}, {}
	local items, dynEntries, found = {}, {}, nil
	local itemPool = {}   -- reused wrapper tables for UI.List items
	local dynIndex, catIndex, list, box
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
		local src = found and (found[entry.key] == "dyn" and dynIndex or catIndex)
		row.marks:Set(entry.name, src and src:Ranges(entry.key, 1, ranges, true) or nil)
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

	local function Slot(at, head, entry, h)
		local slot = itemPool[at]
		if not slot then
			slot = {}
			itemPool[at] = slot
		end
		slot.head, slot.entry, slot.h = head, entry, h
		items[at] = slot
	end

	local function Lay()
		local at, group, hidden = 0, nil, 0
		local function Append(source)
			for i = 1, #source do
				local entry = source[i]
				if entry.group == "Hidden now" then hidden = hidden + 1 end
				if not found or found[entry.key] then
					if entry.group ~= group then
						group = entry.group
						at = at + 1
						Slot(at, group, nil, HEAD)
					end
					at = at + 1
					Slot(at, nil, entry, ROW)
				end
			end
		end
		Append(dynEntries)
		Append(Catalog())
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
			if dynIndex then
				local ids, n = dynIndex:Find(text)
				for i = 1, n do found[ids[i]] = "dyn" end
			end
			catIndex = catalogIndex or CatalogIndex()
			local ids, n = catIndex:Find(text)
			for i = 1, n do found[ids[i]] = "cat" end
		end
		Lay()
	end

	box = UI.SearchBox(f, math.min(FIND, width - 80), { placeholder = "Find an aura", onChange = function(text)
		Find(text)
		list:Go(0, true)
	end })
	box:SetPoint("TOPLEFT", 0, -WORDS)
	if step then step() end

	function f:Refresh(yield)
		catIndex = CatalogIndex(yield)
		dynEntries = Dynamic({})
		if #dynEntries > 0 then
			dynIndex = Shy.Search.New()
			for i = 1, #dynEntries do
				local entry = dynEntries[i]
				dynIndex:Add(entry.key, { { entry.name, 3 }, { entry.group, 1 } })
			end
		else
			dynIndex = nil
		end
		if yield then yield() end
		self.shownStamp, self.shownLive, self.shownFree = stamp, liveVersion, ns.Free()
		Find(box:GetText())
	end
	f.list, f.box = list, box
	-- For tests: a spell's row once drawn.
	function f:RowOf(key) return rowsOf[key] end

	sections[f] = true
	f:SetScript("OnShow", function(self)
		if self.shownStamp ~= stamp or self.shownLive ~= liveVersion or self.shownFree ~= ns.Free() then
			self:Refresh()
		end
	end)
	f:Refresh(step)
	return f
end
N.HEIGHT = WORDS + SEARCH + GAP + ROWS * ROW
