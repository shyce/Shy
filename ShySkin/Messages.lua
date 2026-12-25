-- Shows the game's messages (UIErrorsFrame) our way: quest progress, "Inventory is full", server messages.
-- UIErrorsFrame is only hidden. It still decides what is shown and plays the sounds, and we hook its AddMessage.
--
-- Quest progress gets a row here with an icon and a bar that fills up, in a list at the top of the screen (Shy.Top).
-- Everything else goes to the notice at the top (Shy.Notices.Voice, see Head). Without that it gets a row too.
--
-- Rows go through these states: "in" (fading in), "hold", "out" (fading out). "leave": pushed out by a newer row.
--
--   ns.Messages.Sample(parent)   -- a frame with example rows
--   ns.Messages.Live()           -- { { key, text, tone, glyph, have, need, done, sample, row }, ... }

local ADDON, ns = ...
local UI, Theme, HUD = Shy.UI, Shy.Theme, Shy.HUD
local C = UI.colors

local M = {}
ns.Messages = M

local ROWS = 3
local CELL = Shy.Top.Make.CELL
local ROW, RULE = CELL.ROW, CELL.RULE
local WIDTH = 340                           -- widest a row gets. Rows with secret text always have this width
local LEAST = 160                           -- narrowest
local HOLD = { progress = 4, done = 5, info = 3, error = 2.5, system = 3.5 }   -- seconds a row stays
local IN, OUT, QUICK = UI.MOTION.fade, 0.5, UI.MOTION.fade   -- seconds to fade in, out, and out when pushed out
local SETTLE = 14                           -- how fast a row moves to its place, per second
local FILL, PULSE, GLEAM = 0.3, 0.6, 0.8    -- seconds: filling the bar, the flash of a new message, the shine when done
local SAMPLE = { { "ERR_QUEST_ADD_ITEM_SII", "Linen Cloth", 5, 8 }, { "ERR_QUEST_ADD_KILL_SII", "Kobold Vermin", 8, 8 }, { "ERR_INV_FULL" } }

local box, tray
local live, leaving = {}, {}
local pool = {}
local failed                                -- only the first error is reported

-- Reading a message

