-- Part of Shy.UI: draws the game's gamepad legend in the theme's look. That's the panel at the top left in gamepad mode that
-- says what the buttons do right now. UI.lua lists all the parts.

local _, ns = ...
local P = ns.ui
local UI, C = Shy.UI, Shy.UI.colors

-- The game's legend (GamepadPersistentInputLegend) has groups of prompts and shows one at a time. This copies the shown
-- group's text and buttons into our panel and sets the game's legend to alpha 0. Only its alpha is touched. It updates
-- when a group's background shows or hides, and on the events in EVENTS while ours is up.
--   UI.PadLegend() -> our panel, or nil before login. panel.cells: a list of { glyphs, text, mark }
-- GLYPH to MARK are sizes and gaps. MARK is the raid target icon next to some prompts.
local LEG = {
	GLYPH = 20, ROW = 26, SIDE = 12, TOP = 10, APART = 4, WORDS = 6, COLUMN = 22, RULE = 6, MARK = 15,
	EVENTS = { "PLAYER_TARGET_CHANGED", "RAID_TARGET_UPDATE", "GROUP_ROSTER_UPDATE", "CVAR_UPDATE", "GAME_PAD_ACTIVE_CHANGED" },
	cells = {}, hooked = setmetatable({}, { __mode = "k" }),
	xs = {}, ys = {}, setX = {}, setY = {}, colOf = {}, rowOf = {}, widths = {},   -- LEG.Look refills these
}
local NONE = {}
-- Returns a field of a game frame if it's a table.
local function Field(t, key)
	local v = type(t) == "table" and rawget(t, key) or nil
	return type(v) == "table" and v or nil
end

-- Removes color codes, because we color the text ourselves.
local function Plain(text)
	if type(text) ~= "string" then return "" end
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- Returns the group the game shows now, whether its first row is a header, and its name.
function LEG.Shown(legend)
	local headers = Field(legend, "headers") or NONE
	for name, group in pairs(Field(legend, "groups") or NONE) do
		local back = group[1]
		if back and back:IsShown() then return group, headers[name] == true, name end
	end
end

-- Returns our cell for one prompt: up to two button icons, text, and the raid target icon the next press sets. LEG.Paging
-- adds a third icon to the cell it fills.
function LEG.Cell(i)
	local cell = LEG.cells[i]
	if cell then return cell end
	local panel = LEG.frame
	cell = { keys = {}, glyphs = { UI.PadGlyph(panel, LEG.GLYPH), UI.PadGlyph(panel, LEG.GLYPH) }, text = UI.Text(panel, "", UI.TYPE.label) }
	cell.mark = panel:CreateTexture(nil, "OVERLAY")
	LEG.cells[i] = cell
	return cell
end

-- Copies one of the game's prompts into a cell. off: it can't be pressed now, which the game shows by fading its text.
local function Read(entry, cell)
	local n = 0
	for _, icon in ipairs(Field(entry, "InputIcons") or NONE) do
		local key = type(icon) == "table" and rawget(icon, "mappedButtonKey")
		if type(key) == "string" and n < 2 then
			n = n + 1
			cell.keys[n] = key
		end
	end
	for k = n + 1, #cell.keys do cell.keys[k] = nil end
	local desc = Field(entry, "ControlDescText")
	local fs = Field(desc, "FontString")
	cell.words = Plain(fs and fs:GetText())
	cell.off = desc ~= nil and desc:GetAlpha() < 0.75
	local marker = Field(entry, "MarkerDisplayTexture")
	cell.marker = marker and marker:IsShown() and marker or nil
	local _, _, _, x, y = entry:GetPoint(1)
	cell.x, cell.y = x or 0, y or 0
end

