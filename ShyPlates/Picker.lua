-- The window where you pick which debuffs nameplates always or never show.
--
--   ns.Picker.Open(list)   "always" or "never"
--
-- Your target's debuffs are listed first, except in combat, when the game hides them. Then each class's, from Data.
-- Buffs aren't here because the game can't filter an enemy's buffs by spell (see Auras.lua).
--
-- A debuff is saved by the spell ID of its first rank, called its key here.

local ADDON, ns = ...
local UI, Theme, Skin = Shy.UI, Shy.Theme, Shy.Skin
local C = UI.colors

local Picker = {}
ns.Picker = Picker

local PICK = { W = 380, H = 540, PAD = 12, TABS = 30, SAYS = 20, SEARCH = 26, GAP = 6, FOOT = 22,
	ROW = 32, HEAD = 24, ICON = 22, NAME = 12, LINE = 10, TICK = 12, RIGHT = 10, BAR = 14 }
local LISTS = { "always", "never" }
local TITLES = { always = "Always show", never = "Never show" }
local SAYS = {
	always = "Shown on every enemy, whoever cast them.",
	never = "Never shown, yours included.",
}
-- What a debuff does, by the kind it has in Data.
local KINDS = {
	dot = "Damage over time", stun = "Stun", fear = "Fear", daze = "Disorient", root = "Root", silence = "Silence",
	slow = "Slow", armor = "Lowers armor or resistance", hurt = "It takes more damage", heal = "Cuts healing",
	weak = "Weakens its attacks", debuff = "Debuff",
}

local box, tabs, says, search, list, count, none
local which = "always"
local typed = ""
-- Filled by Learn: entries[key], a list of { title, keys } per class, and the search index.
local entries, groups, index
local ranges = {}

local function Top() return UI.HEAD.window.line + UI.LINE + 6 end

