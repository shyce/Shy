-- The buffs you give your group: one icon per buff, with how many near you need it, first in the row by the
-- minimap. A click, or the "Buff the next friend" key, casts it on the next person who needs it, nearest first.
-- Hidden in combat: auras are secret there, and the buttons can't change.

local ADDON, ns = ...
local T, B, M = ns.T, ns.GroupBuffs, ns.Missing
local UI = Shy.UI

local V = {}
ns.Give = V

local NAMES = 4           -- names a hover gives before "and N more"
local TICK = 1            -- seconds between range checks
local SETTLE = 0.2         -- seconds an aura event waits, so a burst counts once
local FAR = 0.45          -- icon alpha when everyone who needs it is out of range
-- Targets in range needed before the group version is worth casting: a party, or one class for a greater blessing.
local GROUP = { party = 3, class = 2 }

BINDING_HEADER_SHYBUFFS = "ShyBuffs"
_G["BINDING_NAME_CLICK ShyBuffsGive:LeftButton"] = "Buff the next friend"

local rows = {}      -- buff index -> { count, far, unit, spell, need = { unit, spell, ... }, near = { unit, ... }, attrs }
local order = {}     -- buffs with someone to give them to, in list order
local fresh = false  -- whether the needs list is current, so a range check is all that's due
local key            -- the button the keybind presses
local tray

local function Near(spell, unit)
	if unit == "player" then return true end
	local near = C_Spell.IsSpellInRange(spell, unit)
	if issecretvalue(near) then return true end
	return near == true
end

-- Who else a group cast on this unit covers: their raid subgroup, or their whole class for greater blessings.
local function Reach(buff, unit)
	if buff.blessing then
		local _, class = UnitClass(unit)
		return not issecretvalue(class) and class or unit
	end
	local index = unit:match("^raid(%d+)$")
	if not index then return 1 end
	local _, _, party = GetRaidRosterInfo(tonumber(index))
	return party or unit
end

-- Returns the group spell and the lowest target level, so we pick a rank everyone can take.
-- Nil if you don't know it, lack the reagent, or too few targets are in range.
local function Group(buff, row)
	local id = B.Grouped(buff, row.spell)
	if not id then return nil end
	local usable, power = C_Spell.IsSpellUsable(id)
	if issecretvalue(usable) or not (usable or power) then return nil end
	local first = Reach(buff, row.unit)
	local n, lowest = 0, nil
	for _, unit in ipairs(row.near) do
		if Reach(buff, unit) == first then
			n = n + 1
			local level = UnitLevel(unit)
			if issecretvalue(level) or not level or level < 1 then return nil end
			lowest = math.min(lowest or level, level)
		end
	end
	if n < (buff.blessing and GROUP.class or GROUP.party) then return nil end
	local name = B.Name(id)
	if not B.Rank(name, lowest) then return nil end   -- one of them is too low for any rank
	return name, lowest
end

-- Rebuilds who needs each buff. Runs only on aura, roster or spell changes, since scanning 40 raid members every
-- tick is too slow.
local function Needs()
	for i, buff in ipairs(B.LIST) do
		local row = rows[i]
		if not buff.self and not buff.ask and not buff.item and B.Yours(buff) then
			if not row then
				row = { near = {}, need = {} }
				rows[i] = row
			end
			local need, n = row.need, 0
			for _, unit in ipairs(B.Units()) do
				if B.Open(unit) then
					local needs, spell = B.NeedsYours(unit, buff)
					-- Skip anyone too low for every rank you know. The game would refuse the cast.
					if needs and spell and B.Rank(spell, unit) then
						need[n + 1], need[n + 2] = unit, spell
						n = n + 2
					end
				end
			end
			for k = #need, n + 1, -1 do need[k] = nil end
			row.on = n > 0
		elseif row then
			row.on = false
		end
	end
	fresh = true
end

