-- The swing timer: a bar for each weapon, with the weapon's icon.
--
-- In our cooldown manager (the "cockpit", drawn on its plate) it shares one row with the cast bar. The row is open only
-- while you swing or cast, and a cast takes it over. With two weapons the bars mirror each other. A shot or a wand uses
-- one bar. Taken out of the cooldown manager (Pieces.lua), it's a box you place yourself, without icons.
--
-- The plate grows when the row opens, and the stance and totem bars under it are protected, so they can't move in
-- combat. If one of them shows when a fight starts, the row opens right then and stays open until the fight ends.
-- Layout.lua plans the row from W.Wanted, W.Hands and W.HeldEmpty. Call Changed when one of them changes.
--
-- Bar colors, first match wins: red out of range, gold with a next-swing ability queued, the weapon's enchant (poison,
-- oil, stone), white. An addon can add colors and art with T:AddSwingModule.
--
-- Swings come from PLAYER_SWING, which needs the showSwingTimer CVar on. The game then shows its swing bars too, so they
-- are faded, and Edit Mode's Swing Timer checkbox is turned off. Your values are given back when the timer is off.

local ADDON, ns = ...
local T = ns.T
local Skin, Theme, UI, HUD = Shy.Skin, Shy.Theme, Shy.UI, Shy.HUD

local W = {}
ns.Swing = W

local ID = "shydock-swing"

local MAIN, OFF, RANGED = Enum.PlayerSwingType.MainHand, Enum.PlayerSwingType.OffHand, Enum.PlayerSwingType.Ranged
local FRAME = 2           -- how far a bar's frame extends outside it
local OUT = { least = { 80, 6 }, most = { 640, 40 } }   -- taken out: least and most width and height
local BETWEEN = 7         -- taken out: gap between the two bars, or 3 between their frames
local RANGE_EVERY = 0.25  -- seconds between checks of the target's range and the queued ability
local HOLD = 0.35         -- seconds the row stays open after you stop, the same as after a cast
local ATTACK = 6603       -- the Auto Attack spell. Its icon is used for bare hands.
local REPEATS = { 75, 5019 }   -- Auto Shot, and Shoot with a wand
local CROP = 0.08       -- cuts off the dark edge of an icon
local CVAR = "showSwingTimer"
local SHOWN_IN_EDIT_MODE = Enum.EditModeAccountSetting.ShowSwingTimer
local NATIVE = { "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame" }
local EVENTS = { "PLAYER_SWING", "PLAYER_SWING_RANGE_UPDATE", "PLAYER_TARGET_CHANGED", "WEAPON_SLOT_CHANGED",
	"PLAYER_ENTERING_WORLD", "UNIT_ATTACK_SPEED", "EDIT_MODE_LAYOUTS_UPDATED", "WEAPON_ENCHANT_CHANGED",
	"PLAYER_EQUIPMENT_CHANGED", "UPDATE_SHAPESHIFT_FORM" }
