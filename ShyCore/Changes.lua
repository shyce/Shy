-- Shy.Changes: the one card for what the family offers to change. Any addon adds a job: something it can change for
-- you (newer settings, a layout's new places, the gamepad screen). The card shows every job that waits, a box a row.
-- Its one button takes the ticked rows of every job. The card does the rest: one reload after all of them when one
-- needs it, and a notice for each job that says it's done and puts it back. "Keep mine" answers every job on it.
-- × asks again at the next login, or once a job offers something new. After login it greets you with what waits,
-- in its turn after the windows that come up by themselves (Your addons first). Never in a fight, in Edit Mode, while
-- setup is open, while another of those windows is up, or before you've set up.
--
--   Shy.Changes.Add(job)   job = {
--       id, order,                 the card lists and runs jobs low to high
--       title = "Layout update",   the card's title while it is the only job (a string or a function)
--       yes, keep,                 its buttons' words while it is the only job (default "Update", "Keep mine")
--       words = function(rows) end,   optional: a line over its rows
--       rows = function() end,     -> what it offers now, or nil: nothing waits. Each row:
--           { id, label = the box's words, words = a line under the box, on = false: its box starts off,
--             main = true: the job's own row. Alone on the card it has no box: the button is its choice, and
--             says = its line (in a box, the line under it where it has no words), needs = another row's id (shown
--             and taken only with that one ticked),
--             reload = true: a reload finishes it (the card's button reloads in the same press) }
--       apply = function(chosen, rows) end,   -> ok, why. chosen: row id -> true. Runs before any reload
--       switches = true,           its apply ends in the game's own reload (the gamepad screen): it runs first,
--                                  straight off the click, and no reload of ours follows it
--       skip = function(rows) end, Keep mine, or none of its rows ticked: not asked for these again
--       report = function(ok, why) end,   optional: says why it couldn't
--       told = function() end,     -> true when its done notice is due (after its reload too)
--       notice = { title, says, back, gone },   the notice's title and line, its one row that puts it back, and
--                                  what runs as it goes. title, says and back: a string, or a function giving one
--       undo = function() end,     -> true once it's put back (the notice goes)
--   }
--   Shy.Changes.Check()     the card up or down, as things stand. An addon calls it as what it offers turns
--   Shy.Changes.Hide()      the card's ×
--   Shy.Changes.Waiting()   what the card would show: { { job, rows, sign }, ... }
--   Shy.Changes.Job(id)     the job added with that id, or nil
--   Shy.Changes.Tell()      each job's due notice

local UI = Shy.UI
local C = UI.colors

local CH = {}
Shy.Changes = CH

-- The card's width, insets, gaps and buttons; seconds after login before it asks for its turn (the docks and bars
-- settled), its key and place among the windows that come up by themselves (Shy.Queue: after What's new).
local LOOK = { W = 360, IN = 12, TOP = 32, FOOT = 44, BOX = 16, GAP = 6, UNDER = 2, PART = 10, YES = 96, KEEP = 86,
	EDGE = 8, NOTE = 14, AFTER = 9, queue = "changes", turn = 40, y = 160, order = 70, hold = 60 }
CH.LOOK = LOOK
local SAY = { title = "Changes", yes = "Update", keep = "Keep mine", reload = "Reloads your UI.",
	why = "Your changes are in. Reload to finish." }
CH.SAY = SAY
local HOLD = "shy-changes"
CH.NOTICE = "shy-changes."

local jobs = {}
local shown = {}       -- the jobs on the card now: { { job, rows, sign }, ... }
local ticks = {}       -- "job:row" -> ticked or not, while the card is up
local dismissed = {}   -- job id -> its rows as they were at ×: not shown again until they change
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

-- Whether a row is ticked now. Alone on the card, a job's main row is its button.
local function Ticked(w, row)
	if row.main and #shown == 1 then return true end
	local t = ticks[Key(w, row)]
	if t == nil then return row.on ~= false end
	return t
end

-- What a job takes: row id -> true (a row that needs another only with it), and whether it takes anything.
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

-- What the button ends in: "switch" (the game's own reload), "reload" (ours) or nil.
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

function CH.Hide()
	for _, w in ipairs(shown) do dismissed[w.job.id] = w.sign end
	shown = {}
	Away()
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

-- The button: every job's ticked rows taken. A job with nothing ticked counts as Keep mine. Then the one reload, or
-- the notices where nothing reloads. The job that switches the screen goes first: the game takes its setting only
-- straight off your click, and blocked it in game after the other jobs' work. Its reload comes once the click is
-- done, so the other jobs still run before it.
local function Go()
	if InCombatLockdown() then return false end
	local list, ends, picks = shown, Ends(), {}
	for i, w in ipairs(list) do picks[i] = { Chosen(w) } end
	if ends == "switch" then
		for i, w in ipairs(list) do
			if w.job.switches and picks[i][2] then Call(w.job.apply, picks[i][1], w.rows) end
		end
		-- (The game's reload is the one: nothing asks for ours meanwhile.)
		Shy.HoldReload(true)
	end
	shown = {}
	wipe(ticks)
	Away()
	for i, w in ipairs(list) do
		local job, chosen, any = w.job, picks[i][1], picks[i][2]
		if not any then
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
	for _, w in ipairs(shown) do Call(w.job.skip, w.rows) end
	shown = {}
	wipe(ticks)
	Away()
end

-- The card's words and boxes, from pools kept for the next time.
local function Text(kind, i, size, color)
	local pool = card[kind]
	local text = pool[i]
	if not text then
		text = UI.Text(card.body, "", size, false, color)
		text:SetWordWrap(true)
		text:SetJustifyH("LEFT")
		pool[i] = text
	end
	return text
end

-- Its text at y, inset from the left; the y under it.
local function Place(text, words, y, inset)
	text:SetText(words)
	text:ClearAllPoints()
	text:SetPoint("TOPLEFT", card.body, "TOPLEFT", LOOK.IN + inset, -y)
	text:SetWidth(LOOK.W - 2 * LOOK.IN - inset)
	text:Show()
	return y + math.ceil(text:GetStringHeight())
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
	card.boxes[i] = box
	return box
end

Lay = function()
	local alone = #shown == 1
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
		-- (Several on the card: a job of many rows under its title. A job's main row says what it is.)
		if not alone and not main then
			y = Place(Text("heads", Next("heads"), UI.TYPE.label, C.hot), Said(job.title) or "", y, 0) + LOOK.GAP
		end
		local words = job.words and Call(job.words, w.rows)
		if words then y = Place(Text("says", Next("says"), UI.TYPE.body, C.text), words, y, 0) + LOOK.GAP end
		local on = {}
		for _, row in ipairs(w.rows) do
			if row.needs == nil or on[row.needs] then
				local inset, words = row.needs ~= nil and (LOOK.BOX + LOOK.GAP) or 0, row.words
				if row.main and alone then
					-- (Its line asks; what it brings along stays under it.)
					y = Place(Text("says", Next("says"), UI.TYPE.body, C.text), row.says or row.label or "", y, 0) + LOOK.GAP
				else
					local box = Box(Next("boxes"))
					box.w, box.row = w, row
					box.text:SetText(row.label or "")
					box:ClearAllPoints()
					box:SetPoint("TOPLEFT", card.body, "TOPLEFT", LOOK.IN + inset, -y)
					box:Refresh()
					box:Show()
					y = y + math.max(LOOK.BOX, math.ceil(box:GetHeight() or 0)) + LOOK.UNDER
					inset = inset + LOOK.BOX + LOOK.GAP
					-- (A main row in a box: its question as the line under it, where it has no other.)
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
	local only = alone and shown[1].job or nil
	card.title = only and Said(only.title) or SAY.title
	if card.head and card.head.title then card.head.title:SetText(card.title) end
	card.yes.text:SetText(only and Said(only.yes) or SAY.yes)
	card.keep.text:SetText(only and Said(only.keep) or SAY.keep)
	card.ends = Ends()
	card.note:SetText(card.ends and SAY.reload or "")
	UI.BodyFit(card, LOOK.W, math.ceil(y - LOOK.GAP + LOOK.FOOT))
end

local function Build()
	local f = CreateFrame("Frame", "ShyChanges", UIParent)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, LOOK.y)
	f:SetFrameStrata("HIGH")
	f:EnableMouse(true)   -- so clicks don't fall through to the world
	f:Hide()
	f.head = UI.Head(f, { title = SAY.title, close = CH.Hide })
	local body = UI.Body(f)
	f.body, f.heads, f.says, f.notes, f.boxes = body, {}, {}, {}, {}
	f.yes = UI.Button(body, SAY.yes, LOOK.YES, function() Go() end)
	f.yes:SetPoint("BOTTOMRIGHT", -LOOK.EDGE, LOOK.EDGE)
	UI.SetFill(f.yes, C.fill)
	-- (A ticked row a reload finishes: the click reloads too, every job done first.)
	Shy.HUD.ReloadKey(f.yes, function() return f.ends == "reload" end, Go)
	f.keep = UI.Button(body, SAY.keep, LOOK.KEEP, Keep)
	f.keep:SetPoint("RIGHT", f.yes, "LEFT", -LOOK.GAP, 0)
	f.note = UI.Text(body, "", UI.TYPE.small, false, C.dim)
	f.note:SetPoint("BOTTOMLEFT", LOOK.IN, LOOK.NOTE)
	-- (On a gamepad: the pad on the button, B as the ×.)
	UI.PadCard(f, f.yes, CH.Hide)
	card = f
end

-- Another of the windows that come up by themselves is up (Your addons, What's new): the card waits for it.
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
		shown = {}
		Away()
		return
	end
	local list = CH.Waiting()
	if #list == 0 then
		shown = {}
		Away()
		return
	end
	local fresh = not (card and card:IsShown())
	if fresh then wipe(ticks) end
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

-- The first ask, in its turn: after the windows that come up by themselves, so the addons doing Shy's jobs are
-- answered for before anything here is offered. Nothing comes up before it.
local function Open()
	ready = true
	CH.Tell()
	CH.Check()
	return card ~= nil and card:IsShown()
end

local function Start()
	-- (Each login asks once things settle.)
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
			shown = {}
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
	-- (The layout you're on changed: what waits is that layout's.)
	Shy:On("SHY_LAYOUTS", function(what)
		if what == "active" and card and card:IsShown() then CH.Check() end
	end)
end

Shy:On("SHY_LOGIN", Start)
