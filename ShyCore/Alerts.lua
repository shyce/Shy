-- Shy.Alerts: the three ways the family tells you something in a fight, each made once for every addon.
-- Never louder than the fight: an icon wears one light, the screen's edge one, and an alert's sound waits its turn.
--
-- A sound, from a short set:
--   Alerts.SOUNDS                    { { key, text, kit }, ... }
--   Alerts.Play(key [, quiet])       quiet: an alert's own, left out when any sound of the set played just before
--
-- A light on a spell's own icon: its icon in the cooldown manager, or its button on our action bars (while the bars
-- are ours) where the cooldown manager doesn't show it. A frame, a wash and a sheen across it in your color, our own
-- textures on the button and nothing more. Each thing that lights icons has a lamp, and where two would light one
-- icon the lamp with the lower order does.
--   local lamp = Alerts.Lamp({ order, key = function(spellID) return key end, placed = function(shown) end })
--   lamp.lit[key] = { look = "open" | "stance" | "aggro", note }   or nil: what should light now
--   Alerts.Paint()                   every icon as the lamps now say. placed(shown): the keys lit on an icon
--                                    in view, after each paint
--     open     your color, a sheen crossing it: there to be used
--     stance   gold, still, with a note at its foot: there but for something (the stance it needs)
--     aggro    red: a mob has turned
--
-- The light round the screen (Shy.Edge), once, in your color:
--   Alerts.Pulse() -> shown          false where a light before it holds the edge
--
-- Which spells alert, and when, is AlertRules.lua.

local Shy = Shy
local UI, Slot, B, Theme = Shy.UI, Shy.Slot, Shy.Brand, Shy.Theme

local A = {}
Shy.Alerts = A

---------------------------------------------------------------------------
-- Sounds
---------------------------------------------------------------------------

A.SOUNDS = {
	{ key = "ding", text = "Ding", kit = SOUNDKIT.MAP_PING },
	{ key = "chime", text = "Chime", kit = SOUNDKIT.UI_BNET_TOAST },
	{ key = "bell", text = "Bell", kit = SOUNDKIT.READY_CHECK },
}
local GAP = 1.2              -- seconds an alert's sound waits after any other
local played = -GAP

function A.Play(key, quiet)
	local now = GetTime()
	if quiet and now - played < GAP then return false end
	for _, sound in ipairs(A.SOUNDS) do
		if sound.key == key then
			played = now
			PlaySound(sound.kit, "Master")
			return true
		end
	end
	return false
end

---------------------------------------------------------------------------
-- The light on a button
---------------------------------------------------------------------------

local BUTTON = 45            -- the size the art is drawn for; other icons scale from it
local RIM = 3                -- how far a button's frame overlaps its icon
local SWEEP_TIME, SWEEP_REST = 0.7, 0.5
local LOST = Shy.Theme.THREAT.lost
local VIEWERS = { { name = "EssentialCooldownViewer", size = 50 }, { name = "UtilityCooldownViewer", size = 30 } }

local arts = setmetatable({}, { __mode = "k" })   -- button -> its art
local lamps = {}
local hooked = false

local function Piece(button, layer, sublevel, piece, k)
	local t = button:CreateTexture(nil, layer, nil, sublevel)
	Slot.Follow(t, piece, button)
	t:SetScale(k)
	return t
end

-- Laid for an icon `size` across, again whenever that changes (a bar's buttons resized).
local function Lay(art, button, size)
	if art.size == size then return end
	art.size = size
	local k = size / BUTTON
	art.k = k
	art.glow:SetScale(k)
	art.rim:SetScale(k * 1.4)
	Slot.Follow(art.mask, "mask", button, RIM * k, RIM * k)
	art.wash:ClearAllPoints()
	art.wash:SetPoint("TOPLEFT", button, "TOPLEFT", RIM * k, -RIM * k)
	art.wash:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -RIM * k, RIM * k)
	local inner = size - 2 * RIM * k
	art.sheen:SetSize(inner, inner)
	art.sheen:ClearAllPoints()
	art.sheen:SetPoint("CENTER", button, "CENTER", -inner, 0)
	art.cross:SetOffset(2 * inner, 0)
	art.fade:ClearAllPoints()
	art.fade:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", RIM * k, RIM * k)
	art.fade:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -RIM * k, RIM * k)
	art.fade:SetHeight(size * 0.42)
	art.note:SetFontObject(UI.NameFont(math.max(8, math.floor(size * 0.2 + 0.5)), "OUTLINE"))
	art.note:ClearAllPoints()
	art.note:SetPoint("BOTTOM", button, "BOTTOM", 0, RIM * k + 1)
	art.note:SetWidth(size - 2 * RIM * k)
