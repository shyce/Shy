-- Places the extra ability button (some fights and quests give you one) and the encounter bar.
--
--                  [ * ]            the extra ability's slot
--     [g][g][g][g]        [b][b]
--     +---------- cockpit ---------+
--
-- The slot goes above the cockpit, the panel with your cooldowns. Layout.Over plans it. The game puts the button in a
-- frame 256 wide with art that would cover the cockpit, so the art is hidden while the button is in the slot. Edit
-- Mode outlines `seat`, our frame at the slot, instead of that wide one. ShyBars' leave button uses the same slot, or a
-- spot above bar 2 when none of our layouts is in use (E.Exit).
--
-- The encounter bar's height changes from fight to fight. Above the slot it could cover your character, so it goes
-- under the pieces at the top middle (Shy.Top.Foot).
--
-- `plain` in Shy.HUD.Adopt places both without running Edit Mode code from addon code. If you move one in Edit Mode,
-- ns.char.loose keeps it where you put it until you pick a layout again or reset it there.

local ADDON, ns = ...
local HUD, UI, Skin = Shy.HUD, Shy.UI, Shy.Skin
local C = UI.colors

local E = { over = {} }   -- over: Layout.Over's result, reused
ns.Extras = E

local BLOOM = 5          -- how far the glow reaches past the slot
local ARRIVE = 0.9       -- seconds the glow takes to fade

local extra, encounter   -- the game's two frames, as Shy.HUD boxes
local seat
local kit = Skin.NewKit()
local dressed = false
local soon

local function Near(a, b)
	if a == nil or b == nil then return a == b end
	return a[1] == b[1] and a[2] == b[2] and math.abs(a[3] - b[3]) < 0.05 and math.abs(a[4] - b[4]) < 0.05
end

-- Sets the box's default position. No point gives it back to the game. Skips an unchanged one, so no table is made.
local function Give(box, point, x, y, scale)
	local was = box.given
	if point == nil then
		if was == nil and box.givenScale == scale then return end
		HUD.SetHome(box, nil, scale)
		return
	end
	if was and was[1] == point and was[2] == point and math.abs(was[3] - x) < 0.05 and math.abs(was[4] - y) < 0.05
		and box.givenScale == scale then return end
	HUD.SetHome(box, { point, point, x, y }, scale)
end

-- Hides the game's art around the button, or brings it back.
local function Dress(on)
	if on == dressed then return end
	dressed = on
	if on then kit:Hide(ExtraActionButton1.style) else kit:Restore() end
end

-- Updates E.exit and fires SHY_EXIT if it moved. `button` is measured from the screen's bottom middle, E.exit from its
-- bottom left.
local function Exit(button)
	local was = E.exit
	if button == nil then
		if was == nil then return end
		E.exit = nil
	else
		local l, b = button[1] + UIParent:GetWidth() / 2, button[2]
		local r, t = l + button[3] - button[1], button[4]
		if was and math.abs(was[1] - l) < 0.05 and math.abs(was[2] - b) < 0.05 and math.abs(was[3] - r) < 0.05
			and math.abs(was[4] - t) < 0.05 then return end
		E.exit = { l, b, r, t }
	end
	Shy:Fire("SHY_EXIT")
end

-- Where the leave button goes when none of our layouts is in use: above bar 2's ninth button, in the pet bar's row. The
-- pet bar ends before it and the cast bar starts after it. The right half isn't free on narrow screens, where the damage
-- meter reaches over the bars. On the game's presets the spot is the same whether bar 2 is on or off.
-- ShyBars moves the pet bar to the right on screens where the chat would cover it. The leave button is then right after
-- the pet bar, or right of the cooldown manager if there isn't room for it between them. PET: the width of the pet bar's
-- ten buttons. PLATE: half the width of the cooldown manager, which is in the middle of the screen.
local ABOVE, PET, PLATE = 9, 318, 120
local TRACKS = { "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer" }
local place = {}
-- Returns the spot measured as Exit wants it, false if a position is secret, or nil if there's no main bar to go by or
-- it isn't one flat row with room above it.
local function Beside()
	local bar, two = Shy.Bars.Get("bar1"), Shy.Bars.Get("bar2")
	local cells = bar and bar.frame and bar.cells
	if not (cells and cells[1] and cells[2]) then return nil end
	local left, bottom, right, top = UI.ScreenRect(bar.frame, true)
	local first, _, till = UI.ScreenRect(cells[1].button, true)
	local second = UI.ScreenRect(cells[2].button, true)
	if left == false or first == false or second == false then return false end
	if not (left and first and second) or second <= first or right - left < (top - bottom) * 2 then return nil end
	local size, tall, gap, join = till - first, top - bottom, BOTTOM_ACTION_BARS_SPACER_Y, ns.Housing.JOIN
	-- Climbs what stands on the main bar: the experience bars, then bar 2.
	for _, name in ipairs(TRACKS) do
		local l, low, r, high = UI.ScreenRect(_G[name])
		if l == false then return false end
		if l and l < right and r > left and high > top and low - top <= join then top = high end
	end
	local row = ns.Layout.OnGame() and top + gap + tall or top
	if two and two.frame then
		local l, low, r, high = UI.ScreenRect(two.frame)
		if l == false then return false end
		if l and l < right and r > left and low >= top - 1 and low - top <= join then row = math.max(row, high) end
	end
	local y = row + gap
	if y + size > UIParent:GetHeight() then return nil end
	local x = first + ACTION_BAR_2_BOTTOM_BAR_OFFSET_X + (ABOVE - 1) * (second - first)
	local bars = Shy.addons.Bars
	local pet = bars and bars.StanceStart and bars:StanceStart()
	local middle = UIParent:GetWidth() / 2
	if pet then
		x = math.max(x, pet + PET + gap)
		if x + size + gap > middle - PLATE then x = math.max(x, middle + PLATE + gap) end
	end
	x = x - middle
	place[1], place[2], place[3], place[4] = x, y, x + size, y + size
	return place
