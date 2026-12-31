-- The tooltip for the aura icon under the mouse, and a menu for whoever cast it.
--
-- Aura icons belong to the game. They run none of our scripts, their tooltip is forbidden (no lines, no styling,
-- no post-call), and IsMouseOver on one returns a secret. But the game places icons by rules we can follow
-- (AnchorUtil.ApplyFlowLayout, the AuraUtil comparators, the candidate filters), and out of combat every aura is
-- readable. So this file works out where each icon sits from the settings Kit gave each container (Kit's plans).
--
-- There are two tooltips. Out of combat this file shows GameTooltip, which other addons can style. In combat auras
-- are secret, so the icons show their built-in tooltip. The switch happens right before combat
-- (ADDON_RESTRICTION_STATE_CHANGED while "activating", and PLAYER_REGEN_DISABLED).
--
-- Some rows can't be read out of combat either. The game makes a container's size secret, so the position of anything
-- anchored below one is secret too (the debuffs under the buffs). Such a row keeps its built-in tooltip (K.Native).
--
-- A right-click on an aura button cancels the buff and runs none of our scripts. So while Shift is held over the
-- shelf, an invisible frame (the shield) covers it and takes the click.

local ADDON, ns = ...
local T, K = ns.T, ns.Kit
local UI = Shy.UI

local C = {}
ns.Caster = C

local LOOK = 0.1          -- seconds between checks
local REFRESH = 1         -- seconds before a shown tooltip refreshes (its time left)
local REACH = 400         -- max distance from a container's corner worth working out

local ticker
local holder              -- owns GameTooltip while this file shows it
local told                -- true once a failure was printed in chat
local last = {}           -- what the last checks found (for /shy buffs who)
local looks = 0
local shownKey, shownAt, shownTimed   -- the icon the tooltip shows, since when, and whether it expires
local shown = {}          -- that icon's unit, aura and slot
local HEARD = { player = true, target = true, focus = true, party1 = true, party2 = true, party3 = true, party4 = true }
local heard = { everyone = 0 }   -- unit -> times its auras changed; everyone: times anything else did
local snaps = {}          -- unit -> filter -> { heard, everyone, whole, list } (shared across plans for the same unit)
if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("buffs: aura hover snapshots", function() wipe(snaps) end, function()
		local n = 0
		for _, by in pairs(snaps) do
			for _ in pairs(by) do n = n + 1 end
		end
		return n
	end)
end

-- Reported once in chat (the game hides Lua errors) and kept for the report.
local function Report(where, err)
	err = tostring(err)
	last.error = where .. ": " .. err
	if told then return end
	told = true
	T:Print("buff tooltips, " .. where .. ": " .. err)
end

local sorts
local function Sorts()
	if not sorts then
		sorts = {
			[AuraContainerSortMethod.Default] = AuraUtil.DefaultAuraCompare,
			[AuraContainerSortMethod.ExpirationOnly] = AuraUtil.ExpirationOnlyAuraCompare,
			[AuraContainerSortMethod.NameOnly] = AuraUtil.NameOnlyAuraCompare,
		}
	end
	return sorts
end

-- Every aura on `unit` that the filter string matches, in the game's order, into `list` (emptied first). Nil if
-- they can't be read. One reading at a time, so its tables are kept here instead of made each time.
local reading = { unit = nil, list = nil, whole = true }
local function Slots(token, ...)
	local r = reading
	for i = 1, select("#", ...) do
		local aura = C_UnitAuras.GetAuraDataBySlot(r.unit, (select(i, ...)))
		if issecretvalue(aura) then
			r.whole = false
		elseif aura then
			if issecretvalue(aura.auraInstanceID) or issecretvalue(aura.duration) or issecretvalue(aura.spellId) then
				r.whole = false
			else
				r.list[#r.list + 1] = aura
			end
		end
	end
	return token
end
local function Auras(unit, filter, list)
	local r = reading
	r.unit, r.list, r.whole = unit, wipe(list), true
	local token
	repeat
		token = Slots(C_UnitAuras.GetAuraSlots(unit, filter, nil, token))
	until token == nil
	r.unit, r.list = nil, nil
	if not r.whole then last.hidden, last.hiddenAt = filter, GetTime() end
	return r.whole and list or nil
end

-- The game's candidate filters, as far as we use them (AuraContainerUtil.DoesAuraPassCandidateFilters).
local function Passes(aura, filters)
	if not filters then return true end
	if filters.excludeSpellIDs and filters.excludeSpellIDs[aura.spellId] then return false end
	if filters.includeSpellIDs and not filters.includeSpellIDs[aura.spellId] then return false end
	if filters.maxDuration and (aura.duration > filters.maxDuration or aura.duration == 0) then return false end
	local kind = aura.dispelName
	if filters.includeDispelTypes and not issecretvalue(kind) and not filters.includeDispelTypes[kind or ""] then return false end
	return true
end

-- A plan's rows in the game's layout order: { layout, hit, list }, where a list item is an aura or
-- { slot = inventory slot } for a weapon enchant. Nil when it can't tell. Refills `rows`, the plan's tables,
-- on every read (a row past the last one read gets an empty list).
local COATED = {}   -- inventory slot -> { slot = it }: the same table each time
local all = {}      -- what a group's filter matches, before the candidate filters
local coatedFor = math.huge   -- seconds until the first weapon enchant Rows found runs out
local function Row(rows, n, layout, hit)
	local row = rows[n]
	if not row then
		row = { list = {} }
		rows[n] = row
	end
	row.layout, row.hit = layout, hit
	wipe(row.list)
	return row
end
-- Who a unit token is now: their GUID, or false while it can't be told (none, or secret). A kept read is only good for
-- the one it was read of. A token can point at someone else with no aura event for it (a new focus, a party shuffle).
local function Who(unit)
	local guid = UnitGUID(unit)
	if guid == nil or issecretvalue(guid) then return false end
	return guid
end
-- Shared aura snapshot per (unit, filter) for watched units, stamped with heard[unit] / heard.everyone and who the unit
-- is, so multiple containers on the same unit do not re-allocate Blizzard aura tables on the same change.
local function Snapshot(unit, filter)
	if not HEARD[unit] then return Auras(unit, filter, all) end
	local by = snaps[unit]
	if not by then
		by = {}
		snaps[unit] = by
	end
	local s = by[filter]
	if not s then
		s = { list = {} }
		by[filter] = s
	end
	local who = Who(unit)
	if s.heard ~= heard[unit] or s.everyone ~= heard.everyone or not who or s.who ~= who then
		s.heard, s.everyone, s.who = heard[unit], heard.everyone, who
		s.whole = Auras(unit, filter, s.list) ~= nil
	end
	return s.whole and s.list or nil
end
local function Rows(plan, rows)
	local n = 0
	local coating = plan.coating
	coatedFor = math.huge
	if coating.layout then
		n = n + 1
		local list = Row(rows, n, coating.layout, coating.hit).list
		for _, slot in ipairs(coating.order) do
			local worn = AuraContainerItemEnchantmentToInventorySlot[slot]
			local info = coating.on[slot] and worn and C_PaperDollInfo.GetTemporaryEnchantmentInfo(worn)
			if info then
				COATED[worn] = COATED[worn] or { slot = worn }
				list[#list + 1] = COATED[worn]
				local timed, left = info.hasExpirationTime, info.remainingTimeMs
				if not issecretvalue(timed) and not issecretvalue(left) and timed and left then
					coatedFor = math.min(coatedFor, left / 1000)
				end
			end
		end
	end
	-- Groups with the same filter share one read.
	local read, src
	for _, group in ipairs(plan.groups) do
		if group.on then
			local compare = Sorts()[group.options.sortMethod]
			if group.filter ~= read then
				src = compare and Snapshot(plan.unit, group.filter) or nil
				read = src and group.filter or nil
			end
			if not (compare and read) then
				wipe(all)
				return nil
			end
			n = n + 1
			local list = Row(rows, n, group.options.layout, group.hit).list
			for _, aura in ipairs(src) do
				if Passes(aura, group.filters) then list[#list + 1] = aura end
			end
			table.sort(list, compare)
			local most = group.options.maxFrameCount
			if most then
				for i = #list, most + 1, -1 do list[i] = nil end
			end
		end
	end
	wipe(all)
	for i = n + 1, #rows do wipe(rows[i].list) end
	return rows
end

-- AnchorUtil.ApplyFlowLayout for rows that flow sideways: each item's position as distances from the first item's
-- corner, along the row (`along`) and across rows (`across`), plus its hover size. Refills `cells`, the plan's table:
-- each cell's table is reused, and `cells.n` is how many there are.
local function Cells(rows, line, cells)
	local n = 0
	local along, across = 0, 0      -- where the next one goes
	local used, tall = 0, 0         -- the line so far: its length (with the gap after its last) and its height
	local placed = false
	for _, row in ipairs(rows) do
		local layout = row.layout
		local gap, lineGap = layout.elementSpacing or 0, layout.lineSpacing or 0
		local before, groupGap = layout.groupSpacing or 0, layout.groupLineSpacing or lineGap
		if placed and #row.list > 0 then
			if layout.forceNewLine or (before > 0 and used > 0 and used + before > line) then
				along, across, used, tall = 0, across + tall + groupGap, 0, 0
			elseif before > 0 then
				along, used = along + before, used + before
			end
		end
		for _, item in ipairs(row.list) do
			local width, height = layout.elementWidth, layout.elementHeight
			local after = used > 0 and used + width or width
			if used > 0 and after > line then
				along, across, used, tall = 0, across + tall + lineGap, 0, 0
				after = width
			end
			n = n + 1
			local cell = cells[n]
			if not cell then
				cell = {}
				cells[n] = cell
			end
			cell.along, cell.across, cell.w, cell.h, cell.item = along, across, row.hit[1], row.hit[2], item
			along, used, tall = along + width + gap, after + gap, math.max(tall, height)
			placed = true
		end
	end
	for i = n + 1, #cells do cells[i].item = nil end
	cells.n = n
	return cells
end

-- A plan's corner on screen and the direction its icons run, in cursor units. Nil when it isn't on screen, false when
-- its position is secret.
local function Corner(plan)
	local at = plan.at
	local frame = at and at.frame
	if not frame or not frame:IsVisible() then return nil end
	local eff = frame:GetEffectiveScale()
	if at.right == nil then
		at.right = at.corner:find("RIGHT", 1, true) ~= nil
		at.top = at.corner:find("TOP", 1, true) ~= nil
	end
	local x = at.right and frame:GetRight() or frame:GetLeft()
	local y = at.top and frame:GetTop() or frame:GetBottom()
	if issecretvalue(eff) or issecretvalue(x) or issecretvalue(y) then return false end
	if not (eff and x and y) then return nil end
	local unit = eff * plan.scale   -- one of the container's units, on screen
	return x * eff + at.x * unit, y * eff + at.y * unit, unit, plan.flow.across == "Left" and -1 or 1, plan.flow.up == "Up" and 1 or -1
end

-- Upper-bound horizontal and vertical extent (Find's u and v) any icon of a plan could reach, counted from
-- GetAuraSlots without reading aura data tables. Consecutive groups sharing a filter reuse the same slot count.
local FILL = {}                                   -- a placeholder item, since only the count matters
local reachRows, reachCells = {}, { n = 0 }       -- one plan at a time, refilled on every call
local function Counted(token, ...) return token, select("#", ...) end
local function Reach(plan)
	local n = 0
	local coating = plan.coating
	if coating.layout then
		local slots = 0
		for i = 1, #coating.order do
			if coating.on[coating.order[i]] then slots = slots + 1 end
		end
		if slots > 0 then
			n = n + 1
			local list = Row(reachRows, n, coating.layout, coating.hit).list
			for i = 1, slots do list[i] = FILL end
		end
	end
	local lastFilter, lastCount
	for _, group in ipairs(plan.groups) do
		if group.on then
			local count
			if group.filter == lastFilter then
				count = lastCount
			else
				local token, got = nil, 0
				count = 0
				repeat
					token, got = Counted(C_UnitAuras.GetAuraSlots(plan.unit, group.filter, nil, token))
					count = count + got
				until token == nil or issecretvalue(token)
				if token ~= nil then return nil end
				lastFilter, lastCount = group.filter, count
			end
			local most = group.options.maxFrameCount
			if most and count > most then count = most end
			n = n + 1
			local list = Row(reachRows, n, group.options.layout, group.hit).list
			for i = 1, count do list[i] = FILL end
		end
	end
	for i = n + 1, #reachRows do wipe(reachRows[i].list) end
	local cells = Cells(reachRows, plan.flow.line or math.huge, reachCells)
	local farU, farV = 0, 0
	for i = 1, cells.n do
		local cell = cells[i]
		local right, bottom = cell.along + cell.w, cell.across + cell.h
		if right > farU then farU = right end
		if bottom > farV then farV = bottom end
	end
	return farU, farV
end

-- A plan's icons as last worked out, kept until something moves them: its unit's auras (`heard`), who units are,
-- a weapon enchant or a dropped box (`everyone`), new filters, counts, rows or unit (`made`, from Kit), or a shown
-- weapon enchant running out (`ends`). Only for units whose aura events we watch. Anyone else is read every check.
-- plan -> { heard, everyone, made, ends, rows, cells, readable }
local worked = setmetatable({}, { __mode = "k" })
local function PlanCells(plan, u, v)
	local now = GetTime()
	local unit = plan.unit
	local kept = worked[plan]
	local who = HEARD[unit] and Who(unit)
	if kept and who and kept.who == who and kept.heard == heard[unit] and kept.everyone == heard.everyone
		and kept.made == plan.made and now < kept.ends then
		return kept.readable and kept.cells
	end
	if u and v then
		local farU, farV = Reach(plan)
		if farU and (farU == 0 or farV == 0 or u > farU or v > farV) then return nil end
	end
	if not kept then
		kept = { rows = {}, cells = { n = 0 } }
		worked[plan] = kept
	end
	-- Stamped before reading, so a read that fails isn't retried on every check.
	kept.heard, kept.everyone, kept.made, kept.ends, kept.readable = heard[unit], heard.everyone, plan.made, math.huge, false
	kept.who = who
	local rows = Rows(plan, kept.rows)
	kept.ends = now + coatedFor
	kept.readable = rows ~= nil
	if rows then Cells(rows, plan.flow.line or math.huge, kept.cells) end
	return kept.readable and kept.cells
end

-- The icon under the mouse: { unit, id | slot, name, left, right, top, bottom (on screen), bar }, or nil. One
-- table, refilled on every find.
local found = {}
local function FindIn(plan, mx, my, cx, cy, unit, dx, dy)
	local u, v = (mx - cx) * dx / unit, (my - cy) * dy / unit
	local reach = plan.flow.line or REACH
	local cells = u >= 0 and u <= reach and v >= 0 and v <= REACH and PlanCells(plan, u, v)
	for i = 1, cells and cells.n or 0 do
		local cell = cells[i]
		if u >= cell.along and u <= cell.along + cell.w and v >= cell.across and v <= cell.across + cell.h then
			local x0, x1 = cx + dx * cell.along * unit, cx + dx * (cell.along + cell.w) * unit
			local y0, y1 = cy + dy * cell.across * unit, cy + dy * (cell.across + cell.h) * unit
			local item, hit = cell.item, found
			hit.unit, hit.id, hit.slot, hit.name, hit.spell = plan.unit, item.auraInstanceID, item.slot, item.name, item.spellId
			hit.harm = item.isHarmful
			hit.timed = item.slot ~= nil or (item.duration ~= nil and item.duration > 0)
			hit.left, hit.right, hit.bottom, hit.top = math.min(x0, x1), math.max(x0, x1), math.min(y0, y1), math.max(y0, y1)
			hit.bar, hit.down, hit.rightward = cell.w > 3 * cell.h, dy < 0, dx > 0
			return hit
		end
	end
end
-- Also sets which containers keep their built-in tooltip: the ones whose position or auras can't be read. Every shown
-- container is checked each time, because the game reads the anchor only as the mouse enters an icon.
local function Find()
	local mx, my = GetCursorPosition()
	local hit
	last.native = 0
	for c, plan in pairs(K.Plans()) do
		if plan.on and plan.unit then
			local cx, cy, unit, dx, dy = Corner(plan)
			if cx and not hit then hit = FindIn(plan, mx, my, cx, cy, unit, dx, dy) end
			if cx ~= nil then
				local kept = worked[plan]
				local native = cx == false or (kept ~= nil and kept.readable == false)
				if native then last.native = last.native + 1 end
				-- Styling that waited for combat is due now, since this tooltip can show before it.
				if K.Native(c, native) and native and ns.TipDue then ns.TipDue() end
			end
		end
	end
	return hit
end

local function Drop()
	if not shownKey then return end
	shownKey, shownTimed = nil, false
	if GameTooltip:IsOwned(holder) then GameTooltip:Hide() end
end

-- Where the icon's built-in tooltip would go: under a shelf icon on the side its row starts from, beside a bar
-- there, or over a unit frame icon to its right. `again`: same icon as before, refreshed in place.
local function Tip(hit, again)
	if not again then
		local scale = UIParent:GetEffectiveScale()
		GameTooltip:SetOwner(holder, "ANCHOR_NONE")
		GameTooltip:ClearAllPoints()
		if hit.bar and hit.rightward then
			GameTooltip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", hit.right / scale + 4, hit.top / scale)
		elseif hit.bar then
			GameTooltip:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", hit.left / scale - 4, hit.top / scale)
		elseif hit.down and hit.rightward then
			GameTooltip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", hit.right / scale, hit.bottom / scale - 2)
		elseif hit.down then
			GameTooltip:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", hit.left / scale, hit.bottom / scale - 2)
		else
			GameTooltip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", hit.right / scale, hit.top / scale + 2)
		end
	end
	if hit.slot then
		GameTooltip:SetInventoryItem("player", hit.slot)
	else
		GameTooltip:SetUnitAuraByAuraInstanceID(hit.unit, hit.id)
	end
end

-- When the mouse rests where nothing was found, nothing is checked again until something moves: the mouse, the
-- watched units' auras (UNIT_AURA), who they are, a weapon enchant, a box dropped. Each one asks for a check (Soon).
local still = { x = nil, y = nil, at = 0, dirty = true }
local STILL = 1
local Soon   -- defined below: a check as soon as one is allowed
-- Marks rows for a new read: only the unit's for an aura event, every row for anything else.
local function Stirred(_, event, unit)
	still.dirty = true
	if event == "UNIT_AURA" and type(unit) == "string" and HEARD[unit] then
		heard[unit] = (heard[unit] or 0) + 1
	else
		heard.everyone = heard.everyone + 1
	end
	if Soon and ticker and ns.Free() then Soon() end
end
C.Stir = Stirred

local function Look()
	looks = looks + 1
	last.free = ns.Free()
	if not last.free or Shy.HUD.InHand() then
		Drop()
		still.dirty = true
		return
	end
	-- Combat is over: GameTooltip replaces the icons' built-in tooltip again.
	if not K.Owning() then last.refused = K.Tips(true) end
	local mx, my = GetCursorPosition()
	local now = GetTime()
	if not shownKey and not still.dirty and mx == still.x and my == still.y and now - still.at < STILL then return end
	still.x, still.y, still.at, still.dirty = mx, my, now, false
	local hit = Find()
	last.hit = hit and (hit.slot and "a weapon's coating" or hit.name) or nil
	if hit then last.seen, last.seenAt = last.hit, GetTime() end
	if not hit then
		Drop()
		return
	end
	local same = shownKey and shown.slot == hit.slot and shown.unit == hit.unit and shown.id == hit.id
		and GameTooltip:IsOwned(holder)
	if same and (not hit.timed or GetTime() - shownAt < REFRESH) then return end
	Tip(hit, same)
	shownKey, shownAt, shownTimed = true, GetTime(), hit.timed
	shown.unit, shown.id, shown.slot = hit.unit, hit.id, hit.slot
end

-- Combat is about to make auras secret, so the icons get their built-in tooltip back.
local function Yield()
	Drop()
	if not K.Owning() then return end
	-- The theme may have changed while the built-in tooltip was off, so style it before it shows.
	if ns.TipDue then ns.TipDue() end
	last.kept = K.Tips(false)
end

local shield             -- the invisible frame that takes a Shift+right-click over the shelf
local shielded = false   -- whether it's shown

local function Kind(who)
	if who.player then return who.foe and "foe" or "friend" end
	return who.foe and "enemy" or "npc"
end

local function Person(entry)
	local person = { name = entry.who.name, guid = entry.guid, kind = Kind(entry.who) }
	local tip = Shy.addons.Tip
	if tip and tip.PersonItems then return tip:PersonItems(person) end
	return {
		{ heading = person.name },
		{ text = "Whisper", primary = true, click = function() Shy.UI.Whisper(person.name) end },
		{ text = "Thank", click = function() C_ChatInfo.PerformEmote("THANK", person.name) end },
		{ text = "Wave", click = function() C_ChatInfo.PerformEmote("WAVE", person.name) end },
	}
end

function C.Menu()
	local tweaks = Shy.addons.Tweaks
	local list = tweaks and tweaks.AuraCasters and tweaks:AuraCasters()
	local hit = ns.Free() and Find()
	-- A buff of yours under the mouse can go on your "Never show" list from here. Debuffs on you can't be filtered by
	-- spell, so the game would show them anyway.
	local spell = hit and hit.spell   -- copy it now, since the find's table is refilled on the next check
	local never = hit and hit.unit == "player" and spell and hit.name and not hit.harm and ns.Never
		and { text = "Never show it", click = function() ns.Never.Put(spell, true) end } or nil
	if not list then
		if never then
			UI.Menu(UIParent, { { heading = hit.name }, never }, { side = "cursor", keepOn = "RightButton", foot = "Left-click away to close" })
		elseif C_Secrets.ShouldAurasBeSecret() then
			T:Print("can't tell who cast what during a fight.")
		end
		return
	end
	local items
	if hit and hit.id and hit.unit == "player" then
		for _, entry in ipairs(list) do
			if entry.id == hit.id then
				-- ShyTip may own the rows Person returns, so copy them before adding to them.
				items = {}
				for _, item in ipairs(Person(entry)) do items[#items + 1] = item end
			end
		end
		if not items and not never then
			T:Print((hit.name or "that") .. " is yours, or the game won't say who cast it.")
			return
		end
		items = items or { { heading = hit.name } }
		if never then
			if #items > 1 then items[#items + 1] = { heading = hit.name, section = true } end
			items[#items + 1] = never
		end
	elseif #list == 0 then
		T:Print("nothing on you came from anyone else.")
		return
	else
		items = { { heading = "Who cast what" } }
		for _, entry in ipairs(list) do
			items[#items + 1] = { text = entry.name, detail = entry.who.name, icon = entry.icon, items = Person(entry) }
		end
	end
	UI.Menu(UIParent, items, { side = "cursor", keepOn = "RightButton", foot = "Left-click away to close" })
end

local function OnShelf()
	local unit, at = T:AuraUnderMouse()
	return unit == "player" and at ~= nil and at[2] == (ns.Shelf.End())
end

-- Whether the menu can open: out of combat for your "Never show" list, or with ShyTweaks loaded and its caster
-- names on. In combat it says why it can't.
local function Menuable()
	if ns.Never and ns.Free() then return true end
	local tweaks = Shy.addons.Tweaks
	if not (tweaks and tweaks.AuraCasters) then return false end
	return C_Secrets.ShouldAurasBeSecret() or tweaks:AuraCasters() ~= nil
end

local function Guard()
	if not shield then return end
	local up = (IsShiftKeyDown() and OnShelf() and Menuable()) and true or false
	if up ~= shielded then
		shielded = up
		shield:SetShown(up)
	end
end

local function Shield()
	local box = ns.Shelf.End()
	if not box or shield then return end
	shield = CreateFrame("Frame", nil, UIParent)
	shield:SetAllPoints(box)
	shield:SetFrameStrata("LOW")   -- the strata of the icons it covers, so that it takes no clicks from a window
	shield:SetFrameLevel(5000)     -- above the icons and their buttons
	shield:EnableMouse(true)
	shield:SetScript("OnMouseUp", function(_, button)
		if button == "RightButton" then
			local ok, err = pcall(C.Menu)
			if not ok then Report("the menu", err) end
		end
	end)
	shield:Hide()
	shield:RegisterEvent("MODIFIER_STATE_CHANGED")
	shield:SetScript("OnEvent", function(_, _, key)
		if key == "LSHIFT" or key == "RSHIFT" then Guard() end
	end)
end

-- One check: the tooltip, then the shield. A shown tooltip with a time left is refreshed every REFRESH seconds.
-- Nothing else runs while nothing moves.
local lookedAt, due, refreshing = 0, false, false
local function Step()
	Look()
	Guard()
end
local Run, Refresh
Run = Shy.Clocked("buffs: the icon under the mouse", function()
	due = false
	lookedAt = GetTime()
	local ok, err = pcall(Step)
	if not ok then Report("looking", err) end
	if shownKey and shownTimed and not refreshing then
		refreshing = true
		C_Timer.After(REFRESH, Refresh)
	end
end)
function Refresh()
	refreshing = false
	if shownKey and shownTimed then Run() end
end
-- At most one check every LOOK seconds, however fast the mouse moves. A waiting one runs when its turn comes.
function Soon()
	if due then return end
	if not ns.Free() and not shownKey and not shielded and not IsShiftKeyDown() then return end
	local wait = LOOK - (GetTime() - lookedAt)
	if wait <= 0 then return Run() end
	due = true
	C_Timer.After(wait, Run)
end

-- /shy buffs who: what the checks found, as text for the copy box.
function C.Report()
	local lines = {}
	local function Say(text) lines[#lines + 1] = text end
	local count = 0
	for _ in pairs(K.Plans()) do count = count + 1 end
	Say("Buff tooltips: " .. (ticker and "watching" or "not started") .. ", " .. looks .. " looks, " .. count .. " rows of icons known.")
	Say("The icons' built-in tooltip: " .. (K.Owning() and "put away (ours shows instead)" or "in place (a fight, or not yet taken)") .. ".")
	if (last.native or 0) > 0 then Say(last.native .. " rows can't be read and keep the built-in tooltip.") end
	if last.refused and last.refused > 0 then Say(last.refused .. " icons refused to give their tooltip up.") end
	if last.kept and last.kept > 0 then Say(last.kept .. " icons could not have their tooltip back for the last fight.") end
	if looks > 0 then
		if not last.free then
			Say("Last look: a fight, or auras secret: the icons show the default tooltip.")
		else
			Say("Last look: " .. (last.hit and ("the mouse on " .. last.hit) or "the mouse on no icon") .. ".")
		end
		if last.seen then Say(("Last icon the mouse was on: %s, %d s ago."):format(last.seen, math.floor(GetTime() - last.seenAt))) end
	end
	if last.hidden then
		Say(("Last row the game kept secret: %s, %d s ago. Its icons get no tooltip of ours."):format(
			last.hidden == "HARMFUL" and "debuffs" or "buffs", math.floor(GetTime() - last.hiddenAt)))
	end
	if last.error then Say("Last error: " .. last.error) end
	return table.concat(lines, "\n")
end

function C.Start()
	if ticker then return end
	holder = CreateFrame("Frame", nil, UIParent)
	holder:SetSize(1, 1)
	holder:SetPoint("BOTTOMLEFT")
	holder:RegisterEvent("PLAYER_REGEN_DISABLED")
	holder:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
	holder:SetScript("OnEvent", function(_, event, _, state)
		-- Any other state may mean auras are readable again, so check.
		if event == "ADDON_RESTRICTION_STATE_CHANGED" and state ~= Enum.AddOnRestrictionState.Activating then return Stirred() end
		local ok, err = pcall(Yield)
		if not ok then Report("before a fight", err) end
	end)
	Shield()
	-- These can change the icon under a resting mouse: the watched units, their auras, your weapon enchants.
	local stirs = { "player", "target", "party1", "party2", "party3", "party4", "focus" }   -- see HEARD above
	local stirred = Shy.Clocked("buffs: an icon may have moved", Stirred)
	for i = 1, #stirs, 2 do
		local f = CreateFrame("Frame")
		f:RegisterUnitEvent("UNIT_AURA", stirs[i], stirs[i + 1])
		f:SetScript("OnEvent", stirred)
	end
	local others = CreateFrame("Frame")
	others:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
	others:RegisterEvent("PLAYER_TARGET_CHANGED")
	others:RegisterEvent("PLAYER_FOCUS_CHANGED")
	others:RegisterEvent("GROUP_ROSTER_UPDATE")
	others:SetScript("OnEvent", stirred)
	-- After a drop icons may have moved, and after combat auras are readable again.
	others:RegisterEvent("PLAYER_REGEN_ENABLED")
	Shy:On("SHY_HUD_MOVED", Stirred)
	Shy.Hover.OnCursor(Soon)
	ticker = true
end
