-- Shy.Alerts: the three ways an addon can alert you in combat. Which spells alert, and when, is in AlertRules.lua.
--
-- Sounds:
--   Alerts.SOUNDS                    { { key, text, kit }, ... }
--   Alerts.Play(key [, quiet]) -> played   quiet: skipped when another of these sounds played in the last GAP seconds
--
-- A light on a spell's icon in the cooldown manager. If it isn't visible there, its button on our action bars is lit
-- instead. Blizzard's action buttons are never lit. Each addon that lights icons makes a lamp. When two lamps want the
-- same icon, the one with the lower order gets it.
--   local lamp = Alerts.Lamp({ order = 50, key = function(spellID) return key end, placed = function(shown) end })
--       key       turns a spell ID into the lamp's key for it, nil if it isn't one of the lamp's spells
--       placed    optional: runs after each paint. shown[key] = true for each lit icon that is visible.
--   lamp.lit[key] = { look = "open" | "stance" | "aggro", note = text }   or nil for no light. Then call Paint.
--       open     accent color, with a moving shine: you can use it
--       stance   gold and still, with the note at the bottom: you'd need something first, such as another stance
--       aggro    red: a mob has turned away from you
--   Alerts.Paint()                   updates every icon
--
-- One pulse of light around the screen's edge (Shy.Edge), in the accent color:
--   Alerts.Pulse() -> shown          false when a more important light is using the edge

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
local GAP = 1.2              -- seconds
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

local BUTTON = 45            -- the button size the art is drawn for
local RIM = 3                -- how far a button's border overlaps its icon, at that size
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

-- Sizes the art for an icon of this size. Does nothing if the size is the same as last time.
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
	-- The moving shine is an animation, so it needs no script.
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
	-- A dark gradient behind the note.
	art.fade = button:CreateTexture(nil, "OVERLAY", nil, 3)
	art.fade:SetColorTexture(1, 1, 1)
	Shy.Gradient(art.fade, "VERTICAL", 0, 0, 0, UI.UNDER_WORDS, 0, 0, 0, 0)
	art.note = UI.Words(button, UI.NameFont(math.max(8, math.floor(size * 0.2 + 0.5)), "OUTLINE"), nil, { world = true, justify = "CENTER" })
	art.note:SetWordWrap(false)
	Lay(art, button, size)
	art.parts = { art.glow, art.rim, art.wash, art.sheen, art.fade, art.note }
	art.lit = { art.glow, art.rim, art.wash }
	-- A gradient runs across the whole bar, as on its slots.
	for _, part in ipairs(art.lit) do Theme.Along(part, button:GetParent()) end
	for _, part in ipairs(art.parts) do part:Hide() end
	arts[button] = art
	return art
end

local function Tint(art)
	local look = art.look
	if not look then return end
	if look == "open" then
		-- Tinted through the theme, so it follows a gradient.
		Theme.Tint(art.glow, Theme.Accent, 0.9)
		Theme.Tint(art.rim, Theme.Accent, 1)
		Theme.Tint(art.wash, Theme.Accent, 0.14)
		Theme.Ink(art.note, Theme.Accent)
		return
	end
	local r, g, b
	if look == "aggro" then
		r, g, b = LOST[1], LOST[2], LOST[3]
	else
		local c = UI.colors.alert
		r, g, b = c[1], c[2], c[3]
	end
	art.glow:SetVertexColor(r, g, b, look == "stance" and 0.45 or 0.9)
	art.rim:SetVertexColor(r, g, b)
	art.wash:SetVertexColor(r, g, b, look == "stance" and 0 or 0.14)
	art.note:SetTextColor(r, g, b)
end

-- light: an entry of lamp.lit. nil removes the light.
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

-- The first lamp with a light for this icon: returns the light, the lamp and the lamp's key, or nil. a, b: the spell the
-- icon shows and its base spell. onBar: skip lights that are already visible somewhere else.
local function Pick(a, b, onBar)
	for _, lamp in ipairs(lamps) do
		local key = a ~= nil and lamp.key(a) or nil
		if key == nil and b ~= nil then key = lamp.key(b) end
		local light = key ~= nil and lamp.lit[key] or nil
		if light and not (onBar and lamp.shown[key]) then return light, lamp, key end
	end
end

-- Paints the cooldown manager's icons. They're pooled, so each may show another spell than last time.
local function Items()
	if not C_AddOns.IsAddOnLoaded("Blizzard_CooldownViewer") then return end
	for _, v in ipairs(VIEWERS) do
		local viewer = _G[v.name]
		if viewer and viewer.itemFramePool then
			Shy.Scriptless(viewer)
			for item in viewer.itemFramePool:EnumerateActive() do
				if not issecretvalue(item) then
					-- The game shows and hides these with secret values in combat, so they must never get a script.
					Shy.Scriptless(item)
					local ok, shown = pcall(item.GetSpellID, item)
					if not ok or issecretvalue(shown) then shown = nil end
					local base = item:GetBaseSpellID()
					if issecretvalue(base) then base = nil end
					local light, lamp, key = Pick(shown, base, false)
					Paint(item, v.size, light)
					local visible = light and item:IsVisible()
					if not issecretvalue(visible) and visible then lamp.shown[key] = true end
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

local function Wide(button)
	local wide = button:GetWidth()
	if issecretvalue(wide) or not wide or wide <= 0 then return BUTTON end
	return wide
end

-- Action buttons are lit only when they're ours (Shy.Bars.Provided).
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

-- RefreshData reassigns the icons.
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
		-- Recolors the lights. WhenSeen returns true for a hidden button, and recolors it when it shows.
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

local PULSE = 0.9            -- seconds
local ORDER = 20             -- less important than a class addon's light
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