-- Which of them are in range. The only per-second work.
local function Read()
	wipe(order)
	if not (T.db.give and ns.Free()) then return end
	if not fresh then Needs() end
	for i in ipairs(B.LIST) do
		local row = rows[i]
		if row and row.on then
			row.count, row.far, row.unit, row.spell = 0, 0, nil, nil
			wipe(row.near)
			local need, farSpell = row.need, nil
			for k = 1, #need, 2 do
				local unit, spell = need[k], need[k + 1]
				if Near(spell, unit) then
					row.count = row.count + 1
					row.near[row.count] = unit
					if not row.unit then row.unit, row.spell = unit, spell end
				else
					row.far = row.far + 1
					farSpell = farSpell or spell
				end
			end
			if row.count > 0 then
				local group, lowest = Group(B.LIST[i], row)
				row.spell = group or row.spell
				M.Attrs(row, row.spell, row.unit, lowest)
			else
				M.Attrs(row, nil)
				row.spell = farSpell
			end
			order[#order + 1] = i
		end
	end
end

-- The keybind casts what the first icon would.
local function Key()
	if InCombatLockdown() then return end
	if not key then
		key = CreateFrame("Button", "ShyBuffsGive", UIParent, "SecureActionButtonTemplate")
		key:RegisterForClicks("AnyUp", "AnyDown")
		key:Hide()
	end
	local first
	for _, i in ipairs(order) do
		if rows[i].attrs then
			first = rows[i]
			break
		end
	end
	local spell, unit = first and first.attrs.spell, first and first.unit
	if key.spell == spell and key.unit == unit then return end
	key.spell, key.unit = spell, unit
	key:SetAttribute("type", spell and "spell" or nil)
	key:SetAttribute("spell", spell)
	key:SetAttribute("unit", unit)
end

local function Tip(icon)
	local row = icon.row
	if not row then return nil end
	local names = {}
	for n, unit in ipairs(row.near) do
		if n > NAMES then break end
		local name = unit == "player" and "you" or UnitName(unit)
		if name and not issecretvalue(name) then names[#names + 1] = name end
	end
	local more = row.count - #names
	local text
	if #names > 0 then
		if more > 0 then
			text = ("%s and %d more."):format(table.concat(names, ", "), more)
		elseif #names > 1 then
			text = ("%s and %s."):format(table.concat(names, ", ", 1, #names - 1), names[#names])
		else
			text = names[1] .. "."
		end
		text = text:gsub("^%l", string.upper)
	end
	if row.far > 0 then
		local far = ("%d out of reach."):format(row.far)
		text = text and (text .. "\n" .. far) or far
	end
	return text
end

local function Icon(i)
	local icon = tray.icons[i]
	if icon then return icon end
	icon = ns.Kit.Entry(tray)
	icon:EnableMouse(true)
	Shy.Hover.Attach(icon, function(self) return self.name end, Tip)
	M.Hot(icon)
	-- With nobody in range there's no secure button on it, so we handle the right click ourselves.
	icon:SetScript("OnMouseUp", function(self, button)
		if button == "RightButton" and self.buff and UI.LetGo(self) and ns.Assign then ns.Assign.Open(self, self.buff) end
	end)
	tray.icons[i] = icon
	return icon
end

local function Fill()
	local count = #order
	local K = ns.Kit
	local shape, scale = ns.Shelf.Shape()
	tray:SetScale(scale)
	local glow = B.Glow()
	local at, tall = 0, 0
	for n = 1, math.max(count, #tray.icons) do
		local icon = n <= count and Icon(n) or tray.icons[n]
		if n <= count then
			local row = rows[order[n]]
			icon.row, icon.buff, icon.attrs = row, B.LIST[order[n]], row.attrs
			local picture = row.spell and C_Spell.GetSpellTexture(row.spell)
			if icon.shows ~= picture then
				icon.shows = picture
				icon.picture:SetTexture(picture)
			end
			icon.name = row.spell or ""
			K.Shape(icon, shape)
			K.Say(icon, icon.name, row.count > 1 and tostring(row.count) or "", false, row.attrs and 1 or FAR)
			K.Run(icon, row.attrs and 1 or 0, glow)
			icon.picture:SetAlpha(row.attrs and 1 or FAR)
			UI.Glimmer(icon.cell, row.attrs ~= nil, glow)
			local side, wrap = ns.Shelf.AskSide(), ns.Shelf.AskWrap()
			if icon.at ~= at or icon.side ~= side or icon.wrap ~= wrap then
				icon.at, icon.side, icon.wrap = at, side, wrap
				ns.Shelf.Seat(icon, tray, at)
			end
			at = at + (shape.down and icon.height or icon.width) + shape.gap
			tall = math.max(tall, shape.down and icon.width or icon.height)
			icon:Show()
		elseif icon then
			icon.row, icon.buff, icon.attrs = nil, nil, nil
			UI.Glimmer(icon.cell, false)
			icon:Hide()
		end
	end
	tray:SetShown(count > 0)
	if count > 0 then
		local long = at - shape.gap
		if shape.down then
			tray:SetSize(tall, long)
		else
			local across, _, step, down = ns.Shelf.Fold()
			local lines = ns.Shelf.Lines(count)
			if lines > 1 then long = across * step - shape.gap end
			tray:SetSize(long, tall + (lines - 1) * down)
		end
	end
	tray.count = count
	if ns.Shelf.AskChanged then ns.Shelf.AskChanged() end
end

-- Lays out the run past the shelf: the buffs you give first, then the ones you lack. Horizontally both wrap as one
-- (Shelf.Seat). In bars mode the ones you lack go under the ones you give.
function V.Place()
	local lack = M.Tray()
	if not (tray and lack) then return end
	local shape = ns.Shelf.Shape()
	local after = tray:IsShown()
	local _, _, step = ns.Shelf.Fold()
	local start = not shape.down and after and (tray.count or 0) * step or 0
	if lack.after == after and lack.start == start then return end
	lack.after = after
	if shape.down and after then
		ns.Shelf.After(lack, tray, shape.between)
	else
		ns.Shelf.AskAnchor(lack)
	end
	M.From(lack, start)
	if ns.Offer then ns.Offer.Stand() end
end

-- The slots your row takes in the run past the shelf.
function V.Slots()
	return tray and tray:IsShown() and tray.count or 0
end

-- The game sends no event when people move in or out of range, so we poll while there's anyone to buff, and
-- stop otherwise.
local watch
local Looked = Shy.Clocked("ShyBuffs: who needs your buffs", function()
	if T.db.give and (#order > 0 or IsInGroup()) and ns.Free() then V.Refresh(true) end
end)
local function Watch()
	local want = T.db.give and (#order > 0 or IsInGroup()) and true or false
	if want == (watch ~= nil) then return end
	if want then
		watch = C_Timer.NewTicker(TICK, Looked) or true
	else
		if watch ~= true then watch:Cancel() end
		watch = nil
	end
end

-- Rereads who needs what, then who's in range. With `reach`, only the range check, since nothing else changed.
function V.Refresh(reach)
	if not tray or not ns.Free() then return end
	if not reach then fresh = false end
	Read()
	Fill()
	Key()
	V.Place()
	Watch()
end

function V.Apply()
	if not tray then return end
	-- The look may have changed, so this row and the missing row after it are placed again.
	ns.Shelf.AskAnchor(tray)
	local lack = M.Tray()
	if lack then lack.after = nil end
	V.Refresh()
	if not T.db.give then
		wipe(order)
		Fill()
		Key()
		Watch()
	end
end

-- Where the buff assignment menu opens from: this row, or the missing piece while the row is empty.
function V.Anchor()
	if tray and tray:IsShown() then return tray end
	return (ns.Shelf.AskEnd())
end

-- This row while it shows, else nil. In bars mode Offer.lua places its row under it.
function V.Foot()
	return tray and tray:IsShown() and tray or nil
end

-- For tests: how many icons show, and each one's buff and row.
function V.Shown() return tray and tray:IsShown() and tray.count or 0 end
function V.Icons() return tray and tray.icons or {} end
function V.Key() return key end

-- Throttled. A raid rebuffing floods UNIT_AURA.
local pending
local function Soon()
	if pending then return end
	pending = true
	C_Timer.After(SETTLE, function()
		pending = false
		V.Refresh()
	end)
end

function V.Start()
	local box = ns.Shelf.AskEnd()
	tray = CreateFrame("Frame", nil, box)
	tray.icons = {}
	tray:SetSize(1, 1)
	ns.Shelf.AskAnchor(tray)
	tray:Hide()
	Key()
	ns.Shelf.OnSide(function()
		ns.Shelf.AskAnchor(tray)
		for _, icon in pairs(tray.icons) do icon.at = nil end
		local lack = M.Tray()
		if lack then lack.after = nil end
		V.Refresh()
		V.Place()
	end)
	local events = CreateFrame("Frame")
	events:RegisterEvent("UNIT_AURA")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
	events:RegisterEvent("UNIT_CONNECTION")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	events:RegisterEvent("UNIT_LEVEL")   -- a level-up changes the rank they can take
	Shy.Entered(events)
	events:SetScript("OnEvent", function(_, event, unit)
		-- The row hides in combat, where its icons can't cast or be reread. The keybind keeps its last cast.
		if event == "PLAYER_REGEN_DISABLED" then
			wipe(order)
			Fill()
			V.Place()
			return
		end
		-- Only combat ending or the group's units. Nameplates and the target fire these too.
		if (event == "UNIT_AURA" or event == "UNIT_LEVEL")
			and (InCombatLockdown() or not unit or not (unit == "player" or unit:find("^party%d") or unit:find("^raid%d"))) then
			return
		end
		fresh = false
		if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then B.Stale() end
		Soon()
	end)
	local function Changed()
		fresh = false
		Soon()
	end
	Shy:On("SHY_SPELLS", Changed)
	Shy:On("SHY_BUFFS_ASSIGN", Changed)
	Shy:On("SHY_BUFFS_WISH", Changed)
end
