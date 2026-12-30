-- The journal's 3D boss model and ability rows. A row has the spell's icon and name, when it's cast, tags like
-- "Interrupt it" (J.Cues), what to do about it, and a description. Its height depends on the text.
--   Boss.Stage(parent, bare) -> stage   the model. stage:Set(look) takes a J.Look and returns whether there's
--                                       anything to show. bare: no background
--   Boss.Lay(parent, y, width, spells, x) -> y   adds rows from J.Spells at y and returns the y below them
--   Boss.Clear(parent)                  hides every row on a page
--   Boss.OnLate(fn)                     fn runs when a missing description has loaded. The rows need laying out again

local ADDON, ns = ...
local J = ns.Dungeons
local UI = Shy.UI
local C = UI.colors
local Slot = Shy.Slot

ns.Journal = ns.Journal or {}
local Boss = {}
ns.Journal.Boss = Boss

local L = {
	icon = 24, pad = 4, words = 8,    -- words: from the icon to the text
	top = 4, foot = 5,                -- space above the first line and below the last
	name = 14, line = 13,             -- height of the name, and of the timing when it's on a separate line
	pillGap = 4, pillRow = 19,        -- space between tags, and the height of a line of them
	says = 12,                        -- smallest height of the description
	least = 32,                       -- smallest height of a row
	gap = 0,
	apart = 12,                       -- space between the name and the timing on one line
	turn = 0.35,                      -- how fast the model turns, in radians a second
}

local pools = {}

function Boss.Stage(parent, bare)
	local stage = CreateFrame("Frame", nil, parent)
	if not bare then UI.Skin(stage, C.row, C.rowEdge) end
	stage.view = Shy.Model.New(stage)
	stage.view:SetPoint("TOPLEFT", 2, -2)
	stage.view:SetPoint("BOTTOMRIGHT", -2, 2)
	stage.view.turn = L.turn
	function stage:Set(look)
		self.view:Set(look)
		self:SetShown(look ~= nil)
		return look ~= nil
	end
	return stage
end

-- Lays out one row. Returns its height, and whether it has a description.
local function Lay(row, width)
	local data = row.data
	local info = C_Spell.GetSpellInfo(data.spell)
	row.icon:SetTexture(info and info.iconID or C_Spell.GetSpellTexture(data.spell))
	row.name:SetText(info and info.name or "")
	local says = J.Says(data.spell)
	local when = data.said or J.When(data) or ""
	local room = width - L.pad - L.icon - L.words - 12
	local x = L.pad + L.icon + L.words
	local y = L.top

	-- The timing goes at the end of the name's line, or below it if both don't fit.
	row.when:SetText(when)
	local nameW, whenW = row.name:GetUnboundedStringWidth(), row.when:GetUnboundedStringWidth()
	local beside = when ~= "" and nameW + L.apart + whenW <= room
	row.name:ClearAllPoints()
	row.name:SetPoint("TOPLEFT", x, -y)
	row.name:SetWidth(beside and room - whenW - L.apart or room)
	row.when:ClearAllPoints()
	y = y + L.name
	if beside then
		row.when:SetPoint("TOPRIGHT", row, "TOPLEFT", x + room, -(L.top + 1))
		row.when:SetWidth(whenW + 2)
		row.when:SetJustifyH("RIGHT")
	elseif when ~= "" then
		row.when:SetPoint("TOPLEFT", x, -y - 1)
		row.when:SetWidth(room)
		row.when:SetJustifyH("LEFT")
		y = y + L.line
	end
	row.when:SetShown(when ~= "")

	-- Tags, wrapped over as many lines as they need.
	local cues = J.Cues(data)
	local px, lines = 0, #cues > 0 and 1 or 0
	for i, cue in ipairs(cues) do
		local pill = row.pills[i]
		if not pill then
			pill = UI.Badge(row)
			row.pills[i] = pill
		end
		pill:Set({ text = cue.words, color = cue.color })
		local w = pill:GetWidth()
		if px > 0 and px + w > room then
			px, lines = 0, lines + 1
		end
		pill:ClearAllPoints()
		pill:SetPoint("TOPLEFT", x + px, -(y + 3 + (lines - 1) * L.pillRow))
		pill:Show()
		px = px + w + L.pillGap
	end
	for i = #cues + 1, #row.pills do row.pills[i]:Hide() end
	y = y + lines * L.pillRow

	row.tip:SetShown(data.tip ~= nil)
	if data.tip then
		row.tip:ClearAllPoints()
		row.tip:SetPoint("TOPLEFT", x, -(y + 3))
		row.tip:SetWidth(room)
		row.tip:SetText(data.tip)
		y = y + 3 + math.max(L.says, math.ceil(row.tip:GetStringHeight() or 0))
	end
	local said = says ~= ""
	row.says:SetShown(said)
	if said then
		row.says:ClearAllPoints()
		row.says:SetPoint("TOPLEFT", x, -(y + 3))
		row.says:SetWidth(room)
		row.says:SetText(says)
		y = y + 3 + math.max(L.says, math.ceil(row.says:GetStringHeight() or 0))
	end
	local tall = math.max(L.least, y + L.foot)
	-- A single line is centered on the icon.
	if lines == 0 and not said and not data.tip and (beside or when == "") then
		row.name:ClearAllPoints()
		row.name:SetPoint("LEFT", x, 0)
		if beside then
			row.when:ClearAllPoints()
			row.when:SetPoint("RIGHT", row, "LEFT", x + room, 0)
		end
	end
	row.icon:ClearAllPoints()
	row.icon:SetPoint("TOPLEFT", L.pad, -math.min(L.top, (tall - L.icon) / 2))
	row:SetHeight(tall)
	return tall, said
