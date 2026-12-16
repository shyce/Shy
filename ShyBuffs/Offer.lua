-- What you could cast on the friendly player you target, in a row of its own under the one beside the minimap:
-- "Buff Ruth Ashby", then what they lack of yours, glimmering in your class's color (a click casts it), then what they
-- have that you could renew, quieter, its frame running out with the time it has left. Only what's of use to them:
-- no Might for a priest, no Intellect for a warrior (GroupBuffs.lua, B.Offers). Read out of a fight only: in one,
-- the row steps aside.

local ADDON, ns = ...
local T, B, M = ns.T, ns.GroupBuffs, ns.Missing
local UI, Slot, K, Theme = Shy.UI, Shy.Slot, ns.Kit, Shy.Theme

local O = {}
ns.Offer = O

local BELOW, LABEL = 6, 6          -- under the row above; between the words and the icons
local OVER = 15                     -- past bars: the words' line over the column
local SHADE = 3                     -- how far the shade under the words stands clear of their ink
local QUIET = 0.8                   -- one they have: how bright
local FAR = 0.45                    -- one you can't reach them with
local TICK = 1                      -- seconds between looks at the time left and your reach, while it shows
local SETTLE = 0.2                  -- seconds an aura event waits, for the rest of its burst

local tray, label, shade, ticker, box
local offers = {}
local who = { name = nil, class = nil }

-- Time left as it fits on an icon: "40m", "45s".
local function Short(left)
	if not left then return "" end
	if left >= 3600 then return ("%dh"):format(math.floor(left / 3600)) end
	if left >= 60 then return ("%dm"):format(math.floor(left / 60)) end
	return ("%ds"):format(math.max(0, math.floor(left)))
end

-- Time left in words: "40 min", "45 s".
local function Long(left)
	if left >= 60 then return ("%d min"):format(math.floor(left / 60)) end
	return ("%d s"):format(math.max(0, math.floor(left)))
end

