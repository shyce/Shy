-- What you could cast on the friendly player you target, in a row of its own under the one beside the minimap:
-- "Buff Ruth", then what they lack of yours, glimmering in your class's color (a click casts it), then what they
-- have that you could renew, quieter, its frame running out with the time it has left. Only what's of use to them:
-- no Might for a priest, no Intellect for a warrior (GroupBuffs.lua, B.Offers). Read out of a fight only: in one,
-- the row steps aside.

local ADDON, ns = ...
local T, B, M = ns.T, ns.GroupBuffs, ns.Missing
local UI, Slot = Shy.UI, Shy.Slot

local O = {}
ns.Offer = O

local GAP, BELOW, LABEL = 2, 6, 6   -- between icons; under the row above; between the words and the icons
local QUIET = 0.8                   -- one they have: how bright
local FAR = 0.45                    -- one you can't reach them with
local TICK = 1                      -- seconds between looks at the time left and your reach, while it shows
local SETTLE = 0.2                  -- seconds an aura event waits, for the rest of its burst

local tray, label, ticker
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
	local size = tray.size
	icon = CreateFrame("Frame", nil, tray)
	icon:SetSize(size, size)
	icon.picture = icon:CreateTexture(nil, "ARTWORK")
	icon.picture:SetAllPoints()
	icon.picture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	icon.slot = Slot.New(icon, { icon = icon.picture, size = size, hover = false })
	-- One they have: its frame runs out round it with the time left.
	icon.ring = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
	icon.ring:SetAllPoints(icon.picture)
	icon.ring:SetDrawBling(false)
	icon.ring:SetDrawEdge(false)
	icon.ring:SetHideCountdownNumbers(true)
	icon.ring:SetReverse(false)
	Slot.Ring(icon.ring, { color = { Shy.Theme.Accent() }, size = size })
	local words = CreateFrame("Frame", nil, icon)
	words:SetAllPoints()
	words:SetFrameLevel(icon.ring:GetFrameLevel() + 1)
	icon.count = words:CreateFontString(nil, "OVERLAY")
	icon.slot:Count(icon.count)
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
			UI.Glimmer(icon, o.fresh and not far, tray.color)
		end
		if o.ends then icon.count:SetText(Short(o.ends - now)) end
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
	local size = tray.size
	local color = B.Glow()
	tray.color = color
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
			-- What they lack: whole, in your color, glimmering. What they have: quieter, its time running out.
			icon.picture:SetAlpha(o.fresh and 1 or QUIET)
			if o.fresh and color then icon.slot:Mark(color[1], color[2], color[3]) else icon.slot:Mark() end
			UI.Glimmer(icon, o.fresh, color)
			o.ends = o.left and GetTime() + o.left or nil
			if o.ends and o.length then
				icon.ring:SetCooldown(o.ends - o.length, o.length)
				icon.ring:Show()
			else
				icon.ring:Clear()
				icon.ring:Hide()
			end
			icon.count:SetText(Short(o.left))
			icon:ClearAllPoints()
			icon:SetPoint("BOTTOMRIGHT", tray, "BOTTOMRIGHT", -(n - 1) * (size + GAP), 0)
			icon:SetAlpha(1)
			icon:Show()
		elseif icon then
			icon.offer, icon.buff, icon.attrs = nil, nil, nil
			UI.Glimmer(icon, false)
			icon:Hide()
		end
	end
	tray.count = count
	if count > 0 then
		tray:SetSize(count * size + (count - 1) * GAP, size)
		local color = who.class and C_ClassColor.GetClassColor(who.class)
		local name = who.name or ""
		if color then
			local r, g, b = color:GetRGB()
			name = ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), name)
		end
		label:SetText("Buff " .. name)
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
		local name = UnitName(unit)
		local _, class = UnitClass(unit)
		who.name = not issecretvalue(name) and name or nil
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
	local _, size = ns.Shelf.End()
	tray:SetScale(size / tray.size)
	O.Refresh()
end

-- For tests: how many stand, and the icons.
function O.Shown() return tray and tray:IsShown() and tray.count or 0 end
function O.Icons() return tray and tray.icons or {} end
function O.Label() return label and label:GetText() end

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
	local box, size = ns.Shelf.End()
	tray = CreateFrame("Frame", nil, box)
	tray.size, tray.icons = size, {}
	tray:SetSize(1, 1)
	-- Under the row beside the minimap (what you give, then what you lack), its right end on that row's.
	tray:SetPoint("TOPRIGHT", box, "TOPLEFT", -8, -(size + BELOW))
	tray:Hide()
	label = tray:CreateFontString(nil, "OVERLAY")
	label:SetFontObject(UI.NameFont(11))
	label:SetPoint("RIGHT", tray, "LEFT", -LABEL, 0)
	Shy.Theme.Ink(label, UI.colors.text)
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