-- The game names the buttons that change the action page only while both shoulder buttons are held (its MODIFIER group: the
-- held buttons first, then the next page). This fills a cell with all three, to show at rest too, on a row below `low`.
-- Returns false if the game's group isn't laid out like that.
function LEG.Paging(legend, i, x, low)
	local group = Field(Field(legend, "groups"), "MODIFIER")
	local held, press = Field(group, 2), Field(group, 3)
	if not (held and press) then return false end
	local cell = LEG.Cell(i)
	Read(press, cell)
	local key = cell.keys[1]
	if not key or cell.words ~= PROMPT_NEXT_ACTION_PAGE then return false end
	local words = cell.words
	Read(held, cell)
	cell.glyphs[3] = cell.glyphs[3] or UI.PadGlyph(LEG.frame, LEG.GLYPH)
	cell.keys[#cell.keys + 1] = key
	cell.words, cell.off, cell.marker = words, false, nil
	cell.x, cell.y = x, low - 1
	return true
end

-- Refills `list` with the keys of `set`, sorted.
local function Sorted(list, set, after)
	for i = #list, 1, -1 do list[i] = nil end
	for value in pairs(set) do list[#list + 1] = value end
	table.sort(list, after)
	return list
end
local function Up(a, b) return a < b end
local function Down(a, b) return a > b end

-- Lays out our panel to match the game's, or hides it.
function LEG.Look()
	LEG.due = nil
	local legend = rawget(_G, "GamepadPersistentInputLegend")
	local panel = LEG.frame
	if not (legend and panel) then return end
	local group, headed, name = nil, false, nil
	local on = UI.PadOn()
	if on then group, headed, name = LEG.Shown(legend) end
	if not on then legend:SetAlpha(1) end
	if not group then
		panel:Hide()
		return
	end
	-- Prompts the game placed at the same x are a column, at the same y a row.
	local used, xs, ys = 0, wipe(LEG.setX), wipe(LEG.setY)
	local first, low = 0, 0
	for _, entry in ipairs(group) do
		if Field(entry, "InputIcons") then
			used = used + 1
			local cell = LEG.Cell(used)
			Read(entry, cell)
			xs[cell.x], ys[cell.y] = true, true
			if used == 1 then first = cell.x end
			low = math.min(low, cell.y)
		end
	end
	if used == 0 then
		panel:Hide()
		return
	end
	if name == "GAMEPLAY" and LEG.Paging(legend, used + 1, first, low) then
		used = used + 1
		ys[low - 1] = true
	end
	local cols, rows = Sorted(LEG.xs, xs, Up), Sorted(LEG.ys, ys, Down)
	local colOf, rowOf, widths = LEG.colOf, LEG.rowOf, LEG.widths
	wipe(colOf)
	wipe(rowOf)
	wipe(widths)
	for i, x in ipairs(cols) do colOf[x] = i end
	for i, y in ipairs(rows) do rowOf[y] = i end
	-- Works out each cell's inner positions and each column's width.
	local per = UI.Per(panel)
	local function Px(units) return UI.Px(units, per) end
	local headWide = 0
	for i = 1, used do
		local cell = LEG.cells[i]
		local x = 0
		for k, g in ipairs(cell.glyphs) do
			local key = cell.keys[k]
			g:SetShown(key ~= nil)
			if key then
				local w, inset = g:Set(key)
				g.at, g.inset = x, inset
				g:SetAlpha(cell.off and 0.5 or 1)
				x = x + w + Px(LEG.APART)
			end
		end
		x = x - Px(LEG.APART) + Px(LEG.WORDS)
		local head = headed and rowOf[cell.y] == 1
		cell.head = head
		cell.text:SetText(cell.words)
		UI.Ink(cell.text, head and C.head or (cell.off and C.dim or C.text))
		cell.wordsAt = x
		local wide = cell.text:GetStringWidth() or 0
		if issecretvalue(wide) or type(wide) ~= "number" then wide = 0 end
		x = x + Px(wide)
		cell.mark:SetShown(cell.marker ~= nil)
		if cell.marker then
			cell.mark:SetTexture(cell.marker:GetTexture())
			cell.mark:SetTexCoord(cell.marker:GetTexCoord())
			cell.mark:SetSize(Px(LEG.MARK), Px(LEG.MARK))
			cell.markAt = x + Px(LEG.WORDS)
			x = cell.markAt + Px(LEG.MARK)
		end
		cell.wide = x
		if head then
			headWide = math.max(headWide, x)
		else
			local c = colOf[cell.x]
			widths[c] = math.max(widths[c] or 0, x)
		end
	end
	-- Places the columns side by side. A header goes above all of them, with a rule below it.
	local lefts, left = {}, Px(LEG.SIDE)
	for c = 1, #cols do
		lefts[c] = left
		left = left + (widths[c] or 0) + Px(LEG.COLUMN)
	end
	local width = math.max(left - Px(LEG.COLUMN), Px(LEG.SIDE) + headWide) + Px(LEG.SIDE)
	local row, top = Px(LEG.ROW), Px(LEG.TOP)
	local below = headed and Px(LEG.RULE) * 2 or 0   -- space for the rule
	for i = 1, used do
		local cell = LEG.cells[i]
		local r = rowOf[cell.y]
		local x0 = cell.head and Px(LEG.SIDE) or lefts[colOf[cell.x]]
		local y0 = top + (r - 1) * row + ((headed and r > 1) and below or 0)
		for k, g in ipairs(cell.glyphs) do
			if cell.keys[k] then
				g:ClearAllPoints()
				g:SetPoint("TOPLEFT", panel, "TOPLEFT", x0 + g.at - g.inset, -(y0 + Px((LEG.ROW - g:GetHeight()) / 2)))
			end
		end
		local high = cell.text:GetStringHeight() or 0
		if issecretvalue(high) or type(high) ~= "number" then high = 0 end
		cell.text:ClearAllPoints()
		cell.text:SetPoint("TOPLEFT", panel, "TOPLEFT", x0 + cell.wordsAt, -(y0 + Px((LEG.ROW - high) / 2)))
		cell.text:Show()
		if cell.marker then
			cell.mark:ClearAllPoints()
			cell.mark:SetPoint("TOPLEFT", panel, "TOPLEFT", x0 + cell.markAt, -(y0 + Px((LEG.ROW - LEG.MARK) / 2)))
		end
	end
	for i = used + 1, #LEG.cells do
		local cell = LEG.cells[i]
		for _, g in ipairs(cell.glyphs) do g:Hide() end
		cell.text:Hide()
		cell.mark:Hide()
	end
	LEG.rule:SetShown(headed)
	if headed then
		LEG.rule:ClearAllPoints()
		LEG.rule:SetPoint("TOPLEFT", panel, "TOPLEFT", Px(LEG.SIDE), -(top + row + Px(LEG.RULE) - UI.Px(1, per, 1)))
		LEG.rule:SetSize(width - Px(LEG.SIDE) * 2, UI.Px(1, per, 1))
	end
	local tall = top * 2 + #rows * row + below
	-- Rounds the width to an even number of screen pixels.
	if per then
		local pixels = UI.Pixels(width, per)
		width = (pixels + pixels % 2) / per
	end
	panel:SetSize(width, tall)
	panel:Show()
	legend:SetAlpha(0)   -- never hidden, because its groups' OnShow and OnHide drive ours
	LEG.used = used
end

-- Updates next frame, once per frame at most. The legend changing also means the gamepad's state changed, so this is a good
-- time for the sweep in UI\Gamepad.lua.
function LEG.Soon()
	if P.PAD and UI.PadOn() then P.PAD.SweepSoon() end
	if LEG.due then return end
	LEG.due = true
	C_Timer.After(0, LEG.Look)
end

-- Runs at login, when the game's legend has its groups.
function LEG.Make()
	local legend = rawget(_G, "GamepadPersistentInputLegend")
	local groups = Field(legend, "groups")
	if not groups then return end
	if not LEG.frame then
		local panel = CreateFrame("Frame", nil, UIParent)
		panel:SetFrameStrata("LOW")
		panel:EnableMouse(false)
		panel:SetPoint("TOPLEFT", legend, "TOPLEFT", 0, 0)
		UI.Panel(panel, { hud = true, mini = true, read = true, brackets = false, line = false })
		LEG.rule = panel:CreateTexture(nil, "ARTWORK")
		UI.Paint(LEG.rule, C.border)
		panel:Hide()
		panel:SetScript("OnShow", function(self)
			for _, event in ipairs(LEG.EVENTS) do self:RegisterEvent(event) end
			self:RegisterUnitEvent("UNIT_PET", "player")
		end)
		panel:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
		panel:SetScript("OnEvent", LEG.Soon)
		panel.cells = LEG.cells
		LEG.frame = panel
	end
	for _, group in pairs(groups) do
		local back = group[1]
		if back and not LEG.hooked[back] then
			LEG.hooked[back] = true
			back:HookScript("OnShow", LEG.Soon)
			back:HookScript("OnHide", LEG.Soon)
		end
	end
	LEG.Look()
end

function UI.PadLegend() return LEG.frame end

Shy:On("SHY_LOGIN", LEG.Make)
Shy:On("SHY_THEME", function() if LEG.frame and LEG.frame:IsShown() then LEG.Soon() end end)
Shy:On("SHY_FONT", function() if LEG.frame and LEG.frame:IsShown() then LEG.Soon() end end)

P.LEG = LEG
