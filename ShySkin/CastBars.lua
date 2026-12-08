-- Cast bars: player, gamepad, pet, and the spell bars under target, focus and boss frames (CastingBarMixin).
-- Blizzard swaps the fill's art by state in UpdateBarFillTexture (bar.barType); the hatch goes on after it.
-- barType is secret for other units in instances: then the fill is left as Blizzard set it.
-- Nothing is moved or measured: the target's spell bar is anchored to its aura row, whose size is restricted.
-- In ShyDock's cockpit the player's bar gets no panel and its icon is shown (Dock:CockpitHolds, Dock:CockpitCast).
-- Your own bar can mark where the next press is taken (the `queue` option): see "The next cast's mark".

local ADDON, ns = ...
local B, UI, Skin, Theme = Shy.Brand, Shy.UI, Shy.Skin, Shy.Theme
local C = Skin.colors

-- Panel insets by bar.look: { left, top, right, bottom }.
local PANELS = {
	below = { -5, -5, -5, -17 },        -- "CLASSIC": name under the bar
	withIcon = { -29, -6, -5, -20 },    -- no look: name under the bar, 20 px icon and shield at the left
	beside = { -26, -6, -5, -6 },       -- "UNITFRAME": name on the bar, 16 px icon beside it
}
local LOOKS = { CLASSIC = "below", UNITFRAME = "beside" }

-- Blizzard's spark and glow textures, tinted to the accent.
local LIGHTS = {
	"Spark", "Flash", "StandardGlow", "CraftGlow", "EnergyGlow", "Flakes01", "Flakes02", "Flakes03",
	"Shine", "BaseGlow", "WispGlow", "Sparkles01", "Sparkles02",
}

