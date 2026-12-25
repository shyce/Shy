-- Shy.Changes: the change card, the only window shown at login. It lists what changed for you, what you're asked to
-- decide, and the release notes (Shy.Changes.Story).
--
-- Addons add "jobs" to it, like newer settings or an updated layout. Every job has rows with a checkbox. "Update"
-- applies the ticked rows of all jobs, then reloads once if one needs it. A notice for each job can undo it. "Keep
-- mine" applies none, and you're not asked for these again. The close button asks again at the next login, or when a
-- job has something new. With nothing to decide, there's only a "Got it" button.
--
-- The card doesn't show in combat, in Edit Mode, before setup is finished, while setup is open, or while another window
-- from Shy.Queue is open.
--
--   Shy.Changes.Add(job)   job = {
--       id, order,                 jobs are listed and applied from low to high
--       title = "Layout update",   the card's title if it's the only job. A string or a function
--       yes, keep,                 the buttons' text if it's the only job. Default: "Update", "Keep mine"
--       words = function(rows) end,   optional. Returns a line to show above the rows
--       rows = function() end,     returns the rows to offer now, or nil for none:
--           { id, label,           label: the text next to the checkbox
--             words,               a line below it
--             on = false,          starts unticked
--             icon,                a picture before the text, for Theme.Icon
--             main = true,         the job's only decision. If the job is alone on the card, this row has no checkbox,
--                                  because the buttons decide it
--             says,                for a main row: the text to show instead of the checkbox, or below it if it has no
--                                  `words`
--             needs = id,          only shown and applied if that row is ticked
--             reload = true }      needs a reload
--       apply = function(chosen, rows) end,   returns ok, why. chosen: { [row id] = true }. Runs before the reload
--       switches = true,           apply makes the game reload by itself (the gamepad screen). It runs before the other
--                                  jobs, and there's no second reload
--       skip = function(rows) end, called for "Keep mine", or "Update" with none of its rows ticked
--       tells = true,              it only reports changes that were already made. Unticking a row undoes it. apply
--                                  runs for both buttons, and skip for the close button
--       report = function(ok, why) end,   optional. Gets what apply returned
--       told = function() end,     returns true if its notice should show (also after the reload)
--       notice = { title, says, back, gone },   back: the text of the row that undoes it. gone: called when the notice
--                                  goes away. title, says and back: a string or a function
--       undo = function() end,     returns true if it worked, and the notice then goes away
--   }
--   Shy.Changes.Check()     shows, updates or hides the card. Call it when what a job offers has changed
--   Shy.Changes.Hide()      closes the card, as its close button does
--   Shy.Changes.Waiting()   what the card would show: { { job, rows, sign }, ... }. sign: the row ids as one string
--   Shy.Changes.Job(id)     a job, or nil
--   Shy.Changes.Tell()      shows the notices that are due
--   Shy.Changes.Story       the release notes (News.lua): { title,
--                               due(),                          returns what to show, or nil
--                               draw(card, due, y, width, pad), returns the y below it
--                               clear(card), done(due) }        done: called when the card closes

local UI = Shy.UI
local C = UI.colors

local CH = {}
Shy.Changes = CH

-- W, WIDE: the card's width without and with release notes. NOTES: the notes' largest height before they scroll.
-- IN, TOP, FOOT, EDGE, NOTE: margins. BOX: a checkbox. YES, KEEP: the buttons' widths. GAP: between rows. PART: between
-- jobs. UNDER: between a checkbox and the line below it. BESIDE: between two texts on one line.
-- AFTER: seconds after login before it asks to open. queue, turn: its id and order in Shy.Queue. y: how far above the
-- screen's center. order, hold: for its notices (Shy.Notices).
local LOOK = { W = 360, WIDE = 460, IN = 12, TOP = 32, FOOT = 44, BOX = 16, GAP = 6, UNDER = 2, PART = 10, BESIDE = 10, YES = 96, KEEP = 86,
	EDGE = 8, NOTE = 14, AFTER = 9, queue = "changes", turn = 40, y = 160, order = 70, hold = 60, NOTES = 130 }
CH.LOOK = LOOK
local SAY = { title = "Changes", yes = "Update", keep = "Keep mine", read = "Got it", reload = "Reloads your UI.",
	why = "Your changes are in. Reload to finish." }
