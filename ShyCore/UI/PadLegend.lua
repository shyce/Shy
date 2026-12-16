-- Shy.UI's look for the game's gamepad legend: the panel at the top left in gamepad mode that says what the pad's
-- keys do now (in the world, a targeting modifier held, both held, in the menus, inspecting the HUD).
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, C = Shy.UI, Shy.UI.colors

-- The game's legend (GamepadPersistentInputLegend, Blizzard_Gamepad) keeps groups of prompts and shows one at a time
-- as its state asks. Ours reads the group shown, word for word and key for key as the game has it, and lays it in
-- the family's housing and glyphs (UI.PadGlyph) in the same corner; the game's own is faded out (its alpha only)
-- while ours stands. Nothing of the game's is written or called: each group's background tells ours, by its own
-- showing and hiding, when to look again (HookScript), and while ours is up the events that change a prompt's words
-- (a target's mark, the pet, the group, a setting) do too. Nothing runs between.
--   UI.PadLegend()   ours (for a look that dresses it, and for tests)
local LEG = {
	GLYPH = 20, ROW = 26, SIDE = 12, TOP = 10, APART = 4, WORDS = 6, COLUMN = 22, RULE = 6, MARK = 15,
	EVENTS = { "PLAYER_TARGET_CHANGED", "RAID_TARGET_UPDATE", "GROUP_ROSTER_UPDATE", "CVAR_UPDATE", "GAME_PAD_ACTIVE_CHANGED" },
	cells = {}, hooked = setmetatable({}, { __mode = "k" }),
	xs = {}, ys = {}, colOf = {}, rowOf = {}, widths = {},
}
local NONE = {}
-- (The game's fields as its templates keep them on its frames: read as they are, never through anything else.)
local function Field(t, key)
	local v = type(t) == "table" and rawget(t, key) or nil
	return type(v) == "table" and v or nil
end

-- The game's words, its color codes taken off (ours inks them).
local function Plain(text)
	if type(text) ~= "string" then return "" end
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- The group the game shows now, and whether it heads its prompts with its first row.
function LEG.Shown(legend)
	local headers = Field(legend, "headers") or NONE
	for name, group in pairs(Field(legend, "groups") or NONE) do
		local back = group[1]
		if back and back:IsShown() then return group, headers[name] == true end
	end
end

-- A cell of ours: up to two glyphs, its words, a target's mark (the raid icon the next press puts on).
function LEG.Cell(i)
	local cell = LEG.cells[i]
	if cell then return cell end
	local panel = LEG.frame
	cell = { glyphs = { UI.PadGlyph(panel, LEG.GLYPH), UI.PadGlyph(panel, LEG.GLYPH) }, text = UI.Text(panel, "", UI.TYPE.label) }
	cell.mark = panel:CreateTexture(nil, "OVERLAY")
	LEG.cells[i] = cell
	return cell
end

-- One of the game's prompts read: its keys, words, whether it can be pressed now, where it stands in its group.
local function Read(entry, cell)
	local n = 0
	for _, icon in ipairs(Field(entry, "InputIcons") or NONE) do
		local key = type(icon) == "table" and rawget(icon, "mappedButtonKey")
		if type(key) == "string" and n < 2 then
			n = n + 1
			cell.keys[n] = key
		end
	end
	cell.keys[n + 1], cell.keys[n + 2] = nil, nil
	local desc = Field(entry, "ControlDescText")
	local fs = Field(desc, "FontString")
	cell.words = Plain(fs and fs:GetText())
	cell.off = desc ~= nil and desc:GetAlpha() < 0.75
	local marker = Field(entry, "MarkerDisplayTexture")
	cell.marker = marker and marker:IsShown() and marker or nil
	local _, _, _, x, y = entry:GetPoint(1)
	cell.x, cell.y = x or 0, y or 0
end

local function Sorted(list, set, after)
	for i = #list, 1, -1 do list[i] = nil end
	for value in pairs(set) do list[#list + 1] = value end
	table.sort(list, after)
	return list
end
local function Up(a, b) return a < b end
local function Down(a, b) return a > b end

-- Ours laid as the game's group stands now, or put away (none shown, out of gamepad mode).
function LEG.Look()
	LEG.due = nil
	local legend = rawget(_G, "GamepadPersistentInputLegend")
	local panel = LEG.frame
	if not (legend and panel) then return end
	local group, headed = nil, false
	local on = UI.PadOn()
	if on then group, headed = LEG.Shown(legend) end
	if not on then legend:SetAlpha(1) end   -- (out of gamepad mode: the game's as it ships)
	if not group then
		panel:Hide()
		return
	end
	-- Its prompts, read: each one's column and row by where the game stood it.
	local used, xs, ys = 0, {}, {}
	for _, entry in ipairs(group) do
		if Field(entry, "InputIcons") then
			used = used + 1
			local cell = LEG.Cell(used)
			cell.keys = cell.keys or {}
			Read(entry, cell)
			xs[cell.x], ys[cell.y] = true, true
		end
	end
	if used == 0 then
		panel:Hide()
		return
	end
	local cols, rows = Sorted(LEG.xs, xs, Up), Sorted(LEG.ys, ys, Down)
	local colOf, rowOf, widths = LEG.colOf, LEG.rowOf, LEG.widths
	wipe(colOf)
	wipe(rowOf)
	wipe(widths)
	for i, x in ipairs(cols) do colOf[x] = i end
	for i, y in ipairs(rows) do rowOf[y] = i end
	-- Each cell laid within itself (its glyphs, its words, its mark), and the widest of each column known.
	local per = UI.Per(panel)
	local function Px(units) return UI.Px(units, per) end
	local headWide = 0
	for i = 1, used do
		local cell = LEG.cells[i]
		local x = 0
		for k = 1, 2 do
			local g, key = cell.glyphs[k], cell.keys[k]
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
	-- The columns side by side, the head (if the group has one) over them all, a rule under it.
	local lefts, left = {}, Px(LEG.SIDE)
	for c = 1, #cols do
		lefts[c] = left
		left = left + (widths[c] or 0) + Px(LEG.COLUMN)
	end
	local width = math.max(left - Px(LEG.COLUMN), Px(LEG.SIDE) + headWide) + Px(LEG.SIDE)
	local row, top = Px(LEG.ROW), Px(LEG.TOP)
	local below = headed and Px(LEG.RULE) * 2 or 0   -- (the rule and its room, under the head)
	for i = 1, used do
		local cell = LEG.cells[i]
		local r = rowOf[cell.y]
		local x0 = cell.head and Px(LEG.SIDE) or lefts[colOf[cell.x]]
		local y0 = top + (r - 1) * row + ((headed and r > 1) and below or 0)
		for k = 1, 2 do
			local g = cell.glyphs[k]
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
		for k = 1, 2 do cell.glyphs[k]:Hide() end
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
	if per then
		local pixels = UI.Pixels(width, per)
		width = (pixels + pixels % 2) / per
	end
	panel:SetSize(width, tall)
	panel:Show()
	legend:SetAlpha(0)   -- (the game's, faded while ours says it: never hidden, its own showing goes on)
	LEG.used = used
end

-- Looked at again the next frame, once however many things asked. (The game's gamepad state changed: gamepad mode
-- came or went, the interface focused or not. The navigation's frames are looked over too: PAD.Sweep.)
function LEG.Soon()
	if P.PAD and UI.PadOn() then P.PAD.SweepSoon() end
	if LEG.due then return end
	LEG.due = true
	C_Timer.After(0, LEG.Look)
end

-- Ours, made once the game's legend has its groups (as its variables load: before login is over).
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
		-- While it shows: what changes a prompt's words or keys, as the game's own prompts hear it.
		panel:SetScript("OnShow", function(self)
			for _, event in ipairs(LEG.EVENTS) do self:RegisterEvent(event) end
			self:RegisterUnitEvent("UNIT_PET", "player")
		end)
		panel:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
		panel:SetScript("OnEvent", LEG.Soon)
		panel.cells = LEG.cells   -- (what it lays, each { glyphs, text, mark }: for a look that dresses it, and tests)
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