end

local function Art(button, size)
	local art = arts[button]
	if art then
		Lay(art, button, size)
		return art
	end
	art = {}
	art.glow = Piece(button, "ARTWORK", 6, "glow", 1)
	art.glow:SetBlendMode("ADD")
	art.rim = Piece(button, "OVERLAY", 2, "frame", 1)
	art.mask = button:CreateMaskTexture()
	art.wash = button:CreateTexture(nil, "ARTWORK", nil, 6)
	art.wash:SetColorTexture(1, 1, 1)
	art.wash:SetBlendMode("ADD")
	art.wash:AddMaskTexture(art.mask)
	-- A looping, masked animation: no script runs while it sweeps.
	art.sheen = button:CreateTexture(nil, "ARTWORK", nil, 7)
	art.sheen:SetTexture(B.SHEEN)
	art.sheen:SetBlendMode("ADD")
	art.sheen:SetAlpha(0.55)
	art.sheen:AddMaskTexture(art.mask)
	art.sweep = art.sheen:CreateAnimationGroup()
	art.sweep:SetLooping("REPEAT")
	art.cross = art.sweep:CreateAnimation("Translation")
	art.cross:SetDuration(SWEEP_TIME)
	art.cross:SetEndDelay(SWEEP_REST)
	-- A note (the stance it needs), small, on a fade at the icon's foot.
	art.fade = button:CreateTexture(nil, "OVERLAY", nil, 3)
	art.fade:SetColorTexture(1, 1, 1)
	Shy.Gradient(art.fade, "VERTICAL", 0, 0, 0, UI.UNDER_WORDS, 0, 0, 0, 0)
	art.note = UI.Words(button, UI.NameFont(math.max(8, math.floor(size * 0.2 + 0.5)), "OUTLINE"), nil, { world = true, justify = "CENTER" })
	art.note:SetWordWrap(false)
	Lay(art, button, size)
	art.parts = { art.glow, art.rim, art.wash, art.sheen, art.fade, art.note }
	art.lit = { art.glow, art.rim, art.wash }
	for _, part in ipairs(art.parts) do part:Hide() end
	arts[button] = art
	return art
end

-- A light's colors in the look it wears now.
local function Tint(art)
	local look = art.look
	if not look then return end
	local r, g, b
	if look == "aggro" then
		r, g, b = LOST[1], LOST[2], LOST[3]
	elseif look == "stance" then
		local c = UI.colors.alert
		r, g, b = c[1], c[2], c[3]
	else
		r, g, b = Theme.Accent()
	end
	art.glow:SetVertexColor(r, g, b, look == "stance" and 0.45 or 0.9)
	art.rim:SetVertexColor(r, g, b)
	art.wash:SetVertexColor(r, g, b, look == "stance" and 0 or 0.14)
	art.note:SetTextColor(r, g, b)
end

-- Lights a button in a look, or (nil) puts it out.
local function Paint(button, size, light)
	local art = light and Art(button, size) or arts[button]
	if not art then return end
	local look, note = light and light.look, light and light.note
	if art.look == look and art.noted == note then return end
	art.look, art.noted = look, note
	if not look then
		for _, part in ipairs(art.parts) do part:Hide() end
		art.sweep:Stop()
		return
	end
	Tint(art)
	for _, part in ipairs(art.lit) do part:Show() end
	local moving = look ~= "stance"
	art.sheen:SetShown(moving)
	if moving then art.sweep:Play() else art.sweep:Stop() end
	art.note:SetText(note or "")
	art.note:SetShown(note ~= nil)
	art.fade:SetShown(note ~= nil)
end

-- What lights an icon holding either of two spells (the one it shows, the one it is): the first lamp that has
-- a light for it. onBar: an action button, which a lamp lights only when no icon in view wears the light.
local function Pick(a, b, onBar)
	for _, lamp in ipairs(lamps) do
		local key = a ~= nil and lamp.key(a) or nil
		if key == nil and b ~= nil then key = lamp.key(b) end
		local light = key ~= nil and lamp.lit[key] or nil
		if light and not (onBar and lamp.shown[key]) then return light, lamp, key end
	end
end