CH.SAY = SAY
local HOLD = "shy-changes"
CH.NOTICE = "shy-changes."

local jobs = {}
local shown = {}       -- the jobs on the card: { { job, rows, sign }, ... }
local ticks = {}       -- ["job:row"] = true or false, for checkboxes the player clicked
local dismissed = {}   -- [job id] = its sign when the card was closed. Not shown again until the sign changes
local story            -- the release notes on the card (what CH.Story.due returned), or nil
local card, editing, ready, started

local function Call(fn, ...)
	if not fn then return nil end
	local ok, a, b = pcall(fn, ...)
	if not ok then
		geterrorhandler()(a)
		return nil
	end
	return a, b
end

local function Said(value)
	if type(value) == "function" then return Call(value) end
	return value
end

local function Hold(on)
	local I = Shy.Immersion
	if I and I.Hold then I.Hold(HOLD, on) end
end

local function Sign(rows)
	local ids = {}
	for i, row in ipairs(rows) do ids[i] = tostring(row.id) end
	return table.concat(ids, "|")
end

function CH.Job(id)
	for _, job in ipairs(jobs) do
		if job.id == id then return job end
	end
end

function CH.Waiting()
	local out = {}
	for _, job in ipairs(jobs) do
		local rows = Call(job.rows)
		if type(rows) == "table" and #rows > 0 then
			local sign = Sign(rows)
			if dismissed[job.id] ~= sign then out[#out + 1] = { job = job, rows = rows, sign = sign } end
		end
	end
	return out
end

local function Key(w, row) return w.job.id .. ":" .. tostring(row.id) end

-- Whether the card shows only one job.
local function Alone() return #shown == 1 and story == nil end

-- Whether there's anything to decide.
local function Asks()
	for _, w in ipairs(shown) do
		if not w.job.tells then return true end
	end
	return false
end

-- With only one job on the card its main row has no checkbox, so it always counts as ticked.
local function Ticked(w, row)
	if row.main and Alone() then return true end
	local t = ticks[Key(w, row)]
	if t == nil then return row.on ~= false end
	return t
end

-- Returns { [row id] = true } for a job's ticked rows, and whether there are any.
local function Chosen(w)
	local chosen = {}
	for _, row in ipairs(w.rows) do
		if Ticked(w, row) then chosen[row.id] = true end
	end
	for _, row in ipairs(w.rows) do
		if row.needs ~= nil and not chosen[row.needs] then chosen[row.id] = nil end
	end
	return chosen, next(chosen) ~= nil
end

-- What the button leads to: "switch" (a job with `switches`, so the game reloads by itself), "reload" or nil.
local function Ends()
	local ends
	for _, w in ipairs(shown) do
		local chosen, any = Chosen(w)
		if any and w.job.switches then return "switch" end
		for _, row in ipairs(w.rows) do
			if row.reload and chosen[row.id] then ends = "reload" end
		end
	end
	return ends
end

local function Away()
	if card and card:IsShown() then
		card:Hide()
		Hold(false)
	end
end

-- Marks the release notes as read, if they were on the card.
local function Read()
	if story and CH.Story then Call(CH.Story.done, story) end
	story = nil
end

function CH.Hide()
	local list = shown
	for _, w in ipairs(list) do dismissed[w.job.id] = w.sign end
	shown = {}
	wipe(ticks)
	Read()
	Away()
	for _, w in ipairs(list) do
		if w.job.tells then Call(w.job.skip, w.rows) end
	end
end

function CH.Tell()
	local notices = Shy.Notices
	if not (notices and notices.Post) then return end
	for _, job in ipairs(jobs) do
		if job.notice and Call(job.told) then
			local id, said = CH.NOTICE .. job.id, job.notice
			local back = Said(said.back)
			local function Undo()
				if InCombatLockdown() then return end
				if Call(job.undo) then notices.Clear(id) end
			end
			notices.Post(id, {
				order = LOOK.order, glyph = "note", color = C.hot,
				title = Said(said.title), says = Said(said.says), hold = LOOK.hold,
				rows = { { glyph = "left", tint = C.hot, text = back, click = Undo } },
				menu = function(root) root:CreateButton(back, Undo):SetPrimary() end,
				gone = said.gone,
			})
		end
	end
end

-- The "Update" button. A job with `switches` must be applied first: the game only allows it directly after the click,
-- and blocks it once other jobs have run. The game reloads after the click is over, so the others still get applied.
local function Go()
	if InCombatLockdown() then return false end
	local list, ends, picks = shown, Ends(), {}
	for i, w in ipairs(list) do picks[i] = { Chosen(w) } end
	if ends == "switch" then
		for i, w in ipairs(list) do
			if w.job.switches and picks[i][2] then Call(w.job.apply, picks[i][1], w.rows) end
		end
		-- The game is about to reload, so the other jobs don't need to ask for one.
		Shy.HoldReload(true)
	end
	shown = {}
	wipe(ticks)
	Read()
	Away()
	for i, w in ipairs(list) do
		local job, chosen, any = w.job, picks[i][1], picks[i][2]
		if job.tells then
			Call(job.apply, chosen, w.rows)
		elseif not any then
			Call(job.skip, w.rows)
		elseif not job.switches then
			local ok, why = Call(job.apply, chosen, w.rows)
			if job.report then Call(job.report, ok, why) end
		end
	end
	if ends == "switch" then
		Shy.HoldReload(false)
	elseif ends == "reload" then
		Shy.Reload(SAY.why)
	else
		CH.Tell()
	end
	return true
end

local function Keep()
	local list, picks = shown, {}
	for i, w in ipairs(list) do picks[i] = Chosen(w) end
	shown = {}
	wipe(ticks)
	Read()
	Away()
	for i, w in ipairs(list) do
		if w.job.tells then Call(w.job.apply, picks[i], w.rows) else Call(w.job.skip, w.rows) end
	end
end

-- Returns text i of a pool ("heads", "says" or "notes"), making it if needed. Lay reuses them.
local function Text(kind, i, size, color)
	local pool = card[kind]
	local text = pool[i]
	if not text then
		text = UI.Text(card.body, "", size, kind == "heads", color)
		text:SetWordWrap(true)
		text:SetJustifyH("LEFT")
		pool[i] = text
	end
	return text
end

-- Places a wrapped text at y. Returns the y below it.
local function Place(text, words, y, inset)
	text:SetText(words)
	text:ClearAllPoints()
	text:SetPoint("TOPLEFT", card.body, "TOPLEFT", LOOK.IN + inset, -y)
	text:SetWidth(card.wide - 2 * LOOK.IN - inset)
	text:Show()
	return y + math.ceil(text:GetStringHeight())
end

-- Places a text behind another one on the same line, x from the left. middle: the y of the line's middle.
local function After(text, words, middle, x)
	text:SetText(words)
	text:SetWidth(0)
	text:ClearAllPoints()
	text:SetPoint("LEFT", card.body, "TOPLEFT", LOOK.IN + x, -middle)
	text:Show()
end
-- Whether a text fits on one line, starting at x.
local function Fits(words, size, x)
	local gauge = card.gauge
	gauge:SetFontObject(UI.TextFont(size))
	gauge:SetText(words)
	return x + gauge:GetUnboundedStringWidth() <= card.wide - 2 * LOOK.IN
end

local Lay

local function Box(i)
	local box = card.boxes[i]
	if box then return box end
	box = UI.Checkbox(card.body, "", function() return box.w ~= nil and Ticked(box.w, box.row) end, function(on)
		if not box.w then return end
		ticks[Key(box.w, box.row)] = on and true or false
		Lay()
	end, { box = LOOK.BOX })
	box.icon = box:CreateTexture(nil, "ARTWORK")
	box.icon:SetSize(LOOK.BOX, LOOK.BOX)
	box.icon:SetPoint("LEFT", LOOK.BOX + LOOK.GAP, 0)
	card.boxes[i] = box
	return box
end

-- Sets a checkbox's icon and text. Returns where the text starts, from the checkbox's left.
local function Label(box, row)
	local at = LOOK.BOX + LOOK.GAP
	box.icon:SetShown(row.icon ~= nil)
	if row.icon then
		Shy.Theme.Icon(box.icon, row.icon)
		at = at + LOOK.BOX + LOOK.GAP
	end
	box.text:SetText(row.label or "")
	box.text:ClearAllPoints()
	box.text:SetPoint("LEFT", box, "LEFT", at, 0)
	box:SetWidth(at + box.text:GetStringWidth())
	return at
end

-- The x where a job's second texts (row.words) line up, on the same line as the checkboxes. nil if one doesn't fit
-- there, and then they go below.
local function Column(w)
	local x = 0
	for _, row in ipairs(w.rows) do
		local inset = (row.needs ~= nil and 2 or 1) * (LOOK.BOX + LOOK.GAP) + (row.icon and LOOK.BOX + LOOK.GAP or 0)
		card.gauge:SetFontObject(UI.TextFont(UI.TYPE.body))
		card.gauge:SetText(row.label or "")
		x = math.max(x, inset + math.ceil(card.gauge:GetUnboundedStringWidth()) + LOOK.BESIDE)
	end
	for _, row in ipairs(w.rows) do
		if row.main or row.words and not Fits(row.words, UI.TYPE.note, x) then return nil end
	end
	return x
end

Lay = function()
	local alone = Alone()
	card.wide = story and LOOK.WIDE or LOOK.W
	local y, n = LOOK.TOP, { heads = 0, says = 0, notes = 0, boxes = 0 }
	local function Next(kind)
		n[kind] = n[kind] + 1
		return n[kind]
	end
	for i, w in ipairs(shown) do
		local job, main = w.job, nil
		for _, row in ipairs(w.rows) do
			if row.main then main = row end
		end
		if i > 1 then y = y + LOOK.PART - LOOK.GAP end
		-- With several jobs, each gets a title, unless its main row already says what it is.
		local words = job.words and Call(job.words, w.rows)
		if not alone and not main then
			local head, top = Text("heads", Next("heads"), UI.TYPE.label, C.head), y
			y = Place(head, Said(job.title) or "", y, 0) + LOOK.GAP
			-- Put its line behind the title if it fits.
			local x = math.ceil(head:GetStringWidth()) + LOOK.BESIDE
			if words and Fits(words, UI.TYPE.note, x) then
				After(Text("notes", Next("notes"), UI.TYPE.note, C.dim), words, top + (y - LOOK.GAP - top) / 2, x)
				words = nil
			end
		end
		if words then y = Place(Text("says", Next("says"), UI.TYPE.body, C.text), words, y, 0) + LOOK.GAP end
		local on, column = {}, Column(w)
		for _, row in ipairs(w.rows) do
			if row.needs == nil or on[row.needs] then
				local inset, words = row.needs ~= nil and (LOOK.BOX + LOOK.GAP) or 0, row.words
				if row.main and alone then
					y = Place(Text("says", Next("says"), UI.TYPE.body, C.text), row.says or row.label or "", y, 0) + LOOK.GAP
				else
					local box = Box(Next("boxes"))
					box.w, box.row = w, row
					local at = Label(box, row)
					box:ClearAllPoints()
					box:SetPoint("TOPLEFT", card.body, "TOPLEFT", LOOK.IN + inset, -y)
					box:Refresh()
					box:Show()
					local tall = math.max(LOOK.BOX, math.ceil(box:GetHeight() or 0))
					if column and words then
						After(Text("notes", Next("notes"), UI.TYPE.note, C.dim), words, y + tall / 2, column)
						words = nil
					end
					-- Rows with one line go closer together.
					y = y + tall + (column and LOOK.UNDER - LOOK.GAP / 2 or LOOK.UNDER)
					inset = inset + at
					if row.main and not words then words = row.says end
				end
				if words then
					y = Place(Text("notes", Next("notes"), UI.TYPE.note, C.dim), words, y, inset)
				end
				y = y + LOOK.GAP
				on[row.id] = Ticked(w, row)
			end
		end
	end
	for kind, used in pairs(n) do
		for k = used + 1, #card[kind] do
			local item = card[kind][k]
			item:Hide()
			if kind == "boxes" then item.w, item.row = nil, nil end
		end
	end
	if CH.Story then CH.Story.clear(card) end
	if story then
		if #shown > 0 then y = y + LOOK.PART end
		y = CH.Story.draw(card, story, y, card.wide, LOOK.IN)
	end
	local only, asks = alone and shown[1].job or nil, Asks()
	card.title = only and Said(only.title) or (story and CH.Story.title) or SAY.title
	if card.head and card.head.title then card.head.title:SetText(card.title) end
	card.yes.text:SetText(not asks and SAY.read or only and Said(only.yes) or SAY.yes)
	card.keep.text:SetText(only and Said(only.keep) or SAY.keep)
	card.keep:SetShown(asks)
	card.ends = Ends()
	card.note:SetText(card.ends and SAY.reload or "")
	UI.BodyFit(card, card.wide, math.ceil(y - LOOK.GAP + LOOK.FOOT))
end

local function Build()
	local f = CreateFrame("Frame", "ShyChanges", UIParent)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, LOOK.y)
	f:EnableMouse(true)   -- so clicks don't fall through to the world
	f:Hide()
	Shy.Layers.Window(f, "toast")
	f.head = UI.Head(f, { title = SAY.title, close = CH.Hide })
	local body = UI.Body(f)
	f.body, f.heads, f.says, f.notes, f.boxes = body, {}, {}, {}, {}
	f.notesTall = LOOK.NOTES
	f.gauge = UI.Text(body, "", UI.TYPE.body)   -- hidden, only for measuring text
	f.gauge:Hide()
	f.yes = UI.Button(body, SAY.yes, LOOK.YES, function() Go() end)
	f.yes:SetPoint("BOTTOMRIGHT", -LOOK.EDGE, LOOK.EDGE)
	UI.SetFill(f.yes, C.fill)
	-- Makes the same click reload if f.ends is "reload". Go runs first.
	Shy.HUD.ReloadKey(f.yes, function() return f.ends == "reload" end, Go)
	f.keep = UI.Button(body, SAY.keep, LOOK.KEEP, Keep)
	f.keep:SetPoint("RIGHT", f.yes, "LEFT", -LOOK.GAP, 0)
	f.note = UI.Text(body, "", UI.TYPE.small, false, C.dim)
	f.note:SetPoint("BOTTOMLEFT", LOOK.IN, LOOK.NOTE)
	-- With a gamepad: start on the button, and B closes the card.
	UI.PadCard(f, f.yes, CH.Hide)
	card = f
