-- What you give whom: each buff you can give, class by class, on or off, or as suits them (Auto). A paladin picks
-- the blessing a class gets, and can give one person something else. Beside a class stand the blessings other
-- paladins have put on it, read from the group, so you work round them whether or not they run Shy.
-- Opened by a right click on a buff you give (beside the minimap or on a party frame), from Settings, or with
-- /shy buffs assign.

local ADDON, ns = ...
local T, B = ns.T, ns.GroupBuffs
local UI = Shy.UI

local A = {}
ns.Assign = A

local WIDTH = 230
local others = {}

local function ClassName(class)
	local names = LOCALIZED_CLASS_NAMES_MALE or {}
	return names[class] or class
end

local function ClassColor(class)
	local color = C_ClassColor.GetClassColor(class)
	if not color then return nil end
	local r, g, b = color:GetRGB()
	return { r, g, b }
end

-- How many of a class are with you, you too.
local function Here(class)
	local n = 0
	for _, unit in ipairs(B.Units()) do
		local _, c = UnitClass(unit)
		if not issecretvalue(c) and c == class then n = n + 1 end
	end
	return n
end

local function Texture(id) return id and C_Spell.GetSpellTexture(id) end

-- A blessing's choices for one class or one person: Auto, each blessing, none.
local function Blessings(buff, who, reopen)
	local set = B.Assigned(buff, who)
	local list = {
		{ text = "Auto", sub = "What suits each one", on = set == nil,
			click = function() B.Assign(buff, who, nil); reopen() end },
	}
	for _, kind in ipairs({ "might", "wisdom", "kings" }) do
		local b = B.BLESSINGS[kind]
		local known = B.Knows(b.spells[1])
		list[#list + 1] = { text = B.Name(b.spells[1]), icon = Texture(b.spells[1]), on = set == kind, disabled = not known,
			tip = not known and "You haven't learned it yet." or nil,
			click = function() B.Assign(buff, who, kind); reopen() end }
	end
	list[#list + 1] = { text = "None", on = set == "off", click = function() B.Assign(buff, who, "off"); reopen() end }
	return list
end

local function Says(buff, set)
	if set == nil then return "Auto" end
	if set == "off" then return buff.blessing and "None" or "Off" end
	if set == "on" then return "On" end
	return B.Name(B.BLESSINGS[set].spells[1])
end

-- What other paladins have put on a class, in a few words.
local function Theirs(class)
	B.Others(class, others)
	local parts
	for _, kind in ipairs({ "might", "wisdom", "kings" }) do
		local who = others[kind]
		if who then
			parts = parts or {}
			parts[#parts + 1] = ("%s from %s"):format(B.Name(B.BLESSINGS[kind].spells[1]), who)
		end
	end
	return parts and table.concat(parts, ", ")
end

local function ClassRow(buff, class, reopen)
	local set = B.Assigned(buff, class)
	local n = Here(class)
	local row = { text = ClassName(class), color = ClassColor(class) }
	local with = n > 0 and ("%d with you"):format(n) or nil
	if buff.blessing then
		local shown = set and B.BLESSINGS[set] and B.BLESSINGS[set].spells[1]
		row.icon = Texture(shown)
		row.value = Says(buff, set)
		local theirs = n > 0 and Theirs(class)
		row.sub = theirs or with
		row.items = Blessings(buff, class, reopen)
	else
		-- A click turns Auto round, and the next one goes back to Auto. One given by role (Thorns, to tanks) goes
		-- Auto, everyone, no one.
		local byRole = buff.only ~= nil and buff.only(nil, class) == nil
		local auto = not buff.only or buff.only(nil, class) == true
		row.on = B.Goes(buff, class) and not (set == nil and byRole)
		row.detail = set == nil and (byRole and "Tanks" or "Auto") or nil
		row.sub = with
		row.keep = true
		row.click = function()
			local next
			if set == nil then
				next = (auto and not byRole) and "off" or "on"
			elseif byRole and set == "on" then
				next = "off"
			end
			B.Assign(buff, class, next)
			reopen()
		end
	end
	return row
end

-- Classes with you first, then the rest.
local sorted = {}
local function Classes()
	wipe(sorted)
	for pass = 1, 2 do
		for _, class in ipairs(B.CLASSES) do
			if (Here(class) > 0) == (pass == 1) then sorted[#sorted + 1] = class end
		end
	end
	return sorted
end

-- The heading a buff's classes stand under.
local function Heading(buff)
	return buff.blessing and "Your blessings" or B.Name(buff.spells[1])
end

-- Titled by the one buff it was opened on, else "Your buffs" with a section for each. The choice in use is each
-- class row's value.
local function Items(owner, only, unit)
	local items = { { heading = only and Heading(only) or "Your buffs" } }
	local function reopen() A.Open(owner, only, unit, true) end
	-- One person first, when opened on their frame.
	local name = unit and unit ~= "player" and B.FullName(unit)
	if only and only.blessing and name then
		local first = UnitName(unit)
		local set = B.Assigned(only, "@" .. name)
		local _, class = UnitClass(unit)
		items[#items + 1] = { text = ("Just for %s"):format(first or name), color = not issecretvalue(class) and ClassColor(class) or nil,
			value = set and Says(only, set) or "As their class",
			items = (function()
				local list = Blessings(only, "@" .. name, reopen)
				list[1].text, list[1].sub = "As their class", nil
				return list
			end)() }
		items[#items + 1] = { divider = true }
	end
	local any = false
	for _, buff in ipairs(B.LIST) do
		if not buff.self and not buff.ask and not buff.item and B.Yours(buff) and (not only or only == buff) then
			any = true
			if not only then items[#items + 1] = { heading = Heading(buff), section = true } end
			for _, class in ipairs(Classes()) do items[#items + 1] = ClassRow(buff, class, reopen) end
		end
	end
	if not any then items[#items + 1] = { text = "You have no buffs to give yet", disabled = true } end
	return items
end

-- Opens at `owner`: every buff you give, or `buff` alone (with `unit`, that person's own choice first).
-- `again`: filled again where it stands, after a pick.
function A.Open(owner, buff, unit, again)
	owner = owner or (ns.Give and ns.Give.Anchor())
	if not owner then return end
	if not again and UI.MenuOwner() == owner then
		UI.CloseMenu()
		return
	end
	UI.Menu(owner, Items(owner, buff, unit), { width = WIDTH, refill = true, side = "below", align = "RIGHT", rows = 14,
		at = ns.Kit.MenuAt(owner) })
end

-- Whether you have anything to give: the menu's entry points show only then.
function A.Any()
	for _, buff in ipairs(B.LIST) do
		if not buff.self and not buff.ask and not buff.item and B.Yours(buff) then return true end
	end
	return false
end

T:Command("assign", "What you give whom", function()
	local tray = ns.Give and ns.Give.Anchor()
	if tray then A.Open(tray) end
end)