-- The cooldown viewers' icons, once Blizzard_CooldownViewer has loaded. Their icons are pooled: whatever an
-- icon held at the last look, it is asked again.
local function Items()
	if not C_AddOns.IsAddOnLoaded("Blizzard_CooldownViewer") then return end
	for _, v in ipairs(VIEWERS) do
		local viewer = _G[v.name]
		if viewer and viewer.itemFramePool then
			Shy.Scriptless(viewer)
			for item in viewer.itemFramePool:EnumerateActive() do
				if not issecretvalue(item) then
					-- CooldownViewer items are shown with secret aura booleans in combat and must never carry script handlers.
					Shy.Scriptless(item)
					local ok, shown = pcall(item.GetSpellID, item)
					if not ok or issecretvalue(shown) then shown = nil end
					local base = item:GetBaseSpellID()
					if issecretvalue(base) then base = nil end
					local light, lamp, key = Pick(shown, base, false)
					Paint(item, v.size, light)
					local visible = light and item:IsVisible()
					if visible and not issecretvalue(visible) then lamp.shown[key] = true end
				end
			end
		end
	end
end

local function ButtonSpell(cell)
	local action = Shy.Bars.Slot(cell)
	if action == nil then return end
	local kind, id, sub = GetActionInfo(action)
	if not canaccessvalue(kind, id, sub) then return end
	if kind == "spell" or (kind == "macro" and sub == "spell") then return id end
end

-- How wide one of our buttons stands now (never secret: they're ours).
local function Wide(button)
	local wide = button:GetWidth()
	if issecretvalue(wide) or not wide or wide <= 0 then return BUTTON end
	return wide
end

-- Action buttons are lit only while the bars are ours (Shy.Bars.Provided): the game's own are left as it draws them.
function A.Paint()
	for _, lamp in ipairs(lamps) do wipe(lamp.shown) end
	Items()
	local ours = Shy.Bars.Provided() ~= nil
	for _, bar in ipairs(Shy.Bars.List()) do
		if ours and bar.kind == "action" and bar.frame then
			for _, cell in ipairs(bar.cells) do
				local button = cell.button
				local id = ButtonSpell(cell)
				local light, lamp, key
				if id ~= nil then light, lamp, key = Pick(id, nil, true) end
				Paint(button, Wide(button), light)
				if light and button:IsVisible() then lamp.shown[key] = true end
			end
		end
	end
	for _, lamp in ipairs(lamps) do
		if lamp.placed then lamp.placed(lamp.shown) end
	end
end

local function Later() C_Timer.After(0, A.Paint) end

-- The viewer hands its icons out again: light them as they now are, next frame.
local function Hook()
	if hooked or not C_AddOns.IsAddOnLoaded("Blizzard_CooldownViewer") then return end
	hooked = true
	for _, v in ipairs(VIEWERS) do
		local viewer = _G[v.name]
		if viewer then
			Shy.Scriptless(viewer)
			hooksecurefunc(viewer, "RefreshData", Later)
		end
	end
end

local watcher
function A.Lamp(opts)
	local lamp = { order = opts.order or 50, key = opts.key, placed = opts.placed, lit = {}, shown = {} }
	local at = #lamps + 1
	for i, other in ipairs(lamps) do
		if lamp.order < other.order then
			at = i
			break
		end
	end
	table.insert(lamps, at, lamp)
	if not watcher then
		watcher = CreateFrame("Frame")
		watcher:RegisterEvent("ADDON_LOADED")
		watcher:SetScript("OnEvent", function(_, _, name)
			if name == "Blizzard_CooldownViewer" then Hook() end
		end)
		-- Your color moved: a light in sight takes it now, one out of sight as it comes into sight. Nothing else
		-- changed: what is lit stays lit.
		Shy:On("SHY_THEME", function()
			for button, art in pairs(arts) do
				if art.look and not Shy.WhenSeen(button, art, Tint) then Tint(art) end
			end
		end)
	end
	Hook()
	return lamp
end

---------------------------------------------------------------------------
-- The screen's edge
---------------------------------------------------------------------------

local PULSE = 0.9            -- seconds the edge takes to come up and go
local ORDER = 20             -- after a class's own light
local edge, since = nil, 0

local function Glow(_, dt)
	since = since + dt
	if since >= PULSE then
		edge.Shown(false)
		return
	end
	local a = math.sin(math.pi * since / PULSE)
	edge.Strength(a * 0.7, a, a * 0.5)
end

function A.Pulse()
	if not edge then
		edge = Shy.Edge.New(ORDER)
		edge.Setup(Shy.Clocked("alerts: the screen's edge", Glow))
	end
	if edge.Up() then return true end
	since = 0
	edge.Color(Theme.Accent())
	edge.Gate(1)
	edge.Strength(0, 0, 0)
	return edge.Shown(true)
end
