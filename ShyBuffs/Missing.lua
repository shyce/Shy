-- What you and your party are missing that someone with you can cast, plus what your class keeps up on itself
-- (GroupBuffs.lua). Yours sit past the shelf's buffs, after what you give (Give.lua). A party member's sit on their
-- cell's top right. One you can cast is in color and a click casts it. Others are grey and ask (Ask.lua).
-- Auras are only readable out of combat. In combat your row hides, except for reminders that aren't auras (Fight), and
-- a cell's icons keep their last state. Exported as ns.Missing.

local ADDON, ns = ...
local T, B = ns.T, ns.GroupBuffs
local UI, Slot, K = Shy.UI, Shy.Slot, ns.Kit

local M = {}
ns.Missing = M

local GAP = 2
local CELL, CELL_MOST = 20, 2     -- on a party member's cell: icon size and max icons
local DIM = 0.6
local LOOK = 2                     -- seconds between checks of who can reach you
local MENU_WIDTH = 220
-- fade: seconds an icon takes to appear or go. linger: seconds a grey one stays after its giver walks off (a
-- nameplate blinks out as you turn). ease: slide speed per second. LEAVING: how bright a lingering one is.
local MOTION = { fade = 0.25, linger = 4, ease = 14 }
local LEAVING = 0.3
local ASKED = 0.85   -- bars mode: alpha of a name you'd ask for, a little dimmer than yours
M.MOTION = MOTION   -- for tests