-- Reads the debuffs from Data the first time they're needed. Each has the kind first, then all its ranks.
local function Learn()
	if entries then return end
	entries, groups, index = {}, {}, Shy.Search.New()
	local mine = UnitClassBase("player")
	local order = {}
	for class in pairs(ns.debuffs) do order[#order + 1] = class end
	local function Title(class) return LOCALIZED_CLASS_NAMES_MALE[class] or class end
	table.sort(order, function(a, b)
		if (a == mine) ~= (b == mine) then return a == mine end   -- your class first
		return Title(a) < Title(b)
	end)
	for _, class in ipairs(order) do
		local group = { title = Title(class), keys = {} }
		for _, row in ipairs(ns.debuffs[class]) do
			local key = row[2]
			local name = C_Spell.GetSpellName(key)
			if name and not issecretvalue(name) and not entries[key] then
				local entry = { key = key, name = name, line = KINDS[row[1]] or KINDS.debuff, h = PICK.ROW, x = 0 }
				entries[key] = entry
				group.keys[#group.keys + 1] = key
				index:Add(key, { { name, 8 }, { entry.line, 3 }, { group.title, 3 } })
			end
		end
		table.sort(group.keys, function(a, b) return entries[a].name < entries[b].name end)
		groups[#groups + 1] = group
	end
end

-- The entry for any rank of a debuff. One that isn't in Data, like a trinket's, gets a new entry. nil if the game has
-- no name for it.
local function Entry(spell)
	Learn()
	local all = ns.Auras.Ranks(spell)
	local key = all and all[1] or spell
	local entry = entries[key]
	if not entry then
		local name = C_Spell.GetSpellName(key)
		if not name or issecretvalue(name) then return nil end
		entry = { key = key, name = name, line = KINDS.debuff, h = PICK.ROW, x = 0, other = true }
		entries[key] = entry
		index:Add(key, { { name, 8 }, { entry.line, 3 } })
	end
	return entry
end

-- Keys of the debuffs on your target. Empty while the game hides them.
local function OnTarget()
	local out = {}
	if InCombatLockdown() or C_Secrets.ShouldAurasBeSecret() or not UnitExists("target") then return out end
	local seen = {}
	for i = 1, 40 do
		local aura = C_UnitAuras.GetAuraDataByIndex("target", i, "HARMFUL")
		if not aura then break end
		local spell = aura.spellId
		if not issecretvalue(spell) and spell then
			local entry = Entry(spell)
			if entry and not seen[entry.key] then
				seen[entry.key] = true
				out[#out + 1] = entry.key
			end
		end
	end
	return out
end

local function Count(name)
	local n = 0
	for _, on in pairs(ns.T.db[name]) do
		if on then n = n + 1 end
	end
	return n
end

local function Paint(row)
	local entry = row.entry
	local db = ns.T.db
	local here = db[which][entry.key] == true
	local other = which == "always" and "never" or "always"
	local there = db[other][entry.key] == true
	row.marks:Set(entry.name, typed ~= "" and index:Ranges(entry.key, 1, ranges, true) or nil)
	row.line:SetText(there and (entry.line .. "  ·  in " .. TITLES[other]) or entry.line)
	UI.Ink(row.name, here and C.head or C.text)
	row.tick:SetShown(here)
	row.light:Set(row.over, here)
end

local Draw

-- Adds or removes a debuff in the open list. A debuff can only be in one of the two. In combat, plates update after it.
local function Toggle(entry)
	local db = ns.T.db
	local other = which == "always" and "never" or "always"
	if db[which][entry.key] then
		db[which][entry.key] = nil
	else
		db[which][entry.key] = true
		db[other][entry.key] = nil
	end
	ns.Auras.Lists()
	ns.Driver.Relay()
	Shy.Settings.Refresh()
	Draw()
end

local function Row(entry)
	local row = CreateFrame("Button", nil, list.view)
	row:SetSize(10, PICK.ROW)
	row.entry = entry
	row.light = UI.RowLight(row)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(PICK.ICON, PICK.ICON)
	row.icon:SetPoint("LEFT", UI.ROW_INSET, 0)
	row.icon:SetTexCoord(unpack(UI.ICON_TRIM))
	row.icon:SetTexture(C_Spell.GetSpellTexture(entry.key))
	row.name = UI.Text(row, "", PICK.NAME, false, C.text)
	row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 0)
	row.name:SetPoint("RIGHT", -(PICK.RIGHT + PICK.TICK + 6), 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.marks = UI.Marks(row.name)
	row.line = UI.Text(row, "", PICK.LINE, false, C.dim)
	row.line:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 0)
	row.line:SetPoint("RIGHT", -(PICK.RIGHT + PICK.TICK + 6), 0)
	row.line:SetJustifyH("LEFT")
	row.line:SetWordWrap(false)
	row.tick = row:CreateTexture(nil, "OVERLAY")
	row.tick:SetSize(PICK.TICK, PICK.TICK)
	row.tick:SetPoint("RIGHT", -PICK.RIGHT, 0)
	UI.Mipped(row.tick, Skin.GLYPH.tick)
	Theme.Tint(row.tick, C.hot)
	row:SetScript("OnEnter", function(self)
		self.over = true
		Paint(self)
	end)
	row:SetScript("OnLeave", function(self)
		self.over = false
		Paint(self)
	end)
	row:SetScript("OnClick", function(self) Toggle(self.entry) end)
	return row
end

local heads = {}
local function Head(title)
	local head = heads[title]
	if not head then
		head = CreateFrame("Frame", nil, list.view)
		head:SetSize(10, PICK.HEAD)
		head.text = UI.Text(head, title, 11, true, C.dim)
		head.text:SetPoint("BOTTOMLEFT", UI.ROW_INSET, 5)
		head.rule = head:CreateTexture(nil, "ARTWORK")
		head.rule:SetHeight(1)
		head.rule:SetPoint("BOTTOMLEFT", UI.ROW_INSET, 1)
		head.rule:SetPoint("BOTTOMRIGHT", -PICK.RIGHT, 1)
		Theme.Paint(head.rule, C.border, UI.RULE.faint)
		head.item = { h = PICK.HEAD, x = 0, head = head }
		heads[title] = head
	end
	return head.item
end

-- Returns the items for UI.List (headings included) and the number of debuffs among them.
local function Listed()
	Learn()
	-- Both of these add debuffs that aren't in Data to the search index, so they come before the search.
	local worn, others = OnTarget(), {}
	for _, name in ipairs(LISTS) do
		for key, on in pairs(ns.T.db[name]) do
			local entry = on and Entry(key)
			if entry and entry.other then others[#others + 1] = entry.key end
		end
	end
	table.sort(others, function(a, b) return entries[a].name < entries[b].name end)
	local found
	if typed ~= "" then
		found = {}
		local ids, n = index:Find(typed)
		for i = 1, n do found[ids[i]] = true end
	end
	-- UI.List writes each item's position into the item, so a debuff can only be in the list once.
	local items, rows, listed = {}, 0, {}
	local function Add(title, keys)
		local head = false
		for _, key in ipairs(keys) do
			if (not found or found[key]) and not listed[key] then
				listed[key] = true
				if not head then
					items[#items + 1] = Head(title)
					head = true
				end
				items[#items + 1] = entries[key]
				rows = rows + 1
			end
		end
	end
	Add("On your target", worn)
	for _, group in ipairs(groups) do Add(group.title, group.keys) end
	Add("Others you picked", others)
	return items, rows
end

function Draw()
	if not (box and count and box:IsVisible()) then return end   -- `count` is made last, so Build is done
	local w, h = UI.BodySize(box)
	if issecretvalue(w) or issecretvalue(h) then return end
	local wide = math.floor(w) - PICK.PAD * 2
	local tall = math.floor(h) - Top() - PICK.TABS - PICK.SAYS - PICK.SEARCH - PICK.GAP * 2 - PICK.FOOT - PICK.PAD
	list:Resize(wide, math.max(PICK.ROW, tall))
	says:SetText(SAYS[which])
	local items, rows = Listed()
	for _, item in ipairs(items) do
		local frame = item.head or item.row
		if frame then frame:SetWidth(wide - PICK.BAR) end
	end
	list.wide = wide - PICK.BAR
	list:SetItems(items)
	none:SetShown(rows == 0)
	local n = Count(which)
	count:SetText(n == 0 and "None picked" or (n .. " picked"))
end

local open = false
local function Build()
	box = UI.Window({
		id = "shyplatesdebuffs", name = "ShyPlatesDebuffs", title = "Nameplate debuffs", width = PICK.W, height = PICK.H,
		point = { "CENTER", "CENTER", 0, 40 },
		shown = function() return open end,
		onClose = function() open = false end,
		head = { size = "window", title = "Nameplate debuffs", icon = ns.T.mark },
		grip = { flow = function() Draw() end, min = { 300, 320 } },
	})
	local body = UI.Body(box)
	local page = CreateFrame("Frame", nil, body)
	page:SetPoint("TOPLEFT", PICK.PAD, -Top())
	page:SetPoint("BOTTOMRIGHT", -PICK.PAD, PICK.PAD)
	tabs = UI.Tabs(page, { TITLES.always, TITLES.never }, function(i)
		which = LISTS[i]
		Draw()
	end, PICK.W - PICK.PAD * 2)
	tabs:SetPoint("TOPLEFT")
	says = UI.Text(page, "", 11, false, C.dim)
	says:SetPoint("TOPLEFT", 2, -(PICK.TABS + 4))
	search = UI.SearchBox(page, PICK.W - PICK.PAD * 2, { placeholder = "Find a debuff", height = PICK.SEARCH,
		onChange = function(text)
			typed = text or ""
			Draw()
			list:Go(0, true)
		end })
	search:SetPoint("TOPLEFT", 0, -(PICK.TABS + PICK.SAYS + PICK.GAP))
	search:SetPoint("RIGHT")
	list = UI.List(page, PICK.W - PICK.PAD * 2, 300, {
		draw = function(item, may)
			if item.head then return item.head, false end
			if item.row then
				Paint(item.row)
				return item.row, false
			end
			if not may then return nil end
			item.row = Row(item)
			if list.wide then item.row:SetWidth(list.wide) end
			Paint(item.row)
			return item.row, true
		end,
	})
	list.scroll:SetPoint("TOPLEFT", 0, -(PICK.TABS + PICK.SAYS + PICK.SEARCH + PICK.GAP * 2))
	none = UI.Text(page, "No debuff by that name.", 12, false, C.dim)
	none:SetPoint("TOP", list.scroll, "TOP", 0, -24)
	none:Hide()
	count = UI.Text(page, "", 11, false, C.dim)
	count:SetPoint("BOTTOMLEFT", 2, 0)
	box:HookScript("OnShow", Draw)
	-- Both change the debuffs listed for your target.
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_TARGET_CHANGED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:SetScript("OnEvent", Shy.Clocked("plates: the debuff picker, your target", function() Draw() end))
end

function Picker.Open(name)
	if not box then Build() end
	which = name == "never" and "never" or "always"
	open = true
	Shy.HUD.Update(box)
	tabs:Select(which == "never" and 2 or 1)
	Draw()
end

function Picker.Shown() return box ~= nil and box:IsShown() end
-- For using the picker from code. `name` is "always" or "never", or nil for the open list.
function Picker.Listed() return Listed() end
function Picker.Toggle(key, name)
	if name then which = name == "never" and "never" or "always" end
	local entry = Entry(key)
	if entry then Toggle(entry) end
end

ns.T:Command("debuffs", "pick the debuffs your nameplates always or never show", function() Picker.Open("always") end)
