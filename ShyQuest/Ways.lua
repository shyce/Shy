-- The small progress box ("plate") at the top of the world map while the paths to your next steps are worked out.
-- It never shows when every path is already known.
--
--   ns.Ways.Update(status)   call after drawing the route lines, with ns.LEGS.status (Pins.lua)

local ADDON, ns = ...
local R = ns.Route
local UI = Shy.UI
local C = UI.colors
local Theme = Shy.Theme
local Maps = Shy.Maps

local Ways = {}
ns.Ways = Ways

local P = {
	pad = 9,
	tall = 24,
	glyph = 14,       -- the spinner and the check
	nameMost = 260,   -- widest the text gets
	gap = 7,          -- between glyph and text
	apart = 8,        -- between text and count
	top = -10,        -- from the map's top edge
	under = 6,        -- gap below the map's note (ns.MapNote)
	line = 2,         -- progress line thickness
	lineIn = 3,       -- progress line inset
	linger = 1.4,     -- seconds it stays once everything is found
	fade = 0.25,      -- seconds, for the plate and for new text
	fill = 0.35,      -- seconds for the line to go from empty to full
}
local CHECK = Shy.MEDIA .. "GlyphCheck"
local WORDS = { finding = "Finding the way to %s", plain = "Finding the way", found = "Ways found", count = "%d/%d" }

local holder, plate
local alpha, want = 0, 0
local doneAt                -- when the last path was found; nil while still working
local active = false        -- there was something to find since the plate last hid
local said                  -- current text
local nameAlpha = 1
local share, shown = 0, 0   -- share of paths found, and what the line shows while it catches up

-- `part` is 0 to 1.
local function Line(part)
	local room = plate:GetWidth() - 2 * P.lineIn
	plate.fill:SetWidth(math.max(0.01, room * part))
	plate.fill:SetShown(part > 0)
end

local function Build()
	-- Maps.Over keeps it on the map in use, the game's or ShyMaps'.
	holder = CreateFrame("Frame", nil, Maps.Canvas():GetCanvasContainer())
	holder:SetSize(1, 1)
	holder:SetFrameStrata("HIGH")
	Maps.Over(holder, "TOP", 0, P.top)
	plate = CreateFrame("Frame", nil, holder)
	plate:SetFrameStrata("HIGH")
	plate:SetHeight(P.tall)
	plate:EnableMouse(false)
	Maps.Top(plate)   -- keeps the map's names clear of it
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
	-- The progress line.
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
	-- Also runs when the map closes, so it starts over next time.
	holder:SetScript("OnHide", function()
		alpha, want, active, doneAt, said, share, shown = 0, 0, false, nil, nil, 0, 0
		plate:SetAlpha(0)
	end)
	holder:SetScript("OnUpdate", Shy.Clocked("frame: ways", function(_, elapsed)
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
		if nameAlpha < 1 then
			nameAlpha = math.min(1, nameAlpha + elapsed / P.fade)
			plate.name:SetAlpha(nameAlpha)
		end
		if shown ~= share then
			local step = elapsed / P.fill
			shown = share > shown and math.min(share, shown + step) or math.max(share, shown - step)
			Line(shown)
		end
	end))
end

-- The leg's destination, or nil.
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
			-- "held" is waiting for its turn.
			found = found + 1
		end
	end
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
	-- The line only animates if the plate is already up.
	share = working == 0 and 1 or found / status.n
	if alpha == 0 then shown = share end
	Line(shown)
	holder:Show()
end