end

-- Whether another window from Shy.Queue is open, like setup's send-off.
local function Queued()
	local up = Shy.Queue and Shy.Queue.Up()
	return up ~= nil and up ~= LOOK.queue
end

local function Busy()
	local setup = Shy.Setup
	return InCombatLockdown() or editing or Shy.HUD.IsUnlocked() or Queued()
		or (setup ~= nil and (setup.IsOpen() or not setup.Done()))
end

function CH.Check()
	if not ready then return end
	if Busy() then
		shown, story = {}, nil
		Away()
		return
	end
	local list = CH.Waiting()
	story = CH.Story and Call(CH.Story.due) or nil
	if #list == 0 and not story then
		shown = {}
		wipe(ticks)
		Away()
		return
	end
	-- Keep `ticks`: a fight or Edit Mode may only have hidden the card for a moment.
	local fresh = not (card and card:IsShown())
	shown = list
	if not card then Build() end
	Lay()
	if fresh then
		card:Show()
		Hold(true)
	end
end

function CH.Add(job)
	for i, have in ipairs(jobs) do
		if have.id == job.id then
			jobs[i] = job
			return
		end
	end
	jobs[#jobs + 1] = job
	table.sort(jobs, function(a, b) return (a.order or 0) < (b.order or 0) end)
	if ready then CH.Check() end
end

-- Called by Shy.Queue when it's the card's turn after login. CH.Check does nothing before that.
local function Open()
	ready = true
	CH.Tell()
	CH.Check()
	return card ~= nil and card:IsShown()
end

local function Start()
	wipe(dismissed)
	C_Timer.After(LOOK.AFTER, function()
		Shy.Queue.Ask(LOOK.queue, LOOK.turn, Open, function() return card ~= nil and card:IsShown() end)
	end)
	if started then return end
	started = true
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			shown, story = {}, nil
			Away()
		else
			CH.Check()
		end
	end)
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		editing = true
		Away()
	end, CH)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		editing = nil
		CH.Check()
	end, CH)
	Shy:On("SHY_HUD_LAYOUT", function(on)
		if on then Away() else CH.Check() end
	end)
	-- You switched to another layout, and the layout job depends on which one you use.
	Shy:On("SHY_LAYOUTS", function(what)
		if what == "active" and card and card:IsShown() then CH.Check() end
	end)
end

Shy:On("SHY_LOGIN", Start)
