-- Shows ways as they are found. While the ground is still working out any of the route's legs on the world map,
-- a small plate stands at the top of the map, on the game's map and in ShyMaps' window alike: its spinner turns,
-- it names the place whose way is being found and counts how many are in, and a hairline along its foot fills
-- as they come. Once the last is in it shows a check a moment and goes. A map opened with every way already
-- known shows no plate.
--
--   ns.Ways.Update(status)   the legs as LayLegs left them (ns.LEGS.status)

local ADDON, ns = ...
local R = ns.Route
local UI = Shy.UI
local C = UI.colors
local Theme = Shy.Theme
local Maps = Shy.Maps

local Ways = {}
ns.Ways = Ways

local P = {
	pad = 9,          -- inside the plate
	tall = 24,        -- the plate's height
	glyph = 14,       -- its spinner, or its check
	nameMost = 260,   -- the widest its words stand
	gap = 7,          -- between the glyph and the words
	apart = 8,        -- between the words and the count
	top = -10,        -- down from the map's top edge
	under = 6,        -- under the map's note, while that shows
	line = 2,         -- the hairline along its foot
	lineIn = 3,       -- in from the plate's sides and foot
	linger = 1.4,     -- seconds it stays once every way is found
	fade = 0.25,      -- seconds it takes to come and go, and its words to give way to the next
	fill = 0.35,      -- seconds the hairline takes to reach its new length
}
local CHECK = Shy.MEDIA .. "GlyphCheck"
local WORDS = { finding = "Finding the way to %s", plain = "Finding the way", found = "Ways found", count = "%d/%d" }

local holder, plate
local alpha, want = 0, 0
local doneAt                -- when the last way came in; nil while one is still being worked out
local active = false        -- a way was being worked out since the plate last went
local said                  -- the words it shows now
local nameAlpha = 1
local share, shown = 0, 0   -- the share of ways found, and the share the hairline shows now

-- The hairline's length for a share of the plate's inside.
local function Line(part)
	local room = plate:GetWidth() - 2 * P.lineIn
	plate.fill:SetWidth(math.max(0.01, room * part))
	plate.fill:SetShown(part > 0)
end

