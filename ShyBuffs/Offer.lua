-- What you can cast on your friendly target, in a row under the one by the minimap. Only buffs that help them
-- (GroupBuffs.lua, B.Offers). Only read out of combat. In combat the row hides.

local ADDON, ns = ...
local T, B, M = ns.T, ns.GroupBuffs, ns.Missing
local UI, Slot, K, Theme = Shy.UI, Shy.Slot, ns.Kit, Shy.Theme

local O = {}
ns.Offer = O

local BELOW, LABEL = 6, 6          -- gap under the row above; gap between the label and the icons
local OVER = 15                     -- in bars mode: the label's line above the column
local SHADE = 3                     -- how far the shadow under the label reaches past its letters
local QUIET = 0.8                   -- alpha of a buff they already have
local FAR = 0.45                    -- alpha when they're out of range
local TICK = 1                      -- seconds between checks of time left and range, while shown
local SETTLE = 0.2                  -- seconds an aura event waits, so a burst counts once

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
	local wish = ns.Wish and o.kind and ns.Wish.Of("target")
	if wish and wish[1] == o.kind then lines[#lines + 1] = ("%s would like this one."):format(name) end
	if o.replaces then
		lines[#lines + 1] = ("It takes the place of your %s on them."):format(B.Name(B.BLESSINGS[o.replaces].spells[1]) or "blessing")
	end
	if icon.far then lines[#lines + 1] = "Out of range." end
	return { title = o.spell, sub = sub, text = #lines > 0 and table.concat(lines, "\n") or nil,
		hints = { { "left", o.fresh and ("Cast it on " .. name) or "Renew it" } } }
end
O.TipOf = TipOf   -- for tests

local function ShowTip(icon)
	local content = TipOf(icon)
	if content then Shy.Hover.Show(icon, content, { keep = false }) end
end

local function Icon(n)
	local icon = tray.icons[n]
	if icon then return icon end
	icon = K.Entry(tray)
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
	-- Horizontal: wraps where the space past the shelf ends, like the row above, by each icon's width.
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
		local color = who.class and Shy.ClassColor(who.class)
		local name = who.name or ""
		if color then
			local r, g, b = color:GetRGB()
			name = ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), name)
		end
		label:SetText("Buff " .. name)
		-- A soft shadow under the label, sized to its capital letters, so it reads over anything behind it.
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
	if ns.Shelf.AskChanged then ns.Shelf.AskChanged() end
end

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

-- Puts the label above (or below when wrapping up) the row, from its near end. Cut to `room` so it never runs into what's beside it.
local function Over(right, room, up)
	if up then
		label:SetPoint(right and "TOPLEFT" or "TOPRIGHT", tray, right and "BOTTOMLEFT" or "BOTTOMRIGHT", 0, -3)
	else
		label:SetPoint(right and "BOTTOMLEFT" or "BOTTOMRIGHT", tray, right and "TOPLEFT" or "TOPRIGHT", 0, 3)
	end
	label:SetJustifyH(right and "LEFT" or "RIGHT")
	local wide = label:GetUnboundedStringWidth()
	label:SetWidth(room and wide > room and room or 0)
end

-- Lines the row up under (or over when wrapping up) the missing buffs row, on as many lines as that one wraps to.
function O.Stand()
	if not tray then return end
	local shape = ns.Shelf.Shape()
	local right = ns.Shelf.AskSide() == "RIGHT"
	local up = ns.Shelf.AskWrap() == "UP"
	label:ClearAllPoints()
	if shape.down then
		local over = M.Foot() or (ns.Give and ns.Give.Foot())
		if over then
			ns.Shelf.After(tray, over, BELOW + OVER)
		else
			ns.Shelf.AskAnchor(tray, OVER)
		end
		Over(right, nil, up)
		return
	end
	local row = shape.size + (shape.kind == "pill" and 2 * K.PILL_PAD or 0)
	local _, room, _, down = ns.Shelf.Fold()
	local lines = ns.Shelf.Lines((ns.Give and ns.Give.Slots() or 0) + M.Slots())
	local y = row + (lines - 1) * down + BELOW
	label:SetWidth(0)
	if room and (tray.long or 0) + LABEL + label:GetUnboundedStringWidth() > room then
		ns.Shelf.AskAnchor(tray, y + OVER)
		Over(right, room, up)
		return
	end
	ns.Shelf.AskAnchor(tray, y)
	-- Centered on the icons by the middle of the capital letters, not the line's box.
	local top, foot = Theme.Capitals(label)
	local upShift = top and (top + foot) / 2 - label:GetStringHeight() / 2 or 0
	if right then
		label:SetPoint("LEFT", tray, "RIGHT", LABEL, upShift)
	else
		label:SetPoint("RIGHT", tray, "LEFT", -LABEL, upShift)
	end
end

-- For tests: how many show, and the icons.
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
	box = ns.Shelf.AskEnd()
	tray = CreateFrame("Frame", nil, box)
	tray.icons = {}
	tray:SetSize(1, 1)
	tray:Hide()
	-- Text over the game world: outlined so it reads on any background.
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
		-- Entering combat: the row hides at once, since its buttons can't change in combat.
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