-- An icon's hover: what it is, for whom, and what a click does.
local function TipOf(icon)
	local o = icon.offer
	if not o then return nil end
	local name = who.name or "them"
	local sub, lines = nil, {}
	if o.fresh then
		sub = "For " .. name
	else
		local left = o.ends and (" · %s left"):format(Long(o.ends - GetTime())) or ""
		sub = (o.mine and "Yours on %s" or "%s has it"):format(name) .. left
	end
	local text = C_Spell.GetSpellDescription(o.id)
	if issecretvalue(text) or text == "" then text = nil end
	lines[#lines + 1] = text
	-- (What they said they'd like: the first they named.)
	local wish = ns.Wish and o.kind and ns.Wish.Of("target")
	if wish and wish[1] == o.kind then lines[#lines + 1] = ("%s would like this one."):format(name) end
	if o.replaces then
		lines[#lines + 1] = ("It takes the place of your %s on them."):format(B.Name(B.BLESSINGS[o.replaces].spells[1]) or "blessing")
	end
	if icon.far then lines[#lines + 1] = "Out of your reach." end
	return { title = o.spell, sub = sub, text = #lines > 0 and table.concat(lines, "\n") or nil,
		hints = { { "left", o.fresh and ("Cast it on " .. name) or "Renew it" } } }
end
O.TipOf = TipOf   -- (for tests)

local function ShowTip(icon)
	local content = TipOf(icon)
	if content then Shy.Hover.Show(icon, content, { keep = false }) end
end

local function Icon(n)
	local icon = tray.icons[n]
	if icon then return icon end
	icon = K.Entry(tray)
	-- One they have: its frame runs out round it with the time left (a bar's fill does, past bars).
	icon.ring = CreateFrame("Cooldown", nil, icon.cell, "CooldownFrameTemplate")
	icon.ring:SetAllPoints(icon.picture)
	icon.ring:SetDrawBling(false)
	icon.ring:SetDrawEdge(false)
	icon.ring:SetHideCountdownNumbers(true)
	icon.ring:SetReverse(false)
	Slot.Ring(icon.ring, { color = { Shy.Theme.Accent() } })
	icon:EnableMouse(true)
	icon:HookScript("OnEnter", ShowTip)
	icon:HookScript("OnLeave", function(self) Shy.Hover.Hide(self) end)
	M.Hot(icon)
	tray.icons[n] = icon
	return icon
end

-- How far each stands, and the time left on what they have: looked at each second while the row shows.
local function Tick()
	local now = GetTime()
	for n = 1, tray.count or 0 do
		local icon = tray.icons[n]
		local o = icon.offer
		local reach = C_Spell.IsSpellInRange(o.spell, "target")
		local far = not issecretvalue(reach) and reach == false
		if icon.far ~= far then
			icon.far = far
			icon:SetAlpha(far and FAR or 1)
			UI.Glimmer(icon.cell, o.fresh and not far, tray.color)
		end
		if o.ends then
			local left = o.ends - now
			K.Say(icon, o.spell, Short(left), true, o.fresh and 1 or QUIET)
			K.Run(icon, o.length and math.max(0, left / o.length) or 1)
		end
	end
end

local function Stop()
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
end

local function Fill()
	local count = #offers
	local shape, scale = ns.Shelf.Shape()
	tray:SetScale(scale)
	local color = B.Glow()
	tray.color = color
	-- (Across, it folds where the room past the shelf ends, as the run over it does: by each one's own width.)
	local _, room, _, down = ns.Shelf.Fold()
	local at, tall, line, long = 0, 0, 0, 0
	for n = 1, math.max(count, #tray.icons) do
		local icon = n <= count and Icon(n) or tray.icons[n]
		if n <= count then
			local o = offers[n]
			icon.offer, icon.buff, icon.unit, icon.far = o, o.buff, "target", nil
			M.Attrs(icon, o.spell, "target")
			local picture = C_Spell.GetSpellTexture(o.id)
			if icon.shows ~= picture then
				icon.shows = picture
				icon.picture:SetTexture(picture)
			end
			icon.name = o.spell or ""
			K.Shape(icon, shape)
			-- What they lack: whole, in your color, glimmering, its bar empty. What they have: quieter, its time
			-- running out round it, or down its bar.
			icon.picture:SetAlpha(o.fresh and 1 or QUIET)
			if o.fresh and color then K.Mark(icon, color[1], color[2], color[3]) else K.Mark(icon) end
			UI.Glimmer(icon.cell, o.fresh, color)
			o.ends = o.left and GetTime() + o.left or nil
			if o.ends and o.length and not shape.down then
				icon.ring:SetCooldown(o.ends - o.length, o.length)
				icon.ring:Show()
			else
				icon.ring:Clear()
				icon.ring:Hide()
			end
			K.Say(icon, icon.name, Short(o.left), true, o.fresh and 1 or QUIET)
			K.Run(icon, o.left and o.length and math.max(0, o.left / o.length) or 0)
			if shape.down then
				ns.Shelf.Seat(icon, tray, at)
				at = at + icon.height + shape.gap
				tall = math.max(tall, icon.width)
			else
				if room and at > 0 and at + icon.width > room then
					line, at = line + 1, 0
				end
				ns.Shelf.Place(icon, tray, at, line * down)
				at = at + icon.width + shape.gap
				long = math.max(long, at - shape.gap)
				tall = math.max(tall, icon.height)
			end
			icon:SetAlpha(1)
			icon:Show()
		elseif icon then
			icon.offer, icon.buff, icon.attrs = nil, nil, nil
			UI.Glimmer(icon.cell, false)
			icon:Hide()
		end
	end
	tray.count = count
	tray.long = long
	if count > 0 then
		if shape.down then tray:SetSize(tall, at - shape.gap) else tray:SetSize(long, tall + line * down) end
		local color = who.class and C_ClassColor.GetClassColor(who.class)
		local name = who.name or ""
		if color then
			local r, g, b = color:GetRGB()
			name = ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), name)
		end
		label:SetText("Buff " .. name)
		-- A soft shade under the words, laid by their capitals' ink, so they read over anything behind.
		local top, foot = Theme.Capitals(label)
		top, foot = top or 2, foot or label:GetStringHeight()
		local gap = SHADE + UI.WORD_SHADE.fade / 2
		shade:ClearAllPoints()
		shade:SetPoint("TOPLEFT", label, "TOPLEFT", -gap, -(top - gap))
		shade:SetPoint("BOTTOMRIGHT", label, "TOPRIGHT", gap, -(foot + gap))
		O.Stand()
		tray:Show()
		Tick()
		if not ticker then ticker = C_Timer.NewTicker(TICK, Shy.Clocked("ShyBuffs: buffs for your target", Tick)) end
	else
		tray:Hide()
		Stop()
	end
end

-- Read anew: who you target, and what you could give them.
function O.Refresh()
	if not tray then return end
	local unit = T.db.offer and T.db.missing and ns.Free() and B.Aimed() or nil
	if unit then
		local _, class = UnitClass(unit)
		who.name = B.FullName(unit)
		who.class = not issecretvalue(class) and class or nil
		B.Offers(unit, offers)
		if ns.Wish then ns.Wish.Target(unit) end
	else
		wipe(offers)
	end
	Fill()
end

function O.Apply()
	if not tray then return end
	O.Refresh()
end

-- The words over the row, from its near end: past bars, and where the room past the shelf ends before their end.
-- Cut to that room, so they never run on into what stands there.
local function Over(right, room)
	label:SetPoint(right and "BOTTOMLEFT" or "BOTTOMRIGHT", tray, right and "TOPLEFT" or "TOPRIGHT", 0, 3)
	label:SetJustifyH(right and "LEFT" or "RIGHT")
	local wide = label:GetUnboundedStringWidth()
	label:SetWidth(room and wide > room and room or 0)
end

-- Under the run beside the buffs (what you give, then what you lack), on as many lines as that folds onto, its near
-- end on that run's, the words past its far end while they fit there, else over it. Past bars: down the column under
-- them, the words over it.
function O.Stand()
	if not tray then return end
	local shape = ns.Shelf.Shape()
	local right = ns.Shelf.Side() == "RIGHT"
	label:ClearAllPoints()
	if shape.down then
		local over = M.Foot() or (ns.Give and ns.Give.Foot())
		if over then
			ns.Shelf.After(tray, over, BELOW + OVER)
		else
			ns.Shelf.Beyond(tray, box, shape.out, -OVER)
		end
		Over(right)
		return
	end
	local row = shape.size + (shape.kind == "pill" and 2 * K.PILL_PAD or 0)
	local _, room, _, down = ns.Shelf.Fold()
	local lines = ns.Shelf.Lines((ns.Give and ns.Give.Slots() or 0) + M.Slots())
	local y = row + (lines - 1) * down + BELOW
	label:SetWidth(0)
	if room and (tray.long or 0) + LABEL + label:GetUnboundedStringWidth() > room then
		ns.Shelf.Beyond(tray, box, shape.out, -(y + OVER))
		Over(right, room)
		return
	end
	ns.Shelf.Beyond(tray, box, shape.out, -y)
	-- (Level with the icons by the middle of the capitals' ink, not of the line's box.)
	local top, foot = Theme.Capitals(label)
	local up = top and (top + foot) / 2 - label:GetStringHeight() / 2 or 0
	if right then
		label:SetPoint("LEFT", tray, "RIGHT", LABEL, up)
	else
		label:SetPoint("RIGHT", tray, "LEFT", -LABEL, up)
	end
end

-- For tests: how many stand, and the icons.
function O.Shown() return tray and tray:IsShown() and tray.count or 0 end
function O.Icons() return tray and tray.icons or {} end
function O.Label() return label and label:GetText() end
function O.Words() return label end

local pending
local function Soon()
	if pending then return end
	pending = true
	C_Timer.After(SETTLE, function()
		pending = false
		O.Refresh()
	end)
end

function O.Start()
	box = ns.Shelf.End()
	tray = CreateFrame("Frame", nil, box)
	tray.icons = {}
	tray:SetSize(1, 1)
	tray:Hide()
	-- (Words over the world: outlined, so they read on any ground.)
	label = UI.Words(tray, UI.NameFont(10, "OUTLINE"), UI.colors.text, { world = true })
	shade = UI.WordShade(tray)
	O.Stand()
	ns.Shelf.OnSide(function()
		O.Stand()
		O.Refresh()
	end)
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_TARGET_CHANGED")
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterUnitEvent("UNIT_AURA", "target")
	events:RegisterUnitEvent("UNIT_LEVEL", "target")
	events:SetScript("OnEvent", function(_, event)
		-- (A fight: the row steps aside at once, its buttons can't change in one.)
		if event == "PLAYER_REGEN_DISABLED" then
			wipe(offers)
			Fill()
			return
		end
		if event == "PLAYER_TARGET_CHANGED" then
			O.Refresh()
			return
		end
		Soon()
	end)
	Shy:On("SHY_SPELLS", Soon)
	Shy:On("SHY_THREAT_ROLE", Soon)
	Shy:On("SHY_BUFFS_WISH", Soon)
end
