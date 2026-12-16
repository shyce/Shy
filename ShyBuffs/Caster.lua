-- The tooltip of the icon under the mouse, and a menu for whoever cast it.
--
-- An aura icon is the game's. It runs no script of ours, its own tooltip is forbidden (no lines, no look of
-- ours, no tooltip post-call), and asked whether the mouse is over it, it answers with a secret. But the game
-- places the icons by rules that can be followed (AnchorUtil.ApplyFlowLayout, the AuraUtil comparators, the
-- candidate filters), and out of a fight every aura can be read: so where each icon stands and which aura it
-- shows is worked out here from what each container was told (Kit's plans), and the mouse is matched to one.
--
-- Out of a fight the icons' own tooltip is given no place and the game's ordinary tooltip is shown for the
-- aura under the mouse instead: the one every other addon can dress and add to (the caster's line among it).
-- A fight keeps auras from us, so just before one starts (ADDON_RESTRICTION_STATE_CHANGED while it is
-- "activating", and PLAYER_REGEN_DISABLED) the icons' own tooltip has its place back.
--
-- Shift + right-click on the shelf: a right-click on an aura button removes the buff and the button runs no
-- script of ours, so while Shift is held with the mouse on the shelf a shield of ours lies over the box and
-- takes the click: the menu is for the caster of the buff under the mouse (ShyTip's person menu), or lists
-- your buffs by caster when the mouse is on none.

local ADDON, ns = ...
local T, K = ns.T, ns.Kit
local UI = Shy.UI

local C = {}
ns.Caster = C

local LOOK = 0.1          -- seconds between looks
local REFRESH = 1         -- seconds before a shown tooltip is filled again (its time left)
local REACH = 400         -- how far from a container's corner its icons may stand: nearer is worth working out

local ticker
local holder              -- owns the tooltip while it is ours
local told                -- the first failure, said once
local last = {}           -- what the last looks found (for /shy buffs who)
local looks = 0
local shownKey, shownAt   -- the tooltip shows an icon, and since when
local shown = {}          -- which: its unit, aura and slot

-- Said once in chat (the game shows no Lua errors), and kept for the report.
local function Report(where, err)
	err = tostring(err)
	last.error = where .. ": " .. err
	if told then return end
	told = true
	T:Print("buff tooltips, " .. where .. ": " .. err)
end

-- Where the icons stand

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

-- Every aura on `unit` the filter string takes, as the game hands them out, into `list` (emptied first). Nil when one
-- can't be read. (One reading at a time: what it reads into is kept here, not made for each.)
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
	return r.whole and list or nil
end

-- The game's candidate filters, as far as ours use them (AuraContainerUtil.DoesAuraPassCandidateFilters).
local function Passes(aura, filters)
	if not filters then return true end
	if filters.excludeSpellIDs and filters.excludeSpellIDs[aura.spellId] then return false end
	if filters.includeSpellIDs and not filters.includeSpellIDs[aura.spellId] then return false end
	if filters.maxDuration and (aura.duration > filters.maxDuration or aura.duration == 0) then return false end
	local kind = aura.dispelName
	if filters.includeDispelTypes and not issecretvalue(kind) and not filters.includeDispelTypes[kind or ""] then return false end
	return true
end

-- A plan's rows in the order the game lays them out: { layout, hit, list }, a list item being an aura or
-- { slot = inventory slot } for a weapon's coating. Nil when it can't be said. Into `rows`, a plan's own: its tables
-- are filled again at every reading (a row past the last one read has an empty list).
local COATED = {}   -- inventory slot -> { slot = it }: the same item each time
local all = {}      -- what a group's filter takes, before ours
local coatedFor = math.huge   -- (Rows': seconds until the first coating it found runs out)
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
	-- (Groups of one filter share one reading: `all` holds `read`'s.)
	local read
	for _, group in ipairs(plan.groups) do
		if group.on then
			local compare = Sorts()[group.options.sortMethod]
			if group.filter ~= read then
				read = compare and Auras(plan.unit, group.filter, all) and group.filter
			end
			if not (compare and read) then
				wipe(all)
				return nil
			end
			n = n + 1
			local list = Row(rows, n, group.options.layout, group.hit).list
			for _, aura in ipairs(all) do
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

-- AnchorUtil.ApplyFlowLayout, for rows that flow sideways: each item's place as distances from the corner the
-- first one stands in, along the row (`along`) and across the rows (`across`), with the size the mouse can be on.
-- Into `cells`, a plan's own: a cell's table is filled again, and `cells.n` says how many stand.
local function Cells(rows, line, cells)
	local n = 0
	local along, across = 0, 0      -- where the next one goes
	local used, tall = 0, 0         -- the line so far: its length (with the gap after its last), its height
	local placed = false
	for _, row in ipairs(rows) do
		local layout = row.layout
		local gap, lineGap = layout.elementSpacing or 0, layout.lineSpacing or 0
		local before, groupGap = layout.groupSpacing or 0, layout.groupLineSpacing or lineGap
		if placed and #row.list > 0 then
			-- (A new line: at its start, under the line before.)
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

-- A plan's corner on screen and the way its icons run from it, in the cursor's units. Nil when it can't be read.
local function Corner(plan)
	local at = plan.at
	local frame = at and at.frame
	if not frame or not frame:IsVisible() then return nil end
	local eff = frame:GetEffectiveScale()
	local x = at.corner:find("RIGHT") and frame:GetRight() or frame:GetLeft()
	local y = at.corner:find("TOP") and frame:GetTop() or frame:GetBottom()
	if issecretvalue(eff) or issecretvalue(x) or issecretvalue(y) or not (eff and x and y) then return nil end
	local unit = eff * plan.scale   -- one of the container's own units, on screen
	return x * eff + at.x * unit, y * eff + at.y * unit, unit, plan.flow.across == "Left" and -1 or 1, plan.flow.up == "Up" and 1 or -1
end

-- How far across its rows (Find's `v`) an icon of a plan could stand at most: every aura its groups' filters take
-- counted, each group at its most, every coating there. Read from the slots the game hands out, no aura read. Nil
-- where that can't be said.
local FILL = {}                                   -- (an item that stands for one of them)
local reachRows, reachCells = {}, { n = 0 }       -- (one plan at a time: filled again at every asking)
local function Counted(token, ...) return token, select("#", ...) end
local function Reach(plan)
	local n = 0
	local coating = plan.coating
	if coating.layout then
		n = n + 1
		local list = Row(reachRows, n, coating.layout, coating.hit).list
		for i = 1, #coating.order do list[i] = FILL end
	end
	for _, group in ipairs(plan.groups) do
		if group.on then
			local count, token, got = 0, nil, 0
			repeat
				token, got = Counted(C_UnitAuras.GetAuraSlots(plan.unit, group.filter, nil, token))
				count = count + got
			until token == nil or issecretvalue(token)
			if token ~= nil then return nil end
			local most = group.options.maxFrameCount
			if most and count > most then count = most end
			n = n + 1
			local list = Row(reachRows, n, group.options.layout, group.hit).list
			for i = 1, count do list[i] = FILL end
		end
	end
	for i = n + 1, #reachRows do wipe(reachRows[i].list) end
	local cells = Cells(reachRows, plan.flow.line or math.huge, reachCells)
	local far = 0
	for i = 1, cells.n do far = math.max(far, cells[i].across + cells[i].h) end
	return far
end

-- A plan's icons as last worked out, kept while nothing that moves them was heard: its unit's auras changed
-- (`heard`, by unit), or who they are, a coating, a box let go of (`everyone`), each counted by Stirred; the plan
-- itself was told new filters, counts, rows or a unit (`made`, Kit's); or a coating it shows ran out (`ends`). Only
-- for the units whose auras are heard (C.Start): anyone else's are read at each look.
-- The mouse past where any icon could stand (Reach) reads nothing.
local HEARD = { player = true, target = true, focus = true, party1 = true, party2 = true, party3 = true, party4 = true }
local heard = { everyone = 0 }   -- unit -> times its auras changed; everyone: times anything else did
-- plan -> { heard, everyone, made, ends, rows, cells, readable }
local worked = setmetatable({}, { __mode = "k" })
local function PlanCells(plan, v)
	local now = GetTime()
	local unit = plan.unit
	local kept = worked[plan]
	if kept and kept.heard == heard[unit] and kept.everyone == heard.everyone and kept.made == plan.made
		and now < kept.ends and HEARD[unit] then
		return kept.readable and kept.cells
	end
	local far = v and Reach(plan)
	if far and v > far then return nil end
	if not kept then
		kept = { rows = {}, cells = { n = 0 } }
		worked[plan] = kept
	end
	-- (Stamped before reading: a reading that fails is not tried again at every look.)
	kept.heard, kept.everyone, kept.made, kept.ends, kept.readable = heard[unit], heard.everyone, plan.made, math.huge, false
	local rows = Rows(plan, kept.rows)
	kept.ends = now + coatedFor
	kept.readable = rows ~= nil
	if rows then Cells(rows, plan.flow.line or math.huge, kept.cells) end
	return kept.readable and kept.cells
end

-- The icon under the mouse: { unit, id | slot, name, left, right, top, bottom (on screen), bar }, or nil. One table,
-- filled again at every find.
local found = {}
local function Find()
	local mx, my = GetCursorPosition()
	for _, plan in pairs(K.Plans()) do
		if plan.on and plan.unit then
			local cx, cy, unit, dx, dy = Corner(plan)
			if cx then
				local u, v = (mx - cx) * dx / unit, (my - cy) * dy / unit
				local reach = plan.flow.line or REACH
				local cells = u >= 0 and u <= reach and v >= 0 and v <= REACH and PlanCells(plan, v)
				for i = 1, cells and cells.n or 0 do
					local cell = cells[i]
					if u >= cell.along and u <= cell.along + cell.w and v >= cell.across and v <= cell.across + cell.h then
						local x0, x1 = cx + dx * cell.along * unit, cx + dx * (cell.along + cell.w) * unit
						local y0, y1 = cy + dy * cell.across * unit, cy + dy * (cell.across + cell.h) * unit
						local item, hit = cell.item, found
						hit.unit, hit.id, hit.slot, hit.name, hit.spell = plan.unit, item.auraInstanceID, item.slot, item.name, item.spellId
						hit.harm = item.isHarmful
						hit.left, hit.right, hit.bottom, hit.top = math.min(x0, x1), math.max(x0, x1), math.min(y0, y1), math.max(y0, y1)
						hit.bar, hit.down, hit.rightward = cell.w > 3 * cell.h, dy < 0, dx > 0
						return hit
					end
				end
			end
		end
	end
end

-- The tooltip

local function Drop()
	if not shownKey then return end
	shownKey = nil
	if GameTooltip:IsOwned(holder) then GameTooltip:Hide() end
end

-- Beside the icon, where the icon's own would hang: under a shelf icon on the side its row starts from, beside a
-- bar there, over an icon on a unit frame to its right. `again`: the same icon as before, filled anew where it stands.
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

-- The mouse resting where nothing was found finds nothing again until something moves: the mouse, the auras of the
-- units watched (UNIT_AURA), who they are, a weapon's coating, a box let go of. Each asks for a look (Soon).
local still = { x = nil, y = nil, at = 0, dirty = true }
local STILL = 1
local Soon   -- (below: a look as soon as one may be had)
-- (`unit`: an aura event's; anything else stirs every row.)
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
	-- The fight is over: the tooltip is ours again.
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
	if same and GetTime() - shownAt < REFRESH then return end
	Tip(hit, same)
	shownKey, shownAt = true, GetTime()
	shown.unit, shown.id, shown.slot = hit.unit, hit.id, hit.slot
end

-- A fight is about to keep auras from us: the icons' own tooltip has its place back.
local function Yield()
	Drop()
	if not K.Owning() then return end
	-- (In the theme's colors as it shows: a theme changed while ours stood in is dressed now.)
	if ns.TipDue then ns.TipDue() end
	last.kept = K.Tips(false)
end

-- Shift + right-click on the shelf

local shield
local shielded = false   -- the shield is up (it is shown and hidden here alone)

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
		{ text = "Whisper", primary = true, click = function() ChatFrameUtil.SendTell(person.name) end },
		{ text = "Thank", click = function() C_ChatInfo.PerformEmote("THANK", person.name) end },
		{ text = "Wave", click = function() C_ChatInfo.PerformEmote("WAVE", person.name) end },
	}
end

function C.Menu()
	local tweaks = Shy.addons.Tweaks
	local list = tweaks and tweaks.AuraCasters and tweaks:AuraCasters()
	local hit = ns.Free() and Find()
	-- A buff of yours under the mouse goes on your "Never show" list from here. (A debuff on you can't be picked
	-- out by spell: the game shows it all the same.)
	local spell = hit and hit.spell   -- (the find's table is filled again at the next look)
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
	-- The buff under the mouse: its caster's menu at once.
	if hit and hit.id and hit.unit == "player" then
		for _, entry in ipairs(list) do
			if entry.id == hit.id then
				-- (Its rows are another addon's to keep: ours stand in a list of our own.)
				items = {}
				for _, item in ipairs(Person(entry)) do items[#items + 1] = item end
			end
		end
		if not items and not never then
			T:Print((hit.name or "that") .. " is yours, or no one knows who cast it.")
			return
		end
		-- (Under the caster's rows the buff's own row stands in a section named for the buff.)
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

-- The shield is up while Shift is held and the mouse is on the shelf.
local function OnShelf()
	local unit, at = T:AuraUnderMouse()
	return unit == "player" and at ~= nil and at[2] == (ns.Shelf.End())
end

-- Whether the menu can open: out of a fight for your "Never show" list, or ShyTweaks there with its casters on (in
-- a fight it says why it can't).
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
	shield:SetFrameStrata("HIGH")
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

-- A look, and the shield as Shift and the mouse have it. A tooltip of ours shown is looked at again as its time
-- left changes; nothing else runs while nothing moves.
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
	if shownKey and not refreshing then
		refreshing = true
		C_Timer.After(REFRESH, Refresh)
	end
end)
function Refresh()
	refreshing = false
	if shownKey then Run() end
end
-- At most one look every LOOK seconds, however fast the mouse moves: one waiting is run when its turn comes.
function Soon()
	if due then return end
	local wait = LOOK - (GetTime() - lookedAt)
	if wait <= 0 then return Run() end
	due = true
	C_Timer.After(wait, Run)
end

-- /shy buffs who: what the looker found, as text for the copy box.
function C.Report()
	local lines = {}
	local function Say(text) lines[#lines + 1] = text end
	local count = 0
	for _ in pairs(K.Plans()) do count = count + 1 end
	Say("Buff tooltips: " .. (ticker and "watching" or "not started") .. ", " .. looks .. " looks, " .. count .. " rows of icons known.")
	Say("The icons' own tooltip: " .. (K.Owning() and "put away (ours shows instead)" or "in place (a fight, or not yet taken)") .. ".")
	if last.refused and last.refused > 0 then Say(last.refused .. " icons refused to give their tooltip up.") end
	if last.kept and last.kept > 0 then Say(last.kept .. " icons could not have their tooltip back for the last fight.") end
	if looks > 0 then
		if not last.free then
			Say("Last look: a fight, or auras secret: the icons show their own tooltip.")
		else
			Say("Last look: " .. (last.hit and ("the mouse on " .. last.hit) or "the mouse on no icon") .. ".")
		end
		if last.seen then Say(("Last icon the mouse was on: %s, %d s ago."):format(last.seen, math.floor(GetTime() - last.seenAt))) end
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
		-- (Auras free again: the tooltip may be ours once more.)
		if event == "ADDON_RESTRICTION_STATE_CHANGED" and state ~= Enum.AddOnRestrictionState.Activating then return Stirred() end
		local ok, err = pcall(Yield)
		if not ok then Report("before a fight", err) end
	end)
	Shield()
	-- What changes what the mouse may be on while it rests: the units watched and their auras, your coatings.
	local stirs = { "player", "target", "party1", "party2", "party3", "party4", "focus" }   -- (HEARD, above)
	local stirred = Shy.Clocked("buffs: an icon may have moved", Stirred)
	for i = 1, #stirs, 2 do
		local f = CreateFrame("Frame")
		f:RegisterUnitEvent("UNIT_AURA", stirs[i], stirs[i + 1])
		f:SetScript("OnEvent", stirred)
	end
	local others = CreateFrame("Frame")
	others:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
	others:RegisterEvent("PLAYER_TARGET_CHANGED")
	others:RegisterEvent("GROUP_ROSTER_UPDATE")
	others:SetScript("OnEvent", stirred)
	-- (A box let go of, a fight's end: the icons may stand elsewhere, or the tooltip be ours again.)
	others:RegisterEvent("PLAYER_REGEN_ENABLED")
	Shy:On("SHY_HUD_MOVED", Stirred)
	-- The mouse moving is what calls for a look: at rest nothing runs.
	Shy.Hover.OnCursor(Soon)
	ticker = true
end