end

-- Returns the slot's left, bottom, right and top, or nil if there's none. Shy.Console.Exit calls this.
function E.Exit()
	local r = E.exit
	if not r then return nil end
	return r[1], r[2], r[3], r[4]
end

local function Stand()
	local on = ns.Arrange.On()
	local over
	if on then
		local _, now = ns.Layout.Plan()
		over = ns.Layout.Over(ns.Layout.Cockpit(now), nil, ns.Layout.TopFloor(now), E.over)
	end
	local button
	if over then button = over.button elseif not ns.Layout.IsActive() then button = Beside() end
	if button ~= false then Exit(button) end   -- before the check below: the leave button needs the slot either way
	if not extra then return end
	local seated = on and not ns.char.loose.extra
	if seated then
		Give(extra, "BOTTOM", over.x, over.extra, over.scale)
		local button = over.button
		local at = seat.at
		if not Near(at, button) then
			seat.at = { button[1], button[2], button[3], button[4] }
			seat:ClearAllPoints()
			seat:SetPoint("BOTTOMLEFT", UIParent, "BOTTOM", button[1], button[2])
			seat:SetSize(button[3] - button[1], button[4] - button[2])
		end
	else
		Give(extra)
	end
	if seat:IsShown() ~= seated then seat:SetShown(seated) end
	Dress(seated)
	if on and not ns.char.loose.encounter then Give(encounter, "TOP", 0, -Shy.Top.Foot()) else Give(encounter) end
end

local function Due()
	soon = nil
	Stand()
end
-- Places both now.
E.Now = Stand
-- Places both next frame.
function E.Soon()
	if soon then return end
	soon = true
	C_Timer.After(0, Due)
end

local function Adopt(frame, key, title, scale)
	return HUD.Adopt(frame, {
		id = "shydock-" .. key, title = title, editMode = true, plain = true, scale = scale, group = "special",
		-- Moved in Edit Mode. SetHome would place it again mid-drag, so its default position is cleared by hand.
		taken = function(box)
			ns.char.loose[key] = true
			box.given, box.placed = nil, nil
			if box == extra then
				seat:Hide()
				Dress(false)
			end
		end,
		-- Edit Mode's "Reset To Default Position".
		reset = function()
			ns.char.loose[key] = nil
			E.Soon()
		end,
	})
end

-- For tests.
function E.Parts()
	return seat, extra, encounter
end

function E.Start()
	if extra then return end
	seat = CreateFrame("Frame", nil, UIParent)
	seat:SetFrameStrata("LOW")
	seat:Hide()
	-- A glow that fades out when you get an ability.
	seat.light = seat:CreateTexture(nil, "OVERLAY")
	seat.light:SetTexture(Skin.GLOW)
	seat.light:SetTextureSliceMargins(Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE)
	seat.light:SetPoint("TOPLEFT", -BLOOM, BLOOM)
	seat.light:SetPoint("BOTTOMRIGHT", BLOOM, -BLOOM)
	UI.Tint(seat.light, C.alert)
	seat.light:SetAlpha(0)
	seat.arrive = seat.light:CreateAnimationGroup()
	local fade = seat.arrive:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0)
	fade:SetDuration(ARRIVE)
	fade:SetSmoothing("OUT")

	extra = Adopt(ExtraAbilityContainer, "extra", "Extra ability", true)
	encounter = Adopt(EncounterBar, "encounter", "Encounter bar")
	HUD.SetHousing(ExtraAbilityContainer, seat)
	HUD.Cover(extra, seat)
	-- Edit Mode and Quick Keybind Mode show the frame with no ability in it.
	ExtraActionBarFrame:HookScript("OnShow", function()
		if not seat:IsShown() or not C_ActionBar.HasExtraActionBar() then return end
		seat.arrive:Stop()
		seat.arrive:Play()
	end)
	-- Moves the encounter bar when the pieces above it change.
	hooksecurefunc(Shy.Top, "Apply", E.Soon)
	E.Soon()
end

-- Without a layout of ours, the leave button's spot follows the bars.
local function Follow()
	if not ns.Layout.IsActive() then E.Soon() end
end
EventRegistry:RegisterCallback("EditModeManager.UpdateBottomActionBarPositions", Follow, E)
Shy:On("SHY_BARS", function(what)
	if not ns.Paged(what) then Follow() end
end)
Shy:On("SHY_HUD_SCALED", Follow)

ns.Arrange.Also(E.Soon)
Shy:On("SHY_LOGIN", E.Start)
