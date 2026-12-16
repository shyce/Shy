-- What you and your party lack that someone with you can cast, and what your class keeps on itself (GroupBuffs.lua).
-- Yours stand past the left end of the shelf beside the minimap; a party member's on their cell's top right.
-- One you can cast stands in color, and a click casts it on them. One someone else casts is grey on a gold frame;
-- a click on one of yours asks someone who can (Ask.lua). What you give the group stands just before these, in the
-- same row (Give.lua). Auras can only be read out of a fight: in one, a buff counts as it last was.

local ADDON, ns = ...
local T, B = ns.T, ns.GroupBuffs
local UI, Slot, K = Shy.UI, Shy.Slot, ns.Kit

local M = {}
ns.Missing = M

local GAP = 2
local CELL, CELL_MOST = 12, 3     -- on a party member's cell: icon size, and how many at most
local DIM = 0.6
local LOOK = 2                     -- seconds between looks at who can reach you
local MENU_WIDTH = 220
-- How the row moves. fade: seconds an icon takes to come or go. linger: seconds a grey one stays, dimmer, once
-- whoever could give it walks off (a plate blinks out as you turn; they may turn around). ease: how fast icons
-- glide to their places, per second. LEAVING: how bright a lingering one is.
local MOTION = { fade = 0.25, linger = 4, ease = 14 }
local LEAVING = 0.3
local ASKED = 0.85   -- past bars: the name of one you'd ask for, readable, a little quieter than yours
M.MOTION = MOTION   -- (for tests)

-- A click that casts goes through the game's secure buttons, laid over the icon the mouse is on, out of a fight.
-- They cast with the left button; the right one opens what you give whom (Assign.lua).
-- What your class keeps up that is no buff of the list (Remind.lua): a weapon, food, a pet. They stand in your row
-- after the list's, numbered on from it.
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

-- An icon's click: cast through the secure button while one can lie on it.
function M.Hot(icon)
	icon:HookScript("OnEnter", function(self)
		if not InCombatLockdown() then over:Under(self) end
	end)
end

-- The attributes that cast `spell` on `unit`, at a rank they can take; the same table while they stay the same.
-- level: the lowest of everyone a group spell reaches, when it's one.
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

-- Fills `out` with the buffs (by index) the unit lacks: the ones you can cast first. `memory` holds each one's
-- last reliable state; `low` gets the ones running out.
local castable = {}
function M.Read(unit, memory, out, low)
	wipe(out)
	wipe(low)
	wipe(castable)
	local player = unit == "player"
	for i, buff in ipairs(B.LIST) do
		-- (What you give the group is in its own row. A blessing stays: another paladin can give you one too.)
		-- (And of yours to ask for, the kinds you want offered.)
		if player and buff.self and R and not R.Allows(buff) then
			-- (Yours to keep up, but not worth saying here and now.)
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