-- Turns a format string of the game's, like "%s: %d/%d", into a Lua pattern. Also returns its values' types in order,
-- as "s" or "d".
local function Pattern(format)
	local order = {}
	local p = format:gsub("%%%d+%$([sd])", "\1%1"):gsub("%%([sd])", "\1%1")
	for kind in p:gmatch("\1([sd])") do order[#order + 1] = kind end
	p = p:gsub("[%%%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
	p = p:gsub("\1s", "(.-)"):gsub("\1d", "(%%d+)")
	return "^" .. p .. "$", order
end

-- Kills go before items, because "%s slain: %d/%d" would also match the item pattern.
local FORMS = {
	{ key = "ERR_QUEST_ADD_KILL_SII", glyph = "kill" },
	{ key = "ERR_QUEST_ADD_PLAYER_KILL_SII", glyph = "kill" },
	{ key = "ERR_QUEST_ADD_ITEM_SII", glyph = "loot" },
	{ key = "ERR_QUEST_ADD_FOUND_SII", glyph = "go" },
	{ key = "ERR_QUEST_OBJECTIVE_COMPLETE_S", done = true },
}
local forms

local function Forms()
	if forms then return forms end
	forms = {}
	for _, def in ipairs(FORMS) do
		local format = _G[def.key]
		if type(format) == "string" then
			local pattern, order = Pattern(format)
			forms[#forms + 1] = { pattern = pattern, order = order, glyph = def.glyph, done = def.done }
		end
	end
	return forms
end

-- Removes the count: "Linen Cloth: 5/8" becomes "Linen Cloth".
local function Label(text)
	local label = text:gsub("%s*%d+%s*/%s*%d+%s*$", ""):gsub("[%s:]+$", "")
	return label ~= "" and label or text
end

-- Returns { label, glyph, have, need, done } for quest progress, nil for other messages.
-- unnamed: it's the plain "Objective Complete.", which doesn't say which one.
function M.Read(text)
	if text == _G.ERR_QUEST_UNKNOWN_COMPLETE then return { label = text, done = true, unnamed = true } end
	for _, form in ipairs(Forms()) do
		local values = { text:match(form.pattern) }
		if #values > 0 then
			if form.done then return { label = values[1], done = true } end
			local numbers = {}
			for i, kind in ipairs(form.order) do
				if kind == "d" then numbers[#numbers + 1] = tonumber(values[i]) end
			end
			local have, need = numbers[1], numbers[2]
			if have and need then
				return { label = Label(text), glyph = form.glyph, have = have, need = need, done = need > 0 and have >= need }
			end
		end
	end
end

local function Near(a, b) return math.abs(a - b) < 0.02 end

-- What kind of message it is, judged by its color: red is "error", yellow is "info", others are "system".
local function Tone(r, g, b)
	if type(r) ~= "number" or issecretvalue(r) or issecretvalue(g) or issecretvalue(b) then return "info" end
	local rr, rg, rb = RED_FONT_COLOR:GetRGB()
	if Near(r, rr) and Near(g, rg) and Near(b, rb) then return "error" end
	local yr, yg, yb = YELLOW_FONT_COLOR:GetRGB()
	if Near(r, yr) and Near(g, yg) and Near(b, yb) then return "info" end
	return "system"
end

-- Drawing a row

-- share: how full the bar is. pulse: strength of the flash. gleam: progress of the shine. All 0 to 1.
local function NewRow(parent)
	local row = Shy.Top.Make.Cell(parent)
	row.alpha, row.share, row.pulse = 0, 0, 0
	return row
end

-- A lighter red, for text.
local function ErrorInk()
	local r, g, b = C.bad[1], C.bad[2], C.bad[3]
	return r + (1 - r) * 0.55, g + (1 - g) * 0.55, b + (1 - b) * 0.55
end

-- Sets a row's text, icon and colors.
--   d          { text, tone, color, glyph, have, need, done, progress }. progress: it's quest progress
--   row.need   (set here) the width it needs
local function Dress(row, d)
	local need
	if d.progress then
		-- Shy.Kinds: ShyQuest's icons and colors for kill, loot and so on. nil without ShyQuest.
		local kind = Shy.Kinds and d.glyph and Shy.Kinds[d.glyph]
		need = row:Set({ sign = d.done and "check" or (d.glyph or "loot"),
			color = d.done and C.good or kind and kind.color or Theme.Accent, name = d.text,
			right = d.need and (d.have .. "/" .. d.need) or "", rightColor = d.done and C.good or C.head,
			fill = d.done and C.good or Theme.Accent })
	else
		local tone = d.tone
		need = row:Set({ tab = false, said = d.text,
			saidColor = tone == "error" and ErrorInk or tone == "system" and d.color or C.text,
			strip = tone == "error" and C.bad or tone == "system" and d.color or Theme.Accent })
	end
	row.need = math.min(WIDTH, need or WIDTH)
end

local function Draw(row)
	row:SetAlpha(row.alpha)
	row:Share(row.share)
	row:Pulse(row.pulse)
	row:Gleam(row.gleam)
end

-- Places a row `y` below the first one. row.x, row.top: the first row's offset from the box's top left.
local function Stand(row, y)
	row.y = y
	local x = row.x or 0
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", row:GetParent(), "TOPLEFT", x, -((row.top or x) + y))
end

local function Slot(i) return (i - 1) * (ROW + RULE) end

-- The example rows, for Edit Mode and M.Sample.
local function SampleData()
	local list = {}
	for _, s in ipairs(SAMPLE) do
		local format = _G[s[1]]
		if type(format) == "string" then
			local text = s[2] and format:format(s[2], s[3], s[4]) or format
			local read = M.Read(text)
			if read then
				list[#list + 1] = { text = read.label, progress = true, glyph = read.glyph, have = read.have, need = read.need, done = read.done }
			else
				list[#list + 1] = { text = text, tone = "error" }
			end
		end
	end
	return list
end

function M.Sample(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:EnableMouse(false)
	local cells = {}
	for i, d in ipairs(SampleData()) do
		local row = NewRow(f)
		Dress(row, d)
		row.alpha, row.share = 1, d.need and d.need > 0 and math.min(1, d.have / d.need) or (d.done and 1 or 0)
		Draw(row)
		cells[i] = row
	end
	return Shy.Top.Make.Still(f, WIDTH, cells)
end

-- The rows on screen

local function Ticker() end   -- replaced below
local ticking = false

local function Wake()
	if ticking or not box then return end
	ticking = true
	box:SetScript("OnUpdate", Ticker)
end

local function Release(row)
	row:Hide()
	-- `sample` has to go, or the reused row would never fade out.
	row.key, row.id, row.data, row.gleam, row.sample = nil, nil, nil, nil, nil
	pool[#pool + 1] = row
end

local function Take()
	local row = table.remove(pool) or NewRow(box)
	row.alpha, row.share, row.pulse, row.gleam = 0, 0, 0, nil
	row:Show()
	return row
end

local function Find(key)
	if not key then return nil end
	for _, row in ipairs(live) do
		if row.key == key then return row end
	end
end

local function Hold(row)
	local d = row.data
	return HOLD[d.progress and (d.done and "done" or "progress") or (d.tone or "info")]
end

-- Sizes the list to its rows. When the number of rows changes, Shy.Top places everything in its column again.
-- hung: the list is attached under the notice at the top, so its first row needs a line above it too.
local function Room()
	if not box then return end
	local need, n = LEAST, #live
	for _, row in ipairs(live) do need = math.max(need, row.need or 0) end
	local width, left, top = tray:Fit(need, n > 0 and n * ROW + (n - 1) * RULE or 0)
	local hung = Shy.Top.Hung(box)
	for i, row in ipairs(live) do
		row:SetWidth(width)
		row.x, row.top = left, top
		row:Rule(hung or i > 1)
		if row.y then Stand(row, row.y) end
	end
	for _, row in ipairs(leaving) do row:SetWidth(width) end
	if n ~= box.lines then
		box.lines = n
		Shy.Top.Apply()
	end
end

-- Shows a message.
--   d     see Dress
--   key   a row with the same key is updated. nil: always a new row
--   id    the game's message id, for Again
local function Say(d, key, id)
	local row = Find(key)
	if row then
		local was = row.data
		if d.progress and was.progress then
			-- The "complete" message has no count, so keep the old one and fill it up.
			if d.have == nil and was.need then d.have, d.need = was.need, was.need end
			d.glyph = d.glyph or was.glyph
		end
		local finished = d.done and not was.done
		row.data, row.id = d, id or row.id
		Dress(row, d)
		if finished then row.gleam = 0 end
		if row.state == "out" then row.state = "in" end
	else
		if #live >= ROWS then
			local oldest = table.remove(live, 1)
			oldest.state = "leave"
			leaving[#leaving + 1] = oldest
		end
		row = Take()
		row.key, row.id, row.data, row.state = key, id, d, "in"
		row.x, row.top = tray.inset, tray.top
		row:SetWidth(tray.width)
		Dress(row, d)
		live[#live + 1] = row
		Stand(row, Slot(#live))
		if d.done and d.progress then row.gleam = 0 end
	end
	row.shareTo = d.progress and (d.need and d.need > 0 and math.min(1, d.have / d.need) or (d.done and 1 or 0)) or 0
	row.left = Hold(row)
	row.pulse = 1
	Draw(row)
	Wake()
	Room()
end

local function Safe(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok and not failed then
		failed = true
		geterrorhandler()(err)
	end
end

-- Messages that say your bags are full. Head gives them a separate icon.
local BAGS = {}
for _, name in ipairs({ "ERR_INV_FULL", "ERR_BAG_FULL", "INVENTORY_FULL" }) do
	if type(_G[name]) == "string" then BAGS[_G[name]] = true end
end

-- Patterns for "Discovered: Goldshire", with and without the XP. EXPLORE is their color without ShyQuest.
local FOUND = {}
for _, name in ipairs({ "ERR_ZONE_EXPLORED", "ERR_ZONE_EXPLORED_XP" }) do
	if type(_G[name]) == "string" then FOUND[#FOUND + 1] = (Pattern(_G[name])) end
end
local EXPLORE = Theme.SIGN.sky

local function Discovered(text)
	if issecretvalue(text) then return false end
	for _, pattern in ipairs(FOUND) do
		if text:find(pattern) then return true end
	end
	return false
end

-- Shows a message in the notice at the top of the screen. Returns false if that isn't available.
local function Head(text, tone, r, g, b)
	local N = Shy.Notices
	if not (N and N.Voice) then return false end
	local bags = not issecretvalue(text) and BAGS[text]
	local found = tone ~= "error" and Discovered(text)
	local kind = Shy.Kinds and Shy.Kinds.go
	-- The last combo point color is the red that this notice uses for errors.
	local color = tone == "error" and Theme.COMBO[#Theme.COMBO] or found and (kind and kind.color or EXPLORE)
		or tone == "system" and { r, g, b } or { Theme.Accent() }
	local sign = tone == "error" and (bags and "full" or "alert") or found and "go" or tone == "system" and "talk" or "news"
	N.Voice("said", {
		priority = 20, hold = HOLD[tone] or HOLD.info, glyph = sign, color = color,
		title = text, titleColor = tone == "system" and color or C.text, under = "",
	})
	return true
end

-- Whether a finished count like "8/8" is on screen.
local function Counted()
	for _, row in ipairs(live) do
		local d = row.data
		if d and d.progress and d.need and d.done then return true end
	end
	return false
end

local function Message(text, r, g, b, id)
	if not M.on then return end
	if issecretvalue(id) then id = nil end
	-- Secret text can still be shown, but not read.
	if issecretvalue(text) then
		if Head(text, "info") then return end
		Say({ text = text, tone = "info" }, nil, id)
		return
	end
	if type(text) ~= "string" then return end
	local tone = Tone(r, g, b)
	local read = tone ~= "error" and M.Read(text) or nil
	if read then
		-- "Objective Complete." right after "8/8" adds nothing.
		if read.unnamed and Counted() then return end
		Say({ text = read.label, progress = true, glyph = read.glyph, have = read.have, need = read.need, done = read.done }, "q:" .. read.label, id)
		return
	end
	if Head(text, tone, r, g, b) then return end
	Say({ text = text, tone = tone, color = tone == "system" and { r, g, b } or nil }, "m:" .. text, id)
end

-- When a message repeats, the game doesn't add it again but calls ResetMessageFadeByID. We flash the row and keep it.
local function Again(id)
	if not M.on or issecretvalue(id) or id == nil then return end
	for _, row in ipairs(live) do
		if row.id == id then
			row.pulse, row.left = 1, Hold(row)
			if row.state == "out" then row.state = "in" end
			Wake()
		end
	end
end

local function Approach(now, to, rate)
	local moved = now + (to - now) * rate
	if math.abs(to - moved) < 0.01 then return to end
	return moved
end

-- The OnUpdate, on while anything moves or counts down. `live` and `spare` are swapped every frame, so no new table is
-- needed.
local spare = {}
Ticker = function(_, elapsed)
	local busy = false
	local kept, before = spare, #live
	wipe(kept)
	for i, row in ipairs(live) do
		local gone = false
		if row.state == "in" then
			row.alpha = math.min(1, row.alpha + elapsed / IN)
			if row.alpha >= 1 then row.state = "hold" end
		elseif row.state == "hold" then
			if not row.sample then
				row.left = row.left - elapsed
				if row.left <= 0 then row.state = "out" end
			end
		elseif row.state == "out" then
			row.alpha = row.alpha - elapsed / OUT
			if row.alpha <= 0 then gone = true end
		end
		if gone then
			Release(row)
		else
			kept[#kept + 1] = row
			local y = Approach(row.y, Slot(#kept), math.min(1, elapsed * SETTLE))
			if y ~= row.y then Stand(row, y) end
			if row.shareTo then row.share = Approach(row.share, row.shareTo, math.min(1, elapsed / FILL * 3)) end
			row.pulse = math.max(0, row.pulse - elapsed / PULSE)
			if row.gleam then
				row.gleam = row.gleam + elapsed / GLEAM
				if row.gleam >= 1 then row.gleam = nil end
			end
			Draw(row)
			if not (row.state == "hold" and row.sample and row.pulse == 0 and not row.gleam and row.share == (row.shareTo or row.share) and y == Slot(#kept)) then
				busy = true
			end
		end
	end
	live, spare = kept, live
	if #live ~= before then Room() end
	for i = #leaving, 1, -1 do
		local row = leaving[i]
		row.alpha = row.alpha - elapsed / QUICK
		if row.alpha <= 0 then
			table.remove(leaving, i)
			Release(row)
		else
			Draw(row)
			busy = true
		end
	end
	if not busy then
		ticking = false
		box:SetScript("OnUpdate", nil)
	end
end

local function Drop(samplesOnly)
	local kept = {}
	for _, row in ipairs(live) do
		if samplesOnly and not row.sample then kept[#kept + 1] = row else Release(row) end
	end
	live = kept
	for _, row in ipairs(leaving) do Release(row) end
	wipe(leaving)
end

-- Shows or removes the example rows, for Edit Mode.
local function Samples(on)
	if not (box and M.on) then return end
	if on then
		if #live > 0 then return end
		for i, d in ipairs(SampleData()) do
			Say(d, "sample:" .. i)
			live[#live].sample = true
		end
	else
		Drop(true)
	end
end

function M.Live()
	local list = {}
	for _, row in ipairs(live) do
		local d = row.data
		list[#list + 1] = { key = row.key, text = d.text, tone = d.tone, glyph = d.glyph, have = d.have, need = d.need, done = d.done,
			sample = row.sample, row = row }
	end
	return list
end

-- The box

local function Build()
	if box then return end
	box = HUD.Create({
		id = "shyskin.messages", title = "Messages",
		group = "alerts",
		width = WIDTH, height = ROWS * ROW + (ROWS - 1) * RULE,
		point = { "TOP", "TOP", 0, -122 },
		shown = function() return M.on == true end,
		away = function() return M.on ~= true end,
		sample = function(on) Safe(Samples, on) end,
		-- See Shy.Top. order: below the breath and fatigue bars.
		top = { order = 32, sample = M.Sample, passing = true, wrap = true,
			empty = function() return #live == 0 and not HUD.Sampling(box) end },
	})
	box:EnableMouse(false)
	-- lay: called when the width or the look changed.
	tray = Shy.Top.Tray(box, { least = LEAST, lay = function() Safe(Room) end })
	-- Make the rows now instead of in the middle of a fight.
	for _ = 1, ROWS + 1 do Release(NewRow(box)) end
	Shy:On("SHY_THEME", function()
		for _, row in ipairs(live) do Dress(row, row.data) end
	end)
end

local hooked = false
local function Hook()
	if hooked then return end
	hooked = true
	hooksecurefunc(UIErrorsFrame, "AddMessage", function(_, text, r, g, b, _, id) Safe(Message, text, r, g, b, id) end)
	hooksecurefunc(UIErrorsFrame, "ResetMessageFadeByID", function(_, id) Safe(Again, id) end)
end

local function Arrange()
	if not box then return end
	HUD.Update(box)
	if Shy.Top then Shy.Top.Apply() end
end

ns.Module({
	id = "messages",
	title = "Messages",
	desc = "Quest progress, errors and other messages show at the top of your screen.",
	group = "screen",
	words = "red error text",

	Ready = function() return UIErrorsFrame ~= nil end,

	Hook = function()
		Build()
		Hook()
	end,

	Paint = function(m, kit)
		kit:Hide(UIErrorsFrame)
		local was = M.on
		M.on = true
		if not was then
			Arrange()
			if HUD.Sampling(box) then Samples(true) end
		end
	end,

	Clear = function(m)
		if m.on then return end
		M.on = false
		Drop(false)
		Room()
		Arrange()
	end,
})