local hooked = {}   -- bars already hooked
local tiles = {}    -- bar -> its icon's slot
local full = setmetatable({}, { __mode = "k" })   -- bar -> Blizzard last set the finished-cast art
local hatched = setmetatable({}, { __mode = "k" })   -- fills with the tiling hatch on them
local docked = setmetatable({}, { __mode = "k" })    -- bar -> in ShyDock's cockpit, where we show its icon
local worn = setmetatable({}, { __mode = "k" })      -- bar -> wearing our frame, fill and words (not the game's art)
local TEXT_IN = 4    -- text inset on a docked bar
local ICON_GAP = 2   -- the spell's picture off a bar's left end, out of the cockpit (in it, the cockpit's own gap)

-- Returns the icon size and its gap from the bar while ShyDock's cockpit holds the bar, else nil.
local function Docked(bar)
	if bar ~= PlayerCastingBarFrame then return nil end
	local dock = Shy.addons.Dock
	if dock == nil or dock.CockpitHolds == nil or dock.CockpitCast == nil or dock:CockpitHolds("cast") ~= true then return nil end
	return dock:CockpitCast()
end

local function Bars()
	local list = { PlayerCastingBarFrame, GamepadPlayerCastingBarFrame, PetCastingBarFrame, TargetFrameSpellBar, FocusFrameSpellBar }
	for _, frame in ipairs(BossTargetFrameContainer.BossTargetFrames) do list[#list + 1] = frame.spellbar end
	return list
end

-- Spell names are localized: a font family.
local function LabelFont(size)
	return UI.TitleFont(size, "OUTLINE")
end

-- Cast times carry a localized letter ("2.4 s"): a font family.
local function TimeFont(size)
	return UI.NameFont(size, "OUTLINE")
end

local function PaintText(kit, fontString, font, color)
	if not fontString then return end
	local _, size = fontString:GetFont()
	kit:FontObject(fontString, font(math.floor(size + 0.5)))
	kit:Text(fontString, color)
end

-- The bar's state, or nil when it is secret.
local function State(bar)
	local state = bar.barType
	if issecretvalue(state) then return nil end
	return state or CastingBarType.Standard
end

local function FillColor(state, finished)
	local c
	if state == CastingBarType.Interrupted then
		c = UI.colors.bad
	elseif state == CastingBarType.Uninterruptable then
		c = C.idle
	elseif finished then
		c = Theme.light
	elseif state == CastingBarType.Channel then
		return B.Ramp(0.8)
	else
		return Theme.Accent()
	end
	return c[1], c[2], c[3]
end

-- The hatch tiles; Blizzard's fill art must not, so tiling is switched off before handing a fill back.
local function Unhatch(bar)
	local fill = bar:GetStatusBarTexture()
	if fill and hatched[fill] then
		hatched[fill] = nil
		fill:SetHorizTile(false)
	end
end

-- An empowered cast has no fill (Blizzard draws its stages), so it is left alone.
local function PaintFill(bar)
	local state = State(bar)
	if not state or state == CastingBarType.Empowered then
		Unhatch(bar)
		return
	end
	Skin.HatchBar(bar)
	local fill = bar:GetStatusBarTexture()
	Skin.Hatch(fill)
	hatched[fill] = true
	bar:SetStatusBarColor(FillColor(state, full[bar]))
end

-- Sets what UpdateBarFillTexture would for the bar's current state.
local function BlizzardFill(bar)
	Unhatch(bar)
	local state = State(bar)
	if not state or state == CastingBarType.Empowered then return end
	local info = CastingBarTypeInfo[state]
	bar:SetStatusBarTexture(full[bar] and info.full or info.filling)
	bar:SetStatusBarColor(1, 1, 1)
end

-- The slot's frame follows the icon's visibility.
local function ShowIcon(bar)
	-- Blizzard hides the player bar's icon; the cockpit shows it.
	if docked[bar] then bar.Icon:Show() end
	local tile = tiles[bar]
	if not tile then return end
	local shown = bar.Icon:IsShown()
	tile:Bare(issecretvalue(shown) or not shown)
end

-- The next cast's mark, on your own bar: at the end the cast runs to, the stretch in which a press is taken for the
-- moment this cast ends (the game's spell queue window), and inside it your latency, a little stronger.
-- Two unseen status bars over the cast bar measure them. Each is given the cast's length as the bar holds it, which
-- may be secret and is never read here, and is filled with our own seconds from the end the cast runs to: a cast
-- from the right, a channel, which drains, from the left. What shows is ours on the bar's own layers, over its fill
-- and under its frame and words, held to those fills.
-- Laid when a cast starts or is pushed back, with the latency read then. Nothing runs between.
local MARK = { wash = 0.2, tip = 0.25, line = 0.85, sub = 2 }   -- alphas; the sublevel in ARTWORK (the bar's frame is 4)
local marks = {}   -- bar -> { queue, lag (the measures), queueFill, lagFill, wash, tip, line, way }

local function Rest(mark)
	mark.wash:Hide()
	mark.tip:Hide()
	mark.line:Hide()
end

-- Milliseconds as the game gives them, or 0 where it gives none we can read.
local function Ms(value)
	if issecretvalue(value) or type(value) ~= "number" or value <= 0 then return 0 end
	return value
end

local function Set(flag)
	return not issecretvalue(flag) and flag == true
end

-- Which way the bar runs while another spell can follow this one: "cast" or "channel". None for a trade skill (the
-- game starts the next itself) or an empowered cast (letting go is the press).
local function Follows(bar)
	if Set(bar.reverseChanneling) or State(bar) == CastingBarType.ApplyingCrafting then return nil end
	if Set(bar.casting) then return "cast" end
	if Set(bar.channeling) then return "channel" end
end

-- The measures fill from the end the cast runs to, and the line stands where the stretch begins.
local function Aim(mark, way)
	if mark.way == way then return end
	mark.way = way
	local reverse = way == "cast"
	mark.queue:SetReverseFill(reverse)
	mark.lag:SetReverseFill(reverse)
	local side = reverse and "LEFT" or "RIGHT"
	mark.line:ClearAllPoints()
	mark.line:SetPoint("TOP" .. side, mark.queueFill, "TOP" .. side, 0, 0)
	mark.line:SetPoint("BOTTOM" .. side, mark.queueFill, "BOTTOM" .. side, 0, 0)
end

-- False when there is nothing to mark: no cast's length yet, or no queue window (the game's setting at 0).
-- A window longer than the cast fills the bar whole, which is true: every press is taken.
local function Lay(mark, bar, way)
	local length = bar.maxValue
	if not issecretvalue(length) and (type(length) ~= "number" or length <= 0) then return false end
	local window = Ms(C_Spell.GetSpellQueueWindow()) / 1000
	if window <= 0 then return false end
	local _, _, home, world = GetNetStats()
	local lag = Ms(world)
	if lag == 0 then lag = Ms(home) end
	lag = lag / 1000
	Aim(mark, way)
	mark.queue:SetMinMaxValues(0, length)
	mark.queue:SetValue(window)
	mark.lag:SetMinMaxValues(0, length)
	mark.lag:SetValue(lag)
	mark.line:SetWidth(UI.Px(1, Shy.Per(bar), 1))
	mark.wash:Show()
	mark.line:Show()
	mark.tip:SetShown(lag > 0)
	return true
end

local function Remark(m, bar)
	local mark = marks[bar]
	if not mark then return end
	local way = m.on and m.opt.queue and Follows(bar)
	if not (way and Lay(mark, bar, way)) then Rest(mark) end
end

local function Measure(bar)
	local measure = CreateFrame("StatusBar", nil, bar)
	measure:SetAllPoints(bar)
	measure:EnableMouse(false)
	measure:SetStatusBarTexture(Skin.BAR)
	local fill = measure:GetStatusBarTexture()
	fill:SetAlpha(0)
	return measure, fill
end

local function Band(bar, over, sublevel)
	local band = bar:CreateTexture(nil, "ARTWORK", nil, sublevel)
	band:SetAllPoints(over)
	band:Hide()
	return band
end

-- Made the first time the setting is on, and the bar followed from then: a cast started, pushed back, or a channel
-- changed. Every way a cast ends goes through UpdateBarFillTexture(true), which HookBar follows.
local function MakeMark(m, bar)
	local mark = {}
	mark.queue, mark.queueFill = Measure(bar)
	mark.lag, mark.lagFill = Measure(bar)
	mark.wash = Band(bar, mark.queueFill, MARK.sub)
	mark.tip = Band(bar, mark.lagFill, MARK.sub + 1)
	mark.line = bar:CreateTexture(nil, "ARTWORK", nil, MARK.sub + 1)
	mark.line:Hide()
	marks[bar] = mark
	local again = Shy.Clocked("skin: your cast started or was pushed back", function(self) Remark(m, self) end)
	hooksecurefunc(bar, "HandleCastStart", again)
	hooksecurefunc(bar, "HandleCastDelayed", again)
	hooksecurefunc(bar, "HandleChannelUpdateDelayed", again)
	return mark
end

-- With the bars: lit in the look's light as it is now, and laid on a cast already running. Clear has put it away.
local function PaintMark(m)
	if not m.opt.queue then return end
	local bar = PlayerCastingBarFrame
	local mark = marks[bar] or MakeMark(m, bar)
	local light = Theme.light
	mark.wash:SetColorTexture(light[1], light[2], light[3], MARK.wash)
	mark.tip:SetColorTexture(light[1], light[2], light[3], MARK.tip)
	mark.line:SetColorTexture(light[1], light[2], light[3], MARK.line)
	Remark(m, bar)
end

local function HookBar(m, bar)
	if hooked[bar] then return end
	hooked[bar] = true
	hooksecurefunc(bar, "UpdateBarFillTexture", function(self, finished)
		full[self] = finished and true or nil
		if finished and marks[self] then Rest(marks[self]) end
		if m.on and not ns.GameArt() then PaintFill(self) end
	end)
	hooksecurefunc(bar, "UpdateIconShown", function(self)
		if m.on then ShowIcon(self) end
	end)
	-- SetLook changes the layout and resets the name's font.
	hooksecurefunc(bar, "SetLook", function()
		if m.on then m:Refresh() end
	end)
end

local function PaintBar(m, kit, bar)
	HookBar(m, bar)
	local side, gap = Docked(bar)
	-- In a look that wears the game's art the bar is the game's: its frame, fill, spark and letters. Your own is laid
	-- out as the cockpit's row wherever it stands (held by the cockpit or not, as with one row of bars): its name and
	-- time written on the bar, not on a plate under it, and its spell's picture at its left, a square of the bar's
	-- height (the cockpit's size for it, when it holds it). Every other bar is the game's whole.
	worn[bar] = nil
	if ns.GameArt() then
		if bar ~= PlayerCastingBarFrame then
			docked[bar] = nil
			return
		end
		if not side then
			local tall = bar:GetHeight()
			if issecretvalue(tall) or not tall or tall <= 0 then return end
			side, gap = tall, ICON_GAP
		end
		docked[bar] = true
		kit:Hide(bar.TextBorder)
		kit:Place(bar.Icon, side, side, { "RIGHT", bar, "LEFT", -gap, 0 })
		kit:Crop(bar.Icon, unpack(UI.ICON_TRIM))
		kit:Place(bar.Text, 0, nil, { "LEFT", bar, "LEFT", TEXT_IN, 0 })
		kit:Place(bar.CastTimeText, nil, nil, { "RIGHT", bar, "RIGHT", -TEXT_IN, 0 })
		tiles[bar] = nil
		ShowIcon(bar)
		return
	end
	local look = bar.look
	local panel = look == nil and "withIcon" or LOOKS[look]
	if not side and not panel then return end   -- unknown look

	worn[bar] = true
	kit:Hide(bar.TextBorder)
	if side then
		-- In the cockpit the bar is a row of the display's block: the cockpit frames the row (its steel round
		-- the picture and the bar, a hairline between), so the bar has no border and the picture no slot of
		-- its own; the picture is a square of the row's height, its dark rim cropped away.
		docked[bar] = true
		kit:Place(bar.Icon, side, side, { "RIGHT", bar, "LEFT", -gap, 0 })
		kit:Crop(bar.Icon, unpack(UI.ICON_TRIM))
		kit:Place(bar.Text, 0, nil, { "LEFT", bar, "LEFT", TEXT_IN, 0 })
		kit:Place(bar.CastTimeText, nil, nil, { "RIGHT", bar, "RIGHT", -TEXT_IN, 0 })
	else
		docked[bar] = nil
		kit:Plate(bar, { key = panel, panel = true, brackets = false, inset = PANELS[panel], hud = true })
	end
	-- Blizzard's background reaches a pixel past some bars; the track is exactly the bar.
	kit:Art(bar.Background, C.well)
	kit:Track(bar)
	if side then
		kit:Hide(bar.Border)
	else
		kit:Art(bar.Border, Skin.FRAME, { slice = Skin.FRAME_SLICE, color = C.metal })
	end
	PaintFill(bar)

	PaintText(kit, bar.Text, LabelFont, C.text)
	PaintText(kit, bar.CastTimeText, TimeFont, UI.colors.text)

	if side then
		tiles[bar] = nil
	else
		tiles[bar] = kit:Tile(bar, { to = bar.Icon, x = -1, y = -1, well = false, hover = false, icon = bar.Icon })
	end
	ShowIcon(bar)

	for _, key in ipairs(LIGHTS) do
		local light = bar[key]
		if light then kit:Tint(light, Theme.light) end
	end
end

local m = ns.Module({
	id = "castbars",
	title = "Cast bars",
	desc = "The game's cast bars fill in your color. A cast you can't interrupt is gray, and an interrupted one is red.",
	group = "screen",
	-- (A piece of the console while ShyDock's cockpit holds your cast bar: laid out there whenever the console or our
	-- cooldown manager alone is in use, its words in the bar and its icon beside it. In the game's own look only laid
	-- out, its art the game's: PaintBar.)
	console = true, plate = true,
	words = "casting spell",
	options = {
		{ key = "queue", piece = "game.PlayerCastingBarFrame", label = "Next cast mark", default = false,
			desc = "A light at the end of your cast bar marks where you can press your next spell, brighter at the tip for your lag." },
	},

	-- (Your bar's height sets its spell's picture in the game's own look.)
	sized = function() return PlayerCastingBarFrame end,

	Paint = function(m, kit)
		for _, bar in ipairs(Bars()) do PaintBar(m, kit, bar) end
		PaintMark(m)
	end,

	-- A new theme: the colors and the words' faces only. The panel, the icon's slot and the track's hatch follow it on
	-- their own.
	Recolor = function(m, kit)
		for bar in pairs(worn) do
			kit:Art(bar.Background, C.well)
			kit:Track(bar)
			if not docked[bar] then kit:Tint(bar.Border, C.metal, true) end
			PaintFill(bar)
			PaintText(kit, bar.Text, LabelFont, C.text)
			PaintText(kit, bar.CastTimeText, TimeFont, UI.colors.text)
			for _, key in ipairs(LIGHTS) do
				local light = bar[key]
				if light then kit:Tint(light, Theme.light) end
			end
		end
		PaintMark(m)
	end,

	-- The kit doesn't track the fill, a docked bar's icon or the next cast's mark: all are put back here.
	Clear = function(m)
		if not m.on then wipe(worn) end
		for _, bar in ipairs(Bars()) do
			BlizzardFill(bar)
			if docked[bar] then
				docked[bar] = nil
				bar.Icon:SetShown(bar:ShouldIconBeShown() == true)
			end
		end
		for _, mark in pairs(marks) do Rest(mark) end
	end,
})

-- The cockpit moved or changed shape: the bars are dressed again only if it took the cast bar in or let it go,
-- or the icon's size there changed. Its moving alone changes nothing they wear.
local held
Shy:On("SHY_COCKPIT", function()
	if not m.on then return end
	local size, gap = Docked(PlayerCastingBarFrame)
	local now = size and (size .. ":" .. tostring(gap)) or false
	if now == held then return end
	held = now
	m:Refresh()
end)