local function Build()
	-- (Over the map of whatever draws it, the game or ShyMaps: Shy.Maps.Over. In ShyMaps' window that is the map's
	-- own area, under the window's header and the breadcrumb.)
	holder = CreateFrame("Frame", nil, Maps.Canvas():GetCanvasContainer())
	holder:SetSize(1, 1)
	holder:SetFrameStrata("HIGH")
	Maps.Over(holder, "TOP", 0, P.top)
	plate = CreateFrame("Frame", nil, holder)
	plate:SetFrameStrata("HIGH")
	plate:SetHeight(P.tall)
	plate:EnableMouse(false)
	-- (The map's names stand under it.)
	Maps.Top(plate)
	UI.Panel(plate, { brackets = false })
	plate.spin = UI.Spinner(plate, P.glyph)
	plate.spin:SetPoint("LEFT", P.pad, 0)
	plate.done = plate:CreateTexture(nil, "ARTWORK")
	UI.Mipped(plate.done, CHECK)
	plate.done:SetSize(P.glyph, P.glyph)
	plate.done:SetPoint("CENTER", plate.spin, "CENTER")
	UI.Tint(plate.done, Shy.Skin.colors.on)
	plate.name = UI.Text(plate, "", UI.TYPE.body, false, C.text)
	plate.name:SetPoint("LEFT", plate.spin, "RIGHT", P.gap, 0)
	plate.name:SetWordWrap(false)
	plate.count = UI.Text(plate, "", UI.TYPE.note, false, C.dim)
	plate.count:SetPoint("LEFT", plate.name, "RIGHT", P.apart, 0)
	-- How far along: a hairline in your color over a faint track, along the plate's foot.
	plate.track = plate:CreateTexture(nil, "ARTWORK")
	plate.track:SetColorTexture(1, 1, 1, 1)
	plate.track:SetPoint("BOTTOMLEFT", P.lineIn, P.lineIn)
	plate.track:SetPoint("BOTTOMRIGHT", -P.lineIn, P.lineIn)
	plate.track:SetHeight(P.line)
	Theme.Tint(plate.track, C.dim, 0.25)
	plate.fill = plate:CreateTexture(nil, "ARTWORK", nil, 1)
	plate.fill:SetColorTexture(1, 1, 1, 1)
	plate.fill:SetPoint("BOTTOMLEFT", plate.track, "BOTTOMLEFT")
	plate.fill:SetHeight(P.line)
	Theme.Tint(plate.fill, Theme.Accent, 1)
	plate:SetAlpha(0)
	holder:Hide()
	-- (The map closed: it starts afresh at the next opening.)
	holder:SetScript("OnHide", function()
		alpha, want, active, doneAt, said, share, shown = 0, 0, false, nil, nil, 0, 0
		plate:SetAlpha(0)
	end)
	holder:SetScript("OnUpdate", Shy.Clocked("frame: ways", function(_, elapsed)
		-- Under the map's note while that shows.
		local note = ns.MapNote
		local below = note and note:IsShown() and -(note:GetHeight() + P.under) or 0
		if plate.below ~= below then
			plate.below = below
			plate:ClearAllPoints()
			plate:SetPoint("TOP", holder, "TOP", 0, below)
		end
		if doneAt and GetTime() - doneAt >= P.linger then want, active = 0, false end
		if alpha ~= want then
			alpha = want > alpha and math.min(1, alpha + elapsed / P.fade) or math.max(0, alpha - elapsed / P.fade)
			plate:SetAlpha(alpha)
			if alpha == 0 then
				holder:Hide()
				return
			end
		end
		-- New words come in over a moment.
		if nameAlpha < 1 then
			nameAlpha = math.min(1, nameAlpha + elapsed / P.fade)
			plate.name:SetAlpha(nameAlpha)
		end
		-- The hairline eases to its new length.
		if shown ~= share then
			local step = elapsed / P.fill
			shown = share > shown and math.min(share, shown + step) or math.max(share, shown - step)
			Line(shown)
		end
	end))
end

-- The place a leg leads to, as the route names it.
local function Name(leg)
	local ok, title = pcall(R.Describe, leg.stop)
	return ok and title or nil
end

function Ways.Update(status)
	local working, found, first = 0, 0, nil
	for i = 1, status.n do
		local leg = status[i]
		if leg.state == "working" then
			working = working + 1
			first = first or leg
		elseif leg.state ~= nil and leg.state ~= "held" then
			-- (One not begun yet, waiting its turn, is not found.)
			found = found + 1
		end
	end
	-- Nothing being worked out, and nothing was since the plate last went: nothing to say.
	if working == 0 and not active then return end
	if status.n == 0 then
		want, active = 0, false
		return
	end
	if not plate then Build() end
	if working > 0 then
		active, doneAt, want = true, nil, 1
	elseif not doneAt then
		doneAt = GetTime()
	end
	local name = first and Name(first)
	local words = not first and WORDS.found or name and WORDS.finding:format(name) or WORDS.plain
	local resized = false
	if words ~= said then
		said = words
		plate.name:SetText(words)
		nameAlpha = alpha > 0 and 0 or 1
		plate.name:SetAlpha(nameAlpha)
		resized = true
	end
	plate.spin:SetShown(working > 0)
	plate.done:SetShown(working == 0)
	if plate.foundCount ~= found or plate.totalCount ~= status.n then
		plate.foundCount, plate.totalCount = found, status.n
		plate.count:SetText(WORDS.count:format(found, status.n))
		resized = true
	end
	if resized then
		plate.name:SetWidth(0)
		local wide = math.min(P.nameMost, plate.name:GetStringWidth())
		plate.name:SetWidth(wide)
		plate:SetWidth(P.pad + P.glyph + P.gap + wide + P.apart + plate.count:GetStringWidth() + P.pad + 2)
	end
	-- (A plate coming up starts its hairline where it stands; one up already eases there.)
	share = working == 0 and 1 or found / status.n
	if alpha == 0 then shown = share end
	Line(shown)
	holder:Show()
end
