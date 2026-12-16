-- What you give your group: one icon a buff, with how many near you need it, first in the row beside the minimap
-- (what you lack follows it). A click casts it on the next one who needs it, nearest first; so does the key "Buff the next friend"
-- (the game's Key Bindings, under ShyBuffs). A right click opens what you give whom (Assign.lua). Read out of a
-- fight only: the game keeps auras to itself in one, and the buttons can't change.

local ADDON, ns = ...
local T, B, M = ns.T, ns.GroupBuffs, ns.Missing
local UI = Shy.UI

local V = {}
ns.Give = V

local NAMES = 4           -- names a hover gives before "and N more"
local TICK = 1            -- seconds between looks at who is in reach
local SETTLE = 0.2         -- seconds an aura event waits, for the rest of its burst
local FAR = 0.45          -- an icon when everyone who needs it is out of reach
-- How many near you must share a group spell's reach for it: a party, or one class for a greater blessing.
local GROUP = { party = 3, class = 2 }

BINDING_HEADER_SHYBUFFS = "ShyBuffs"
_G["BINDING_NAME_CLICK ShyBuffsGive:LeftButton"] = "Buff the next friend"

local rows = {}      -- buff index -> { count, far, unit, spell, need = { unit, spell, ... }, near = { unit, ... }, attrs }
local order = {}     -- the buffs with someone to give to, in the list's order
local fresh = false  -- whether who needs what is still as last read (a look at who's in reach then does)
local key            -- the button the key presses
local tray

local function Near(spell, unit)
	if unit == "player" then return true end
	local near = C_Spell.IsSpellInRange(spell, unit)
	if issecretvalue(near) then return true end
	return near == true
end

-- Whom a group spell reaches with the first: the party a raid member stands in, or (a greater blessing) everyone
-- of their class.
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

-- The group spell, when it's worth one: you know it, have its reagent, and enough near you share the first's
-- reach. -> its name and the lowest level among them (it must be a rank they all can take), or nil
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
	if not B.Rank(name, lowest) then return nil end   -- (One of them is too low for any rank of it.)
	return name, lowest
end

-- Who needs each of your buffs, and what to cast on them: read again only when auras, the group or your spells
-- change. (In a raid that's forty people's auras: not something to read every second.)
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
					-- (Someone too low for any rank you know of it is left out: the game would refuse it.)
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

-- Who of them is in reach: all a second's look does.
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

-- The key casts what the first icon would.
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
	-- (With nobody in reach no secure button lies on it: the right click is its own.)
	icon:SetScript("OnMouseUp", function(self, button)
		if button == "RightButton" and self.buff and self:IsMouseOver() and ns.Assign then ns.Assign.Open(self, self.buff) end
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
			-- (Out of everyone's reach it rests: dim, its bar empty.)
			K.Say(icon, icon.name, row.count > 1 and tostring(row.count) or "", false, row.attrs and 1 or FAR)
			K.Run(icon, row.attrs and 1 or 0, glow)
			icon.picture:SetAlpha(row.attrs and 1 or FAR)
			-- (What you could cast now glimmers, as on your target's row: out of reach, it rests.)
			UI.Glimmer(icon.cell, row.attrs ~= nil, glow)
			if icon.at ~= at or icon.side ~= ns.Shelf.Side() then
				icon.at, icon.side = at, ns.Shelf.Side()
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
			-- (Folded, as wide as its longest line and as tall as its lines.)
			local across, _, step, down = ns.Shelf.Fold()
			local lines = ns.Shelf.Lines(count)
			if lines > 1 then long = across * step - shape.gap end
			tray:SetSize(long, tall + (lines - 1) * down)
		end
	end
	tray.count = count
end

-- One run out from the shelf: what you give first, then what you lack, so everything in color stands together and
-- the grey ones you'd ask for come last. Across, the two are one run of slots from the shelf's end, folding as one
-- (Shelf.Seat): what you lack starts at the slot after your last. Past bars, what you lack hangs under yours.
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
		ns.Shelf.Beyond(lack, (ns.Shelf.End()), shape.out)
	end
	M.From(lack, start)
	if ns.Offer then ns.Offer.Stand() end
end

-- The slots your row takes in the run past the shelf.
function V.Slots()
	return tray and tray:IsShown() and tray.count or 0
end

-- Who is in reach changes with no word from the game: looked at again while there's anyone to give to, else
-- nothing runs.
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

-- Read anew: who needs what, then who's in reach. `reach`: only the second, nothing else having changed.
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
	-- (The look may have changed: this row and what you lack after it are placed anew.)
	ns.Shelf.Beyond(tray, (ns.Shelf.End()), ns.Shelf.Shape().out)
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

-- Where the menu of what you give whom opens from: this row, or the shelf while it is empty.
function V.Anchor()
	if tray and tray:IsShown() then return tray end
	return (ns.Shelf.End())
end

-- The row, while it shows, for what stands under it past bars (Offer.lua).
function V.Foot()
	return tray and tray:IsShown() and tray or nil
end

-- For tests: how many icons stand, and the buff and row of each.
function V.Shown() return tray and tray:IsShown() and tray.count or 0 end
function V.Icons() return tray and tray.icons or {} end
function V.Key() return key end

-- A raid buffing up fires a storm of aura events: read at most a few times a second.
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
	local box = ns.Shelf.End()
	tray = CreateFrame("Frame", nil, box)
	tray.icons = {}
	tray:SetSize(1, 1)
	ns.Shelf.Beyond(tray, box, ns.Shelf.Shape().out)
	tray:Hide()
	Key()
	-- The shelf turned to the map's other side, or its run folds another way: the row and what you lack after it are
	-- laid again.
	ns.Shelf.OnSide(function()
		ns.Shelf.Beyond(tray, box, ns.Shelf.Shape().out)
		for _, icon in pairs(tray.icons) do icon.at = nil end
		local lack = M.Tray()
		if lack then lack.after = nil end
		V.Refresh()
		V.Place()
	end)
	local events = CreateFrame("Frame")
	events:RegisterEvent("UNIT_AURA")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
	events:RegisterEvent("UNIT_CONNECTION")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	events:RegisterEvent("UNIT_LEVEL")   -- (the rank they can take)
	Shy.Entered(events)
	events:SetScript("OnEvent", function(_, event, unit)
		-- (Only a fight's end or the group's own units: nameplates and the target fire too.)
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