-- A tray: icons from its near end outward (from the right leftward; yours run the shelf's way). `riser`: ShyFrames'
-- measures, for one on a frame's edge: its icons stand that far over the edge, bare, as the row beside them does.
-- `shelf`: yours, past the end of the shelf's buffs, in the shelf's look (Shelf.Shape); a cell's are icons `size` across.
local function NewTray(parent, size, riser, shelf)
	local tray = CreateFrame("Frame", nil, parent)
	tray:Hide()
	-- icons: the ones standing, in order. of: buff index -> its icon (going ones too); free: icons to use again.
	tray.icons, tray.riser, tray.of, tray.free, tray.all = {}, riser, {}, {}, {}
	tray.shelf = shelf
	if not shelf then tray.shape = { kind = "icon", size = size, gap = GAP } end
	return tray
end
M.NewTray = NewTray

-- Its shape now, and how far one icon takes along its run.
local function ShapeOf(tray)
	local shape = tray.shelf and ns.Shelf.Shape() or tray.shape
	return shape, shape.size + (shape.kind == "pill" and 2 * K.PILL_PAD or 0)
end

-- A tray's length along its run: across past icons, down past bars.
local function Long(tray, length)
	if tray.down then tray:SetHeight(length) else tray:SetWidth(length) end
end

-- An icon `x` from the tray's near end (x is 0 or less: outward), `foot` up. Yours by the shelf stand in its run,
-- after what you give (tray.start), folding as it folds.
local function Seat(tray, icon, x, foot)
	if tray.shelf then
		ns.Shelf.Seat(icon, tray, (not tray.down and tray.start or 0) - x)
		return
	end
	icon:ClearAllPoints()
	icon:SetPoint("BOTTOMRIGHT", tray, "BOTTOMRIGHT", x, foot)
end

-- An icon's hover, for someone who's never seen it: the buff by name, why it's up, what it does, what a click does.
-- (Whom you asked is the list's to say.)
local function TipOf(icon)
	local buff = icon.buff
	if not buff then return nil end
	if buff.upkeep then
		local sub, words, does = buff.Why()
		return { title = icon.name ~= "" and icon.name or nil, sub = sub, text = words,
			hints = icon.attrs and not InCombatLockdown() and { { "left", does } } or nil }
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
	local hints
	if icon.attrs then
		hints = { { "left", "Cast it" } }
		if B.Yours(buff) and ns.Assign then hints[2] = { "right", "Choose whom you buff" } end
	elseif icon.opens then
		hints = { { "left", buff.item and "Choose whom to ask for it" or "Choose whom to ask" } }
	end
	return { title = icon.name ~= "" and icon.name or nil, sub = why, text = text, hints = hints }
end
M.TipOf = TipOf   -- (for tests)

local function ShowTip(icon)
	local content = TipOf(icon)
	if content and content.title then Shy.Hover.Show(icon, content, { keep = false }) end
end

-- The icon showing buff `i`: its own while it stands or goes, so it fades where it was and the rest glide.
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
	-- Without a secure button on it, a click opens whom to ask (yours), or what you give whom (the right button).
	icon:SetScript("OnMouseUp", function(self, button)
		if not (self.buff and self:IsMouseOver()) then return end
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

-- At the end of your grey ones: "Ask for buffs", for the lasting buffs that matter (Stamina, Intellect, a blessing:
-- never water, a healthstone or Water Breathing, which have their own icons). A click opens the lines it would send,
-- as they'd read: said aloud to everyone near, or to your party or raid (Ask.lua). A person is asked from their
-- buff's own icon. Once asked, its frame runs out round it, gold, till the next ask is ready.

-- What a row does after asking: the row read again.
local function Asked()
	M.Again()
end

-- A class's color as a menu row wears it, and as text: made once a class.
local classColors, classHex = {}, {}
local function ColorOf(class)
	if not class then return nil end
	local c = classColors[class]
	if c == nil then
		local color = C_ClassColor.GetClassColor(class)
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

-- The lines to chat for `list`: to everyone near you (nearby: someone outside your group could hear), and to your
-- party or raid, each showing what it says. The game sends them, as you'd type them (an addon can't send there
-- itself): secure rows, which wait for the end of a fight.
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

-- The ask button's menu: what you lack of the buffs that matter (the title's line, so a long list never cuts it),
-- and the lines that ask for it.
local function Ways()
	local A = ns.Ask
	local wanted = A.Major()
	local items = { { heading = "Ask for buffs", sub = #wanted > 0 and A.Says(wanted) or nil } }
	Chat(items, wanted, A.Nearby(wanted))
	if items[2] and items[2].divider then table.remove(items, 2) end
	-- (Nothing to ask: what the button would do, or whom it waits on, in the title's line. A menu holds no help rows.)
	if #items == 1 then items[1].sub = A.ButtonTip() end
	return items
end

-- A grey icon of yours opens whom to ask for it (it wears the slot's drop tab): whom you're waiting on and since
-- when, then everyone else who could, best first, each a click to whisper; then the lines to chat for just it. A
-- click never asks by itself. Made when it opens, and again while it's open as a time it says moves on or your row is
-- read again (people come and go): nothing runs while it's shut.
local turns   -- the soonest a time said in the list changes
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
	-- What else a whisper asks for: said once when it's the same for everyone, else on the rows it differs.
	local shared = givers[1] and givers[1].also
	for _, g in ipairs(givers) do
		if g.also ~= shared then shared = nil end
	end
	-- Whom you asked, apart and first: when, in gold. The rest after, who can cast it.
	local waiting, free = {}, {}
	for _, g in ipairs(givers) do
		g.when = (last and g.name == last.name) and last.at or g.asked
		if g.when then waiting[#waiting + 1] = g else free[#free + 1] = g end
	end
	local gone = last ~= nil
	for _, g in ipairs(waiting) do gone = gone and g.name ~= last.name end
	local gold = UI.colors.alert
	local nearby = false
	-- (The best of those not asked yet is the main row: free[1], the list being best first.)
	local function Giver(g)
		nearby = nearby or g.near
		local unit, name = g.unit, g.name
		local says = {}
		if g.when then says[1] = Says(g.when) end
		if g.busy == "away" then says[#says + 1] = "away" elseif g.busy == "fight" then says[#says + 1] = "in a fight" end
		if #says == 0 and g.close then says[1] = "close" end
		-- (Every row asks, away or asked before: a whisper waits for whoever comes back to it.)
		items[#items + 1] = {
			text = g.first, color = ColorOf(g.class), sub = not shared and g.also and ("also " .. g.also) or nil,
			icon = g.class and { atlas = GetClassAtlas(g.class:lower()) } or nil,
			detail = #says > 0 and table.concat(says, " · ") or nil, detailColor = g.when and gold or nil,
			primary = g == free[1] or nil,
			click = function() if A.Person(unit, buff, name) then Asked() end end,
		}
	end
	-- (What isn't a person to click goes in the title's line: a menu holds no rows that only say something.)
	local facts = {}
	if #waiting > 0 or gone then
		items[#items + 1] = { heading = "Waiting on", section = true }
		-- (Whom you asked walked off: still waited on, and a click whispers them again by name.)
		if gone then
			local name = last.name
			items[#items + 1] = { text = last.who or "", sub = "Not near you now", detail = Says(last.at),
				detailColor = gold, color = ColorOf(last.class),
				icon = last.class and { atlas = GetClassAtlas(last.class:lower()) } or nil,
				click = function() if A.Person(nil, buff, name) then Asked() end end }
		end
		for _, g in ipairs(waiting) do Giver(g) end
		if #free > 0 then items[#items + 1] = { heading = buff.item and "Can make it" or "Can cast it", section = true } end
	end
	for _, g in ipairs(free) do Giver(g) end
	if #givers == 0 then facts[#facts + 1] = last and "Nobody else near can cast it" or "Nobody near can cast it now" end
	-- (Their whisper asks for more than this.)
	if shared then facts[#facts + 1] = "Whispers ask for " .. shared .. " too" end
	if #facts > 0 then items[1].sub = table.concat(facts, ". ") end
	-- (Said aloud, it asks for this one alone: the ask button asks for them all.)
	Chat(items, { buff }, nearby)
	-- (A blessing: the one you'd like, a row whose value is the one picked and whose flyout picks another. Paladins
	-- with Shy bless you with it first.)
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

-- The list an icon opens (`open`), made again as a time it says moves on.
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

-- Opens the icon's list, or shuts it when it's open.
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
M.ChoicesOf = Choices   -- (for tests)

local function AskButton(tray)
	if tray.ask then return tray.ask end
	local b = K.Entry(tray, 0.18)
	UI.Mipped(b.picture, Shy.MEDIA .. "GlyphPeople")
	K.Shape(b, (ShapeOf(tray)))
	K.Say(b, "Ask for buffs", "")
	local gold = UI.colors.alert
	b.picture:SetVertexColor(gold[1], gold[2], gold[3])
	K.Mark(b, gold[1], gold[2], gold[3])
	K.Drop(b, true)   -- (it opens a menu, as every icon in the row does)
	b.wait = CreateFrame("Cooldown", nil, b.cell, "CooldownFrameTemplate")
	b.wait:SetAllPoints()
	b.wait:SetDrawBling(false)
	b.wait:SetDrawEdge(false)
	b.wait:SetHideCountdownNumbers(true)
	b.wait:SetReverse(false)
	Slot.Ring(b.wait, { color = { gold[1], gold[2], gold[3], 1 } })
	b:EnableMouse(true)
	Shy.Hover.Attach(b, function() return "Ask for buffs" end, function() return ns.Ask.ButtonTip() end)
	b:SetScript("OnMouseUp", function(self, button)
		if button ~= "LeftButton" or not self:IsMouseOver() then return end
		Shy.Hover.Close()
		M.PressAsk(self)
	end)
	b:Hide()
	tray.ask = b
	M.PlaceAsk(tray)
	return b
end

-- The ask button in the slot after your last icon, the way they run (it rides the tray's end as that glides), folding
-- with them: under them past bars.
function M.PlaceAsk(tray)
	local b = tray.ask
	if not b then return end
	local shape = ShapeOf(tray)
	K.Shape(b, shape)
	if tray.down then
		ns.Shelf.After(b, tray, shape.gap)
		return
	end
	Seat(tray, b, -((tray.width or tray.wide or 0) + shape.gap), 0)
end

-- Yours start `start` along the shelf's run, past what you give: laid there again.
function M.From(tray, start)
	tray.start = start
	for _, icon in ipairs(tray.all) do
		if icon.x then Seat(tray, icon, icon.x, icon.foot or 0) end
	end
	M.PlaceAsk(tray)
end

-- Lit while there's someone to ask; else dim, its frame running out till the next ask is ready.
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
	-- (Its end fires nothing: read again then.)
	C_Timer.After(math.max(0.1, start + length - GetTime() + 0.05), function()
		if b.from == start then M.Again() end
	end)
end

-- How an icon stands: in color when you can cast it, else grey on a gold frame. One whose giver walked off stands
-- darker still, for a moment, before it goes. Dimmed, never see-through: what lies behind stays behind.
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

-- New icons waiting for their room: they fade in once the row stands still, never under a neighbour still gliding.
local function Arrive(tray)
	for _, icon in ipairs(tray.all) do
		if icon.waiting then
			icon.waiting = nil
			icon:SetAlpha(1)
			UI.FadeIn(icon, MOTION.fade)
		end
	end
end

-- The row's motion, one thing after another so no frame slides over another: what goes fades where it stands
-- (tray.hold: till then nothing moves), then the rest glide to their places, the tray's width with them (the ask
-- button rides its far end), then what came fades in. Nothing runs once all stand still.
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

-- An icon no longer wanted: it fades where it stands, whole (its tab too), then is free for another buff.
local function Let(tray, i, icon)
	-- (One still waiting to come was never seen: it just goes.)
	if icon.waiting then
		icon:Hide()
		icon:SetAlpha(1)
	end
	icon.buff, icon.attrs, icon.leaving, icon.opens, icon.waiting = nil, nil, nil, nil, nil
	UI.Glimmer(icon.cell, false)
	if UI.MenuOwner() == icon then UI.CloseMenu() end
	icon:EnableMouse(false)
	tray.of[i] = nil
	-- (The row waits for it: the gap closes once it's gone.)
	tray.hold = GetTime() + MOTION.fade
	UI.FadeOut(icon, MOTION.fade, function()
		icon.goal = nil
		K.Drop(icon, false)
		tray.free[#tray.free + 1] = icon
		if (tray.count or 0) > 0 then return end
		for _, other in ipairs(tray.all) do
			if UI.Going(other) then return end
		end
		tray:Hide()
	end)
end

-- Shows the buffs in `list` (at most `most`) for `unit`, and sizes the tray to them. `low`: the ones running out;
-- `leaving`: the ones whose giver walked off. One that goes fades where it stood, then the rest glide into place,
-- then a new one fades in where it belongs. `frozen`: in a fight, where no aura can be read: an icon that stands
-- stays as it is, and only what isn't an aura comes or goes.
local function Fill(tray, list, most, unit, low, leaving, frozen)
	local count = math.min(#list, most or #list)
	local shape, size = ShapeOf(tray)
	local riser = tray.riser
	-- (The look changed: the run turns, and every icon takes its place at once.)
	local down = shape.down or false
	local turned = tray.down ~= down or tray.shaped ~= shape
	tray.down, tray.shaped = down, shape
	if tray.shelf then tray:SetScale((select(2, ns.Shelf.Shape()))) end
	-- (On a cell, the icons stand a hair over its edge, clear of its line.)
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
			-- (Yours to put right: lit, and a click does it.)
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
		-- (Past bars: its name; full when it's yours to cast, an empty trough when you'd have to ask.)
		K.Say(icon, icon.name, "", false, icon.leaving and LEAVING or spell == nil and ASKED or 1)
		K.Run(icon, spell ~= nil and 1 or 0)
		-- (A better one for your build glimmers in your class's color, as what you could give someone does.)
		UI.Glimmer(icon.cell, replaces ~= nil and not icon.leaving, replaces and ns.GroupBuffs.Glow() or nil)
		-- Yours to ask for open whom to ask: the slot's drop tab says so. (A click never asks by itself.)
		icon.opens = unit == "player" and spell == nil and not icon.leaving and not buff.self and ns.Ask ~= nil or nil
		K.Drop(icon, icon.opens, icon.opens and UI.MenuOwner() == icon)
		local goal = -ends - (n - 1) * (size + shape.gap)
		icon:EnableMouse(true)
		if turned or not icon:IsShown() or UI.Going(icon) or icon.ends ~= ends or not icon.goal then
			-- New here (or the look's room changed): straight to its place, fading in.
			local fresh = not icon:IsShown() or UI.Going(icon)
			icon.ends, icon.goal, icon.x, icon.foot = ends, goal, goal, foot
			Seat(tray, icon, goal, foot)
			UI.StayIn(icon)
			if fresh then
				-- (It fades in once its room is made: Arrive.)
				icon.waiting = true
				icon:SetAlpha(0)
			end
		elseif icon.goal ~= goal then
			icon.goal = goal
			moved = true
		end
	end
	local wide = count > 0 and count * size + (count - 1) * shape.gap + ends * 2 or tray.wide or 1
	if count > 0 then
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
	-- (An empty tray stays while its last icons fade: they hide it once gone.)
	if count == 0 then
		local going = false
		for _, icon in ipairs(tray.all) do going = going or UI.Going(icon) end
		if not going then tray:Hide() end
	end
	tray.count = count
	if turned or (tray.ask and not tray.down) then M.PlaceAsk(tray) end
	-- Yours: the ask button while any of the buffs that matter stands grey.
	if unit == "player" and ns.Ask and not frozen then
		local any = false
		for i = 1, count do
			local icon = tray.icons[i]
			any = any or (not icon.attrs and not icon.leaving and not icon.buff.upkeep and ns.Ask.Matters(icon.buff))
		end
		if any or tray.ask then
			local b = AskButton(tray)
			if any then
				if not b:IsShown() or UI.Going(b) then
					UI.StayIn(b)
					UI.FadeIn(b, MOTION.fade)
				end
				Countdown(b)
			elseif b:IsShown() then
				UI.FadeOut(b, MOTION.fade)
			end
		end
	end
	-- (The run by the shelf may fold onto another line: what you'd offer stands under all of it.)
	if tray.shelf and ns.Offer then ns.Offer.Stand() end
end


local trays = {}     -- unit -> { tray, memory, list, most }
local soon = {}

local function Wanted(unit)
	return T.db.missing and B.Open(unit)
end

-- A worn buff starting to run out fires nothing: it is read again then.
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

-- Your grey ones whose giver walked off stay a moment, fainter (MOTION.linger): a plate blinks out as you turn,
-- and people turn around. One that came goes at once. -> nothing; `t.list` gains them, `t.leaving` names them
local function Linger(t)
	local list, now = t.list, GetTime()
	t.leaving, t.since, t.was = t.leaving or {}, t.since or {}, t.was or {}
	wipe(t.leaving)
	local here = {}
	for _, i in ipairs(list) do
		here[i] = true
		t.since[i] = nil
	end
	-- (A blessing is any paladin's: it came when one more is on you.)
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
	-- (In their places: what you can cast first, then the rest as the list has them.)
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

-- In a fight no aura can be read, but a pet or a weapon is none: yours that say so (`fight`) are looked at again,
-- and the row filled with the rest as it stood. They lead, nearest the shelf.
local function Fight(t)
	local count, changed = #B.LIST, false
	for n, entry in ipairs(R.LIST) do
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
	for n, entry in ipairs(R.LIST) do
		if entry.fight and t.memory[count + n] then table.insert(list, 1, count + n) end
	end
	Fill(t.tray, list, t.most, "player", t.low, t.leaving, true)
end

-- The look at who can reach you runs while anyone could: someone in your group, or a friend you target. Else it
-- rests (your group and your target are told by events, and each reads your row again).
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
	-- What can be clicked on changes only out of a fight; a cell's tray stands at the end of its row of icons, which
	-- can't be told anything in one either.
	if not ns.Free() then
		-- (Asked at every aura of a fight: its key and its job are made once.)
		if not t.job then
			t.key = "missing-" .. unit
			t.job = function() Update(unit) end
		end
		ns.WhenFree(t.key, t.job)
		if unit == "player" and R then Fight(t) end
		return
	end
	-- (A cell of the healing grid has no top edge to stand on: its cells stand close.)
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
	-- (Your row read again: whom an open list names may have come or gone.)
	if unit == "player" and open then Refill() end
	if unit == "player" then Reaching() end
	Recheck()
end

-- UNIT_AURA fires in bursts: read once, on the next frame.
local later = {}   -- unit -> its read on the next frame, made once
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

-- Yours read again soon (an ask went out, or its wait ran out).
function M.Again() Soon("player") end

-- A click on a grey one of yours: whom to ask for it. Never an ask by itself: one slip of the mouse whispers no one.
function M.Press(buff, icon)
	if not icon then
		for _, shown in ipairs(M.Icons("player")) do
			if shown.buff == buff then icon = shown end
		end
	end
	if icon and icon.opens then OpenChoices(icon) end
end

-- A click on the ask button: the lines it would send, to pick from. Its menu shut when open.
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

-- For tests: the ways the ask button offers.
M.Ways = Ways

function M.Apply()
	-- (Yours wear the shelf's look and size: Fill reads them.)
	for unit in pairs(trays) do Update(unit) end
end

-- The foot of yours past bars, while it shows: the ask button under them, else the last of them (Offer.lua).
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

-- Your tray, for what stands beside it (Give.lua).
function M.Tray()
	return trays.player and trays.player.tray
end

-- The slots yours take in the run past the shelf, the ask button's with them.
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
	-- Yours: past the far end of the shelf's first row, running the way it runs.
	local box = ns.Shelf.End()
	local mine = NewTray(box, nil, nil, true)
	ns.Shelf.Beyond(mine, box, ns.Shelf.Shape().out)
	trays.player = { tray = mine, memory = {}, list = {}, low = {} }
	ns.Shelf.OnSide(function()
		ns.Shelf.Beyond(mine, box, ns.Shelf.Shape().out)
		M.From(mine, mine.start or 0)
	end)
	-- A party member's: on their cell's top right, bare.
	local frames = Shy.addons.Frames
	if frames and frames.EachFrame then
		local r = frames:Riser()
		frames:EachFrame(function(_, kind, unit, button)
			if kind ~= "party" then return end
			local tray = NewTray(button, CELL, r)
			tray:SetFrameLevel(button:GetFrameLevel() + 3)   -- over the cell's rim, as the row beside it
			tray:SetPoint("BOTTOMRIGHT", button, "TOPRIGHT", 0, 0)
			trays[unit] = { tray = tray, memory = {}, list = {}, low = {}, most = CELL_MOST, cell = true }
		end)
	end
	-- You took up tanking, or put it down: Thorns matters to you, or not.
	Shy:On("SHY_THREAT_ROLE", function() Soon("player") end)
	-- What you give whom changed: read again.
	Shy:On("SHY_BUFFS_ASSIGN", function() for unit in pairs(trays) do Soon(unit) end end)
	Shy:On("SHY_BUFFS_WISH", function() for unit in pairs(trays) do Soon(unit) end end)
	-- One listener a unit: in a fight the event's own words are kept from us.
	for unit in pairs(trays) do
		local listener = CreateFrame("Frame")
		listener:RegisterUnitEvent("UNIT_AURA", unit)
		listener:SetScript("OnEvent", function() Soon(unit) end)
	end
	local events = CreateFrame("Frame")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(events)
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
	events:RegisterEvent("UNIT_CONNECTION")
	-- Someone you target can give you a buff too. (Targets change all the time: read only when a friend is or was
	-- aimed at.) Going under water or coming up asks about breathing.
	local aimed, was = CreateFrame("Frame"), false
	aimed:RegisterEvent("PLAYER_TARGET_CHANGED")
	aimed:RegisterEvent("MIRROR_TIMER_START")
	aimed:RegisterEvent("MIRROR_TIMER_STOP")
	-- Someone near you of a class that gives buffs: read only when the first of a class comes or the last goes.
	aimed:RegisterEvent("NAME_PLATE_UNIT_ADDED")
	aimed:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
	aimed:RegisterEvent("BAG_UPDATE_DELAYED")   -- (water, food or a healthstone came, or ran out)
	aimed:SetScript("OnEvent", function(_, event, unit)
		if event == "NAME_PLATE_UNIT_ADDED" then
			if not B.Spotted(unit) then return end
		elseif event == "NAME_PLATE_UNIT_REMOVED" then
			if not B.Lost(unit) then return end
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
	-- Who can reach you changes with no word from the game: a look every few seconds while anyone could (Reaching).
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
		if event == "PLAYER_ENTERING_WORLD" then B.Forget() end
		if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
			B.Stale()
			-- A seat may hold someone else now: what was known of it is forgotten.
			for _, t in pairs(trays) do wipe(t.memory) end
		end
		for known in pairs(trays) do Soon(known) end
	end)
end