-- Always registered. They tell when you start and stop attacking.
local STATE_EVENTS = { "PLAYER_ENTER_COMBAT", "PLAYER_LEAVE_COMBAT", "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }
local HAND = { [MAIN] = Enum.WeaponSlot.MainHand, [OFF] = Enum.WeaponSlot.OffHand }
-- The protected bars under the plate.
local PINNED = { "StanceBar", "PossessActionBar", "MultiCastActionBarFrame" }

-- Bar colors by temporary weapon enchant. The keys are the values in Coatings.lua. The colors don't follow the theme,
-- and stay clear of the white, red and gold the bar already uses.
local SCHOOL = Theme.SCHOOL
local STEEL = { 0.62, 0.80, 1.00 }
local WIND = { 0.62, 0.96, 0.92 }
local MANA = { 0.42, 0.56, 1.00 }
local OTHER = { 0.80, 0.78, 0.92 }
local COAT = {
	-- Sharpening stones and weightstones
	sharpened = STEEL, weighted = STEEL, critical = STEEL, hit = STEEL, attackpowervsundead = STEEL,
	striking = STEEL, precision = STEEL, accuracy = STEEL, quickening = STEEL,
	-- Shaman weapon enchants and other elemental ones
	flametongue = SCHOOL[4], flametonguetotem = SCHOOL[4], flame = SCHOOL[4], baleflame = SCHOOL[4], firestone = SCHOOL[4],
	frostbrand = SCHOOL[16], frost = SCHOOL[16], balefrost = SCHOOL[16], chillknife = SCHOOL[16], iceknife = SCHOOL[16],
	frostoil = SCHOOL[16],
	windfury = WIND, windfurytotem = WIND, windwrath = WIND, wildstrikes = WIND, spark = WIND,
	rockbiter = { 0.82, 0.64, 0.44 },   -- earth
	earthlivingweapon = SCHOOL[8],
	shadowoil = SCHOOL[32], spellstone = SCHOOL[32],
	-- Caster oils
	wizardoil = SCHOOL[64], manaoil = MANA, blackfathommanaoil = MANA, manablade = MANA,
}

-- The game's action buttons use the second one to show a queued ability.
local QUEUE_EVENTS = { "CURRENT_SPELL_CAST_CHANGED", "ACTIONBAR_UPDATE_STATE" }

-- The queued look
local HEAVY = 1.4                          -- the gold frame's thickness, as a multiple of the normal one
local SHEEN_W, SHEEN = 46, 0.8             -- sheen width and alpha
local SWEEP_TIME, SWEEP_REST = 0.7, 0.4    -- sheen crossing time, and the pause between
local FLASH, FLASH_TIME = 0.8, 0.28        -- flash alpha and duration when the ability is queued

local kit = Skin.NewKit()        -- our bars
local nativeKit = Skin.NewKit()  -- the game's swing bars, faded
local bars = {}                  -- [MAIN], [OFF]
local icons = {}                 -- [MAIN], [OFF]: weapon icons, only on the plate
local wells = {}                 -- [MAIN], [OFF]: the dark background under each bar
local box                        -- the HUD box
local face                       -- the parent of the icons and bars. It hides during a cast, the box doesn't.
local driver, events
local up = false        -- the timer is on and has a place, on the plate or taken out
local ranged = false    -- the last swing was ranged
local far = false       -- target out of range
local queued = false    -- a next-swing ability is queued
local mine              -- this class's next-swing spells (NextSwing.lua), or nil if none or not up
local coat = {}         -- [MAIN], [OFF]: enchant color, or nil
local art               -- the queued look on the main-hand bar (LoadedArt)
local loaded = false    -- art is showing
local setting           -- T.db.swing at the last Apply
local sinceRange = 0
-- Whether the row is open.
local attacking = false   -- auto-attack is on
local repeating = false   -- Auto Shot or a wand is on
local busyWas = false     -- Busy() at the last Recheck
local idleSince           -- when you stopped swinging
local held = false        -- kept open until this fight ends, see Fight
local told = false        -- the last W.Wanted() the layout was planned with
local handsTold = 1       -- the last W.Hands() it was planned with

local Native

-- Modules: tables other addons add with T:AddSwingModule. Every field is optional.
--   Attach(bar)   called once with the main-hand bar, to add art to it
--   Shown(up)     called when added and whenever the timer turns on or off
--   Coat(kind)    returns { r, g, b } for an enchant kind (a value in Coatings.lua), or nil. Used before COAT.
-- W.Add returns { Overlay }. Overlay() returns a frame that always covers exactly the main hand's fill. It shows only
-- in melee, in range and with nothing queued.
local modules = {}
local own                   -- the frame Overlay returns

local function Tell(module, key, ...)
	if module[key] then xpcall(module[key], geterrorhandler(), ...) end
end

local Coat

function W.Overlay()
	return own
end

function W.Add(module)
	modules[#modules + 1] = module
	if bars[MAIN] then
		Tell(module, "Attach", bars[MAIN])
		Tell(module, "Shown", up)
		if up and module.Coat then Coat(true) end
	end
	return { Overlay = W.Overlay }
end

local function Tint(kind)
	for _, module in ipairs(modules) do
		if module.Coat then
			local ok, color = xpcall(module.Coat, geterrorhandler(), kind)
			if ok and color then return color end
		end
	end
	return COAT[kind] or OTHER
end

-- Whether the off hand has a weapon: UnitAttackSpeed returns no second speed without one. In combat the speeds are
-- secret, so it checks the item instead.
local function TwoHands()
	local _, speed = UnitAttackSpeed("player")
	if not issecretvalue(speed) then return speed ~= nil and speed > 0 end
	local item = GetInventoryItemID("player", INVSLOT_OFFHAND)
	if item == nil or issecretvalue(item) then return false end
	local _, _, _, _, _, class = C_Item.GetItemInfoInstant(item)
	return not issecretvalue(class) and class == Enum.ItemClass.Weapon
end

-- How many bars there are, 1 or 2.
function W.Hands()
	return (up and not ranged and TwoHands()) and 2 or 1
end

local function Busy()
	return attacking or repeating or (bars[MAIN] ~= nil and (bars[MAIN].ends ~= nil or bars[OFF].ends ~= nil))
end

-- Whether a stance or totem bar shows under the plate.
local function Pinned()
	for _, name in ipairs(PINNED) do
		local frame = _G[name]
		if frame then
			local shown = frame:IsShown()
			if not issecretvalue(shown) and shown then return true end
		end
	end
	return false
end

-- Plans the cooldown manager again next frame. Move.Touch already does the cockpit's part when it returns true.
local function Changed()
	if ns.Move and ns.Move.Touch() == true and ns.Layout.Plated() then return end
	if ns.Cockpit then ns.Cockpit.Touch() end
end

-- Whether the timer is on the plate, not taken out.
local function Seated()
	return T.CockpitHolds ~= nil and T:CockpitHolds("swing")
end

-- Whether the row should be open for the swing. With a stance or totem bar showing it never changes during a fight.
function W.Wanted()
	if not T.db.swing then return false end
	if held and Seated() then return true end
	if InCombatLockdown() and Pinned() and Seated() then return told end
	return Busy() or (idleSince ~= nil and GetTime() - idleSince < HOLD)
end

-- Whether the row is kept open for the cast bar only, because the swing timer is off or taken out.
function W.HeldEmpty()
	return held and not (T.db.swing and Seated())
end

-- Whether the icons and bars should show now. On the plate they hide as soon as a cast starts, before the plate is
-- planned again.
local function Showing()
	if not up then return false end
	if not Seated() then return W.Wanted() or HUD.Sampling(box) end
	local plan = ns.Cockpit.Plan()
	if not (plan and plan.swinging) then return false end
	return not (T:CockpitHolds("cast") and ns.Layout.Casting())
end

local Pictures
local function Show()
	if not face then return end
	local now = Showing()
	if face:IsShown() == now then return end
	if now then Pictures() end
	face:SetShown(now)
end

-- Call when anything Busy reads changes. Plans the layout again if W.Wanted changed.
local Recheck, Rechecked
function Recheck()
	local busy = T.db.swing and Busy() or false
	if busy then
		idleSince = nil
	elseif busyWas then
		idleSince = GetTime()
		C_Timer.After(HOLD + 0.05, Rechecked)
	end
	busyWas = busy
	local want = W.Wanted()
	if want ~= told then
		told = want
		Changed()
	end
	Show()
end

Rechecked = Shy.Clocked("ShyDock swing hold", function() Recheck() end)

local function Color()
	local bad, gold = UI.colors.bad, UI.colors.alert
	local r, g, b = Theme.School(1)
	for kind, bar in pairs(bars) do
		local coated = not ranged and coat[kind]
		if far then
			bar:SetStatusBarColor(bad[1], bad[2], bad[3])
		elseif kind == MAIN and queued and not ranged then
			bar:SetStatusBarColor(gold[1], gold[2], gold[3])
		elseif coated then
			bar:SetStatusBarColor(coated[1], coated[2], coated[3])
		else
			bar:SetStatusBarColor(r, g, b)
		end
	end
	if own then own:SetShown(not far and not ranged and not queued) end
end

-- Makes the art for a queued ability: a thicker gold frame, a repeating sheen and one flash.
local function LoadedArt(bar)
	local a = {}
	a.lit = bar:CreateTexture(nil, "OVERLAY", nil, 2)
	a.lit:SetTexture(Skin.FRAME)
	a.lit:SetTextureSliceMargins(Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE)
	a.lit:SetScale(HEAVY)
	a.lit:Hide()
	local clip = CreateFrame("Frame", nil, bar)
	clip:SetAllPoints(bar)
	clip:SetClipsChildren(true)
	a.sheen = clip:CreateTexture(nil, "OVERLAY")
	a.sheen:SetTexture(Shy.Brand.SHEEN)
	a.sheen:SetBlendMode("ADD")
	a.sheen:SetAlpha(SHEEN)
	a.sheen:SetPoint("TOPRIGHT", clip, "TOPLEFT")
	a.sheen:SetPoint("BOTTOMRIGHT", clip, "BOTTOMLEFT")
	a.sheen:SetWidth(SHEEN_W)
	a.sheen:Hide()
	a.sweep = a.sheen:CreateAnimationGroup()
	a.sweep:SetLooping("REPEAT")
	a.cross = a.sweep:CreateAnimation("Translation")
	a.cross:SetDuration(SWEEP_TIME)
	a.cross:SetEndDelay(SWEEP_REST)
	a.flash = clip:CreateTexture(nil, "OVERLAY", nil, 1)
	a.flash:SetColorTexture(1, 1, 1)
	a.flash:SetBlendMode("ADD")
	a.flash:SetAllPoints(clip)
	a.flash:SetAlpha(0)
	a.arming = a.flash:CreateAnimationGroup()
	local fade = a.arming:CreateAnimation("Alpha")
	fade:SetFromAlpha(FLASH)
	fade:SetToAlpha(0)
	fade:SetDuration(FLASH_TIME)
	fade:SetSmoothing("OUT")
	return a
end

-- Anchors the gold frame around the main hand's bar, and its icon too on the plate.
local function Ring(seated)
	local bar = bars[MAIN]
	art.lit:ClearAllPoints()
	art.lit:SetPoint("TOPLEFT", seated and icons[MAIN] or bar, "TOPLEFT", -FRAME, FRAME)
	art.lit:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", FRAME, -FRAME)
end

-- Call when the bar's width changes.
local function Crossing()
	art.cross:SetOffset(bars[MAIN]:GetWidth() + SHEEN_W, 0)
end

local function Arm()
	local now = queued and not ranged
	if now == loaded then return end
	loaded = now
	local gold = UI.colors.alert
	art.lit:SetVertexColor(gold[1], gold[2], gold[3])
	art.lit:SetShown(now)
	art.sheen:SetShown(now)
	art.sweep:Stop()
	art.arming:Stop()
	if now then
		Crossing()
		art.sweep:Play()
		art.arming:Play()
	end
end

-- Whether the bars have separate frames. On the plate Cockpit.lua frames the whole row instead.
local framed

local function Dress(alone)
	local well = Skin.colors.well
	for kind, bar in pairs(bars) do
		kit:Bar(bar)
		if alone then kit:Frame(bar, { x = -FRAME, y = -FRAME }) end
		wells[kind]:SetColorTexture(well[1], well[2], well[3], well[4] or 1)
	end
end

local function Paint()
	framed = not Seated()
	kit:Repaint(Dress, framed)
	Color()
end

-- Whether you're a druid in a form, who doesn't swing the weapon you hold.
local function Clawed()
	return UnitClassBase("player") == "DRUID" and GetShapeshiftFormID() ~= nil
end

function Pictures()
	local fist = C_Spell.GetSpellTexture(ATTACK)
	if Clawed() then
		icons[MAIN]:SetTexture(fist)
		icons[OFF]:SetTexture(fist)
		return
	end
	icons[MAIN]:SetTexture(GetInventoryItemTexture("player", ranged and INVSLOT_RANGED or INVSLOT_MAINHAND) or fist)
	icons[OFF]:SetTexture(GetInventoryItemTexture("player", INVSLOT_OFFHAND) or fist)
end

-- Runs OnUpdate only while a swing is filling, an ability is queued or you have a target. The last two need checking:
-- the game doesn't always fire an event when a swing uses the queued ability, or when a target goes out of range.
local aimed = false     -- the last range check returned something, so you have a target
local function Run()
	if not driver then return end
	driver:SetShown(queued or aimed or bars[MAIN].ends ~= nil or bars[OFF].ends ~= nil)
end

local function Clear(bar)
	local was = bar.ends ~= nil
	bar.duration, bar.ends = nil, nil
	bar:SetValue(0)
	Run()
	if was then Recheck() end
end

local function Begin(bar, duration)
	if issecretvalue(duration) or not duration or duration <= 0 then return end
	bar.duration, bar.ends = duration, GetTime() + duration
	bar:SetValue(0)
	Run()
	Recheck()
end

-- Places a region at `rect` from the plan. `origin` and `scale` are the box's rect and scale in the plan. Rects are
-- { left, bottom, right, top } in UIParent units.
local function Put(region, rect, origin, scale)
	region:ClearAllPoints()
	region:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", (rect[1] - origin[1]) / scale, (rect[2] - origin[2]) / scale)
	region:SetSize((rect[3] - rect[1]) / scale, (rect[4] - rect[2]) / scale)
end

-- Lays out the icons and bars, from the plan on the plate, or to fill the box when taken out.
local function Place()
	local main, off = bars[MAIN], bars[OFF]
	-- Also while the row is closed, so both bars are ready for the first swing.
	local hands = W.Hands()
	if hands ~= handsTold then
		handsTold = hands
		Changed()
	end
	if not up then
		Show()
		return
	end
	if face:IsShown() then Pictures() end
	local plan = ns.Cockpit.Plan()
	local hand = plan and plan.hand
	if hand and Seated() then
		local origin, scale = plan.rects.swing, plan.scales.swing
		Put(icons[MAIN], hand.icons[1], origin, scale)
		Put(main, hand.bars[1], origin, scale)
		icons[MAIN]:Show()
		main:Show()
		local two = hand.bars[2] ~= nil
		if two then
			Put(icons[OFF], hand.icons[2], origin, scale)
			Put(off, hand.bars[2], origin, scale)
		else
			Clear(off)
		end
		icons[OFF]:SetShown(two)
		off:SetShown(two)
		-- The off hand's icon is at the right end, so its bar fills from there.
		off:SetReverseFill(two)
		Ring(true)
		box.laidW, box.laidH = nil, nil
	else
		local width, height = box:GetWidth(), box:GetHeight()
		box.laidW, box.laidH = width, height
		local two = hands == 2
		local each = two and (width - BETWEEN) / 2 or width
		icons[MAIN]:Hide()
		icons[OFF]:Hide()
		main:ClearAllPoints()
		main:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 0, 0)
		main:SetSize(each, height)
		main:Show()
		off:SetReverseFill(false)
		if two then
			off:ClearAllPoints()
			off:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", each + BETWEEN, 0)
			off:SetSize(each, height)
			off:Show()
		else
			Clear(off)
			off:Hide()
		end
		Ring(false)
	end
	if loaded then Crossing() end
	Show()
end

local function Range()
	local reach = C_SwingTimer.IsTargetWithinSwingRange(ranged and RANGED or MAIN)   -- nil with no target
	local isFar = not issecretvalue(reach) and reach == false
	local nowAimed = issecretvalue(reach) or reach ~= nil
	if nowAimed ~= aimed then
		aimed = nowAimed
		Run()
	end
	if isFar == far then return end
	far = isFar
	Color()
end

-- A next-swing spell is "current" from the key press until a swing uses it or you cancel it.
local function Queue()
	local now = false
	if mine then
		for _, spell in ipairs(mine) do
			local current = C_Spell.IsCurrentSpell(spell)
			if not issecretvalue(current) and current then
				now = true
				break
			end
		end
	end
	if now == queued then return end
	queued = now
	Arm()
	Color()
	Run()
end

-- Reads the weapon enchants. force: color the bars again even if nothing changed, for a new module's colors.
function Coat(force)
	local changed = false
	for kind, slot in pairs(HAND) do
		local now
		for _, enchant in pairs(C_Item.GetWeaponEnchantInfo(slot)) do
			local has, id = enchant.hasEnchant, enchant.enchantID
			if not issecretvalue(has) and has and not issecretvalue(id) and ns.coatings[id] then
				now = Tint(ns.coatings[id])
				break
			end
		end
		if now ~= coat[kind] then coat[kind], changed = now, true end
	end
	if changed or force then Color() end
end

-- Switches between ranged and melee.
local function Mode(shot)
	if shot == ranged then return end
	ranged = shot
	Clear(bars[MAIN])
	Clear(bars[OFF])
	Place()
	Range()
	Color()
	Arm()
end

local function Swung(duration, kind)
	if issecretvalue(kind) then return end
	if kind == RANGED then
		Mode(true)
		Begin(bars[MAIN], duration)
	elseif kind == MAIN or kind == OFF then
		Mode(false)
		if bars[kind]:IsShown() then Begin(bars[kind], duration) end
	end
end

-- You changed weapons. A running swing starts over at the new speed, as in the game's timer.
local function Rearmed()
	Place()
	if ranged then return end
	local main, off = UnitAttackSpeed("player")
	if bars[MAIN].ends then Begin(bars[MAIN], main) end
	if bars[OFF].ends and bars[OFF]:IsShown() then Begin(bars[OFF], off) end
end

-- Runs on PLAYER_REGEN_DISABLED, the last moment the stance and totem bars can move. If one shows, opens the row now and
-- calls Move.Sync right away, because next frame is too late.
-- With the swing timer off the row opens only if you've cast in a fight before (char.fightCasts), so a warrior's plate
-- has no empty row. It checks the plan and not `told`, which can change before the plan does.
local function Fight()
	local cast = T.CockpitHolds ~= nil and T:CockpitHolds("cast") and ns.char.fightCasts
	if not (Pinned() and ((T.db.swing and Seated()) or cast)) then return end
	held = true
	told = W.Wanted()
	local plan = ns.Cockpit.Plan()
	if not (plan and (plan.swinging or plan.casting)) then ns.Move.Sync() end
	Show()
end

local function OnEvent(_, event, a, b)
	if event == "PLAYER_SWING" then
		Swung(a, b)
		Queue()   -- the swing may have used the queued ability
	elseif event == "PLAYER_ENTER_COMBAT" or event == "PLAYER_LEAVE_COMBAT" then
		attacking = event == "PLAYER_ENTER_COMBAT"
		Recheck()
	elseif event == "START_AUTOREPEAT_SPELL" or event == "STOP_AUTOREPEAT_SPELL" then
		repeating = event == "START_AUTOREPEAT_SPELL"
		Recheck()
	elseif event == "PLAYER_REGEN_DISABLED" then
		Fight()
	elseif event == "PLAYER_REGEN_ENABLED" then
		local was = held
		held = false
		Recheck()
		if was then ns.Move.Sync() end
	elseif event == "CURRENT_SPELL_CAST_CHANGED" or event == "ACTIONBAR_UPDATE_STATE" then
		Queue()
	elseif event == "WEAPON_SLOT_CHANGED" then
		Rearmed()
		Coat()
	elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "UPDATE_SHAPESHIFT_FORM" then
		if face:IsShown() then Pictures() end
	elseif event == "WEAPON_ENCHANT_CHANGED" then
		Coat()
	elseif event == "UNIT_ATTACK_SPEED" then
		if not issecretvalue(a) and a == "player" then Place() end
	elseif event == "PLAYER_ENTERING_WORLD" then
		Place()
		Range()
		Coat()
	elseif event == "EDIT_MODE_LAYOUTS_UPDATED" then
		-- Edit Mode has just reset the alpha of the game's bars, so fade them again next frame.
		C_Timer.After(0, Native)
	else
		Range()
	end
end

local function OnUpdate(_, elapsed)
	local now = GetTime()
	for _, bar in pairs(bars) do
		if bar.ends then
			local left = bar.ends - now
			if left <= 0 then
				Clear(bar)
			else
				bar:SetValue(1 - left / bar.duration)
			end
		end
	end
	sinceRange = sinceRange + elapsed
	if sinceRange >= RANGE_EVERY then
		sinceRange = 0
		Range()
		Queue()
	end
	Run()
end

-- Whether our timer replaces the game's. It stays true while our row is hidden, so the game's bars don't show up then.
-- nil until the first Sync, which makes it run Switch and fix anything left from the last session.
local taking

-- Fades the game's swing bars while `taking`.
function Native()
	nativeKit:Restore()
	if not taking then return end
	for _, name in ipairs(NATIVE) do
		local frame = _G[name]
		if frame then nativeKit:Hide(frame) end
	end
end

-- The value of Edit Mode's Swing Timer checkbox, 0 or 1.
local function EditModeShows()
	for _, info in ipairs(C_EditMode.GetAccountSettings()) do
		if info.setting == SHOWN_IN_EDIT_MODE then return info.value end
	end
	return 1
end

-- Returns your value of the CVar, to give back. We only ever turn it on, so if it's off now, that's your choice, even
-- if it was on before.
local function Yours()
	local now = GetCVar(CVAR) or "0"
	if T.db.swingWas == nil or now ~= "1" then T.db.swingWas = now end
	return T.db.swingWas
end

-- Turns the CVar on and Edit Mode's checkbox off, or gives your values back (swingWas, swingEditWas). The CVar is
-- account-wide, so it's also given back at logout. Otherwise the game's bars would show on your other characters.
local function Switch()
	if taking then
		Yours()
		if GetCVar(CVAR) ~= "1" then SetCVar(CVAR, 1) end
		if T.db.swingEditWas == nil then
			T.db.swingEditWas = EditModeShows()
			C_EditMode.SetAccountSetting(SHOWN_IN_EDIT_MODE, 0)
		end
	else
		if T.db.swingWas ~= nil then
			SetCVar(CVAR, Yours())
			T.db.swingWas = nil
		end
		if T.db.swingEditWas ~= nil then
			C_EditMode.SetAccountSetting(SHOWN_IN_EDIT_MODE, T.db.swingEditWas)
			T.db.swingEditWas = nil
		end
	end
end

local gone = false   -- set by W.Leave
-- Turns the timer on or off after a change to the setting or the plate.
local function Sync()
	local mineNow = not gone and T.db.swing and (ns.Layout.Plated() or ns.char.loose.swing == true) or false
	if mineNow ~= taking then
		taking = mineNow
		Switch()
		Native()
	end
	local now = mineNow and (ns.Cockpit.rect ~= nil or ns.char.loose.swing == true) or false
	if now ~= up then
		up = now
		for _, event in ipairs(EVENTS) do
			if up then events:RegisterEvent(event) else events:UnregisterEvent(event) end
		end
		local _, class = UnitClassBase("player")
		mine = up and ns.nextSwing[class] or nil
		for _, event in ipairs(QUEUE_EVENTS) do
			if mine then events:RegisterEvent(event) else events:UnregisterEvent(event) end
		end
		ranged, far, queued = false, false, false
		coat[MAIN], coat[OFF] = nil, nil
		Arm()
		Clear(bars[MAIN])
		Clear(bars[OFF])
		Color()
		HUD.Update(box)
		for _, module in ipairs(modules) do Tell(module, "Shown", up) end
	end
	Place()
	if up then
		Range()
		Queue()
		Coat()
	end
end

-- Turns the timer off and gives the settings back, for the rest of the session. Shy.Leave calls it.
function W.Leave()
	gone = true
	if driver then Sync() end
end

function W.Apply()
	if not driver then return end
	-- The row may open or close, which moves everything under it.
	if setting ~= nil and setting ~= T.db.swing then
		ns.Move.Touch()
		ns.Arrange.Soon("swing timer")
	end
	setting = T.db.swing
	Sync()
	Recheck()
end

-- Reads whether you're already attacking. After a reload in a fight no event says so.
local function Already()
	local melee = C_Spell.IsCurrentSpell(ATTACK)
	attacking = not issecretvalue(melee) and melee == true
	repeating = false
	for _, spell in ipairs(REPEATS) do
		local shooting = C_Spell.IsAutoRepeatSpell(spell)
		if not issecretvalue(shooting) and shooting then repeating = true end
	end
end

function W.Start()
	local U = ns.Layout.UNITS
	box = HUD.Create({
		id = ID, title = "Swing timer", group = "cast",
		width = U.DISPLAY_W, height = U.HEALTH,
		point = { "BOTTOM", "BOTTOM", 0, 300 },   -- until Move.lua places it
		shown = function() return up end,
		sample = function() Show() end,
		switch = {
			get = function() return T.db.swing == true end,
			set = function(on) Shy.Settings.Change("Dock", "swing", on and true or false) end,
		},
		-- `given` turns resizing off while it's on the plate.
		grip = { min = OUT.least, max = OUT.most, given = Seated,
			flow = function(_, width, height)
				if up and (box.laidW ~= width or box.laidH ~= height) then Place() end
			end },
	})
	box:EnableMouse(false)
	W.box = box
	face = CreateFrame("Frame", nil, box)
	face:SetAllPoints(box)
	face:SetFrameLevel(box:GetFrameLevel() + 1)
	face:Hide()
	W.face = face
	for _, kind in ipairs({ MAIN, OFF }) do
		local icon = face:CreateTexture(nil, "ARTWORK")
		icon:SetTexCoord(CROP, 1 - CROP, CROP, 1 - CROP)
		icon:Hide()
		icons[kind] = icon
		local bar = CreateFrame("StatusBar", nil, face)
		bar:SetFrameLevel(face:GetFrameLevel() + 1)
		bar:SetMinMaxValues(0, 1)
		bar:SetValue(0)
		bar:Hide()
		local well = bar:CreateTexture(nil, "BACKGROUND")
		well:SetAllPoints(bar)
		wells[kind] = well
		bars[kind] = bar
	end
	W.bars, W.icons = bars, icons
	art = LoadedArt(bars[MAIN])
	W.art = art
	Paint()   -- makes the fill texture `own` is anchored to
	own = CreateFrame("Frame", nil, bars[MAIN])
	own:SetAllPoints(bars[MAIN]:GetStatusBarTexture() or bars[MAIN])
	own:SetFrameLevel(bars[MAIN]:GetFrameLevel() + 1)
	for _, module in ipairs(modules) do Tell(module, "Attach", bars[MAIN]) end
	-- A child of the box and not of `face`, so swings keep running while a cast hides the bars.
	driver = CreateFrame("Frame", nil, box)
	driver:SetScript("OnUpdate", Shy.Clocked("ShyDock swing", OnUpdate))
	events = CreateFrame("Frame")
	events:SetScript("OnEvent", OnEvent)
	Already()
	for _, event in ipairs(STATE_EVENTS) do events:RegisterEvent(event) end
	local leaving = CreateFrame("Frame")
	leaving:RegisterEvent("PLAYER_LOGOUT")
	leaving:SetScript("OnEvent", function()
		-- swingWas stays saved, in case the game doesn't save a CVar set this late.
		if taking and GetCVar(CVAR) ~= Yours() then SetCVar(CVAR, T.db.swingWas) end
	end)
	Shy:On("SHY_COCKPIT", function()
		Sync()
		local alone = not Seated()
		if alone ~= framed then Paint() end
		-- Back on the plate it loses the size you gave it.
		if not alone then
			Shy.HUD.ForgetSize(box)
			if math.abs(box:GetWidth() - U.DISPLAY_W) > 0.01 or math.abs(box:GetHeight() - U.HEALTH) > 0.01 then
				box:SetSize(U.DISPLAY_W, U.HEALTH)
			end
		end
	end)
	Shy:On("SHY_THEME", function()
		if not Shy.WhenSeen(box, "theme", Paint) then Paint() end
	end)
	-- Follows the cast bar with spellcast events and hooks on its methods. No HookScript, because the game calls SetShown
	-- on it with secret values in combat.
	local cast = PlayerCastingBarFrame
	if cast then
		local CastShown = Shy.Clocked("ShyDock swing: cast bar", function()
			if InCombatLockdown() and Pinned() then ns.char.fightCasts = true end
			Show()
		end)
		local CastHidden = Shy.Clocked("ShyDock swing: cast bar", Show)
		local CastSetShown = Shy.Clocked("ShyDock swing: cast bar", function(_, shown)
			if not issecretvalue(shown) and shown then
				if InCombatLockdown() and Pinned() then ns.char.fightCasts = true end
			end
			Show()
		end)
		if type(cast.Show) == "function" then hooksecurefunc(cast, "Show", CastShown) end
		if type(cast.Hide) == "function" then hooksecurefunc(cast, "Hide", CastHidden) end
		if type(cast.SetShown) == "function" then hooksecurefunc(cast, "SetShown", CastSetShown) end
		local castEvents = CreateFrame("Frame")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_EMPOWER_START", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_EMPOWER_STOP", "player")
		castEvents:SetScript("OnEvent", function(_, event)
			if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_EMPOWER_START" then
				CastShown()
			else
				CastHidden()
			end
		end)
	end
	box:HookScript("OnSizeChanged", function() if up then Place() end end)
	-- Edit Mode resets the alpha of the game's bars when it opens and closes.
	EventRegistry:RegisterCallback("EditMode.Enter", Native, W)
	EventRegistry:RegisterCallback("EditMode.Exit", Native, W)
	Recheck()
end