-- Clicks that cast go through the game's secure buttons, placed over the icon under the mouse, out of combat.
-- What your class keeps up off the buff list (Remind.lua) goes in your row after the list's, numbered on from it.
local R
local function Entry(i)
	return B.LIST[i] or (R and R.LIST[i - #B.LIST])
end

local over = UI.SecureOver("ShyBuffsCast", {
	hover = function(icon) return icon.attrs end,
	click = function(icon, button)
		if button == "RightButton" and icon and icon.buff and not icon.buff.self and B.Yours(icon.buff) and ns.Assign then
			ns.Assign.Open(icon, icon.buff, icon.unit)
		end
	end,
})

-- Casts through the secure button while one can sit on it.
function M.Hot(icon)
	icon:HookScript("OnEnter", function(self)
		if not InCombatLockdown() then over:Under(self) end
	end)
end

-- The attributes that cast `spell` on `unit` at a rank they can take. Reuses the table while they're unchanged.
-- level: for a group spell, the lowest level of everyone it reaches.
function M.Attrs(holder, spell, unit, level)
	if not spell then
		holder.attrs = nil
		return
	end
	spell = B.Rank(spell, level or unit)
	local a = holder.attrs
	if a and a.spell == spell and a.unit == unit then return end
	holder.attrs = { type1 = "spell", spell = spell, unit = unit }
end

-- Fills `out` with the buffs (by index) the unit is missing, castable ones first. `memory` holds each one's last
-- reliable state. `low` gets the ones running out.
local castable = {}
function M.Read(unit, memory, out, low)
	wipe(out)
	wipe(low)
	wipe(castable)
	local player = unit == "player"
	for i, buff in ipairs(B.LIST) do
		-- What you give the group is in a separate row. Blessings stay, since another paladin can give you one too.
		if player and buff.self and R and not R.Allows(buff) then
			-- Yours to keep up, but not worth a reminder right now.
			memory[i] = nil
		elseif not (player and not buff.self and ((not buff.blessing and B.Yours(buff)) or not B.Asking(buff))) then
			local lacks, sure, short = B.Lacks(unit, buff)
			if lacks or sure then memory[i] = lacks end
			low[i] = short or nil
			if memory[i] then
				castable[i] = buff.self or (player and buff.blessing and B.Better(buff) ~= nil)
					or (not player and B.Yours(buff) and B.NeedsYours(unit, buff)) or false
			end
		end
	end
	local count = #B.LIST
	if player and R then
		for n, entry in ipairs(R.LIST) do
			local i = count + n
			local lacks, short = false, false
			if R.Allows(entry) then lacks, short = entry.Lacks() end
			memory[i] = lacks or nil
			low[i] = short or nil
			castable[i] = lacks and true or nil
		end
		count = count + #R.LIST
	end
	for pass = 1, 2 do
		for i = 1, count do
			if memory[i] and castable[i] ~= nil and (castable[i] ~= false) == (pass == 1) then out[#out + 1] = i end
		end
	end
	return out
end

-- Icons laid out from its near end outward. `riser`: ShyFrames' measurements for one on a frame's edge.
-- `shelf`: yours, past the shelf's buffs, in the shelf's look (Shelf.Shape). A cell's icons are `size` across.
local function NewTray(parent, size, riser, shelf)
	local tray = CreateFrame("Frame", nil, parent)
	tray:Hide()
	-- icons: the ones showing, in order. of: buff index -> its icon (fading ones too). free: icons to reuse.
	tray.icons, tray.riser, tray.of, tray.free, tray.all = {}, riser, {}, {}, {}
	tray.shelf = shelf
	if not shelf then tray.shape = { kind = "icon", size = size, gap = GAP } end
	return tray
end
M.NewTray = NewTray

-- Returns its shape and how much space one icon takes along the run.
local function ShapeOf(tray)
	local shape = tray.shelf and ns.Shelf.Shape() or tray.shape
	return shape, shape.size + (shape.kind == "pill" and 2 * K.PILL_PAD or 0)
end

-- A tray's length along its run: across for icons, down for bars.
-- Never under 1: the game draws nothing of a frame with no length, the ask button on it included.
local function Long(tray, length)
	length = math.max(1, length)
	if tray.down then tray:SetHeight(length) else tray:SetWidth(length) end
end

-- `x` is 0 or less, going outward. Yours by the shelf sit after what you give (tray.start), wrapping as it wraps.
local function Seat(tray, icon, x, foot)
	if tray.shelf then
		ns.Shelf.Seat(icon, tray, (not tray.down and tray.start or 0) - x)
		return
	end
	icon:ClearAllPoints()
	icon:SetPoint("BOTTOMRIGHT", tray, "BOTTOMRIGHT", x, foot)
end

-- The buff's name, why it shows and what it does. Who you asked shows in the list instead.
local function TipOf(icon)
	local buff = icon.buff
	if not buff then return nil end
	if buff.upkeep then
		local sub, words = buff.Why()
		return { title = icon.name ~= "" and icon.name or nil, sub = sub, text = words }
	end
	local why
	if icon.leaving then
		why = "Its caster walked off"
	elseif icon.low then
		why = "Running out"
	elseif icon.replaces then
		why = "Suits your build better"
	elseif icon.unit == "player" then
		why = buff.item and "None in your bags" or "You don't have it"
	else
		local name = UnitName(icon.unit)
		why = (name and not issecretvalue(name)) and (name .. " doesn't have it") or "Missing"
	end
	local text
	if buff.item then
		text = "Nothing good for your level in your bags."
	elseif icon.shows then
		text = C_Spell.GetSpellDescription(icon.shows)
		if issecretvalue(text) or text == "" then text = nil end
	end
	if icon.replaces then
		local swap = ("It takes the place of your %s."):format(icon.replaces)
		text = text and (text .. "\n" .. swap) or swap
	end
	return { title = icon.name ~= "" and icon.name or nil, sub = why, text = text }
end
M.TipOf = TipOf   -- for tests

local function ShowTip(icon)
	local content = TipOf(icon)
	if content and content.title then Shy.Hover.Show(icon, content, { keep = false }) end
end

-- The icon for buff `i`, kept while showing or fading, so it fades in place and the rest slide over.
local function Icon(tray, i)
	local icon = tray.of[i]
	if icon then return icon end
	icon = table.remove(tray.free)
	if icon then
		tray.of[i] = icon
		return icon
	end
	icon = K.Entry(tray)
	icon:EnableMouse(true)
	icon:HookScript("OnEnter", ShowTip)
	icon:HookScript("OnLeave", function(self) Shy.Hover.Hide(self) end)
	M.Hot(icon)
	-- With no secure button on it, a click opens who to ask (yours), or buff assignments (right click).
	icon:SetScript("OnMouseUp", function(self, button)
		if not (self.buff and UI.LetGo(self)) then return end
		if button == "RightButton" then
			if B.Yours(self.buff) and ns.Assign then ns.Assign.Open(self, self.buff, self.unit) end
		elseif self.unit == "player" and not self.attrs and not self.leaving then
			M.Press(self.buff, self)
			Shy.Hover.Close()
		end
	end)
	tray.of[i] = icon
	tray.all[#tray.all + 1] = icon
	return icon
end

-- The ask button sits at the end of your grey ones and asks for the long buffs that matter (Ask.lua).
-- With friendly nameplates off, nobody outside your group can be seen. While that hides someone you'd ask, the
-- button stands alone and a click turns the plates on (B.Unseen).
local FIND = { label = "Find people", title = "Find people nearby",
	text = "Friendly nameplates are off, so you can't see anyone near you to ask. Click to turn them on." }
M.FIND = FIND   -- for tests

local function Asked()
	M.Again()
end

local classColors, classHex = {}, {}
local function ColorOf(class)
	if not class then return nil end
	local c = classColors[class]
	if c == nil then
		local color = Shy.ClassColor(class)
		c = false
		if color then
			local r, g, b = color:GetRGB()
			c = { r, g, b }
			classHex[class] = ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
		end
		classColors[class] = c
	end
	return c or nil
end

-- Adds the rows that ask in say, party or raid chat. An addon can't send there itself, so each row is a secure macro
-- button and stays off until combat ends. `nearby`: someone outside your group could answer.
local function Chat(items, list, nearby)
	local A = ns.Ask
	if #list == 0 or not (nearby or IsInGroup()) then return end
	local locked = UI.ChatLocked()
	local function Line(text, label, slash, asked, who)
		items[#items + 1] = { text = label, sub = text, disabled = locked, tip = locked and "You can send it after the fight." or nil,
			secure = { type = "macro", macrotext = slash .. " " .. text },
			after = function() A.Said(asked, who); Asked() end }
	end
	items[#items + 1] = { divider = true }
	if nearby then Line(A.SayLine(list), "Say it nearby", SLASH_SAY1, list, "everyone near you") end
	local text, asked, who = A.GroupLine(list)
	if text then
		local raid = IsInRaid()
		Line(text, raid and "Ask your raid" or "Ask your party", raid and SLASH_RAID1 or SLASH_PARTY1, asked, who)
	end
	if items[#items].divider then items[#items] = nil end
end

-- The missing buffs go in the title line, so a long list is never cut off.
local function Ways()
	local A = ns.Ask
	local wanted = A.Major()
	local items = { { heading = "Ask for buffs", sub = #wanted > 0 and A.Says(wanted) or nil } }
	Chat(items, wanted, A.Nearby(wanted))
	if items[2] and items[2].divider then table.remove(items, 2) end
	-- With nothing to pick, the title line says why.
	if #items == 1 then items[1].sub = A.ButtonTip() end
	return items
end

-- A grey icon of yours opens who to ask: who you're waiting on, everyone else who could, then the chat lines.
-- The click alone never asks. Rebuilt while open when a shown time ticks over or your row is reread.
local turns   -- the soonest a time shown in the list changes
local function Says(at)
	local turn = ns.Ask.AgoTurns(at)
	if not turns or turn < turns then turns = turn end
	return ns.Ask.Ago(at)
end
local function Choices(icon)
	local A, buff = ns.Ask, icon.buff
	turns = nil
	if not buff then return {} end
	local items = { { heading = icon.name ~= "" and icon.name or A.Says({ buff }) } }
	local last = A.Last(buff)
	local givers = A.Givers(buff)
	-- Shown once when it's the same for everyone, otherwise on the rows where it differs.
	local shared = givers[1] and givers[1].also
	for _, g in ipairs(givers) do
		if g.also ~= shared then shared = nil end
	end
	local waiting, free = {}, {}
	for _, g in ipairs(givers) do
		g.when = (last and g.name == last.name) and last.at or g.asked
		if g.when then waiting[#waiting + 1] = g else free[#free + 1] = g end
	end
	local gone = last ~= nil
	for _, g in ipairs(waiting) do gone = gone and g.name ~= last.name end
	local gold = UI.colors.alert
	local nearby = false
	-- free[1] is the best of those not asked yet, since the list is best first.
	local function Giver(g)
		nearby = nearby or g.near
		local unit, name = g.unit, g.name
		local says = {}
		if g.when then says[1] = Says(g.when) end
		if g.busy == "away" then says[#says + 1] = "away" elseif g.busy == "fight" then says[#says + 1] = "in a fight" end
		if #says == 0 and g.close then says[1] = "close" end
		-- Every row asks, even away or already asked. A whisper waits until they're back.
		items[#items + 1] = {
			text = g.first, color = ColorOf(g.class), sub = not shared and g.also and ("also " .. g.also) or nil,
			icon = g.class and { atlas = GetClassAtlas(g.class:lower()) } or nil,
			detail = #says > 0 and table.concat(says, " · ") or nil, detailColor = g.when and gold or nil,
			primary = g == free[1] or nil,
			click = function() if A.Person(unit, buff, name) then Asked() end end,
		}
	end
	-- A menu has no info-only rows, so facts go on the title line.
	local facts = {}
	if #waiting > 0 or gone then
		items[#items + 1] = { heading = "Waiting on", section = true }
		-- The person you asked walked off. Still waiting on them, and a click whispers them again by name.
		if gone then
			local name = last.name
			items[#items + 1] = { text = last.who or "", sub = "Not nearby right now", detail = Says(last.at),
				detailColor = gold, color = ColorOf(last.class),
				icon = last.class and { atlas = GetClassAtlas(last.class:lower()) } or nil,
				click = function() if A.Person(nil, buff, name) then Asked() end end }
		end
		for _, g in ipairs(waiting) do Giver(g) end
		if #free > 0 then items[#items + 1] = { heading = buff.item and "Can make it" or "Can cast it", section = true } end
	end
	for _, g in ipairs(free) do Giver(g) end
	if #givers == 0 then
		facts[#facts + 1] = last and "Nobody else nearby can cast it" or "Nobody nearby can cast it right now"
	end
	if shared then facts[#facts + 1] = "Your whisper asks for " .. shared .. " too" end
	if #facts > 0 then items[1].sub = table.concat(facts, ". ") end
	-- Said out loud it asks for this one only. The ask button asks for them all.
	Chat(items, { buff }, nearby)
	-- Paladins with Shy bless you with your pick first.
	if buff.blessing then
		local B = ns.GroupBuffs
		local entry = Shy.Settings.Entry("Buffs", "wish")
		local picks = {}
		local wish = { text = "Blessing you'd like", items = picks }
		local function Pick(value, text, sub, id)
			local on = (ns.T.db.wish or "auto") == value
			if on then wish.value = text end
			picks[#picks + 1] = { text = text, sub = sub, icon = id and C_Spell.GetSpellTexture(id) or nil, on = on,
				click = function() Shy.Settings.Set(entry, value) end }
		end
		Pick("auto", "As your build", B.BLESSINGS[B.Usual("player")[1]].say .. " first")
		for _, kind in ipairs({ "kings", "might", "wisdom" }) do
			local b = B.BLESSINGS[kind]
			Pick(kind, b.say, nil, b.spells[1])
		end
		items[#items + 1] = { divider = true }
		items[#items + 1] = wish
	end
	return items
end

-- Rebuilt when a time it shows ticks over.
local open, planned
local CHOICES = { width = MENU_WIDTH, side = "below", align = "RIGHT", refill = true }
function CHOICES.onShow(icon) K.Drop(icon, true, true) end
function CHOICES.onHide(icon)
	K.Drop(icon, icon.opens == true, false)
	if open == icon then open, planned = nil, nil end
end

local Refill
local function Plan()
	if not (open and turns) or planned == turns then return end
	local at = turns
	planned = at
	C_Timer.After(math.max(0.1, at - GetTime() + 0.05), function()
		if planned == at then
			planned = nil
			Refill()
		end
	end)
end
Refill = Shy.Clocked("ShyBuffs: whom to ask, made again", function()
	if not open or UI.MenuOwner() ~= open then
		open, planned = nil, nil
		return
	end
	UI.Menu(open, Choices, CHOICES)
	Plan()
end)

-- Opens the icon's list, or closes it if it's open.
local function OpenChoices(icon)
	if UI.MenuOwner() == icon then
		UI.CloseMenu()
		return
	end
	CHOICES.at = K.MenuAt(icon)
	if not UI.Menu(icon, Choices, CHOICES) then return end
	open, planned = icon, nil
	Plan()
end
M.ChoicesOf = Choices   -- for tests

local function AskButton(tray)
	if tray.ask then return tray.ask end
	local b = K.Entry(tray, 0.18)
	UI.Mipped(b.picture, Shy.MEDIA .. "GlyphPeople")
	K.Shape(b, (ShapeOf(tray)))
	K.Say(b, "Ask for buffs", "")
	local gold = UI.colors.alert
	b.picture:SetVertexColor(gold[1], gold[2], gold[3])
	K.Mark(b, gold[1], gold[2], gold[3])
	K.Drop(b, true)   -- it opens a menu, like every icon in the row
	b.wait = CreateFrame("Cooldown", nil, b.cell, "CooldownFrameTemplate")
	b.wait:SetAllPoints()
	b.wait:SetDrawBling(false)
	b.wait:SetDrawEdge(false)
	b.wait:SetHideCountdownNumbers(true)
	b.wait:SetReverse(false)
	Slot.Ring(b.wait, { color = { gold[1], gold[2], gold[3], 1 } })
	b:EnableMouse(true)
	Shy.Hover.Attach(b, function(self) return self.find and FIND.title or "Ask for buffs" end,
		function(self) return self.find and FIND.text or ns.Ask.ButtonTip() end)
	b:SetScript("OnMouseUp", function(self, button)
		if button ~= "LeftButton" or not UI.LetGo(self) then return end
		Shy.Hover.Close()
		if self.find then
			B.ShowPlates()
			M.Again()
		else
			M.PressAsk(self)
		end
	end)
	b:Hide()
	tray.ask = b
	M.PlaceAsk(tray)
	return b
end

-- In the slot after your last icon, riding the tray's end as it slides and wrapping with it. Bars mode: under them.
function M.PlaceAsk(tray)
	local b = tray.ask
	if not b then return end
	local shape = ShapeOf(tray)
	K.Shape(b, shape)
	if tray.down then
		ns.Shelf.After(b, tray, shape.gap)
		return
	end
	-- Alone, it takes the first slot.
	local width = tray.width or tray.wide or 0
	Seat(tray, b, width > 0 and -(width + shape.gap) or 0, 0)
end

-- Yours start `start` along the shelf's run, after what you give. Placed there again.
function M.From(tray, start)
	tray.start = start
	for _, icon in ipairs(tray.all) do
		if icon.x then Seat(tray, icon, icon.x, icon.foot or 0) end
	end
	M.PlaceAsk(tray)
end

local function Countdown(b)
	local start, length
	if not ns.Ask.Ready(ns.Ask.Major()) then
		local _
		_, start, length = ns.Ask.Waiting()
	end
	b.picture:SetAlpha(start and DIM or 1)
	if b.from == start then return end
	b.from = start
	if not start then
		b.wait:Clear()
		return
	end
	b.wait:SetCooldown(start, length)
	-- Nothing fires when it ends, so reread then.
	C_Timer.After(math.max(0.1, start + length - GetTime() + 0.05), function()
		if b.from == start then M.Again() end
	end)
end

-- Dimmed, never transparent, so what's behind stays hidden.
local function Look(icon, castable, leaving)
	local state = leaving and "leaving" or castable and "lit" or "grey"
	if icon.state == state then return end
	icon.state = state
	icon.picture:SetDesaturated(state == "grey" or state == "leaving")
	local k = state == "leaving" and LEAVING or state == "grey" and DIM or 1
	icon.picture:SetVertexColor(k, k, k)
	if castable then
		K.Mark(icon)
	else
		local gold = UI.colors.alert
		K.Mark(icon, gold[1], gold[2], gold[3])
	end
end

-- Never fades in under a neighbour that's still sliding.
local function Arrive(tray)
	for _, icon in ipairs(tray.all) do
		if icon.waiting then
			icon.waiting = nil
			icon:SetAlpha(1)
			UI.FadeIn(icon, MOTION.fade)
		end
	end
end

-- One step at a time so nothing slides over anything else: leaving icons fade (tray.hold), then the rest slide,
-- then new ones fade in. Nothing runs once everything has settled.
local function Glide(tray, elapsed)
	if tray.hold then
		if GetTime() < tray.hold then return end
		tray.hold = nil
	end
	local k = math.min(1, elapsed * MOTION.ease)
	local moving = false
	for _, icon in ipairs(tray.all) do
		if icon.goal and icon.x ~= icon.goal then
			local x = icon.x + (icon.goal - icon.x) * k
			if math.abs(icon.goal - x) < 0.5 then x = icon.goal else moving = true end
			icon.x = x
			Seat(tray, icon, x, icon.foot)
		end
	end
	if tray.width ~= tray.wide then
		local w = tray.width + (tray.wide - tray.width) * k
		if math.abs(tray.wide - w) < 0.5 then w = tray.wide else moving = true end
		tray.width = w
		Long(tray, w)
		if tray.ask and not tray.down then M.PlaceAsk(tray) end
	end
	if not moving then
		tray:SetScript("OnUpdate", nil)
		Arrive(tray)
	end
end

local function Move(tray)
	if not tray:GetScript("OnUpdate") then tray:SetScript("OnUpdate", Glide) end
end

local function Let(tray, i, icon)
	-- An icon still waiting to appear was never visible, so it's hidden without a fade.
	if icon.waiting then
		icon:Hide()
		icon:SetAlpha(1)
	end
	icon.buff, icon.attrs, icon.leaving, icon.opens, icon.waiting = nil, nil, nil, nil, nil
	UI.Glimmer(icon.cell, false)
	if UI.MenuOwner() == icon then UI.CloseMenu() end
	icon:EnableMouse(false)
	tray.of[i] = nil
	-- The other icons close the gap once the fade is over.
	tray.hold = GetTime() + MOTION.fade
	UI.FadeOut(icon, MOTION.fade, function()
		icon.goal = nil
		K.Drop(icon, false)
		tray.free[#tray.free + 1] = icon
		-- The row also stays shown while it holds only the ask button (see FIND).
		if (tray.count or 0) > 0 or tray.alone then return end
		for _, other in ipairs(tray.all) do
			if UI.Going(other) then return end
		end
		tray:Hide()
	end)
end

-- Shows up to `most` of `list` and sizes the tray to fit. `low`: running out. `leaving`: giver walked off.
-- `frozen`: no aura can be read, so aura entries already showing aren't reread (Fight).
local function Fill(tray, list, most, unit, low, leaving, frozen)
	local count = math.min(#list, most or #list)
	local shape, size = ShapeOf(tray)
	local riser = tray.riser
	-- The look changed, so the run turns and every icon snaps to its spot.
	local down = shape.down or false
	local turned = tray.down ~= down or tray.shaped ~= shape
	tray.down, tray.shaped = down, shape
	if tray.shelf then tray:SetScale((select(2, ns.Shelf.Shape()))) end
	local ends, pad, foot = 0, 0, riser and riser.foot or 0
	local keep = {}
	for n = 1, count do keep[list[n]] = true end
	for i, icon in pairs(tray.of) do
		if not keep[i] then Let(tray, i, icon) end
	end
	wipe(tray.icons)
	local moved = false
	for n = 1, count do
		local i = list[n]
		local icon = Icon(tray, i)
		tray.icons[n] = icon
		local buff = Entry(i)
		local kept = frozen and icon.buff == buff and not buff.upkeep
		icon.buff, icon.unit, icon.low = buff, unit, low[i] == true
		icon.leaving = leaving and leaving[i] or nil
		local spell, better, betterId, replaces
		if kept then
			spell, replaces = icon.attrs, icon.replaces
		elseif buff.upkeep then
			local picture, name = buff.Shows()
			icon.attrs, icon.replaces, icon.shows, icon.name = buff.Attrs(), nil, nil, name or ""
			icon.picture:SetTexture(picture)
			spell = true
		else
			if unit == "player" then better, betterId, replaces = B.Better(buff) end
			icon.replaces = replaces
			if buff.self then
				spell = B.Spell(buff, unit)
			elseif better then
				spell = better
			elseif unit ~= "player" and B.Yours(buff) then
				local _, cast = B.NeedsYours(unit, buff)
				spell = cast
			end
			M.Attrs(icon, spell, unit)
			local picture = betterId or B.Picture(buff, unit)
			if icon.shows ~= picture then
				icon.shows = picture
				icon.picture:SetTexture(C_Spell.GetSpellTexture(picture))
				icon.name = B.Name(picture) or ""
			end
		end
		Look(icon, spell ~= nil, icon.leaving)
		K.Shape(icon, shape)
		K.Say(icon, icon.name, "", false, icon.leaving and LEAVING or spell == nil and ASKED or 1)
		K.Run(icon, spell ~= nil and 1 or 0)
		UI.Glimmer(icon.cell, replaces ~= nil and not icon.leaving, replaces and ns.GroupBuffs.Glow() or nil)
		-- A click opens the list and never asks by itself.
		icon.opens = unit == "player" and spell == nil and not icon.leaving and not buff.self and ns.Ask ~= nil or nil
		K.Drop(icon, icon.opens, icon.opens and UI.MenuOwner() == icon)
		local goal = -ends - (n - 1) * (size + shape.gap)
		icon:EnableMouse(true)
		if turned or not icon:IsShown() or UI.Going(icon) or icon.ends ~= ends or not icon.goal then
			local fresh = not icon:IsShown() or UI.Going(icon)
			icon.ends, icon.goal, icon.x, icon.foot = ends, goal, goal, foot
			Seat(tray, icon, goal, foot)
			UI.StayIn(icon)
			if fresh then
				-- It fades in once there's room for it (Arrive).
				icon.waiting = true
				icon:SetAlpha(0)
			end
		elseif icon.goal ~= goal then
			icon.goal = goal
			moved = true
		end
	end
	-- Whether the ask button shows: for a grey one worth asking for, or alone to find people (FIND).
	local asking = unit == "player" and ns.Ask and not frozen
	local any, find = false, false
	if asking then
		for i = 1, count do
			local icon = tray.icons[i]
			any = any or (not icon.attrs and not icon.leaving and not icon.buff.upkeep and ns.Ask.Matters(icon.buff))
		end
		find = not any and B.Unseen()
	end
	local alone = count == 0 and find
	tray.alone = alone or nil
	local wide = count > 0 and count * size + (count - 1) * shape.gap + ends * 2 or alone and 0 or tray.wide or 1
	if count > 0 or alone then
		local was = tray:IsShown()
		local across = (down and shape.width or size) + pad + foot
		if down then tray:SetWidth(across) else tray:SetHeight(across) end
		tray.wide = wide
		if not was or not tray.width or turned then
			tray.width = wide
			Long(tray, wide)
		elseif tray.width ~= wide then
			moved = true
		end
		tray:Show()
	elseif not next(tray.of) and not tray:IsShown() then
		tray:Hide()
	end
	if moved then
		Move(tray)
	elseif not tray:GetScript("OnUpdate") then
		Arrive(tray)
	end
	-- An empty tray stays while its last icons fade. They hide it once they're gone.
	if count == 0 and not alone then
		local going = false
		for _, icon in ipairs(tray.all) do going = going or UI.Going(icon) end
		if not going then tray:Hide() end
	end
	tray.count = count
	if turned or (tray.ask and not tray.down) then M.PlaceAsk(tray) end
	if asking then
		if any or find or tray.ask then
			local b = AskButton(tray)
			if (b.find or false) ~= find then
				b.find = find or nil
				K.Say(b, find and FIND.label or "Ask for buffs", "")
			end
			if any or find then
				if not b:IsShown() or UI.Going(b) then
					UI.StayIn(b)
					UI.FadeIn(b, MOTION.fade)
				end
				if find then
					b.from = nil
					b.wait:Clear()
					b.picture:SetAlpha(1)
				else
					Countdown(b)
				end
			elseif b:IsShown() then
				UI.FadeOut(b, MOTION.fade)
			end
		end
	end
	-- The run by the shelf may wrap onto another line, so what you'd offer sits under all of it.
	if tray.shelf and ns.Offer then ns.Offer.Stand() end
	if tray.shelf and ns.Shelf.AskChanged then ns.Shelf.AskChanged() end
end


local trays = {}     -- unit -> { tray, memory, list, most }
local soon = {}

local function Wanted(unit)
	return T.db.missing and B.Open(unit)
end

-- Nothing fires when a buff starts running out, so it's reread then.
local recheck
local function Recheck()
	local at = B.Soonest()
	if not at or (recheck and recheck <= at) then return end
	recheck = at
	C_Timer.After(math.max(0.1, at - GetTime()), function()
		if recheck ~= at then return end
		recheck = nil
		B.ResetSoonest()
		M.Apply()
		if ns.Give then ns.Give.Refresh() end
	end)
end

-- Grey ones whose giver walked off stay a moment (MOTION.linger), since people come back. One that arrived goes at
-- once. Adds them to `t.list` and names them in `t.leaving`.
local function Linger(t)
	local list, now = t.list, GetTime()
	t.leaving, t.since, t.was = t.leaving or {}, t.since or {}, t.was or {}
	wipe(t.leaving)
	local here = {}
	for _, i in ipairs(list) do
		here[i] = true
		t.since[i] = nil
	end
	-- A blessing can come from any paladin, so it counts as arrived when one more is on you.
	local blessed = 0
	for _ in pairs(B.Blessers("player")) do blessed = blessed + 1 end
	local soonest
	for i in pairs(t.was) do
		if not here[i] then
			local buff = B.LIST[i]
			local came
			if buff.item then came = B.Has(buff)
			elseif buff.blessing then came = blessed > (t.blessed or 0)
			else came = B.Worn("player", buff) end
			t.since[i] = not came and (t.since[i] or now) or nil
			local left = t.since[i] and MOTION.linger - (now - t.since[i])
			if left and left > 0 then
				list[#list + 1] = i
				t.leaving[i] = true
				soonest = math.min(soonest or left, left)
			else
				t.since[i] = nil
			end
		end
	end
	t.blessed = blessed
	table.sort(list, function(a, b)
		local ra, rb = castable[a] and 0 or 1, castable[b] and 0 or 1
		if ra ~= rb then return ra < rb end
		return a < b
	end)
	wipe(t.was)
	for _, i in ipairs(list) do
		if not castable[i] then t.was[i] = true end
	end
	if soonest then C_Timer.After(soonest + 0.05, M.Again) end
end

-- Updates your row while auras can't be read. Pets and weapon enchants aren't auras, so entries flagged `fight` are
-- rechecked. In combat nothing else shows, since no icon can cast or ask there. Auras can also be secret out of
-- combat: then the rest stay as they were.
-- starting: PLAYER_REGEN_DISABLED, which comes just before InCombatLockdown turns true.
local NONE = {}
local function Fight(t, starting)
	local count, changed = #B.LIST, false
	local bare = starting or InCombatLockdown()
	if bare then
		for at = #t.list, 1, -1 do
			if not Entry(t.list[at]).fight then
				table.remove(t.list, at)
				changed = true
			end
		end
		if t.leaving then wipe(t.leaving) end
		if t.was then wipe(t.was) end
		local b = t.tray.ask
		if b and b:IsShown() and not UI.Going(b) then
			if UI.MenuOwner() == b then UI.CloseMenu() end
			UI.FadeOut(b, MOTION.fade)
			changed = true
		end
	end
	local own = R and R.LIST or NONE
	for n, entry in ipairs(own) do
		if entry.fight then
			local i = count + n
			local lacks = T.db.missing and R.Allows(entry) and (entry.Lacks()) or false
			if (t.memory[i] or false) ~= lacks then
				t.memory[i] = lacks or nil
				changed = true
			end
		end
	end
	if not changed then return end
	local list = t.list
	for at = #list, 1, -1 do
		local entry = Entry(list[at])
		if entry.upkeep and entry.fight then table.remove(list, at) end
	end
	for n, entry in ipairs(own) do
		if entry.fight and t.memory[count + n] then table.insert(list, 1, count + n) end
	end
	Fill(t.tray, list, t.most, "player", t.low, t.leaving, true)
end

-- The range check runs while anyone could reach you. Otherwise it stops: group and target changes have events.
local reaching = {}
local function Reachable()
	return T.db.missing and trays.player and (IsInGroup() or B.Aimed()) and true or false
end
local function Reaching()
	if not reaching.look then return end
	local want = Reachable()
	if want == (reaching.ticker ~= nil) then return end
	if want then
		reaching.ticker = C_Timer.NewTicker(LOOK, reaching.look) or true
	else
		if reaching.ticker ~= true then reaching.ticker:Cancel() end
		reaching.ticker = nil
	end
end

local function Update(unit)
	local t = trays[unit]
	if not t then return end
	-- Clickable areas, and a cell's icon row, only change out of combat.
	if not ns.Free() then
		-- Asked on every aura event in combat, so its key and job are made once.
		if not t.job then
			t.key = "missing-" .. unit
			t.job = function() Update(unit) end
		end
		ns.WhenFree(t.key, t.job)
		if unit == "player" then Fight(t) end
		return
	end
	-- A healing grid cell has no top edge to sit on, since its cells are packed close.
	local grid = t.cell and ns.Grid ~= nil and ns.Grid.On()
	if Wanted(unit) and not grid then
		M.Read(unit, t.memory, t.list, t.low)
		if unit == "player" then
			Linger(t)
			if ns.Ask then ns.Ask.Thank() end
		end
	else
		wipe(t.list)
		if t.was then wipe(t.was) end
	end
	Fill(t.tray, t.list, t.most, unit, t.low, t.leaving)
	if t.cell then ns.Plates.Room(unit, t.tray:IsShown() and t.tray:GetWidth() or 0) end
	if unit == "player" and ns.Give then ns.Give.Place() end
	if unit == "player" and ns.Offer then ns.Offer.Stand() end
	-- Your row was reread, so people named in an open list may have come or gone.
	if unit == "player" and open then Refill() end
	if unit == "player" then Reaching() end
	Recheck()
end

-- UNIT_AURA fires in bursts, so read once on the next frame.
local later = {}   -- unit -> its next-frame read, made once
local function Soon(unit)
	if soon[unit] or not trays[unit] then return end
	soon[unit] = true
	local fn = later[unit]
	if not fn then
		fn = function()
			soon[unit] = nil
			Update(unit)
		end
		later[unit] = fn
	end
	C_Timer.After(0, fn)
end

-- Rereads yours soon: an ask went out, or its wait ran out.
function M.Again() Soon("player") end

-- It never asks by itself, so a stray click whispers no one.
function M.Press(buff, icon)
	if not icon then
		for _, shown in ipairs(M.Icons("player")) do
			if shown.buff == buff then icon = shown end
		end
	end
	if icon and icon.opens then OpenChoices(icon) end
end

-- Closes its menu if it's open.
function M.PressAsk(b)
	b = b or M.AskButton()
	if not b then return end
	if UI.MenuOwner() == b then
		UI.CloseMenu()
		return
	end
	UI.Menu(b, Ways(), { width = MENU_WIDTH, side = "below", align = "RIGHT", at = K.MenuAt(b),
		onShow = function(o) K.Drop(o, true, true) end, onHide = function(o) K.Drop(o, true, false) end })
end

-- For tests: the options the ask button offers.
M.Ways = Ways

function M.Apply()
	if T.db.missing ~= false and T.db.askNear ~= false then B.Recount() end
	-- Yours use the shelf's look and size, which Fill reads.
	for unit in pairs(trays) do Update(unit) end
end

-- The bottom of yours in bars mode, while showing: the ask button, or else the last icon (Offer.lua).
function M.Foot()
	local t = trays.player
	local tray = t and t.tray
	if not (tray and tray:IsShown()) then return nil end
	local b = tray.ask
	if b and b:IsShown() and not UI.Going(b) then return b end
	return tray
end

-- For tests and the options: the buffs `unit` is shown as missing.
function M.Shown(unit)
	local t = trays[unit]
	return t and t.tray:IsShown() and t.tray.count or 0
end

-- For tests: your ask button, while it shows.
function M.AskButton()
	local t = trays.player
	local b = t and t.tray.ask
	return b and b:IsShown() and t.tray:IsShown() and b or nil
end

-- Your tray, for what sits next to it (Give.lua).
function M.Tray()
	return trays.player and trays.player.tray
end

-- The slots yours take past the shelf, the ask button's included.
function M.Slots()
	local t = trays.player
	local tray = t and t.tray
	if not (tray and tray:IsShown()) then return 0 end
	local b = tray.ask
	return (tray.count or 0) + ((b and b:IsShown() and not UI.Going(b)) and 1 or 0)
end

-- For tests: the icons on `unit`'s tray, in order.
function M.Icons(unit)
	local t = trays[unit]
	return t and t.tray.icons or {}
end

function M.Start()
	R = ns.Remind
	local box = ns.Shelf.AskEnd()
	local mine = NewTray(box, nil, nil, true)
	ns.Shelf.AskAnchor(mine)
	trays.player = { tray = mine, memory = {}, list = {}, low = {} }
	ns.Shelf.OnSide(function()
		ns.Shelf.AskAnchor(mine)
		M.From(mine, mine.start or 0)
	end)
	local frames = Shy.addons.Frames
	if frames and frames.EachFrame then
		local r = frames:Riser()
		frames:EachFrame(function(_, kind, unit, button)
			if kind ~= "party" then return end
			local tray = NewTray(button, CELL, r)
			tray:SetFrameLevel(button:GetFrameLevel() + 3)   -- over the cell's rim, like the row beside it
			tray:SetPoint("BOTTOMRIGHT", button, "TOPRIGHT", 0, 0)
			trays[unit] = { tray = tray, memory = {}, list = {}, low = {}, most = CELL_MOST, cell = true }
		end)
	end
	-- Thorns matters while you tank.
	Shy:On("SHY_THREAT_ROLE", function() Soon("player") end)
	Shy:On("SHY_BUFFS_ASSIGN", function() for unit in pairs(trays) do Soon(unit) end end)
	Shy:On("SHY_BUFFS_WISH", function() for unit in pairs(trays) do Soon(unit) end end)
	-- One listener per unit, since in combat the event's payload is secret.
	for unit in pairs(trays) do
		local listener = CreateFrame("Frame")
		listener:RegisterUnitEvent("UNIT_AURA", unit)
		listener:SetScript("OnEvent", function() Soon(unit) end)
	end
	local events = CreateFrame("Frame")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(events)
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
	events:RegisterEvent("UNIT_CONNECTION")
	-- Targets change constantly, so only reread when a friend is or was targeted.
	-- Going underwater or surfacing checks breathing.
	local aimed, was = CreateFrame("Frame"), false
	aimed:RegisterEvent("PLAYER_TARGET_CHANGED")
	aimed:RegisterEvent("MIRROR_TIMER_START")
	aimed:RegisterEvent("MIRROR_TIMER_STOP")
	-- Plates come and go in bursts: who is near is read once on the next frame, when the burst is over. Yours is
	-- reread only when the first of a class shows up or the last one leaves.
	aimed:RegisterEvent("NAME_PLATE_UNIT_ADDED")
	aimed:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
	aimed:RegisterEvent("BAG_UPDATE_DELAYED")   -- water, food or a healthstone arrived or ran out
	aimed:RegisterEvent("CVAR_UPDATE")          -- friendly nameplates switched, here or in the game's options
	local counting = false
	local Count = Shy.Clocked("ShyBuffs: who is near", function()
		counting = false
		if B.Recount() then Soon("player") end
	end)
	aimed:SetScript("OnEvent", function(_, event, unit)
		if event == "CVAR_UPDATE" then
			if unit ~= B.PLATES then return end
			Shy.Settings.Refresh()
		elseif event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED" then
			if unit then B.Note(unit, event == "NAME_PLATE_UNIT_REMOVED") end
			if T.db.missing == false or T.db.askNear == false then return end
			local tracked = unit and B.Tracked(unit)
			if event == "NAME_PLATE_UNIT_REMOVED" then
				if not tracked then return end
			elseif not tracked then
				local player, friend = unit and UnitIsPlayer(unit), unit and UnitIsFriend("player", unit)
				if issecretvalue(player) or issecretvalue(friend) or not (player and friend) then return end
			end
			if not counting then
				counting = true
				C_Timer.After(0, Count)
			end
			return
		elseif event == "BAG_UPDATE_DELAYED" then
			B.BagsChanged()
		elseif event == "PLAYER_TARGET_CHANGED" then
			local now = B.Aimed() ~= nil
			if not (now or was) then return end
			was = now
		end
		Soon("player")
	end)
	Shy:On("SHY_SPELLS", function() for known in pairs(trays) do Soon(known) end end)
	-- The game sends no event when range changes, so check every few seconds while anyone could reach you.
	local reached = {}
	reaching.look = Shy.Clocked("ShyBuffs: who can reach you", function()
		if not Reachable() then return end
		local changed = false
		local function Look(unit)
			local now = B.Open(unit) and B.Reach(unit)
			if reached[unit] ~= now then
				reached[unit] = now
				changed = true
			end
		end
		Look("target")
		for i, unit in ipairs(B.Units()) do
			if i > 1 then Look(unit) end
		end
		if changed then Soon("player") end
	end)
	Reaching()
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			Fight(trays.player, true)
			return
		end
		if event == "PLAYER_ENTERING_WORLD" then B.Forget() end
		if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
			B.Stale()
			-- A seat may hold someone else now, so forget what we knew about it.
			for _, t in pairs(trays) do wipe(t.memory) end
		end
		for known in pairs(trays) do Soon(known) end
	end)
end
