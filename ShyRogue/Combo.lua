-- Combo points: angled blades in their slot, as the unit frames and the nameplates show them, with a pulsing halo at
-- full while it stands alone. Lit blades use Shy.Theme.Combo (gold to crimson), not the accent: a rogue's class color
-- is the energy bar's yellow.
-- Docked by ShyDock (Shy.HUD's `docked` callback), the box becomes a slot of five leaning blades instead.

local ADDON, ns = ...
local T = ns.T
local B, UI = Shy.Brand, Shy.UI
local Steel = Shy.Skin.colors

local MEDIA = "Interface\\AddOns\\ShyRogue\\Media\\"
local HALO = { wide = 40, tall = 34 }   -- how far the halo at full reaches past the slot
-- Docked geometry; the numbers must match the Dock* art. The slot is w x h with its texture `slot` past it;
-- `count` blades, each `body` x `tall`, leaning `lean` of their height, `gap` apart, the first at (x, y);
-- blade textures reach `margin` past the blade, the glow `glow`.
local DOCK = {
	w = 112, h = 14, slot = 4,
	count = 5, body = 16, tall = 8, lean = 5 / 7, gap = 3,
	x = 6.986, y = 3,
	margin = 3, canvas = { 28, 14 },
	glow = 6, glowCanvas = { 34, 20 },
	art = MEDIA .. "DockBlade", well = MEDIA .. "DockWell", shadow = MEDIA .. "DockShadow",
	light = MEDIA .. "DockGlow", slotArt = MEDIA .. "DockSlot",
}
T.Blades = DOCK   -- read by ShyDock's preview
local GAIN = 0.35                    -- seconds a blade flashes when its point arrives
local LIGHT = 0.4                    -- strength of a lit blade's glow

local box, halo = nil, nil
local blades, row = {}, nil
local docked = false
local points, maxPoints = 0, 5
local Wake

local function Wanted()
	local db = T.db.combo
	if not db.shown then return false end
	if db.when == "always" then return true end
	if db.when == "combat" then return UnitAffectingCombat("player") end
	return UnitExists("target") and UnitCanAttack("player", "target")
end

local function Size()
	box:SetSize(DOCK.w, DOCK.h)
	halo:SetSize(box:GetWidth() + HALO.wide, box:GetHeight() + HALO.tall)
end

-- (The blades are the box's only make, docked or standing alone: the same angled blades as the frames' and the
-- nameplates', never round pips. Built by BuildBlades; this sizes the box for them.)
local function Build()
	Size()
end

-- Docked art sits at fractional offsets; pixel snapping would make the gaps between blades uneven.
local function Art(layer, sublevel, file)
	local t = row:CreateTexture(nil, layer, nil, sublevel)
	UI.Mipped(t, file)
	t:SetSnapToPixelGrid(false)
	t:SetTexelSnappingBias(0)
	return t
end

-- Each blade is a well, shadow, glow, fill and flash. The slot art fits DOCK.count blades;
-- any other maximum stretches the blades to fill the same width, keeping the gap.
local function BuildBlades()
	local D = DOCK
	if not row then
		row = CreateFrame("Frame", nil, box)
		row:SetAllPoints()
		row:Hide()
		row.slot = Art("BACKGROUND", 0, D.slotArt)
		row.slot:SetPoint("BOTTOMLEFT", -D.slot, -D.slot)
		row.slot:SetSize(D.w + 2 * D.slot, D.h + 2 * D.slot)
		UI.Tint(row.slot, Steel.metal)
	end
	local room = D.count * D.body + (D.count - 1) * D.gap
	local body = (room + D.gap) / maxPoints - D.gap
	local stretch = (body + D.lean * D.tall) / (D.body + D.lean * D.tall)
	for i = 1, maxPoints do
		local b = blades[i]
		if not b then
			b = {}
			b.well = Art("ARTWORK", 0, D.well)
			b.shadow = Art("ARTWORK", 1, D.shadow)
			b.shadow:SetVertexColor(0, 0, 0)
			b.shadow:SetAlpha(0)
			b.glow = Art("ARTWORK", 2, D.light)
			b.glow:SetBlendMode("ADD")
			b.glow:SetAlpha(0)
			b.fill = Art("ARTWORK", 3, D.art)
			b.fill:SetAlpha(0)
			b.flash = Art("OVERLAY", 0, D.art)
			b.flash:SetBlendMode("ADD")
			b.flash:SetAlpha(0)
			blades[i] = b
		end
		local r, g, bl = Shy.Theme.Combo(i, maxPoints)
		local x = D.x + (i - 1) * (body + D.gap)
		for _, t in ipairs({ b.well, b.shadow, b.fill, b.flash }) do
			t:ClearAllPoints()
			t:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", x - D.margin * stretch, D.y - D.margin)
			t:SetSize(D.canvas[1] * stretch, D.canvas[2])
			t:Show()
		end
		b.glow:ClearAllPoints()
		b.glow:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", x - D.glow * stretch, D.y - D.glow)
		b.glow:SetSize(D.glowCanvas[1] * stretch, D.glowCanvas[2])
		b.glow:Show()
		b.well:SetVertexColor(0.05 + r * 0.26, 0.05 + g * 0.26, 0.05 + bl * 0.26)
		b.glow:SetVertexColor(r * LIGHT, g * LIGHT, bl * LIGHT)   -- additive blend: darker means fainter
		b.fill:SetVertexColor(r, g, bl)
	end
	for i = maxPoints + 1, #blades do
		for _, t in pairs(blades[i]) do
			if type(t) == "table" then t:Hide() end
		end
	end
end

local function Paint()
	for i = 1, maxPoints do
		local lit = i <= points
		local b = blades[i]
		if b then
			b.fill:SetAlpha(lit and 1 or 0)
			b.shadow:SetAlpha(lit and 1 or 0)
			b.glow:SetAlpha(lit and 1 or 0)
		end
	end
end

-- The light: a breath at full, a flash on each point that arrives, a pip that pops. It runs only while one of
-- them does (Wake starts it); with nothing to light the box costs nothing a frame.
local function Animate(self, dt)
	local full = points >= maxPoints and maxPoints > 0
	local t = GetTime()
	if docked then
		local busy = full
		local breath = full and (0.7 + 0.3 * math.sin(t * 5)) or 1
		for i, b in ipairs(blades) do
			if b.flashing then
				b.flashing = b.flashing - dt
				if b.flashing <= 0 then b.flashing = nil end
				b.flash:SetAlpha(b.flashing and b.flashing / GAIN or 0)
				busy = true
			end
			-- Short of full the glow stands as Paint left it; only a full row breathes.
			if full and i <= points then b.glow:SetAlpha(breath) end
		end
		return busy
	end
	if full then
		halo:SetAlpha(0.45 + 0.25 * math.sin(t * 5))
		halo:SetVertexColor(Shy.Theme.Combo(maxPoints, maxPoints))
		self.haloLit = true
	elseif self.haloLit ~= false then
		halo:SetAlpha(0)
		self.haloLit = false
	end
	if self.pop then
		self.pop = self.pop - dt * 4
		if self.pop <= 0 then self.pop = nil end
	end
	return full or self.pop ~= nil
end

local Run = Shy.Clocked("combo points: a light fading", function(self, dt)
	if not Animate(self, dt) then self:SetScript("OnUpdate", nil) end
end)

function Wake()
	if box and not box:GetScript("OnUpdate") then box:SetScript("OnUpdate", Run) end
end

local function Update()
	local count = GetComboPoints("player", "target")
	-- Can be a secret value in combat; keep the last count shown.
	if issecretvalue(count) then return end
	local newMax = UnitPowerMax("player", Enum.PowerType.ComboPoints)
	local rebuilt = false
	if not issecretvalue(newMax) and newMax > 0 and newMax ~= maxPoints then
		maxPoints = newMax
		Build()
		if row then BuildBlades() end
		rebuilt = true
	end
	if count > points then
		box.pop = 1
		for i = points + 1, count do
			if blades[i] then blades[i].flashing = GAIN end
		end
	end
	-- Your energy moving is a power event too, many a second: the blades are painted only when they change.
	local changed = rebuilt or count ~= points
	points = count
	if changed then
		Paint()
		Wake()
	end
	Shy.HUD.Update(box)
end

-- Its home while no layout of ours docks it: over the game's bottom bars, in their middle, `seam` over the highest of
-- them, as the game or your layout stands them (any look, the game's own too). A place you gave it wins (Shy.HUD).
-- (settle: seconds for the game to have laid its bars out after what moved them; least: a move any smaller isn't made)
local HOME = { seam = 6, bars = { "bar1", "bar2", "bar3" }, least = 0.5, settle = 0.3 }
local function BarsTop()
	local top
	local originY = select(2, UIParent:GetScaledRect())
	local scale = UIParent:GetEffectiveScale()
	for _, id in ipairs(HOME.bars) do
		local listed = Shy.Bars.Get(id)
		local bar = listed and listed.frame
		local shown = bar and bar:IsVisible()
		if shown and not issecretvalue(shown) then
			local _, bottom, _, height = bar:GetScaledRect()
			if bottom and height and not issecretvalue(bottom) and not issecretvalue(height) then
				local t = (bottom + height - originY) / scale
				top = math.max(top or t, t)
			end
		end
	end
	return top
end
local function Rehome()
	if not box or docked then return end
	local top = BarsTop()
	local point = top and { "BOTTOM", "BOTTOM", 0, top + HOME.seam } or nil
	local was = box.defaultPoint
	if point and was and was[1] == point[1] and was[2] == point[2] and math.abs(was[4] - point[4]) < HOME.least then return end
	if point then Shy.HUD.SetHome(box, point) end
end
ns.ComboRehome = Rehome
function ns.ComboBlades() return blades end   -- (for whoever looks at the box: its tests)

-- Docked in the cockpit or standing alone, the slot and its blades, no panel: one make wherever it stands. Alone it
-- keeps its halo at full.
local function SetDocked(on)
	docked = on and true or false
	halo:SetShown(not docked)
	BuildBlades()
	row:Show()
	Size()
	Paint()
	Wake()
	if not docked then Rehome() end
end

function ns.SetupCombo()
	box = Shy.HUD.Create({
		id = "shyrogue-combo",
		group = "screen",
		title = "Combo points",
		width = 170,
		height = 44,
		point = { "CENTER", "CENTER", 0, -170 },
		shown = Wanted,
		docked = function(_, on) SetDocked(on) end,
	})

	-- The halo goes under the slot, the box's lowest layer, so it needs a frame one level down.
	local under = CreateFrame("Frame", nil, box)
	under:SetAllPoints()
	under:SetFrameLevel(math.max(0, box:GetFrameLevel() - 1))
	halo = under:CreateTexture(nil, "BACKGROUND")
	halo:SetTexture(B.GLOW)
	halo:SetBlendMode("ADD")
	halo:SetPoint("CENTER")
	halo:SetAlpha(0)

	Build()
	SetDocked(false)   -- (the blades in their slot from the start; ShyDock docks it when a layout of ours is in use)
	Paint()   -- Update() skips painting when the first count is secret

	Wake()

	box:EnableMouse(true)
	box:SetScript("OnEnter", function(self) ns.ShowLootTooltip(self) end)
	box:SetScript("OnLeave", function(self) UI.TipHide(self) end)

	local events = CreateFrame("Frame")
	events:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
	events:RegisterUnitEvent("UNIT_MAXPOWER", "player")
	for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do
		events:RegisterEvent(event)
	end
	Shy.Entered(events)
	events:SetScript("OnEvent", Update)
	table.insert(ns.refreshers, Update)
	Update()

	-- The bars laid out again (a layout put on, Edit Mode, the screen's size, the console's): its home with them.
	local homes = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
		homes:RegisterEvent(event)
	end
	Shy.Entered(homes)
	homes:SetScript("OnEvent", function() C_Timer.After(HOME.settle, Rehome) end)
	Shy:On("SHY_CONSOLE", Rehome)
	EventRegistry:RegisterCallback("EditMode.Exit", function() C_Timer.After(HOME.settle, Rehome) end, homes)
	Rehome()
end