end

local function Make(parent)
	local row = CreateFrame("Button", nil, parent)
	ns.Journal.Line(row)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(L.icon, L.icon)
	row.slot = Slot.New(row, { to = row.icon, icon = row.icon, hover = false })
	row.name = UI.Text(row, "", UI.TYPE.body, false, C.head)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.when = UI.Text(row, "", UI.TYPE.small, false, C.dim)
	row.when:SetWordWrap(false)
	row.says = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.says:SetJustifyH("LEFT")
	row.says:SetJustifyV("TOP")
	row.says:SetWordWrap(true)
	row.tip = UI.Text(row, "", UI.TYPE.note, false, C.text)
	row.tip:SetJustifyH("LEFT")
	row.tip:SetWordWrap(true)
	row.pills = {}
	row:SetScript("OnEnter", function(self)
		self:Glow(true)
		UI.GameTipAt(self):SetSpellByID(self.data.spell)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function(self)
		self:Glow(false)
		GameTooltip:Hide()
	end)
	return row
end

function Boss.Clear(parent)
	local pool = pools[parent]
	if not pool then return end
	for _, row in ipairs(pool) do
		row.data = nil
		row:Hide()
	end
	pool.used = 0
end

-- Merges spells with the same name and cues, like ranks used at different health, into one row that lists each
-- timing: "Below 60%, 40% and 20% health".
local function Together(spells)
	local out, by = {}, {}
	for _, data in ipairs(spells) do
		local info = C_Spell.GetSpellInfo(data.spell)
		local key = (info and info.name or tostring(data.spell)) .. "|" .. data.cues
		local first = by[key]
		if not first then
			first = { spell = data.spell, when = data.when, a = data.a, b = data.b, cues = data.cues, tip = data.tip, all = {} }
			by[key] = first
			out[#out + 1] = first
		end
		first.all[#first.all + 1] = data
	end
	for _, first in ipairs(out) do
		if #first.all > 1 then
			local shares, whens, seen = {}, {}, {}
			for _, data in ipairs(first.all) do
				if data.when == "h" and data.a > 0 then shares[#shares + 1] = data.a .. "%" end
				local when = J.When(data)
				if when and not seen[when] then
					seen[when] = true
					whens[#whens + 1] = when
				end
			end
			if #shares == #first.all then
				first.said = "Below " .. table.concat(shares, ", ", 1, #shares - 1) .. " and " .. shares[#shares] .. " health"
			elseif #whens > 0 then
				first.said = table.concat(whens, ", ")
			end
		end
	end
	return out
end

function Boss.Lay(parent, y, width, spells, x)
	local pool = pools[parent]
	if not pool then
		pool = { used = 0 }
		pools[parent] = pool
	end
	for _, data in ipairs(Together(spells)) do
		pool.used = pool.used + 1
		local row = pool[pool.used]
		if not row then
			row = Make(parent)
			pool[pool.used] = row
		end
		row.data = data
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", x or 0, -y)
		row:SetWidth(width)
		local tall, said = Lay(row, width)
		if not said then
			-- Still loading. The row will be taller, so the whole page is laid out again.
			Shy.Load.Spell(data.spell, function()
				if row.data == data and J.Says(data.spell) ~= "" and Boss.late then Boss.late() end
			end)
		end
		row:Show()
		y = y + tall + L.gap
	end
	return y
end

function Boss.OnLate(fn)
	Boss.late = fn
end
